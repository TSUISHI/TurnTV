extends Node

const UI := preload("res://ui_language.gd")
const ARCHIVE := "turnTVPlayer-Windows-x64.zip"
const API := "https://api.github.com/repos/TSUISHI/TurnTV/releases?per_page=100"
signal restart_ready

static func newest(releases: Array, current: String) -> Dictionary:
    var tag := RegEx.create_from_string("^player-v([0-9]+[.][0-9]+[.][0-9]+)$")
    var hash_pattern := RegEx.create_from_string("^sha256:([a-f0-9]{64})$")
    var best := {}
    for release in releases:
        if not release is Dictionary or release.get("draft", true) or release.get("prerelease", true):
            continue
        var match_tag := tag.search(str(release.get("tag_name", "")))
        if not match_tag:
            continue
        var version := match_tag.get_string(1)
        if version.naturalnocasecmp_to(current) <= 0:
            continue
        for asset in release.get("assets", []):
            if asset.get("name") == ARCHIVE:
                var digest := hash_pattern.search(str(asset.get("digest")))
                if digest:
                    best = {"version": version, "hash": digest.get_string(1)}
                    current = version
    return best

func _ready() -> void:
    var http := HTTPRequest.new()
    add_child(http)
    http.timeout = 12
    http.body_size_limit = 8388608
    if http.request(API, ["User-Agent: TurnTVPlayer"]) != OK:
        queue_free()
        return
    var response: Array = await http.request_completed
    http.queue_free()
    if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
        queue_free()
        return
    var releases: Variant = JSON.parse_string(response[3].get_string_from_utf8())
    var current: String = ProjectSettings.get_setting("application/config/version")
    var update := newest(releases, current) if releases is Array else {}
    if update.is_empty():
        queue_free()
        return
    var prompt := ConfirmationDialog.new()
    prompt.title = "TurnTVPlayer  v%s → v%s" % [current, update.version]
    prompt.dialog_text = UI.text("新しいプログラムが公開されています。バージョンアップしますか？")
    prompt.ok_button_text = UI.text("はい")
    prompt.cancel_button_text = UI.text("いいえ")
    prompt.confirmed.connect(_install.bind(update))
    prompt.canceled.connect(queue_free)
    add_child(prompt)
    prompt.popup_centered()

func _install(update: Dictionary) -> void:
    var progress := AcceptDialog.new()
    progress.title = "TurnTVPlayer v" + update.version
    progress.dialog_text = UI.text("更新をダウンロードしています。完了後に再起動します。")
    progress.get_ok_button().hide()
    add_child(progress)
    progress.popup_centered()
    var exe := OS.get_executable_path()
    var token := Crypto.new().generate_random_bytes(12).hex_encode()
    var folder := exe.get_base_dir().path_join(".turntv-" + token)
    # Only numeric, hex and base64 values enter the PowerShell command.
    var command := "& {\n" + FileAccess.get_file_as_string("res://player/install.ps1") + "\n} %d '%s' '%s' '%s' '%s'" % [
        OS.get_process_id(), Marshalls.utf8_to_base64(exe), token, update.version, update.hash]
    var shell := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
    var pid := OS.create_process(shell, ["-NoProfile", "-NonInteractive", "-Command", command])
    while pid > 0 and OS.is_process_running(pid):
        if FileAccess.file_exists(folder.path_join("ready")):
            restart_ready.emit()
            return
        await get_tree().create_timer(0.3).timeout
    progress.hide()
    OS.alert(UI.text("更新できませんでした。通信状態とフォルダーの書き込み権限を確認してください。"), "TurnTVPlayer")
    queue_free()

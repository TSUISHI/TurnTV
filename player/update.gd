extends Node

const UI := preload("res://ui_language.gd")
const PLAYER := "TurnTVPlayer.exe"
const API := "https://api.github.com/repos/TSUISHI/TurnTV/releases?per_page=100"
signal restart_ready(marker: String)

var partial := ""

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
            if asset.get("name") == PLAYER:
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
    var root := OS.get_executable_path().get_base_dir()
    var helper := root.path_join("Updater.exe")
    if FileAccess.file_exists(helper) and await _download(root, update):
        var marker := root.path_join("TurnTVPlayer_new.exe.%d.ready" % OS.get_process_id())
        if FileAccess.file_exists(marker):
            DirAccess.remove_absolute(marker)
        var pid := OS.create_process(helper, [str(OS.get_process_id()), update.hash])
        while pid > 0 and OS.is_process_running(pid):
            if FileAccess.file_exists(marker):
                progress.hide()
                restart_ready.emit(marker)
                return
            await get_tree().create_timer(0.1).timeout
    progress.hide()
    OS.alert(UI.text("更新できませんでした。通信状態とフォルダーの書き込み権限を確認してください。"), "TurnTVPlayer")
    queue_free()

func _download(root: String, update: Dictionary) -> bool:
    var staged := root.path_join("TurnTVPlayer_new.exe")
    partial = staged + ".part"
    var http := HTTPRequest.new()
    add_child(http)
    http.timeout = 300
    http.accept_gzip = false
    http.download_file = partial
    var url := "https://github.com/TSUISHI/TurnTV/releases/download/player-v%s/%s" % [update.version, PLAYER]
    if http.request(url, ["User-Agent: TurnTVPlayer"]) != OK:
        return false
    var response: Array = await http.request_completed
    http.queue_free()
    if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
        return false
    if FileAccess.get_sha256(partial) != update.hash:
        return false
    return DirAccess.rename_absolute(partial, staged) == OK

func _exit_tree() -> void:
    if not partial.is_empty() and FileAccess.file_exists(partial):
        DirAccess.remove_absolute(partial)

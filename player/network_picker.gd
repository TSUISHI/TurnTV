extends ConfirmationDialog
## Windows network navigation inside the existing embedded FileDialog.
const UI := preload("res://ui_language.gd")

# Query the same shell folders as Explorer. Keep paths out of command text.
# The child can be cancelled even when a remote machine stops responding.
const QUERY := """
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$path = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([Console]::ReadLine()))
if ($path -and $path.TrimStart([char]92).Contains([char]92)) {
    if ([IO.Directory]::Exists($path)) { [Console]::WriteLine($path) }
    exit
}
$shell = New-Object -ComObject Shell.Application
$folder = if ($path) { $shell.NameSpace($path) } else { $shell.NameSpace(18) }
if (!$folder) { exit 1 }
foreach ($item in $folder.Items()) {
    if ($item.Path.StartsWith(([string][char]92)*2) -and $item.IsFolder) {
        [Console]::WriteLine($item.Path)
    }
}
"""

var picker: FileDialog
var drive: OptionButton
var address := LineEdit.new()
var entries := ItemList.new()
var status := Label.new()
var parent_button := Button.new()
var query := {}
var output := PackedByteArray()
var location := ""
var computers := PackedStringArray()
var poll := Timer.new()
var deadline := 0

func install(dialog: FileDialog) -> void:
    picker = dialog
    picker.add_child(self)
    title = UI.text("ネットワーク")
    exclusive = true
    transient = true
    dialog_hide_on_ok = false
    ok_button_text = UI.text("開く")
    cancel_button_text = UI.text("キャンセル")
    var box := VBoxContainer.new()
    add_child(box)
    var row := HBoxContainer.new()
    box.add_child(row)
    parent_button.text = UI.text("PC一覧")
    parent_button.pressed.connect(_browse.bind(""))
    row.add_child(parent_button)
    address.placeholder_text = r"\\PC\share"
    address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    address.text_submitted.connect(func(_value: String): _open())
    row.add_child(address)
    var refresh := Button.new()
    refresh.text = UI.text("更新")
    refresh.pressed.connect(func(): _browse(location))
    row.add_child(refresh)
    entries.size_flags_vertical = Control.SIZE_EXPAND_FILL
    entries.item_selected.connect(func(i: int): address.text = entries.get_item_text(i))
    entries.item_activated.connect(func(i: int): _browse(entries.get_item_text(i)))
    box.add_child(entries)
    box.add_child(status)
    confirmed.connect(_open)
    visibility_changed.connect(func():
        if not visible:
            _cancel()
    )
    picker.visibility_changed.connect(func():
        if not picker.visible:
            hide()
    )
    poll.wait_time = 0.1
    poll.timeout.connect(_poll)
    add_child(poll)
    # Godot 4.6 rebuilds this selector on directory changes and inserts
    # a disabled Network placeholder only while browsing a UNC directory.
    for option in picker.find_children("*", "OptionButton", true, false):
        if option.item_count == 0 or DirAccess.get_drive_count() == 0 or option.get_item_text(0) != DirAccess.get_drive_name(0):
            continue
        for link in option.item_selected.get_connections():
            var handler: Callable = link.callable
            if handler.get_object() == picker:
                drive = option
                drive.allow_reselect = true
                drive.item_selected.disconnect(handler)
                drive.item_selected.connect(_select.bind(handler))
                drive.get_popup().about_to_popup.connect(_prepare_drives)
                return
    # Keep network browsing accessible if the engine changes the selector.
    picker.add_button("Network", true, "network")
    picker.custom_action.connect(func(action: StringName):
        if action == &"network":
            _show_network()
    )

func _prepare_drives() -> void:
    var count := DirAccess.get_drive_count()
    if drive.item_count == count:
        drive.add_item("Network")
    if drive.item_count > count:
        drive.set_item_disabled(count, false)

func _select(index: int, handler: Callable) -> void:
    if index < DirAccess.get_drive_count():
        handler.call(index)
        return
    if not picker.current_dir.begins_with("//"):
        for i in index:
            if picker.current_dir.to_lower().begins_with(drive.get_item_text(i).to_lower()):
                drive.select(i)
                break
    _show_network()

func _show_network() -> void:
    var current := picker.current_dir.replace("\\", "/")
    if current.begins_with("//"):
        _remember("\\\\" + current.get_slice("/", 2))
    popup_centered(Vector2i(540, 360))
    address.grab_focus()
    _browse("")

func _open() -> void:
    _browse(address.text.strip_edges())

func _remember(host: String) -> void:
    for known in computers:
        if known.nocasecmp_to(host) == 0:
            return
    computers.append(host)

func _browse(path: String) -> void:
    _cancel()
    var parts := path.replace("\\", "/").split("/", false)
    if parts.is_empty():
        path = ""
    else:
        path = "\\\\" + "\\".join(parts)
    var checking := parts.size() >= 2
    if not checking:
        location = path
        entries.clear()
        parent_button.disabled = path.is_empty()
        if path.is_empty():
            for host in computers:
                entries.add_item(host)
    address.text = path
    status.text = UI.text("検索中… 共有パスも入力できます。")
    var shell := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
    query = OS.execute_with_pipe(shell, ["-NoProfile", "-NonInteractive", "-Command", QUERY], false)
    if query.is_empty():
        status.text = UI.text("ネットワークを参照できません。")
        return
    query.stdio.store_line("" if path.is_empty() else Marshalls.raw_to_base64(path.to_utf8_buffer()))
    query.checking = checking
    query.path = path
    deadline = Time.get_ticks_msec() + 45000
    poll.start()

func _poll() -> void:
    var running := OS.is_process_running(query.pid)
    output.append_array(query.stdio.get_buffer(65536))
    query.stderr.get_buffer(4096)
    if running:
        if Time.get_ticks_msec() >= deadline:
            _cancel()
            status.text = UI.text("検索がタイムアウトしました。")
        return
    var checking: bool = query.checking
    var path: String = query.path
    var paths := output.get_string_from_utf8().replace("\r", "").split("\n", false)
    _cancel()
    if checking:
        if path in paths and address.text == path:
            _remember("\\\\" + path.get_slice("\\", 2))
            picker.current_file = ""
            picker.current_dir = path.replace("\\", "/")
            hide()
        else:
            status.text = UI.text("共有フォルダーを開けません。")
        return
    if path.is_empty():
        for host in paths:
            _remember(host)
        paths = computers.duplicate()
    elif not paths.is_empty():
        _remember(path)
    paths.sort()
    entries.clear()
    for item in paths:
        entries.add_item(item)
    status.text = UI.text("一覧にない場合は共有パスを入力してください。")

func _cancel() -> void:
    poll.stop()
    if not query.is_empty() and OS.is_process_running(query.pid):
        OS.kill(query.pid)
    query = {}
    output.clear()

func _exit_tree() -> void:
    if not query.is_empty():
        _cancel()

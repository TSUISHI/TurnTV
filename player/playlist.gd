extends ConfirmationDialog
## Ordered playlist. A channel list and an HLS manifest can both end in .m3u8.

signal play_requested(source: String)
signal current_removed
signal browse_requested

const UI := preload("res://player/ui_language.gd")
const STORE := "user://turntvplayer_playlist.json"
const LIMIT := 16 * 1024 * 1024
var entries: Array[String] = []
var names: Dictionary = {}
var failed: Dictionary = {}
var remove_failed := Button.new()
var current := ""
var last := ""
var items := ItemList.new()
var address := LineEdit.new()
var title_edit := LineEdit.new()
var notice := Label.new()
var download := HTTPRequest.new()
var pending := ""

static func network(source: String) -> bool:
    var lower := source.to_lower()
    return lower.begins_with("https://") or lower.begins_with("http://")

static func channel(source: String) -> bool:
    return network(source) or source.get_extension().to_lower() in ["m3u", "m3u8"]

static func fallback(source: String) -> String:
    if not network(source):
        return source.get_file()
    var host := source.split("://", true, 1)[1].get_slice("/", 0).get_slice("?", 0)
    return host.split("@")[-1]

func _ready() -> void:
    title = UI.text("プレイリスト / IPTV")
    ok_button_text = UI.text("再生")
    cancel_button_text = UI.text("閉じる")
    exclusive = true
    transient = true
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 8)
    add_child(box)
    var row := HBoxContainer.new()
    box.add_child(row)
    address.placeholder_text = UI.text("https://…  配信またはリストのURL")
    address.tooltip_text = UI.text("配信URLはこのPCに保存されます")
    address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(address)
    _button(row, UI.text("URLを再生"), _direct)
    _button(row, UI.text("M3U取得"), _fetch)
    address.text_submitted.connect(func(_text: String): _direct())
    items.size_flags_vertical = Control.SIZE_EXPAND_FILL
    items.custom_minimum_size.y = 120
    items.allow_reselect = true
    box.add_child(items)
    items.item_activated.connect(_activate)
    items.item_selected.connect(func(index: int): title_edit.text = names[entries[index]])
    row = HBoxContainer.new()
    box.add_child(row)
    title_edit.placeholder_text = UI.text("選択した局の名前")
    title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(title_edit)
    _button(row, UI.text("名前変更"), _rename)
    _button(row, "↑", _move.bind(-1))
    _button(row, "↓", _move.bind(1))
    _button(row, UI.text("削除"), _remove)
    _button(row, UI.text("ファイル追加"), func():
        hide()
        browse_requested.emit()
    )
    notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row = HBoxContainer.new()
    box.add_child(row)
    row.add_child(notice)
    remove_failed.tooltip_text = UI.text("✕の項目だけを一覧から削除します。元のファイルは残ります。")
    remove_failed.pressed.connect(_remove_failed)
    row.add_child(remove_failed)
    confirmed.connect(func(): _activate(_selected()))
    download.body_size_limit = LIMIT
    download.timeout = 15
    add_child(download)
    download.request_completed.connect(_downloaded)
    visibility_changed.connect(func():
        if not visible and not pending.is_empty():
            download.cancel_request()
            pending = ""
    )
    if FileAccess.file_exists(STORE):
        var data = JSON.parse_string(FileAccess.get_file_as_string(STORE))
        if data is Dictionary and data.get("items") is Array:
            for entry in data.items:
                if entry is Dictionary and entry.get("path") is String and entry.get("name") is String:
                    add(entry.path, entry.name)
                    if entry.get("failed", false) == true and names.has(entry.path):
                        failed[entry.path] = true
            last = str(data.get("last", ""))

func _button(row: Container, caption: String, action: Callable) -> void:
    var button := Button.new()
    button.text = caption
    button.pressed.connect(action)
    row.add_child(button)

func add(source: String, label := "") -> String:
    if source.is_empty() or names.has(source):
        return source
    entries.append(source)
    names[source] = fallback(source) if label.is_empty() else label
    return source

func save() -> void:
    var records := []
    for source in entries:
        records.append({"path": source, "name": names[source], "failed": failed.has(source)})
    var file := FileAccess.open(STORE + ".tmp", FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify({"items": records, "last": last}))
        file.flush()
        var ok := file.get_error() == OK
        file.close()
        if ok and DirAccess.rename_absolute(STORE + ".tmp", STORE) == OK:
            return
    notice.text = UI.text("プレイリストを保存できませんでした")
    push_warning(notice.text)

func show_list() -> void:
    popup_centered_clamped(Vector2i(720, 490), 0.93)
    _refresh(entries.find(last))
    if entries.is_empty():
        address.grab_focus()
    else:
        items.grab_focus()

func _draw_entry(index: int) -> void:
    var source := entries[index]
    var prefix := "▶ " if source == current else "    "
    if failed.has(source):
        prefix = "✕ "
        items.set_item_custom_fg_color(index, Color("#ff9084"))
    else:
        items.set_item_custom_fg_color(index, items.get_theme_color("font_color"))
    items.set_item_text(index, prefix + ("TV  " if channel(source) else "") + names[source])

func _update_failed_button() -> void:
    remove_failed.disabled = failed.is_empty()
    remove_failed.text = UI.text("✕を一括削除（%d件）") % failed.size()

func mark_failed(source: String, unavailable: bool) -> void:
    if not names.has(source) or failed.has(source) == unavailable:
        return
    if unavailable:
        failed[source] = true
    else:
        failed.erase(source)
    if visible:
        _draw_entry(entries.find(source))
        _update_failed_button()
    save()

func _refresh(index: int) -> void:
    items.clear()
    for i in entries.size():
        items.add_item("")
        _draw_entry(i)
    _update_failed_button()
    get_ok_button().disabled = entries.is_empty()
    title_edit.clear()
    if not entries.is_empty():
        index = clampi(index, 0, entries.size() - 1)
        items.select(index)
        title_edit.text = names[entries[index]]
        items.call_deferred("ensure_current_is_visible")
    notice.text = UI.text("%d 件  ・  自動保存  ・  ダブルクリックで再生") % entries.size()

func _selected() -> int:
    var selection := items.get_selected_items()
    return -1 if selection.is_empty() else selection[0]

func _activate(index: int) -> void:
    if index >= 0 and index < entries.size():
        hide()
        play_requested.emit(entries[index])

func _rename() -> void:
    var i := _selected()
    if i >= 0 and not title_edit.text.strip_edges().is_empty():
        names[entries[i]] = title_edit.text.strip_edges()
        _refresh(i)
        save()

func _move(delta: int) -> void:
    var i := _selected()
    if i >= 0 and i + delta >= 0 and i + delta < entries.size():
        var source := entries.pop_at(i) as String
        entries.insert(i + delta, source)
        _refresh(i + delta)
        save()

func _remove() -> void:
    var i := _selected()
    if i < 0:
        return
    _forget(entries.pop_at(i))
    _refresh(i)
    save()

func _remove_failed() -> void:
    if failed.is_empty():
        return
    var index := _selected()
    var selected := entries[index] if index >= 0 else ""
    entries = entries.filter(func(source: String): return not failed.has(source))
    for source in failed.keys():
        _forget(source)
    _refresh(entries.find(selected) if names.has(selected) else index)
    save()

func _forget(source: String) -> void:
    failed.erase(source)
    names.erase(source)
    if source == current:
        current = ""
        current_removed.emit()
    if source == last:
        last = ""

func channel_cycle(direction: int) -> Array[String]:
    # Snapshot one lap. A channel is tried at most once per arrow press.
    var cycle: Array[String] = []
    var start := entries.find(current)
    for offset in range(1, entries.size() + 1):
        var source := entries[posmod(start + direction * offset, entries.size())]
        if channel(source) and not failed.has(source):
            cycle.append(source)
    return cycle

func step(direction: int, channels_only: bool) -> void:
    var index := entries.find(current if current != "" else last)
    if index < 0 and direction < 0:
        index = 0
    for n in entries.size():
        index = posmod(index + direction, entries.size())
        if not channels_only or channel(entries[index]):
            play_requested.emit(entries[index])
            return

func _direct() -> void:
    var url := address.text.strip_edges()
    if not network(url):
        notice.text = UI.text("HTTP / HTTPS の配信URLを入力してください")
        return
    address.clear()
    hide()
    play_requested.emit(add(url))

func _fetch() -> void:
    if not pending.is_empty():
        return
    var url := address.text.strip_edges()
    if network(url) and download.request(url) == OK:
        pending = url
        notice.text = UI.text("プレイリストを取得中…")
    else:
        notice.text = UI.text("HTTP / HTTPS のリストURLを入力してください")

func _downloaded(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
    var url := pending
    pending = ""
    if url.is_empty():
        return
    if result != HTTPRequest.RESULT_SUCCESS or code != 200:
        notice.text = UI.text("リストを取得できませんでした（HTTP %d）") % code
        return
    var first := import_list(body.get_string_from_utf8(), url)
    if first.is_empty():
        notice.text = UI.text("再生可能なチャンネルがありません")
        return
    address.clear()
    _refresh(entries.find(first))
    save()

static func _name(info: String) -> String:
    var quoted := false
    for i in info.length():
        if info[i] == '"':
            quoted = not quoted
        elif info[i] == "," and not quoted:
            var caption := info.substr(i + 1).strip_edges()
            if not caption.is_empty():
                return caption
            break
    var tag := info.findn('tvg-name="')
    return info.substr(tag + 10).get_slice('"', 0) if tag >= 0 else ""

func import_list(text: String, origin: String) -> String:
    var lines := text.trim_prefix("\ufeff").split("\n", false)
    var remote := network(origin)
    var extended := text.strip_edges().trim_prefix("\ufeff").begins_with("#EXTM3U")
    var base := origin.get_slice("?", 0)
    for raw in lines:
        var tag := raw.strip_edges()
        if tag.begins_with("#EXT-X-TARGETDURATION:") or tag.begins_with("#EXT-X-STREAM-INF:"):
            return add(origin)
    var first := ""
    var label := ""
    for raw in lines:
        var source := raw.strip_edges()
        if source.begins_with("#EXTINF:"):
            label = _name(source)
        elif not source.is_empty() and not source.begins_with("#"):
            if not network(source) and remote and extended and not source.contains(":") and not source.contains("\\"):
                if source.begins_with("//"):
                    source = base.get_slice("/", 0) + source
                elif source.begins_with("/"):
                    source = base.get_slice("/", 0) + "//" + base.get_slice("/", 2) + source
                else:
                    var folder := base.get_base_dir() if base.count("/") > 2 else base
                    source = folder.path_join(source)
            elif not remote and source.is_relative_path() and not source.contains(":"):
                source = origin.get_base_dir().path_join(source).simplify_path()
            if network(source) or (not remote and source.is_absolute_path() and FileAccess.file_exists(source)):
                add(source, label)
                if first.is_empty():
                    first = source
            label = ""
    return first

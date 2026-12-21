extends SceneTree

const UI := preload("res://ui_language.gd")
var failures := 0
var japanese_text := RegEx.new()

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, message: String) -> void:
    if not ok:
        push_error(message)
        failures += 1

func inspect_labels(node: Node) -> void:
    var labels := []
    if node is Button or node is Label or node is LineEdit:
        labels.append(node.text)
    if node is OptionButton:
        for i in node.item_count:
            labels.append(node.get_item_text(i))
    if node is LineEdit:
        labels.append(node.placeholder_text)
    if node is Control:
        labels.append(node.tooltip_text)
    if node is Window:
        labels.append(node.title)
    for label in labels:
        check(japanese_text.search(label) == null, "Untranslated: " + label)
    for child in node.get_children():
        inspect_labels(child)

func run() -> void:
    japanese_text.compile("[ぁ-龯]")
    check(UI.japanese == (OS.get_locale_language() == "ja"), "OS display language")
    var locale := OS.get_cmdline_user_args()[0]
    UI.japanese = UI.is_japanese(locale)
    var ja := locale in ["ja", "ja_JP", "ja-JP"]
    # Build the capture controls without starting desktop capture or loading settings.
    var tv = load("res://main.tscn").instantiate()
    tv._init_param_values()
    tv._build_pipeline()
    tv._build_close_button()
    tv._build_param_panel()
    # Range emits value_changed only inside the tree. Keep desktop capture inactive.
    tv.param_panel.reparent(root, false)
    var opacity = tv.param_controls.reflection_amount
    check(opacity.get_parent().get_child(0).text == ("映り込みの不透明度" if ja else "Reflection Opacity"), "TurnTV reflection label")
    check(is_equal_approx(opacity.value, 0.34), "TurnTV default reflection")
    for amount in [0.0, 0.65, 1.0]:
        opacity.value = amount
        check(is_equal_approx(tv.bezel_material.get_shader_parameter("reflection_amount"), amount), "TurnTV reflection slider")
    tv.param_panel.reparent(tv, false)
    check(tv.close_button.tooltip_text == ("終了" if ja else "Exit"), "TurnTV exit")
    check(tv.param_controls.follow_window.get_parent().get_child(0).text == ("映す範囲をウィンドウに追従" if ja else "Follow Window"), "Window tracking")
    check(tv.param_controls.mask_type.get_item_text(1) == ("スロットマスク" if ja else "Slot Mask"), "TurnTV mask")
    if not ja:
        inspect_labels(tv)
    tv.free()
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    await process_frame
    player.param_panel.show()
    player._show_list()
    await process_frame
    check(player.field_select.get_item_text(0) == ("フィールド順: 自動" if ja else "Field Order: Auto"), "Field order")
    check(player.user_preset_button.text == ("ユーザー" if ja else "User"), "User preset")
    check(player.param_controls.mask_type.get_item_text(1) == ("スロットマスク" if ja else "Slot Mask"), "Mask choices")
    check(player.playlist.title == ("プレイリスト / IPTV" if ja else "Playlist / IPTV"), "IPTV")
    check(player.toolbar.get_combined_minimum_size().x <= 624, "Toolbar width")
    check(player.modebar.get_combined_minimum_size().x <= 624, "Second toolbar width")
    check(player.overlay_controls.get_combined_minimum_size().x <= 616, "Overlay width")
    check(player.param_panel.get_combined_minimum_size().x <= 400, "Picture panel width")
    if not ja:
        inspect_labels(player)
    player.playlist.hide()
    player._set_live(true)
    check(player.navigation[0].text == ("前の局" if ja else "Prev Ch."), "Channel buttons")
    player._set_volume(0.5)
    check(player.command_label.text == ("音量  50%" if ja else "Volume  50%"), "Volume OSD")
    if failures == 0:
        print("PASS: ", locale)
    quit(1 if failures else 0)

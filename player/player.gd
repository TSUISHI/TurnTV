extends "res://main.gd"
## Video front end. Shares TurnTV's complete NTSC/CRT controls and bezel pipeline.

const UPDATE_SESSION := "user://turntvplayer_update.cfg"
const PLAYER_SETTINGS := "user://turntvplayer_settings.json"
const USER_PRESET := "user://turntvplayer_preset.cfg"
const OVERLAY_DELAY_MS := 300
const FIELD_ORDERS := ["auto", "tff", "bff", "progressive"]
const VIDEO_SIZE := Vector2i(560, 420)
const AUDIO_RATE := 48000.0
const MAX_VIDEO_QUEUE := 12
const MAX_AUDIO_QUEUE := 24000
# Startup PCM must not block the decoder before its first picture. Keep this
# separate from the short steady-state playback queue and bound its memory.
const MAX_STARTUP_AUDIO_QUEUE := 1440000

@export_storage var bezel_png: PackedByteArray
var instance := preload("res://player/single_instance.gd").new()
var receiver: RefCounted
var server := TCPServer.new()
var peer: StreamPeerTCP
var decoder_pid := -1
var decoder_started := 0
var token := ""
var authenticated := false
var wire := PackedByteArray()
var pending_header: Dictionary = {}
var video_queue: Array[Dictionary] = []
var audio_queue: Array[Dictionary] = []
var queued_audio := 0
var eof := false
var paused := true
var buffering := false
var foreground_pending := false
var closing := false
var has_audio := false
var audio_finished := false
var movie_path := ""
var duration := 0.0
var position_seconds := 0.0
var seek_origin := 0.0
var clock_started := 0.0
var clock_origin := 0.0
var last_video_pts := 0.0
var fps := 30.0
var field_select: OptionButton
var field_order: String:
    get:
        return FIELD_ORDERS[maxi(0, field_select.selected)]
    set(value):
        field_select.select(maxi(0, FIELD_ORDERS.find(value)))
var loop_enabled := false
var dropped_fields := 0
var current_field := -1
var last_deinterlaced := false
var monitor_select: OptionButton
var picture_area := Control.new()
var picture_offset := Vector2.ZERO
var bezel_margin := 0.0
var picture_pressed := false
var panning := false
var pan_origin := Vector2.ZERO
var picture_click := false
var portrait_aspect := 0.0
var sideways_input := false
const PORTRAIT_MODES := ["auto", "off", "cw", "ccw", "180"]
var preferred_clockwise := true
var display_turn := 0
var decoder_orientation := "auto"
var rotation_disabled := false
var portrait_select: OptionButton
var field_textures: Array[ImageTexture] = [null, null]
var field_material := ShaderMaterial.new()
var audio_player: AudioStreamPlayer
var audio_playback: AudioStreamGeneratorPlayback
var audio_capacity := 0
var submitted_audio := 0
var audio_write_time := 0.0
var audio_clock_origin := 0.0
var preview_mode := false
var preview_pending := false
var first_video_seen := false
var last_progress_ms := 0
var last_progress_position := 0.0
const PLAYBACK_STALL_MS := 30000
var user_preset_button: Button
var save_preset_button: Button
var click_timer: Timer
var screen_check: CheckBox
var deinterlace_check: CheckBox
const SIDEWAYS_MODES := ["auto", "off", "on"]
var sideways_select: OptionButton
var previous_window_mode := Window.MODE_WINDOWED
var windowed_position := Vector2i.ZERO
var windowed_size := Vector2i(840, 730)
var modebar: HBoxContainer
var bottom: VBoxContainer
var toolbar: HBoxContainer
var transport: HBoxContainer
var seek_slider: HSlider
var progress_panel: PanelContainer
var progress_time: Label
var overlay_controls: HBoxContainer
var overlay_play: Button
var overlay_volume: HSlider
var overlay_mute: Button
var overlay_percent: Label
var dragging_volume := false
var progress_until := 0
var command_label: Label
var command_until := 0
var volume_slider: HSlider
var play_button: Button
var status_label: Label
var time_label: Label
const Playlist := preload("res://player/playlist.gd")
var playlist: Playlist
var live := false
var tune_queue: Array[String] = []
var navigation: Array[Button] = []
var dialog: FileDialog
var error_dialog: AcceptDialog
var dragging_seek := false
var volume_value := 0.8
var muted := false

func _bezel_texture() -> Texture2D:
    var image := Image.new()
    if image.load_png_from_buffer(bezel_png) != OK:
        push_error(UI.text("埋め込みベゼル画像を読み込めません。"))
        return null
    return ImageTexture.create_from_image(image)

func _init_param_values() -> void:
    super._init_param_values()
    param_values.bezel_enabled = true
    param_values.reflection_amount = 0.75

func _startup_file() -> String:
    var args := OS.get_cmdline_user_args()
    # Explorer passes the path directly, without the Godot "--" separator.
    if args.is_empty() and OS.has_feature("template"):
        args = OS.get_cmdline_args()
        if not args.is_empty() and args[0].begins_with("-"):
            return ""
    for arg in args:
        if OS.get_name() == "Windows":
            arg = arg.replace("\\", "/")
        if not arg.begins_with("-") and FileAccess.file_exists(arg):
            return ProjectSettings.globalize_path(arg) if not arg.is_absolute_path() else arg
    return ""

func _external_open(path: String) -> void:
    if closing:
        return
    if get_window().mode == Window.MODE_MINIMIZED:
        get_window().mode = Window.MODE_WINDOWED
    if path.is_empty() and (dialog.visible or playlist.visible):
        return
    if path.is_empty():
        DisplayServer.window_move_to_foreground(get_window().get_window_id())
    else:
        open_movie(path)

func _ready() -> void:
    var initial_file := _startup_file()
    if not instance.claim():
        process_mode = Node.PROCESS_MODE_DISABLED
        var delivered := instance.forward(initial_file)
        if not delivered:
            var message := UI.text("起動中のプレーヤーに接続できませんでした。")
            push_error(message)
            if DisplayServer.get_name() != "headless":
                OS.alert(message, "turnTVPlayer")
        get_tree().quit(0 if delivered else 1)
        return
    field_select = OptionButton.new()
    click_timer = Timer.new()
    screen_check = CheckBox.new()
    deinterlace_check = CheckBox.new()
    const EXTENSION := "res://player/native/bin/turntv.gdextension"
    if not ClassDB.class_exists("TurnTVReceiver") and FileAccess.file_exists(EXTENSION):
        GDExtensionManager.load_extension(EXTENSION)
    if ClassDB.class_exists("TurnTVReceiver"):
        receiver = ClassDB.instantiate("TurnTVReceiver")
    else:
        push_warning("TurnTVReceiver unavailable. Using GDScript fallback.")
    get_window().title = "turnTVPlayer"
    get_window().borderless = false
    get_window().min_size = Vector2i(640, 680)
    get_window().size = Vector2i(840, 730)
    get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
    get_window().mode = Window.MODE_WINDOWED
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    canvas_size = VIDEO_SIZE
    capture_rect = Rect2i(Vector2i.ZERO, VIDEO_SIZE)
    _init_param_values()
    param_values["always_on_top"] = false
    _build_pipeline()
    # Clip magnified video at the toolbar boundaries.
    picture_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
    picture_area.clip_contents = true
    add_child(picture_area)
    move_child(picture_area, tv_display.get_index())
    tv_display.reparent(picture_area, false)
    bezel_rect.reparent(picture_area, false)
    field_material.shader = load("res://player/field_lines.gdshader")
    bezel_material.set_shader_parameter("reflection_min_luma", 0.035)
    bezel_material.set_shader_parameter("reflection_outer_darkening", 0.5)
    display_material.shader = load("res://player/player_display.gdshader")
    _build_param_panel("映像調整（右クリックで閉じる）", "動画を開く")
    _build_player_ui()
    # Wait for the second press before changing the playback clock.
    click_timer.one_shot = true
    click_timer.wait_time = 0.4
    click_timer.timeout.connect(toggle_pause)
    add_child(click_timer)
    _load_settings()
    _sync_volume()
    _remember_window()
    _apply_all_params()
    _sync_param_controls()
    _update_tv_layout()
    get_window().size_changed.connect(_update_tv_layout)
    get_window().focus_exited.connect(_cancel_picture_press)
    get_window().files_dropped.connect(_files_dropped)
    get_window().focus_exited.connect(_show_cursor)
    get_tree().auto_accept_quit = false
    get_window().close_requested.connect(_quit_app)
    if "--resume-update" in OS.get_cmdline_user_args():
        call_deferred("_restore_update_session")
    elif OS.has_feature("windows") and OS.has_feature("template") and DisplayServer.get_name() != "headless":
        var updater := preload("res://player/update.gd").new()
        updater.restart_ready.connect(_finish_update)
        add_child(updater)
    if not initial_file.is_empty():
        call_deferred("open_movie", initial_file)

func _build_preset_actions(row: HBoxContainer, options: VBoxContainer) -> void:
    user_preset_button = _button(row, UI.text("ユーザー"), _restore_user_preset)
    user_preset_button.disabled = not FileAccess.file_exists(USER_PRESET)
    user_preset_button.tooltip_text = UI.text("一番下の「プリセットへ保存」で登録した映像設定を呼び出します。")
    save_preset_button = _button(options, UI.text("プリセットへ保存"), _save_user_preset)
    save_preset_button.tooltip_text = UI.text("現在の映像設定で「ユーザー」を上書きします。")

func _save_user_preset() -> void:
    var preset := ConfigFile.new()
    for key in param_controls:
        if key != "always_on_top":
            preset.set_value("video", key, param_values[key])
    preset.set_value("playback", "wide", monitor_select.selected == 1)
    preset.set_value("playback", "deinterlace", deinterlace_check.button_pressed)
    preset.set_value("playback", "portrait_clockwise", preferred_clockwise)
    preset.set_value("playback", "portrait_sideways", SIDEWAYS_MODES[sideways_select.selected])
    preset.set_value("playback", "portrait_mode", PORTRAIT_MODES[portrait_select.selected])
    # Only replace the favorite after the new file has been written.
    var path := ProjectSettings.globalize_path(USER_PRESET)
    var result := preset.save(path + ".tmp")
    if result == OK:
        result = DirAccess.rename_absolute(path + ".tmp", path)
    if result != OK:
        error_dialog.dialog_text = UI.text("プリセットを保存できませんでした。") + error_string(result)
        error_dialog.popup_centered()
        return
    user_preset_button.disabled = false
    save_preset_button.text = UI.text("「ユーザー」に保存しました")
    save_preset_button.disabled = true
    await get_tree().create_timer(1.2).timeout
    save_preset_button.text = UI.text("プリセットへ保存")
    save_preset_button.disabled = false

func _restore_user_preset() -> void:
    var preset := ConfigFile.new()
    if preset.load(USER_PRESET) != OK or not preset.has_section("video"):
        error_dialog.dialog_text = UI.text("ユーザープリセットを読み込めませんでした。")
        error_dialog.popup_centered()
        return
    var values := {}
    for key in param_controls:
        if key != "always_on_top" and preset.has_section_key("video", key):
            values[key] = preset.get_value("video", key)
    _apply_preset(values)
    var old_monitor := monitor_select.selected
    monitor_select.select(int(bool(preset.get_value("playback", "wide", old_monitor == 1))))
    _update_tv_layout()
    var old_mode := portrait_select.selected
    var old_deinterlace := deinterlace_check.button_pressed
    preferred_clockwise = preset.get_value("playback", "portrait_clockwise", preferred_clockwise)
    _restore_sideways_mode(preset.get_value("playback", "portrait_sideways", SIDEWAYS_MODES[sideways_select.selected]))
    var restart := _select_portrait_mode(preset.get_value("playback", "portrait_mode", PORTRAIT_MODES[old_mode]))
    deinterlace_check.set_pressed_no_signal(preset.get_value("playback", "deinterlace", old_deinterlace))
    if decoder_pid > 0 and (restart or old_monitor != monitor_select.selected or old_deinterlace != deinterlace_check.button_pressed):
        seek_to(position_seconds)

func _select_portrait_mode(value: String) -> bool:
    if value == "always": # Presets from v1.2.6 stored the direction separately.
        value = "cw" if preferred_clockwise else "ccw"
    portrait_select.select(maxi(0, PORTRAIT_MODES.find(value)))
    # Only an explicit Off or Auto changes the default for subsequent files.
    # Landscape auto-detection also uses the decoder's "crop" mode.
    var previous := decoder_orientation
    match value:
        "cw", "ccw":
            preferred_clockwise = value == "cw"
            decoder_orientation = "always"
        "180":
            decoder_orientation = "crop"
        _:
            rotation_disabled = value == "off"
            decoder_orientation = "off" if rotation_disabled else "auto"
    sideways_select.disabled = decoder_orientation in ["off", "crop"]
    _apply_crt_rotation()
    return previous != decoder_orientation

func _restore_sideways_mode(value: Variant) -> void:
    # Earlier settings and presets used a checkbox.
    if value is bool:
        value = "on" if value else "off"
    sideways_select.select(maxi(0, SIDEWAYS_MODES.find(value)))

func _choice_option(vbox: VBoxContainer, title: String, choices: Array) -> OptionButton:
    var row := HBoxContainer.new()
    vbox.add_child(row)
    var label := Label.new()
    label.text = UI.text(title)
    row.add_child(label)
    var selector := OptionButton.new()
    selector.focus_mode = Control.FOCUS_NONE
    for choice in choices:
        selector.add_item(UI.text(choice))
    row.add_child(selector)
    return selector

func _build_extra_options(vbox: VBoxContainer) -> void:
    screen_check.text = UI.text("画面全体表示")
    screen_check.tooltip_text = UI.text("ウィンドウ枠と操作バーを隠します。Escで元に戻ります。")
    screen_check.focus_mode = Control.FOCUS_NONE
    screen_check.toggled.connect(_set_screen_only)
    vbox.add_child(screen_check)
    deinterlace_check.text = UI.text("インターレース解除")
    deinterlace_check.tooltip_text = UI.text("各フィールドの欠けたラインを補間し、420pで表示します。")
    deinterlace_check.focus_mode = Control.FOCUS_NONE
    deinterlace_check.toggled.connect(func(_enabled: bool):
        _command(UI.text("インターレース解除 ON") if _enabled else UI.text("インターレース解除 OFF"))
        if decoder_pid > 0:
            seek_to(position_seconds)
    )
    vbox.add_child(deinterlace_check)
    monitor_select = _choice_option(vbox, "モニター", ["4:3（標準）", "16:9（地デジ）"])
    monitor_select.item_selected.connect(func(_index: int):
        _update_tv_layout()
        _save_settings()
        if decoder_pid > 0:
            seek_to(position_seconds)
    )
    portrait_select = _choice_option(vbox, "ブラウン管回転", ["自動判定", "無効", "右90°", "左90°", "180°"])
    portrait_select.item_selected.connect(func(index: int):
        var restart := _select_portrait_mode(PORTRAIT_MODES[index])
        _save_settings()
        if restart and decoder_pid > 0:
            seek_to(position_seconds)
    )
    portrait_select.tooltip_text = UI.text("無効にすると、縦長動画を横向きの走査線で全体表示します。") + "\n" + UI.text("右90°・左90°で選んだ向きは、次回の自動判定でも使われます。")
    sideways_select = _choice_option(vbox, "縦長を横に倒す", ["自動", "無効", "有効"])
    sideways_select.tooltip_text = UI.text("自動では、右90°・左90°を手動で選んだときだけ横倒しにします。")
    sideways_select.item_selected.connect(func(index: int):
        sideways_select.select(index)
        _apply_crt_rotation()
        _save_settings()
    )
    super._build_param_row(vbox, {"name": "interlace_dim", "label": "前フィールドの明るさ",
        "min": 0.0, "max": 1.0, "step": 0.01})
    param_controls.interlace_dim.tooltip_text = UI.text("0で消灯、1で現在のフィールドと同じ明るさ。420i表示時のみ有効です。")

func _build_param_row(vbox: VBoxContainer, definition: Dictionary) -> void:
    if definition["name"] in ["capture_interval", "canvas_width", "canvas_height", "interlace_enabled", "interlace_bob_px", "interlace_dim", "follow_window"]:
        return
    super._build_param_row(vbox, definition)

func _apply_param(param_name: String, value) -> void:
    if param_name in ["capture_interval", "canvas_width", "canvas_height", "interlace_enabled", "interlace_bob_px", "follow_window"]:
        return
    super._apply_param(param_name, value)

func _button(parent: Node, text_value: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = text_value
    button.focus_mode = Control.FOCUS_NONE
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _overlay_style() -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.03, 0.04, 0.06, 0.82)
    style.set_corner_radius_all(6)
    style.content_margin_left = 12
    style.content_margin_right = 12
    style.content_margin_top = 5
    style.content_margin_bottom = 5
    return style

func _command(message: String) -> void:
    command_label.text = message
    command_label.reset_size()
    command_label.show()
    command_until = Time.get_ticks_msec() + 250

func _show_cursor() -> void:
    progress_until = Time.get_ticks_msec() + OVERLAY_DELAY_MS
    if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _update_overlays() -> void:
    var now := Time.get_ticks_msec()
    if command_label.visible and now >= command_until:
        command_label.hide()
    if progress_panel.visible:
        var hovering := progress_panel.get_global_rect().has_point(get_global_mouse_position())
        if (duration <= 0 and not live) or (not dragging_volume and not dragging_seek and not hovering and now >= progress_until):
            progress_panel.hide()
        else:
            progress_time.text = "LIVE" if live else "%s / %s" % [_time_text(seek_slider.value), _time_text(duration)]

    # Share the bar's timeout and keep the pointer available over other controls.
    var hide_cursor := (get_window().mode == Window.MODE_FULLSCREEN and get_window().has_focus()
        and decoder_pid > 0 and (live or duration > 0) and not progress_panel.visible and now >= progress_until
        and not param_panel.visible and not playlist.visible and not dialog.visible and not error_dialog.visible
        and get_viewport().gui_get_hovered_control() == null)
    if hide_cursor and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
        Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
    elif not hide_cursor and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _navigation_button(row: HBoxContainer, seconds: int) -> void:
    var button := _button(row, "", _seek_by.bind(seconds))
    button.set_meta("seconds", seconds)
    navigation.append(button)

func _build_overlay_controls(stack: VBoxContainer) -> void:
    overlay_controls = HBoxContainer.new()
    overlay_controls.alignment = BoxContainer.ALIGNMENT_CENTER
    overlay_controls.add_theme_constant_override("separation", 8)
    stack.add_child(overlay_controls)
    _navigation_button(overlay_controls, -15)
    overlay_play = _button(overlay_controls, "▶", toggle_pause)
    overlay_play.custom_minimum_size.x = 36
    _navigation_button(overlay_controls, 15)
    overlay_mute = _button(overlay_controls, UI.text("消音"), _toggle_mute)
    overlay_volume = HSlider.new()
    overlay_volume.focus_mode = Control.FOCUS_NONE
    overlay_volume.max_value = 1.0
    overlay_volume.step = 0.01
    overlay_volume.custom_minimum_size.x = 130
    overlay_volume.value_changed.connect(_set_volume)
    overlay_volume.drag_started.connect(func(): dragging_volume = true)
    overlay_volume.drag_ended.connect(func(_changed: bool): dragging_volume = false)
    overlay_controls.add_child(overlay_volume)
    overlay_percent = Label.new()
    overlay_percent.custom_minimum_size.x = 46
    overlay_percent.mouse_filter = Control.MOUSE_FILTER_IGNORE
    overlay_controls.add_child(overlay_percent)
    _button(overlay_controls, UI.text("リスト"), _show_list)
    _button(overlay_controls, UI.text("全画面解除"), toggle_fullscreen)

func _sync_volume() -> void:
    audio_player.volume_linear = 0.0 if muted else volume_value
    volume_slider.set_value_no_signal(volume_value)
    overlay_volume.set_value_no_signal(volume_value)
    overlay_mute.text = UI.text("解除") if muted else UI.text("消音")
    overlay_percent.text = "%d%%" % roundi(volume_value * 100)

func _set_volume(value: float) -> void:
    volume_value = clampf(value, 0.0, 1.0)
    muted = false
    _sync_volume()
    _command(UI.text("音量  ") + overlay_percent.text)

func _build_player_ui() -> void:
    toolbar = HBoxContainer.new()
    toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    toolbar.offset_left = 8
    toolbar.offset_top = 6
    toolbar.offset_right = -8
    add_child(toolbar)
    _button(toolbar, UI.text("開く"), enter_select_mode)
    play_button = _button(toolbar, "▶", toggle_pause)
    _button(toolbar, "■", stop_movie)
    _navigation_button(toolbar, -10)
    _navigation_button(toolbar, 10)
    _button(toolbar, UI.text("映像調整"), _toggle_settings)
    _button(toolbar, UI.text("全画面"), toggle_fullscreen)
    modebar = HBoxContainer.new()
    modebar.position = Vector2(8, 42)
    add_child(modebar)
    for item in [UI.text("フィールド順: 自動"), UI.text("上先行 (TFF)"), UI.text("下先行 (BFF)"), UI.text("プログレッシブ")]:
        field_select.add_item(item)
    field_select.focus_mode = Control.FOCUS_NONE
    field_select.item_selected.connect(func(_index: int):
        _command(field_select.text)
        if movie_path != "":
            seek_to(position_seconds)
    )
    modebar.add_child(field_select)
    var loop_check := CheckBox.new()
    loop_check.text = UI.text("リピート")
    loop_check.focus_mode = Control.FOCUS_NONE
    loop_check.toggled.connect(func(on: bool):
        loop_enabled = on
        _command(UI.text("リピート ON") if on else UI.text("リピート OFF"))
    )
    modebar.add_child(loop_check)
    _button(modebar, UI.text("リスト / IPTV"), _show_list).tooltip_text = UI.text("プレイリスト (F9)")

    bottom = VBoxContainer.new()
    bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    bottom.offset_left = 10
    bottom.offset_right = -10
    bottom.offset_top = -76
    bottom.offset_bottom = -6
    add_child(bottom)
    progress_panel = PanelContainer.new()
    progress_panel.add_theme_stylebox_override("panel", _overlay_style())
    progress_panel.hide()
    add_child(progress_panel)
    var stack := VBoxContainer.new()
    progress_panel.add_child(stack)
    var row := HBoxContainer.new()
    stack.add_child(row)
    seek_slider = HSlider.new()
    seek_slider.focus_mode = Control.FOCUS_NONE
    seek_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    seek_slider.custom_minimum_size.y = 24
    seek_slider.scrollable = false
    var played := StyleBoxFlat.new()
    played.bg_color = Color(0.94, 0.96, 1.0)
    played.set_corner_radius_all(3)
    seek_slider.add_theme_stylebox_override("grabber_area", played)
    seek_slider.add_theme_stylebox_override("grabber_area_highlight", played)
    seek_slider.min_value = 0.0
    seek_slider.max_value = 1.0
    seek_slider.step = 0.001
    seek_slider.drag_started.connect(func(): dragging_seek = true)
    seek_slider.drag_ended.connect(func(changed: bool):
        dragging_seek = false
        if changed:
            _command(UI.text("シーク  ") + _time_text(seek_slider.value))
            seek_to(seek_slider.value)
    )
    row.add_child(seek_slider)
    progress_time = Label.new()
    progress_time.add_theme_font_size_override("font_size", 14)
    progress_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_child(progress_time)
    _build_overlay_controls(stack)
    _set_live(false)
    command_label = Label.new()
    command_label.add_theme_stylebox_override("normal", _overlay_style())
    command_label.add_theme_font_size_override("font_size", 20)
    command_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    command_label.hide()
    add_child(command_label)
    transport = HBoxContainer.new()
    bottom.add_child(transport)
    time_label = Label.new()
    time_label.text = "00:00 / 00:00"
    transport.add_child(time_label)
    _button(transport, UI.text("消音"), _toggle_mute)
    volume_slider = HSlider.new()
    volume_slider.focus_mode = Control.FOCUS_NONE
    volume_slider.min_value = 0.0
    volume_slider.max_value = 1.0
    volume_slider.step = 0.01
    volume_slider.value = volume_value
    volume_slider.custom_minimum_size.x = 140
    volume_slider.value_changed.connect(_set_volume)
    transport.add_child(volume_slider)
    status_label = Label.new()
    status_label.text = UI.text("動画を開くか、ファイルをドロップしてください。")
    status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    bottom.add_child(status_label)
    audio_player = AudioStreamPlayer.new()
    add_child(audio_player)
    playlist = Playlist.new()
    playlist.play_requested.connect(_play_entry)
    playlist.current_removed.connect(func():
        stop_movie()
        movie_path = ""
        _set_live(false)
        get_window().title = "turnTVPlayer"
    )
    playlist.browse_requested.connect(enter_select_mode)
    add_child(playlist)
    dialog = FileDialog.new()
    dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
    dialog.access = FileDialog.ACCESS_FILESYSTEM
    dialog.title = UI.text("ファイルを開く")
    dialog.ok_button_text = UI.text("開く")
    dialog.cancel_button_text = UI.text("キャンセル")
    # An embedded modal stays above the video, including in topmost/fullscreen mode.
    dialog.use_native_dialog = false
    dialog.transient = true
    dialog.exclusive = true
    var links := ",*.lnk" if OS.get_name() == "Windows" else ""
    dialog.filters = PackedStringArray([
        "*.m3u,*.m3u8,*.mp4,*.mkv,*.avi,*.mov,*.webm,*.mpg,*.mpeg,*.m2ts,*.mts,*.ts,*.vob,*.ogv,*.wmv,*.m4v,*.flv" + links + ";" + UI.text("動画・プレイリスト"),
        "*.m3u,*.m3u8" + links + ";M3U / IPTV", "*;" + UI.text("すべてのファイル")])
    dialog.files_selected.connect(_files_selected)
    add_child(dialog)
    if OS.get_name() == "Windows":
        preload("res://player/network_picker.gd").new().install(dialog)
    var movies := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
    if not movies.is_empty() and DirAccess.dir_exists_absolute(movies):
        dialog.current_dir = movies
    error_dialog = AcceptDialog.new()
    error_dialog.title = "turnTVPlayer"
    add_child(error_dialog)
    # Keep the parameter panel above the transport and movie.
    move_child(param_panel, get_child_count() - 1)
    param_panel.offset_top = 82
    param_panel.offset_bottom = -100

func enter_select_mode() -> void:
    if closing or dialog.visible or playlist.visible or error_dialog.visible:
        return
    tune_queue.clear()
    click_timer.stop()
    foreground_pending = false
    _show_cursor()
    dialog.title = UI.text("ファイルを開く")
    dialog.popup_centered_ratio(0.8)

func _files_selected(paths: PackedStringArray) -> void:
    for path in paths:
        if OS.get_name() == "Windows" and path.get_extension().to_lower() == "lnk":
            # FileDialog closes after emitting files_selected. Reopen the same
            # picker after that close, without interrupting the current video.
            _follow_shortcut.call_deferred(path)
            return
    _files_dropped(paths)

func _follow_shortcut(path: String) -> void:
    if closing:
        return
    var target := ""
    if receiver != null and receiver.has_method("shortcut_path"):
        target = String(receiver.shortcut_path(path)).replace("\\", "/")
    dialog.current_file = ""
    if target.is_absolute_path() and DirAccess.dir_exists_absolute(target):
        dialog.current_dir = target
    elif target.is_absolute_path() and FileAccess.file_exists(target):
        dialog.current_dir = target.get_base_dir()
        dialog.current_file = target.get_file()
    else:
        enter_select_mode()
        dialog.title = UI.text("ショートカットのリンク先が見つかりません")
        return
    enter_select_mode()

func _show_list() -> void:
    if closing or dialog.visible or playlist.visible or error_dialog.visible:
        return
    tune_queue.clear()
    _show_cursor()
    click_timer.stop()
    foreground_pending = false
    playlist.show_list()

func _files_dropped(paths: PackedStringArray) -> void:
    if closing:
        return
    var first := ""
    for path in paths:
        var source := ""
        if not Playlist.network(path) and path.get_extension().to_lower() in ["m3u", "m3u8"]:
            var file := FileAccess.open(path, FileAccess.READ)
            if file and file.get_length() <= Playlist.LIMIT:
                source = playlist.import_list(file.get_as_text(), path)
        elif not path.is_empty():
            source = playlist.add(path)
        if first.is_empty():
            first = source
    if not first.is_empty():
        _play_entry(first)
    elif not paths.is_empty():
        _command(UI.text("リストを読み込めませんでした"))

func open_movie(path: String) -> void:
    _files_dropped(PackedStringArray([path]))

func _set_live(enabled: bool) -> void:
    live = enabled
    seek_slider.visible = not live
    for button in navigation:
        var seconds: int = button.get_meta("seconds")
        button.text = (UI.text("次の局") if seconds > 0 else UI.text("前の局")) if live else UI.text("%+d秒") % seconds

func _play_entry(path: String, start := 0.0, stay_paused := false) -> void:
    if closing or path.is_empty():
        return
    dialog.hide()
    error_dialog.hide()
    progress_panel.hide()
    dragging_seek = false
    dragging_volume = false
    playlist.hide()
    movie_path = path
    playlist.current = path
    playlist.last = path
    playlist.save()
    _set_live(Playlist.channel(path))
    # Manual rotation belongs to this file. A seek only restarts the decoder.
    if not live:
        _select_portrait_mode("off" if rotation_disabled else "auto")
    get_window().title = "turnTVPlayer — " + playlist.names[path]
    if live:
        _command(playlist.names[path])
    duration = 0.0
    dropped_fields = 0
    _start_decoder(start, stay_paused, true)

func _start_decoder(target: float, remain_paused: bool, foreground_on_start := false) -> void:
    if closing:
        return
    _stop_decoder()
    if live:
        target = 0.0
    foreground_pending = foreground_on_start
    seek_origin = target
    position_seconds = target
    last_video_pts = target
    paused = remain_paused
    buffering = true
    eof = false
    has_audio = false
    audio_finished = false
    submitted_audio = 0
    audio_write_time = target
    audio_clock_origin = target
    preview_mode = remain_paused
    preview_pending = remain_paused
    first_video_seen = false
    last_progress_ms = Time.get_ticks_msec()
    last_progress_position = target
    current_field = -1
    capture_view.material = null
    display_material.set_shader_parameter("has_previous_field", false)
    display_material.set_shader_parameter("actual_interlaced", false)
    var port := 0
    for attempt in range(24):
        port = randi_range(20000, 60000)
        if server.listen(port, "127.0.0.1") == OK:
            break
    if not server.is_listening():
        _fail(UI.text("動画デコーダーとの接続を開始できません。"))
        return
    token = Crypto.new().generate_random_bytes(24).hex_encode()
    var args := PackedStringArray(["--port", str(port), "--token", token,
        "--position", str(target), "--field-order", field_order,
        "--portrait", decoder_orientation, movie_path])
    if monitor_select.selected == 1:
        args.insert(args.size() - 1, "--wide")
    # A paused seek needs no PCM. Resume restarts from the selected PTS with
    # both tracks, avoiding bounded queues waiting for the other stream.
    if remain_paused:
        args.insert(args.size() - 1, "--video-only")
    var threads := OS.get_environment("TURNTVPLAYER_DECODE_THREADS")
    if threads.is_valid_int() and int(threads) >= 0 and int(threads) <= 64:
        args.insert(args.size() - 1, "--decode-threads")
        args.insert(args.size() - 1, threads)
    if deinterlace_check.button_pressed:
        args.insert(args.size() - 1, "--deinterlace")
    var base_dir := OS.get_executable_path().get_base_dir()
    var packaged := base_dir.path_join("turntv_decoder.exe" if OS.get_name() == "Windows" else "turntv_decoder")
    if FileAccess.file_exists(packaged):
        decoder_pid = OS.create_process(packaged, args)
    else:
        var python := OS.get_environment("TURNTVPLAYER_PYTHON")
        if python == "":
            python = "python" if OS.get_name() == "Windows" else "python3"
        args.insert(0, ProjectSettings.globalize_path("res://player/backend/decoder.py"))
        decoder_pid = OS.create_process(python, args)
    decoder_started = Time.get_ticks_msec()
    if decoder_pid < 0:
        _fail(UI.text("デコーダーを起動できません。Python 3.11以降と player/backend/requirements.txt の依存関係をインストールしてください。"))
        return
    status_label.text = UI.text("読み込み中…")
    _update_play_button()

func _stop_decoder() -> void:
    tune_queue.clear()
    foreground_pending = false
    if click_timer != null:
        click_timer.stop()
    if receiver != null:
        receiver.stop()
    if peer != null:
        peer.disconnect_from_host()
        peer = null
    server.stop()
    if decoder_pid > 0 and OS.is_process_running(decoder_pid):
        OS.kill(decoder_pid)
    decoder_pid = -1
    authenticated = false
    wire.clear()
    pending_header.clear()
    video_queue.clear()
    audio_queue.clear()
    queued_audio = 0
    if audio_player != null:
        audio_player.stream_paused = false
        audio_player.stop()
        audio_player.stream = null
    audio_playback = null

func stop_movie() -> void:
    _command(UI.text("停止"))
    progress_panel.hide()
    _stop_decoder()
    buffering = false
    paused = true
    position_seconds = 0.0
    status_label.text = UI.text("停止")
    _update_play_button()

func toggle_pause() -> void:
    click_timer.stop()
    if movie_path == "":
        if playlist.names.has(playlist.last):
            _play_entry(playlist.last)
            return
        enter_select_mode()
        return
    if decoder_pid < 0:
        _start_decoder(0.0 if eof else position_seconds, false, true)
        return
    if paused and preview_mode:
        _start_decoder(position_seconds, false)
        return
    if not paused:
        position_seconds = _clock()
        if not first_video_seen:
            _start_decoder(position_seconds, true)
            return
    paused = not paused
    _command(UI.text("一時停止") if paused else UI.text("再生"))
    if audio_playback != null:
        audio_player.stream_paused = paused
    clock_origin = position_seconds
    clock_started = _now()
    last_progress_ms = Time.get_ticks_msec()
    _update_play_button()

func _update_play_button() -> void:
    play_button.text = "▶" if paused else "Ⅱ"
    overlay_play.text = play_button.text

func _toggle_mute() -> void:
    muted = not muted
    _sync_volume()
    _command(UI.text("消音") if muted else UI.text("消音解除"))

func _tune_next() -> void:
    if tune_queue.is_empty():
        stop_movie()
        status_label.text = UI.text("受信できるチャンネルがありません")
        _command(status_label.text)
        return
    # _play_entry stops the previous decoder and cancels its selection.
    var remaining := tune_queue
    tune_queue = []
    _play_entry(remaining.back())
    if decoder_pid > 0:
        tune_queue = remaining

func _tune_channel(direction: int) -> void:
    # Arrow keys and the Prev/Next buttons share this: skip dead stations for at most one lap.
    tune_queue = playlist.channel_cycle(direction)
    tune_queue.reverse()
    _tune_next()

func _seek_by(seconds: int) -> void:
    if movie_path.is_empty():
        return
    if live:
        _tune_channel(1 if seconds > 0 else -1)
        return
    _command((UI.text("%d秒進む") if seconds > 0 else UI.text("%d秒戻る")) % absi(seconds))
    seek_to(position_seconds + seconds)

func seek_to(target: float) -> void:
    if movie_path == "":
        return
    # A timestamp after the final frame yields EOF with no picture.
    var upper := maxf(duration - 1.0 / fps, 0.0) if duration > 0.0 else maxf(target, 0.0)
    _start_decoder(clampf(target, 0.0, upper), paused)

func _set_screen_only(enabled: bool) -> void:
    _show_cursor()
    click_timer.stop()
    var win := get_window()
    if enabled:
        previous_window_mode = win.mode
        _remember_window()
    param_panel.hide()
    toolbar.visible = not enabled
    modebar.visible = not enabled
    bottom.visible = not enabled
    win.mode = Window.MODE_FULLSCREEN if enabled else previous_window_mode
    _command(UI.text("画面全体表示") if enabled else UI.text("画面全体表示を解除"))
    _update_tv_layout()

func toggle_fullscreen() -> void:
    _show_cursor()
    click_timer.stop()
    if screen_check.button_pressed:
        screen_check.button_pressed = false
        return
    _remember_window()
    get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
    _update_tv_layout()
    _command(UI.text("全画面") if get_window().mode == Window.MODE_FULLSCREEN else UI.text("通常表示"))

func _now() -> float:
    return Time.get_ticks_usec() / 1000000.0

func _clock() -> float:
    if paused or buffering:
        return position_seconds
    if has_audio and not audio_finished and audio_playback != null and submitted_audio > 0:
        var buffered := audio_capacity - audio_playback.get_frames_available()
        var consumed := maxi(0, submitted_audio - buffered)
        return audio_clock_origin + maxf(0.0, consumed / AUDIO_RATE + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency())
    return clock_origin + _now() - clock_started

func _process(delta: float) -> void:
    if closing:
        return
    instance.poll(_external_open)
    _remember_window()
    _receive()
    if buffering:
        # Preserve the opening audio/video: prebuffer PCM under its separate
        # startup bound until the decoder produces the first picture.
        if not video_queue.is_empty():
            buffering = false
            clock_origin = seek_origin
            clock_started = _now()
        elif eof:
            if not _handle_no_picture():
                stop_movie()
            return
    if not buffering and has_audio and audio_playback == null and queued_audio > 0:
        # Video may have started on the wall clock while audio was delayed.
        # Anchor the audio clock here and trim old PCM instead of rewinding.
        position_seconds = _clock()
        audio_clock_origin = position_seconds
        audio_write_time = position_seconds
        _start_audio()
    if preview_pending and not video_queue.is_empty():
        preview_pending = false
        _show_video(video_queue.pop_front())
    if not buffering and not paused and decoder_pid > 0:
        if audio_playback != null and submitted_audio == 0:
            # Trimmed preroll is not playable PCM. Keep the wall clock until
            # real samples have been pushed, otherwise late audio stalls video.
            position_seconds = _clock()
            audio_clock_origin = position_seconds
            audio_write_time = position_seconds
        _pump_audio()
        position_seconds = _clock()
        if position_seconds > last_progress_position + 0.01:
            last_progress_position = position_seconds
            last_progress_ms = Time.get_ticks_msec()
        # Keep the immediate predecessor even when several fields came due.
        var preceding: Dictionary = {}
        var due: Dictionary = {}
        while not video_queue.is_empty() and float(video_queue[0].pts) <= position_seconds + 0.002:
            if not due.is_empty() and int(due.parity) >= 0:
                dropped_fields += 1
            preceding = due
            due = video_queue.pop_front()
        if not due.is_empty():
            _show_video(due, preceding)
            if foreground_pending:
                foreground_pending = false
                _command(playlist.names[movie_path] if live else UI.text("再生"))
                _raise_after_draw(decoder_pid)
        if has_audio and not audio_finished and eof and queued_audio == 0 and audio_playback != null:
            if audio_capacity - audio_playback.get_frames_available() == 0:
                clock_origin = position_seconds
                clock_started = _now()
                audio_finished = true
        var end_time := duration if duration > 0 else last_video_pts + 1.0 / fps
        if eof and video_queue.is_empty() and queued_audio == 0 and position_seconds >= end_time:
            if loop_enabled:
                _start_decoder(0.0, false)
            else:
                if OS.get_environment("TURNTVPLAYER_TRACE") == "1":
                    print("TURNTVPLAYER_EOF position=", position_seconds)
                _stop_decoder()
                paused = true
                position_seconds = end_time
                _update_play_button()
    if decoder_pid > 0 and not paused and Time.get_ticks_msec() - last_progress_ms > PLAYBACK_STALL_MS:
        if _handle_no_picture():
            return
        _fail(UI.text("再生の進行が30秒間停止しました。動画・音声デコーダーまたは音声出力のログを確認してください。"))
    if not paused and not buffering:
        frame_count += delta * 60.0
        signal_material.set_shader_parameter("frame_count", frame_count)
        display_material.set_shader_parameter("frame_count", frame_count)
    if not dragging_seek:
        seek_slider.set_value_no_signal(position_seconds)
    _update_overlays()
    time_label.text = "LIVE" if live else "%s / %s" % [_time_text(position_seconds), _time_text(duration)]

func _raise_after_draw(pid: int) -> void:
    # The drag source may reclaim focus until drop handling has returned.
    await RenderingServer.frame_post_draw
    if not closing and not dialog.visible and not playlist.visible and not error_dialog.visible and decoder_pid == pid and not paused and not buffering:
        DisplayServer.window_move_to_foreground(get_window().get_window_id())

func _receive() -> void:
    if eof:
        return
    if peer == null:
        if server.is_connection_available():
            peer = server.take_connection()
            peer.set_no_delay(true)
            if receiver != null:
                receiver.start(peer)
        elif decoder_pid > 0 and Time.get_ticks_msec() - decoder_started > 15000:
            _fail(UI.text("デコーダーから応答がありません。Python と PyAV / NumPy のインストールを確認してください。"))
        return
    var audio_limit := MAX_STARTUP_AUDIO_QUEUE if buffering else MAX_AUDIO_QUEUE
    if receiver != null:
        while video_queue.size() < MAX_VIDEO_QUEUE and queued_audio < audio_limit:
            var packet: Dictionary = receiver.take()
            if packet.is_empty():
                break
            var data: PackedByteArray = packet.get("data", PackedByteArray())
            packet.erase("data")
            _message(packet, data)
            if peer == null or eof:
                break
        return
    peer.poll()
    # Backpressure bounds memory and pauses the decoder without dropping fields.
    if video_queue.size() >= MAX_VIDEO_QUEUE or queued_audio >= audio_limit:
        return
    var available := peer.get_available_bytes() if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
    if available > 0:
        var result := peer.get_data(mini(available, 1048576))
        if result[0] != OK:
            _fail(UI.text("デコーダーとの通信に失敗しました。"))
            return
        wire.append_array(result[1])
    for iteration in range(32):
        if video_queue.size() >= MAX_VIDEO_QUEUE or queued_audio >= audio_limit:
            break
        if pending_header.is_empty():
            if wire.size() < 4:
                break
            var length := int(wire.decode_u32(0))
            if length <= 0 or length > 4096:
                _fail(UI.text("デコーダーのヘッダーが不正です。"))
                return
            if wire.size() < 4 + length:
                break
            var parsed = JSON.parse_string(wire.slice(4, 4 + length).get_string_from_utf8())
            if not parsed is Dictionary or not parsed.has("bytes"):
                _fail(UI.text("デコーダーのメッセージが不正です。"))
                return
            pending_header = parsed
            wire = wire.slice(4 + length)
        var length := int(pending_header.bytes)
        if length < 0 or length > 1048576:
            _fail(UI.text("デコーダーのデータ長が不正です。"))
            return
        if wire.size() < length:
            break
        var payload := wire.slice(0, length)
        wire = wire.slice(length)
        var header := pending_header
        pending_header = {}
        _message(header, payload)
        if peer == null:
            return
    if peer.get_status() == StreamPeerTCP.STATUS_NONE and not eof and wire.is_empty():
        _fail(UI.text("動画デコーダーが予期せず終了しました。"))

func _message(header: Dictionary, data: PackedByteArray) -> void:
    if not authenticated:
        if header.get("type") != "hello" or header.get("token") != token:
            _fail(UI.text("動画デコーダーの接続認証に失敗しました。"))
            return
        authenticated = true
        return
    match header.get("type", ""):
        "info":
            duration = 0.0 if live else float(header.duration)
            fps = float(header.fps)
            has_audio = bool(header.audio)
            print("turnTVPlayer decoder: video=", header.get("video_codec", "unknown"),
                " audio=", header.get("audio_codec", "none"),
                " threads=", header.get("decode_threads", 0))
            seek_slider.max_value = maxf(1.0, duration)
        "video":
            var parity := int(header.get("parity", -2))
            if parity < -1 or parity > 1 or int(header.height) != (420 if parity == -1 else 210):
                _fail(UI.text("デコーダーのフィールド情報が不正です。"))
                return
            if receiver != null:
                video_queue.append(header)
                return
            if int(header.width) != VIDEO_SIZE.x or int(header.height) not in [210, 420] or data.size() != int(header.width) * int(header.height) * 3:
                _fail(UI.text("デコーダーの映像サイズが不正です。"))
                return
            header["image"] = Image.create_from_data(VIDEO_SIZE.x, int(header.height), false, Image.FORMAT_RGB8, data)
            video_queue.append(header)
        "audio":
            if int(header.samples) * 8 != data.size():
                _fail(UI.text("デコーダーの音声サイズが不正です。"))
                return
            header["pcm"] = data.to_float32_array()
            header["offset"] = 0
            queued_audio += int(header.samples)
            audio_queue.append(header)
        "eof":
            eof = true
        "error":
            if _handle_no_picture():
                return
            match header.get("reason", ""):
                "invalid_media":
                    _fail(UI.text("動画データを読み取れません。形式または破損を確認してください。") + "\n" + playlist.names[movie_path])
                "no_video":
                    _fail(UI.text("動画ストリームがありません。"))
                _:
                    _fail(str(header.message))

func _upload_field(packet: Dictionary) -> void:
    var parity := int(packet.parity)
    if field_textures[parity] == null:
        field_textures[parity] = ImageTexture.create_from_image(packet.image)
    else:
        field_textures[parity].update(packet.image)

func _apply_crt_rotation() -> void:
    var mode: String = PORTRAIT_MODES[portrait_select.selected]
    var reverse := mode == "180"
    display_turn = 0
    if portrait_aspect > 0.0 and decoder_orientation in ["auto", "always"]:
        var direction := 1 if preferred_clockwise else -1
        if sideways_input:
            # Landscape input was never rotated by the decoder.
            display_turn = -direction
        else:
            # The decoder supplies a clockwise raster. Two flips make it CCW.
            reverse = not preferred_clockwise
            var sideways: String = SIDEWAYS_MODES[sideways_select.selected]
            if sideways == "off" or (sideways == "auto" and mode == "auto"):
                display_turn = direction
    capture_view.flip_h = reverse
    capture_view.flip_v = reverse
    display_material.set_shader_parameter("portrait_turn", display_turn)
    _update_field_parity()
    _update_tv_layout()
    if paused and first_video_seen and movie_path != "":
        _update_video_status()

func _update_field_parity() -> void:
    # Reversing an even-height raster also exchanges odd and even lines.
    var parity := maxi(0, current_field) ^ int(capture_view.flip_v)
    display_material.set_shader_parameter("field_parity", parity)

func _show_video(packet: Dictionary, preceding: Dictionary = {}) -> void:
    var aspect := float(packet.get("portrait_aspect", 0.0))
    if not first_video_seen:
        first_video_seen = true
        # Reuse the opening decision on seek, resume and loop, keeping Auto in the UI.
        if not live and decoder_orientation == "auto":
            decoder_orientation = "always" if aspect > 0.0 else "crop"
        tune_queue.clear()
        playlist.mark_failed(movie_path, false)
        if OS.get_environment("TURNTVPLAYER_TRACE") == "1":
            print("TURNTVPLAYER_FIRST_VIDEO pts=", packet.pts)
    var previous := current_field if preceding.is_empty() else int(preceding.parity)
    var sideways := bool(packet.get("sideways", false))
    if aspect != portrait_aspect or sideways != sideways_input:
        portrait_aspect = aspect
        sideways_input = sideways
        previous = -1
        _apply_crt_rotation()
    current_field = int(packet.parity)
    var has_previous := current_field >= 0 and previous == (current_field ^ 1)
    if current_field >= 0:
        if has_previous and not preceding.is_empty():
            _upload_field(preceding)
        _upload_field(packet)
        capture_texture = field_textures[current_field]
        if has_previous:
            field_material.set_shader_parameter("previous_field", field_textures[previous])
            field_material.set_shader_parameter("current_parity", current_field)
    elif capture_texture == null or capture_texture.get_height() != VIDEO_SIZE.y:
        capture_texture = ImageTexture.create_from_image(packet.image)
    else:
        capture_texture.update(packet.image)
    capture_view.texture = capture_texture
    capture_view.material = field_material if has_previous else null
    display_material.set_shader_parameter("has_previous_field", has_previous)
    last_video_pts = float(packet.pts)
    display_material.set_shader_parameter("actual_interlaced", current_field >= 0)
    _update_field_parity()
    last_deinterlaced = packet.get("deinterlaced", false)
    _update_video_status()

func _update_video_status() -> void:
    var mode_text := "420i / %.2f fields/s" % (fps * 2.0) if current_field >= 0 else "420p / %.2f fps" % fps
    if last_deinterlaced:
        mode_text = UI.text("420p / %.2f fps（解除）") % (fps * 2.0)
    var status_format := UI.text("%s — %s / 中央16:9") if monitor_select.selected == 1 else UI.text("%s — %s / 中央4:3")
    if portrait_aspect > 0.0:
        status_format = UI.text("%s — %s / 縦長") if _is_upright() else UI.text("%s — %s / 横倒し")
    status_label.text = status_format % [playlist.names[movie_path], mode_text]
    var refresh := DisplayServer.screen_get_refresh_rate(get_window().current_screen)
    if current_field >= 0 and refresh > 0 and refresh + 0.1 < fps * 2.0:
        status_label.text += UI.text(" / ディスプレイのリフレッシュレートが不足")
    if dropped_fields > 0:
        status_label.text += UI.text(" / 表示遅延による省略: %dフィールド") % dropped_fields

func _start_audio() -> void:
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = AUDIO_RATE
    generator.buffer_length = 0.5
    audio_player.stream = generator
    audio_player.volume_linear = 0.0 if muted else volume_value
    audio_player.play()
    audio_playback = audio_player.get_stream_playback()
    audio_capacity = audio_playback.get_frames_available()
    audio_player.stream_paused = paused
    _pump_audio()

func _pump_audio() -> void:
    if audio_playback == null:
        return
    for iteration in range(32):
        var count := mini(1024, mini(audio_playback.get_frames_available(), 5760 - (audio_capacity - audio_playback.get_frames_available())))
        if count <= 0 or audio_queue.is_empty():
            break
        var chunk: Dictionary = audio_queue[0]
        var offset := int(chunk.offset)
        var chunk_time := float(chunk.pts) + offset / AUDIO_RATE
        var gap := int(round((chunk_time - audio_write_time) * AUDIO_RATE))
        var samples := PackedVector2Array()
        if gap > 0:
            count = mini(count, gap)
            samples.resize(count) # Preserve initial audio offsets and timestamp gaps.
        else:
            if gap < 0:
                var skip := mini(-gap, int(chunk.samples) - offset)
                offset += skip
                queued_audio -= skip
            count = mini(count, int(chunk.samples) - offset)
            samples.resize(count)
            var pcm: PackedFloat32Array = chunk.pcm
            for index in range(count):
                samples[index] = Vector2(pcm[(offset + index) * 2], pcm[(offset + index) * 2 + 1])
            offset += count
            queued_audio -= count
            chunk.offset = offset
            if offset >= int(chunk.samples):
                audio_queue.pop_front()
        if count > 0:
            audio_playback.push_buffer(samples)
            submitted_audio += count
            audio_write_time += count / AUDIO_RATE

func _time_text(value: float) -> String:
    var seconds := maxi(0, int(value))
    return "%02d:%02d:%02d" % [seconds / 3600, (seconds / 60) % 60, seconds % 60] if seconds >= 3600 else "%02d:%02d" % [seconds / 60, seconds % 60]

func _is_upright() -> bool:
    return portrait_aspect > 0.0 and (decoder_orientation == "off" or display_turn != 0)

func _update_tv_layout() -> void:
    if tv_display == null or bezel_rect == null:
        return
    var win_size := Vector2(get_window().size)
    var view_area := Rect2(Vector2(0, 82), Vector2(win_size.x, maxf(1.0, win_size.y - 164)))
    if screen_check.button_pressed:
        view_area = Rect2(Vector2.ZERO, win_size)
    bezel_margin = clampf(minf(view_area.size.x, view_area.size.y) * 0.06, 8.0, 160.0) if bool(param_values.get("bezel_enabled", false)) else 0.0
    var inset := 0.0 if screen_check.button_pressed and bezel_margin == 0.0 else bezel_margin + 4.0
    var available := (view_area.size - Vector2.ONE * inset * 2.0).max(Vector2.ONE)
    picture_area.position = view_area.position
    picture_area.size = view_area.size
    # RF always samples 560x420. Expand anamorphic video only at the CRT output.
    var display_size := Vector2(16, 9) if monitor_select.selected == 1 else Vector2(4, 3)
    if portrait_aspect > 0.0:
        display_size = Vector2(portrait_aspect, 1.0) if _is_upright() else Vector2(1.0, portrait_aspect)
    tv_display.size = display_size * minf(available.x / display_size.x, available.y / display_size.y) * zoom
    # Leave a grab area visible even after a window resize or zoom change.
    var limit := (view_area.size + tv_display.size) * 0.5 - tv_display.size.min(Vector2(32, 32))
    picture_offset = picture_offset.clamp(-limit, limit)
    tv_display.position = (view_area.size - tv_display.size) * 0.5 + picture_offset
    var screen := tv_display.get_global_rect()
    var visible_screen := screen.intersection(view_area)
    if progress_panel != null:
        overlay_controls.visible = screen_check.button_pressed or get_window().mode == Window.MODE_FULLSCREEN
        var bar_height := 74.0 if overlay_controls.visible else 36.0
        var bar_width := clampf((view_area.size.x if _is_upright() else visible_screen.size.x) - 24, 400, 1100)
        progress_panel.size = Vector2(bar_width, bar_height)
        progress_panel.position = Vector2(view_area.get_center().x - progress_panel.size.x * 0.5,
            maxf(view_area.position.y, visible_screen.end.y - bar_height - 12))
        command_label.position = visible_screen.position + Vector2(12, 12)
    capture_view.size = Vector2(VIDEO_SIZE)
    capture_view.position = Vector2.ZERO
    capture_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    # The reflection shader samples in window coordinates inside the clip.
    bezel_rect.position = -view_area.position
    bezel_rect.size = win_size
    var raster_size := Vector2(tv_display.size.y, tv_display.size.x) if display_turn != 0 else tv_display.size
    display_material.set_shader_parameter("output_size", raster_size)
    bezel_material.set_shader_parameter("window_size", win_size)
    bezel_material.set_shader_parameter("screen_rect", Vector4(screen.position.x / win_size.x, screen.position.y / win_size.y, tv_display.size.x / win_size.x, tv_display.size.y / win_size.y))
    bezel_material.set_shader_parameter("carbon_distance_px", maxf(0, bezel_margin - 4.0))

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)

func _cancel_picture_press() -> void:
    picture_pressed = false
    panning = false

func _input(event: InputEvent) -> void:
    if closing or progress_panel == null:
        return
    # Start only on unhandled presses, then track across controls and the bezel.
    if picture_pressed:
        if event is InputEventMouseMotion:
            _show_cursor()
            var delta: Vector2 = event.position - press_pos
            if panning or delta.length() > CLICK_MOVE_THRESHOLD:
                panning = true
                picture_offset = pan_origin + delta
                _update_tv_layout()
                get_viewport().set_input_as_handled()
                return
        elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
            if not panning and picture_click and movie_path != "":
                click_timer.start()
            _cancel_picture_press()
            get_viewport().set_input_as_handled()
            return
    if event is InputEventMouseMotion and event.relative != Vector2.ZERO:
        _show_cursor()
        if (live or duration > 0) and tv_display.get_global_rect().has_point(event.position):
            progress_panel.show()
    if not event is InputEventKey or not event.pressed or event.alt_pressed or event.meta_pressed:
        return
    if dialog.visible or playlist.visible or error_dialog.visible:
        return
    match event.keycode:
        KEY_F9:
            if not event.echo:
                _show_list()
        KEY_PAGEUP, KEY_PAGEDOWN:
            if not event.echo:
                playlist.step(1 if event.keycode == KEY_PAGEDOWN else -1, false)
        KEY_UP, KEY_DOWN:
            if event.ctrl_pressed or event.shift_pressed:
                return
            var step := 0.03 if event.keycode == KEY_UP else -0.03
            _set_volume(volume_value + step)
        KEY_LEFT, KEY_RIGHT:
            if live and not event.echo:
                _tune_channel(1 if event.keycode == KEY_RIGHT else -1)
            elif not event.echo:
                var seconds := 60 if event.ctrl_pressed else 15
                if event.shift_pressed:
                    seconds = 600 if event.ctrl_pressed else 180
                _seek_by(seconds if event.keycode == KEY_RIGHT else -seconds)
        _:
            return
    get_viewport().set_input_as_handled()

func _toggle_settings() -> void:
    _show_cursor()
    param_panel.visible = not param_panel.visible
    _command(UI.text("映像調整") if param_panel.visible else UI.text("映像調整を閉じる"))

func _unhandled_input(event: InputEvent) -> void:
    if closing or dialog.visible or playlist.visible or error_dialog.visible:
        return
    if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
        if not picture_area.get_global_rect().has_point(event.position) or (param_panel.visible and param_panel.get_global_rect().has_point(event.position)):
            return
        zoom = clampf(zoom * ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else zoom / ZOOM_STEP, ZOOM_MIN, ZOOM_MAX)
        _update_tv_layout()
        _command("%d%%" % roundi(zoom * 100))
        get_viewport().set_input_as_handled()
        return
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
        var screen := tv_display.get_global_rect()
        if not screen.grow(bezel_margin).intersection(picture_area.get_global_rect()).has_point(event.position):
            return
        if param_panel.visible and param_panel.get_global_rect().has_point(event.position):
            return
        get_viewport().set_input_as_handled()
        click_timer.stop()
        picture_click = screen.has_point(event.position)
        if event.double_click and picture_click:
            if screen_check.button_pressed or get_window().mode == Window.MODE_FULLSCREEN:
                toggle_fullscreen()
            else:
                screen_check.button_pressed = true
        else:
            picture_pressed = true
            press_pos = event.position
            pan_origin = picture_offset
        return
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
        _toggle_settings()
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_0, KEY_KP_0:
            _cancel_picture_press()
            zoom = 1.0
            picture_offset = Vector2.ZERO
            _update_tv_layout()
            _command("100%")
            get_viewport().set_input_as_handled()
        KEY_SPACE: toggle_pause()
        KEY_F11: toggle_fullscreen()
        KEY_ESCAPE:
            if screen_check.button_pressed or get_window().mode == Window.MODE_FULLSCREEN:
                toggle_fullscreen()
            else:
                param_panel.hide()
        KEY_O:
            if event.ctrl_pressed:
                enter_select_mode()
        KEY_M: _toggle_mute()

func _handle_no_picture() -> bool:
    # A failed seek or an interruption after playback started is not a dead entry.
    if not closing and not first_video_seen and not preview_mode and seek_origin == 0.0:
        playlist.mark_failed(movie_path, true)
        if not tune_queue.is_empty():
            tune_queue.pop_back()
            _tune_next()
            return true
    return false

func _fail(message: String) -> void:
    if closing:
        return
    _stop_decoder()
    buffering = false
    paused = true
    _update_play_button()
    status_label.text = UI.text("再生できません: ") + message
    error_dialog.dialog_text = message
    if live:
        _command(UI.text("受信できません  ") + playlist.names[movie_path])
        return
    if not dialog.visible and not playlist.visible:
        error_dialog.popup_centered(Vector2i(600, 160))
    push_error(message)

func _remember_window() -> void:
    var win := get_window()
    if win.mode == Window.MODE_WINDOWED:
        windowed_position = win.position
        windowed_size = win.size

func _restore_position(saved: Vector2i) -> void:
    var win := get_window()
    # Keep negative desktop coordinates if the title bar is still reachable.
    var decoration := win.position - win.get_position_with_decorations()
    var title := Rect2i(saved - decoration, Vector2i(win.size.x, maxi(1, decoration.y)))
    for screen in DisplayServer.get_screen_count():
        var visible := DisplayServer.screen_get_usable_rect(screen).intersection(title)
        if visible.size.x >= 96 and visible.size.y >= mini(12, title.size.y):
            win.position = saved
            return
    var area := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
    if area.has_area():
        win.position = area.position + ((area.size - win.size).max(Vector2i.ZERO) / 2).max(decoration)

func _save_settings() -> void:
    _write_player_settings()

func _write_player_settings() -> bool:
    if not instance.server.is_listening():
        return false
    var file := FileAccess.open(PLAYER_SETTINGS, FileAccess.WRITE)
    if file:
        _remember_window()
        file.store_string(JSON.stringify({"version": 2, "params": param_values, "volume": volume_value,
            "wide": monitor_select.selected == 1, "zoom": zoom,
            "field_order": field_order, "deinterlace": deinterlace_check.button_pressed,
            "portrait_clockwise": preferred_clockwise,
            "portrait_sideways": SIDEWAYS_MODES[sideways_select.selected],
            "portrait_mode": "off" if rotation_disabled else "auto",
            "window_position": [windowed_position.x, windowed_position.y],
            "window_size": [windowed_size.x, windowed_size.y]}, "  "))
        file.flush()
        return file.get_error() == OK
    return false

func _load_settings() -> void:
    if not FileAccess.file_exists(PLAYER_SETTINGS):
        return
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(PLAYER_SETTINGS))
    if not parsed is Dictionary:
        return
    monitor_select.select(int(bool(parsed.get("wide", false))))
    zoom = clampf(float(parsed.get("zoom", 1.0)), ZOOM_MIN, ZOOM_MAX)
    field_order = str(parsed.get("field_order", "auto"))
    deinterlace_check.set_pressed_no_signal(bool(parsed.get("deinterlace", false)))
    preferred_clockwise = bool(parsed.get("portrait_clockwise", true))
    _restore_sideways_mode(parsed.get("portrait_sideways", "auto"))
    var saved_mode := str(parsed.get("portrait_mode", "auto"))
    _select_portrait_mode("off" if parsed.get("rotation_disabled", saved_mode == "off") else "auto")
    var values = parsed.get("params", {})
    if values is Dictionary:
        for definition in PARAM_DEFS:
            var name_value: String = definition.get("name", "")
            if name_value == "bezel_enabled" and int(parsed.get("version", 1)) < 2:
                continue
            if values.has(name_value):
                param_values[name_value] = values[name_value]
    volume_value = clampf(float(parsed.get("volume", 0.8)), 0, 1)
    var window_size = parsed.get("window_size", [])
    if window_size is Array and window_size.size() == 2:
        get_window().size = Vector2i(maxi(640, int(window_size[0])), maxi(680, int(window_size[1])))
    var position_array = parsed.get("window_position", [])
    if position_array is Array and position_array.size() == 2:
        _restore_position(Vector2i(int(position_array[0]), int(position_array[1])))

func _finish_update(marker: String) -> void:
    if closing:
        return
    var state := ConfigFile.new()
    state.set_value("session", "path", movie_path)
    state.set_value("session", "position", position_seconds)
    state.set_value("session", "paused", paused)
    state.set_value("session", "offset", picture_offset)
    playlist.save()
    if not _write_player_settings() or state.save(UPDATE_SESSION) != OK or DirAccess.remove_absolute(marker) != OK:
        OS.alert(UI.text("更新のための再生状態を保存できませんでした。"), "TurnTVPlayer")
        return
    _quit_app(true)

func _restore_update_session() -> void:
    var state := ConfigFile.new()
    if state.load(UPDATE_SESSION) != OK:
        return
    DirAccess.remove_absolute(UPDATE_SESSION)
    picture_offset = state.get_value("session", "offset", Vector2.ZERO)
    _update_tv_layout()
    var path: String = state.get_value("session", "path", "")
    if playlist.names.has(path):
        _play_entry(path, state.get_value("session", "position", 0.0), state.get_value("session", "paused", false))

func _quit_app(settings_saved := false) -> void:
    if closing:
        return
    closing = true
    playlist.hide()
    dialog.hide()
    error_dialog.hide()
    if not settings_saved:
        _save_settings()
    var drain_audio := audio_playback != null
    _stop_decoder()
    if drain_audio:
        # Let the audio mixer release the stopped stream before engine teardown.
        await get_tree().create_timer(0.1).timeout
    get_tree().quit()

func _exit_tree() -> void:
    closing = true
    _show_cursor()
    _stop_decoder()

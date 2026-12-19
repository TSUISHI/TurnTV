extends SceneTree
## Pass a 1400-second, 2 fps test clip. Use a real display for overlay checks.
var player
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, message: String) -> void:
    if not ok:
        push_error(message)
        failures += 1

func press(code: Key, ctrl := false, shift := false) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = true
    event.ctrl_pressed = ctrl
    event.shift_pressed = shift
    root.push_input(event, true)

func mouse_button(point: Vector2, down: bool) -> void:
    var event := InputEventMouseButton.new()
    event.position = point
    event.global_position = point
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = down
    event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
    root.push_input(event, true)

func click(control: Control) -> void:
    var point := control.get_global_rect().get_center()
    mouse_button(point, true)
    mouse_button(point, false)

func drag(slider: HSlider, fraction: float) -> void:
    var rect := slider.get_global_rect()
    var start := rect.get_center()
    var end := start + Vector2(rect.size.x * (fraction - 0.5), 0)
    mouse_button(start, true)
    var move := InputEventMouseMotion.new()
    move.position = end
    move.relative = end - start
    move.button_mask = MOUSE_BUTTON_MASK_LEFT
    root.push_input(move, true)
    mouse_button(end, false)

func wait_for_video() -> void:
    var deadline := Time.get_ticks_msec() + 20000
    while player.buffering and Time.get_ticks_msec() < deadline:
        await create_timer(0.03).timeout
    check(not player.buffering and not player.error_dialog.visible, "decoder timeout at %s: %s" % [player.position_seconds, player.status_label.text])

func run() -> void:
    player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    await process_frame
    await wait_for_video()
    if not player.paused:
        player.toggle_pause()
    player.seek_to(700.0)
    await wait_for_video()
    for combo in range(4):
        for direction in [1, -1]:
            var target: float = player.position_seconds + direction * [15, 60, 180, 600][combo]
            press(KEY_RIGHT if direction == 1 else KEY_LEFT, bool(combo & 1), bool(combo & 2))
            check(player.command_label.visible, "missing seek command")
            await wait_for_video()
            print("seek ", target, " -> ", player.last_video_pts)
            check(player.paused and absf(player.last_video_pts - target) < 0.01, "wrong seek position")
    player.volume_slider.value = 0.5
    press(KEY_UP)
    check(is_equal_approx(player.volume_value, 0.53), "up")
    press(KEY_DOWN)
    check(is_equal_approx(player.volume_value, 0.5), "down")
    for fullscreen in [false, true]:
        player.screen_check.button_pressed = fullscreen
        await create_timer(0.4).timeout
        var motion := InputEventMouseMotion.new()
        motion.position = player.tv_display.get_global_rect().get_center()
        motion.relative = Vector2(12, 10)
        root.push_input(motion, true)
        press(KEY_UP)
        await create_timer(0.08).timeout
        check(player.progress_panel.visible and player.command_label.visible, "missing overlays")
        check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "motion restores cursor")
        if OS.get_environment("TURNTV_TEST_SCREENSHOTS") == "1":
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("res://build/progress_%s.png" % fullscreen)
        # Live mouse movement during the test can extend the shared timeout.
        var deadline := Time.get_ticks_msec() + 3000
        while player.progress_panel.visible and Time.get_ticks_msec() < deadline:
            await process_frame
        check(not player.progress_panel.visible and not player.command_label.visible, "overlays did not hide")
        check((Input.mouse_mode == Input.MOUSE_MODE_HIDDEN) == fullscreen, "cursor follows fullscreen overlay")
    var motion := InputEventMouseMotion.new()
    motion.position = player.tv_display.get_global_rect().get_center()
    motion.relative = Vector2(4, 0)
    root.push_input(motion, true)
    await create_timer(0.08).timeout
    check(player.overlay_controls.is_visible_in_tree(), "full screen controls")
    check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "fullscreen cursor did not return")
    click(player.overlay_play)
    check(not player.paused, "overlay play")
    click(player.overlay_play)
    check(player.paused, "overlay pause")
    click(player.overlay_mute)
    check(player.muted, "overlay mute")
    drag(player.overlay_volume, 0.75)
    check(not player.muted and player.volume_value > 0.7, "overlay volume")
    drag(player.seek_slider, 0.25)
    check(player.seek_origin < 400 and player.seek_origin > 300, "overlay seek")
    await wait_for_video()
    check(player.paused, "slider must not toggle playback")
    player._toggle_settings()
    await create_timer(0.4).timeout
    check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "settings need visible cursor")
    player._toggle_settings()
    player.toggle_fullscreen()
    check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "windowed cursor")
    player.stop_movie()
    player.queue_free()
    await create_timer(0.2).timeout
    if failures == 0:
        print("PASS: seek, volume, overlays")
    quit(1 if failures else 0)

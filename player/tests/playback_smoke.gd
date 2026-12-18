extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(condition: bool, message: String) -> void:
    if not condition:
        push_error("FAIL: " + message)
        failures += 1

func click_at(point: Vector2, double_click := false) -> void:
    for down in [true, false]:
        var event := InputEventMouseButton.new()
        event.position = point
        event.button_index = MOUSE_BUTTON_LEFT
        event.pressed = down
        event.double_click = double_click and down
        root.push_input(event, true)

func run() -> void:
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    player.field_order = "auto"
    player.deinterlace_check.set_pressed_no_signal(false)
    if OS.get_environment("TURNTV_REQUIRE_NATIVE") == "1":
        check(player.receiver != null, "native receiver loaded")
    var texture: Texture2D = player.bezel_material.get_shader_parameter("bezel_texture")
    check(texture != null and texture.get_size() == Vector2(1148, 860), "embedded bezel")
    player.param_controls.reflection_amount.value = 0.0
    check(player.bezel_material.get_shader_parameter("reflection_amount") == 0.0, "reflection off")
    player.param_controls.reflection_amount.value = 0.75
    check(player.bezel_material.get_shader_parameter("reflection_amount") == 0.75, "reflection slider")
    var timeout := Time.get_ticks_msec() + 12000
    while player.current_field < 0 and Time.get_ticks_msec() < timeout:
        await create_timer(0.03).timeout
    check(player.current_field >= 0, "interlaced movie opened")
    check(player.canvas_size == Vector2i(560, 420), "fixed 560x420 raster")
    check(player.capture_texture.get_height() == 210, "actual half-height field data")
    check(not player.error_dialog.visible, "decoder startup succeeded")
    await create_timer(0.3).timeout
    check(player.position_seconds > 0.1, "audio master clock advanced")
    click_at(player.tv_display.get_global_rect().get_center())
    await create_timer(0.5).timeout
    check(player.paused, "single click pauses")
    var frozen: float = player.position_seconds
    var parity: int = player.current_field
    await create_timer(0.2).timeout
    check(abs(player.position_seconds - frozen) < 0.001, "pause freezes media clock")
    check(player.current_field == parity, "pause freezes actual field")
    player.seek_to(0.8)
    timeout = Time.get_ticks_msec() + 10000
    while player.buffering and Time.get_ticks_msec() < timeout:
        await create_timer(0.03).timeout
    check(player.paused, "seek preserves pause")
    check(player.last_video_pts >= 0.8 and player.last_video_pts < 0.85, "accurate field seek")
    for enabled in [true, false]:
        player.deinterlace_check.button_pressed = enabled
        timeout = Time.get_ticks_msec() + 10000
        while player.buffering and Time.get_ticks_msec() < timeout:
            await create_timer(0.03).timeout
        check(player.paused and abs(player.position_seconds - 0.8) < 0.001, "option preserves pause and time")
        check(player.capture_texture.get_height() == (420 if enabled else 210), "deinterlace output height")
        check(player.display_material.get_shader_parameter("actual_interlaced") != enabled, "field mask")
    click_at(player.tv_display.get_global_rect().get_center())
    await create_timer(0.1).timeout
    click_at(player.tv_display.get_global_rect().get_center(), true)
    await create_timer(0.5).timeout
    check(player.paused, "double click preserves pause")
    check(not player.toolbar.visible and not player.modebar.visible and not player.bottom.visible, "hide controls")
    click_at(player.tv_display.get_global_rect().get_center())
    click_at(player.tv_display.get_global_rect().get_center(), true)
    check(player.toolbar.visible and player.modebar.visible and player.bottom.visible, "restore controls")
    player._apply_param("bezel_enabled", true)
    check(player.bezel_rect.visible, "inherited reflective bezel")
    player._apply_preset(player.PRESET_CRT_STUDIO)
    check(player.param_values.bezel_enabled, "preset preserves bezel")
    click_at(player.tv_display.get_global_rect().get_center())
    await create_timer(0.5).timeout
    check(not player.paused, "single click resumes")
    timeout = Time.get_ticks_msec() + 10000
    while player.decoder_pid > 0 and Time.get_ticks_msec() < timeout:
        await create_timer(0.03).timeout
    if player.decoder_pid > 0:
        print("EOF diagnostics: ", player.eof, " pos=", player.position_seconds, " duration=", player.duration, " vq=", player.video_queue.size(), " aq=", player.queued_audio, " submitted=", player.submitted_audio, " capacity=", player.audio_capacity, " available=", player.audio_playback.get_frames_available() if player.audio_playback else -1)
    check(player.decoder_pid < 0 and player.paused, "clean end of playback")
    check(not player.error_dialog.visible, "no decoder errors")
    click_at(player.tv_display.get_global_rect().get_center())
    await create_timer(0.5).timeout
    check(not player.paused, "single click resumes")
    timeout = Time.get_ticks_msec() + 10000
    while player.buffering and Time.get_ticks_msec() < timeout:
        await create_timer(0.03).timeout
    await create_timer(0.15).timeout
    check(not player.paused and player.position_seconds < 1.0, "play after EOF restarts from beginning")
    player.stop_movie()
    check(player.paused and player.position_seconds == 0.0, "stop clears transport")
    if failures == 0:
        print("PASS: 420i playback, audio clock, pause, timestamp seek, bezel, preset, EOF")
    player.queue_free()
    await create_timer(0.2).timeout
    quit(1 if failures > 0 else 0)

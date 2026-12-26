extends SceneTree
## Render with a real graphics driver. Run without --headless or a movie argument.
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func packet(parity: int, color: Color) -> Dictionary:
    var frame := Image.create(560, 420 if parity < 0 else 210, false, Image.FORMAT_RGB8)
    frame.fill(color)
    return {"image": frame, "parity": parity, "pts": 0.0}

func check_lines(top: Color, bottom: Color) -> void:
    await process_frame
    await RenderingServer.frame_post_draw
    var screen := root.get_texture().get_image()
    for y in 420:
        var pixel := screen.get_pixel(420, 146 + y)
        var expected := top if y % 2 == 0 else bottom
        if absf(pixel.r - expected.r) > 0.01 or absf(pixel.b - expected.b) > 0.01:
            push_error("Line %d expected %s, got %s" % [y, expected, pixel])
            failures += 1
            break

func run() -> void:
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    player.playlist.names[player.movie_path] = "Color bars"
    root.size = Vector2i(840, 730)
    await process_frame
    player._apply_param("bezel_enabled", false)
    player._apply_param("display_amount", 0.0)
    player._apply_param("signal_amount", 0.0)
    player.tv_display.global_position = Vector2(140, 146)
    player.tv_display.size = Vector2(560, 420)
    var top := packet(0, Color.RED)
    var bottom := packet(1, Color.BLUE)
    player._show_video(top)
    await check_lines(Color.RED, Color.BLACK)
    player._show_video(bottom)
    for gain in [0.0, 0.72, 1.0]:
        player.param_controls.interlace_dim.value = gain
        await check_lines(Color(gain, 0, 0), Color.BLUE)
    player.param_controls.interlace_dim.value = 0.5
    player._show_video(top)
    await check_lines(Color.RED, Color(0, 0, 0.5))
    player._show_video(top, packet(1, Color.MAGENTA))
    await check_lines(Color.RED, Color(0.5, 0, 0.5))
    player._show_video(packet(-1, Color.BLUE))
    await check_lines(Color.BLUE, Color.BLUE)
    player._show_video(bottom)
    await check_lines(Color.BLACK, Color.BLUE)
    player._apply_preset(player.PRESET_FAMICOM_RF)
    player._apply_param("bezel_enabled", false)
    player.zoom = 1.0
    player.monitor_select.select(1)
    player.monitor_select.item_selected.emit(1)
    var bars := packet(-1, Color.GREEN)
    bars.image.fill_rect(Rect2i(0, 0, 70, 420), Color.RED)
    bars.image.fill_rect(Rect2i(490, 0, 70, 420), Color.BLUE)
    player._show_video(bars)
    for i in 4:
        await RenderingServer.frame_post_draw
    var screen := root.get_texture().get_image()
    var rect: Rect2 = player.tv_display.get_global_rect()
    if not is_equal_approx(rect.size.aspect(), 16.0 / 9.0) or player.signal_viewport.size != Vector2i(560, 420):
        push_error("Incorrect wide display or RF raster")
        failures += 1
    for channel in 3:
        var x: float = rect.position.x + rect.size.x * [0.07, 0.5, 0.93][channel]
        var sample := Color.BLACK
        for y in range(350, 380):
            sample += screen.get_pixel(int(x), y)
        if sample[channel] < 5 or sample[channel] < maxf(sample[(channel + 1) % 3], sample[(channel + 2) % 3]):
            push_error("RF color bar missing: %s" % sample)
            failures += 1
    for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
        var wheel := InputEventMouseButton.new()
        wheel.button_index = button
        wheel.pressed = true
        wheel.position = rect.get_center()
        root.push_input(wheel, true)
        var expected := 1.1 if button == MOUSE_BUTTON_WHEEL_UP else 1.0
        if not player.tv_display.size.is_equal_approx(rect.size * expected):
            push_error("Wheel zoom failed")
            failures += 1
    player.monitor_select.select(0)
    player.monitor_select.item_selected.emit(0)
    if not is_equal_approx(player.tv_display.size.aspect(), 4.0 / 3.0):
        failures += 1
    player._select_portrait_mode("off")
    var upright := packet(-1, Color.GRAY)
    upright.portrait_aspect = 9.0 / 16.0
    player._show_video(upright)
    player._apply_param("bezel_enabled", true)
    var portrait: Rect2 = player.tv_display.get_global_rect()
    if not is_equal_approx(portrait.size.aspect(), upright.portrait_aspect) or player.display_material.get_shader_parameter("portrait_turn") != 0:
        push_error("Off must preserve portrait with horizontal scanlines")
        failures += 1
    for start in [portrait.get_center(), Vector2(portrait.position.x - 10, portrait.get_center().y)]:
        var mouse := InputEventMouseButton.new()
        mouse.button_index = MOUSE_BUTTON_LEFT
        mouse.position = start
        mouse.pressed = true
        root.push_input(mouse, true)
        var motion := InputEventMouseMotion.new()
        motion.relative = Vector2(42, 18)
        motion.position = start + motion.relative
        motion.button_mask = MOUSE_BUTTON_MASK_LEFT
        root.push_input(motion, true)
        mouse.position = motion.position
        mouse.pressed = false
        root.push_input(mouse, true)
        if not player.tv_display.get_global_rect().position.is_equal_approx(portrait.position + motion.relative) or not player.click_timer.is_stopped():
            push_error("Picture or bezel drag failed")
            failures += 1
        player.zoom = 1.5
        player._update_tv_layout()
        var reset := InputEventKey.new()
        reset.keycode = KEY_0
        reset.pressed = true
        root.push_input(reset, true)
        if not player.tv_display.get_global_rect().is_equal_approx(portrait):
            push_error("Reset failed")
            failures += 1
    # Isolate scanlines on a gray raster at three output pixels per line.
    player._apply_param("signal_amount", 0.0)
    player._apply_param("display_amount", 1.0)
    player._apply_param("mask_strength", 0.0)
    player._apply_param("scanline_strength", 1.0)
    player.zoom = 1260.0 / portrait.size.y
    player._update_tv_layout()
    await process_frame
    await RenderingServer.frame_post_draw
    screen = root.get_texture().get_image()
    var across := 0.0
    var down := 0.0
    for i in range(400, 440):
        across += absf(screen.get_pixel(i, 365).g - screen.get_pixel(i + 1, 365).g)
        down += absf(screen.get_pixel(420, i).g - screen.get_pixel(420, i + 1).g)
    if down < 0.5 or down < across * 3:
        push_error("Expected horizontal scanlines, variation x=%f y=%f" % [across, down])
        failures += 1
    player.queue_free()
    await create_timer(0.2).timeout
    if failures == 0:
        print("PASS: field history, gain, skipped fields, progressive, RF widescreen, zoom, portrait scanlines, pan and reset")
    quit(1 if failures else 0)

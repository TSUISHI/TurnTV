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
    root.size = Vector2i(840, 730)
    await process_frame
    player._apply_param("bezel_enabled", false)
    player._apply_param("display_amount", 0.0)
    player._apply_param("signal_amount", 0.0)
    player.tv_display.position = Vector2(140, 146)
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
    player.queue_free()
    await create_timer(0.2).timeout
    if failures == 0:
        print("PASS: field history, gain, skipped fields, progressive and reset")
    quit(1 if failures else 0)

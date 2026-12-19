extends SceneTree

var player
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(success: bool, message: String) -> void:
    if not success:
        push_error(message)
        failures += 1

func press(key: Key) -> void:
    var event := InputEventKey.new()
    event.keycode = key
    event.pressed = true
    root.push_input(event, true)

func playing() -> void:
    var deadline := Time.get_ticks_msec() + 10000
    while player.decoder_pid > 0 and player.position_seconds < 0.5 and Time.get_ticks_msec() < deadline:
        await create_timer(0.025).timeout
    check(player.first_video_seen and player.has_audio and player.position_seconds >= 0.5, player.status_label.text)
    check(player.live and not player.seek_slider.visible, "IPTV has no seek slider")
    check(not player.command_label.visible, "station name fades")

func run() -> void:
    player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    await process_frame
    var list = player.playlist
    var phase := OS.get_cmdline_user_args()[0]
    var base := OS.get_environment("TEST_IPTV")
    var a := base + "/station.m3u8?key=a&b=2"
    var b := base + "/live.m3u8?second"
    if phase == "restore":
        check(list.entries == [b, a] and list.last == b and list.names.get(b) == "News", "restore playlist and selection")
        check(player.decoder_pid < 0, "do not connect without user action")
        player.toggle_pause()
        await playing()
    else:
        press(KEY_F9)
        check(list.visible, "F9 opens playlist")
        list.address.text = base + "/channels.m3u"
        list._fetch()
        while list.pending != "":
            await create_timer(0.025).timeout
        check(list.entries == [a, b] and list.names.get(a) == "テスト 1" and list.names.get(b) == "Channel 2", str(list.entries))
        if failures:
            quit(1)
            return
        list._activate(0)
        await playing()
        check(list.import_list("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=300000\nother.m3u8", a) == a, "HLS master is one station")
        check(list.entries.size() == 2, "variants are not stations")
        list.add("local.mp4")
        press(KEY_LEFT)
        check(player.movie_path == b and player.command_label.text == "Channel 2", "left wraps past local file")
        await playing()
        press(KEY_RIGHT)
        check(player.movie_path == a and player.command_label.text == "テスト 1", "right wraps")
        await playing()
        player.navigation[1].pressed.emit()
        await playing()
        press(KEY_F9)
        list.title_edit.text = "News"
        list._rename()
        list._move(-1)
        list.items.select(2)
        list._remove()
        list.hide()
        check(list.entries == [b, a], "move and remove")
    if failures == 0:
        print("PASS: ", phase)
    player._quit_app()
    if failures:
        quit(1)

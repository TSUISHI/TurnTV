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

func test_channel_cycle(base: String, a: String, b: String) -> void:
    var list = player.playlist
    var bad1 := base + "/missing1.m3u8"
    var bad2 := base + "/missing2.m3u8"
    # The previous test left [b, a, local]. Go backwards from b across two 404s.
    list.add(bad1)
    list.add(bad2)
    press(KEY_LEFT)
    check(player.movie_path == bad2, "start left from b")
    await playing()
    check(player.movie_path == a and list.failed.size() == 2, "left skips failures and local")
    press(KEY_RIGHT)
    check(player.movie_path == b, "right skips marked entries immediately")
    await playing()
    var bad3 := base + "/missing3.m3u8"
    list.add(bad3)
    player.open_movie(a)
    press(KEY_RIGHT)
    check(player.movie_path == bad3, "start right from a")
    await playing()
    check(player.movie_path == b and list.failed.has(bad3), "right continues to b")
    check(player.tune_queue.is_empty(), "first frame ends tuning")
    # The on-screen Next Ch. button skips dead stations like the right arrow.
    var bad4 := base + "/missing4.m3u8"
    list.add(bad4)
    player.open_movie(a)
    player.navigation[3].pressed.emit()
    check(player.movie_path == bad4, "Next button starts from a")
    await playing()
    check(player.movie_path == b and list.failed.has(bad4), "Next button continues to b")
    list.mark_failed(a, true)
    list.mark_failed(b, true)
    list.mark_failed(bad1, false)
    list.mark_failed(bad2, false)
    press(KEY_RIGHT)
    var deadline := Time.get_ticks_msec() + 8000
    while player.decoder_pid > 0 and Time.get_ticks_msec() < deadline:
        await create_timer(0.025).timeout
    check(player.decoder_pid < 0 and player.paused and player.tune_queue.is_empty(), "stop after one lap")
    check(player.movie_path == bad2 and list.failed.size() == 6, "all candidates failed once")
    press(KEY_LEFT)
    check(player.decoder_pid < 0, "all marked entries stay skipped")

func run() -> void:
    player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    await process_frame
    var list = player.playlist
    var phase := OS.get_cmdline_user_args()[0]
    var base := OS.get_environment("TEST_IPTV")
    var a := base + "/station.m3u8?key=a&b=2"
    var b := base + "/live.m3u8?second"
    var offline := base + "/offline.m3u8"
    if phase == "restore":
        check(list.entries == [b, a, offline] and list.last == b and list.names.get(b) == "News", "restore playlist and selection")
        check(list.failed.has(offline), "failure survives restart")
        check(player.decoder_pid < 0, "do not connect without user action")
        player.toggle_pause()
        await playing()
        check(not list.failed.has(b), "first picture clears previous failure")
        list.add("untested.mp4")
        press(KEY_F9)
        check(list.items.get_item_text(2).begins_with("✕"), "visible failure mark")
        check(not list.remove_failed.disabled, "bulk removal enabled")
        list.remove_failed.pressed.emit()
        check(list.entries == [b, a, "untested.mp4"] and list.remove_failed.disabled, "remove failed only")
        check(list.current == b and player.decoder_pid > 0, "keep current playback")
        list.hide()
        await test_channel_cycle(base, a, b)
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
        player.open_movie(offline)
        press(KEY_F9)
        var deadline := Time.get_ticks_msec() + 10000
        while player.decoder_pid > 0 and Time.get_ticks_msec() < deadline:
            await create_timer(0.025).timeout
        check(list.failed.has(offline) and list.items.get_item_text(2).begins_with("✕"), "404 marks open list")
        list.hide()
        list.mark_failed(b, true)
        player.open_movie(b)
        player.stop_movie()
        check(list.failed.size() == 2, "stop does not alter results")
    if failures == 0:
        print("PASS: ", phase)
    player._quit_app()
    if failures:
        quit(1)

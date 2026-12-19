extends SceneTree
## Run with a valid clip after "--". Add "early" to quit during decoder startup.

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    await process_frame
    if player.decoder_pid <= 0:
        push_error("Expected playback to start")
        quit(1)
        return
    if not OS.get_cmdline_user_args().has("early"):
        var deadline := Time.get_ticks_msec() + 12000
        while player.buffering and Time.get_ticks_msec() < deadline:
            await create_timer(0.02).timeout
        if player.buffering or player.error_dialog.visible or player.decoder_pid <= 0:
            push_error("Expected active playback")
            quit(1)
            return
        root.always_on_top = true
        player.enter_select_mode()
        player.enter_select_mode()
        await process_frame
        var picker: FileDialog = player.dialog
        if not picker.visible or not picker.is_embedded() or not picker.exclusive or picker.use_native_dialog:
            push_error("Expected an embedded modal file picker")
            quit(1)
            return
        picker.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
        await process_frame
        if picker.visible:
            push_error("Cancel should close the picker")
            quit(1)
            return
        player.enter_select_mode()
    root.close_requested.emit()
    player._fail("late decoder error")
    player.open_movie(player.movie_path)
    if not player.closing or player.decoder_pid > 0 or player.error_dialog.visible or player.dialog.visible:
        push_error("Shutdown should reject late playback events")
        quit(1)
        return
    print("PASS: dialog and shutdown")

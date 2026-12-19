extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(condition: bool, message: String) -> void:
    if not condition:
        push_error("FAIL: " + message)
        failures += 1

func run() -> void:
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    player.field_order = "auto"
    player.deinterlace_check.set_pressed_no_signal(false)
    var deadline := Time.get_ticks_msec() + 15000
    while (not player.first_video_seen or player.position_seconds < 0.25) and Time.get_ticks_msec() < deadline and not player.error_dialog.visible:
        await create_timer(0.025).timeout
    check(player.first_video_seen, "first video received with delayed frame-thread decoder")
    check(player.position_seconds >= 0.25, "audio master clock advances")
    check(player.video_queue.size() <= player.MAX_VIDEO_QUEUE, "video queue bounded")
    # This seek used to wait for audio even when only a still preview was needed.
    player.toggle_pause()
    player.seek_to(0.8)
    deadline = Time.get_ticks_msec() + 15000
    while player.preview_pending and Time.get_ticks_msec() < deadline and not player.error_dialog.visible:
        await create_timer(0.025).timeout
    check(player.paused and not player.preview_pending, "paused seek obtains video without PCM")
    check(player.last_video_pts >= 0.8 and player.last_video_pts < 0.85, "paused preview PTS")
    player.toggle_pause()
    deadline = Time.get_ticks_msec() + 15000
    while player.decoder_pid > 0 and Time.get_ticks_msec() < deadline and not player.error_dialog.visible:
        await create_timer(0.025).timeout
    if player.decoder_pid > 0:
        print("startup EOF diagnostics eof=", player.eof, " pos=", player.position_seconds,
            " duration=", player.duration, " vq=", player.video_queue.size(), " aq=", player.queued_audio,
            " submitted=", player.submitted_audio, " avail=", player.audio_playback.get_frames_available() if player.audio_playback else -1,
            " capacity=", player.audio_capacity, " audio_finished=", player.audio_finished)
    check(player.decoder_pid < 0 and player.paused, "resumed playback reaches EOF")
    check(not player.error_dialog.visible, "no decode or communication error")
    if failures == 0:
        print("PASS: frame-threaded MP4 startup, bounded queues, paused seek, resume, EOF")
    player.queue_free()
    await create_timer(0.2).timeout
    quit(1 if failures else 0)

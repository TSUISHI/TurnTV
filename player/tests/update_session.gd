extends SceneTree
## Run twice with isolated APPDATA, first with a clip, then with --resume-update.

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    await process_frame
    if "--resume-update" in OS.get_cmdline_user_args():
        if player.movie_path.is_empty() or not player.paused or not is_equal_approx(player.seek_origin, 1.25) or FileAccess.file_exists(player.UPDATE_SESSION):
            push_error("Update did not restore paused playback")
            quit(1)
            return
        print("PASS: restored file, paused state and playback position")
        player._quit_app()
    else:
        if player.movie_path.is_empty():
            quit(1)
            return
        player.position_seconds = 1.25
        player.paused = true
        var marker := "user://test.ready"
        FileAccess.open(marker, FileAccess.WRITE).close()
        player._finish_update(marker)

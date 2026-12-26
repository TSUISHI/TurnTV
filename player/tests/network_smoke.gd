extends SceneTree
## Windows integration test. Set TEST_SHARE to a readable UNC share or folder.
func _initialize() -> void:
    call_deferred("run")

func fail(message: String) -> void:
    push_error(message)
    quit(1)

func run() -> void:
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    root.always_on_top = true
    await process_frame
    player.enter_select_mode()
    var picker: FileDialog = player.dialog
    picker.current_dir = DirAccess.get_drive_name(0) + "/"
    await process_frame
    var network
    for child in picker.get_children():
        if child is ConfirmationDialog:
            network = child
    if not network or not network.drive:
        return fail("Missing network selector")
    var drive: OptionButton = network.drive
    var index := DirAccess.get_drive_count()
    for attempt in 2:
        drive.show_popup()
        await process_frame
        if drive.item_count != index + 1 or drive.is_item_disabled(index):
            return fail("Network should be enabled")
        drive.get_popup().hide()
        drive.get_popup().index_pressed.emit(index)
        await process_frame
        if not network.visible or not network.exclusive or not network.is_embedded() or not picker.visible:
            return fail("Expected embedded network window")
        var path := OS.get_environment("TEST_SHARE").replace("\\", "/")
        if attempt == 0 and not path.is_empty():
            var host := path.get_slice("/", 2)
            var share := path.get_slice("/", 3)
            for target in ["//" + host, "//" + host + "/" + share]:
                while not network.query.is_empty():
                    await create_timer(0.1).timeout
                var found := false
                for i in network.entries.item_count:
                    if network.entries.get_item_text(i).replace("\\", "/").nocasecmp_to(target) == 0:
                        network.entries.item_activated.emit(i)
                        found = true
                        break
                if not found:
                    return fail("Missing network entry " + target)
            while not network.query.is_empty():
                await create_timer(0.1).timeout
            if network.visible or picker.current_dir.trim_suffix("/").nocasecmp_to("//" + host + "/" + share) != 0:
                return fail("Share navigation failed: " + picker.current_dir)
        else:
            network.hide()
            if not network.query.is_empty():
                return fail("Search was not cancelled")
    drive.get_popup().index_pressed.emit(0)
    if picker.current_dir != DirAccess.get_drive_name(0) + "/":
        return fail("Local drive selection failed")
    picker.hide()
    player.queue_free()
    await process_frame
    print("PASS: Network, embedded modal, cancellation and local drive navigation")
    quit()

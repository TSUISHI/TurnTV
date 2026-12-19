extends SceneTree
## TEST_FOLDER points to a directory. Its parent must contain 動画一覧.lnk targeting it.

func _initialize() -> void:
    call_deferred("run")

func activate_link(node: Node) -> bool:
    if node is ItemList:
        for index in node.item_count:
            if node.get_item_text(index) == "動画一覧.lnk":
                node.select(index)
                node.item_activated.emit(index)
                return true
    for child in node.get_children(true):
        if activate_link(child):
            return true
    return false

func run() -> void:
    var target := OS.get_environment("TEST_FOLDER")
    var player = load("res://player/player.tscn").instantiate()
    root.add_child(player)
    var picker: FileDialog = player.dialog
    picker.current_dir = target.get_base_dir()
    player.enter_select_mode()
    await process_frame
    await process_frame
    if activate_link(picker):
        await process_frame
        await process_frame
        if picker.visible and picker.current_dir == target and player.movie_path.is_empty():
            print("PASS: Windows shortcut navigation")
            quit()
            return
    push_error("Shortcut navigation failed: " + picker.current_dir + " / " + picker.title)
    quit(1)

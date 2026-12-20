extends RefCounted
## The OS loader needs a real DLL path even when the project is embedded in the EXE.

const CLASS_NAME := "TurnTVWindowTracker"
const LIBRARY := "res://native/turntv_tracker.dll"
const CONFIG := '[configuration]\nentry_symbol="turntv_tracker_init"\ncompatibility_minimum="4.6"\n[libraries]\nwindows.x86_64="turntv_tracker.dll"\n'

static func create() -> RefCounted:
    if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
        return null
    if not ClassDB.class_exists(CLASS_NAME) and not _load_library():
        push_warning("TurnTV: window tracking unavailable. Using a fixed screen region.")
        return null
    return ClassDB.instantiate(CLASS_NAME)


static func _load_library() -> bool:
    # A new build can run while an older version still has its library open.
    if not FileAccess.file_exists(LIBRARY):
        return false
    var digest := FileAccess.get_sha256(LIBRARY)
    var folder := "user://window_tracker/" + digest
    if digest.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
        return false
    var dll := folder.path_join(LIBRARY.get_file())
    if not FileAccess.file_exists(dll) or FileAccess.get_sha256(dll) != digest:
        var file := FileAccess.open(dll, FileAccess.WRITE)
        if not file:
            return false
        file.store_buffer(FileAccess.get_file_as_bytes(LIBRARY))
        file.close()
        if FileAccess.get_sha256(dll) != digest:
            return false
    var descriptor := folder.path_join("tracker.gdextension")
    if not FileAccess.file_exists(descriptor) or FileAccess.get_file_as_string(descriptor) != CONFIG:
        var file := FileAccess.open(descriptor, FileAccess.WRITE)
        if not file:
            return false
        file.store_string(CONFIG)
        file.close()
    return GDExtensionManager.load_extension(descriptor) == GDExtensionManager.LOAD_STATUS_OK and ClassDB.class_exists(CLASS_NAME)

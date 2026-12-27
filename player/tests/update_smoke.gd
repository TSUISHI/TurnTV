extends SceneTree

const Update := preload("res://player/update.gd")

func _init() -> void:
    var asset := {"name": Update.ARCHIVE, "digest": "sha256:" + "a".repeat(64)}
    var releases := []
    for tag in ["v9.0.0", "player-v1.10.0", "player-v1.9.9", "player-v2.0.0-beta"]:
        releases.append({"tag_name": tag, "draft": false, "prerelease": false, "assets": [asset]})
    var preview: Dictionary = releases[1].duplicate()
    preview.tag_name = "player-v2.0.0"
    preview.prerelease = true
    releases.append(preview)
    if Update.newest(releases, "1.9.8").get("version") != "1.10.0" or not Update.newest(releases, "1.10.0").is_empty():
        quit(1)
        return
    asset.digest = "sha256:bad"
    if not Update.newest(releases, "1.0.0").is_empty():
        quit(1)
        return
    print("PASS: stable player releases and digest")
    quit()

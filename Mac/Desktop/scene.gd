extends SceneTree

# This driver runs in an empty, private project. Only the generated scene is loaded.
const SCENE = "res://Reach.tscn"

func save_scene(root_node: Node3D) -> bool:
    var scene := PackedScene.new()
    return scene.pack(root_node) == OK and ResourceSaver.save(scene, SCENE) == OK

func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var root_node: Node3D
    if args.size() == 4 and args[0] == "create" and not FileAccess.file_exists(SCENE):
        root_node = Node3D.new()
        root_node.name = "Studio"
        var model := MeshInstance3D.new()
        model.mesh = BoxMesh.new()
        var lamp := OmniLight3D.new()
        lamp.position = Vector3(1, 3, 2)
        var view := Camera3D.new()
        view.position = Vector3(0, 0, 5)
        for node in [model, lamp, view]:
            node.name = args[root_node.get_child_count() + 1]
            root_node.add_child(node)
            node.owner = root_node
    elif args.size() >= 3 and args.size() % 2 == 1 and args[0] == "rename":
        var scene := ResourceLoader.load(SCENE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
        root_node = scene.instantiate()
        for index in range(1, args.size(), 2):
            var found := false
            for node in root_node.get_children():
                if node.name == args[index]:
                    node.name = args[index + 1]
                    found = true
            if not found:
                root_node.free()
                quit(2)
                return
    else:
        quit(3)
        return
    if not save_scene(root_node):
        root_node.free()
        quit(4)
        return
    root_node.free()
    var saved := ResourceLoader.load(SCENE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
    var reopened := saved.instantiate()
    var items := []
    for node in reopened.get_children():
        items.append({"name": node.name, "class": node.get_class(), "transform": str(node.transform),
                      "size": str(node.mesh.size) if node is MeshInstance3D else "",
                      "fov": node.fov if node is Camera3D else 0,
                      "energy": node.light_energy if node is OmniLight3D else 0})
    reopened.free()
    print("SCENE " + JSON.stringify(items))
    quit(0)

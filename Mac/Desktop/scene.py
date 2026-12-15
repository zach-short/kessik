"""Blender background worker limited to a private scene created in this process."""
import json
from pathlib import Path
import sys

import bpy


def snapshot():
    return [{"type": o.type, "name": o.name, "location": list(o.location),
             "rotation": list(o.rotation_euler), "scale": list(o.scale),
             "data": o.data.name, "vertices": [list(v.co) for v in o.data.vertices] if o.type == "MESH" else []}
            for o in sorted(bpy.context.scene.objects, key=lambda o: o.type, reverse=True)]


def reply():
    print("SCENE " + json.dumps(snapshot()), flush=True)


def main():
    dest = Path(sys.argv[sys.argv.index("--") + 1])
    assert dest.name == "Reach.blend" and not dest.exists()
    names = json.loads(sys.stdin.readline())
    assert len(names) == 3
    for obj in bpy.context.scene.objects:
        obj.name = dict(zip(["MESH", "LIGHT", "CAMERA"], names))[obj.type]
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest))
    reply()
    command = json.loads(sys.stdin.readline())
    if command:
        old, new = command
        assert old in names and new.isalpha() and new not in names
        bpy.context.scene.objects[old].name = new
        bpy.ops.wm.save_as_mainfile(filepath=str(dest))
    bpy.ops.wm.open_mainfile(filepath=str(dest), load_ui=False, use_scripts=False)
    reply()


if __name__ == "__main__":
    main()

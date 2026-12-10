"""Preview a whole climber (not exported): body, head and limbs standing, in a look.

    python3.11 tools/blender/preview_climber.py -- DIR [look...]

Each look is outfit[,head[,face[,arms]]] names from build_cosmetics.py ("-" for none); with
no looks, the plain body. Renders front, back and side views of each to DIR.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import bpy  # noqa: E402
import build_climber as bc  # noqa: E402


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = argv[0]
    looks = argv[1:] or ["plain"]
    os.makedirs(out, exist_ok=True)
    for look in looks:
        kit.reset_scene()
        if look == "plain":
            objs = bc.mannequin()
        else:
            import build_cosmetics as bcos
            objs = bcos.dressed(look.split(","))
        fig = join(objs, look.replace(",", "_"))
        tag = look.replace(",", "_")
        kit.preview(fig, os.path.join(out, tag + "_front.png"), (0.55, 1.3, 0.3))
        if not os.environ.get("FRONT_ONLY"):
            kit.preview(fig, os.path.join(out, tag + "_back.png"), (-0.6, -1.3, 0.35))
            kit.preview(fig, os.path.join(out, tag + "_side.png"), (1.3, 0.25, 0.15))


main()

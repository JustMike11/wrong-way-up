"""Where each model the build scripts make goes under assets/models/ (same scheme as Ferrymen).

Every model has a folder of its own, named after it, holding its GLB and the textures Godot
extracts from it on import:

    assets/models/<category>/<model>/<model>.glb        e.g. park/rubber_duck/rubber_duck.glb

Categories: "park" (water-park dressing), "frozen" (Frozen Flume dressing), "climber"
(the characters). Godot looks models up by category and name (scripts/slide/dressing.gd).
"""

import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODELS = os.path.join("assets", "models")


def model_dir(category, name, absolute=True):
    """The folder model `name` of `category` is exported to."""
    rel = os.path.join(MODELS, category, name)
    return os.path.join(ROOT, rel) if absolute else rel

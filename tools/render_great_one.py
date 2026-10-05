"""
Review renders of THE GREAT ONE — the same eight views as the common cat.

    blender --background --python tools/render_great_one.py

render_common_cat.py frames everything from the model's own bounds, so it serves any
model; this only points it at the boss's .blend, collection and review folder.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_common_cat as R

R.BLEND = os.path.join(R.HERE, "assets/models/great_one/source/great_one.blend")
R.OUT = os.path.join(R.HERE, "assets/models/great_one/export/review")
R.RIG = "GEN_GreatOne"

if __name__ == "__main__":
    R.main()

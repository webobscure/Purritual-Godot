"""
Poses THE GREAT ONE's rig and reports what the skin did.

    blender --background --python tools/pose_test_great_one.py

Same measurements and gates as the common cat's pose test — exact rest pose, no vertex
thrown, no edge stretched past 4x — run on poses taken straight from the boss's clip
tables, so what is tested is what ships: the cocked paw at the end of the windup, the
contact frame of the strike, its follow-through, and the end of the defeat collapse.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_common_cat as R
import pose_test_common_cat as PT
import build_great_one as G

R.BLEND = G.SOURCE_PATH
R.RIG = G.COLLECTION
R.OUT = os.path.join(G.BASE, "export/review")
PT.OUT = R.OUT
PT.LABEL = "THE GREAT ONE"


def rotations(entries):
    """The clip tables also carry scale channels; the pose test applies rotations."""
    return [(bone, channel, value) for bone, channel, value in entries if channel in ("X", "Y", "Z")]


_defeat_keys = G.CLIPS["defeat"][1]
PT.POSES = {
    "rest": [],
    "windup_cocked": rotations(G.COCKED),
    "strike_contact": rotations(G.CONTACT),
    "follow_through": rotations(G.FOLLOW),
    "defeat_end": rotations(_defeat_keys[-1][1]),
}
PT.VIEWS = {"rest": "three_quarter", "windup_cocked": "front", "strike_contact": "front",
            "follow_through": "three_quarter"}

if __name__ == "__main__":
    PT.main()

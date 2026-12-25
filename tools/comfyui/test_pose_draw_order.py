"""Pose aliases can override draw order without mutating their source pose; invalid edits are atomic."""
import numpy as np

from cut_layers import pose_slot_depths, reach_joint


def main():
    original = [{"slot": "near", "texture": "cloth", "bone": "thigh"}, {"slot": "far", "texture": "cloth", "bone": "thigh_far"}]
    seated = pose_slot_depths(original, {"near": -1.0}, -7, 10, "sit")
    crouched = pose_slot_depths(seated, {"near": 2}, -7, 10, "crouch")
    assert "z" not in original[0] and seated[0]["z"] == -1 and crouched[0]["z"] == 2
    assert pose_slot_depths(seated, {}, -7, 10, "same_as")[0]["z"] == -1
    for invalid in [{"missing": 0}, {"near": 0.2}, {"near": float("nan")}, {"near": True}, {"near": -8}, {"near": 11}, []]:
        try:
            pose_slot_depths(seated, invalid, -7, 10, "invalid")
        except ValueError:
            pass
        else:
            raise AssertionError(f"accepted invalid draw order {invalid}")
        assert seated[0]["z"] == -1 and "z" not in original[0]
    to_picture, joint = np.float32([[1, 0, 5], [0, 1, 7]]), np.array([52.43, -12.41])
    grown, width, height, pivot = reach_joint((to_picture, 26, 26, joint))
    assert (width, height) == (53, 39) and np.allclose(grown @ [*pivot, 1], to_picture @ [*joint, 1]), "the joint must end up on the canvas, in the same place"
    assert reach_joint((to_picture, 26, 26, np.array([5.0, 6.0])))[1:3] == (26, 26), "a piece that already holds its joint keeps its size"
    print("pose draw order: aliases isolated, inherited defaults retained, invalid edits rejected without mutation")


if __name__ == "__main__":
    main()

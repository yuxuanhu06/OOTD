import numpy as np

from tools.score_annotations import match_boxes


def test_box_score_matching_is_one_to_one_and_maximizes_matches():
    predicted = [np.array([2, 0, 12, 10]), np.array([4, 0, 14, 10])]
    actual = [np.array([4, 0, 14, 10]), np.array([0, 0, 10, 10])]
    assert match_boxes(predicted, actual, 0.50) == {1: 0, 0: 1}
    assert match_boxes(predicted, [], 0.50) == {}

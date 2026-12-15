from dataclasses import dataclass

import numpy as np
import pytest
import yaml

from garment_cutout.config import CONFIG_DIR, ConfigError, load_labels, load_settings
from garment_cutout.detection_policy import filter_candidates
from garment_cutout.quality import (
    adjust_probabilities,
    choose_refinement,
    contained_masks,
    containment_pairs,
    is_upper_body,
    refinement_rejection,
)

SETTINGS = load_settings()


def test_containment_requires_both_tests():
    cfg = SETTINGS["detect"]
    boxes = list(map(np.array, [[0, 0, 30, 30], [8, 8, 19, 20], [14, 14, 21, 22], [28, 8, 39, 20]]))
    outer = np.zeros((40, 40), dtype=bool)
    outer[2:29, 2:28] = True
    outer[8:21, 8:19] = False  # open jacket, visible inner shirt
    shirt = np.zeros_like(outer)
    shirt[8:20, 8:18] = True
    pocket = np.zeros_like(outer)
    pocket[17:22, 19:21] = True
    partial = outer.copy()  # a non-contained box must never be dropped on masks alone
    pairs = containment_pairs(boxes, cfg["containment_box_ratio"])
    assert (1, 0) in pairs and (2, 0) in pairs and (3, 0) not in pairs
    assert contained_masks([outer, shirt, pocket, partial], pairs, cfg["containment_mask_ratio"]) == {2: 0}


def test_containment_does_not_chain_through_removed_mask():
    a = np.zeros((10, 10), dtype=bool)
    a[:8, :] = True
    b = np.ones_like(a)
    c = ~a
    assert contained_masks([a, b, c], [(1, 0), (2, 1), (2, 0)], 0.70) == {1: 0}


def test_containment_empty_and_mismatched_masks():
    assert containment_pairs([np.array([0, 0, 0, 0])] * 2, 0.8) == []
    with pytest.raises(ValueError, match="aligned"):
        contained_masks([np.zeros((2, 3)), np.zeros((3, 2))], [(0, 1)], 0.7)


def test_category_rules_renormalize_in_order():
    labels = load_labels()
    names = tuple(category.name for category in labels.categories)
    original = np.full(len(names), 1.0 / len(names))
    factor = SETTINGS["classify"]["detector_prior_factor"]
    prior, names_applied, reason = adjust_probabilities(original, names, labels.groups, factor)
    assert names_applied == ["detector_prior"] and reason is None
    assert prior.sum() == pytest.approx(1)
    assert prior[names.index("dress")] / prior[names.index("short sleeve")] == pytest.approx(factor)
    adjusted, names_applied, reason = adjust_probabilities(original, names, labels.groups, factor, True)
    assert names_applied == ["detector_prior", "upper_body"] and reason is None
    assert adjusted.sum() == pytest.approx(1)
    assert all(adjusted[names.index(x)] == 0 for x in ("dress", "pants", "shorts", "skirt"))
    assert adjusted[names.index("zip-up hoodie")] > 0
    assert original.sum() == pytest.approx(1)


def test_category_rules_restore_original_on_zero_mass():
    names, groups = ("dress", "short sleeve"), {"one_piece": ("dress",)}
    original = np.array([1.0, 0])
    probs, applied, reason = adjust_probabilities(original, names, groups, 0.3, True)
    np.testing.assert_array_equal(probs, original)
    assert applied == [] and reason == "upper_body_invalid_probability_mass"
    probs, applied, reason = adjust_probabilities(original, names, groups, float("nan"))
    np.testing.assert_array_equal(probs, original)
    assert applied == [] and reason == "detector_prior_invalid_probability_mass"
    with pytest.raises(ValueError, match="invalid original"):
        adjust_probabilities(np.array([np.nan, 0]), names, groups)


def test_config_rejects_unknown_group_labels_and_invalid_thresholds(tmp_path):
    labels = yaml.safe_load((CONFIG_DIR / "labels.yaml").read_text())
    labels["groups"]["upper_body"].append("an unknown classifier label")
    path = tmp_path / "labels.yaml"
    path.write_text(yaml.safe_dump(labels))
    with pytest.raises(ConfigError, match="unknown"):
        load_labels(path)
    path.write_text("refine: {min_iou_with_sam: 1.5}")
    with pytest.raises(ConfigError, match="min_iou_with_sam"):
        load_settings(path)


def test_upper_body_requires_full_box_containment_and_lowest_pixel():
    mask = np.zeros((100, 100), dtype=bool)
    mask[10:55, 10:30] = True
    cutoff = SETTINGS["classify"]["upper_body_cutoff"]
    person = [np.array([0, 0, 100, 100])]
    box = np.array([10, 10, 30, 56])
    assert is_upper_body(box, mask, person, cutoff)
    assert not is_upper_body(box, mask, [np.array([11, 0, 100, 100])], cutoff)
    assert not is_upper_body(box, mask, [], cutoff)
    mask[55, 20] = True
    assert not is_upper_body(box, mask, person, cutoff)
    assert not is_upper_body(box, np.zeros_like(mask), person, cutoff)


def test_refinement_rejections_keep_unmodified_sam():
    sam = np.zeros((20, 20), dtype=bool)
    sam[:10, :10] = True
    original = sam.copy()
    cfg = SETTINGS["refine"]
    limits = {"min_iou": cfg["min_iou_with_sam"], "max_area_ratio": cfg["max_sam_area_ratio"]}
    area = sam.copy()
    area[10, :10] = True
    area[11, 0] = True  # 100/111 passes IoU, but 111% exceeds the cap
    for candidate, reason in [(np.zeros_like(sam), "iou"), (area, "area")]:
        final, used, rejected = choose_refinement(sam, lambda: candidate, worn=False, **limits)
        assert final is sam and not used and rejected == reason
        np.testing.assert_array_equal(sam, original)
    candidate = sam.copy()
    candidate[10, :10] = True  # exactly 110% is allowed
    final, used, reason = choose_refinement(sam, lambda: candidate, worn=False, **limits)
    assert final is candidate and used and reason is None
    final, used, reason = choose_refinement(sam, lambda: pytest.fail("worn called refiner"), worn=True, **limits)
    assert final is sam and not used and reason == "worn"
    with pytest.raises(ValueError, match="aligned"):
        refinement_rejection(sam, np.zeros((2, 3)), **limits)


@dataclass
class Box:
    box: np.ndarray
    label: str
    score: float


def test_accessory_nms_vetoes_duplicate_but_keeps_partial_overlap():
    cfg = SETTINGS["detect"]
    bag = Box(np.array([0, 0, 100, 100]), "bag", 0.90)
    duplicate = Box(np.array([0, 0, 101, 100]), "hoodie", 0.85)
    partial = Box(np.array([22, 0, 122, 100]), "shirt", 0.75)  # IoU .639, but 78% mutual coverage
    inner = Box(np.array([23, 1, 121, 99]), "t-shirt", 0.67)
    log = []
    kept = filter_candidates(
        [inner, partial, duplicate, bag], frozenset(cfg["accessory_phrases"]),
        cfg["nms_iou"], cfg["accessory_nms_match_ratio"], lambda *args: log.append(args),
    )
    assert [det.label for det in kept] == ["shirt", "t-shirt"]
    assert [(entry[0].label, entry[1]) for entry in log] == [
        ("hoodie", "accessory_nms"), ("bag", "accessory_excluded"),
    ]

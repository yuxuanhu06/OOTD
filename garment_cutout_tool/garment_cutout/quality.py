"""Model-independent rules for detection geometry and category probabilities."""

from __future__ import annotations

from collections.abc import Callable

import numpy as np


def box_area(box: np.ndarray) -> float:
    return float(max(0.0, box[2] - box[0]) * max(0.0, box[3] - box[1]))


def intersection_area(a: np.ndarray, b: np.ndarray) -> float:
    w = min(a[2], b[2]) - max(a[0], b[0])
    h = min(a[3], b[3]) - max(a[1], b[1])
    return float(max(0.0, w) * max(0.0, h))


def containment_pairs(boxes: list[np.ndarray], ratio: float) -> list[tuple[int, int]]:
    """Return (smaller, larger) candidates. Equal-size boxes have no direction."""
    areas = [box_area(box) for box in boxes]
    return [
        (small, large)
        for small, a in enumerate(areas)
        for large, b in enumerate(areas)
        if 0 < a < b and intersection_area(boxes[small], boxes[large]) >= a * ratio
    ]


def contained_masks(
    masks: list[np.ndarray], pairs: list[tuple[int, int]], ratio: float
) -> dict[int, int]:
    """Map each suppressed mask to a larger *retained* mask that covers it."""
    # Resolve from largest box to smallest; do not suppress via discarded intermediaries.
    by_small: dict[int, list[int]] = {}
    for small, large in pairs:
        by_small.setdefault(small, []).append(large)

    suppressed: dict[int, int] = {}
    resolved: set[int] = set()

    def resolve(small: int) -> None:
        if small in resolved:
            return
        mask = masks[small]
        area = np.count_nonzero(mask)
        for large in by_small.get(small, []):
            resolve(large)
            other = masks[large]
            if mask.ndim != 2 or mask.shape != other.shape:
                raise ValueError("Containment requires aligned 2D masks")
            if large not in suppressed and area and np.count_nonzero(mask & other) >= area * ratio:
                suppressed[small] = large
                break
        resolved.add(small)

    for index in by_small:
        resolve(index)
    return suppressed


def is_upper_body(
    garment_box: np.ndarray, mask: np.ndarray, person_boxes: list[np.ndarray], cutoff: float
) -> bool:
    rows = np.flatnonzero(mask.any(axis=1))
    if not rows.size:
        return False
    lowest_pixel_bottom = rows[-1] + 1
    return any(
        box_area(person) > 0
        and np.all(person[:2] <= garment_box[:2])
        and np.all(person[2:] >= garment_box[2:])
        and lowest_pixel_bottom <= person[1] + cutoff * (person[3] - person[1])
        for person in person_boxes
    )


def refinement_rejection(
    sam_mask: np.ndarray, candidate: np.ndarray, min_iou: float, max_area_ratio: float
) -> str | None:
    if sam_mask.ndim != 2 or sam_mask.shape != candidate.shape:
        raise ValueError("Refinement requires aligned 2D masks")
    sam = sam_mask.astype(bool, copy=False)
    refined = candidate.astype(bool, copy=False)
    sam_area = np.count_nonzero(sam)
    intersection = np.count_nonzero(sam & refined)
    candidate_area = np.count_nonzero(refined)
    union = sam_area + candidate_area - intersection
    if not sam_area or intersection < min_iou * union:
        return "iou"
    if candidate_area > max_area_ratio * sam_area:
        return "area"
    return None


def choose_refinement(
    sam_mask: np.ndarray, propose: Callable[[], np.ndarray], *, worn: bool, min_iou: float, max_area_ratio: float
) -> tuple[np.ndarray, bool, str | None]:
    if worn:
        return sam_mask, False, "worn"
    candidate = propose()
    reason = refinement_rejection(sam_mask, candidate, min_iou, max_area_ratio)
    return (sam_mask, False, reason) if reason else (candidate, True, None)


def adjust_probabilities(
    probabilities: np.ndarray,
    category_names: tuple[str, ...],
    groups: dict[str, tuple[str, ...]],
    prior_factor: float | None = None,
    upper_body: bool = False,
) -> tuple[np.ndarray, list[str], str | None]:
    """Apply prior then upper-body masking; roll back both on invalid adjusted mass."""
    original = np.array(probabilities, dtype=np.float64, copy=True)
    if original.shape != (len(category_names),):
        raise ValueError("Category probability and label counts differ")

    def normalize(values: np.ndarray) -> np.ndarray | None:
        total = values.sum()
        if not np.all(np.isfinite(values)) or np.any(values < 0) or not np.isfinite(total) or total <= 0:
            return None
        return values / total

    base = normalize(original)
    if base is None:
        # A non-finite softmax has no meaningful original prediction.
        raise ValueError("FashionCLIP returned invalid original category probabilities")
    adjusted = base.copy()
    applied: list[str] = []
    one_piece = set(groups.get("one_piece", ()))
    if prior_factor is not None and one_piece:
        adjusted[[name in one_piece for name in category_names]] *= prior_factor
        applied.append("detector_prior")
        normalized = normalize(adjusted)
        if normalized is None:
            return base, [], "detector_prior_invalid_probability_mass"
        adjusted = normalized
    if upper_body:
        suppressed = one_piece | set(groups.get("bottom", ()))
        if suppressed:
            adjusted[[name in suppressed for name in category_names]] = 0
            applied.append("upper_body")
            normalized = normalize(adjusted)
            if normalized is None:
                return base, [], "upper_body_invalid_probability_mass"
            adjusted = normalized
    return adjusted, applied, None

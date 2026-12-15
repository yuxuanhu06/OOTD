"""Recall-preserving suppression for garment and accessory box candidates."""

from __future__ import annotations

from collections.abc import Callable, Sequence
from typing import Protocol, TypeVar

import numpy as np

from .quality import box_area, intersection_area


class Candidate(Protocol):
    box: np.ndarray
    label: str
    score: float


T = TypeVar("T", bound=Candidate)


def filter_candidates(
    candidates: Sequence[T],
    accessory_phrases: frozenset[str],
    nms_iou: float,
    accessory_match_ratio: float,
    log: Callable[[T, str, T | None], None],
) -> list[T]:
    """Same-label garment NMS plus guarded, score-ordered cross-class accessory NMS."""
    kept: list[T] = []
    for candidate in sorted(candidates, key=lambda det: -det.score):
        area = box_area(candidate.box)
        if area <= 0 or not np.isfinite(candidate.score) or not np.isfinite(candidate.box).all():
            log(candidate, "invalid_box_or_score", None)
            continue
        is_accessory = candidate.label in accessory_phrases
        blocker = None
        for winner in kept:
            winner_is_accessory = winner.label in accessory_phrases
            other_area = box_area(winner.box)
            overlap = intersection_area(candidate.box, winner.box)
            if overlap <= nms_iou * (area + other_area - overlap):
                continue
            if is_accessory != winner_is_accessory:
                # Only a higher-scored accessory can veto a garment, and only
                # when the intersection covers enough of each box separately.
                if (
                    winner_is_accessory and winner.score > candidate.score
                    and overlap >= accessory_match_ratio * max(area, other_area)
                ):
                    blocker = ("accessory_nms", winner)
                    break
            elif is_accessory or candidate.label == winner.label:
                blocker = ("nms", winner)
                break
        if blocker:
            log(candidate, *blocker)
        else:
            kept.append(candidate)

    garments = []
    for candidate in kept:
        if candidate.label in accessory_phrases:
            log(candidate, "accessory_excluded", None)
        else:
            garments.append(candidate)
    return garments

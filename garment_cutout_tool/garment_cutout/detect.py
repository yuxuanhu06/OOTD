"""Stage A: find garment boxes with Grounding DINO, with a SegFormer fallback."""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any

import numpy as np
import torch
from PIL import Image
from .detection_policy import filter_candidates
from .models import ModelRegistry
from .quality import box_area, intersection_area


@dataclass
class Detection:
    box: np.ndarray  # x0, y0, x1, y1 in inference-image pixels
    label: str
    score: float
    source: str  # "grounding_dino" | "segformer"


@dataclass
class DetectionResult:
    garments: list[Detection]
    persons: list[Detection]
    trace: list[dict[str, Any]] = field(default_factory=list)


def describe(det: Detection) -> dict[str, Any]:
    return {
        "label": det.label, "score": det.score if np.isfinite(det.score) else None,
        "box": [float(x) if np.isfinite(x) else None for x in det.box], "source": det.source,
    }


def log_detection(trace: list[dict[str, Any]], det: Detection, reason: str, other: Detection | None = None) -> None:
    event = {**describe(det), "reason": reason}
    if other is not None:
        event["related_detection"] = describe(other)
    trace.append(event)


def is_worn(garment: Detection, persons: list[Detection], min_overlap: float) -> bool:
    area = box_area(garment.box)
    if area <= 0:
        return False
    return any(intersection_area(garment.box, p.box) / area >= min_overlap for p in persons)


def _phrase_spans(input_ids: list[int], tokenizer: Any) -> list[list[int]]:
    """Token positions of each '.'-separated phrase, in query order."""
    separator = tokenizer.convert_tokens_to_ids(".")
    special = set(tokenizer.all_special_ids)
    spans, current = [], []
    for pos, tok in enumerate(input_ids):
        if tok in special:
            continue
        if tok == separator:
            if current:
                spans.append(current)
            current = []
        else:
            current.append(pos)
    if current:
        spans.append(current)
    return spans


class GroundingDinoDetector:
    def __init__(self, registry: ModelRegistry, cfg: dict[str, Any]):
        self.registry = registry
        self.cfg = cfg
        self.person_label = cfg["person_label"].strip().lower()
        accessories = [t.strip().lower() for t in cfg["accessory_phrases"]]
        self.accessory_phrases = frozenset(accessories)
        terms = [t.strip().lower() for t in cfg["query"]] + accessories + [self.person_label]
        self.query_terms = list(dict.fromkeys(terms))

    def _raw(self, image: Image.Image) -> tuple[np.ndarray, np.ndarray]:
        """Per-query (box_xyxy, phrase_probs), from a single forward pass."""
        processor, model = self.registry.detector()
        text = " . ".join(self.query_terms) + " ."
        inputs = processor(images=image, text=text, return_tensors="pt").to(self.registry.device)
        with torch.inference_mode():
            outputs = model(**inputs)

        input_ids = inputs["input_ids"][0].tolist()
        spans = _phrase_spans(input_ids, processor.tokenizer)
        if len(spans) != len(self.query_terms):
            raise RuntimeError(
                f"Grounding DINO query parsed into {len(spans)} phrases, expected {len(self.query_terms)}"
            )
        probs = outputs.logits[0].sigmoid().float().cpu().numpy()  # (queries, 256)
        phrase_probs = np.stack([probs[:, span].max(axis=1) for span in spans], axis=1)  # (queries, phrases)

        w, h = image.size
        cx, cy, bw, bh = outputs.pred_boxes[0].float().cpu().numpy().T
        boxes = np.stack([(cx - bw / 2) * w, (cy - bh / 2) * h, (cx + bw / 2) * w, (cy + bh / 2) * h], axis=1)
        boxes = np.clip(boxes, 0, [w, h, w, h])
        return boxes, phrase_probs

    def _select(self, image: Image.Image, boxes: np.ndarray, phrase_probs: np.ndarray, *, debug: bool) -> DetectionResult:
        cfg = self.cfg
        scores = phrase_probs.max(axis=1)
        best = phrase_probs.argmax(axis=1)
        image_area = float(image.size[0] * image.size[1])

        candidates, persons, trace = [], [], []

        def log(det: Detection, reason: str, other: Detection | None = None) -> None:
            if debug:
                log_detection(trace, det, reason, other)

        indices = range(len(scores)) if debug else np.flatnonzero(scores > cfg["box_threshold"])
        for i in indices:
            det = Detection(box=boxes[i].copy(), label=self.query_terms[best[i]], score=float(scores[i]), source="grounding_dino")
            if not np.isfinite(det.score) or not np.isfinite(det.box).all() or box_area(det.box) <= 0:
                log(det, "invalid_box_or_score")
            elif det.score <= cfg["box_threshold"]:
                log(det, "box_threshold")
            elif phrase_probs[i, best[i]] <= cfg["text_threshold"]:
                log(det, "text_threshold")
            elif det.label == self.person_label:
                persons.append(det)
            elif det.label not in self.accessory_phrases and box_area(det.box) / image_area < cfg["min_box_area_frac"]:
                log(det, "min_box_area")
            else:
                candidates.append(det)

        garments = filter_candidates(candidates, self.accessory_phrases, cfg["nms_iou"], cfg["accessory_nms_match_ratio"], log)
        persons = filter_candidates(persons, frozenset(), cfg["nms_iou"], cfg["accessory_nms_match_ratio"], log)
        return DetectionResult(garments, persons, trace)

    def detect(self, image: Image.Image, *, debug: bool = False) -> DetectionResult:
        boxes, phrase_probs = self._raw(image)
        return self._select(image, boxes, phrase_probs, debug=debug)


class SegformerFallback:
    """Clothes parser used only when Grounding DINO finds no garment."""

    def __init__(self, registry: ModelRegistry, cfg: dict[str, Any]):
        self.registry = registry
        self.cfg = cfg

    def detect(self, image: Image.Image) -> list[Detection]:
        processor, model = self.registry.fallback_parser()
        inputs = processor(images=image, return_tensors="pt").to(self.registry.device)
        with torch.inference_mode():
            logits = model(**inputs).logits
            logits = torch.nn.functional.interpolate(logits, size=image.size[::-1], mode="bilinear", align_corners=False)
            probs = logits.softmax(dim=1)[0].float().cpu().numpy()
        labels = probs.argmax(axis=0)
        label_to_id = {v: int(k) for k, v in model.config.id2label.items()}

        image_area = float(labels.size)
        dets = []
        for name in self.cfg["labels"]:
            if name not in label_to_id:
                raise RuntimeError(f"Fallback label '{name}' is not in {self.registry._cfg['fallback_parser']['id']}")
            mask = labels == label_to_id[name]
            if mask.sum() / image_area < self.cfg["min_area_frac"]:
                continue
            ys, xs = np.nonzero(mask)
            box = np.array([xs.min(), ys.min(), xs.max() + 1, ys.max() + 1], dtype=np.float32)
            score = float(probs[label_to_id[name]][mask].mean())
            dets.append(Detection(box=box, label=name, score=score, source="segformer"))
        dets.sort(key=lambda d: d.score, reverse=True)
        return dets

"""Stage A: find garment boxes with Grounding DINO, with a SegFormer fallback."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

import numpy as np
import torch
from PIL import Image
from torchvision.ops import nms

from .models import ModelRegistry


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
    used_retry: bool = False
    used_fallback: bool = False


def box_area(box: np.ndarray) -> float:
    return float(max(0.0, box[2] - box[0]) * max(0.0, box[3] - box[1]))


def intersection_area(a: np.ndarray, b: np.ndarray) -> float:
    w = min(a[2], b[2]) - max(a[0], b[0])
    h = min(a[3], b[3]) - max(a[1], b[1])
    return float(max(0.0, w) * max(0.0, h))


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
        self.query_terms = [t.strip().lower() for t in cfg["query"]]
        self.person_label = cfg["person_label"].lower()
        self._last_raw: tuple[np.ndarray, np.ndarray] | None = None

    def _raw(self, image: Image.Image) -> tuple[np.ndarray, np.ndarray]:
        """Per-query (box_xyxy, phrase_probs) for the whole query set, cached per image."""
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

    def _select(self, image: Image.Image, boxes: np.ndarray, phrase_probs: np.ndarray, box_threshold: float) -> DetectionResult:
        cfg = self.cfg
        text_threshold = min(cfg["text_threshold"], box_threshold)
        scores = phrase_probs.max(axis=1)
        best = phrase_probs.argmax(axis=1)
        image_area = float(image.size[0] * image.size[1])

        garments, persons = [], []
        for i in np.nonzero(scores > box_threshold)[0]:
            if phrase_probs[i, best[i]] <= text_threshold:
                continue
            det = Detection(box=boxes[i].copy(), label=self.query_terms[best[i]], score=float(scores[i]), source="grounding_dino")
            if det.label == self.person_label:
                persons.append(det)
            elif box_area(det.box) / image_area >= cfg["min_box_area_frac"]:
                garments.append(det)

        garments = _nms(garments, cfg["nms_iou"])
        persons = _nms(persons, cfg["nms_iou"])
        return DetectionResult(garments=garments[: cfg["max_items"]], persons=persons)

    def detect(self, image: Image.Image) -> DetectionResult:
        boxes, phrase_probs = self._raw(image)
        result = self._select(image, boxes, phrase_probs, self.cfg["box_threshold"])
        if not result.garments:
            result = self._select(image, boxes, phrase_probs, self.cfg["retry_box_threshold"])
            result.used_retry = True
        return result


def _nms(dets: list[Detection], iou: float) -> list[Detection]:
    if not dets:
        return []
    boxes = torch.tensor(np.stack([d.box for d in dets]), dtype=torch.float32)
    scores = torch.tensor([d.score for d in dets], dtype=torch.float32)
    keep = nms(boxes, scores, iou).tolist()  # sorted by score, descending
    return [dets[i] for i in keep]


class SegformerFallback:
    """Clothes parser used only when Grounding DINO finds no garment."""

    def __init__(self, registry: ModelRegistry, cfg: dict[str, Any], max_items: int):
        self.registry = registry
        self.cfg = cfg
        self.max_items = max_items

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
        return dets[: self.max_items]

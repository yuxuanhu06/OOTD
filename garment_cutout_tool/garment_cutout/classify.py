"""Stage E: FashionCLIP zero-shot category and attribute classification."""

from __future__ import annotations

from typing import Any

import numpy as np
import torch
from PIL import Image

from .config import Labels, option_key
from .models import ModelRegistry
from .quality import adjust_probabilities


def composite_on_background(rgba: np.ndarray, background_rgb: list[int]) -> Image.Image:
    alpha = rgba[..., 3:4].astype(np.float32) / 255.0
    bg = np.array(background_rgb, dtype=np.float32).reshape(1, 1, 3)
    rgb = rgba[..., :3].astype(np.float32) * alpha + bg * (1.0 - alpha)
    return Image.fromarray(np.clip(np.round(rgb), 0, 255).astype(np.uint8))


def _softmax(x: np.ndarray) -> np.ndarray:
    e = np.exp(x - x.max())
    return e / e.sum()


def _attribute_value(key: str, option_keys: list[str]) -> Any:
    if set(option_keys) == {"true", "false"}:
        return key == "true"
    return key


class FashionClipClassifier:
    def __init__(self, registry: ModelRegistry, labels: Labels, cfg: dict[str, Any]):
        self.registry = registry
        self.labels = labels
        self.cfg = cfg
        self._text_cache: dict[tuple[str, ...], np.ndarray] = {}

    def _encode_texts(self, texts: list[str]) -> np.ndarray:
        processor, model = self.registry.classifier()
        inputs = processor(text=texts, return_tensors="pt", padding=True).to(self.registry.device)
        with torch.inference_mode():
            feats = model.get_text_features(**inputs)
        feats = torch.nn.functional.normalize(feats.float(), dim=-1)
        return feats.cpu().numpy()

    def _class_embedding(self, prompts: tuple[str, ...]) -> np.ndarray:
        """Mean of normalized embeddings over prompts x templates, renormalized."""
        if prompts not in self._text_cache:
            texts = [t.format(p) for p in prompts for t in self.labels.templates]
            mean = self._encode_texts(texts).mean(axis=0)
            self._text_cache[prompts] = mean / np.linalg.norm(mean)
        return self._text_cache[prompts]

    def _image_embedding(self, image: Image.Image) -> np.ndarray:
        processor, model = self.registry.classifier()
        inputs = processor(images=image, return_tensors="pt").to(self.registry.device)
        with torch.inference_mode():
            feats = model.get_image_features(**inputs)
        return torch.nn.functional.normalize(feats.float(), dim=-1)[0].cpu().numpy()

    def _probs(self, image_emb: np.ndarray, class_prompts: list[tuple[str, ...]]) -> np.ndarray:
        _, model = self.registry.classifier()
        text = np.stack([self._class_embedding(p) for p in class_prompts])
        scale = float(model.logit_scale.exp())
        return _softmax(scale * text @ image_emb)

    def classify(
        self, rgba: np.ndarray, *, detector_label: str | None = None, upper_body: bool = False,
        diagnostics: list[str] | None = None,
    ) -> dict[str, Any]:
        image = composite_on_background(rgba, self.cfg["background_rgb"])
        image_emb = self._image_embedding(image)

        categories = self.labels.categories
        probs = self._probs(image_emb, [c.prompts for c in categories])
        prior = self.cfg["detector_prior_factor"] if detector_label in self.cfg["detector_prior_labels"] else None
        probs, adjustments, reason = adjust_probabilities(
            probs, tuple(c.name for c in categories), self.labels.groups, prior, upper_body,
        )
        if reason is not None and diagnostics is not None:
            diagnostics.append(reason)
        order = np.argsort(-probs, kind="stable")
        top = categories[order[0]]
        top3 = [{"label": categories[i].name, "prob": round(float(probs[i]), 4)} for i in order[: self.cfg["top_k"]]]

        attributes: dict[str, Any] = {}
        attribute_probs: dict[str, dict[str, float]] = {}
        for name, spec in self.labels.attributes.items():
            if top.parent not in spec["applies_to"]:
                attributes[name] = None
                continue
            keys = list(spec["options"])
            p = self._probs(image_emb, [tuple(spec["options"][k]) for k in keys])
            attribute_probs[name] = dict(zip(keys, (float(v) for v in p)))
            attributes[name] = _attribute_value(keys[int(np.argmax(p))], keys)

        return {
            "category": top.parent,
            "label": top.name,
            "label_prob": round(float(probs[order[0]]), 4),
            "top3": top3,
            "attributes": attributes,
            "low_confidence": self._low_confidence(top.name, float(probs[order[0]]), attribute_probs),
            "adjustments": adjustments,
        }

    def _low_confidence(self, label: str, top1: float, attribute_probs: dict[str, dict[str, float]]) -> bool:
        rules = self.labels.low_confidence
        if top1 < float(rules.get("top1_below", 0.0)):
            return True
        for rule in rules.get("contradictions") or ():
            if rule["label"] != label:
                continue
            p = attribute_probs.get(rule["attribute"], {}).get(option_key(rule["value"]))
            if p is not None and p > float(rule["above"]):
                return True
        return False

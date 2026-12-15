"""Stage B (SAM masks from boxes) and stage C (optional BiRefNet refinement)."""

from __future__ import annotations

from typing import Any, Protocol

import cv2
import numpy as np
import torch
from PIL import Image

from .maskops import scaled_px
from .models import ModelRegistry
from .quality import choose_refinement


class Segmenter(Protocol):
    def segment(self, image: Image.Image, boxes: list[np.ndarray]) -> list[np.ndarray]:
        """Returns one HxW bool mask per box, in the same order."""
        ...


def expand_box(box: np.ndarray, margin_frac: float, width: int, height: int) -> np.ndarray:
    """Grows a box by `margin_frac` of its own size on every side, clipped to the image."""
    bw, bh = box[2] - box[0], box[3] - box[1]
    grown = np.array([box[0] - bw * margin_frac, box[1] - bh * margin_frac, box[2] + bw * margin_frac, box[3] + bh * margin_frac])
    return np.clip(grown, 0, [width, height, width, height])


def clip_mask_to_box(mask: np.ndarray, box: np.ndarray) -> np.ndarray:
    x0, y0 = int(np.floor(box[0])), int(np.floor(box[1]))
    x1, y1 = int(np.ceil(box[2])), int(np.ceil(box[3]))
    clipped = np.zeros_like(mask)
    clipped[y0:y1, x0:x1] = mask[y0:y1, x0:x1]
    return clipped


class SamSegmenter:
    def __init__(self, registry: ModelRegistry, cfg: dict[str, Any]):
        self.registry = registry
        self.cfg = cfg

    def segment(self, image: Image.Image, boxes: list[np.ndarray]) -> list[np.ndarray]:
        if not boxes:
            return []
        processor, model = self.registry.segmenter()
        device = self.registry.device
        inputs = processor(images=image, input_boxes=[[b.tolist() for b in boxes]], return_tensors="pt").to(device)
        with torch.inference_mode():
            embeddings = model.get_image_embeddings(inputs["pixel_values"])
            outputs = model(
                image_embeddings=embeddings,
                input_boxes=inputs["input_boxes"],
                multimask_output=self.cfg["multimask_output"],
            )
        best = outputs.iou_scores[0].argmax(dim=1)
        winning_masks = outputs.pred_masks[0, torch.arange(len(boxes), device=device), best]
        masks = processor.image_processor.post_process_masks(
            winning_masks[None, :, None].cpu(), inputs["original_sizes"].cpu(), inputs["reshaped_input_sizes"].cpu()
        )[0][:, 0].numpy()  # (boxes, H, W) bool

        w, h = image.size
        result = []
        for i, box in enumerate(boxes):
            limit = expand_box(box, self.cfg["box_clip_margin_frac"], w, h)
            result.append(clip_mask_to_box(masks[i], limit))
        return result


class BiRefNetRefiner:
    def __init__(self, registry: ModelRegistry, cfg: dict[str, Any], reference_side_px: int):
        self.registry = registry
        self.cfg = cfg
        self.reference_side_px = reference_side_px

    def _alpha(self, crop: Image.Image) -> np.ndarray:
        model = self.registry.refiner()
        size = self.cfg["input_size_px"]
        arr = np.asarray(crop.resize((size, size), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0
        arr = (arr - np.array(self.cfg["mean"], dtype=np.float32)) / np.array(self.cfg["std"], dtype=np.float32)
        tensor = torch.from_numpy(arr.transpose(2, 0, 1)).unsqueeze(0).to(self.registry.device)
        dtype = next(model.parameters()).dtype
        with torch.inference_mode():
            pred = model(tensor.to(dtype))[-1].sigmoid()[0, 0].float().cpu().numpy()
        return cv2.resize(pred, crop.size, interpolation=cv2.INTER_LINEAR)

    def refine(
        self, image: Image.Image, box: np.ndarray, sam_mask: np.ndarray, *, worn: bool = False,
    ) -> tuple[np.ndarray, bool, str | None]:
        if sam_mask.shape != image.size[::-1] or sam_mask.ndim != 2:
            raise ValueError("SAM mask and refinement image must share inference coordinates")
        return choose_refinement(
            sam_mask, lambda: self._candidate(image, box, sam_mask), worn=worn,
            min_iou=self.cfg["min_iou_with_sam"], max_area_ratio=self.cfg["max_sam_area_ratio"],
        )

    def _candidate(self, image: Image.Image, box: np.ndarray, sam_mask: np.ndarray) -> np.ndarray:
        w, h = image.size
        crop_box = expand_box(box, self.cfg["crop_margin_frac"], w, h).round().astype(int)
        x0, y0, x1, y1 = crop_box.tolist()
        if x1 - x0 < 2 or y1 - y0 < 2 or not sam_mask.any():
            return np.zeros_like(sam_mask)

        alpha = np.zeros((h, w), dtype=np.float32)
        alpha[y0:y1, x0:x1] = self._alpha(image.crop((x0, y0, x1, y1)))

        k = scaled_px(self.cfg["sam_dilate_px"], max(w, h), self.reference_side_px)
        kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * k + 1, 2 * k + 1))
        allowed = cv2.dilate(sam_mask.astype(np.uint8), kernel) > 0
        return (alpha * allowed) > self.cfg["binarize_threshold"]

"""Runs stages A-F on one image and writes the outputs."""

from __future__ import annotations

import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from PIL import Image

from . import maskops
from .classify import FashionClipClassifier
from .color import dominant_color
from .config import ConfigError, Labels
from .detect import Detection, GroundingDinoDetector, SegformerFallback, is_worn
from .io_utils import InputError, load_image, resize_longest_side, save_rgba_png, write_json
from .models import DeviceError, ModelLoadError, ModelRegistry, quiet_transformers, resolve_device
from .segment import BiRefNetRefiner, SamSegmenter

EXIT_OK = 0
EXIT_ERROR = 1
EXIT_INPUT_ERROR = 2
EXIT_MODEL_ERROR = 3

STAGES = ("detect", "segment", "refine", "classify")


@dataclass
class RunOptions:
    device: str = "cpu"
    refine: bool = False
    max_items: int = 5
    debug: bool = False


@dataclass
class RunOutput:
    result: dict[str, Any]
    exit_code: int
    out_dir: Path
    model_load_sec: float = 0.0
    notes: list[str] = field(default_factory=list)


def empty_result(source: Path) -> dict[str, Any]:
    return {
        "source": str(source),
        "image_size": None,
        "status": "error",
        "worn_by_person": False,
        "timing_sec": {**{s: 0.0 for s in STAGES}, "total": 0.0},
        "items": [],
        "error": None,
    }


def _clear_previous_outputs(out_dir: Path) -> None:
    for pattern in ("item_*.png", "debug_boxes.jpg", "debug_masks.jpg"):
        for path in out_dir.glob(pattern):
            path.unlink()


class _Timer:
    def __init__(self, timing: dict[str, float], key: str):
        self.timing, self.key = timing, key

    def __enter__(self) -> None:
        self.start = time.perf_counter()

    def __exit__(self, *exc: object) -> None:
        self.timing[self.key] += time.perf_counter() - self.start


def run(input_path: Path, out_root: Path, settings: dict[str, Any], labels: Labels, options: RunOptions) -> RunOutput:
    start = time.perf_counter()
    out_dir = out_root / input_path.stem
    result = empty_result(input_path)
    output = RunOutput(result=result, exit_code=EXIT_ERROR, out_dir=out_dir)
    try:
        _run(input_path, out_dir, settings, labels, options, output)
        output.exit_code = EXIT_OK
    except InputError as exc:
        result.update(status="error", error=str(exc))
        output.exit_code = EXIT_INPUT_ERROR
    except (ModelLoadError, DeviceError, ConfigError) as exc:
        result.update(status="error", error=str(exc))
        output.exit_code = EXIT_MODEL_ERROR
    except Exception as exc:  # noqa: BLE001 - result.json must always be written
        result.update(status="error", error=f"{type(exc).__name__}: {exc}")
        output.exit_code = EXIT_ERROR
    if output.exit_code != EXIT_OK:
        result["items"] = []
    timing = result["timing_sec"]
    timing["total"] = time.perf_counter() - start
    result["timing_sec"] = {k: round(v, 3) for k, v in timing.items()}
    write_json(result, out_dir / "result.json")
    return output


def _run(
    input_path: Path,
    out_dir: Path,
    settings: dict[str, Any],
    labels: Labels,
    options: RunOptions,
    output: RunOutput,
) -> None:
    result, timing = output.result, output.result["timing_sec"]
    image = load_image(input_path, settings["supported_extensions"], settings["min_input_side_px"])
    result["image_size"] = [image.size[0], image.size[1]]
    out_dir.mkdir(parents=True, exist_ok=True)
    _clear_previous_outputs(out_dir)

    device = resolve_device(options.device)
    quiet_transformers()
    registry = ModelRegistry(settings["models"], device)

    detect_cfg = {**settings["detect"], "max_items": options.max_items}
    detector = GroundingDinoDetector(registry, detect_cfg)
    segmenter = SamSegmenter(registry, settings["segment"])
    refiner = BiRefNetRefiner(registry, settings["refine"], settings["maskops"]["reference_side_px"])
    classifier = FashionClipClassifier(registry, labels, settings["classify"])

    load_start = time.perf_counter()
    registry.detector()
    registry.segmenter()
    registry.classifier()
    if options.refine:
        registry.refiner()
    output.model_load_sec = time.perf_counter() - load_start

    inference_image = resize_longest_side(image, settings["inference_max_side_px"])

    with _Timer(timing, "detect"):
        detections = detector.detect(inference_image)
        garments: list[Detection] = detections.garments
        if detections.used_retry and garments:
            output.notes.append("found garments only at the retry threshold")
        if not garments:
            garments = SegformerFallback(registry, settings["fallback"], options.max_items).detect(inference_image)
            if garments:
                output.notes.append("used SegFormer fallback")

    if not garments:
        result.update(status="no_garment_found", worn_by_person=False)
        if options.debug:
            _write_debug(out_dir, inference_image, [], detections.persons, [], settings)
        return

    result["worn_by_person"] = any(
        is_worn(g, detections.persons, settings["detect"]["worn_min_overlap"]) for g in garments
    )

    with _Timer(timing, "segment"):
        masks = segmenter.segment(inference_image, [g.box for g in garments])

    refine_used = [False] * len(masks)
    if options.refine:
        with _Timer(timing, "refine"):
            for i, (det, mask) in enumerate(zip(garments, masks)):
                masks[i], refine_used[i] = refiner.refine(inference_image, det.box, mask)

    full_rgb = np.asarray(image)
    kept: list[tuple[Detection, np.ndarray]] = []
    with _Timer(timing, "segment"):
        cutouts = []
        for det, mask, used in zip(garments, masks, refine_used):
            cleaned = maskops.clean_mask(mask, settings["maskops"])
            rgba = maskops.cutout(cleaned, full_rgb, settings["maskops"])
            if rgba is not None:
                cutouts.append((det, cleaned, rgba, used))

    items = []
    with _Timer(timing, "classify"):
        for index, (det, cleaned, rgba, used) in enumerate(cutouts, start=1):
            file_name = f"item_{index}.png"
            save_rgba_png(rgba, out_dir / file_name)
            item = {
                "index": index,
                "file": file_name,
                "detector_label": det.label,
                "detector_score": round(det.score, 4),
            }
            classification = classifier.classify(rgba)
            low_confidence = classification.pop("low_confidence")
            item.update(classification)
            item["dominant_color"] = dominant_color(rgba, settings["color"])
            item["refine_used"] = used
            item["low_confidence"] = low_confidence
            items.append(item)
            kept.append((det, cleaned))

    result["items"] = items
    result["status"] = "ok" if items else "no_garment_found"
    if options.debug:
        _write_debug(out_dir, inference_image, [d for d, _ in kept], detections.persons, [m for _, m in kept], settings)


_DEBUG_COLORS = [(237, 90, 139), (66, 135, 245), (46, 160, 67), (245, 166, 35), (155, 89, 182)]


def _write_debug(
    out_dir: Path,
    image: Image.Image,
    garments: list[Detection],
    persons: list[Detection],
    masks: list[np.ndarray],
    settings: dict[str, Any],
) -> None:
    quality = [cv2.IMWRITE_JPEG_QUALITY, int(settings["debug"]["jpeg_quality"])]
    base = cv2.cvtColor(np.asarray(image), cv2.COLOR_RGB2BGR)

    boxes_img = base.copy()
    for det in persons:
        _draw_box(boxes_img, det.box, f"person {det.score:.2f}", (160, 160, 160))
    for i, det in enumerate(garments):
        _draw_box(boxes_img, det.box, f"{i + 1}: {det.label} {det.score:.2f}", _DEBUG_COLORS[i % len(_DEBUG_COLORS)])
    cv2.imwrite(str(out_dir / "debug_boxes.jpg"), boxes_img, quality)

    masks_img = base.astype(np.float32)
    for i, mask in enumerate(masks):
        r, g, b = _DEBUG_COLORS[i % len(_DEBUG_COLORS)]
        masks_img[mask] = masks_img[mask] * 0.45 + np.array([b, g, r], dtype=np.float32) * 0.55
    cv2.imwrite(str(out_dir / "debug_masks.jpg"), np.clip(masks_img, 0, 255).astype(np.uint8), quality)


def _draw_box(img: np.ndarray, box: np.ndarray, text: str, rgb: tuple[int, int, int]) -> None:
    color = (rgb[2], rgb[1], rgb[0])
    x0, y0, x1, y1 = (int(round(v)) for v in box)
    cv2.rectangle(img, (x0, y0), (x1, y1), color, 2)
    (tw, th), _ = cv2.getTextSize(text, cv2.FONT_HERSHEY_SIMPLEX, 0.5, 1)
    ty = max(th + 4, y0)
    cv2.rectangle(img, (x0, ty - th - 4), (x0 + tw + 4, ty), color, -1)
    cv2.putText(img, text, (x0 + 2, ty - 3), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)

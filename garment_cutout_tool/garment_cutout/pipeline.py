"""Runs stages A-F on one image and writes the outputs."""

from __future__ import annotations

import time
from collections.abc import Callable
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
from .detect import Detection, GroundingDinoDetector, SegformerFallback, describe, is_worn, log_detection
from .io_utils import InputError, load_image, resize_longest_side, save_rgba_png, write_json
from .models import DeviceError, ModelLoadError, ModelRegistry, quiet_transformers, resolve_device
from .quality import contained_masks, containment_pairs, is_upper_body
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
    inference_max_side: int | None = None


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
    for pattern in (
        "item_*.png", "debug_boxes.jpg", "debug_masks.jpg", "debug_refinement.jpg",
        "debug_instance_*.png", "debug_detections.json",
    ):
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

    detect_cfg = settings["detect"]
    detector = GroundingDinoDetector(registry, detect_cfg)
    segmenter = SamSegmenter(registry, settings["segment"])
    refiner = BiRefNetRefiner(registry, settings["refine"], settings["maskops"]["reference_side_px"])
    classifier = FashionClipClassifier(registry, labels, settings["classify"])

    def load_model(loader: Callable[[], Any]) -> None:
        start = time.perf_counter()
        try:
            loader()
        finally:
            output.model_load_sec += time.perf_counter() - start

    max_side = options.inference_max_side
    if max_side is None:
        max_side = settings.get("inference_max_side", settings.get("inference_max_side_px"))
    if type(max_side) is not int or max_side < 1:
        raise ConfigError("inference_max_side must be a positive integer")
    inference_image = resize_longest_side(image, max_side)

    load_model(registry.detector)
    with _Timer(timing, "detect"):
        detections = detector.detect(inference_image, debug=options.debug)
    garments = detections.garments
    trace = detections.trace

    def record(det: Detection, reason: str, other: Detection | None = None) -> None:
        if options.debug:
            log_detection(trace, det, reason, other)

    if not garments:
        load_model(registry.fallback_parser)
        with _Timer(timing, "detect"):
            garments = SegformerFallback(registry, settings["fallback"]).detect(inference_image)
        if garments:
            output.notes.append("used SegFormer fallback")

    if not garments:
        result.update(status="no_garment_found", worn_by_person=False)
        if options.debug:
            _write_debug(out_dir, inference_image, detections.persons, [], trace, settings)
        return

    boxes = [g.box for g in garments]
    pairs = containment_pairs(boxes, detect_cfg["containment_box_ratio"])
    for small, large in pairs:
        record(garments[small], "containment_box_candidate", garments[large])
    load_model(registry.segmenter)
    with _Timer(timing, "segment"):
        sam_masks = segmenter.segment(inference_image, boxes)
        if len(sam_masks) != len(garments):
            raise RuntimeError("SAM returned a different number of masks than garment boxes")
        suppressed = contained_masks(sam_masks, pairs, detect_cfg["containment_mask_ratio"])

    person_boxes = [person.box for person in detections.persons]
    full_rgb = np.asarray(image)
    kept = []
    items = []
    refiner_loaded = classifier_loaded = False
    for i, (det, sam_mask) in enumerate(zip(garments, sam_masks)):
        if i in suppressed:
            record(det, "containment_mask_suppressed", garments[suppressed[i]])
            continue
        if len(items) >= options.max_items:
            record(det, "max_items")
            continue
        if not sam_mask.any():
            record(det, "empty_sam_mask")
            continue
        worn = is_worn(det, detections.persons, detect_cfg["worn_min_overlap"])
        upper = worn and is_upper_body(det.box, sam_mask, person_boxes, settings["classify"]["upper_body_cutoff"])
        mask, used, reason = sam_mask, False, None
        if options.refine:
            if not worn and not refiner_loaded:
                load_model(registry.refiner)
                refiner_loaded = True
            with _Timer(timing, "refine"):
                mask, used, reason = refiner.refine(inference_image, det.box, sam_mask, worn=worn)
        with _Timer(timing, "segment"):
            cleaned = maskops.clean_mask(mask, settings["maskops"])
            rgba = maskops.cutout(cleaned, full_rgb, settings["maskops"])
        if rgba is None:
            record(det, "empty_cleaned_mask")
            continue

        if not classifier_loaded:
            load_model(registry.classifier)
            classifier_loaded = True
        with _Timer(timing, "classify"):
            index = len(items) + 1
            file_name = f"item_{index}.png"
            diagnostics: list[str] = []
            classification = classifier.classify(rgba, detector_label=det.label, upper_body=upper, diagnostics=diagnostics)
            for diagnostic in diagnostics:
                output.notes.append(f"item {index}: {diagnostic}")
                record(det, diagnostic)
            item = {
                "index": index,
                "file": file_name,
                "detector_label": det.label,
                "detector_score": round(det.score, 4),
                **classification,
                "dominant_color": dominant_color(rgba, settings["color"]),
                "refine_used": used,
                "refine_skipped_reason": reason,
            }
            save_rgba_png(rgba, out_dir / file_name)
            items.append(item)
            result["worn_by_person"] |= worn
            if options.debug:
                kept.append((det, sam_mask, mask, cleaned))
                record(det, "output")

    result["items"] = items
    result["status"] = "ok" if items else "no_garment_found"
    if options.debug:
        _write_debug(out_dir, inference_image, detections.persons, kept, trace, settings)


_DEBUG_COLORS = [(237, 90, 139), (66, 135, 245), (46, 160, 67), (245, 166, 35), (155, 89, 182)]


def _write_debug(
    out_dir: Path,
    image: Image.Image,
    persons: list[Detection],
    kept: list[tuple[Detection, np.ndarray, np.ndarray, np.ndarray]],
    trace: list[dict[str, Any]],
    settings: dict[str, Any],
) -> None:
    quality = [cv2.IMWRITE_JPEG_QUALITY, int(settings["debug"]["jpeg_quality"])]
    base = cv2.cvtColor(np.asarray(image), cv2.COLOR_RGB2BGR)

    boxes_img = base.copy()
    for det in persons:
        _draw_box(boxes_img, det.box, f"person {det.score:.2f}", (160, 160, 160))
    for i, (det, _, _, _) in enumerate(kept):
        _draw_box(boxes_img, det.box, f"{i + 1}: {det.label} {det.score:.2f}", _DEBUG_COLORS[i % len(_DEBUG_COLORS)])
    _write_jpeg(out_dir / "debug_boxes.jpg", boxes_img, quality)
    _write_jpeg(out_dir / "debug_masks.jpg", _overlay(base, [entry[3] for entry in kept]), quality)
    sam = _overlay(base, [entry[1] for entry in kept])
    accepted = _overlay(base, [entry[2] for entry in kept])
    for img, text in ((sam, "Original SAM"), (accepted, "Accepted mask before cleanup")):
        cv2.putText(img, text, (10, 25), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2, cv2.LINE_AA)
    _write_jpeg(out_dir / "debug_refinement.jpg", np.hstack((sam, accepted)), quality)

    instances = []
    for i, (det, _, _, cleaned) in enumerate(kept, start=1):
        mask_file = f"debug_instance_{i}.png"
        Image.fromarray(cleaned.astype(np.uint8) * 255).save(out_dir / mask_file)
        instances.append({**describe(det), "index": i, "mask": mask_file})
    write_json({"inference_size": list(image.size), "instances": instances, "events": trace},
               out_dir / "debug_detections.json")


def _write_jpeg(path: Path, image: np.ndarray, quality: list[int]) -> None:
    if not cv2.imwrite(str(path), image, quality):
        raise OSError(f"Could not write debug image: {path}")


def _overlay(base: np.ndarray, masks: list[np.ndarray]) -> np.ndarray:
    img = base.astype(np.float32)
    for i, mask in enumerate(masks):
        r, g, b = _DEBUG_COLORS[i % len(_DEBUG_COLORS)]
        img[mask] = img[mask] * 0.45 + np.array([b, g, r], dtype=np.float32) * 0.55
    return np.clip(img, 0, 255).astype(np.uint8)


def _draw_box(img: np.ndarray, box: np.ndarray, text: str, rgb: tuple[int, int, int]) -> None:
    color = (rgb[2], rgb[1], rgb[0])
    x0, y0, x1, y1 = (int(round(v)) for v in box)
    cv2.rectangle(img, (x0, y0), (x1, y1), color, 2)
    (tw, th), _ = cv2.getTextSize(text, cv2.FONT_HERSHEY_SIMPLEX, 0.5, 1)
    ty = max(th + 4, y0)
    cv2.rectangle(img, (x0, ty - th - 4), (x0 + tw + 4, ty), color, -1)
    cv2.putText(img, text, (x0 + 2, ty - 3), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)

"""Score debug instances against exhaustively annotated local images."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from garment_cutout.config import load_settings
from garment_cutout.io_utils import write_json
from garment_cutout.maskops import iou
from garment_cutout.quality import box_area, intersection_area


def match_boxes(
    predicted: list[np.ndarray], truth: list[np.ndarray], min_iou: float,
) -> dict[int, int]:
    """Maximum-cardinality one-to-one assignment, preferring higher IoU locally."""
    adjacency = []
    for prediction in predicted:
        matches = []
        for i, actual in enumerate(truth):
            overlap = intersection_area(prediction, actual)
            union = box_area(prediction) + box_area(actual) - overlap
            if union > 0 and overlap / union >= min_iou:
                matches.append((i, overlap / union))
        adjacency.append([i for i, _ in sorted(matches, key=lambda match: -match[1])])

    assigned: dict[int, int] = {}

    def assign(pred: int, visited: set[int]) -> bool:
        for actual in adjacency[pred]:
            if actual in visited:
                continue
            visited.add(actual)
            if actual not in assigned or assign(assigned[actual], visited):
                assigned[actual] = pred
                return True
        return False

    for i in range(len(predicted)):
        assign(i, set())
    return {pred: actual for actual, pred in assigned.items()}


def score(
    roots: list[Path], annotations: dict, min_iou: float, excluded_truth_labels: frozenset[str] = frozenset(),
) -> dict:
    rows = []
    for name, actual in annotations.items():
        actual = [garment for garment in actual if garment.get("label") not in excluded_truth_labels]
        folders = [root / Path(name).stem for root in roots if (root / Path(name).stem / "result.json").is_file()]
        if len(folders) != 1:
            raise ValueError(f"{name}: expected one result folder, found {len(folders)}")
        folder = folders[0]
        result = json.loads((folder / "result.json").read_text())
        if result["status"] == "error":
            raise ValueError(f"{name}: {result['error']}")
        debug = json.loads((folder / "debug_detections.json").read_text())
        inst = debug["instances"]
        width, height = result["image_size"]
        iw, ih = debug["inference_size"]
        to_original = np.array([width / iw, height / ih, width / iw, height / ih])
        predicted = [np.asarray(d["box"]) * to_original for d in inst]
        matched = match_boxes(predicted, [np.asarray(d["box"]) for d in actual], min_iou)
        mask_ious, labels = [], []
        for pred_idx, gt_idx in matched.items():
            detection, garment = inst[pred_idx], actual[gt_idx]
            label = result["items"][detection["index"] - 1]["label"]
            if garment.get("label") is not None:
                labels.append(label == garment["label"])
            if garment.get("polygon"):
                target = Image.new("1", (width, height))
                ImageDraw.Draw(target).polygon([tuple(xy) for xy in garment["polygon"]], fill=1)
                with Image.open(folder / detection["mask"]) as mask:
                    full = mask.resize(target.size, Image.Resampling.NEAREST)
                    mask_ious.append(iou(np.asarray(full), np.asarray(target)))
        rows.append({
            "image": name, "predictions": len(predicted), "truth": len(actual), "matched": len(matched),
            "correct_labels": sum(labels), "scored_labels": len(labels), "mask_ious": mask_ious,
            "unmatched_truth": [d["label"] for i, d in enumerate(actual) if i not in matched.values()],
            "unmatched_predictions": [item["label"] for i, item in enumerate(result["items"]) if i not in matched],
        })

    def count(key: str) -> int:
        return sum(row[key] for row in rows)

    def ratio(a: int, b: int) -> float | None:
        return a / b if b else None

    masks = [v for row in rows for v in row["mask_ious"]]
    return {
        "box_match_iou": min_iou, "excluded_truth_labels": sorted(excluded_truth_labels),
        "predictions": count("predictions"), "truth": count("truth"),
        "matched": count("matched"), "precision": ratio(count("matched"), count("predictions")),
        "recall": ratio(count("matched"), count("truth")),
        "classification_accuracy_on_matched_known_labels": ratio(count("correct_labels"), count("scored_labels")),
        "correct_labels": count("correct_labels"), "scored_labels": count("scored_labels"),
        "mean_mask_iou_on_matched_annotated_masks": sum(masks) / len(masks) if masks else None,
        "scored_masks": len(masks), "images": rows,
    }


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("predictions", type=Path, nargs="+")
    p.add_argument("annotations", type=Path)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--include-in", type=Path, help="score only annotated images present in this input directory")
    p.add_argument("--only", nargs="+", help="score only these annotated filenames")
    args = p.parse_args()
    cfg = load_settings()["evaluation"]
    annotations = json.loads(args.annotations.read_text())
    if args.include_in is not None:
        annotations = {name: values for name, values in annotations.items() if (args.include_in / name).is_file()}
    if args.only is not None:
        missing = set(args.only) - annotations.keys()
        if missing:
            p.error(f"Missing annotations for {', '.join(sorted(missing))}")
        annotations = {name: annotations[name] for name in args.only}
    if not annotations:
        p.error("No annotations to score")
    report = score(
        args.predictions, annotations,
        cfg["box_match_iou"], frozenset(cfg["excluded_truth_labels"]),
    )
    write_json(report, args.out)
    print(json.dumps({key: value for key, value in report.items() if key != "images"}, indent=2))


if __name__ == "__main__":
    main()

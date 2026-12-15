"""Run matched local CPU benchmarks and collect side-by-side debug overlays."""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import sys

from PIL import Image, ImageDraw


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--sides", type=int, nargs="+", required=True)
    parser.add_argument("--refine", action="store_true")
    parser.add_argument("images", type=Path, nargs="+")
    args = parser.parse_args()
    if any(side < 1 for side in args.sides) or len(set(args.sides)) != len(args.sides):
        parser.error("--sides must be distinct positive sizes")
    if len({image.stem for image in args.images}) != len(args.images):
        parser.error("Image stems must be unique")

    os.environ["HF_HUB_OFFLINE"] = "1"
    sys.path.insert(0, str(args.project.resolve()))
    from garment_cutout.config import load_labels, load_settings
    from garment_cutout.io_utils import write_json
    from garment_cutout.pipeline import RunOptions, run

    settings, labels = load_settings(), load_labels()
    # Support the old spelling when running against a pre-change snapshot.
    size_key = "inference_max_side" if "inference_max_side" in settings else "inference_max_side_px"
    results = []
    report = {
        "device": "cpu",
        "cpu_threads": os.cpu_count() or 1,
        "model_revisions": settings["models"],
        "refine": args.refine,
        "runs": results,
    }
    for i, image in enumerate(args.images):
        # Alternate order to distribute effects from warming and thermal throttling.
        sides = args.sides if i % 2 == 0 else list(reversed(args.sides))
        for side in sides:
            output = run(
                image, args.out / str(side), {**settings, size_key: side}, labels,
                RunOptions(device="cpu", refine=args.refine, max_items=settings["detect"]["max_items"], debug=True),
            )
            result = output.result
            row = {
                "image": image.name, "side": side, "status": result["status"],
                "labels": [item["label"] for item in result["items"]],
                "model_load_sec": round(output.model_load_sec, 3),
                "runtime_excluding_model_load_sec": round(result["timing_sec"]["total"] - output.model_load_sec, 3),
                "total_sec": result["timing_sec"]["total"],
            }
            results.append(row)
            write_json(report, args.out / "benchmark.json")
            if output.exit_code:
                raise SystemExit(f"{image.name} @ {side}: {result['error']}")
            print(f"{image.name} @ {side}: {row['labels']} | {row['total_sec']:.2f}s total, "
                  f"{row['model_load_sec']:.2f}s model load", flush=True)

        if len(args.sides) == 2:
            with Image.open(image) as source:
                left_side, right_side = args.sides
                size = max(args.sides)
                w, h = source.size
                frame = (max(1, round(w * size / max(w, h))), max(1, round(h * size / max(w, h))))
            head = 28
            sheet = Image.new("RGB", (2 * frame[0], frame[1] + head), (28, 28, 28))
            draw = ImageDraw.Draw(sheet)
            for idx, side in enumerate((left_side, right_side)):
                x = idx * frame[0]
                draw.text((x + 7, 7), f"{side}px | {image.name}", fill="white")
                with Image.open(args.out / str(side) / image.stem / "debug_masks.jpg") as overlay:
                    sheet.paste(overlay.resize(frame, Image.Resampling.BILINEAR), (x, head))
            sheet.save(args.out / f"{image.stem}_comparison.jpg", quality=94)

    for side in args.sides:
        rows = [r for r in results if r["side"] == side]
        mean_runtime = sum(r["runtime_excluding_model_load_sec"] for r in rows) / len(rows)
        mean_load = sum(r["model_load_sec"] for r in rows) / len(rows)
        print(f"Summary {side}px: {len(rows)} photos, mean runtime {mean_runtime:.2f}s, mean model load {mean_load:.2f}s")


if __name__ == "__main__":
    main()

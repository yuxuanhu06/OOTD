"""Command line entry point: python -m garment_cutout.cli INPUT [options]."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from .config import ConfigError, load_labels, load_settings
from .io_utils import write_json
from .pipeline import EXIT_MODEL_ERROR, RunOptions, empty_result, run


def build_parser(settings: dict) -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python -m garment_cutout.cli",
        description="Cut garments out of one photo (transparent PNGs) and classify them. Runs locally.",
    )
    parser.add_argument("input", type=Path, help="image file (.jpg, .jpeg, .png, .webp)")
    parser.add_argument("--out", type=Path, default=Path("./output"), help="output directory (default: ./output)")
    parser.add_argument("--device", default=settings["device"], choices=["cpu", "cuda", "mps"], help="default: cpu")
    parser.add_argument(
        "--refine",
        action=argparse.BooleanOptionalAction,
        default=bool(settings["refine"]["enabled"]),
        help="refine mask edges with BiRefNet_lite (slower; default: off)",
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=int(settings["detect"]["max_items"]),
        help="maximum number of garments to cut out (default: %(default)s)",
    )
    parser.add_argument(
        "--inference-max-side", type=int,
        help="override the shared inference image's longest side (default: from config)",
    )
    parser.add_argument("--debug", action="store_true", help="write box and mask overlays and filtering diagnostics")
    return parser


def summarize(result: dict, out_dir: Path, model_load_sec: float, notes: list[str]) -> str:
    name = Path(result["source"]).name
    total = result["timing_sec"]["total"]
    if result["status"] == "error":
        return f"{name}: error - {result['error']} -> {out_dir / 'result.json'}"
    if result["status"] == "no_garment_found":
        return f"{name}: no garment found ({total:.1f}s) -> {out_dir}"
    parts = []
    for item in result["items"]:
        color = (item.get("dominant_color") or {}).get("name", "?")
        flag = " low-confidence" if item["low_confidence"] else ""
        parts.append(f"{item['file']} {item['label']} {item['label_prob']:.2f} {color}{flag}")
    worn = ", worn" if result["worn_by_person"] else ""
    extra = f" [{'; '.join(notes)}]" if notes else ""
    return (
        f"{name}: {len(parts)} item(s){worn}: " + ", ".join(parts)
        + f" ({total:.1f}s, of which model load {model_load_sec:.1f}s){extra} -> {out_dir}"
    )


def main(argv: list[str] | None = None) -> int:
    try:
        settings = load_settings()
        labels = load_labels()
    except ConfigError as exc:
        print(f"config error: {exc}", file=sys.stderr)
        return EXIT_MODEL_ERROR

    args = build_parser(settings).parse_args(argv)
    if args.max_items < 1 or (args.inference_max_side is not None and args.inference_max_side < 1):
        result = empty_result(args.input)
        flag = "--max-items" if args.max_items < 1 else "--inference-max-side"
        result["error"] = f"{flag} must be at least 1"
        out_dir = args.out / args.input.stem
        write_json(result, out_dir / "result.json")
        print(f"{args.input.name}: error - {result['error']}", file=sys.stderr)
        return 2

    output = run(
        args.input,
        args.out,
        settings,
        labels,
        RunOptions(device=args.device, refine=args.refine, max_items=args.max_items, debug=args.debug,
                   inference_max_side=args.inference_max_side),
    )
    line = summarize(output.result, output.out_dir, output.model_load_sec, output.notes)
    print(line, file=sys.stderr if output.exit_code else sys.stdout)
    return output.exit_code


if __name__ == "__main__":
    sys.exit(main())

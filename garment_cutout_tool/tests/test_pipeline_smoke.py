"""Smoke tests. The per-sample tests run the full models and are skipped when samples/ is empty."""

import json
import subprocess
import sys
from pathlib import Path

import numpy as np
import pytest
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SAMPLES = sorted(
    p for p in (ROOT / "samples").glob("*") if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}
)
TOP_KEYS = {"source", "image_size", "status", "worn_by_person", "timing_sec", "items", "error"}
ITEM_KEYS = {
    "index", "file", "detector_label", "detector_score", "category", "label", "label_prob",
    "top3", "attributes", "dominant_color", "refine_used", "low_confidence",
    "adjustments", "refine_skipped_reason",
}


def run_cli(*args):
    return subprocess.run(
        [sys.executable, "-m", "garment_cutout.cli", *map(str, args)],
        cwd=ROOT, capture_output=True, text=True, timeout=1800,
    )


def read_result(out_dir: Path, stem: str) -> dict:
    data = json.loads((out_dir / stem / "result.json").read_text())
    assert set(data) == TOP_KEYS
    assert set(data["timing_sec"]) == {"detect", "segment", "refine", "classify", "total"}
    return data


def test_unreadable_file_writes_error_result(tmp_path):
    bad = tmp_path / "broken.jpg"
    bad.write_bytes(b"not an image")
    proc = run_cli(bad, "--out", tmp_path / "out")
    assert proc.returncode != 0
    data = read_result(tmp_path / "out", "broken")
    assert data["status"] == "error" and data["items"] == [] and "broken.jpg" in data["error"]


def test_unsupported_extension(tmp_path):
    bad = tmp_path / "photo.gif"
    Image.new("RGB", (100, 100)).save(bad)
    proc = run_cli(bad, "--out", tmp_path / "out")
    assert proc.returncode != 0
    assert "Unsupported file type" in read_result(tmp_path / "out", "photo")["error"]


def test_too_small_image(tmp_path):
    small = tmp_path / "tiny.png"
    Image.new("RGB", (40, 200)).save(small)
    proc = run_cli(small, "--out", tmp_path / "out")
    assert proc.returncode != 0
    assert "too small" in read_result(tmp_path / "out", "tiny")["error"]


def test_invalid_resolution(tmp_path):
    proc = run_cli("photo.jpg", "--inference-max-side", "0", "--out", tmp_path / "out")
    assert proc.returncode != 0
    data = read_result(tmp_path / "out", "photo")
    assert data["status"] == "error" and "--inference-max-side" in data["error"]


@pytest.mark.skipif(not SAMPLES, reason="samples/ is empty")
@pytest.mark.parametrize("refine", [False, True], ids=["no-refine", "refine"])
@pytest.mark.parametrize("sample", SAMPLES, ids=[p.name for p in SAMPLES])
def test_sample(sample, refine, tmp_path):
    out = tmp_path / "out"
    proc = run_cli(sample, "--out", out, "--debug", "--refine" if refine else "--no-refine")
    assert proc.returncode == 0, proc.stderr
    data = read_result(out, sample.stem)
    assert data["status"] in {"ok", "no_garment_found"}
    assert (data["status"] == "ok") == bool(data["items"])
    for item in data["items"]:
        assert set(item) == ITEM_KEYS
        assert len(item["top3"]) == 3
        png = Image.open(out / sample.stem / item["file"])
        assert png.mode == "RGBA"
        rgba = np.asarray(png)
        assert (rgba[..., 3] > 0).any()
        assert (rgba[rgba[..., 3] == 0, :3] == 0).all()
        if not refine:
            assert item["refine_used"] is False
    assert (out / sample.stem / "debug_boxes.jpg").exists()
    assert (out / sample.stem / "debug_refinement.jpg").exists()

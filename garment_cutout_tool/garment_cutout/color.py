"""Stage F: dominant color via k-means in CIELAB, named from the config palette."""

from __future__ import annotations

from typing import Any

import cv2
import numpy as np


def _rgb_to_lab(rgb_u8: np.ndarray) -> np.ndarray:
    """(N, 3) uint8 RGB -> (N, 3) float32 CIELAB (L in 0..100)."""
    arr = (rgb_u8.reshape(-1, 1, 3).astype(np.float32)) / 255.0
    return cv2.cvtColor(arr, cv2.COLOR_RGB2LAB).reshape(-1, 3)


def _lab_to_rgb(lab: np.ndarray) -> np.ndarray:
    rgb = cv2.cvtColor(lab.reshape(-1, 1, 3).astype(np.float32), cv2.COLOR_LAB2RGB).reshape(-1, 3)
    return np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)


def _hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16)


def rgb_to_hex(rgb: np.ndarray) -> str:
    return "#{:02X}{:02X}{:02X}".format(*(int(c) for c in rgb))


def nearest_color_name(rgb: np.ndarray, palette: dict[str, str]) -> str:
    names = list(palette)
    palette_lab = _rgb_to_lab(np.array([_hex_to_rgb(palette[n]) for n in names], dtype=np.uint8))
    lab = _rgb_to_lab(np.asarray(rgb, dtype=np.uint8).reshape(1, 3))[0]
    return names[int(np.argmin(np.linalg.norm(palette_lab - lab, axis=1)))]


def dominant_color(rgba: np.ndarray, cfg: dict[str, Any]) -> dict[str, str] | None:
    """{"hex": "#RRGGBB", "name": ...} of the largest k-means cluster, or None if nothing is opaque."""
    pixels = rgba[rgba[..., 3] >= cfg["min_alpha"]][:, :3]
    if pixels.shape[0] == 0:
        return None
    rng = np.random.default_rng(cfg["seed"])
    if pixels.shape[0] > cfg["max_pixels"]:
        pixels = pixels[rng.choice(pixels.shape[0], cfg["max_pixels"], replace=False)]

    lab = _rgb_to_lab(pixels)
    unique = np.unique(lab, axis=0)
    k = int(min(cfg["k"], unique.shape[0]))
    if k <= 1:
        center = lab.mean(axis=0)
    else:
        cv2.setRNGSeed(int(cfg["seed"]))
        criteria = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 50, 0.1)
        _, labels, centers = cv2.kmeans(lab, k, None, criteria, 3, cv2.KMEANS_PP_CENTERS)
        counts = np.bincount(labels.ravel(), minlength=k)
        center = centers[int(np.argmax(counts))]

    rgb = _lab_to_rgb(center)[0]
    return {"hex": rgb_to_hex(rgb), "name": nearest_color_name(rgb, cfg["palette"])}

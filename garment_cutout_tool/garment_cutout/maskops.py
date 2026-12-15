"""Stage D: mask cleanup, feathering, cropping and RGBA composition (pure numpy / OpenCV)."""

from __future__ import annotations

from typing import Any

import cv2
import numpy as np


def scaled_px(px: float, side: int, reference_side: int) -> int:
    """A pixel size defined at `reference_side` scaled to an image whose longest side is `side`."""
    return max(1, int(round(px * side / reference_side)))


def iou(a: np.ndarray, b: np.ndarray) -> float:
    a, b = a.astype(bool), b.astype(bool)
    union = np.logical_or(a, b).sum()
    return float(np.logical_and(a, b).sum() / union) if union else 0.0


def open_close(mask: np.ndarray, kernel_px: int) -> np.ndarray:
    """Morphological opening (removes specks) then closing (fills small gaps)."""
    size = kernel_px | 1
    if size <= 1:
        return mask.astype(bool)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (size, size))
    m = mask.astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, kernel)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, kernel)
    return m > 0


def keep_main_components(mask: np.ndarray, min_frac: float) -> np.ndarray:
    """Keeps the largest connected component and every component >= `min_frac` of its area."""
    count, labels, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), connectivity=8)
    if count <= 1:
        return np.zeros(mask.shape, dtype=bool)
    areas = stats[1:, cv2.CC_STAT_AREA]
    keep = np.nonzero(areas >= areas.max() * min_frac)[0] + 1
    return np.isin(labels, keep)


def fill_holes(mask: np.ndarray) -> np.ndarray:
    """Fills background regions that are not connected to the image border."""
    m = mask.astype(np.uint8)
    h, w = m.shape
    padded = np.zeros((h + 2, w + 2), dtype=np.uint8)
    padded[1:-1, 1:-1] = m
    flood = padded.copy()
    cv2.floodFill(flood, np.zeros((h + 4, w + 4), dtype=np.uint8), (0, 0), 1)
    holes = flood[1:-1, 1:-1] == 0
    return mask.astype(bool) | holes


def upscale_nearest(mask: np.ndarray, size_wh: tuple[int, int]) -> np.ndarray:
    if mask.shape[::-1] == tuple(size_wh):
        return mask.astype(bool)
    return cv2.resize(mask.astype(np.uint8), size_wh, interpolation=cv2.INTER_NEAREST) > 0


def feather(mask: np.ndarray, sigma_px: float) -> np.ndarray:
    """Soft alpha in [0, 1] from a binary mask."""
    alpha = mask.astype(np.float32)
    if sigma_px > 0:
        alpha = cv2.GaussianBlur(alpha, (0, 0), sigmaX=sigma_px, sigmaY=sigma_px)
    return np.clip(alpha, 0.0, 1.0)


def to_alpha_u8(alpha: np.ndarray) -> np.ndarray:
    return np.round(np.clip(alpha, 0.0, 1.0) * 255.0).astype(np.uint8)


def compose_rgba(rgb: np.ndarray, alpha_u8: np.ndarray) -> np.ndarray:
    """RGBA image; RGB is set to 0 wherever alpha is 0."""
    rgba = np.dstack([rgb.astype(np.uint8), alpha_u8.astype(np.uint8)])
    rgba[alpha_u8 == 0, :3] = 0
    return rgba


def crop_with_margin(rgba: np.ndarray, margin_frac: float) -> np.ndarray | None:
    """Crops to the non-transparent area plus a transparent margin. None if fully transparent."""
    ys, xs = np.nonzero(rgba[..., 3])
    if ys.size == 0:
        return None
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    margin = int(round(max(y1 - y0, x1 - x0) * margin_frac))
    out = np.zeros((y1 - y0 + 2 * margin, x1 - x0 + 2 * margin, 4), dtype=np.uint8)
    out[margin : margin + (y1 - y0), margin : margin + (x1 - x0)] = rgba[y0:y1, x0:x1]
    return out


def clean_mask(mask: np.ndarray, cfg: dict[str, Any]) -> np.ndarray:
    """Open/close, drop small components and fill holes, at inference resolution."""
    side = max(mask.shape)
    kernel = scaled_px(cfg["morph_kernel_px"], side, cfg["reference_side_px"])
    m = open_close(mask, kernel)
    m = keep_main_components(m, cfg["min_component_frac"])
    return fill_holes(m)


def cutout(cleaned_mask: np.ndarray, full_rgb: np.ndarray, cfg: dict[str, Any]) -> np.ndarray | None:
    """Cuts the garment out of the full-resolution image using a cleaned inference-resolution mask.

    Returns the cropped RGBA image, or None if the mask is empty.
    """
    h, w = full_rgb.shape[:2]
    alpha = to_alpha_u8(feather(upscale_nearest(cleaned_mask, (w, h)), cfg["feather_sigma_px"]))
    return crop_with_margin(compose_rgba(full_rgb, alpha), cfg["crop_margin_frac"])

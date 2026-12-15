"""Image loading, validation and output writing."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError


class InputError(ValueError):
    """The input image cannot be used. The message is shown to the user."""


def load_image(path: Path, supported_extensions: list[str], min_side_px: int) -> Image.Image:
    """Reads an image, applies EXIF orientation and converts it to RGB."""
    if not path.exists():
        raise InputError(f"Input file not found: {path}")
    if not path.is_file():
        raise InputError(f"Input is not a file (only single images are supported): {path}")
    if path.suffix.lower() not in supported_extensions:
        raise InputError(
            f"Unsupported file type '{path.suffix}'. Supported: {', '.join(supported_extensions)}"
        )
    try:
        with Image.open(path) as img:
            img.load()
            img = ImageOps.exif_transpose(img)
            if img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info):
                rgba = img.convert("RGBA")
                background = Image.new("RGBA", rgba.size, (255, 255, 255, 255))
                img = Image.alpha_composite(background, rgba).convert("RGB")
            else:
                img = img.convert("RGB")
    except (UnidentifiedImageError, OSError, SyntaxError) as exc:
        raise InputError(f"Could not read image {path.name}: the file is damaged or not an image ({exc})") from exc

    if min(img.size) < min_side_px:
        raise InputError(
            f"Image is too small ({img.size[0]}x{img.size[1]} px); the shorter side must be at least {min_side_px} px"
        )
    return img


def resize_longest_side(img: Image.Image, max_side: int) -> Image.Image:
    """Downscales so the longest side is at most `max_side`. Never upscales."""
    w, h = img.size
    scale = max_side / max(w, h)
    if scale >= 1.0:
        return img.copy()
    return img.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.Resampling.BICUBIC)


def save_rgba_png(rgba: np.ndarray, path: Path) -> None:
    if rgba.dtype != np.uint8 or rgba.ndim != 3 or rgba.shape[2] != 4:
        raise ValueError("expected an HxWx4 uint8 array")
    Image.fromarray(rgba).save(path, format="PNG", optimize=True)


def write_json(data: dict[str, Any], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp.replace(path)

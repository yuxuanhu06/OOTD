import numpy as np

from garment_cutout.color import dominant_color, nearest_color_name
from garment_cutout.config import load_settings

CFG = load_settings()["color"]


def solid(rgb, size=32):
    img = np.zeros((size, size, 4), dtype=np.uint8)
    img[..., :3] = rgb
    img[..., 3] = 255
    return img


def test_pure_red_is_red():
    result = dominant_color(solid((255, 0, 0)), CFG)
    assert result["name"] == "red"
    assert result["hex"] == "#FF0000"


def test_basic_colors():
    assert dominant_color(solid((255, 255, 255)), CFG)["name"] == "white"
    assert dominant_color(solid((0, 0, 0)), CFG)["name"] == "black"
    assert dominant_color(solid((20, 60, 200)), CFG)["name"] == "blue"


def test_transparent_pixels_are_ignored():
    img = solid((255, 0, 0))
    img[:, :20, :3] = (0, 0, 255)
    img[:, :20, 3] = 0  # blue area is transparent
    assert dominant_color(img, CFG)["name"] == "red"


def test_largest_cluster_wins():
    img = solid((255, 0, 0))
    img[:8] = (0, 0, 0, 255)  # 25% black, 75% red
    assert dominant_color(img, CFG)["name"] == "red"


def test_fully_transparent_returns_none():
    img = solid((255, 0, 0))
    img[..., 3] = 0
    assert dominant_color(img, CFG) is None


def test_palette_lookup():
    assert nearest_color_name(np.array([30, 40, 70]), CFG["palette"]) == "navy"
    assert nearest_color_name(np.array([0x34, 0x36, 0x3A]), CFG["palette"]) == "dark gray"
    assert nearest_color_name(np.array([0x3B, 0x4C, 0x64]), CFG["palette"]) == "navy"

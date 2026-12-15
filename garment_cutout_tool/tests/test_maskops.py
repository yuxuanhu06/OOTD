import numpy as np

from garment_cutout import maskops

CFG = {
    "reference_side_px": 1024,
    "morph_kernel_px": 5,
    "min_component_frac": 0.15,
    "feather_sigma_px": 1.5,
    "crop_margin_frac": 0.02,
}


def square(shape, y0, y1, x0, x1):
    m = np.zeros(shape, dtype=bool)
    m[y0:y1, x0:x1] = True
    return m


def test_scaled_px():
    assert maskops.scaled_px(5, 1024, 1024) == 5
    assert maskops.scaled_px(5, 512, 1024) == 2
    assert maskops.scaled_px(5, 100, 1024) == 1
    assert maskops.scaled_px(15, 2048, 1024) == 30


def test_iou():
    a = square((10, 10), 0, 10, 0, 5)
    b = square((10, 10), 0, 10, 0, 10)
    assert maskops.iou(a, b) == 0.5
    assert maskops.iou(np.zeros((4, 4)), np.zeros((4, 4))) == 0.0


def test_open_close_removes_specks_and_fills_gaps():
    m = square((100, 100), 20, 80, 20, 80)
    m[5, 5] = True  # speck outside
    m[50, 20:80] = False  # one-pixel crack inside
    out = maskops.open_close(m, 5)
    assert not out[5, 5]
    assert out[50, 50]


def test_keep_main_components():
    m = square((100, 100), 0, 50, 0, 50)  # 2500 px
    m |= square((100, 100), 60, 80, 60, 80)  # 400 px = 16% -> kept
    m |= square((100, 100), 90, 95, 0, 10)  # 50 px = 2% -> dropped
    out = maskops.keep_main_components(m, 0.15)
    assert out[10, 10] and out[70, 70]
    assert not out[92, 5]


def test_keep_main_components_empty():
    assert not maskops.keep_main_components(np.zeros((8, 8), dtype=bool), 0.15).any()


def test_fill_holes_fills_enclosed_only():
    m = square((50, 50), 10, 40, 10, 40)
    m[20:30, 20:30] = False  # enclosed hole
    m[0:50, 0:5] = False
    out = maskops.fill_holes(m)
    assert out[25, 25]
    assert not out[2, 2]


def test_upscale_nearest_stays_binary():
    m = square((10, 20), 2, 8, 5, 15)
    up = maskops.upscale_nearest(m, (40, 20))
    assert up.shape == (20, 40)
    assert up.dtype == bool
    assert up[10, 20] and not up[0, 0]


def test_feather_is_soft_at_edges_only():
    m = square((40, 40), 10, 30, 10, 30)
    a = maskops.feather(m, 1.5)
    assert a[20, 20] > 0.99
    assert a[0, 0] == 0.0
    assert 0.0 < a[10, 20] < 1.0


def test_compose_rgba_zeroes_rgb_where_transparent():
    rgb = np.full((4, 4, 3), 200, dtype=np.uint8)
    alpha = np.zeros((4, 4), dtype=np.uint8)
    alpha[1:3, 1:3] = 255
    rgba = maskops.compose_rgba(rgb, alpha)
    assert rgba.shape == (4, 4, 4)
    assert (rgba[alpha == 0, :3] == 0).all()
    assert (rgba[alpha == 255, :3] == 200).all()


def test_crop_with_margin():
    rgba = np.zeros((200, 200, 4), dtype=np.uint8)
    rgba[50:150, 60:110, 3] = 255
    out = maskops.crop_with_margin(rgba, 0.02)
    margin = 2  # 2% of the 100 px long side
    assert out.shape == (100 + 2 * margin, 50 + 2 * margin, 4)
    assert out[0, 0, 3] == 0 and out[margin, margin, 3] == 255
    assert maskops.crop_with_margin(np.zeros((5, 5, 4), dtype=np.uint8), 0.02) is None


def test_cutout_end_to_end():
    mask = square((100, 100), 20, 80, 30, 70)
    mask[50, 50] = False  # pin hole
    rgb = np.zeros((400, 400, 3), dtype=np.uint8)
    rgb[..., 0] = 255
    cleaned = maskops.clean_mask(mask, CFG)
    assert cleaned[50, 50]
    rgba = maskops.cutout(cleaned, rgb, CFG)
    assert rgba is not None and rgba.dtype == np.uint8 and rgba.shape[2] == 4
    assert rgba[rgba.shape[0] // 2, rgba.shape[1] // 2, 3] == 255
    assert (rgba[rgba[..., 3] == 0, :3] == 0).all()
    assert rgba[0, 0, 3] == 0  # transparent margin

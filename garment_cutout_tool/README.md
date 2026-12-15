# garment_cutout

Local, CPU-only command line tool: give it one photo, get back each garment as a
transparent PNG plus a `result.json` with its category, attributes and dominant color.

Everything runs on your machine. Models are downloaded from Hugging Face on the
first run and cached; after that the tool works offline. No paid or cloud APIs are
called and no image leaves the machine.

**For personal, non-commercial use only.** The SegFormer fallback model is under
NVIDIA's non-commercial license; see [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

## Setup (Python 3.11 + venv)

```bash
cd garment_cutout_tool
python3.11 -m venv .venv          # or: $(uv python find 3.11) -m venv .venv
source .venv/bin/activate
pip install --upgrade pip
pip install torch==2.2.2 torchvision==0.17.2 --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements.txt
```

The versions are pinned for an Intel Mac (torch 2.2.2 is the last x86_64 macOS
build). On Apple Silicon, Linux or a VM you can move to newer versions; see NOTES.md.

## Usage

```bash
python -m garment_cutout.cli photo.jpg                     # writes ./output/photo/
python -m garment_cutout.cli photo.jpg --out results --debug
python -m garment_cutout.cli photo.jpg --refine            # BiRefNet edge refinement (slower)
python -m garment_cutout.cli photo.jpg --max-items 3 --device cpu
python -m garment_cutout.cli photo.jpg --inference-max-side 800 --debug
```

| Option | Default | Meaning |
| --- | --- | --- |
| `--out DIR` | `./output` | outputs go to `DIR/<image name>/` |
| `--device` | `cpu` | `cpu`, `cuda` or `mps` |
| `--refine / --no-refine` | off | refine mask edges with BiRefNet_lite |
| `--max-items N` | 5 | at most N garments per photo |
| `--inference-max-side N` | config | override the shared inference image's longest side before model preprocessing |
| `--debug` | off | save box and mask overlays, refinement comparisons, raw instance masks and filtering diagnostics |

Input: one `.jpg`, `.jpeg`, `.png` or `.webp` file, at least 64 px on the shorter side.
A one-line summary is printed at the end. Exit code is 0 on success (including
"no garment found") and non-zero on any error; `result.json` is written either way.

## Output

```
output/photo/
  item_1.png        # RGBA, cropped with a 2% transparent margin, RGB = 0 where alpha = 0
  item_2.png
  result.json
  debug_boxes.jpg   # --debug only
  debug_masks.jpg   # --debug only
  debug_refinement.jpg  # original SAM vs. accepted pre-cleanup masks
  debug_instance_1.png  # binary mask on full inference canvas
  debug_detections.json # original labels, scores, boxes and filtering reasons
```

`result.json` (values are illustrative):

```json
{
  "source": "photo.jpg",
  "image_size": [1280, 1920],
  "status": "ok",
  "worn_by_person": true,
  "timing_sec": {"detect": 17.4, "segment": 20.0, "refine": 0.0, "classify": 2.3, "total": 44.9},
  "items": [
    {
      "index": 1,
      "file": "item_1.png",
      "detector_label": "hoodie",
      "detector_score": 0.51,
      "category": "top",
      "label": "zip-up hoodie",
      "label_prob": 0.71,
      "top3": [{"label": "zip-up hoodie", "prob": 0.71}, {"label": "pullover hoodie", "prob": 0.2}, {"label": "long sleeve", "prob": 0.05}],
      "attributes": {"closure": "zipper", "has_hood": true, "sleeve": "long"},
      "dominant_color": {"hex": "#1B1D21", "name": "black"},
      "refine_used": false,
      "refine_skipped_reason": "worn",
      "adjustments": ["detector_prior"],
      "low_confidence": false
    }
  ],
  "error": null
}
```

- `status`: `ok`, `no_garment_found` or `error` (then `error` holds the message and `items` is empty).
- `category` is the parent group from `config/labels.yaml`; `label` is your category.
- `attributes` that do not apply to the parent group (e.g. sleeves on pants) are `null`.
- `worn_by_person` is true when a detected person box covers at least 50% of a garment box.
- `adjustments` records category probability changes in order. The original prediction
  is retained if an adjustment leaves invalid probability mass.
- With `--refine`, `refine_skipped_reason` is `worn`, `iou`, or `area` when the SAM mask
  is retained. It is `null` when refinement is disabled or accepted.

## How it works

1. **Preprocess**: EXIF rotation, RGB, downscale the shared image to the configured longest
   side. Individual model processors can still resize this input.
2. **Detect** (Grounding DINO tiny): single pass at 0.25 box / 0.25 text. Garment NMS is
   class-aware by detector phrase. Accessory NMS is class-agnostic within accessories,
   with guarded cross-class vetoes for nearly coincident higher-scored accessory boxes.
   Accessory boxes are never exported; with no garment detections, use the garment-only
   SegFormer fallback.
3. **Segment** (SAM ViT-B): one image embedding, all boxes in one call, best of 3 masks each.
   Suppress a smaller box only if it meets both the box and mask containment checks.
   Apply `--max-items` after suppression so discarded detections do not exhaust the limit.
4. **Refine** (optional, BiRefNet_lite): skip worn garments. Accept refinement only if
   IoU with SAM is at least 0.85 and area is at most 110% of SAM.
5. **Mask cleanup**: open/close, keep main components, fill holes, upscale to full
   resolution, 1.5 px feather, crop.
6. **Classify** (FashionCLIP) on the cutout over white: configured categories and attributes.
   Apply the detector prior before the upper-body rule, normalizing after each one.
   The existing `accessories` classifier label remains in the vocabulary for compatibility;
   filtering accessory detector boxes does not make the classifier a garment validator.
7. **Color**: k-means (k=3) in CIELAB on opaque pixels; largest cluster, nearest palette name.

All labels, prompts, thresholds and model revisions live in `config/`; nothing is hard-coded.

## Configuration

- `config/labels.yaml`: your categories, their parent group, the text prompts shown to
  FashionCLIP, attribute questions and the low-confidence rules.
- `config/default.yaml`: models (pinned revisions), thresholds, mask and color settings.

## Tests

```bash
python -m pytest            # unit tests + error-path smoke tests (fast)
```

The per-image smoke tests run the full pipeline on every image in `samples/`, with and
without `--refine`, and are skipped while `samples/` is empty. Put these in `samples/`:

1. `worn_zip_hoodie.jpg`: someone wearing a zip-up hoodie
2. `flatlay_zip_hoodie.jpg`: a zip-up hoodie laid flat
3. `hanging_pullover_hoodie.jpg`: a pullover hoodie on a hanger
4. `top_and_pants.jpg`: an outfit with a top and pants (worn or laid out)
5. `no_garment_landscape.jpg`: a landscape with no clothing

Sample photos are not committed (only `samples/.gitkeep`).

### Local annotated benchmarks

```bash
python tools/round2_benchmark.py --out output/round2/after /path/to/fixtures/*.jpg --sides 1024 800
python tools/score_annotations.py output/round2/after/1024 /path/to/annotations.json --out output/round2/metrics.json
```

The benchmark runs the same photos at both sizes offline, one run at a time,
and writes timings, labels and side-by-side overlays. Warm the model cache before
running it. The scorer expects a mapping from image filenames to lists of manually
annotated objects; each object has `box` (XYXY in oriented source-image pixels),
`label` (or `null`), and optionally `polygon` (a list of XY pairs). An empty list
means a verified negative. See [NOTES.md](NOTES.md) for the Round 2 measurements.

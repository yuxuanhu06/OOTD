# Notes

Implementation decisions, environment constraints and measured results.

## Decisions confirmed with the user

- Categories (`config/labels.yaml`): short sleeve, long sleeve, pullover hoodie,
  zip-up hoodie, pants, shorts, skirt, dress. Accessories were left out.
- Parent groups: all four tops (including both hoodies) → `top`; pants, shorts,
  skirt → `bottom`; dress → `one-piece`. `outerwear` exists but is currently unused.
- Category names stay as given; the text shown to FashionCLIP is more natural
  (e.g. "short-sleeve t-shirt"), and lives in `prompts` in labels.yaml.
- Project lives in `garment_cutout_tool/` inside the OOTD repo.
- Python 3.11 from `uv` (Homebrew failed, see below), in a standard `python -m venv`.
- torch 2.2.2 / transformers 4.57.6 / numpy 1.26.4 accepted for now (Intel Mac).

## Environment

- Machine: MacBook, Intel Core i5-1038NG7 (4 cores / 8 threads), 16 GB RAM, macOS 26.6.
- `brew install python@3.11` failed: "the bottle needs the Xcode Command Line Tools to
  be installed"; Homebrew no longer ships Intel bottles and would build from source.
  Python 3.11.16 was installed with `uv python install 3.11` instead.
- PyTorch's last macOS x86_64 wheel is **2.2.2** (also on the CPU index). Consequences:
  - transformers 5.x needs torch ≥ 2.6, so the newest usable release is **4.57.6**.
  - torch 2.2.2 wheels are built against numpy 1.x, so numpy is pinned to **1.26.4**.
  - torch < 2.6 must not `torch.load` untrusted `.bin` files; every model used here ships
    `model.safetensors`, which transformers loads instead.
  - On a newer machine/VM: install the latest torch from the CPU index, then
    transformers/numpy without the pins. The code only uses APIs present in both 4.x and
    5.x as far as checked, but re-verify signatures (see below) after upgrading.

## API verification (transformers 4.57.6, read from the installed source)

- Grounding DINO: `AutoProcessor` + `AutoModelForZeroShotObjectDetection`; outputs
  `logits (1, queries, 256)` and `pred_boxes` (cx, cy, w, h, normalized).
  `post_process_grounded_object_detection(outputs, input_ids, threshold, text_threshold,
  target_sizes)` exists, but its text labels merge every token above the threshold
  ("hoodie shirt person"), so labels are computed directly from the logits instead (below).
- SAM: `SamProcessor(images, input_boxes=[[[x0,y0,x1,y1], ...]])`,
  `SamModel.get_image_embeddings(pixel_values)`, then
  `SamModel(image_embeddings=..., input_boxes=..., multimask_output=True)` →
  `iou_scores (1, boxes, 3)`, `pred_masks (1, boxes, 3, 256, 256)`;
  `processor.image_processor.post_process_masks(masks, original_sizes, reshaped_input_sizes)`.
- FashionCLIP: `CLIPModel.get_image_features / get_text_features` return tensors in 4.57;
  `logit_scale.exp()` ≈ 99.8.
- SegFormer clothes: labels 4 Upper-clothes, 5 Skirt, 6 Pants, 7 Dress (all present).
- BiRefNet_lite: `AutoModelForImageSegmentation.from_pretrained(..., trust_remote_code=True)`;
  forward returns a list, last element is `(1, 1, 1024, 1024)` logits; needs timm, kornia,
  einops. Its own requirements.txt lists torch 2.5.1, but it runs on 2.2.2.

## Implementation choices (small details, decided without asking)

- **Detector labels**: the query is split at "." into phrases; each phrase's score is the
  max token probability. A box is kept if its best score > `box_threshold` and its label is
  the best phrase, which must also exceed `min(text_threshold, current box threshold)`.
  The `min` makes the 0.20 retry meaningful (with text 0.25 it would find nothing new).
- **Retry** re-thresholds the same model output; no second forward pass is needed.
- **Fallback**: SegFormer class masks are turned into boxes and sent through SAM like any
  other detection, so segmentation always goes through the `Segmenter` protocol.
  `detector_label` is the SegFormer class name, `detector_score` the mean class probability.
- **Model cache**: every model is loaded with `local_files_only=True` first; only on a
  cache miss is it downloaded. Revisions are pinned in `config/default.yaml`.
- **Mask resolution**: detection, SAM, refinement and morphology run at the 1024 px
  inference resolution; the cleaned mask is nearest-neighbor upscaled to full resolution,
  then feathered (σ = 1.5 px) and used to cut from the full-resolution photo.
- **Pixel sizes** (5 px morphology, 15 px dilation) are defined at a 1024 px longest side
  and scaled with the image (`maskops.scaled_px`).
- **Refine**: BiRefNet runs on the box + 10% crop resized to 1024²; `alpha × dilate(SAM,
  15 px)` is binarized at 0.5 and compared with SAM by IoU. The binarized mask then goes
  through the same cleanup as SAM masks.
- **Attributes** only apply to the parent groups listed in `applies_to`; otherwise `null`.
  `has_hood` is a boolean.
- **low_confidence**: top-1 < 0.40, or the label is zip-up hoodie while the attributes say
  (p > 0.70) closure = pullover, closure = buttons, or no hood. Rules are in labels.yaml.
- **Color palette** (16 names) is in `config/default.yaml`; nearest name in CIELAB.
  "dark gray" was added after charcoal-black garments (#34363A) came out as "navy".
- **Timing**: model loading is not part of the stage timings (the CLI summary prints it
  separately) but is included in `total`. Mask cleanup counts toward `segment`; PNG
  writing and color count toward `classify`.
- **Exit codes**: 0 ok / no garment, 1 unexpected error, 2 bad input, 3 model/device/config.
- Previous `item_*.png` / debug images in the output folder are removed before each run.

## Measured CPU timings (no `--refine`)

Seconds, warm model cache, 8 threads. Test photos were CC-licensed images from
Wikimedia Commons, used locally and not committed.

| Photo | Size | detect | segment | classify | total (incl. load) | Result |
| --- | --- | --- | --- | --- | --- | --- |
| worn black zip hoodie (close-up) | 1280×1920 | 31.4 | 20.8 | 7.7 | 67.2 | 3 items, worn |
| red tee + jeans, worn | 767×1024 | 17.4 | 20.0 | 2.3 | 44.9 | 3 items, worn |
| hood close-up | 1200×1600 | 17.2 | 18.8 | 3.2 | 43.9 | 1 item |
| hanging pullover hoodie + tee | 1280×1707 | 20.1 | 31.4 | 3.7 | 60.7 | 3 items (retry) |
| person in hoodie, forest | 1280×1929 | 21.1 | 22.8 | 7.2 | 56.3 | 3 items, worn |
| mountain lake (no garment) | 1280×853 | 26.9 | 0 | 0 | 32.9 | no_garment_found |

Model loading: 4–7 s. With `--refine`: +21–26 s per item (e.g. red tee + jeans 127.6 s,
hanging hoodie 108.3 s). Both `--refine` and `--no-refine` run end to end.

## Quality findings from those runs (not yet addressed)

1. **Partial boxes inside a garment become extra items.** The hood, the zipper area or a
   pocket gets its own box that sits inside the main garment box. Their IoU with the big
   box is below 0.6, so the specified NMS keeps them (worn hoodie: 3 items for 1 hoodie;
   hanging hoodie: pocket → "pants" → classified "skirt").
2. **Non-garments**: a handbag was detected as "hoodie" (0.38) and classified "dress".
3. **Classification**: a fitted red V-neck tee was classified "dress" (0.85; short sleeve
   was second at 0.15); the black tee and the pullover hoodie were classified correctly.
4. **Refine**: on the red tee, BiRefNet added skin/hair inside the 15 px dilation band
   and still passed IoU ≥ 0.7, so the refined cutout was worse than SAM's.

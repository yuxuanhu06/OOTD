# Notes

Implementation decisions, environment constraints and measured results.

## Decisions confirmed with the user

- Categories (`config/labels.yaml`): short sleeve, long sleeve, pullover hoodie,
  zip-up hoodie, pants, shorts, skirt, dress, accessories (last).
- Accessories get their own parent group `accessory`. The detector query also searches
  for bag, hat, cap, scarf and belt, and the SegFormer fallback also keeps its Bag, Hat,
  Scarf and Belt classes. Closure / hood / sleeve are `null` for accessories.
- Parent groups: short sleeve, long sleeve, pullover hoodie → `top`; zip-up hoodie →
  `outerwear`; pants, shorts, skirt → `bottom`; dress → `one-piece`.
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

## Round 1 implementation choices (historical)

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

## Round 1 CPU timings (historical, no `--refine`)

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

## Round 1 quality findings

1. **Partial boxes inside a garment become extra items.** The hood, the zipper area or a
   pocket gets its own box that sits inside the main garment box. Their IoU with the big
   box is below 0.6, so the specified NMS keeps them (worn hoodie: 3 items for 1 hoodie;
   hanging hoodie: pocket → "pants" → classified "skirt").
2. **Non-garments**: a handbag was detected as "hoodie" (0.38) and classified "dress".
   After adding accessory words to the query it is detected as "bag" (0.58) and
   classified accessories (0.93). Side effect: changing the query shifts every score; on
   the hanging-hoodie photo the hoodie now passes the first threshold (0.301), so no retry
   runs and the black tee next to it (previously found only by the retry) is no longer found.
3. **Classification**: a fitted red V-neck tee was classified "dress" (0.85; short sleeve
   was second at 0.15); the black tee and the pullover hoodie were classified correctly.
4. **Refine**: on the red tee, BiRefNet added skin/hair inside the 15 px dilation band
   and still passed IoU ≥ 0.7, so the refined cutout was worse than SAM's.

## Round 2 fixes

- **Detection:** one Grounding DINO pass at box/text 0.25/0.25. No retry.
  Garment NMS is class-aware by detector phrase; accessories compete class-agnostically
  with each other and can veto a lower-scored garment only if both boxes have at least
  80% coverage and their IoU exceeds the existing 0.60 NMS threshold. A garment with
  merely partial overlap is not vetoed. Accessory boxes are removed before SAM and do
  not count toward the output limit. The garment-only SegFormer fallback runs only
  when the detector yields no garment candidates.
- **Parts versus layers:** after NMS, tag a smaller box with at least 80% coverage
  by a strictly larger box. Segment both and drop the smaller item only if at least
  70% of its SAM mask also overlaps a retained larger mask. The output cap is applied
  afterward, so suppressing parts cannot by itself consume garment slots.
- **Classification:** read the nine existing classifier labels. Explicit groups:
  one-piece = `dress`; bottom = `pants`, `shorts`, `skirt`; upper-body = `short sleeve`,
  `long sleeve`, `pullover hoodie`, `zip-up hoodie`. `accessories` stays in the old
  vocabulary for compatibility and is not in a rule group. There is no classifier
  label for a generic jacket or coat. The configured detector prior scales one-piece
  mass by 0.30; then the upper-body rule zeros one-piece and bottom mass if a person
  box fully contains the garment box and the lowest SAM mask pixel is within the
  top 55%. Each adjustment renormalizes; invalid adjusted mass rolls back to the
  original prediction and is logged. Applied rules are recorded in `adjustments`.
- **Refinement:** skip per worn garment before loading BiRefNet. For other items,
  compare aligned masks using dilation radius 5 px at the 1024 reference side,
  IoU ≥ 0.85, and area ≤ 1.10× SAM area. Rejection reasons are `worn`, `iou`, or
  `area` (IoU is evaluated first). The original SAM mask is never overwritten.
  `debug_refinement.jpg` compares the original and accepted masks before cleanup;
  `debug_masks.jpg` shows the cleaned masks used for output. The debug JSON records
  original labels, scores, coordinates and filtering decisions.
- **Performance:** resize the shared inference image via `inference_max_side` (the
  previous config spelling is still accepted). SAM postprocesses only the winning
  mask per box. Model objects load only when needed; model load time is measured
  separately from warm-cache runtime. The models' own processors can still resize
  the shared input to their fixed/preconfigured shapes.

### Original six photos: before vs. after

The baseline is an isolated snapshot of the immediately previous code and local
accessory config, not the older Round 1 table. All runs used the pinned revisions,
an already-populated offline model cache, the same Intel CPU with 8 PyTorch threads,
`--no-refine`, and debug enabled. The two new sizes were run serially with size
order alternated by photo. Cells show count, labels in emitted order, and seconds
as **total / model load**. The baseline did not account for fallback model loading
separately, so its mountain-lake model-load figure is not directly comparable.

| Photo | Before 1024 | Round 2 1024 | Round 2 800 |
| --- | --- | --- | --- |
| `autumn_woods` | 3: accessories, accessories, accessories (60.55 / 4.41) | 2: accessories, zip-up hoodie (54.95 / 8.41) | 3: accessories, accessories, accessories (42.75 / 2.55) |
| `hoodie_m7agar` | 1: accessories (71.80 / 4.08) | 1: pullover hoodie (40.77 / 2.53) | 1: pullover hoodie (39.58 / 2.39) |
| `hoodie_on_sale` | 1: pullover hoodie (54.41 / 3.30) | 2: pullover hoodie, short sleeve (56.43 / 2.94) | 2: pullover hoodie, short sleeve (49.91 / 2.63) |
| `mountain_lake` | 0 (32.75 / 3.05) | 0 (27.15 / 1.70) | 0 (28.62 / 1.73) |
| `red_tee_jeans` | 3: accessories, dress, pants (52.03 / 2.74) | 2: pants, short sleeve (46.63 / 2.62) | 2: pants, short sleeve (50.33 / 2.94) |
| `worn_black_hoodie` | 1: zip-up hoodie (59.04 / 4.35) | 1: accessories (61.20 / 3.07) | 1: accessories (59.94 / 3.44) |

Mean warm-cache total was **47.85 s at 1024 vs. 45.19 s at 800**. Model load
was **3.54 vs. 2.61 s**. Excluding model load, runtime was **44.31 vs. 42.57 s**
(about 3.9% lower at 800); this is a single pass, not a latency distribution.

At box IoU ≥ 0.50, 1024 matched **8/15** annotated garment boxes, 800 matched
**9/15**, and all eight and nine emitted boxes, respectively, had annotated matches.
Both sizes got **5/7** matched, known labels right; mean mask IoU was **0.9266 vs.
0.9259** over five matched hand-traced masks. The mountain photo is not a clean
negative: both sizes missed six tiny hiker garments, which remain in the recall
denominator. Excluding that scene, box recall was 8/9 vs. 9/9.

**Keep the default at 1024.** The extra 800 box in the forest does match a separately
annotated layer, so the count increase is not evidence of a duplicate. However, 800
called all three matched forest garments `accessories`. At 1024 one received a garment
label (its exact hoodie subtype is not verified). 800 also raised the wrong
`accessories` score on the black zip hoodie from 0.54 to 0.68. Side-by-side masks
were close on the flat-lay hoodie, hanging garments, and red tee; both sizes included
skin and hair on the worn hoodie. These scores show a small speed gain, no material
change in the five measured mask IoUs, and less useful labels on a difficult layered
scene. 800 remains available through `--inference-max-side 800`.

The six matched overlays are `output/round2/after/*_comparison.jpg` (1024 left,
800 right). Raw timings and metric denominators are in `output/round2/`.

### Fix-by-fix assessment

1. **Part suppression passes the regression tests; layer recall is still imperfect.**
   Tests cover a nested part, a disjoint inner-shirt mask, and a chain of overlapping
   candidates. At 1024 the black-hoodie trace drops four smaller masks and returns
   one box; the forest trace removes two masks, but the result misses one annotated
   layer there. A pre-existing contaminated SAM mask can overlap a true inner layer
   and make containment evidence misleading. In `open_denim_shirt`, the retained box
   matched the outer jacket at 0.993 box IoU, but mask containment suppressed valid
   proposals for the inner shirt (0.971 box IoU) and visible lower garment (0.953).
   Only 1 of 3 annotated instances survived. The next step is to evaluate
   layer-aware SAM mask selection or person-part constraints against these manually
   annotated layers; loosening a threshold without that check could restore duplicates.
2. **The requested accessory filtering passes.** The red-tee photo's handbag and
   belt are excluded, and both clothing boxes survive. A model-free test verifies
   that a near-coincident accessory can veto a false garment box while a partially
   overlapping garment survives. Grounding DINO never retries. This does not
   prevent FashionCLIP from mislabeling a genuine garment as `accessories`: the
   forest pants and worn black hoodie are examples. The next step is to validate
   a garment-only label head or a reject option on independent garment/accessory pairs.
3. **The red-tee regression passes on the original photo at both sizes.** At 1024,
   after both `detector_prior` and `upper_body`, it is `short sleeve` (0.9919), not
   `dress`; the jeans remain `pants`. This does not fix general classification.
   The close-up black zip-up hoodie was correctly labeled before this round but
   now its surviving wide mask includes the face and hair and is labeled
   `accessories` at both sizes. Compare torso-only and person-part-gated masks
   before tuning classifier prompts or probability thresholds.
4. **Refinement gating passes all three rejection tests.** With `--refine`, the red
   tee and jeans both report `worn` and their PNGs are byte-identical to `--no-refine`
   (69.63 s total; no BiRefNet pass). The hanging hoodie and tee both accepted refinement
   (104.94 s total, 52.97 s refining). The traced hanging hoodie's mask IoU went from
   0.9696 to 0.9743; the hanging tee has no traced mask. These are individual checks,
   not evidence of a general benefit. Skipping BiRefNet cannot remove skin or hair
   already included by SAM or cleanup, as seen on the worn black hoodie. The
   before/after SAM overlays are in `output/round2/refine/1024/*/debug_refinement.jpg`.

### Broader annotated regression at the 1024 default

The six original images and twelve additional images covered layered and occluded
outfits, an open jacket over an inner shirt, folded and flat-lay clothes, hanging
tops, dress/skirt/pants/shorts, mixed accessories, a face-only crop, and a landscape
with no garments. Manual annotations comprised 36 visible boxes and 19 approximate
polygons. Two accessory boxes were excluded from garment ground truth. Unknown
subcategory labels were included for detection but not classification. Matching is
one-to-one at box IoU ≥ 0.50; mask IoU is on matched, traced instances after cleanup.

| Evaluation scope | Box precision | Box recall | Classification on matched known labels | Mean mask IoU on matched traces |
| --- | --- | --- | --- | --- |
| All 18, against the available annotations | 19/26 (73.1%) | 19/34 (55.9%) | 11/13 (84.6%) | 0.873 (11 masks) |
| 8 photos with more clearly scoped visible targets | 7/9 (77.8%) | 7/9 (77.8%) | 7/7 (100%) | 0.833 (6 masks) |

These are small, targeted local regressions, not a population accuracy estimate.
Some crowded photos are not exhaustively annotated; their unmatched predictions
are unmatched against the available truth, not necessarily confirmed false positives.
The eight-photo subset consists of the flat tee, flat hoodie, displayed dress,
hanging hoodie and tee, leather jacket/skirt scene, red tee/jeans, face crop,
and wildebeest landscape. Its two matched-label and mask metrics are conditional;
classification correctness does not credit missed garments.

Additional failures worth addressing:

- The face-only crop and garment-free landscape each produced a false `hoodie`
  detector box (0.4415 and 0.3674), each subsequently labeled `accessories`. Both
  came from Grounding DINO, not the fallback. Removing recognized accessory boxes
  is not a garment-presence check. Test an explicit non-garment rejection stage
  against genuine accessory-looking garments before adopting it.
- The leather-jacket/skirt scene returned no output: the detector's skirt and
  other clothing candidates were rejected by the unchanged 1.5% minimum box area.
  The mountain scene also contains small clothing targets. Evaluate subject crops
  or small-object detection separately before changing the area threshold.

Full results, matched-case denominators, and local input photos, manual annotations
and attribution are in `output/round2/` (`all_metrics_1024.json`,
`clear_scope_metrics_1024.json`, and `fixture.zip`). No photos or output artifacts
are tracked in git. The final automated suite passed **33 tests**, with **2**
repository-sample parametrizations skipped because `samples/` has no images.
Separately, all **26** Round 2 target runs completed offline: six images at both
sizes, two refinement checks, and twelve additional annotated images. Successful
execution is separate from the accuracy failures above.

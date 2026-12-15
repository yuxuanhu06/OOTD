import json

import numpy as np
from PIL import Image

from garment_cutout import pipeline
from garment_cutout.config import load_labels, load_settings
from garment_cutout.detect import Detection, DetectionResult, GroundingDinoDetector


def test_detector_single_pass_accessory_only_does_not_count_as_garment(monkeypatch):
    settings = load_settings()
    detector = GroundingDinoDetector(None, settings["detect"])
    calls = []

    def raw(_image):
        calls.append(True)
        probs = np.zeros((3, len(detector.query_terms)))
        for i, (label, score) in enumerate([("bag", .9), ("hoodie", .8), ("shirt", .24)]):
            probs[i, detector.query_terms.index(label)] = score
        return np.array([[0, 0, 100, 100], [0, 0, 100, 100], [0, 0, 60, 60]]), probs

    monkeypatch.setattr(detector, "_raw", raw)
    result = detector.detect(Image.new("RGB", (100, 100)), debug=True)
    assert len(calls) == 1 and not result.garments
    assert {event["reason"] for event in result.trace} == {"box_threshold", "accessory_nms", "accessory_excluded"}


def test_pipeline_controls_refinement_and_keeps_inner_shirt(monkeypatch, tmp_path):
    settings, labels = load_settings(), load_labels()
    source = tmp_path / "outfit.jpg"
    Image.new("RGB", (100, 100), "red").save(source)

    def detection(bounds, label):
        return Detection(np.array(bounds), label, 0.8, "grounding_dino")

    person = detection([0, 0, 100, 100], "person")
    jacket = detection([10, 5, 90, 60], "jacket")
    inner = detection([25, 10, 75, 50], "t-shirt")
    cuff = detection([10, 45, 28, 58], "vest")
    masks = np.zeros((3, 100, 100), dtype=bool)
    masks[0, 5:60, 10:90] = True
    masks[1, 10:50, 25:75] = True
    masks[0, masks[1]] = False
    masks[2, 45:58, 10:25] = True
    monkeypatch.setattr(pipeline, "resolve_device", lambda _: "cpu")
    monkeypatch.setattr(pipeline, "quiet_transformers", lambda: None)

    class Registry:
        def __init__(self, *_):
            pass

        def detector(self):
            pass

        def segmenter(self):
            pass

        def classifier(self):
            pass

        def refiner(self):
            raise AssertionError("worn outputs must not load BiRefNet")

        def fallback_parser(self):
            raise AssertionError("a garment was found, fallback must not load")

    class Detector:
        def __init__(self, *_):
            pass

        def detect(self, _image, *, debug):
            assert debug
            return DetectionResult([jacket, inner, cuff], [person])

    class Segmenter:
        def __init__(self, *_):
            pass

        def segment(self, _image, boxes):
            assert len(boxes) == 3  # candidates tagged by box containment still run SAM
            return list(masks)

    class Classifier:
        def __init__(self, *_):
            pass

        def classify(self, _rgba, *, detector_label, upper_body, diagnostics):
            assert upper_body is (detector_label == "t-shirt")
            return {"label": detector_label, "adjustments": ["upper_body"] if upper_body else []}

    for name, substitute in [("ModelRegistry", Registry), ("GroundingDinoDetector", Detector),
                             ("SamSegmenter", Segmenter), ("FashionClipClassifier", Classifier)]:
        monkeypatch.setattr(pipeline, name, substitute)

    result = pipeline.run(source, tmp_path / "results", settings, labels, pipeline.RunOptions(refine=True, debug=True))
    assert result.exit_code == 0, result.result
    assert result.result["worn_by_person"]
    assert [item["detector_label"] for item in result.result["items"]] == ["jacket", "t-shirt"]
    assert all(not item["refine_used"] and item["refine_skipped_reason"] == "worn" for item in result.result["items"])
    debug = json.loads((result.out_dir / "debug_detections.json").read_text())
    assert any(event["reason"] == "containment_mask_suppressed" and event["label"] == "vest"
               for event in debug["events"])
    with Image.open(result.out_dir / "debug_refinement.jpg") as comparison:
        assert comparison.size == (200, 100)

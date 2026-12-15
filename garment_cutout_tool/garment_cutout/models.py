"""Device selection and cached model loading.

Models are looked up in the local Hugging Face cache first, so after the first
run nothing is fetched from the network. Only on a cache miss are they downloaded.
"""

from __future__ import annotations

import os
import warnings
from typing import Any, Callable

import torch


class ModelLoadError(RuntimeError):
    """A model could not be loaded or downloaded. The message is shown to the user."""


class DeviceError(ValueError):
    pass


def resolve_device(name: str) -> torch.device:
    name = (name or "cpu").lower()
    if name == "cpu":
        torch.set_num_threads(os.cpu_count() or 1)
        return torch.device("cpu")
    if name == "cuda":
        if not torch.cuda.is_available():
            raise DeviceError("--device cuda was requested but CUDA is not available in this PyTorch build")
        return torch.device("cuda")
    if name == "mps":
        if not torch.backends.mps.is_available():
            raise DeviceError("--device mps was requested but MPS is not available on this machine")
        return torch.device("mps")
    raise DeviceError(f"Unknown device '{name}'. Use cpu, cuda or mps.")


def quiet_transformers() -> None:
    from transformers.utils import logging as hf_logging

    hf_logging.set_verbosity_error()
    warnings.filterwarnings("ignore", category=FutureWarning, module="transformers")
    warnings.filterwarnings("ignore", category=UserWarning, module="transformers")
    warnings.filterwarnings("ignore", category=UserWarning, module="timm")


def _first_line(exc: BaseException) -> str:
    text = str(exc).strip()
    return (text.splitlines()[0] if text else type(exc).__name__)[:200]


def _load(loader: Callable[..., Any], spec: dict[str, Any], **kwargs: Any) -> Any:
    model_id, revision = spec["id"], spec.get("revision")
    try:
        return loader(model_id, revision=revision, local_files_only=True, **kwargs)
    except OSError:
        pass  # not cached yet
    except Exception as exc:  # noqa: BLE001
        raise ModelLoadError(f"Could not load cached model '{model_id}': {_first_line(exc)}") from exc
    try:
        return loader(model_id, revision=revision, **kwargs)
    except Exception as exc:  # noqa: BLE001
        raise ModelLoadError(
            f"Could not download model '{model_id}' (revision {revision}) from Hugging Face: {_first_line(exc)}. "
            "An internet connection is needed only for the first run; after that models load from the local cache."
        ) from exc


class ModelRegistry:
    """Loads each model once, on first use."""

    def __init__(self, models_cfg: dict[str, Any], device: torch.device):
        self._cfg = models_cfg
        self.device = device
        self._cache: dict[str, Any] = {}

    def _get(self, key: str, build: Callable[[], Any]) -> Any:
        if key not in self._cache:
            self._cache[key] = build()
        return self._cache[key]

    def _prepare(self, model: torch.nn.Module) -> torch.nn.Module:
        return model.to(self.device).eval()

    def detector(self) -> tuple[Any, Any]:
        from transformers import AutoModelForZeroShotObjectDetection, AutoProcessor

        spec = self._cfg["detector"]
        return self._get(
            "detector",
            lambda: (
                _load(AutoProcessor.from_pretrained, spec),
                self._prepare(_load(AutoModelForZeroShotObjectDetection.from_pretrained, spec)),
            ),
        )

    def segmenter(self) -> tuple[Any, Any]:
        from transformers import SamModel, SamProcessor

        spec = self._cfg["segmenter"]
        return self._get(
            "segmenter",
            lambda: (_load(SamProcessor.from_pretrained, spec), self._prepare(_load(SamModel.from_pretrained, spec))),
        )

    def classifier(self) -> tuple[Any, Any]:
        from transformers import CLIPModel, CLIPProcessor

        spec = self._cfg["classifier"]
        return self._get(
            "classifier",
            lambda: (_load(CLIPProcessor.from_pretrained, spec), self._prepare(_load(CLIPModel.from_pretrained, spec))),
        )

    def fallback_parser(self) -> tuple[Any, Any]:
        from transformers import AutoModelForSemanticSegmentation, SegformerImageProcessor

        spec = self._cfg["fallback_parser"]
        return self._get(
            "fallback_parser",
            lambda: (
                _load(SegformerImageProcessor.from_pretrained, spec),
                self._prepare(_load(AutoModelForSemanticSegmentation.from_pretrained, spec)),
            ),
        )

    def refiner(self) -> Any:
        from transformers import AutoModelForImageSegmentation

        spec = self._cfg["refiner"]
        return self._get(
            "refiner",
            lambda: self._prepare(
                _load(AutoModelForImageSegmentation.from_pretrained, spec, trust_remote_code=True)
            ),
        )

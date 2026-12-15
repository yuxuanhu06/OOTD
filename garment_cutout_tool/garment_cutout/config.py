"""Loads config/default.yaml and config/labels.yaml."""

from __future__ import annotations

import copy
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import yaml

CONFIG_DIR = Path(__file__).resolve().parent.parent / "config"


class ConfigError(ValueError):
    pass


@dataclass(frozen=True)
class Category:
    name: str
    parent: str
    prompts: tuple[str, ...]


@dataclass(frozen=True)
class Labels:
    templates: tuple[str, ...]
    parents: tuple[str, ...]
    categories: tuple[Category, ...]
    attributes: dict[str, dict[str, Any]]
    low_confidence: dict[str, Any]

    def parent_of(self, name: str) -> str:
        for category in self.categories:
            if category.name == name:
                return category.parent
        raise KeyError(name)


def option_key(value: Any) -> str:
    """YAML may parse true/false as booleans; attribute option keys are always lowercase strings."""
    return str(value).lower() if isinstance(value, bool) else str(value)


def _read_yaml(path: Path) -> dict[str, Any]:
    if not path.is_file():
        raise ConfigError(f"Config file not found: {path}")
    with path.open("r", encoding="utf-8") as fh:
        data = yaml.safe_load(fh)
    if not isinstance(data, dict):
        raise ConfigError(f"Config file is not a mapping: {path}")
    return data


def load_settings(path: Path | None = None) -> dict[str, Any]:
    return _read_yaml(path or CONFIG_DIR / "default.yaml")


def load_labels(path: Path | None = None) -> Labels:
    data = _read_yaml(path or CONFIG_DIR / "labels.yaml")
    parents = tuple(data.get("parents") or ())
    templates = tuple(data.get("templates") or ())
    if not templates or any("{}" not in t for t in templates):
        raise ConfigError("labels.yaml: every template must contain '{}'")

    categories = []
    for raw in data.get("categories") or ():
        name, parent = raw.get("name"), raw.get("parent")
        prompts = tuple(raw.get("prompts") or (name,))
        if not name or parent not in parents:
            raise ConfigError(f"labels.yaml: category {raw!r} needs a name and a parent from {parents}")
        categories.append(Category(name=str(name), parent=str(parent), prompts=prompts))
    if len(categories) < 2:
        raise ConfigError("labels.yaml: at least two categories are required")

    attributes = {}
    for attr_name, raw in (data.get("attributes") or {}).items():
        options = {option_key(k): list(v) for k, v in (raw.get("options") or {}).items()}
        if len(options) < 2:
            raise ConfigError(f"labels.yaml: attribute {attr_name!r} needs at least two options")
        attributes[attr_name] = {"applies_to": list(raw.get("applies_to") or parents), "options": options}

    return Labels(
        templates=templates,
        parents=parents,
        categories=tuple(categories),
        attributes=attributes,
        low_confidence=copy.deepcopy(data.get("low_confidence") or {}),
    )

# Third-party models

This tool downloads the models below from Hugging Face at runtime; no weights are
redistributed in this repository. Licenses were checked on each model card on
2026-12-14 at the pinned revision in `config/default.yaml`.

| Model | Used for | License | Notes |
| --- | --- | --- | --- |
| [IDEA-Research/grounding-dino-tiny](https://huggingface.co/IDEA-Research/grounding-dino-tiny) | garment / person boxes | Apache-2.0 | |
| [facebook/sam-vit-base](https://huggingface.co/facebook/sam-vit-base) | masks from boxes | Apache-2.0 | |
| [ZhengPeng7/BiRefNet_lite](https://huggingface.co/ZhengPeng7/BiRefNet_lite) | optional edge refinement (`--refine`) | MIT | loads code from the model repo (`trust_remote_code`), pinned to a commit |
| [patrickjohncyh/fashion-clip](https://huggingface.co/patrickjohncyh/fashion-clip) | category + attribute classification | MIT | model card license: `mit` |
| [mattmdjaga/segformer_b2_clothes](https://huggingface.co/mattmdjaga/segformer_b2_clothes) | fallback clothes parser | NVIDIA Source Code License (SegFormer) | **non-commercial**: "research or evaluation purposes only" ([license](https://github.com/NVlabs/SegFormer/blob/master/LICENSE)) |

Because of the SegFormer license, this tool as a whole is for personal,
non-commercial use only.

Python dependencies (PyTorch, transformers, OpenCV, NumPy, Pillow, PyYAML, timm,
kornia, einops) are installed from PyPI under their own open-source licenses.

"""Bake mesh inputs. Use a temporary directory outside the project."""
import argparse
import importlib
import json
from pathlib import Path
import re

from voxel import bake


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", type=Path)
    parser.add_argument("modules", nargs="+", choices=("common", "village", "greyford", "regions"))
    parser.add_argument("--only", action="append", default=[], metavar="GROUP/NAME",
                        help="rebuild only this model, e.g. village/interior (repeatable)")
    args = parser.parse_args()
    folder = args.folder.resolve()
    game = Path(__file__).resolve().parents[2]
    if folder == game or game in folder.parents:
        parser.error("Choose an output directory outside the Godot project")
    catalog = {}
    selected = set(args.only)
    for group in args.modules:
        for name, model in importlib.import_module(group).models():
            if selected and name not in selected:
                continue
            if name in catalog or not re.fullmatch(group + r"/[a-z0-9_/-]+", name):
                raise ValueError(f"Bad or duplicate asset name: {name}")
            catalog[name] = bake(model, name, folder)
    if selected - catalog.keys():
        parser.error("Unknown model in the selected modules: " + ", ".join(sorted(selected - catalog.keys())))
    (folder / "catalog.json").write_text(json.dumps(catalog, indent=2), encoding="utf-8")
    print(f"{len(catalog)} models, {sum(m['quads'] * 2 for m in catalog.values()):,} triangles")


if __name__ == "__main__":
    main()

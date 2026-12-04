#!/usr/bin/env python3
"""Apply FeatherStack branding to the OHOS project generated in CI.

The OHOS Flutter fork generates a project from the Dart package name
(`mono_dash`), which leaks into the launcher label and uses the template
Flutter icon. This script rewrites only the generated resource files, so the
workflow can keep generating `ohos/` on a clean runner without committing it.

Usage:
  python3 scripts/harmonyos/brand_ohos.py --root ohos \
    --version-name 1.3.0-beta.9 --version-code 41
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
from pathlib import Path

APP_NAME = "FeatherStack"
APP_NAME_ZH = "羽栈"
APP_DESC = "FeatherStack mobile server management"
APP_DESC_ZH = "羽栈 · 移动端服务器运维工具"
DEFAULT_BUNDLE = "cc.boring_lab.monodash"

STRING_VALUES = {
    "app_name": APP_NAME,
    "EntryAbility_label": APP_NAME,
    "module_desc": APP_DESC,
    "EntryAbility_desc": APP_DESC,
    "app_desc": APP_DESC,
}
STRING_VALUES_ZH = {
    "app_name": APP_NAME_ZH,
    "EntryAbility_label": APP_NAME_ZH,
    "module_desc": APP_DESC_ZH,
    "EntryAbility_desc": APP_DESC_ZH,
    "app_desc": APP_DESC_ZH,
}


def replace_json_string(source: str, key: str, value: str) -> str:
    """Replace a JSON5 string field without parsing the whole file.

    OHOS json5 files contain comments and a few non-standard constructs, so a
    narrow regex is safer than a JSON5 parser here. `count=0` is intentional:
    `icon`/`label` can appear on both the module and ability levels.
    """
    pattern = re.compile(rf'("{re.escape(key)}"\s*:\s*")[^"]*(")')
    if not pattern.search(source):
        return source
    return pattern.sub(lambda match: match.group(1) + value + match.group(2), source)


def replace_json_number(source: str, key: str, value: int) -> str:
    return re.sub(
        rf'("{re.escape(key)}"\s*:\s*)\d+',
        lambda match: match.group(1) + str(value),
        source,
    )


def update_string_file(path: Path, values: dict[str, str]) -> None:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return
    changed = False
    for item in data.get("string", []):
        name = item.get("name")
        if name in values and item.get("value") != values[name]:
            item["value"] = values[name]
            changed = True
    if changed:
        path.write_text(
            json.dumps(data, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )


def ensure_localized_strings(root: Path) -> None:
    """Create/update zh_CN resources next to every base string table."""
    for resources in (
        root / "AppScope/resources",
        root / "entry/src/main/resources",
    ):
        for base in resources.glob("base/element/string.json"):
            localized_dir = base.parent.parent.parent / "zh_CN" / "element"
            localized = localized_dir / "string.json"
            localized_dir.mkdir(parents=True, exist_ok=True)
            if not localized.exists():
                shutil.copyfile(base, localized)
            update_string_file(base, STRING_VALUES)
            update_string_file(localized, STRING_VALUES_ZH)


def copy_icon(source: Path, target: Path) -> None:
    if not source.exists():
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
    print(f"brand icon: {target}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default="ohos", type=Path)
    parser.add_argument("--bundle", default=DEFAULT_BUNDLE)
    parser.add_argument("--version-name", default="")
    parser.add_argument("--version-code", default="")
    parser.add_argument(
        "--icon-full",
        default="assets/icons/featherstack-default.png",
        type=Path,
    )
    parser.add_argument(
        "--icon-foreground",
        default="assets/icons/featherstack-foreground.png",
        type=Path,
    )
    args = parser.parse_args()

    root: Path = args.root
    if not root.is_dir():
        print(f"OHOS project not found: {root}")
        return 1

    app_files = [root / "AppScope/app.json5"]
    app_files = [path for path in app_files if path.is_file()]
    for path in app_files:
        source = path.read_text(encoding="utf-8")
        source = replace_json_string(source, "bundleName", args.bundle)
        source = replace_json_string(source, "label", "$string:app_name")
        source = replace_json_string(source, "icon", "$media:app_icon")
        if args.version_name:
            source = replace_json_string(source, "versionName", args.version_name)
        if args.version_code:
            source = replace_json_number(
                source, "versionCode", int(args.version_code)
            )
        path.write_text(source, encoding="utf-8")
        print(f"brand app: {path}")

    module_files = [root / "entry/src/main/module.json5"]
    for path in [path for path in module_files if path.is_file()]:
        source = path.read_text(encoding="utf-8")
        source = replace_json_string(source, "label", "$string:EntryAbility_label")
        source = replace_json_string(source, "icon", "$media:icon")
        source = replace_json_string(source, "startWindowIcon", "$media:startIcon")
        path.write_text(source, encoding="utf-8")
        print(f"brand module: {path}")

    resource_roots = (
        root / "AppScope/resources",
        root / "entry/src/main/resources",
    )
    for resources in resource_roots:
        if not resources.is_dir():
            continue
        for string_file in resources.glob("*/element/string.json"):
            if "zh_CN" not in string_file.parts:
                update_string_file(string_file, STRING_VALUES)
    ensure_localized_strings(root)

    # Ensure the two resource media roots exist even if a template variant
    # omitted one; app.json5/module.json5 now reference these names.
    app_media = root / "AppScope/resources/base/media"
    entry_media = root / "entry/src/main/resources/base/media"
    # Only touch the app's own resource folders. `oh_modules` may contain
    # package media directories after `flutter pub get`; traversing those would
    # overwrite dependency icons and slow the build down.
    media_dirs = [
        *((root / "AppScope/resources").glob("*/media")),
        *((root / "entry/src/main/resources").glob("*/media")),
    ]
    for media in dict.fromkeys((app_media, entry_media, *media_dirs)):
        if not media.is_dir():
            media.mkdir(parents=True, exist_ok=True)
        for name in ("app_icon.png", "icon.png"):
            copy_icon(args.icon_full, media / name)
        for name in ("startIcon.png", "start_icon.png"):
            copy_icon(args.icon_foreground, media / name)
        # Some templates use a transparent foreground for the layered icon.
        if (media / "foreground.png").exists():
            copy_icon(args.icon_foreground, media / "foreground.png")

    print(
        f"Branding applied: {APP_NAME}, bundle {args.bundle}, "
        f"version {args.version_name or '(unchanged)'}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

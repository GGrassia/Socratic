#!/usr/bin/env python3
"""Builds the Microsoft 365 Copilot skill package (a ZIP with SKILL.md at its root).

Usage:
  python3 package-m365.py            # writes dist/m365/socratic.zip
  python3 package-m365.py --out DIR  # writes DIR/socratic.zip

Upload the ZIP in Microsoft 365 Copilot Chat: Plugins > Add > Upload
(or Home > Agents > More agents > Add > Upload skill).
"""

import argparse
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
HARNESS = ROOT / "harnesses" / "m365-copilot"
DIST = ROOT / "dist" / "m365"
ZIP_NAME = "socratic.zip"
MAX_INSTRUCTIONS = 20000
MAX_DESCRIPTION = 1024
SKILL_NAME = "socratic"


def clean(path):
    text = path.read_text(encoding="utf-8-sig")
    return text.replace("\r\n", "\n").replace("\r", "\n").rstrip("\n")


def assemble(header, body, tail):
    parts = [clean(header), clean(body)]
    if tail is not None:
        parts.append(clean(tail))
    return "\n\n".join(parts) + "\n"


def validate(skill_md):
    if not skill_md.startswith("---\n"):
        sys.exit("SKILL.md: missing YAML frontmatter")
    end = skill_md.find("\n---\n", 4)
    if end < 0:
        sys.exit("SKILL.md: frontmatter is never closed")
    front, body = skill_md[4:end], skill_md[end + 5 :]

    meta = {}
    for line in front.splitlines():
        if ":" in line and not line.startswith((" ", "\t")):
            key, value = line.split(":", 1)
            meta[key.strip()] = value.strip()

    name = meta.get("name", "")
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) or len(name) > 64:
        sys.exit(f"SKILL.md: invalid skill name {name!r}")
    if name != SKILL_NAME:
        sys.exit(f"SKILL.md: skill name {name!r} must be {SKILL_NAME!r}")
    description = meta.get("description", "")
    if not description or len(description) > MAX_DESCRIPTION:
        sys.exit(f"SKILL.md: description must be 1-{MAX_DESCRIPTION} characters")
    if len(body) >= MAX_INSTRUCTIONS:
        sys.exit(f"SKILL.md: instructions are {len(body)} characters, limit is {MAX_INSTRUCTIONS}")
    if "{{" in skill_md:
        sys.exit("SKILL.md: has an unfilled {{placeholder}}")


def build(out_dir):
    skill_md = assemble(
        HARNESS / "tutor.skill-header",
        ROOT / "shared" / "tutor.md",
        HARNESS / "tutor.tail",
    )
    researcher_md = clean(ROOT / "shared" / "researcher.md") + "\n\n" + clean(HARNESS / "researcher.tail") + "\n"
    reflect_md = clean(ROOT / "shared" / "reflect.md") + "\n\n" + clean(HARNESS / "reflect.tail") + "\n"
    notice = (
        clean(ROOT / "NOTICE")
        + "\n\nAdapted for Microsoft 365 Copilot (skill packaging): SKILL.md and the reference files\n"
        "were assembled from shared/tutor.md, shared/researcher.md and shared/reflect.md with\n"
        "Microsoft 365-specific instructions.\n"
    )

    validate(skill_md)

    files = {
        "SKILL.md": skill_md,
        "references/researcher.md": researcher_md,
        "references/reflect.md": reflect_md,
        "NOTICE.md": notice,
    }
    out_dir.mkdir(parents=True, exist_ok=True)
    zip_path = out_dir / ZIP_NAME
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        for arcname, text in files.items():
            info = zipfile.ZipInfo(arcname, (2026, 12, 16, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            zf.writestr(info, text.encode("utf-8"))
    return zip_path


def main():
    parser = argparse.ArgumentParser(description="Build the Microsoft 365 Copilot Socratic skill ZIP.")
    parser.add_argument("--out", type=Path, default=DIST, help="output directory (default: dist/m365)")
    args = parser.parse_args()
    zip_path = build(args.out)
    print(f"Built {zip_path}")
    print("Upload it in Microsoft 365 Copilot Chat: Plugins > Add > Upload (or Home > Agents > More agents > Add > Upload skill).")


if __name__ == "__main__":
    main()

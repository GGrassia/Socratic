"""Static checks on an installed tree: every generated file parses and is well formed.

Usage: python check_files.py <home>   (needs PyYAML; run.sh provides it through uv)
"""

import sys
import tomllib
from pathlib import Path

import yaml

home = Path(sys.argv[1])
errors = []


def fail(path, message):
    errors.append(f"{path.relative_to(home)}: {message}")


def front_matter(path, text):
    if not text.startswith("---\n"):
        return None, text
    end = text.find("\n---\n", 4)
    if end < 0:
        fail(path, "frontmatter is never closed")
        return None, ""
    try:
        meta = yaml.safe_load(text[4:end])
    except yaml.YAMLError as e:
        fail(path, f"frontmatter is not valid YAML: {e}")
        return None, ""
    if not isinstance(meta, dict):
        fail(path, "frontmatter is not a mapping")
        return None, ""
    return meta, text[end + 5:]


files = sorted(p for p in home.rglob("*") if p.is_file() and p.name != ".bak" and not p.name.endswith(".bak"))
for path in files:
    raw = path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        fail(path, "starts with a BOM")
    if b"\r" in raw:
        fail(path, "contains CR line endings")
    if not raw.endswith(b"\n"):
        fail(path, "does not end with a newline")
    text = raw.decode("utf-8")
    if "{{" in text:
        fail(path, "has an unfilled {{placeholder}}")

    if path.suffix == ".toml":
        try:
            data = tomllib.loads(text)
        except tomllib.TOMLDecodeError as e:
            fail(path, f"invalid TOML: {e}")
            continue
        if len(data.get("developer_instructions", "").strip()) < 500:
            fail(path, "developer_instructions is missing or suspiciously short")
        if path.parent.name == "agents" and not data.get("name"):
            fail(path, "agent has no name")
    elif path.suffix == ".yaml":
        try:
            yaml.safe_load(text)
        except yaml.YAMLError as e:
            fail(path, f"invalid YAML: {e}")
    elif path.suffix == ".md":
        meta, body = front_matter(path, text)
        if meta is not None and not meta.get("description"):
            fail(path, "frontmatter has no description")
        if meta is not None and len(str(meta.get("description", ""))) > 1024:
            fail(path, "description is longer than 1024 characters")
        if path.name == "SKILL.md" and meta is not None and meta.get("name") != path.parent.name:
            fail(path, f"skill name {meta.get('name')!r} does not match its folder {path.parent.name!r}")
        if len(body.strip()) < 100:
            fail(path, "body is missing or suspiciously short")

for e in errors:
    print(f"  {e}")
print(f"  checked {len(files)} files, {len(errors)} problems")
sys.exit(1 if errors else 0)

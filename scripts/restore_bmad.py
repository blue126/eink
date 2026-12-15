# /// script
# requires-python = ">=3.11"
# ///
"""Restore the project's pinned BMAD runtime without running a package installer."""
import argparse
import base64
import csv
import hashlib
import io
import json
from pathlib import Path
import re
import tarfile
import tomllib
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
VERSION = "6.12.0"
URL = f"https://registry.npmjs.org/bmad-method/-/bmad-method-{VERSION}.tgz"
SHA512 = "gbbHo32TxCPwo4Yy70kqykFRwN5UdYqfnDKTsKAsF9m5qtLeoiCgEawj/LuzLBHLrYA0WTOyL/XWtXpgyDonMQ=="
POLICY = b"policy:\n  allow_implicit_invocation: false\n"
MODULES = ("core", "bmm")


def package_files(raw):
    if hashlib.sha512(raw).digest() != base64.b64decode(SHA512):
        raise SystemExit("BMAD archive digest mismatch")
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        return {m.name: archive.extractfile(m).read() for m in archive if m.isfile()
                and "__pycache__" not in m.name and not m.name.endswith(".pyc")}


def runtime(files):
    if files["package/LICENSE"] != (ROOT / "_bmad/LICENSE").read_bytes():
        raise SystemExit("BMAD license mismatch")
    outputs = {}
    with (ROOT / "_bmad/_config/skill-manifest.csv").open(encoding="utf-8") as f:
        skills = list(csv.DictReader(f))
    for entry in skills:
        name, module = entry["name"], entry["module"]
        if not re.fullmatch(r"bmad-[a-z0-9-]+", name) or module not in MODULES:
            raise SystemExit("Unexpected BMAD skill")
        directory = Path(entry["path"]).parent
        if directory.name != name or directory.parts[:2] != ("_bmad", module):
            raise SystemExit("Invalid skill path")
        prefix = f"package/src/{module}-skills/{directory.relative_to(Path('_bmad', module))}/"
        if prefix + "SKILL.md" not in files:
            raise SystemExit(f"Missing skill {name}")
        for client in (".agents", ".claude"):
            base = Path(client, "skills", name)
            for member, data in files.items():
                if member.startswith(prefix):
                    outputs[base / member[len(prefix):]] = data
            if client == ".agents":
                outputs[base / "agents/openai.yaml"] = POLICY
        summary = entry["description"]
        if any(c in summary for c in "\"':\n"):
            summary = json.dumps(summary, ensure_ascii=False)
        outputs[Path(f".opencode/commands/{name}.md")] = (
            f"---\ndescription: {summary}\n---\n\n@skills/{name}\n").encode()
    for member, data in files.items():
        path = Path(member)
        if str(path.parent) == "package/src/scripts" and path.suffix == ".py":
            outputs[Path("_bmad/scripts", path.name)] = data
    for module in MODULES:
        for suffix in ("module-help.csv", "v6-shims/README.md"):
            outputs[Path("_bmad", module, suffix)] = files[f"package/src/{module}-skills/{suffix}"]
    return outputs


def local_defaults():
    # Older agents still read YAML. Never replace existing personal answers.
    base = tomllib.loads((ROOT / "_bmad/config.toml").read_text())
    defaults = '[core]\nuser_name = "Reader"\ncommunication_language = "Chinese"\n\n[modules.bmm]\nuser_skill_level = "intermediate"\n'
    user = ROOT / "_bmad/config.user.toml"
    settings = tomllib.loads(user.read_text() if user.exists() else defaults)
    result = {user.relative_to(ROOT): defaults.encode()}
    for module in MODULES:
        cfg = {**base["core"], **settings.get("core", {})}
        if module == "bmm":
            cfg.update(base["modules"]["bmm"])
            cfg.update(settings.get("modules", {}).get("bmm", {}))
        result[Path("_bmad", module, "config.yaml")] = "".join(
            f"{k}: {json.dumps(v, ensure_ascii=False)}\n" for k, v in cfg.items()).encode()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Use a previously downloaded archive")
    parser.add_argument("--check", action="store_true", help="Check without writing")
    args = parser.parse_args()
    if args.archive:
        raw = args.archive.read_bytes()
    else:
        with urllib.request.urlopen(URL, timeout=45) as response:
            raw = response.read()
    outputs = runtime(package_files(raw))
    local = local_defaults()
    missing = []
    for rel, data in {**outputs, **local}.items():
        path = ROOT / rel
        if rel.is_absolute() or ".." in rel.parts or path.resolve() != path:
            raise SystemExit(f"Unsafe destination: {rel}")
        if not path.exists():
            missing.append((path, data))
        elif rel not in local and path.read_bytes() != data:
            raise SystemExit(f"Local changes preserved. Review {rel} before restoring.")
    if args.check and missing:
        raise SystemExit(f"{len(missing)} missing files, first: {missing[0][0]}")
    for path, data in missing:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as f:
            f.write(data)
    print(f"BMAD {VERSION}: {len(outputs)} runtime files verified, {len(missing)} files created")


if __name__ == "__main__":
    main()

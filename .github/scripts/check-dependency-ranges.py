"""Fail when a dependency requirement pins an exact version or caps the range.

Users resolve this package's dependencies together with their own, so an exact
pin (`=1.2.3`, `== 1.2.3`, or Mix's bare `1.2.3`) or an upper bound (`<2.0`, `<= 1.5`) restricts which
packages they can combine. Align lockfiles instead (see check-wasmtime-cache.py).
"""

import re
import sys
import tomllib
from pathlib import Path

CARGO_TABLES = ("dependencies", "build-dependencies")
CARGO_RESTRICTIVE = re.compile(r"(^|,)\s*(=|<)")
# Mix reads a clause with no operator as `==`, unlike Cargo, which reads it as `^`.
MIX_RESTRICTIVE = re.compile(r"(^|\band\b|\bor\b)\s*(==|<|\d)")
MIX_ATTRIBUTE = re.compile(r'^\s*@(\w+)\s+"([^"]+)"', re.M)
MIX_DEP = re.compile(r'\{\s*:(\w+)\s*,\s*(?:"([^"]+)"|@(\w+))')
COMMENT = re.compile(r"^\s*#.*$", re.M)


def cargo_requirements(path):
    manifest = tomllib.loads(Path(path).read_text())
    tables = [manifest.get(name, {}) for name in CARGO_TABLES]
    tables += [
        target.get(name, {})
        for target in manifest.get("target", {}).values()
        for name in CARGO_TABLES
    ]
    for table in tables:
        for name, spec in table.items():
            version = spec.get("version") if isinstance(spec, dict) else spec
            if version and CARGO_RESTRICTIVE.search(version):
                yield f"{name} {version!r}"


def mix_requirements(path):
    source = COMMENT.sub("", Path(path).read_text())
    attributes = dict(MIX_ATTRIBUTE.findall(source))
    for name, literal, attribute in MIX_DEP.findall(source):
        version = literal or attributes.get(attribute)
        if version is None:
            yield f"{name} @{attribute}, which is not a string literal this check can read"
        elif MIX_RESTRICTIVE.search(version):
            yield f"{name} {version!r}"


def violations(path):
    read = mix_requirements if path.endswith(".exs") else cargo_requirements
    return [f"{path}: {violation}" for violation in read(path)]


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Usage: check-dependency-ranges.py Cargo.toml|mix.exs...")
    found = [line for path in sys.argv[1:] for line in violations(path)]
    if found:
        sys.exit(
            "Exact pins or upper bounds restrict users' dependency combinations:\n  "
            + "\n  ".join(found)
            + "\nUse a compatible range and align lockfiles instead."
        )
    print("Dependency requirements are compatible ranges")

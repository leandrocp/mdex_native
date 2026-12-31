"""Fail when the e2e fixture app locks a different lumis than the targeted release.

The e2e suite runs mdex_native next to the `:lumis` package, so the fixture has
to lock the release whose lockfile check-wasmtime-cache.py compares against.
"""

import re
import sys
from pathlib import Path


def find(pattern, path):
    match = re.search(pattern, Path(path).read_text())
    if not match:
        raise ValueError(f"{path}: no lumis version found")
    return match[1]


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: check-lumis-fixture.py FIXTURE_MIX_LOCK LUMIS_MIX_EXS")
    try:
        locked = find(r'"lumis": \{:hex, :lumis, "([^"]+)"', sys.argv[1])
        targeted = find(r'@version "([^"]+)"', sys.argv[2])
    except (OSError, ValueError) as error:
        sys.exit(str(error))
    if locked != targeted:
        sys.exit(
            f"The e2e fixture locks lumis {locked}, but LUMIS_REF targets lumis {targeted}.\n"
            "Run `mix deps.update lumis` in integration_test/fixtures/dummy_app."
        )
    print(f"e2e fixture locks the targeted lumis {targeted}")

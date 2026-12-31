import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


class LumisFixtureTest(unittest.TestCase):
    def test_requires_the_fixture_to_lock_the_targeted_release(self):
        script = Path(__file__).with_name("check-lumis-fixture.py")
        cases = [
            ("0.10.12", "0.10.12", True),
            ("0.10.11", "0.10.12", False),
            ("0.10.12", "0.10.1", False),
            (None, "0.10.12", False),
        ]
        with tempfile.TemporaryDirectory() as directory:
            lock, mix = Path(directory) / "mix.lock", Path(directory) / "mix.exs"
            for locked, targeted, succeeds in cases:
                with self.subTest(locked=locked, targeted=targeted):
                    entry = f'  "lumis": {{:hex, :lumis, "{locked}", "abc", [:mix], []}},\n' if locked else ""
                    lock.write_text(
                        "%{\n"
                        '  "jason": {:hex, :jason, "1.4.5", "abc", [:mix], []},\n'
                        + entry
                        + '  "lumis_wasm_css": {:hex, :lumis_wasm_css, "0.26.6", "abc", [:mix], []},\n}\n'
                    )
                    mix.write_text(f'defmodule Lumis.MixProject do\n  @version "{targeted}"\nend\n')
                    result = subprocess.run(
                        [sys.executable, str(script), str(lock), str(mix)],
                        capture_output=True,
                        text=True,
                    )
                    self.assertEqual(result.returncode, 0 if succeeds else 1, result.stderr)
                    if locked == "0.10.11":
                        self.assertIn("locks lumis 0.10.11", result.stderr)
                        self.assertIn("targets lumis 0.10.12", result.stderr)


if __name__ == "__main__":
    unittest.main()

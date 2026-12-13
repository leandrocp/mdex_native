import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class DependencyRangesTest(unittest.TestCase):
    def check(self, name, content):
        script = Path(__file__).with_name("check-dependency-ranges.py")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / name
            path.write_text(content)
            return subprocess.run(
                [sys.executable, str(script), str(path)], capture_output=True, text=True
            )

    def test_rejects_exact_pins_and_upper_bounds(self):
        cases = [
            ('a = "1.2"\nb = { version = "0.6.7", optional = true }', True),
            ('a = "^1.2, >=1.2.3"', True),
            ('a = "=1.2.3"', False),
            ('a = { version = "= 0.6.7", optional = true }', False),
            ('a = ">=1.0, <2.0"', False),
            ('a = "<= 1.5"', False),
        ]
        for dependencies, succeeds in cases:
            with self.subTest(dependencies=dependencies):
                result = self.check("Cargo.toml", f"[dependencies]\n{dependencies}\n")
                self.assertEqual(result.returncode, 0 if succeeds else 1, result.stderr)

    def test_checks_target_specific_cargo_dependencies(self):
        result = self.check(
            "Cargo.toml", '[target.\'cfg(unix)\'.dependencies]\nlibc = "=0.2.1"\n'
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("libc '=0.2.1'", result.stderr)

    def test_checks_mix_dependencies(self):
        cases = [
            ('{:rustler, "~> 0.32", optional: true}', True),
            ('{:rustler_precompiled, ">= 0.8.0"}', True),
            ('{:rustler, "== 0.32.1"}', False),
            ('{:rustler, "0.32.1"}', False),
            ('{:rustler, ">= 0.30.0 and < 0.33.0"}', False),
            ('{:rustler, "~> 0.30 or 0.32.1"}', False),
            ('{:rustler, @rustler}', True),
            ('{:rustler, @pinned}', False),
            ('{:rustler, @unknown}', False),
            ('\n  # {:rustler, "== 0.32.1"},\n  {:rustler, "~> 0.32"}', True),
        ]
        attributes = '@rustler "~> 0.32"\n@pinned "0.32.1"\n'
        for dependency, succeeds in cases:
            with self.subTest(dependency=dependency):
                result = self.check("mix.exs", f"{attributes}defp deps, do: [{dependency}]\n")
                self.assertEqual(result.returncode, 0 if succeeds else 1, result.stderr)


class ReleaseWorkflowTest(unittest.TestCase):
    """Releases build the NIFs from the lockfile the Wasmtime check verified."""

    def test_release_build_is_locked_and_gated_on_wasmtime_alignment(self):
        workflow = (ROOT / ".github/workflows/publish.yml").read_text()
        job = re.search(r"^  release-nifs:\n((?:    .*\n|\n)+)", workflow, re.M)
        self.assertIsNotNone(job, "publish.yml has no release-nifs job")
        self.assertRegex(job.group(1), r"(?m)^    needs: wasmtime-cache$")
        self.assertRegex(job.group(1), r"(?m)^      locked: true$")


if __name__ == "__main__":
    unittest.main()

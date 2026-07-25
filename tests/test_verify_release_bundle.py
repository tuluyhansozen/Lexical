from __future__ import annotations

import subprocess
import tempfile
import unittest
from pathlib import Path


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = REPOSITORY_ROOT / "scripts" / "verify_release_bundle.sh"


class VerifyReleaseBundleTests(unittest.TestCase):
    def run_verifier(self, bundle: Path) -> subprocess.CompletedProcess[str]:
        self.assertTrue(SCRIPT.is_file(), "verify_release_bundle.sh must exist")
        return subprocess.run(
            ["bash", str(SCRIPT), str(bundle)],
            cwd=REPOSITORY_ROOT,
            check=False,
            capture_output=True,
            text=True,
        )

    @staticmethod
    def make_valid_app(root: Path) -> Path:
        app = root / "Lexical.app"
        resources = app / "Resources"
        resources.mkdir(parents=True)
        (resources / "seed_data.json").write_text("[]\n", encoding="utf-8")
        (resources / "roots.json").write_text("[]\n", encoding="utf-8")
        return app

    def test_missing_input_returns_exit_two(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            result = self.run_verifier(
                Path(temporary_directory) / "Missing.app"
            )

        self.assertEqual(result.returncode, 2, result.stderr)

    def test_clean_app_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            result = self.run_verifier(app)

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_parent_tmp_directory_is_not_treated_as_bundled_scratch(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory) / "tmp")
            result = self.run_verifier(app)

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_archive_resolves_embedded_app(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            archive = Path(temporary_directory) / "Lexical.xcarchive"
            self.make_valid_app(archive / "Products" / "Applications")
            result = self.run_verifier(archive)

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_forbidden_release_artifacts_fail(self) -> None:
        forbidden_paths = (
            "certificate.p12",
            "generation.jsonl",
            "runtime.log",
            "seed_data.backup.json",
            "seed_data_updated.json",
            "Resources/Icons/tmp/diagnosis.svg",
            "Lexical.storekit",
        )

        for relative_path in forbidden_paths:
            with self.subTest(relative_path=relative_path):
                with tempfile.TemporaryDirectory() as temporary_directory:
                    app = self.make_valid_app(Path(temporary_directory))
                    artifact = app / relative_path
                    artifact.parent.mkdir(parents=True, exist_ok=True)
                    artifact.write_text("forbidden\n", encoding="utf-8")
                    result = self.run_verifier(app)

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(relative_path.split("/")[-1], result.stderr)

    def test_duplicate_canonical_seed_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            duplicate = app / "Duplicate" / "seed_data.json"
            duplicate.parent.mkdir()
            duplicate.write_text("[]\n", encoding="utf-8")
            result = self.run_verifier(app)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("seed_data.json", result.stderr)

    def test_missing_canonical_seed_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            (app / "Resources" / "roots.json").unlink()
            result = self.run_verifier(app)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("roots.json", result.stderr)


if __name__ == "__main__":
    unittest.main()

from __future__ import annotations

import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = REPOSITORY_ROOT / "scripts" / "verify_release_bundle.sh"


class VerifyReleaseBundleTests(unittest.TestCase):
    def test_release_rejects_local_networking_exemption(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            app = self.make_valid_app(Path(directory))
            path = app / "Info.plist"
            info = plistlib.loads(path.read_bytes())
            info["NSAppTransportSecurity"] = {"NSAllowsLocalNetworking": True}
            self.write_plist(path, info)
            result = self.run_verifier(app)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("local networking", result.stderr)

    def test_release_rejects_mock_provider_in_embedded_framework(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            app = self.make_valid_app(Path(directory))
            framework = app / "Frameworks" / "LexicalCore.framework"
            framework.mkdir(parents=True)
            (framework / "LexicalCore").write_bytes(b"fixture MockLLMProvider symbol")
            self.write_plist(framework / "Info.plist", {"CFBundleExecutable": "LexicalCore"})
            result = self.run_verifier(app)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("MockLLMProvider", result.stderr)

    def run_verifier(self, bundle: Path, expect_production: str = "1") -> subprocess.CompletedProcess[str]:
        self.assertTrue(SCRIPT.is_file(), "verify_release_bundle.sh must exist")
        return subprocess.run(
            ["bash", str(SCRIPT), str(bundle)],
            cwd=REPOSITORY_ROOT,
            check=False,
            capture_output=True,
            text=True,
            env={**os.environ, "EXPECT_PRODUCTION_ENTITLEMENTS": expect_production},
        )

    def make_valid_app(self, root: Path) -> Path:
        app = root / "Lexical.app"
        resources = app / "Resources"
        resources.mkdir(parents=True)
        (resources / "seed_data.json").write_text("[]\n", encoding="utf-8")
        (resources / "roots.json").write_text("[]\n", encoding="utf-8")
        (app / "Acknowledgements.plist").write_bytes(plistlib.dumps([{
            "id": "wiktionary",
            "title": "Wiktionary",
            "notice": "Derived from Wiktionary.",
            "license": "CC BY-SA 4.0",
            "licenseURL": "https://creativecommons.org/licenses/by-sa/4.0/",
        }]))
        executable = app / "Lexical"
        shutil.copyfile("/usr/bin/yes", executable)
        executable.chmod(0o755)

        self.write_plist(
            app / "Info.plist",
            {
                "CFBundleExecutable": "Lexical",
                "CFBundleIdentifier": "com.lexical.Lexical",
                "CFBundleIcons": {
                    "CFBundlePrimaryIcon": {
                        "CFBundleIconFiles": ["AppIcon60x60"],
                        "CFBundleIconName": "AppIcon",
                    }
                },
                "CFBundleURLTypes": [
                    {
                        "CFBundleURLName": "com.lexical.Lexical",
                        "CFBundleURLSchemes": ["lexical"],
                    }
                ],
                "MinimumOSVersion": "17.0",
            },
        )
        self.sign_app(
            app,
            {
                "com.apple.security.application-groups": [
                    "group.com.lexical.Lexical"
                ],
                "com.apple.developer.icloud-services": ["CloudKit"],
                "com.apple.developer.icloud-container-identifiers": [
                    "iCloud.com.lexical.app"
                ],
                "com.apple.developer.icloud-container-environment":
                    "Production",
                "com.apple.developer.applesignin": ["Default"],
                "com.apple.developer.devicecheck.appattest-environment":
                    "production",
                "aps-environment": "production",
            },
        )
        self.write_plist(
            app / "PrivacyInfo.xcprivacy",
            {
                "NSPrivacyTracking": False,
                "NSPrivacyCollectedDataTypes": [
                    {
                        "NSPrivacyCollectedDataType":
                            "NSPrivacyCollectedDataTypeUserID",
                        "NSPrivacyCollectedDataTypeLinked": True,
                        "NSPrivacyCollectedDataTypeTracking": False,
                        "NSPrivacyCollectedDataTypePurposes": [
                            "NSPrivacyCollectedDataTypePurposeAppFunctionality"
                        ],
                    },
                    {
                        "NSPrivacyCollectedDataType":
                            "NSPrivacyCollectedDataTypePurchaseHistory",
                        "NSPrivacyCollectedDataTypeLinked": True,
                        "NSPrivacyCollectedDataTypeTracking": False,
                        "NSPrivacyCollectedDataTypePurposes": [
                            "NSPrivacyCollectedDataTypePurposeAppFunctionality"
                        ],
                    },
                    {
                        "NSPrivacyCollectedDataType":
                            "NSPrivacyCollectedDataTypeProductInteraction",
                        "NSPrivacyCollectedDataTypeLinked": True,
                        "NSPrivacyCollectedDataTypeTracking": False,
                        "NSPrivacyCollectedDataTypePurposes": [
                            "NSPrivacyCollectedDataTypePurposeProductPersonalization"
                        ],
                    },
                    {
                        "NSPrivacyCollectedDataType":
                            "NSPrivacyCollectedDataTypeOtherUserContent",
                        "NSPrivacyCollectedDataTypeLinked": False,
                        "NSPrivacyCollectedDataTypeTracking": False,
                        "NSPrivacyCollectedDataTypePurposes": [
                            "NSPrivacyCollectedDataTypePurposeAppFunctionality"
                        ],
                    },
                ],
                "NSPrivacyAccessedAPITypes": [
                    {
                        "NSPrivacyAccessedAPIType":
                            "NSPrivacyAccessedAPICategoryUserDefaults",
                        "NSPrivacyAccessedAPITypeReasons": [
                            "CA92.1",
                            "1C8F.1",
                        ],
                    }
                ],
            },
        )
        return app

    @staticmethod
    def write_plist(path: Path, value: dict[str, object]) -> None:
        with path.open("wb") as file:
            plistlib.dump(value, file)

    def sign_app(
        self,
        app: Path,
        entitlements: dict[str, object],
    ) -> None:
        # codesign rejects loose top-level files in this macOS-style fixture
        # bundle, so they are parked while signing.
        parked = [
            (app / name, app.parent / name)
            for name in ("PrivacyInfo.xcprivacy", "Acknowledgements.plist")
            if (app / name).exists()
        ]
        for original, parked_path in parked:
            original.rename(parked_path)

        entitlements_path = app.parent / "entitlements.plist"
        self.write_plist(entitlements_path, entitlements)
        try:
            subprocess.run(
                [
                    "/usr/bin/codesign",
                    "--force",
                    "--sign",
                    "-",
                    "--entitlements",
                    str(entitlements_path),
                    str(app),
                ],
                check=True,
                capture_output=True,
                text=True,
            )
        finally:
            for original, parked_path in parked:
                parked_path.rename(original)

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
            (archive / "dSYMs" / "Lexical.app.dSYM").mkdir(parents=True)
            result = self.run_verifier(archive)

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("bundle tree sha256:", result.stdout)

    def test_unsigned_archive_passes_structure_checks_only(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            archive = Path(temporary_directory) / "Lexical.xcarchive"
            app = self.make_valid_app(archive / "Products" / "Applications")
            (archive / "dSYMs" / "Lexical.app.dSYM").mkdir(parents=True)
            subprocess.run(["/usr/bin/codesign", "--remove-signature", str(app)], check=True)
            result = self.run_verifier(archive, expect_production="0")
            signed_expected = self.run_verifier(archive)

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("entitlements not inspected", result.stdout)
        self.assertEqual(signed_expected.returncode, 1)
        self.assertIn("unable to read application entitlements", signed_expected.stderr)

    def test_archive_without_dsym_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            archive = Path(temporary_directory) / "Lexical.xcarchive"
            self.make_valid_app(archive / "Products" / "Applications")
            result = self.run_verifier(archive)

        self.assertEqual(result.returncode, 1)
        self.assertIn("Lexical.app.dSYM", result.stderr)

    def test_missing_acknowledgements_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            (app / "Acknowledgements.plist").unlink()
            result = self.run_verifier(app)

        self.assertEqual(result.returncode, 1)
        self.assertIn("Acknowledgements.plist", result.stderr)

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

    def test_missing_privacy_manifest_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            (app / "PrivacyInfo.xcprivacy").unlink()
            result = self.run_verifier(app)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("privacy manifest", result.stderr.lower())

    def test_missing_lexical_url_scheme_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            info_path = app / "Info.plist"
            with info_path.open("rb") as file:
                info = plistlib.load(file)
            info["CFBundleURLTypes"] = []
            self.write_plist(info_path, info)
            result = self.run_verifier(app)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("lexical URL scheme", result.stderr)

    def test_missing_primary_app_icon_metadata_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            info_path = app / "Info.plist"
            with info_path.open("rb") as file:
                info = plistlib.load(file)
            info.pop("CFBundleIcons")
            self.write_plist(info_path, info)
            result = self.run_verifier(app)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("primary app icon", result.stderr)

    def test_minimum_os_below_seventeen_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            app = self.make_valid_app(Path(temporary_directory))
            info_path = app / "Info.plist"
            with info_path.open("rb") as file:
                info = plistlib.load(file)
            info["MinimumOSVersion"] = "16.7"
            self.write_plist(info_path, info)
            result = self.run_verifier(app)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("MinimumOSVersion", result.stderr)

    def test_privacy_manifest_requires_collected_data_and_no_tracking(
        self,
    ) -> None:
        invalid_privacy_values = (
            {
                "NSPrivacyTracking": True,
                "NSPrivacyCollectedDataTypes": [{"placeholder": True}],
                "NSPrivacyAccessedAPITypes": [{"placeholder": True}],
            },
            {
                "NSPrivacyTracking": False,
                "NSPrivacyCollectedDataTypes": [],
                "NSPrivacyAccessedAPITypes": [{"placeholder": True}],
            },
            {
                "NSPrivacyTracking": False,
                "NSPrivacyCollectedDataTypes": [{"placeholder": True}],
                "NSPrivacyAccessedAPITypes": [],
            },
        )

        for privacy_value in invalid_privacy_values:
            with self.subTest(privacy_value=privacy_value):
                with tempfile.TemporaryDirectory() as temporary_directory:
                    app = self.make_valid_app(Path(temporary_directory))
                    self.write_plist(
                        app / "PrivacyInfo.xcprivacy",
                        privacy_value,
                    )
                    result = self.run_verifier(app)

                self.assertNotEqual(result.returncode, 0)
                self.assertIn("privacy manifest", result.stderr.lower())

    def test_missing_release_entitlement_fails(self) -> None:
        required_entitlements = (
            "com.apple.security.application-groups",
            "com.apple.developer.icloud-services",
            "com.apple.developer.icloud-container-identifiers",
            "com.apple.developer.icloud-container-environment",
            "com.apple.developer.applesignin",
            "com.apple.developer.devicecheck.appattest-environment",
            "aps-environment",
        )
        valid_entitlements: dict[str, object] = {
            "com.apple.security.application-groups": [
                "group.com.lexical.Lexical"
            ],
            "com.apple.developer.icloud-services": ["CloudKit"],
            "com.apple.developer.icloud-container-identifiers": [
                "iCloud.com.lexical.app"
            ],
            "com.apple.developer.icloud-container-environment": "Production",
            "com.apple.developer.applesignin": ["Default"],
            "com.apple.developer.devicecheck.appattest-environment":
                "production",
            "aps-environment": "production",
        }

        for entitlement in required_entitlements:
            with self.subTest(entitlement=entitlement):
                with tempfile.TemporaryDirectory() as temporary_directory:
                    app = self.make_valid_app(Path(temporary_directory))
                    invalid_entitlements = valid_entitlements.copy()
                    invalid_entitlements.pop(entitlement)
                    self.sign_app(app, invalid_entitlements)
                    result = self.run_verifier(app)

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(entitlement, result.stderr)


if __name__ == "__main__":
    unittest.main()

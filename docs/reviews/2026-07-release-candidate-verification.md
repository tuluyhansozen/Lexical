# July 2026 Release-Candidate Verification

This is the evidence ledger for release gates. A gate is not complete until it
has either a successful local transcript or a successful CI job URL.

## Local toolchain

- Xcode: 26.5 (17F42)
- Swift: 6.3.2
- Installed simulator runtime: iOS 26.2 (23C54)
- Selected SDK: iOS/iOS Simulator 26.5

The local SDK and simulator runtime are incompatible: `xcodebuild
-showdestinations` reports no eligible iOS Simulator destination. Simulator
execution therefore remains pending in `ios-release-gates`; local `swift test`
is not accepted as a substitute.

## Evidence

| Gate | Command or CI job | Result |
| --- | --- | --- |
| Swift package tests | `swift test --scratch-path /tmp/LexicalTask1` | PASS — 170 tests |
| Release-bundle matcher tests | `python3 -m unittest tests.test_verify_release_bundle` | PASS — 6 tests |
| LexicalCoreTests simulator-SDK compile | `xcodebuild -project Lexical.xcodeproj -target LexicalCoreTests -sdk iphonesimulator26.5 ... build` | PASS |
| LexicalTests simulator-SDK compile | `xcodebuild -project Lexical.xcodeproj -target LexicalTests -sdk iphonesimulator26.5 ... build` | PASS |
| LexicalUITests simulator-SDK compile | `xcodebuild -project Lexical.xcodeproj -target LexicalUITests -sdk iphonesimulator26.5 ... build` | PASS |
| Release simulator-SDK build | `xcodebuild -project Lexical.xcodeproj -target Lexical -sdk iphonesimulator26.5 -configuration Release ... build` | PASS |
| Release bundle hygiene | `bash scripts/verify_release_bundle.sh /tmp/LexicalTask2ReleaseTarget/Products/Release-iphonesimulator/Lexical.app` | PASS |
| SwiftFormat | `swiftformat --lint .` | PASS |
| SwiftLint | `python3 scripts/run_swiftlint.py` | PASS — portable baseline |
| ShellCheck | `find scripts -name '*.sh' -print0 \| xargs -0 shellcheck --severity=warning` | PASS |
| Python regression tests | `python3 -m unittest discover -s tests -p 'test_*.py'` | PASS — 35 tests |
| Seed-tool regression tests | `PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'` | PASS — 13 tests |
| iOS simulator execution | `ios-release-gates` | PENDING — add successful job URL |
| Generic simulator analysis | `ios-release-gates` | PENDING — add successful job URL |
| Unsigned archive | `ios-release-gates` | PENDING — add successful job URL |
| Signed archive/export and effective entitlements | Task 25 | PENDING |

## External blockers

- The two repository PKCS#12 files must be treated as compromised. Revocation,
  replacement signing-asset issuance, and incident-ticket evidence require
  Apple Developer account access and are not available from this workspace.

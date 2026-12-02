# Modernization priorities

This branch starts from upstream Horos `horos` plus the six commits in [macOS 27 compatibility PR #870](https://github.com/horosproject/horos/pull/870). The items below come from a source scan and should be verified with tests before behavior changes, especially for DICOM interoperability.

| Priority | Area | Evidence | Next verification step |
| --- | --- | --- | --- |
| 1 | macOS 27.2.1 viewer validation | PR #870 reports tested 2D, MPR, VR, and Endoscopy paths on macOS 27.0, with remaining runtime gaps. `test-data/macos-27-compatibility-check.sh` is a static check. | On 27.2.1, import the pinned samples in `test-data/dicom-samples`, then repeatedly open, render, close, and reopen 2D, MPR, Curved MPR, VR, Endoscopy, and PET/CT viewers. Record crashes and screenshots using synthetic or public data. |
| 2 | DICOM TLS configuration | `Horos/Sources/DICOMTLS.m` exposes NULL, EXPORT, RC4, anonymous, and legacy CBC cipher names; `Horos/Sources/DICOMTLS.h` defines temporary key paths under `/tmp`. | Trace the actual enabled suites and key-file permissions, test connections to representative PACS servers, then remove unsupported or unsafe choices and isolate temporary key material. |
| 3 | Network input bounds | `Horos/Sources/DCMTKQueryNode.mm` formats a remote host into `DIC_NODENAME` with `sprintf`; `Horos/Sources/OsiriXSCPDataHandler.mm` copies a file path into a caller-owned buffer with `strcpy`. | Establish destination capacities and input limits, add boundary tests for long hostnames, AE titles, and paths, then replace unchecked writes. |
| 4 | Rendering maintenance | 2D and 3D views still use `NSOpenGLContext`, `CGLContextObj`, and immediate-mode GL in `Horos/Sources/MPRDCMView.m`, `Horos/Sources/LoupeView.m`, and related files. | Profile the main viewer paths on current macOS and plan a staged renderer migration, with image comparison tests for measurements and overlays. |
| 5 | Repeatable build and test coverage | The Xcode project has many script phases without declared outputs; the repository has a static compatibility check and small DICOM fixtures. `make viewer-smoke-test` now exercises import and 2D viewer reopen with a temporary database. | Run the smoke suite on a logged-in macOS desktop, add pixel-level and 3D assertions, and add a clean-build job for supported Xcode versions. Keep generated artifacts out of Git. |
| 6 | Architecture scope | `Config.xcconfig` selects `arm64` only. | Decide whether Intel support is required, then build and run an x86_64 test matrix before claiming it. |
| 7 | Linked 2D review workflow | [Upstream draft PR #868](https://github.com/horosproject/horos/pull/868) proposes patient-space crosshair synchronization across compatible 2D viewers. | Review the mapping for oblique, filtered, and reordered series, then test it with multi-series DICOM fixtures before integrating the feature. |
| 8 | Remaining interface deprecations | Xcode 27.2 reports a textured appearance in `Horos/Resources/ja-JP.lproj/3DPosition.xib` and a deprecated `WebView` in `Horos/Resources/en.lproj/iChatHelper.xib`. | Check whether either screen is reachable in current workflows and replace deprecated controls with a visual regression check. |

The immediate release gate is a successful arm64 Release build on Xcode 27.2 plus runtime testing on macOS 27.2.1. A successful compile alone does not establish viewer or DICOM behavior.

## Verification on 2026-12-01

- An arm64 Release build completed successfully on macOS 27.2.1 with Xcode 27.2 and CMake 4.5.1 using the command in `README.md`.
- The resulting Horos 4.0.2 executable reports macOS SDK 27.2 and minimum macOS 12.0 in `LC_BUILD_VERSION`.
- `make macos-27-compatibility-check`, `plutil -lint Horos.xcodeproj/project.pbxproj`, and `git diff --check` passed.
- Runtime viewer and DICOM networking behavior on 27.2.1 still needs the fixture-based validation described above.

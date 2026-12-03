# Horos build instructions

## Prerequisites

- macOS and Xcode with the macOS SDK. The current project configuration builds for Apple Silicon (`arm64`) and targets macOS 14 or later.
- `cmake`, `pkg-config`, and `git-lfs` on `PATH` (for example, install them with Homebrew).
- Enough free space and time for the native dependencies; a clean build can take 5–30 minutes or longer.

## Get the source

```sh
git clone --branch macos-27.2.1 https://github.com/osamfrimpong/horos-plus.git
cd horos-plus
git submodule update --init --depth 1
```

The build checks that the pinned top-level submodules are present. It does not download or change Git submodules during an Xcode build. The dependencies' nested testing-data submodules are not needed to build Horos.

## Build

Open `Horos.xcodeproj` in Xcode and build the `Horos` scheme, or use the command line:

```sh
xcodebuild -project Horos.xcodeproj -scheme Horos -configuration Release \
  -derivedDataPath "$PWD/build" CODE_SIGNING_ALLOWED=NO \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES
```

For a Debug build, run `make`. To prepare the bundled archives separately, build the `Unzip Binaries` target.

Run `make dicom-buffer-test` to check DICOM peer-address and C-MOVE path length
boundaries without starting the app.
Run `make roi-archive-test` to check ROI archive decoding and invalid input
handling without starting the app.

## Viewer smoke test

On a logged-in macOS desktop, build the Release app, quit any running Horos
instance, and run:

```sh
make viewer-smoke-test
```

This tests the bundled DICOM file. To exercise all seven pinned test files,
download them and run the extended check:

```sh
./test-data/dicom-samples/download.sh
make viewer-smoke-test-all
```

The runner verifies fixture checksums in the extended check. Each fixture gets
its own temporary Horos database, since some fixtures share DICOM instance
identifiers. It imports the file through Horos scripting, opens a 2D viewer,
closes it, and opens it again. The test refuses to run while another Horos
process is active. It needs permission for the terminal to send Apple Events
to Horos; if a run fails, it prints the path to its temporary database and log.
This checks viewer startup and lifecycle, not image pixel accuracy or 3D views.

Set `HOROS_APP=/path/to/Horos.app` to test a different build, or pass one or
more DICOM paths to `./test-data/viewer-smoke-test.sh` to test other fixtures.

## Manual 3D viewer check

On a logged-in desktop, quit Horos and run:

```sh
./test-data/volume-viewer-test.sh
```

The runner generates a synthetic 30-slice CT volume in a temporary directory,
launches Horos with a separate temporary database, imports the slices one file
at a time, and checks for exactly 30 images in one series and one study. Once
it prints that the import succeeded, open MPR, Volume Rendering, and Endoscopy
from the synthetic series. Check that each view renders and closes without a
crash, then press Return in the terminal to close the test app and remove its
database. If the runner fails, it keeps the temporary database and log and
prints their location. The check requires Apple Events access from the terminal
to Horos; 3D rendering still requires a person to inspect the windows.

Pass only individual DICOM files to Horos scripting. Passing the generated
folder to `SelectImageFile` can cause Horos to scan a wider directory.

For more about the project, visit [horosproject.org](https://horosproject.org/get-involved/).

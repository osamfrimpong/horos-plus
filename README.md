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
Run `make pixel-accuracy-test` to generate matched synthetic CT/PET volumes and
compare all 60 independently decoded DCMTK pixel buffers against their known
hashes. With the pinned DICOM samples downloaded, it also checks that MR RLE
and lossless JPEG 2000 decode to the same pixels as uncompressed MR. It verifies
the synthetic PET metadata and 2.25 SUVbw reference. Use Horos's 2D pointer
readout to check the in-app rescale and SUV paths.

On a logged-in desktop with Horos closed, run `make dicom-loopback-test` to
exercise C-ECHO, C-STORE, C-FIND, and C-MOVE against an isolated Horos listener and
database. The test builds the `storescu`, `findscu`, and `movescu` targets from the bundled
DCMTK source if needed, uses a temporary port, and checks both the imported
image and the study returned by the query. C-MOVE returns the same instance to
a temporary local receiver.

Run `make dicom-tls-loopback-test` to check the bundled DCMTK client tools
against a temporary local TLS PACS stand-in. It verifies an authenticated
C-ECHO, encrypted C-STORE, and rejection of untrusted and plaintext clients.
Run `make horos-tls-listener-test` to exercise Horos's own TLS listener with
temporary PEM files and an isolated database. This checks authenticated
C-ECHO, encrypted C-STORE, rejection of untrusted and plaintext clients, and
TLS 1.2 or newer negotiation. It does not change Keychain identities or prove
interoperability with an external PACS.

Horos's TLS listener still uses its Keychain identity by default. For a
process-specific PEM setup, provide both `TLSStoreSCPPrivateKeyFile` and
`TLSStoreSCPCertificateFile`; when peer verification is enabled, an optional
`TLSStoreSCPTrustedCertificateFile` adds a trusted PEM certificate. Keep the
private key in a user-only directory with mode `0600`.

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

Pass `--with-pet` to `volume-viewer-test.sh` to include a spatially aligned PT
series. The runner checks for 30 CT and 30 PT images in one study. For a middle
CT slice, Horos's pointer readout should show about `776` inside the bright
disk and `-1024` outside it (stored values 1800 and 0, rescale intercept
`-1024`). This fixture also supports checking ROI persistence, Curved MPR,
and PET/CT fusion manually. Its middle-slice hotspot has a 2.25 SUVbw reference
from 4500 Bq/mL, 70 kg patient weight, and 140 MBq injected dose. Use **Convert
from/to SUV** with those values and check the pointer readout at the hotspot.
This single synthetic check does not establish clinical SUV accuracy.

With `--with-pet`, use this manual checklist before pressing Return:

1. Open a middle CT slice. Hover over the bright disk and background; check
   values of about `776` and `-1024` in the 2D viewer readout.
2. Draw a rectangle ROI on that CT slice, close its 2D viewer, and reopen the
   series. Check that the ROI is still visible.
3. With CT active, choose **3D Viewer → 3D Curved-MPR**. Draw a path, switch
   Straightened/Stretched and Standard/High-Res, then close and reopen it.
4. Open both CT and PT as 2D viewers. Choose **Fuse/De-Fuse PET/SPECT - CT**,
   then **3D Viewer → 2D Orthogonal MPR**. Check that the fused views render
   and close without a crash.
5. In the PT viewer, choose **Convert from/to SUV**, enter 70 kg and 140 MBq,
   and check that the bright hotspot on a middle slice reads about 2.25 SUV.

To test Horos as a DICOM sender against a local receiver, run
`./test-data/volume-viewer-test.sh --pacs-standin` with Horos closed. Select
a synthetic image or the Synthetic Horos study row in the isolated database,
and send to the process-only `PACS_TEST` node. Then press Return in the
terminal. The runner checks that each received SOP Instance UID belongs to
the synthetic series and that its decoded pixels match the source. This is
a local stand-in check, not an external PACS interoperability claim.

Use `--pacs-tls-standin` for the same send check with a TLS-only local receiver.
The process-only destination trusts the receiver's temporary certificate and
uses Horos's TLS C-STORE client. The runner verifies the received instance UIDs
and pixels after the send.

For more about the project, visit [horosproject.org](https://horosproject.org/get-involved/).

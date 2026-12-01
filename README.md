# Horos build instructions

## Prerequisites

- macOS and Xcode with the macOS SDK. The current project configuration builds for Apple Silicon (`arm64`) and targets macOS 12 or later.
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

For more about the project, visit [horosproject.org](https://horosproject.org/get-involved/).

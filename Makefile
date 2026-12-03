.PHONY: Horos clean macos-27-compatibility-check dicom-buffer-test roi-archive-test pixel-accuracy-test dicom-loopback-test dicom-tls-loopback-test horos-tls-listener-test viewer-smoke-test viewer-smoke-test-all

CONFIG ?= Debug
DERIVED_DATA ?= build

Horos:
	xcodebuild -project "Horos.xcodeproj" -scheme Horos -configuration "$(CONFIG)" -derivedDataPath "$(DERIVED_DATA)"

clean:
	@rm -rf ./build

macos-27-compatibility-check:
	@./test-data/macos-27-compatibility-check.sh

dicom-buffer-test:
	@./test-data/dicom-buffer-test.sh

roi-archive-test:
	@./test-data/roi-archive-test.sh

pixel-accuracy-test:
	@python3 ./test-data/pixel-accuracy-test.py

dicom-loopback-test:
	@./test-data/dicom-loopback-test.sh

dicom-tls-loopback-test:
	@./test-data/dicom-tls-loopback-test.sh

horos-tls-listener-test:
	@./test-data/horos-tls-listener-test.sh

viewer-smoke-test:
	@./test-data/viewer-smoke-test.sh

viewer-smoke-test-all:
	@./test-data/viewer-smoke-test.sh --all

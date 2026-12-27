PACKAGE = Packages/VisoKit
SWIFT_FILES = $(PACKAGE)/Package.swift $(PACKAGE)/Sources $(PACKAGE)/Tests Viso VisoTests VisoUITests

# Snapshots are compared on exactly this simulator, here and in CI.
SIMULATOR = platform=iOS Simulator,name=iPhone 17,OS=27.2
XCODEBUILD = xcodebuild \
	-project Viso.xcodeproj \
	-scheme Viso \
	-destination '$(SIMULATOR)' \
	-derivedDataPath .build/xcode \
	-onlyUsePackageVersionsFromResolvedFile \
	-skipMacroValidation \
	ARCHS=arm64 \
	CODE_SIGNING_ALLOWED=NO

.PHONY: build format lint test-package test-app record-snapshots

build:
	$(XCODEBUILD) build-for-testing

format:
	swift format --in-place --recursive $(SWIFT_FILES)

lint:
	swift format lint --strict --recursive $(SWIFT_FILES)

test-package:
	swift test --package-path $(PACKAGE)

test-app: build
	$(XCODEBUILD) test-without-building

# Overwrites the reference images. Look at every changed one before committing it.
record-snapshots: build
	TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all $(XCODEBUILD) test-without-building -only-testing:VisoTests || true

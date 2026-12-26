PACKAGE = Packages/VisoKit
SWIFT_FILES = $(PACKAGE)/Package.swift $(PACKAGE)/Sources $(PACKAGE)/Tests

.PHONY: build format lint test-package

build:
	xcodebuild build \
		-project Viso.xcodeproj \
		-scheme Viso \
		-destination 'generic/platform=iOS Simulator' \
		-onlyUsePackageVersionsFromResolvedFile \
		-skipMacroValidation \
		ARCHS=arm64 \
		CODE_SIGNING_ALLOWED=NO

format:
	swift format --in-place --recursive $(SWIFT_FILES)

lint:
	swift format lint --strict --recursive $(SWIFT_FILES)

test-package:
	swift test --package-path $(PACKAGE)

SHELL := /bin/bash

PROJECT := CommandKana/CommandKana.xcodeproj
SCHEME := CommandKana
DESTINATION := platform=macOS
DERIVED_DATA_PATH := .build/DerivedData
DEBUG_APP := $(DERIVED_DATA_PATH)/Build/Products/Debug/$(SCHEME).app

.PHONY: help debug release build test run clean open-xcode

help:
	@printf "Usage: make <target>\n\n"
	@printf "Targets:\n"
	@printf "  debug       Build the Debug app\n"
	@printf "  release     Build the Release app\n"
	@printf "  build       Alias for debug\n"
	@printf "  test        Run the test suite\n"
	@printf "  run         Build and launch the Debug app\n"
	@printf "  clean       Remove build artifacts\n"
	@printf "  open-xcode  Open the Xcode project\n"

debug:
	xcodebuild \
		-project "$(PROJECT)" \
		-scheme "$(SCHEME)" \
		-configuration Debug \
		-destination "$(DESTINATION)" \
		-derivedDataPath "$(DERIVED_DATA_PATH)" \
		build

release:
	xcodebuild \
		-project "$(PROJECT)" \
		-scheme "$(SCHEME)" \
		-configuration Release \
		-destination "$(DESTINATION)" \
		-derivedDataPath "$(DERIVED_DATA_PATH)" \
		build

build: debug

test:
	xcodebuild \
		-project "$(PROJECT)" \
		-scheme "$(SCHEME)" \
		-configuration Debug \
		-destination "$(DESTINATION)" \
		-derivedDataPath "$(DERIVED_DATA_PATH)" \
		test

run: debug
	open "$(DEBUG_APP)"

clean:
	xcodebuild \
		-project "$(PROJECT)" \
		-scheme "$(SCHEME)" \
		-derivedDataPath "$(DERIVED_DATA_PATH)" \
		clean
	rm -rf .build

open-xcode:
	open "$(PROJECT)"

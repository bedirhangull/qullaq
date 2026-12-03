# Qullaq developer shortcuts. `make help` lists them.
SHELL := /bin/bash

BUNDLE_ID   := com.qullaq.app
DERIVED     := build/DerivedData
APP_DEBUG   := $(DERIVED)/Build/Products/Debug/Qullaq.app
XCODEBUILD  := xcodebuild -project Qullaq.xcodeproj -scheme Qullaq -destination 'platform=macOS' \
               -derivedDataPath $(DERIVED) -clonedSourcePackagesDirPath build/SourcePackages \
               -skipPackagePluginValidation -skipMacroValidation
PRETTY      := $(shell command -v xcbeautify >/dev/null 2>&1 && echo "| xcbeautify --quieter" || echo "")

.PHONY: help project build run stop test release dmg clean icon reset-permissions logs open

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[35m%-18s\033[0m %s\n", $$1, $$2}'

project: ## Generate Qullaq.xcodeproj from project.yml (XcodeGen)
	@command -v xcodegen >/dev/null || brew install xcodegen
	xcodegen generate

open: project ## Generate and open the project in Xcode
	open Qullaq.xcodeproj

build: project ## Debug build into build/DerivedData
	set -o pipefail; $(XCODEBUILD) -configuration Debug build $(PRETTY)

run: build stop ## Build Debug and launch the notch app
	open "$(APP_DEBUG)"

stop: ## Quit a running Qullaq
	-@pkill -x Qullaq 2>/dev/null || true

test: ## Build and run unit tests (same as CI)
	scripts/ci-build.sh test

release: ## Release build + verified DMG, zip and SHA256SUMS in build/dist (ad-hoc unless SIGN_IDENTITY is set)
	scripts/ci-build.sh release

dmg: ## Re-package build/dist/Qullaq.app into the DMG and verify it (after `make release`)
	scripts/ci-build.sh dmg

clean: ## Remove build output
	rm -rf build
	-xcodebuild -project Qullaq.xcodeproj -scheme Qullaq clean >/dev/null 2>&1 || true

icon: ## Redraw the pixel-art app icon into Assets.xcassets
	scripts/make-icon.sh

reset-permissions: ## Forget mic / system audio / calendar grants (re-prompts on next launch)
	-tccutil reset Microphone $(BUNDLE_ID)
	-tccutil reset AudioCapture $(BUNDLE_ID)
	-tccutil reset Calendar $(BUNDLE_ID)

logs: ## Stream Qullaq's unified logs
	log stream --style compact --level debug --predicate 'subsystem == "$(BUNDLE_ID)"'

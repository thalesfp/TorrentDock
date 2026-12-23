DERIVED := DerivedData
APP := $(DERIVED)/Build/Products/Debug/TorrentDock.app
RELEASE_APP := $(DERIVED)/Build/Products/Release/TorrentDock.app
DMG := $(DERIVED)/TorrentDock.dmg
INSTALL_DIR := /Applications
VERSION ?= 0.0.0
BUILD ?= 1
SIGN_IDENTITY ?= -
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
XCODEBUILD := xcodebuild -workspace TorrentDock.xcworkspace -scheme TorrentDock -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED) -quiet

.DEFAULT_GOAL := help
.PHONY: help setup generate build run test release dmg install clean

help: ## Show the available commands
	@awk 'BEGIN {FS = ":.*## "; printf "Usage: make <command>\n\nCommands:\n"} /^[a-z-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install the build dependencies with Homebrew and mise
	brew bundle install --no-upgrade
	mise install tuist

generate: ## Generate the Xcode project with Tuist
	mise exec -- tuist generate --no-open

build: generate ## Build the Debug app
	$(XCODEBUILD) -configuration Debug build

run: build ## Build and launch the Debug app
	-osascript -e 'quit app "TorrentDock"'
	open $(APP)

test: ## Run the Core unit tests
	cd Core && swift test

release: generate ## Build the Release app with its libraries inside
	$(XCODEBUILD) -configuration Release MARKETING_VERSION=$(VERSION) CURRENT_PROJECT_VERSION=$(BUILD) build
	scripts/bundle-libraries.sh $(RELEASE_APP) "$(SIGN_IDENTITY)"

dmg: release ## Build a disk image of the Release app
	scripts/make-dmg.sh $(RELEASE_APP) $(DMG)

install: release ## Build the Release app and install it in /Applications
	-osascript -e 'quit app "TorrentDock"'
	rm -rf $(INSTALL_DIR)/TorrentDock.app
	ditto $(RELEASE_APP) $(INSTALL_DIR)/TorrentDock.app
	$(LSREGISTER) -f $(INSTALL_DIR)/TorrentDock.app
	@echo "Installed $(INSTALL_DIR)/TorrentDock.app"

clean: ## Remove build output and the generated project
	rm -rf $(DERIVED) Derived TorrentDock.xcodeproj TorrentDock.xcworkspace Core/.build

DERIVED := DerivedData
APP := $(DERIVED)/Build/Products/Debug/TorrentDock.app
RELEASE_APP := $(DERIVED)/Build/Products/Release/TorrentDock.app
INSTALL_DIR := /Applications
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
XCODEBUILD := xcodebuild -workspace TorrentDock.xcworkspace -scheme TorrentDock -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED) -quiet

.DEFAULT_GOAL := help
.PHONY: help generate build run test install clean

help: ## Show the available commands
	@awk 'BEGIN {FS = ":.*## "; printf "Usage: make <command>\n\nCommands:\n"} /^[a-z-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

generate: ## Generate the Xcode project with Tuist
	tuist generate --no-open

build: generate ## Build the Debug app
	$(XCODEBUILD) -configuration Debug build

run: build ## Build and launch the Debug app
	-osascript -e 'quit app "TorrentDock"'
	open $(APP)

test: ## Run the Core unit tests
	cd Core && swift test

install: generate ## Build the Release app and install it in /Applications
	$(XCODEBUILD) -configuration Release build
	-osascript -e 'quit app "TorrentDock"'
	rm -rf $(INSTALL_DIR)/TorrentDock.app
	ditto $(RELEASE_APP) $(INSTALL_DIR)/TorrentDock.app
	$(LSREGISTER) -f $(INSTALL_DIR)/TorrentDock.app
	@echo "Installed $(INSTALL_DIR)/TorrentDock.app"

clean: ## Remove build output and the generated project
	rm -rf $(DERIVED) TorrentDock.xcodeproj TorrentDock.xcworkspace Core/.build

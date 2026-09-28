DERIVED := DerivedData
APP := $(DERIVED)/Build/Products/Debug/TorrentDock.app

.PHONY: generate build run test clean

generate:
	tuist generate --no-open

build: generate
	xcodebuild -workspace TorrentDock.xcworkspace -scheme TorrentDock -destination 'platform=macOS,arch=arm64' -configuration Debug -derivedDataPath $(DERIVED) -quiet build

run: build
	-osascript -e 'quit app "TorrentDock"'
	open $(APP)

test:
	cd Core && swift test

clean:
	rm -rf $(DERIVED) TorrentDock.xcodeproj TorrentDock.xcworkspace Core/.build

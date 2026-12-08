.PHONY: build run check

build:
	xcodegen generate
	xcodebuild -project Tide.xcodeproj -scheme Tide -configuration Release -derivedDataPath build build

run:
	@-pkill -x Tide
	open build/Build/Products/Release/Tide.app

check:
	mkdir -p build
	swiftc -swift-version 5 Sources/Session.swift Tests/SessionCheck.swift -o build/session-check
	build/session-check

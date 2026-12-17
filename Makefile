.PHONY: build run check

build:
	xcodegen generate
	@identity="$$(security find-identity -v -p codesigning | awk '/Apple Development:.*\(N6B77Y36J5\)/ { print $$2; exit }')"; \
	[ -n "$$identity" ] || { echo "Apple Development identity (N6B77Y36J5) is required."; exit 1; }; \
	xcodebuild -project Tide.xcodeproj -scheme Tide -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="$$identity" build

run:
	@pkill -x Tide || true
	open -n build/Build/Products/Release/Tide.app

check:
	mkdir -p build
	swiftc -swift-version 5 Sources/Session.swift Tests/SessionCheck.swift -o build/session-check
	build/session-check
	swiftc -swift-version 5 Sources/MusicBackends.swift Sources/Spotify.swift Tests/MediaCheck.swift -o build/media-check
	build/media-check

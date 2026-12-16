#!/usr/bin/env bash
set +x
set -euo pipefail

tag=${1:-}
if [[ ! "$tag" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ || $# -ne 2 ]]; then
    echo "Usage: Scripts/release.sh vX.Y.Z OUTPUT_DIR" >&2
    exit 1
fi
version=${tag#v}
mkdir -p "$2"
output=$(cd "$2" && pwd)
signing_key=${SPARKLE_PRIVATE_KEY:?Set SPARKLE_PRIVATE_KEY to the Sparkle signing seed}
unset SPARKLE_PRIVATE_KEY

root=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/source" "$scratch/sparkle" "$scratch/disk" "$scratch/artifacts"

# Generate the project in scratch to avoid touching the local Xcode project and its Info.plist.
cp "$root/project.yml" "$scratch/source/"
ditto "$root/Sources" "$scratch/source/Sources"
ditto "$root/Vendor" "$scratch/source/Vendor"
cd "$scratch/source"
xcodegen generate
public_key=$(/usr/libexec/PlistBuddy -c 'Print SUPublicEDKey' Info.plist)
if ! printf '%s\n' "$signing_key" | swift -e '
    import CryptoKit
    import Foundation
    guard let input = readLine(), let seed = Data(base64Encoded: input),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed),
          key.publicKey.rawRepresentation.base64EncodedString() == CommandLine.arguments[1]
    else { exit(1) }
' "$public_key"; then
    echo "SPARKLE_PRIVATE_KEY must match SUPublicEDKey in project.yml." >&2
    exit 1
fi

# Sparkle verifies the EdDSA archive signature, then checks the bundle's ad-hoc signature.
xcodebuild -project Tide.xcodeproj -scheme Tide -configuration Release \
    -derivedDataPath "$scratch/derived" -quiet \
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$version" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build

app="$scratch/derived/Build/Products/Release/Tide.app"
codesign --verify --deep --strict "$app"

ditto "$app" "$scratch/disk/Tide.app"
ln -s /Applications "$scratch/disk/Applications"
cd "$scratch/artifacts"
hdiutil create -quiet -volname Tide -fs HFS+ -srcfolder "$scratch/disk" -format UDZO Tide.dmg
ditto -c -k --keepParent "$app" Tide.zip

# Match the tools to the Sparkle package pinned in project.yml.
sparkle_version=2.10.1
sparkle_archive="$scratch/Sparkle-$sparkle_version.tar.xz"
curl -fsSL --retry 3 -o "$sparkle_archive" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
printf '%s  %s\n' '1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27' "$sparkle_archive" | shasum -a 256 -c
tar -xf "$sparkle_archive" -C "$scratch/sparkle"
sign_update="$scratch/sparkle/bin/sign_update"
signature=$(printf '%s\n' "$signing_key" | "$sign_update" --ed-key-file - -p Tide.zip)
length=$(stat -f '%z' Tide.zip)

cat > appcast.xml <<APPCAST
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Tide Updates</title>
    <link>https://github.com/GithubAnant/tide/releases/latest/download/appcast.xml</link>
    <description>Updates for Tide</description>
    <item>
      <title>Tide $version</title>
      <sparkle:version>$version</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/GithubAnant/tide/releases/download/$tag/Tide.zip"
                 sparkle:edSignature="$signature"
                 length="$length"
                 type="application/octet-stream" />
    </item>
  </channel>
</rss>
APPCAST
printf '%s\n' "$signing_key" | "$sign_update" --ed-key-file - appcast.xml

cp Tide.dmg Tide.zip appcast.xml "$output/"
printf 'Release artifacts in %s\n' "$output"

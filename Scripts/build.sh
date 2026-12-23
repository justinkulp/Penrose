#!/bin/bash
# Default development build stays offline. release.sh stages a separate universal app.
set -euo pipefail
cd "$(dirname "$0")/.."

app=Penrose.app
architectures=("$(uname -m)")
sparkle=
if [[ $# -gt 0 ]]; then
    if [[ $1 != --universal || ( $# != 2 && $# != 5 ) || -e $2 ]]; then
        echo "Use bash Scripts/build.sh or see Scripts/release.sh for packaging." >&2
        exit 2
    fi
    app=$2
    architectures=(arm64 x86_64)
    sparkle=${3:-}
fi

out="$app/Contents"
plist="$out/Info.plist"
mkdir -p "$out/MacOS" "$out/Resources"
install -m 644 Resources/{Penrose.icns,Cheer.png,ReleaseNotes.txt} "$out/Resources/"
install -m 644 Resources/Info.plist "$plist"

args=(-c release --product Penrose)
if [[ -n $sparkle ]]; then
    frameworks="$sparkle/Sparkle.xcframework/macos-arm64_x86_64"
    args+=(--scratch-path .build/updates -Xswiftc -DPENROSE_SPARKLE
        -Xswiftc -F -Xswiftc "$frameworks" -Xlinker -F -Xlinker "$frameworks"
        -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
    mkdir -p "$out/Frameworks"
    ditto "$frameworks/Sparkle.framework" "$out/Frameworks/Sparkle.framework"
    install -m 644 "$sparkle/LICENSE" "$out/Resources/Sparkle-LICENSE.txt"
    plutil -insert SUPublicEDKey -string "$4" "$plist"
    plutil -insert SUFeedURL -string "$5" "$plist"
    for key in SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
        plutil -insert "$key" -bool YES "$plist"
    done
    for key in SUEnableAutomaticChecks SUAutomaticallyUpdate SUAllowsPackageUpdates; do
        plutil -insert "$key" -bool NO "$plist"
    done
    plutil -insert SUSignedFeedFailureExpirationInterval -integer 0 "$plist"
fi

# Separate builds work with Command Line Tools alone, without xcodebuild.
slices=()
for arch in "${architectures[@]}"; do
    swift build "${args[@]}" --arch "$arch"
    dir=$(swift build "${args[@]}" --arch "$arch" --show-bin-path)
    slices+=("$dir/Penrose")
done
binary="$out/MacOS/Penrose"
if [[ ${#slices[@]} == 1 ]]; then
    install -m 755 "${slices[0]}" "$binary"
else
    lipo -create "${slices[@]}" -output "$binary"
    # Remove SwiftPM's local object-file paths before the final ad-hoc signature.
    /usr/bin/strip -S "$binary"
    chmod 755 "$binary"
    if LC_ALL=C grep -aqF "$PWD/" "$binary"; then
        echo "Found a local build path in the app executable." >&2
        exit 1
    fi
fi
plutil -lint "$plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Ready: $app"

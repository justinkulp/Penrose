#!/bin/bash
# Build locally. No push, release upload, or Pages deployment.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "$*" >&2; exit 1; }
read_plist() { plutil -extract "$2" raw -o - "$1"; }

mode=${1:-}
config=Resources/Updates.plist
identifier=$(read_plist Resources/Info.plist CFBundleIdentifier)
valid_repo() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_][A-Za-z0-9._-]*$ ]]; }
case "$mode" in
    --configure)
        [[ $# == 2 ]] && valid_repo "$2" ||
            fail "Expected --configure OWNER/REPOSITORY"
        [[ ! -e $config ]] || fail "$config already exists. Keep the same repository and signing key."
        ;;
    --package)
        bash Scripts/check-privacy.sh
        [[ -f $config ]] || fail "Set up GitHub and a release key first. See RELEASING.md."
        repository=$(read_plist "$config" repository)
        valid_repo "$repository" || fail "Expected OWNER/REPOSITORY in $config."
        ;;
    --rehearse|--manual) ;;
    *) fail "Choose --manual, --rehearse, --configure OWNER/REPOSITORY, or --package." ;;
esac
mkdir -p .build
if [[ $mode != --manual ]]; then
    source Scripts/sparkle.sh
    tools="$sparkle/bin"
fi
if [[ $mode == --configure ]]; then
    "$tools/generate_keys" --account "$identifier"
    public=$("$tools/generate_keys" --account "$identifier" -p)
    plutil -create xml1 "$config"
    plutil -insert repository -string "$2" "$config"
    plutil -insert publicKey -string "$public" "$config"
    echo "Review and commit $config. Back up your signing key securely."
    exit 0
fi

version=$(read_plist Resources/Info.plist CFBundleShortVersionString)
build=$(read_plist Resources/Info.plist CFBundleVersion)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[1-9][0-9]*$ ]] || fail "Invalid version or build."
[[ $(head -n 1 Resources/ReleaseNotes.txt) == "Penrose $version" ]] || fail "Update Resources/ReleaseNotes.txt."
work=$(mktemp -d "$PWD/.build/${mode#--}-$version.XXXXXX")
app="$work/Penrose.app"
name="Penrose-$version"
if [[ $mode == --manual ]]; then
    name="$name-manual"
    bash Scripts/build.sh --universal "$app"
else
    if [[ $mode == --rehearse ]]; then
        # An ephemeral seed goes only through stdin, never into a file, argv or Keychain.
        set +x
        pair=$(swift -e 'import Foundation
            import CryptoKit
            let key = Curve25519.Signing.PrivateKey()
            print(key.publicKey.rawRepresentation.base64EncodedString(), key.rawRepresentation.base64EncodedString())')
        public=${pair%% *}
        feed=https://example.invalid/Penrose/appcast.xml
        repository=example/Penrose
        name="$name-rehearsal"
    else
        public=$(read_plist "$config" publicKey)
        [[ $public == "$("$tools/generate_keys" --account "$identifier" -p)" ]] || fail "Wrong signing key."
        owner=$(echo "${repository%/*}" | tr '[:upper:]' '[:lower:]')
        feed="https://$owner.github.io/${repository#*/}/appcast.xml"
    fi
    bash Scripts/build.sh --universal "$app" "$sparkle" "$public" "$feed"
fi

mkdir "$work/assets"
assets="$work/assets"
zip="$assets/$name.zip"
ditto -c -k --keepParent --norsrc "$app" "$zip"
(cd "$assets" && shasum -a 256 "$name.zip" > "$name.zip.sha256")
ditto -x -k "$zip" "$work/test"
copy="$work/test/Penrose.app"
codesign --verify --deep --strict "$copy"
lipo "$copy/Contents/MacOS/Penrose" -verify_arch arm64 x86_64
if [[ $mode == --manual ]]; then
    mkdir -p dist
    cp "$zip" "$zip.sha256" dist/
    echo "Universal build without automatic updates: $PWD/dist/$name.zip"
    exit 0
fi

lipo "$copy/Contents/Frameworks/Sparkle.framework/Sparkle" -verify_arch arm64 x86_64
otool -L "$copy/Contents/MacOS/Penrose" | grep -F '@rpath/Sparkle.framework/' >/dev/null
[[ $(read_plist "$copy/Contents/Info.plist" SUPublicEDKey) == "$public" ]] || fail "Wrong public key."
[[ $(read_plist "$copy/Contents/Info.plist" SUFeedURL) == "$feed" ]] || fail "Wrong feed URL."

# One complete, current ZIP per feed. Earlier versions remain on GitHub Releases.
signed_tool() {
    local tool=$1
    shift
    if [[ $mode == --rehearse ]]; then
        printf '%s\n' "${pair#* }" | "$tools/$tool" --ed-key-file - "$@"
    else
        "$tools/$tool" --account "$identifier" "$@"
    fi
}

prefix="https://github.com/$repository/releases/download/v$version/"
cp Resources/ReleaseNotes.txt "$assets/$name.txt"
signed_tool generate_appcast --download-url-prefix "$prefix" --maximum-deltas 0 \
    --embed-release-notes "$assets"
xml="$assets/appcast.xml"
swift Scripts/VerifyUpdate.swift "$public" "$xml" "$zip"
value() { xmllint --nonet --xpath "string($1)" "$xml"; }
[[ $(value '/rss/channel/*[local-name()="bundleIdentifier"]') == "$identifier" ]] || fail "Wrong app identifier."
[[ $(value '//item/*[local-name()="version"]') == "$build" ]] || fail "Wrong build."
[[ $(value '//item/enclosure/@url') == "$prefix$name.zip" ]] || fail "Wrong download URL."
signature=$(value '//item/enclosure/@*[local-name()="edSignature"]')
if [[ $mode == --rehearse ]]; then
    # Cross-check against Sparkle with the throwaway test key only.
    signed_tool sign_update --verify "$xml"
    signed_tool sign_update --verify "$zip" "$signature"
    cp "$zip" "$work/changed.zip"
    sed 's|github.com/|example.co/|g' "$xml" > "$work/changed.xml"
    printf '!' >> "$work/changed.zip"
    if signed_tool sign_update --verify "$work/changed.zip" "$signature" >"$work/zip.log" 2>&1; then
        fail "Accepted changed archive."
    fi
    if signed_tool sign_update --verify "$work/changed.xml" >"$work/feed.log" 2>&1; then
        fail "Accepted changed feed."
    fi
    if swift Scripts/VerifyUpdate.swift "$public" "$xml" "$work/changed.zip" ||
        swift Scripts/VerifyUpdate.swift "$public" "$work/changed.xml" "$zip"; then
        fail "Public-key verification accepted a modified file."
    fi
    echo "Rehearsal passed. Both modified copies were rejected. Do not distribute these files."
else
    mkdir "$work/pages"
    touch "$work/pages/.nojekyll"
    echo 'appcast.xml -text' > "$work/pages/.gitattributes"
    mv "$xml" "$work/pages/"
    echo "Verified v$version ($build) for $repository. Upload the release before updating $feed."
    echo "Files ready in $work"
fi

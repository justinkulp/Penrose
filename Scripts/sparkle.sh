#!/bin/bash
# Sourced by release.sh. Match the SHA-256 in Sparkle's tagged Package.swift.
version=2.11.1
checksum=a2117a9371eae8058cee212525e16c0613b553ab068e66e70642e3b0a3ef9628
sparkle="$PWD/.build/sparkle-$version"
mkdir -p "$sparkle"
archive="$sparkle/Sparkle.zip"
if [[ ! -f $archive ]]; then
    curl --proto '=https' --proto-redir '=https' --fail --location --retry 2 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-for-Swift-Package-Manager.zip" \
        -o "$archive.part"
    mv "$archive.part" "$archive"
fi
echo "$checksum  Sparkle.zip" | (cd "$sparkle" && shasum -a 256 -c -)
ditto -x -k "$archive" "$sparkle"

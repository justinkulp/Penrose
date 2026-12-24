#!/bin/bash
# Review the Git index without printing matching text or private file names.
set -euo pipefail
cd "$(dirname "$0")/.."

git ls-files -z | perl -0ne '
    chomp;
    die "Private file type in Git. Review staged files.\n"
        if m{(?:^|/)(?:Boards/|\.env(?:\.|$)|\.DS_Store$)|\.(?:p12|pem|key|pfx|mobileprovision)$}i;
'
pattern='/(Users|home)/[[:alnum:]_.-]+/|-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----|github_pat_[[:alnum:]_]{30,}|gh[pousr]_[[:alnum:]]{30,}'
if git grep --cached -I -q -E -e "$pattern" --; then
    echo "Possible personal path or credential in Git. Review staged text." >&2
    exit 1
else
    status=$?
    [[ $status == 1 ]] || exit "$status"
fi

# Only image data and standard color information belong in public captures.
git ls-files -z -- 'Docs/Images/*.png' | while IFS= read -r -d '' file; do
    git show ":$file" | perl -e '
        use strict;
        my $sig;
        read(STDIN, $sig, 8) == 8 && $sig eq "\x89PNG\r\n\x1a\n" or die "Invalid PNG\n";
        while (read(STDIN, my $header, 8) == 8) {
            my ($size, $type) = unpack("Na4", $header);
            die "Review screenshot metadata before publishing.\n"
                unless $type =~ /^(IHDR|PLTE|IDAT|IEND|sRGB|gAMA|cHRM|tRNS)$/;
            read(STDIN, my $chunk, $size+4) == $size+4 or die "Incomplete PNG\n";
            exit 0 if $type eq "IEND" && eof(STDIN);
        }
        die "Incomplete PNG\n";
    '
done
echo "Privacy checks passed for the Git index."

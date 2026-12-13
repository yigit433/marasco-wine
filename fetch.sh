#!/bin/bash
# Downloads every source into work/src and checks its digest.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p work/src
grep -v '^#' sources.txt | while read -r file algorithm digest url; do
    target=work/src/$file
    [ -f "$target" ] || { curl -fsSL --retry 5 --retry-all-errors -o "$target.part" "$url" && mv "$target.part" "$target"; }
    actual=$(shasum -a "${algorithm#sha}" "$target" | cut -d' ' -f1)
    [ "$actual" = "$digest" ] || { echo "digest mismatch: $file ($actual)" >&2; exit 1; }
    echo "ok $file"
done

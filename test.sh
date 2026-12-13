#!/bin/bash
# Runs out/wine in a temporary bottle. Needs a logged-in desktop and an internet connection.
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
wine=$root/out/wine/bin/wine
temp=$(mktemp -d)
export WINEPREFIX=$temp/bottle WINEDEBUG=-all WINEDLLOVERRIDES=winedbg.exe=d MVK_CONFIG_LOG_LEVEL=0
trap '"$wine"server -k || true; rm -rf "$temp"' EXIT
mkdir "$WINEPREFIX"; cp "$root/tests/net.cs" "$temp"; cd "$temp"

# run <seconds> <program> …: fails when the program does not finish in time
run() {
    local status=0
    perl -e 'alarm shift; exec @ARGV' "$1" "$wine" "${@:2}" >output.txt 2>&1 </dev/null || status=$?
    grep -v mvk-info output.txt || true
    [ $status = 0 ] || { echo "failed ($status): ${*:2}" >&2; exit 1; }
}

echo "== bottle"; run 300 wineboot -i; "$wine"server -w
echo "== command line"
run 60 'C:\windows\system32\cmd.exe' /c ver
run 60 'C:\windows\syswow64\cmd.exe' /c ver
for arch in x86 x64; do
    echo "== .NET $arch"
    run 120 'C:\windows\Microsoft.NET\Framework\v4.0.30319\csc.exe' /nologo /platform:$arch /out:net-$arch.exe \
        /r:System.Windows.Forms.dll /r:System.Drawing.dll net.cs
    for _ in 1 2 3 4 5; do run 120 net-$arch.exe; done
done
echo "all tests passed"

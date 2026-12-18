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
for arch in i686 x86_64; do
    echo "== folder changes and permissions $arch"
    "$root/work/tools/mingw/bin/$arch-w64-mingw32-clang" -O2 -o changes-$arch.exe "$root/tests/changes.c"
    run 120 changes-$arch.exe
    "$root/work/tools/mingw/bin/$arch-w64-mingw32-clang" -O2 -o permissions-$arch.exe "$root/tests/permissions.c"
    run 120 permissions-$arch.exe
done
# Each video is red for one second, then blue, with a tone.
for arch in i686 x86_64; do
    echo "== video $arch"
    "$root/work/tools/mingw/bin/$arch-w64-mingw32-clang" -O2 -o video-$arch.exe "$root/tests/video.c" \
        -lmfplat -lmfreadwrite -lmfuuid -lstrmiids -lole32 -lshell32 -luuid
    for file in h264.mp4 wmv2.wmv; do for api in mf ds; do run 120 video-$arch.exe $api "Z:$root/tests/$file"; done; done
done
# Direct3D 11 with DXMT, set up like Marasco does it: its DLLs are copied to the bottle.
# A virtual Mac, such as GitHub's, has only a paravirtual GPU; drawing there stopped the runner, so it is left out.
if [ "$(sysctl -n kern.hv_vmm_present 2>/dev/null)" = 1 ]; then
    echo "== Direct3D 11 skipped: virtual machine"
else
for arch in i686:x32:syswow64 x86_64:x64:system32; do
    IFS=: read -r compiler folder system <<< "$arch"; echo "== Direct3D 11 $compiler"
    cp "$root/out/wine/share/dxmt/$folder/"*.dll "$WINEPREFIX/drive_c/windows/$system/"
    "$root/work/tools/mingw/bin/$compiler-w64-mingw32-clang" -O2 -o d3d11-$compiler.exe "$root/tests/d3d11.c" \
        -ld3d11 -ldxgi -ld3dcompiler_47 -ldxguid -luuid
    WINEDLLOVERRIDES="$WINEDLLOVERRIDES;d3d11,d3d10core,dxgi=n" DXMT_LOG_PATH=none run 120 d3d11-$compiler.exe
done
fi
echo "all tests passed"

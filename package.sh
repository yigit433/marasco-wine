#!/bin/bash
# Installs the built Wine into out/wine, adds its libraries, Mono and Gecko, and makes the folder relocatable.
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
src=$root/work/src; deps=$root/work/deps; out=$root/out/wine
export PATH=$root/work/tools/bin:/usr/bin:/bin:/usr/sbin:/sbin:$root/work/tools/mingw/bin
rm -rf "$out"
make -C "$root/work/build/wine-build" install-lib >"$root/work/log/wine-install.log" 2>&1

# Libraries that Wine opens by name, the GStreamer plugins and the program that lists them.
for name in libfreetype.6 libgnutls.30 libSDL2-2.0.0 libMoltenVK; do cp -L "$deps/lib/$name.dylib" "$out/lib/"; done
mkdir -p "$out/lib/gstreamer-1.0" "$out/libexec/gstreamer-1.0"
cp "$deps"/lib/gstreamer-1.0/*.dylib "$out/lib/gstreamer-1.0/"
cp "$deps/libexec/gstreamer-1.0/gst-plugin-scanner" "$out/libexec/gstreamer-1.0/"

# relocate <file> <path to lib>: copies the libraries from work/deps that the file needs and refers to them relatively
relocate() {
    local file=$1 lib=$2 old name
    chmod u+w "$file"
    case $file in *.dylib) install_name_tool 2>/dev/null -id "@rpath/$(basename "$file")" "$file" ;; esac
    otool -l "$file" | awk -v deps="$deps/" '$1 == "path" && index($2, deps) == 1 { print $2 }' | while read -r old; do
        install_name_tool 2>/dev/null -delete_rpath "$old" "$file"
    done
    for old in $(otool -L "$file" | awk -v deps="$deps/" 'index($1, deps) == 1 { print $1 }'); do
        name=$(basename "$old")
        install_name_tool 2>/dev/null -change "$old" "@loader_path/$lib$name" "$file"
        [ -f "$out/lib/$name" ] || { cp -L "$old" "$out/lib/$name"; relocate "$out/lib/$name" ""; }
    done
}
for file in "$out"/lib/*.dylib; do relocate "$file" ""; done
for file in "$out"/lib/gstreamer-1.0/*.dylib; do relocate "$file" ../; done
for file in "$out"/lib/wine/x86_64-unix/*.so; do relocate "$file" ../../; done
relocate "$out/libexec/gstreamer-1.0/gst-plugin-scanner" ../../lib/
lipo "$out/lib/libMoltenVK.dylib" -thin x86_64 -output "$out/lib/libMoltenVK.dylib"

# DXMT: Direct3D 10 and 11 on Metal. winemetal belongs to Wine; the other DLLs are copied to a bottle that uses DXMT. Their
# "Wine builtin DLL" mark is removed because Wine would otherwise load its own file instead of the one in the bottle.
rm -rf "$root/work/build/dxmt"; mkdir -p "$root/work/build/dxmt"; tar -xf "$src/dxmt-v0.81.tar.gz" -C "$root/work/build/dxmt" --strip-components 1
rm -rf "$root/work/build/dxmt-license"; mkdir "$root/work/build/dxmt-license"
tar -xf "$src/dxmt-0.81-sources.tar.gz" -C "$root/work/build/dxmt-license" --strip-components 1 dxmt-0.81/LICENSE dxmt-0.81/COPYING.LIB
cp "$root/work/build/dxmt/x86_64-unix/winemetal.so" "$out/lib/wine/x86_64-unix/"
for arch in x64:x86_64 x32:i386; do
    from=$root/work/build/dxmt/${arch#*:}-windows; to=$out/share/dxmt/${arch%%:*}; mkdir -p "$to"
    cp "$from/winemetal.dll" "$out/lib/wine/${arch#*:}-windows/"
    for dll in d3d11 d3d10core dxgi; do
        cp "$from/$dll.dll" "$to/"; printf '%32s' | tr ' ' '\0' | dd of="$to/$dll.dll" bs=1 seek=64 conv=notrunc 2>/dev/null
    done
done

mkdir -p "$out/share/wine/mono" "$out/share/wine/gecko"
tar -xf "$src/wine-mono-11.3.0-x86.tar.xz" -C "$out/share/wine/mono"
for arch in x86 x86_64; do tar -xf "$src/wine-gecko-2.47.4-$arch.tar.xz" -C "$out/share/wine/gecko"; done

# Licence texts of everything in the package.
licenses=$out/share/licenses; mkdir -p "$licenses"; cp "$root/LICENSES.md" "$licenses/README.md"
for item in \
    wine:wine-11.23/{LICENSE,COPYING.LIB,AUTHORS} freetype:freetype-2.15.0/{LICENSE.TXT,docs/FTL.TXT} MoltenVK:MoltenVK/LICENSE \
    SDL2:SDL2-2.32.10/LICENSE.txt gmp:gmp-6.3.0/COPYING{v2,v3,.LESSERv3} nettle:nettle-4.0/COPYING{v2,v3,.LESSERv3} \
    gnutls:gnutls-3.8.14/COPYING{,.LESSERv2} libtasn1:libtasn1-4.21.0/COPYING{,.LESSERv2} \
    ffmpeg:ffmpeg-8.1.4/{LICENSE.md,COPYING.LGPLv2.1} glib:glib-2.86.5/COPYING libffi:libffi-3.8.3/LICENSE pcre2:pcre2-10.49/LICENCE.md \
    proxy-libintl:glib-2.86.5/subprojects/proxy-libintl/COPYING gstreamer:gstreamer-1.28.10/COPYING \
    gst-plugins-{base:gst-plugins-base,good:gst-plugins-good,bad:gst-plugins-bad,ugly:gst-plugins-ugly}-1.28.10/COPYING \
    gst-libav:gst-libav-1.28.10/COPYING dxmt:dxmt-license/{LICENSE,COPYING.LIB}; do
    mkdir -p "$licenses/${item%%:*}"; cp "$root/work/build/${item#*:}" "$licenses/${item%%:*}/"
done

find "$out/bin" "$out/lib" "$out/libexec" -type f \( -name '*.dylib' -o -name '*.so' -o -path '*/bin/*' -o -path '*/libexec/*' -o -name wine \) | while read -r file; do
    file -b "$file" | grep -q Mach-O || continue
    strip -x "$file" 2>/dev/null
    codesign --force --sign - "$file" 2>/dev/null
    # Nothing may point back to this build folder.
    ! otool -L -l "$file" | grep -vF "$file" | grep -F "$root" || { echo "build path left in $file" >&2; exit 1; }
done
echo "ready: $out ($(du -sh "$out" | cut -f1))"

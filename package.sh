#!/bin/bash
# Installs the built Wine into out/wine, adds its libraries, Mono and Gecko, and makes the folder relocatable.
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
src=$root/work/src; deps=$root/work/deps; out=$root/out/wine
export PATH=$root/work/tools/bin:/usr/bin:/bin:/usr/sbin:/sbin:$root/work/tools/mingw/bin
rm -rf "$out"
make -C "$root/work/build/wine-build" install-lib >"$root/work/log/wine-install.log" 2>&1

for name in libfreetype.6 libgmp.10 libnettle.9 libhogweed.7 libtasn1.6 libgnutls.30 libSDL2-2.0.0 libMoltenVK; do
    cp -L "$deps/lib/$name.dylib" "$out/lib/"
    library=$out/lib/$name.dylib
    chmod u+w "$library"
    install_name_tool 2>/dev/null -id "@rpath/$name.dylib" "$library"
    otool -L "$library" | awk -v deps="$deps/" 'index($1, deps) == 1 { print $1 }' | while read -r old; do
        install_name_tool 2>/dev/null -change "$old" "@loader_path/$(basename "$old")" "$library"
    done
done
lipo "$out/lib/libMoltenVK.dylib" -thin x86_64 -output "$out/lib/libMoltenVK.dylib"

mkdir -p "$out/share/wine/mono" "$out/share/wine/gecko"
tar -xf "$src/wine-mono-11.3.0-x86.tar.xz" -C "$out/share/wine/mono"
for arch in x86 x86_64; do tar -xf "$src/wine-gecko-2.47.4-$arch.tar.xz" -C "$out/share/wine/gecko"; done

# Licence texts of everything in the package.
licenses=$out/share/licenses; mkdir -p "$licenses"; cp "$root/LICENSES.md" "$licenses/README.md"
for item in \
    wine:wine-11.23/{LICENSE,COPYING.LIB,AUTHORS} freetype:freetype-2.15.0/{LICENSE.TXT,docs/FTL.TXT} MoltenVK:MoltenVK/LICENSE \
    SDL2:SDL2-2.32.10/LICENSE.txt gmp:gmp-6.3.0/COPYING{v2,v3,.LESSERv3} nettle:nettle-4.0/COPYING{v2,v3,.LESSERv3} \
    gnutls:gnutls-3.8.14/COPYING{,.LESSERv2} libtasn1:libtasn1-4.21.0/COPYING{,.LESSERv2}; do
    mkdir -p "$licenses/${item%%:*}"; cp "$root/work/build/${item#*:}" "$licenses/${item%%:*}/"
done

find "$out/bin" "$out/lib" -type f \( -name '*.dylib' -o -name '*.so' -o -path '*/bin/*' -o -name wine \) | while read -r file; do
    file -b "$file" | grep -q Mach-O || continue
    strip -x "$file" 2>/dev/null
    codesign --force --sign - "$file" 2>/dev/null
    # Nothing may point back to this build folder.
    ! otool -L -l "$file" | grep -vF "$file" | grep -F "$root" || { echo "build path left in $file" >&2; exit 1; }
done
echo "ready: $out ($(du -sh "$out" | cut -f1))"

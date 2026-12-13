#!/bin/bash
# Packs out/wine and the matching sources into out/, ready to publish.
set -euo pipefail
cd "$(dirname "$0")"
version=11.23-$(cat REVISION); name=marasco-wine-$version
rm -f out/marasco-wine-*
export COPYFILE_DISABLE=1  # no "._" files
tar --options xz:compression-level=9 --uid 0 --gid 0 --uname '' --gname '' -cJf "out/$name-x86_64.tar.xz" -C out wine
tar --uid 0 --gid 0 --uname '' --gname '' -s ",^,$name-sources/," -cf "out/$name-sources.tar" \
    *.sh *.md *.txt REVISION LICENSE patches tests \
    work/src/{wine-11.23,freetype-2.15.0,gmp-6.3.0,gnutls-3.8.14,glib-2.86.5,ffmpeg-8.1.4}.tar.xz work/src/gst*-1.28.10.tar.xz work/src/dxmt-0.81-sources.tar.gz \
    work/src/{nettle-4.0,libtasn1-4.21.0,SDL2-2.32.10,libffi-3.8.3,pcre2-10.49,proxy-libintl-0.5}.tar.gz
cd out; shasum -a 256 "$name"-* | tee "$name-SHA256SUMS.txt"; stat -f '%z %N' "$name"-*

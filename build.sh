#!/bin/bash
# Builds an Intel (x86_64) Wine for macOS into out/wine. Needs only the Xcode Command Line Tools and Rosetta 2.
# Compilers run natively; the Intel helper programs that the build creates run through Rosetta.
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
src=$root/work/src; tools=$root/work/tools; deps=$root/work/deps; build=$root/work/build; log=$root/work/log
out=$root/out/wine
jobs=$(sysctl -n hw.ncpu)
mkdir -p "$tools" "$deps" "$build" "$log"
export MACOSX_DEPLOYMENT_TARGET=14.0
# Keep Homebrew and other local installs out of the build.
export PATH=$tools/bin:/usr/bin:/bin:/usr/sbin:/sbin
unset CPATH LIBRARY_PATH CFLAGS CPPFLAGS LDFLAGS || true
export PKG_CONFIG=$tools/bin/pkg-config PKG_CONFIG_LIBDIR=$deps/lib/pkgconfig
intel=(--build=x86_64-apple-darwin --host=x86_64-apple-darwin "CC=clang -arch x86_64" "CXX=clang++ -arch x86_64")

# step <name> <function>: runs once, logs to work/log/<name>.log
step() {
    [ -f "$build/$1.done" ] && return
    echo "== $1"
    # Not "|| …" on the subshell itself: that would switch off set -e inside it.
    set +e; ( set -e; cd "$build"; "$2" ) >"$log/$1.log" 2>&1; local status=$?; set -e
    [ $status = 0 ] || { tail -40 "$log/$1.log"; echo "failed: $1 (work/log/$1.log)" >&2; exit 1; }
    touch "$build/$1.done"
}
unpack() { rm -rf "$1"; tar -xf "$src/$1.tar.$2"; cd "$1"; }

mingw() { mkdir -p "$tools"; tar -xf "$src"/llvm-mingw-*-macos-universal.tar.xz -C "$build"; rm -rf "$tools/mingw"; mv "$build"/llvm-mingw-* "$tools/mingw"; }
bison() { unpack bison-3.8.2 xz; ./configure --prefix="$tools"; make -j"$jobs"; make install; }
pkgconf() { unpack pkgconf-3.0.11 xz; ./configure --prefix="$tools" --disable-shared; make -j"$jobs"; make install; ln -sf pkgconf "$tools/bin/pkg-config"; }
freetype() {
    unpack freetype-2.15.0 xz
    ./configure "${intel[@]}" --prefix="$deps" --disable-static --without-{brotli,png,harfbuzz,bzip2} --with-zlib=yes ZLIB_CFLAGS=" " ZLIB_LIBS=-lz
    make -j"$jobs"; make install
}
gmp() { unpack gmp-6.3.0 xz; ./configure "${intel[@]}" --prefix="$deps" --disable-static --enable-shared --enable-fat; make -j"$jobs"; make check -j"$jobs"; make install; }
nettle() {
    unpack nettle-4.0 gz
    ./configure "${intel[@]}" --prefix="$deps" --libdir="$deps/lib" --disable-static --enable-fat --disable-documentation \
        CPPFLAGS="-I$deps/include" LDFLAGS="-L$deps/lib"
    make -j"$jobs"; make install
}
libtasn1() { unpack libtasn1-4.21.0 gz; ./configure "${intel[@]}" --prefix="$deps" --disable-static --disable-doc; make -j"$jobs"; make install; }
gnutls() {
    unpack gnutls-3.8.14 xz
    ./configure "${intel[@]}" --prefix="$deps" --disable-static --disable-{doc,tools,tests,cxx,nls,libdane,guile} \
        --with-included-unistring --without-{p11-kit,idn,brotli,zstd,zlib,tpm,tpm2} \
        GMP_CFLAGS="-I$deps/include" GMP_LIBS="-L$deps/lib -lgmp"
    make -j"$jobs"; make install
}
# Wine uses only the game controller part of SDL.
sdl() {
    unpack SDL2-2.32.10 gz
    ./configure "${intel[@]}" --prefix="$deps" --disable-static --disable-audio --disable-render --disable-video-x11 --disable-video-vulkan
    make -j"$jobs"; make install
}
moltenvk() {
    tar -xf "$src/MoltenVK-macos.tar"
    cp MoltenVK/MoltenVK/dynamic/dylib/macOS/libMoltenVK.dylib "$deps/lib/"
}

step mingw mingw
step bison bison
step pkgconf pkgconf
step freetype freetype
step gmp gmp
step nettle nettle
step libtasn1 libtasn1
step gnutls gnutls
step sdl sdl
step moltenvk moltenvk

wine_configure() {
    rm -rf wine-11.23
    tar -xf "$src/wine-11.23.tar.xz"
    for patch in "$root"/patches/*.patch; do patch -d wine-11.23 -p1 < "$patch"; done
    rm -rf wine-build; mkdir wine-build; cd wine-build
    export PATH=$PATH:$tools/mingw/bin  # last: it also has a "clang"
    # rpath: the .so files live in lib/wine/x86_64-unix and load the bundled libraries from lib/.
    ../wine-11.23/configure "${intel[@]}" --prefix="$out" --enable-archs=i386,x86_64 --disable-tests \
        --with-{coreaudio,freetype,gnutls,mingw,opencl,pcsclite,pthread,sdl,vulkan} \
        --without-{alsa,capi,cups,dbus,ffmpeg,fontconfig,gettextpo,gphoto,gssapi,gstreamer,inotify,krb5,netapi,oss,pcap,pulse,sane,udev,usb,v4l2,wayland,x} \
        CFLAGS=-O2 CROSSCFLAGS=-O2 CPPFLAGS="-I$deps/include" \
        LDFLAGS="-L$deps/lib -Wl,-rpath,@loader_path/../../"
}
wine_make() { cd wine-build; export PATH=$PATH:$tools/mingw/bin; make -j"$jobs"; }
step wine-configure wine_configure
step wine-make wine_make

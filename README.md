# marasco-wine

Builds an Intel (x86_64) Wine for [Marasco](https://github.com/yigit433/Marasco). It is Wine 11.23 with the changes in `patches/`.
Marasco and this repository are not affiliated with WineHQ.

```bash
./fetch.sh     # downloads the sources in sources.txt and checks their digests
./build.sh     # builds the tools, libraries and Wine (work/)
./package.sh   # creates a relocatable folder (out/wine)
./test.sh      # runs it in a temporary bottle
./archive.sh   # packs it and the matching sources for publishing
```

It needs an Apple silicon Mac with Rosetta 2, the Xcode Command Line Tools and about 5 GB of space. Nothing is installed
outside this folder. The path to the folder must not contain spaces.

## Contents
Wine 11.23 with i386 and x86_64 Windows parts, FreeType, GnuTLS (with GMP, Nettle and Libtasn1), SDL (game controllers),
GStreamer and FFmpeg (video and audio), DXMT, MoltenVK, Wine Mono and
Wine Gecko. DXMT, MoltenVK, Mono and Gecko are the official prebuilt files; the rest is compiled from source.

Wine uses its own Direct3D unless a bottle contains the DXMT files: copy `share/dxmt/x64/*.dll` to `system32` and
`share/dxmt/x32/*.dll` to `syswow64`, then run with `WINEDLLOVERRIDES="d3d11,d3d10core,dxgi=n,b"`.

## Patches
`build.sh` applies every file in `patches/`, in order, to a fresh copy of the Wine source. Each file explains its reason at the top.

| Patch | Fixes |
|---|---|
| `0001-wow64cpu-rosetta-mode-switch` | 32-bit `.NET` programs hang at startup on Apple silicon |
| `0002-winemac-dxmt` | Lets DXMT (Direct3D 10 and 11 on Metal) draw in a window |
| `0003-server-fsevents` | Programs are never told about changes in a folder; the Epic Games Launcher cannot install games |
| `0004-server-users-group-rights` | Permissions given to the Users group are missing when read back; also needed by the Epic Games Launcher |
| `0005-mountmgr-drive-letter-loop` | A disk mounted on the Mac keeps `winedevice.exe` at full CPU in a sandboxed bottle and blocks installers |

After adding or changing a patch, delete `work/build/wine-configure.done` and `work/build/wine-make.done`, then build again.

## Testing
`test.sh` creates a bottle, runs the 64-bit and 32-bit command line, then compiles `tests/net.cs` with Mono and runs it for
x86 and x64. The program checks exceptions, threads, HTTPS and a window in `.NET`. Last, `tests/video.c` plays an H.264 and a WMV
video through Media Foundation and DirectShow and checks the colours of the frames and the sound. `tests/d3d11.c` draws with
Direct3D 11 on DXMT and reads the pixels back; whether they reach the screen has to be checked by eye. It is skipped on a
virtual Mac, such as GitHub's runners, where drawing on the paravirtual GPU stopped the runner.
`tests/changes.c` checks that programs are told about changes in a folder. `tests/permissions.c` checks
that permissions for the Users group can be read back.

## Publishing
GitHub Actions builds and tests every change on `main`. To publish, raise `REVISION` if this Wine version was published
before, commit, then push the tag `<Wine version>-<REVISION>`, such as `11.23-1`. The release contains the package, its
sources and their SHA-256 digests. Marasco pins the digest, so never replace the files of a published release.

## Missing
Not included yet: H.264 encoding and gettext (translations of Wine's own windows).

## Licence
LGPL 2.1 or later, like Wine. `LICENSES.md` lists the licences of everything in the package.

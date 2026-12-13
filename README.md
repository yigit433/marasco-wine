# marasco-wine

Build recipe for the Intel (x86_64) Wine used by [Marasco](https://github.com/yigit433/Marasco). It is Wine 11.23 with the changes in
`patches/`.

```bash
./fetch.sh     # downloads the sources in sources.txt and checks their digests
./build.sh     # builds the tools, libraries and Wine (work/)
./package.sh   # creates a relocatable folder (out/wine)
```

It needs an Apple silicon Mac with Rosetta 2, the Xcode Command Line Tools and about 5 GB of space. Nothing is installed
outside this folder. The path to the folder must not contain spaces.

## Contents
Wine 11.23 with i386 and x86_64 Windows parts, FreeType, GnuTLS (with GMP, Nettle and Libtasn1), MoltenVK, Wine Mono and
Wine Gecko. MoltenVK, Mono and Gecko are the official prebuilt files; the rest is compiled from source.

## Patches
`build.sh` applies every file in `patches/`, in order, to a fresh copy of the Wine source. Each file explains its reason at the top.

| Patch | Fixes |
|---|---|
| `0001-wow64cpu-rosetta-mode-switch` | 32-bit `.NET` programs hang at startup on Apple silicon |

After adding or changing a patch, delete `work/build/wine-configure.done` and `work/build/wine-make.done`, then build again.

## Testing
`tests/net.cs` checks exceptions, threads, HTTPS and a window in `.NET`. Compile it with the `csc.exe` in a bottle, for both
x86 and x64; it prints `PASS`.

## Missing
Not included yet: SDL (game controllers), GStreamer (media playback) and gettext (translations of Wine's own windows).

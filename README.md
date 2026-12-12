# marasco-wine

Build recipe for the Intel (x86_64) Wine used by [Marasco](https://github.com/yigit433/Marasco). Wine itself is unmodified.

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

Not included yet: SDL (game controllers), GStreamer (media playback) and gettext (translations of Wine's own windows).

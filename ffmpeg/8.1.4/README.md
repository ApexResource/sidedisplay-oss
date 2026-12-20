# FFmpeg 8.1.4 for SideDisplay for Windows

Corresponding source for the FFmpeg DLLs shipped with SideDisplay for Windows 1.7.0 and later
(`avcodec-62.dll`, `avutil-60.dll`, `swscale-9.dll`, LGPLv3).

| File | What it is |
|---|---|
| `ffmpeg-8.1.4.tar.xz` | FFmpeg 8.1.4 release source, unmodified, from https://ffmpeg.org/releases/ |
| `ffmpeg-8.1.4.tar.xz.asc` | FFmpeg's PGP signature for the tarball |
| `build-ffmpeg.sh` | The script that builds the DLLs (configure options, pinned sources) |
| `libvpl-412c5cf….zip` | Intel libvpl dispatcher at commit `412c5cffe3022d5ebb8a955c3b30afe7bd2e3929` (MIT), linked into `avcodec-62.dll` |
| `nv-codec-headers-ced4f8e….zip` | NVIDIA nv-codec-headers at commit `ced4f8eba3ba5dd431932cba17928f0dffdaeb2b` (MIT) |
| `AMF-57ee0cf….zip` | AMD AMF headers (`amf/public/include` only) at commit `57ee0cfb0e1a08d9041f77435653794c1b012be0` (MIT) |
| `BUILD-INFO.txt` | Build summary and the exact configure line embedded in `avcodec-62.dll` |
| `SHA256SUMS.txt` | SHA-256 of every file in this folder |

## Verify

```sh
sha256sum -c SHA256SUMS.txt
gpg --verify ffmpeg-8.1.4.tar.xz.asc ffmpeg-8.1.4.tar.xz
```

The signature is made by the FFmpeg release signing key
`FCF9 86EA 15E6 E293 A564  4F10 B432 2F04 D676 58D8` (https://ffmpeg.org/ffmpeg-devel.asc).

## Rebuild

On Ubuntu 24.04 or later, or WSL:

```sh
sudo apt-get install -y build-essential gcc-mingw-w64-x86-64 g++-mingw-w64-x86-64 nasm pkg-config cmake git curl xz-utils python3
bash build-ffmpeg.sh <output dir>
```

The script downloads the same FFmpeg tarball (checked by SHA-256) and the same libvpl,
nv-codec-headers and AMF commits. To build offline, use the files in this folder instead of its
download steps.

The only source change the script makes is a one-line fix in the libvpl dispatcher
(`mfx_dispatcher_defs.h`, so it builds with MinGW); FFmpeg itself is built unmodified.

## Replacing the DLLs

The three DLLs are installed as separate files in SideDisplay's installation folder
(`C:\Program Files\SideDisplay` by default), so they can be replaced with your own build of
FFmpeg 8.1.4 made with the same configure options.

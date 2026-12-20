# SideDisplay open source components

SideDisplay (https://sidedisplay.co) uses open source libraries. This repository provides the
complete source code of the libraries whose licenses require it, exactly as they are built into
SideDisplay, together with the scripts used to build them.

SideDisplay's own application code is not part of this repository.

## FFmpeg (SideDisplay for Windows)

SideDisplay for Windows ships `avcodec-62.dll`, `avutil-60.dll` and `swscale-9.dll` from the
[FFmpeg](https://ffmpeg.org) project, licensed under the GNU Lesser General Public License
version 3 (LGPLv3). They are built from the unmodified FFmpeg release source; no patches are applied.

| SideDisplay for Windows | FFmpeg | Source and build script |
|---|---|---|
| 1.7.0 and later | 8.1.4 | [`ffmpeg/8.1.4`](ffmpeg/8.1.4) |

Each folder holds the FFmpeg release tarball with its signature, the build script, the
sources of the hardware encoder interfaces built into the DLLs, and instructions to rebuild them.

## Licenses

- FFmpeg license texts: [`licenses/FFmpeg`](licenses/FFmpeg) (copied from the FFmpeg 8.1.4 source;
  the SideDisplay build is configured with `--enable-version3`, so LGPLv3 applies)
- Intel libvpl, NVIDIA nv-codec-headers and AMD AMF headers are under the MIT license; their
  license files are inside their archives in each FFmpeg version folder.

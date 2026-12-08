# Credits and notices

## outrun2-decomp

This port is based on [r4dius/outrun2-decomp](https://github.com/r4dius/outrun2-decomp)
(commit 260995b) by r4dius and contributors: the reconstruction of OutRun 2006:
Coast 2 Coast, its renderer and its platform layers, including the PS5 one.

Its README releases it under the MIT License and asks that reuse keeps a reference
to the project and its contributors. The `LICENSE` file that README mentions was not
in the repository at that commit, so the standard MIT text follows.

> Permission is hereby granted, free of charge, to any person obtaining a copy of this
> software and associated documentation files (the "Software"), to deal in the Software
> without restriction, including without limitation the rights to use, copy, modify,
> merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
> permit persons to whom the Software is furnished to do so, subject to the following
> conditions:
>
> The above copyright notice and this permission notice shall be included in all copies
> or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
> INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
> PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
> HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
> CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
> OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## OutRun2006Tweaks

[OutRun2006Tweaks](https://github.com/emoose/OutRun2006Tweaks) by emoose inspired many
of the enhancements, and code adapted from v0.6.1 (MIT) is included. Later releases
are GPL-3.0; no code from them is used.

## PS5 title

The title build and link steps follow [PS5_Vulkan](https://github.com/mihawk-99/PS5_Vulkan)
by mihawk-99 (RADV for the PS5), with PacBrew's libraries from
[ps5-payload-dev](https://github.com/ps5-payload-dev). The built title links
GPL-3.0-or-later components, so a distributed binary falls under GPL-3.0-or-later and
its source has to be available with it.

The libraries linked into the title come from PacBrew
([pacbrew-repo v0.40.2](https://github.com/ps5-payload-dev/pacbrew-repo/releases/tag/v0.40.2),
which has their build recipes and sources): SDL2 (zlib), FFmpeg (LGPL-2.1-or-later, GPL
as built with x264), x264 (GPL-2.0-or-later), libogg and libvorbis (BSD-3-Clause),
OpenSSL (Apache-2.0), libsamplerate (BSD-2-Clause), libiconv (LGPL), bzip2, xz and zlib.
RADV is part of [Mesa](https://github.com/mihawk-99/PS5_Mesa) (mostly MIT). The exact
revisions are in `tools/pins.env`.

Other components and their licences: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## The game

No game data or executable of OutRun 2006 is part of this project. OutRun is a
trademark of Sega; this project is not affiliated with or endorsed by Sega or Sumo Digital.

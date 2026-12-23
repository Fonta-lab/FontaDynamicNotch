# Third-party code

`mediaremote-adapter/` is [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter), BSD 3-Clause,
copied unmodified from commit `9e9dcbe4f05e322a35e818c256b3e960c3a74f28` (just after v0.9.1). Only the build files, editor
settings and maintenance scripts were left out. The "Now Playing" source uses it.

To update it, copy `LICENSE`, `README.md`, `bin`, `include` and `src` from the new version, change the commit above,
and test Now Playing in the signed app. If the licence text changed, update `THIRD-PARTY-NOTICES.txt`, which ships
inside the app.

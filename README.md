# KOReader Toolbox

My Kindle customizations and plugin inventory, updated December 21, 2026.

## Current setup

- [icons](icons) contains the ten SVG icons from my KOReader folder.
- [patches](patches) contains my reader and Readeck tweaks. Use [the active list](active-patches.txt) to choose the seven files for this setup. Older patches are retained for reference. Avoid installing both corner header variants together.
- [Readeck](plugins/readeck.koplugin) is my modified version of [Ice Year's plugin](https://github.com/iceyear/readeck.koplugin).
- [Audiobook](customizations/audiobook) contains my changes to [audiobook.koplugin 0.6.25](https://github.com/stradichenko/audiobook.koplugin/tree/v0.6.25), including Heart Nano v10, playback speed controls, page preloading and highlighting.
- SimpleUI 3.1.0 and BookOrbit 2.6.1 are installed separately. The [Lua inventory](plugin-lua.sha256) covers 520 files across 43 plugin directories. Run `sha256sum -c plugin-lua.sha256` from the matching KOReader directory with the manifest available there.

This is a customization repository. It excludes books, audio caches, databases, logs, account settings and bundled third-party runtimes. Back up device settings separately.

## Restore Heart Nano

On Linux, extract the compatible ARM release of audiobook.koplugin 0.6.25. From this repository run the following, using a fresh output path.

```bash
bash customizations/audiobook/restore.sh /path/to/clean/audiobook.koplugin ./audiobook.koplugin
```

The script uses GNU patch, curl and sha256sum. It works on a copy, fetches the two voice files if missing, and checks the patched Lua files, server and voice files against [the recorded hashes](customizations/audiobook/required.sha256). A different upstream build may fail these checks.

Copy the resulting directory into KOReader's plugins folder and restart KOReader. Select Heart Nano in voice settings. Enable **Use audio output daemon** for persistent playback with a connected Bluetooth device. Turn it off if the Kindle cannot play through the daemon. The plugin reconstructs heartnano.bin on first use from the exact matching stock server and the embedded changes in piperqueue.lua. The expected SHA-256 is `dcc26d2b8769c5c76daf2d974cd294a1b26cfd2a2152d65ea1e425f98f1c8abe`. Check HeartNano-status.txt after playback starts.

The daemon improved playback on my Kindle. Some transitions still have pauses at 2×. Recheck the patch against upstream before upgrading.

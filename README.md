# KOReader Toolbox

My Kindle customizations and plugin inventory, updated December 27, 2026.

## Current setup

- [icons](icons) contains the ten SVG icons from my KOReader folder.
- [patches](patches) contains my BookOrbit, reader and Readeck tweaks. Use [the active list](active-patches.txt) to choose the twelve files for this setup. Older patches are retained for reference. Avoid installing both corner header variants together.
- [Readeck](plugins/readeck.koplugin) is my modified version of [Ice Year's plugin](https://github.com/iceyear/readeck.koplugin).
- [Audiobook](customizations/audiobook) contains my changes to [audiobook.koplugin 0.6.25](https://github.com/stradichenko/audiobook.koplugin/tree/v0.6.25), including Heart Nano v10, playback speed controls, page preloading and highlighting.
- SimpleUI 3.1.0 and BookOrbit 2.6.1 are installed separately. The [Lua inventory](plugin-lua.sha256) covers 520 files across 43 plugin directories. Run `sha256sum -c plugin-lua.sha256` from the matching KOReader directory with the manifest available there.

This is a customization repository. It excludes books, audio caches, databases, logs, account settings and bundled third-party runtimes. Back up device settings separately.

## Readeck articles

Copy the seven linked Lua files into `koreader/patches/`, replacing any older copies with the same names. Restart KOReader.

- [Reading-time badge](patches/2-readeck-reading-time-badge.lua) keeps library mosaic badges and hides home screen badges and supplies the total Readeck estimate to the list (Author · 11 min) and sleep cover. Missing estimates are omitted.
- [Reading order](patches/2-readeck-added-order.lua) puts in-progress articles first, most recently read first. Unread articles follow, newest added first. Finished articles come last.
- [List view](patches/2-readeck-list-view.lua) uses SimpleUI 3.1.0 and CoverBrowser to show reading progress, metadata and available artwork in the configured Readeck folder. Leaving it restores the usual library layout.
- [Sleep cover](patches/2-readeck-sleep-cover.lua) requires the current book cover sleep setting. The last Readeck article shows its title, source, available reading details and layered hills. Allow covers in the file manager to see it after closing the article.
- [Generated covers](patches/2-readeck-readable-covers.lua) show a centered headline above the hills in Recent Books. Currently Reading keeps the ribbon and hills without text. Both follow night mode. Custom and embedded covers take priority.
- [Progress sync](patches/2-readeck-skip-autosync.lua) skips automatic KOReader progress sync for Readeck EPUBs. Manual sync remains available.
- [Transition messages](patches/2-readeck-transition-messages.lua) replace SimpleUI cover transitions with short opening and closing messages for articles and books.

## Kindle setup and BookOrbit

Download [Kindle-Guide.html](docs/Kindle-Guide.html) using GitHub’s Download raw file button and open it in a browser. It covers mobile setup, requests, creating narrated editions, Bluetooth, cross-device progress and the optional SimpleUI and Readeck setup. For a fresh setup without the companion ZIP, see [the folder map](docs/setup.md).

### SimpleUI integration v1.3

Version 1.3 uses SimpleUI’s native dock builder and reserved height, including side margins and bottom spacing. Layout and navigation checks passed in Lua simulations. Version 1.2 was tested on my Kindle with SimpleUI 3.1.0 and BookOrbit 2.6.1. Copy [2-bookorbit-simpleui.lua](patches/2-bookorbit-simpleui.lua) to `koreader/patches/` and the [two custom icons](settings/simpleui/sui_icons) to `koreader/settings/simpleui/sui_icons/`. Restart KOReader.

- Keep BookOrbit → Opening BookOrbit set to **Show the file browser**. Keep **Auto-sync** on for automatic progress updates.
- In SimpleUI, make a custom Quick Action using **System Actions → BookOrbit: open**. Label it **BookOrbit** and assign the orbit icon. Add it and the built-in **Stats** action to the navigation bar.
- My layout is **Readeck · Library · Home · Stats · BookOrbit**. Library is local Flat View with series grouping off. BookOrbit opens remote All books. Stats opens BookOrbit Insights, including from Home. The integration draws SimpleUI tabs under the catalog lists and dashboard.
- To revert, remove just the integration patch and restart. The regular SimpleUI statistics and BookOrbit dashboard actions return.

## Restore Heart Nano

On Linux, extract the compatible ARM release of audiobook.koplugin 0.6.25. From this repository run the following, using a fresh output path.

```bash
bash customizations/audiobook/restore.sh /path/to/clean/audiobook.koplugin ./audiobook.koplugin
```

The script uses GNU patch, curl and sha256sum. It works on a copy, fetches the two voice files if missing, and checks the patched Lua files, server and voice files against [the recorded hashes](customizations/audiobook/required.sha256). A different upstream build may fail these checks.

Copy the resulting directory into KOReader's plugins folder and restart KOReader. Select Heart Nano in voice settings. Enable **Use audio output daemon** for persistent playback with a connected Bluetooth device. Turn it off if the Kindle cannot play through the daemon. The plugin reconstructs heartnano.bin on first use from the exact matching stock server and the embedded changes in piperqueue.lua. The expected SHA-256 is `dcc26d2b8769c5c76daf2d974cd294a1b26cfd2a2152d65ea1e425f98f1c8abe`. Check HeartNano-status.txt after playback starts.

The daemon improved playback on my Kindle. Some transitions still have pauses at 2×. Recheck the patch against upstream before upgrading.

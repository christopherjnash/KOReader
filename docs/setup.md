# Installing without the companion ZIP

The [illustrated walkthrough](Kindle-Guide.html) assumes KOReader is already installed. The companion ZIP is a separate, private convenience bundle. These are the equivalent sources. Exit KOReader and back up the device folder before copying individual files. Paths below are relative to `koreader/` on the device.

| Guide folder | Source | Destination |
| --- | --- | --- |
| Personal BookOrbit download | BookOrbit website → Settings → KOReader → Download Plugin | Extract to `plugins/bookorbit.koplugin/`. Never share the personal package. |
| 1-Audio | Follow [Restore Heart Nano](../README.md#restore-heart-nano) for the modified 0.6.25 build | `plugins/audiobook.koplugin/` |
| 2-SimpleUI (optional) | [SimpleUI releases](https://github.com/doctorhetfield-cmd/simpleui.koplugin/releases), tested with 3.1.0 | `plugins/simpleui.koplugin/` |
| 2-SimpleUI integration | [Patch](../patches/2-bookorbit-simpleui.lua) and [icon](../settings/simpleui/sui_icons/bookorbit.svg) | `patches/` and `settings/simpleui/sui_icons/` respectively |
| 3-Readeck (optional) | [Customized plugin](../plugins/readeck.koplugin) | `plugins/readeck.koplugin/` |
| 3-Readeck extras | Five `2-readeck-*.lua` files in [the active list](../active-patches.txt) and [icon](../settings/simpleui/sui_icons/readeck.svg) | `patches/` and, with SimpleUI, `settings/simpleui/sui_icons/` |

Use the same directory names on the device even if the source download has a version suffix. Verify each plugin has `main.lua` immediately inside its folder. The two reader header patches in the active list are personal extras outside the companion setup.

Restart after each group. Check a book download and playback first, then the optional buttons. The integration depends on internal plugin methods. Retest those buttons after updating either plugin.

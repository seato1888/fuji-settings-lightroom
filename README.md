# Fuji In-Camera Settings for Lightroom Classic

I like choosing a film simulation and tweaking the recipe while I shoot. I also like editing my RAW files afterwards. This plug-in brings those camera settings into Lightroom Classic so I can pick up where I left off.

**[Download Fuji Settings 0.4 beta for Mac and Windows](https://github.com/seato1888/fuji-settings-lightroom/releases/download/v0.4-beta/FujiSettings-0.4-beta.zip)** · [Installation guide](Install.txt) · [Report an issue](https://github.com/seato1888/fuji-settings-lightroom/issues)

Use the download above. It includes ExifTool for both platforms. GitHub’s automatic source archives omit the bundled tools.

**Compatibility** — Lightroom Classic on macOS and 64-bit Windows. Windows support needs testing on real installations. Early testing used Fujifilm X-H2S and X-Pro1 RAFs. Available profiles vary by camera and Lightroom version.

## One command for a whole shoot

Select your RAFs and choose **Library → Plug-in Extras → Apply Fuji Settings**. Each photo gets its own recipe, even if you switched simulations halfway through the shoot. There are no individual recipe presets to maintain.

The plug-in reads the camera metadata locally and changes editable Lightroom settings. Your original RAF stays untouched. The aim is a starting point close to the camera look. Fuji’s JPEG processing and Adobe’s RAW rendering differ.

| In the camera | In Lightroom Classic |
|---|---|
| Film simulation | Camera Matching profile where available |
| Highlight and shadow tone | Point curve |
| Colour | Vibrance only. Global Saturation stays untouched. |
| White balance | As Shot |
| Colour Chrome and FX Blue | Colour Mixer luminance, with optional blue saturation for FX Blue |
| Sharpness, high ISO noise reduction and clarity | Detail and Clarity adjustments |
| Grain | Amount, size and roughness |

See [how each setting is translated](Settings.md) for approximations, monochrome fallbacks and limitations.

**Already edited a photo?** Try a virtual copy first. Apply can replace existing adjustments. It processes untagged photos immediately. If the selection includes photos with the Fuji Settings Applied keyword, you can skip them in a mixed selection, apply again or cancel.

## Install once

1. Quit Lightroom Classic and extract the downloaded ZIP.
2. Open the Lightroom settings folder for your platform using the table below.
3. Open **Modules**, creating it if necessary. Move the entire **FujiSettings.lrplugin** into it.
4. Reopen Lightroom Classic. Check **File → Plug-in Manager → Fuji In-Camera Settings**. If missing, use **Add** to select the plug-in folder.

| Platform | Open | Paste this path |
|---|---|---|
| Mac | Finder, Command + Shift + G | `~/Library/Application Support/Adobe/Lightroom/` |
| Windows | Windows + R | `%APPDATA%\Adobe\Lightroom\` |

Lightroom checks Modules at startup. In Plug-in Manager you can inspect the first three selected photos and change the FX Blue preference. The [installation guide](Install.txt) also covers upgrades.

## Help test the beta

[Open an issue](https://github.com/seato1888/fuji-settings-lightroom/issues) with your camera model, operating system, Lightroom Classic version, film simulation and what you expected to see. Windows reports and results from other Fuji bodies are particularly welcome. Remove private file paths from screenshots and logs before posting.

## Source and credits

The Lua source is here at the top level. Run `lua test.lua` with Lua 5.1 to check the recipe mappings. To assemble the installable ZIP, download the two ExifTool 13.66 archives listed in [NOTICE.txt](NOTICE.txt) into one directory and run `python3 build.py /path/to/archives` with Python 3.12 or newer. The script verifies both archive hashes.

Thanks to Phil Harvey for [ExifTool](https://exiftool.org/). Third-party software retains its own licences. This is an independent project with no affiliation to Fujifilm or Adobe.

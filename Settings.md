# Fuji In-Camera Settings 0.4 beta

Select RAFs in Lightroom Classic and choose **Library → Plug-in Extras → Apply Fuji Settings**. The plug-in reads each file separately and changes Develop settings in the catalogue. It does not write to the original RAF.

| Selection | What happens |
|---|---|
| No RAF has the completion keyword | Apply immediately |
| Some RAFs have the keyword | Choose Apply New Only, Apply to All or Cancel |
| All RAFs have the keyword | Choose Apply Again or Cancel |

“New” means the **Fuji Settings Applied** keyword is absent. An untagged photo can still have manual edits. Use virtual copies if you want to keep them. Apply can replace white balance, curves and other mapped adjustments. Explicit zero and Off values can reset their controls. A failed retry retains existing keywords and may leave partial edits. Check History if needed.

For a read-only comparison of the first three selected photos, open **File → Plug-in Manager → Fuji In-Camera Settings → Inspect selected photos**.

## Colour and saturation

Fuji Colour always controls Vibrance. Its metadata field is called Saturation. Global Lightroom Saturation is never written, including when it is already nonzero. Profiles and Vibrance can still change how colourful the image looks.

In **Plug-in Manager**, the FX Blue checkbox is enabled by default. It sets Colour Mixer Blue Saturation to +3 for Weak or +6 for Strong. These are absolute values. Switching the option off leaves existing Blue Saturation edits in place. Run Apply again to update tagged photos.

## Mapping and limits

The camera controls are documented by [Fujifilm](https://app.fujifilm-dsc.com/en/manual/x-h2s/menu_shooting/image_quality_setting/) and [its recipe guide](https://www.fujifilm-x.com/en-gb/learning-centre/make-your-own-film-simulation-recipe/). The numerical conversions below are adjustable estimates in FujiMap.lua. Neither manufacturer supplies a universal conversion. Checking values in Lightroom does not establish a visual match to a camera JPEG.

| Camera setting | Lightroom behaviour |
|---|---|
| Film simulation | Requests a Camera Matching profile and checks the active Look after Lightroom resolves it. Availability depends on camera and Lightroom version. For a mismatch, choose the correct profile manually if available and apply again. |
| Monochrome and Acros filters | Reads the filter from Fuji's Saturation tag. No Vibrance or Chrome changes on monochrome files. Missing filtered profiles are reported. |
| Plain Monochrome and Sepia | If the native profile fails, full Apply can use Adobe Standard with B&W treatment. For Sepia it adds warm red and blue point curves only if both are linear or already match its approximation. The result message identifies this fallback. |
| Monochrome warm/cool and green/magenta | Shown in Inspect. No grading saturation adjustments. |
| White balance and shift | As Shot uses the recorded camera balance. No second red/blue shift or forced Kelvin value. Adobe may display different Kelvin and Tint values. |
| Colour | −4 to +4 maps to −24 to +24 Vibrance in steps of 6. Zero sets zero. |
| Highlight and Shadow Tone | Composite point curve with half-step support. Positive Highlight raises upper tones. Positive Shadow lowers dark tones. Both zero gives a linear curve. |
| DR100/200/400 and Auto | Leaves exposure to Lightroom's RAF interpretation. Removed the additional blanket highlight reduction to avoid double processing. The result can differ from Fuji's JPEG roll-off. |
| D Range Priority | Overrides individual tone settings when strength is known. Softens both ends by 0.5, 1 or 1.5 equivalent steps for Weak, Strong or Plus. Unknown active strength leaves the curve alone. |
| Colour Chrome | Weak darkens red by 4 and orange, yellow and green by 3. Strong doubles those values. Off sets these luminances to zero. Lightroom affects the entire hue range, including skin. |
| FX Blue | Blue luminance −5 or −10. Off sets blue luminance to zero. Optional Blue Saturation as above. |
| Clarity | Six Lightroom units per step. |
| Sharpness | Amount 40 at Fuji zero, moving 8 per step. Radius, Detail and Masking stay unchanged. |
| High ISO NR | Provisional luminance smoothing rises with ISO. At Fuji zero it adds four units per stop above ISO 100. −4 gives zero, +4 doubles the estimate. Capped at 40. No colour NR or AI changes. |
| Grain | Weak/Strong set Amount 25/50 and Roughness 40/60. Small/Large set Size 25/50. Unknown size defaults to Small. Off sets Amount to zero. |
| Rating and keywords | Fills an unrated photo from a valid embedded star rating. Adds the film name and completion keyword after verification. |

Exposure compensation is already reflected in capture. The plug-in does not add it again. It leaves crop, lens corrections, geometry, colour space, long-exposure processing, JPEG compression, smoothing modes and other camera-only processing alone. Lens Modulation Optimizer has no equivalent slider. Unknown film modes are skipped. Features vary by body and firmware.

## Installation and validation

Quit Lightroom Classic and extract the ZIP. Move the whole `FujiSettings.lrplugin` directly into the standard **Modules** folder. Create **Modules** if needed.

- **Mac** — In Finder press Command + Shift + G and paste `~/Library/Application Support/Adobe/Lightroom/`. Open **Modules**.
- **Windows** — Press Windows + R, enter `%APPDATA%\Adobe\Lightroom\` and open **Modules**.

Lightroom Classic checks [these folders at startup](https://helpx.adobe.com/lightroom-classic/desktop/export-photos/export-presets-settings-plug-ins.html). Reopen Lightroom and check **File → Plug-in Manager**. Enable **Fuji In-Camera Settings** if needed. If missing, choose **Add** and select the plug-in folder once. Applying a recipe remains manual.

For upgrades, close Lightroom, move the old copy outside Modules and replace it with the new one. Keep one active copy. Update any keyboard shortcut that used the old command title.

The package includes ExifTool 13.66. macOS uses system Perl or an installed ExifTool fallback. Windows uses the bundled x64 executable. Keep the tools folder intact. Third-party notices are in tools/NOTICE.txt. The plug-in runs locally. Temporary files contain paths and metadata. The diagnostic log under Documents/LrClassicLogs/FujiSettings-debug.log may include filenames and settings.

Windows paths and batch matching were tested with simulated Lightroom calls. Windows Lightroom still needs a live test. The Mac reader was tested with X-H2S and X-Pro1 RAFs. Version 0.3 was also tested in Lightroom on X-Pro1 Velvia and Sepia virtual copies. These tests establish selected settings only. Visual results and profile support vary.

Further references include [Adobe Develop controls](https://helpx.adobe.com/lightroom-classic/desktop/help/applying-adjustments-develop-module-basic.html), [Adobe sharpening and noise reduction](https://helpx.adobe.com/in/lightroom-classic/desktop/process-and-develop-photos/retouch-photos.html), [ExifTool Fuji tags](https://exiftool.org/TagNames/FujiFilm.html) and [an independent X-T3 DR comparison](https://exposureworks.co.uk/fujifilm-xt-3-dynamic-range-settings/).

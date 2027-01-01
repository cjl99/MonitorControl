# MonitorControl Tone

An independent Apple Silicon menu bar app built from MonitorControl 4.4.0's Arm64DDC and bridging header. Run `./Tone/build.sh` from the checkout with Xcode installed, then open `~/Applications/MonitorControl Tone.app`. Quit Tone before rebuilding. The upstream app is untouched.

This pilot targets a single Dell U2723QE (10ac/426d). It enables DDC only with a matching display location and model name. Brightness and contrast are persistent monitor settings. Drag events are coalesced and the monitor's reported values appear below the sliders. Reset returns to the values read at launch.

Warmth is a relative RGB adjustment, not calibrated Kelvin. Save stores one color preset locally per display serial. Close the window to keep the adjustment active and use the sun icon to reopen. Quit restores the original transfer table. Avoid other gamma controls during testing.

For an interactive hardware test, quit Tone and run `"$HOME/Applications/MonitorControl Tone.app/Contents/MacOS/MonitorControlTone" --check`. This briefly adjusts warmth and brightness by one brightness step, verifies readback and attempts to restore both. A nonzero exit indicates a failed check.

In HDR mode, DDC readback does not establish actual backlight output. Tone defaults to software dimming on an unmirrored HDR screen. A click-through shade covers only that display. Set the slider to 100, switch to hardware, or quit to remove it. This reduces image brightness without changing the monitor's power or backlight setting. The contrast slider always uses DDC.

Enable the per-display automatic preset switch to save the current tone and DDC brightness/contrast and recall them on startup, screen reconfiguration and wake. Save updates the preset. Automatic recall requires a nonzero serial and an unmirrored display. Software dimming is session-only. The `--background` argument starts the menu bar app without opening its window.

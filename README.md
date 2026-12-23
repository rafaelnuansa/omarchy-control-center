# Control Center

Quick toggles, media, brightness and volume in one card, opened from the Omarchy bar.

![Preview](preview.png)

- Wi-Fi, Bluetooth, night light, stay awake, Do Not Disturb, microphone, screenshot, recording, lock and more
- Hold or right-click Wi-Fi, Bluetooth or Sound to pick a network, device or output
- Controls can be moved, resized, added and removed
- Glass, clear or solid look; floating, side drawer or centered
- English and Indonesian

## Install

    omarchy plugin add https://github.com/rafaelnuansa/omarchy-control-center.git --enable

## Use

Click the two switches in the bar. For a keybinding: `omarchy-shell rafael.controlcenter toggle`.

The layout is kept on the widget's own entry in `~/.config/omarchy/shell.json`.

## Permissions

Runs Omarchy's own commands for each control. It can join Wi-Fi networks and pair Bluetooth devices when you pick one. A Wi-Fi password is passed to `omarchy network` through stdin and is not stored by the plugin. The plugin itself makes no web requests.

## Dependencies

Omarchy 4.6+. `omacalc` (calculator) and `hyprpicker` (color picker) are only needed for those controls.

## Test

    node test-layout.js

## Remove

    omarchy plugin remove rafael.controlcenter

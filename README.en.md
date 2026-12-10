<p align="center"><img src="Resources/AppIcon.png" width="96" alt="Screen Mask icon"></p>

# Screen Mask

[简体中文](README.md) · English

Cover one subtitle line and keep the other visible with a macOS menu bar overlay. Use it to practice listening with bilingual videos or mask another part of your screen.

**macOS 13 Ventura or later · Apple silicon and Intel**

## Install

Download the DMG from [GitHub Releases](https://github.com/jackLin5999/screen-mask/releases/latest). Open it, drag **Screen Mask** to Applications, then use the subtitle icon in the menu bar.

The disk image contains a locally signed, unnotarized build. Gatekeeper may block it on other Macs.

## Use

- **Move and resize.** Drag the overlay to position it and drag the edges or corners to resize. Double-click to restore the shape's standard proportions.
- **Peek and lock.** Hold the center button or shortcut to reveal the screen. Release to restore the mask. Lock the overlay to interact with the player underneath.
- **Customize.** Choose a solid color or mosaic, then adjust the shape, color, and opacity. Each shape remembers its own settings, and the app restores the last state at launch.

| Action | Default shortcut |
| --- | --- |
| Show or hide the mask | `⌃⇧1` |
| Hold to peek | `⌃⇧2` |
| Toggle edit or lock | `⌃⇧3` |

Fullscreen support depends on the player's window mode. A solid mask requires no screen recording access. Mosaic requires access and processes the masked area locally in memory.

## Build

Install the Xcode Command Line Tools, then run these commands from the project directory.

```sh
./Scripts/build.sh
./Scripts/test.sh
```

Find the app at `build/Screen Mask.app`.

## License

[MIT](LICENSE)

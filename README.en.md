<p align="center"><img src="Resources/AppIcon.png" width="72" alt="Screen Mask icon"></p>
<h1 align="center">Screen Mask</h1>
<p align="center">Hide one subtitle line and keep the other visible. Hold to peek, then release to keep listening.</p>
<p align="center"><strong><a href="https://github.com/jackLin5999/screen-mask/releases/latest">Download for macOS</a></strong> · <a href="README.md">简体中文</a><br>macOS 13+ · Apple silicon and Intel</p>

![Both subtitle lines appear on the left. The mask covers the Chinese line on the right.](docs/subtitle-preview.jpg)

<p align="center"><sub>Hold to reveal both lines (left). Release to keep only English visible (right). Illustration.</sub></p>

## Getting started

1. Download and open the DMG, then drag **Screen Mask** to Applications.
2. Open the subtitle icon in the menu bar. Choose Edit Mask and position the overlay over the subtitle line you want to hide.
3. Choose Lock Mask to keep using your player with the mouse.

The build uses a local signature. It has yet to be notarized by Apple, and Gatekeeper may block it.

| Action | Default shortcut |
| --- | --- |
| Show or hide the mask | `⌃⇧1` |
| Hold to peek | `⌃⇧2` |
| Toggle edit or lock | `⌃⇧3` |

Choose a solid color or mosaic, then adjust the shape, color, and opacity. Each shape remembers its own position, size, and style.

Solid masking runs without screen recording permission. Mosaic requires permission and processes frames locally. Fullscreen behavior depends on the player.

[Build from source](docs/build.md) · [MIT license](LICENSE)

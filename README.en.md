<p align="center"><img src="Resources/AppIcon.png" width="72" alt="Screen Mask icon"></p>
<h1 align="center">Screen Mask</h1>
<p align="center">Hide the translation and keep the English subtitles. Hold <kbd>⌃</kbd> <kbd>⇧</kbd> <kbd>2</kbd> to peek, then release to keep listening.</p>
<p align="center"><strong><a href="https://github.com/jackLin5999/screen-mask/releases/latest">Download for macOS</a></strong> · <a href="README.md">简体中文</a><br>macOS 13+ · Apple silicon and Intel</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/subtitle-preview.jpg">
    <img src="docs/subtitle-demo.gif" alt="Drag the mask over the Chinese subtitles and lock it. Hold the white center handle to reveal the translation and release to hide it again.">
  </picture>
  <br><sub>Illustration · When locked, hold the white handle to peek. Click anywhere else on the mask to control the player.</sub>
</p>

## Getting started

1. Open the downloaded DMG, drag **Screen Mask** to Applications, and launch it.
2. The mask starts in edit mode on first launch. Drag the black bar over the line you want to hide. Drag the sides to change the width or the top and bottom to change the height.
3. Press `⌃⇧3` to lock the mask, or click the subtitle icon in the menu bar and choose **锁定遮挡** (Lock Mask). Press `⌃⇧3` again to reposition it.

Hold the center of the mask to peek, then release to restore it. In locked mode, the white handle appears for three seconds when you lock the mask and after each mouse release. You can still hold the same spot after the handle disappears. The handle stays hidden when you use the peek shortcut.

| Default shortcut | Action |
| --- | --- |
| `⌃⇧2` | Hold to peek, release to cover the subtitles again |
| `⌃⇧3` | Switch between editing and locking the mask |
| `⌃⇧1` | Show or hide the mask |

`⌃` means Control and `⇧` means Shift. You can change all three global shortcuts in Settings.

## Solid color and mosaic

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/mosaic-preview.jpg">
    <img src="docs/mosaic-demo.gif" alt="A solid bar on the left and a mosaic on the right hide the changing Chinese subtitles. English stays visible on both sides.">
  </picture>
</p>

- **Solid color** works without screen recording permission. Set opacity to 100% to hide the line completely.
- **Mosaic** updates as the video plays. It needs screen recording permission and processes frames locally.

## 11 shapes with individual settings

Drag an edge to adjust the width or height independently. Double-click the mask to restore its original proportions. Switch back to a shape and it remembers its position, size, style, color, and opacity.

<details>
<summary>Compare all 11 shapes in solid color and mosaic</summary>

![Subtitle bar, rounded rectangle, square, circle, ellipse, capsule, triangle, diamond, hexagon, star, and heart in both styles](docs/shapes-preview.png)

</details>

<details>
<summary>See how to stretch a shape and reset its proportions</summary>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/shape-resize-preview.png">
    <img src="docs/shape-resize-demo.gif" alt="Drag the right and top handles to stretch a circle, then double-click to make it round again.">
  </picture>
</p>

</details>

## Customize the mask and shortcuts

Click the subtitle icon in the menu bar and choose **设置…** (Settings). The top section controls style, shape, opacity, and color. To change a shortcut, click its button in the lower section and press the new key combination. Press `Esc` to cancel.

<p align="center"><img src="docs/settings.png" width="420" alt="The Screen Mask settings window in Chinese, with appearance controls above the three global shortcuts."></p>

## Installation and compatibility

The download is locally signed and has yet to be notarized by Apple. Gatekeeper may block it. Fullscreen behavior depends on your player.

[Build from source](docs/build.md) · [MIT license](LICENSE)

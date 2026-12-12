<p align="center"><img src="Resources/AppIcon.png" width="72" alt="Screen Mask 图标"></p>
<h1 align="center">Screen Mask</h1>
<p align="center">遮住中文字幕，保留英文。听不懂时按住 <kbd>⌃</kbd> <kbd>⇧</kbd> <kbd>2</kbd> 查看中文，松开就能继续练听力。</p>
<p align="center"><strong><a href="https://github.com/jackLin5999/screen-mask/releases/latest">下载 macOS 安装包</a></strong> · <a href="README.en.md">English</a><br>macOS 13+ · Apple 芯片和 Intel</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/subtitle-preview.jpg">
    <img src="docs/subtitle-demo.gif" alt="拖动遮挡条盖住中文字幕并锁定。按住中央白条查看中文，松开恢复遮挡。">
  </picture>
  <br><sub>操作示意 · 锁定后按住中央白条查看字幕，点击其他区域仍可操作播放器。</sub>
</p>

## 第一次使用

1. 打开下载的 DMG，把 **Screen Mask** 拖到「应用程序」并启动。
2. 首次启动就能编辑。拖动黑条盖住中文字幕，拖左右边缘调宽度，拖上下边缘调高度。
3. 按 `⌃⇧3` 锁定，或从菜单栏的字幕图标选择「锁定遮挡」。需要移动时，再按一次 `⌃⇧3`。

按住遮挡条正中央可查看字幕，松开鼠标就会恢复遮挡。锁定后，白条在刚锁定时和鼠标查看结束后各显示 3 秒。白条消失后，仍可按住同一位置查看。用快捷键查看时，白条会保持隐藏。

| 默认快捷键 | 操作 |
| --- | --- |
| `⌃⇧2` | 按住查看字幕，松开恢复遮挡 |
| `⌃⇧3` | 切换编辑和锁定 |
| `⌃⇧1` | 显示或隐藏遮挡 |

`⌃` 代表 Control，`⇧` 代表 Shift。三个全局快捷键都可以在「设置…」中更改。

## 纯色与马赛克

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/mosaic-preview.jpg">
    <img src="docs/mosaic-demo.gif" alt="左侧用纯色遮住中文，右侧的马赛克随中文字幕变化，两侧都保留英文。">
  </picture>
</p>

- **纯色**无需录屏权限。想完全遮住字幕，可以将不透明度设为 100%。
- **马赛克**随画面更新，需要录屏权限，画面在本机处理。

## 11 种形状，分别记住你的设置

拖动边缘可以单独调整宽高，双击遮挡层恢复标准比例。切换形状再切回来，位置、大小、样式、颜色和不透明度都会保留。

<details>
<summary>查看全部 11 种形状的纯色和马赛克效果</summary>

![默认字幕条、圆角矩形、正方形、圆形、椭圆、胶囊形、三角形、菱形、六边形、五角星和心形的遮挡效果](docs/shapes-preview.png)

</details>

<details>
<summary>查看拉宽、拉高和双击复原的操作示意</summary>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/shape-resize-preview.png">
    <img src="docs/shape-resize-demo.gif" alt="拖动圆形右侧和上方的手柄分别调整宽高，再双击恢复圆形。">
  </picture>
</p>

</details>

## 更改外观和快捷键

点击菜单栏的字幕图标，选择「设置…」。在上方选择样式、形状、颜色和不透明度。要更换快捷键，点击下方的组合键按钮，再按下新组合键。按 `Esc` 可取消录制。

<p align="center"><img src="docs/settings.png" width="420" alt="Screen Mask 设置窗口，上方调整遮挡外观，下方录制三个全局快捷键。"></p>

## 安装与兼容性

安装包使用本地签名，尚未经过 Apple 公证，Gatekeeper 可能会拦截。全屏时能否显示遮挡取决于播放器。

[从源码构建](docs/build.md) · [MIT 许可证](LICENSE)

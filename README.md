<p align="center"><img src="Resources/AppIcon.png" width="72" alt="Screen Mask 图标"></p>
<h1 align="center">Screen Mask</h1>
<p align="center">遮住中文字幕，保留英文。听不懂时按住查看，松开继续练听力。</p>
<p align="center"><strong><a href="https://github.com/jackLin5999/screen-mask/releases/latest">下载 macOS 安装包</a></strong> · <a href="README.en.md">English</a><br>macOS 13+ · Apple 芯片和 Intel</p>

![左侧显示中英双语字幕，右侧盖住中文字幕并保留英文](docs/subtitle-preview.jpg)

<p align="center"><sub>按住时查看双语字幕（左），松开后保留英文（右）。画面为示意。</sub></p>

## 纯色与马赛克

![同一字幕行的遮挡效果，左侧为黑色遮挡条，右侧为马赛克](docs/mosaic-preview.jpg)

左侧为纯色，右侧为马赛克。两种模式都可以只遮住一行字幕。

## 11 种可调整的形状

![同一夜景上对比黑色、自定义颜色和马赛克，并逐一展示 11 种形状的纯色和马赛克效果](docs/shapes-preview.png)

上方用同一个五角星比较黑色、自定义颜色和马赛克。下方每种形状左边是自定义纯色，右边是马赛克。可在设置里用色板选择纯色。

每种形状都支持纯色和马赛克，并单独记住位置、大小、颜色和不透明度。

### 每种形状都能拉伸

![圆形和五角星的原始比例、横向拉宽和纵向拉高示意](docs/shape-resize-preview.png)

拖左右手柄只改宽度，拖上下手柄只改高度。双击可恢复标准比例。

## 开始使用

1. 下载并打开 DMG，将 **Screen Mask** 拖到「应用程序」。
2. 启动后，在菜单栏的字幕图标中选择「编辑遮挡」，拖动遮挡层盖住想隐藏的字幕行。
3. 选择「锁定遮挡」，继续用鼠标操作播放器。

安装包使用本地签名，尚未经过 Apple 公证，Gatekeeper 可能会拦截。

| 操作 | 默认快捷键 |
| --- | --- |
| 显示或隐藏遮挡 | `⌃⇧1` |
| 按住临时查看 | `⌃⇧2` |
| 切换编辑或锁定 | `⌃⇧3` |

纯色无需录屏权限。马赛克需要该权限，画面在本机处理。全屏覆盖效果取决于播放器。

[从源码构建](docs/build.md) · [MIT 许可证](LICENSE)

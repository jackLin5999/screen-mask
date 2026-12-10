<p align="center"><img src="Resources/AppIcon.png" width="96" alt="Screen Mask 图标"></p>

# Screen Mask

简体中文 · [English](README.en.md)

用菜单栏浮窗遮住一行字幕，保留另一行。适合看双语字幕时练听力，也能遮挡屏幕上的其他区域。

**macOS 13 Ventura 或更新版本 · Apple 芯片和 Intel**

## 安装

从 [GitHub Releases](https://github.com/jackLin5999/screen-mask/releases/latest) 下载 DMG，打开后将 **Screen Mask** 拖入「应用程序」。启动后，从菜单栏的字幕图标操作。

此安装包使用本地签名，未经过 Apple 公证。其他 Mac 上可能会被 Gatekeeper 拦截。

## 使用

- **移动和缩放**。拖动遮挡区定位，拖动边缘或四角调大小。双击恢复形状的标准比例。
- **临时查看**。按住中央白色按钮或快捷键，松开后恢复遮挡。锁定时可以直接操作下方播放器。
- **自定义**。在设置里选择纯色或马赛克，调整形状、颜色和不透明度。每种形状单独记住设置，重开时恢复上次使用的状态。

| 操作 | 默认快捷键 |
| --- | --- |
| 显示或隐藏遮挡 | `⌃⇧1` |
| 按住临时查看 | `⌃⇧2` |
| 切换编辑或锁定 | `⌃⇧3` |

全屏覆盖取决于播放器的窗口模式。纯色遮挡无需录屏权限，马赛克需要录屏权限，仅在本机内存中处理遮挡区画面。

## 构建

安装 Xcode Command Line Tools 后，在项目目录运行以下命令。

```sh
./Scripts/build.sh
./Scripts/test.sh
```

应用位于 `build/Screen Mask.app`。

## 许可证

[MIT](LICENSE)

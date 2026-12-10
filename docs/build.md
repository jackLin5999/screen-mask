# 从源码构建 · Build from source

[简体中文 README](../README.md) · [English README](../README.en.md)

安装 Xcode Command Line Tools 后，在仓库根目录运行以下命令。

Install the Xcode Command Line Tools, then run these commands from the repository root.

```sh
./Scripts/build.sh
./Scripts/test.sh
```

应用位于 `build/Screen Mask.app`。可通过 `SCREEN_MASK_SIGN_IDENTITY` 指定签名身份。

The app is written to `build/Screen Mask.app`. Set `SCREEN_MASK_SIGN_IDENTITY` to select a signing identity.

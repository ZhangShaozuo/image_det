# 鸿蒙真机部署教程

本教程以 Windows 和 USB 真机调试为例。工程使用 HarmonyOS 5.1.0（API 18）及以上，包含 ArkTS 界面、C++ 扫描代码和已训练的模型权重。测试手机需要支持 API 18 或更高版本。构建 HAP 无需安装 Python 或重新训练模型。

## 1. 下载代码并打开鸿蒙工程

在 PowerShell 执行：

```powershell
git clone https://github.com/ZhangShaozuo/image_det.git
cd image_det
```

在 DevEco Studio 选择 **File → Open**，打开克隆目录里的 `image_det/hap`。该目录下应有 `build-profile.json5`、`AppScope` 和 `entry`。等项目同步结束。若 IDE 提示缺少 SDK，按提示安装支持 API 18 或更高版本的 HarmonyOS SDK。

- [HarmonyOS 5.1.0 版本说明](https://developer.huawei.com/consumer/en/doc/harmonyos-releases/overview-510/)

## 2. 连接手机并配置调试签名

1. 手机上进入 **设置 → 关于本机**，连续点击「版本号」七次，按提示开启开发者选项。如果已开启，直接进入下一步。
2. 用支持数据传输的 USB 线连接电脑。在手机 **设置 → 系统 → 开发者选项** 打开「USB 调试」，并在授权弹窗中点「允许」。
3. 在 DevEco Studio 的设备列表确认手机出现。在 **File → Project Structure → Project → Signing Configs** 中勾选 **Automatically generate signature**。如果界面显示 **Support HarmonyOS**，一并勾选，按提示登录华为账号并应用配置。
4. 顶部选择 `entry` 运行配置和当前手机，点击 **Run**，或者在 Windows 按 **Shift+F10**。DevEco Studio 会编译、签名、安装并打开「图片号码检测」。

自动签名会在本机生成调试材料，并可能更新 `hap/build-profile.json5`。这些本机签名配置和证书留在本地。

- [华为真机运行指南](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V14/ide-run-device-V14/)
- [华为应用签名指南](https://developer.huawei.com/consumer/en/doc/harmonyos-guides-V5/ide-signing-V5/)

## 3. 验证检测和耗时

1. 打开应用后直接查看公开样图，也可切到「合成对照」。点「检测这张」或「开始全部检测」。页面保留每张图的检测开始时刻，并先展示原生快速命中。
2. 快速阶段结束后，应用只对未命中的图片调用端侧 OCR。页面显示单张的快速耗时、复查耗时、解码时间，以及整批快速检测和整批结束时间。单张阶段时间不含排队，OCR 初始化单列。原生命中的框定位数字区域，OCR 命中的框对应识别出的文字行。
3. 当前原生仍会漏检街景招租广告。用这张图、小字页脚和 9 张全无号码的图片分别检查复查覆盖与最慢批次。公开样图的来源、文件处理和两版原生测量见[公开图片测试](PUBLIC_IMAGES.md)。
4. 点「模拟发送」，弹窗列出疑似含手机号和检测未完成的图片。Core Vision Kit 不可用、解码失败或复查失败时，快速未命中的结果显示「复查未完成」。华为当前将 Core Vision Kit 的支持地区列为中国大陆。

## 4. 导出签名 HAP 或通过命令行安装

在配置签名后，选 **Build → Build Hap(s)/APP(s) → Build Hap(s)**。默认产品的产物可在 `hap/entry/build/default/outputs/default/` 下查找。安装时选择名字以 `-signed.hap` 结尾的文件。

如果已把 `ohpm` 和 `hvigorw` 加到 PATH，也可在项目根目录运行：

```powershell
cd hap
ohpm install --all
hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
Get-ChildItem .\entry\build -Recurse -Filter "*-signed.hap"
```

在能找到 `hdc` 的终端中，可对已连接且在签名范围内的测试手机安装：

```powershell
hdc list targets
hdc install "C:\path\to\your-signed.hap"
```

把最后一条命令里的路径换成实际的签名产物路径。`hdc` 由 HarmonyOS SDK 提供，DevEco Studio 的终端中可执行 `where.exe hdc` 查看位置。

- [华为构建 HAP 指南](https://developer.huawei.com/consumer/cn/doc/App/agc-help-internal-test-build-app-0000002295372093/)
- [华为 DevEco 命令行构建](https://developer.huawei.com/consumer/cn/doc/doccenter-deveco-studio/ide-command-line-building-app/)
- [华为 hdc 指南](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/hdc/)

## 常见问题

| 现象 | 检查 |
| --- | --- |
| 显示 No device 或 `hdc list targets` 为空 | 检查手机开发者选项、USB 调试授权和数据线。 |
| 生成的文件只有 unsigned HAP | 确认选中的构建产品已关联本机调试签名，再重新构建。 |
| 已有 signed HAP，但安装报签名验证失败 | 核对签名配置是否覆盖当前这台手机。连接该机后重新配置调试签名并重新构建。 |
| 项目同步或编译报 SDK 缺失 | 首先确认打开的是 `hap/`，并检查 DevEco Studio 关联的 HarmonyOS SDK 和 API 版本。 |
| 样图能命中，实际照片显示「未检出手机号」 | 原型在极小字、模糊和复杂场景下可能漏检。保留原图及测试结果，以便对照评估。 |

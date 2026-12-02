# 图片手机号发送前检测

鸿蒙端侧原型。批量选择最多 9 张相册图片，在本机逐张检测疑似中国大陆手机号码。页面展示每张图片和整批用时。点击「模拟发送」，有疑似发现或未完成项时显示对应图片。演练不发送图片，也不保存号码。

快速检测先扫描所有已选图，命中项立即显示。未命中项随后使用鸿蒙 Core Vision Kit 的端侧 OCR 复查。页面分开显示两阶段及整批耗时。系统能力不可用时，快速未命中项标为复查未完成。[公开样图两版实测](PUBLIC_IMAGES.md)

## 训练与推理

1. 根据多种字体合成数字和干扰字符，加入旋转、模糊、粗细及采样变化。
2. 训练一个 40 单元隐层的数字分类器，识别 0–9 或「其他」。训练集为 28,000 个字形，验证集为 4,500 个未见字体的合成字形。9,171 个 FP32 参数占约 35.8 KiB。分类器权重直接编译到 C++ 库。
3. 检测时用局部亮度对比寻找字形，按相近高度和位置组行。短行直接跳过，只有可能组成长数字串的区域才调用分类器。根据 11 位长度和宽松的中国大陆手机号前缀判断，可处理部分空格、连字符和 +86 写法。相邻号码只有出现明显的视觉间隔才作为不同数字串处理。符合形状的其他编号也可能触发提示。
4. 鸿蒙通过 Image Kit 降采样解码，普通图长边最多 1536 像素，超长图使用重叠分块。在原生异步任务中扫描，返回命中状态，不向应用界面暴露号码本身。对于动图只扫首帧，未命中时提示检测未完成。

## Linux 复现

建议使用 Python 3.12、G++ 和 DejaVu、Liberation、Nimbus、Noto CJK 等字体。字体由本机提供，训练用字体和留出用字体由 `training/train.py` 定义。Ubuntu 可安装 `g++ fonts-dejavu fonts-liberation fonts-urw-base35 fonts-noto-cjk fonts-noto-core`。

```bash
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python training/train.py
python training/evaluate.py
```

训练更新 `training/model.npz` 和 HAP 原生模块的 `model_weights.h`。已附带这两份权重，打包 HAP 不需要 Python。记录的训练环境为 NumPy 2.3.5、Pillow 13.0.0、scikit-learn 1.8.0。

评估脚本编译与 HAP 共用的 C++ 扫描核心。默认按 4 类合成场景各生成 100 张样本，每类一半有符合格式的号码。可用 `--sample-images` 导出样图。也可用本地标注测试自己的图片，路径相对清单文件。

```json
[
  {"path":"photo-with-number.png","present":true},
  {"path":"photo-without-number.png","present":false}
]
```

```bash
python training/evaluate.py --manifest local-labels.json --output local-metrics.json
```

本地清单评估对图片统一按长边 1536 像素降采样，未复现 HAP 的超长图分块、相册读取和图像解码耗时。

## 在手机上运行

在 DevEco Studio 中打开本仓库的 `hap/` 目录，连接测试手机并配置调试签名，再运行 `entry` 模块。模型权重已经随源码提供。克隆、编译、安装和验收的详细步骤见[鸿蒙真机部署教程](DEPLOYMENT.md)。

接入已有应用时，可以复用 `ImageScan.ets` 和 C++ 原生模块，在应用自己的发送函数之前调用。应用负责把检查结果与最终附件对齐，包括裁剪、替换和重新选择之后的图片。此工程演示附件检查及提示，不包含其他应用的发送流程。

## 验证范围

`training/glyph_metrics.json` 和 `training/image_metrics.json` 是随附测量结果。图片评估为 Linux 上的原生核心测试，计时从已经解码的 RGBA 字节开始，包含字形检测和模型推理。手机端还要计入读取、解码、像素拷贝和界面开销。没有 HarmonyOS SDK 和可用测试手机的环境只验证到原生扫描核心，未生成已签名 HAP，也未在真机上验证。

模型仅用合成字形训练。当前适合验证端侧速度和清晰印刷体的效果。极小字、明显旋转、模糊、手写和复杂背景需要单独评估，未检出代表快速检查没有发现。真实数据和真机延迟仍需验证。

- [华为 Image Kit 解码 API](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/arkts-apis-image-i/)
- [华为 DevEco CLI 构建](https://developer.huawei.com/consumer/cn/doc/doccenter-deveco-studio/ide-command-line-building-app/)

# 公开图片测试

这些图片来自 Wikimedia Commons。街景和招牌来自实际拍摄，文件类包含公开证件样张、空白表单和发票样例，聊天类是公开的应用界面示例。每张图按肉眼检查的内容标注。随包图片 为实际检测输入，尺寸与来源页可能不同。

这组图片用于功能验收和问题定位。两张餐馆样图来自同一张照片，用于对比完整门面与局部裁切。局部裁切是单独的测试输入，扫描器不会自动从全图生成它。

## 两版快速检测实测

在同一台 Linux 主机交错运行两版 C++ 扫描核心。每张每版预热 4 次，取随后 20 次的中位数。计时从已解码的 RGBA 像素开始。新版原生快速阶段在 4 个含手机号的输入中检出 3 个，5 个无手机号输入均未触发。4 个正样本输入包括一个同源的局部裁切。

| 样图 | 标注 | 旧版原生 | 新版原生 | 作者及授权 | 处理及图源 |
| --- | --- | ---: | ---: | --- | --- |
| 快餐店招牌 | 含手机号 | 漏检 · 5.82 ms | 检出 · 5.79 ms | JMUAIANWNC 3366688 · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 裁切招牌及门面上半部，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:SZ_%E6%B7%B1%E5%9C%B3_Shenzhen_%E5%AF%B6%E5%AE%89%E5%8D%80_BaoAn_%E9%87%8D%E6%85%B6%E8%B7%AF_Chongqing_Road_%E7%BE%8E%E5%91%B3%E5%9C%92_Meiwei_Yuan_Chinese_Fast_Food_Restaurants_August_2023_Px3.jpg) |
| 餐馆门面 | 含手机号 | 漏检 · 8.11 ms | 检出 · 7.68 ms | N509FZ · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 裁切目标门面，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Bajing_Restaurant_%2820180804152430%29.jpg) |
| 餐馆手机号局部裁切 | 含手机号 | 检出 · 0.38 ms | 检出 · 0.39 ms | N509FZ · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 从本项目门面图继续裁取手机号所在区域，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Bajing_Restaurant_%2820180804152430%29.jpg) |
| 街景招租广告 | 含手机号 | 漏检 · 9.51 ms | 漏检 · 8.44 ms | oomlout · [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0) | 裁切楼体广告与街景上部，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:HQBS-B04-STREET-00-02_%2813195068604%29.jpg) |
| 居民身份证公开样张 | 无手机号 | 未触发 · 5.22 ms | 未触发 · 5.55 ms | People's Republic of China · [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | 保留画面，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:The_People%27s_Republic_of_China_resident_identity_card_%28SAMPLE%29_front.png) |
| 海关健康申明卡 | 无手机号 | 未触发 · 3.96 ms | 未触发 · 3.68 ms | 中华人民共和国海关总署 (China Customs) · PD-PRC-exempt | 保留画面，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Health_Declaration_Card_of_China_%28January_2020%29.jpg) |
| 广东电子发票公开样例 | 无手机号 | 未触发 · 8.13 ms | 未触发 · 7.94 ms | Supraios · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 遮盖二维码，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Standard_Fapiao.jpg) |
| 微信聊天界面公开示例 | 无手机号 | 未触发 · 7.15 ms | 未触发 · 7.86 ms | Anubhab91 · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 遮盖会话标题，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:WeChat_%28screenshot_on_Android_device%29_chat_example.jpg) |
| 图书馆服务牌 | 无手机号 | 未触发 · 7.62 ms | 未触发 · 7.88 ms | HiSpeedSZ 2023 ZHEN · [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | 裁切左侧开放时间与服务电话，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:SZ_%E6%B7%B1%E5%9C%B3_Shenzhen_%E9%B9%BD%E7%94%B0%E5%8D%80_Yantian_%E9%B9%BD%E6%A2%85%E8%B7%AF_Yanmei_Road_%E6%98%A5%E5%A4%A9%E6%B5%B7%E5%9C%96%E6%9B%B8%E9%A4%A8_Chun_Tian_Hai_Library_blue_building_facade_December_2023_R12S_05.jpg) |

新版 HAP 先对全部已选图片做快速扫描，再逐张复查未命中项。复查使用鸿蒙 Core Vision Kit 的端侧 OCR，并通过重新解码保留更多小字细节。页面分别显示两阶段的时间和结果。上述 Linux 表格仅测量 C++，无法据此推算鸿蒙 OCR 的召回率或耗时。招租广告在新版原生阶段仍漏检。

可在仓库根目录运行以下命令复测。样图原版权和对应许可见上表，改动后的图片沿用其相应许可。

```bash
python training/evaluate.py --manifest training/public_images.json --output public-image-metrics.json
```

合成对照保留了完整号码、证件号和极小字测试。手机中可在「公开样图」「合成对照」间切换，再选择单张或整批检测。

## 合成图复测

在此前的 400 张合成图上，新版原生结果检出 149/200 张含号图片，旧版检出 130/200 张。另用种子 190421 生成 400 张同分布图，检出由 133/200 提升到 146/200，两版在 200 张负样本上均未触发。新种子测试中，预解码原生扫描 P95 约从 9.0 ms 变化到 10.0 ms。这些合成数据只有印刷字形、有限背景和噪声，实拍覆盖仍需继续验证。

- [Core Vision Kit 官方可用地区与识别约束](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/core-vision-introduction/)

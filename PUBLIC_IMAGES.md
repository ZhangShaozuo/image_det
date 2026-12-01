# 公开图片测试

这些图片来自 Wikimedia Commons。街景和招牌来自实际拍摄，文件类包含公开证件样张、空白表单和发票样例，聊天类是公开的应用界面示例。每张图按肉眼检查的内容标注。随包图片 为实际检测输入，尺寸与来源页可能不同。

这组图片用于功能验收和问题定位。两张餐馆样图来自同一张照片，用于对比完整门面与局部裁切。局部裁切是单独的测试输入，扫描器不会自动从全图生成它。

## 实测与出处

在 Linux 上调用和 HAP 相同的 C++ 扫描核心。每张执行 16 次，丢弃前两次后计算中位数。计时从已解码的 RGBA 像素开始，涵盖找字形和数字分类。HAP 页面还会显示设备实际的解码和总耗时。

| 样图 | 标注 | 原生结果 | 中位耗时 | 作者及授权 | 处理及图源 |
| --- | --- | --- | ---: | --- | --- |
| 快餐店招牌 | 含手机号 | 漏检 | 6.27 ms | JMUAIANWNC 3366688 · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 裁切招牌及门面上半部，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:SZ_%E6%B7%B1%E5%9C%B3_Shenzhen_%E5%AF%B6%E5%AE%89%E5%8D%80_BaoAn_%E9%87%8D%E6%85%B6%E8%B7%AF_Chongqing_Road_%E7%BE%8E%E5%91%B3%E5%9C%92_Meiwei_Yuan_Chinese_Fast_Food_Restaurants_August_2023_Px3.jpg) |
| 餐馆门面 | 含手机号 | 漏检 | 8.59 ms | N509FZ · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 裁切目标门面，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Bajing_Restaurant_%2820180804152430%29.jpg) |
| 餐馆手机号局部裁切 | 含手机号 | 检出 | 0.41 ms | N509FZ · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 从本项目门面图继续裁取手机号所在区域，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Bajing_Restaurant_%2820180804152430%29.jpg) |
| 街景招租广告 | 含手机号 | 漏检 | 9.63 ms | oomlout · [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0) | 裁切楼体广告与街景上部，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:HQBS-B04-STREET-00-02_%2813195068604%29.jpg) |
| 居民身份证公开样张 | 无手机号 | 未触发 | 5.36 ms | People's Republic of China · [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | 保留画面，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:The_People%27s_Republic_of_China_resident_identity_card_%28SAMPLE%29_front.png) |
| 海关健康申明卡 | 无手机号 | 未触发 | 3.99 ms | 中华人民共和国海关总署 (China Customs) · PD-PRC-exempt | 保留画面，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Health_Declaration_Card_of_China_%28January_2020%29.jpg) |
| 广东电子发票公开样例 | 无手机号 | 未触发 | 8.61 ms | Supraios · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 遮盖二维码，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:Standard_Fapiao.jpg) |
| 微信聊天界面公开示例 | 无手机号 | 未触发 | 7.67 ms | Anubhab91 · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 遮盖会话标题，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:WeChat_%28screenshot_on_Android_device%29_chat_example.jpg) |
| 图书馆服务牌 | 无手机号 | 未触发 | 7.97 ms | HiSpeedSZ 2023 ZHEN · [CC0](http://creativecommons.org/publicdomain/zero/1.0/deed.en) | 裁切左侧开放时间与服务电话，缩放或转码。[来源](https://commons.wikimedia.org/wiki/File:SZ_%E6%B7%B1%E5%9C%B3_Shenzhen_%E9%B9%BD%E7%94%B0%E5%8D%80_Yantian_%E9%B9%BD%E6%A2%85%E8%B7%AF_Yanmei_Road_%E6%98%A5%E5%A4%A9%E6%B5%B7%E5%9C%96%E6%9B%B8%E9%A4%A8_Chun_Tian_Hai_Library_blue_building_facade_December_2023_R12S_05.jpg) |

可在仓库根目录运行以下命令复测。样图原版权和对应许可见上表，改动后的图片沿用其相应许可。

```bash
python training/evaluate.py --manifest training/public_images.json --output public-image-metrics.json
```

合成对照保留了完整号码、证件号和极小字测试。手机中可在「公开样图」「合成对照」间切换，再选择单张或整批检测。

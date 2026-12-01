export class ImageCredit {
  author: string;
  license: string;
  sourceUrl: string;

  constructor(author: string, license: string, sourceUrl: string) {
    this.author = author;
    this.license = license;
    this.sourceUrl = sourceUrl;
  }
}

export class SampleCase {
  title: string;
  file: string;
  source: Resource;
  width: number;
  height: number;
  hasPhone: boolean;
  detail: string;
  credit?: ImageCredit;

  constructor(title: string, file: string, source: Resource, width: number, height: number,
    hasPhone: boolean, detail: string, credit?: ImageCredit) {
    this.title = title;
    this.file = file;
    this.source = source;
    this.width = width;
    this.height = height;
    this.hasPhone = hasPhone;
    this.detail = detail;
    this.credit = credit;
  }
}

export function syntheticSamples(): SampleCase[] {
  return [
    new SampleCase("身份证复印件", "scene-id.png", $rawfile("scene-id.png"),
      640, 400, false, "只有证件号码，验证长数字串是否误报。"),
    new SampleCase("身份证复印件和备注", "scene-id-note.png", $rawfile("scene-id-note.png"),
      640, 540, true, "手机号在复印件下方的交接备注里。"),
    new SampleCase("报名表", "scene-form.png", $rawfile("scene-form.png"),
      640, 585, true, "联系手机字段用连字符分隔数字。"),
    new SampleCase("聊天截图", "scene-chat.png", $rawfile("scene-chat.png"),
      640, 610, true, "对话气泡内有一串连续的手机号。"),
    new SampleCase("订单收据", "scene-receipt.png", $rawfile("scene-receipt.png"),
      640, 625, false, "订单号以手机号形状开头，整串是订单编号。"),
    new SampleCase("活动须知小字", "scene-small-text.png", $rawfile("scene-small-text.png"),
      640, 760, true, "页脚的小字手机号用于观察快速扫描的漏检。")
  ];
}

export function publicSamples(): SampleCase[] {
  return [
    new SampleCase("快餐店招牌", "public-takeout.jpg", $rawfile("public-takeout.jpg"),
      1120, 484, true, "招牌下方有公开的订餐手机号。",
      new ImageCredit("JMUAIANWNC 3366688", "CC BY-SA 4.0",
        "https://commons.wikimedia.org/wiki/File:SZ_%E6%B7%B1%E5%9C%B3_Shenzhen_%E5%AF%B6%E5%AE%89%E5%8D%80_BaoAn_%E9%87%8D%E6%85%B6%E8%B7%AF_Chongqing_Road_%E7%BE%8E%E5%91%B3%E5%9C%92_Meiwei_Yuan_Chinese_Fast_Food_Restaurants_August_2023_Px3.jpg")),
    new SampleCase("餐馆门面", "public-restaurant.jpg", $rawfile("public-restaurant.jpg"),
      1120, 677, true, "用于测试门面广告中并列的短号和手机号。",
      new ImageCredit("N509FZ", "CC BY-SA 4.0",
        "https://commons.wikimedia.org/wiki/File:Bajing_Restaurant_%2820180804152430%29.jpg")),
    new SampleCase("餐馆手机号局部裁切", "public-restaurant-crop.png", $rawfile("public-restaurant-crop.png"),
      267, 124, true, "上一张餐馆门面的同一手机号，裁去左侧短号和其余招牌文字。",
      new ImageCredit("N509FZ", "CC BY-SA 4.0",
        "https://commons.wikimedia.org/wiki/File:Bajing_Restaurant_%2820180804152430%29.jpg")),
    new SampleCase("街景招租广告", "public-street-ad.jpg", $rawfile("public-street-ad.jpg"),
      1120, 680, true, "建筑外墙的公开广告含手机号，拍摄角度有倾斜。",
      new ImageCredit("oomlout", "CC BY-SA 2.0",
        "https://commons.wikimedia.org/wiki/File:HQBS-B04-STREET-00-02_%2813195068604%29.jpg")),
    new SampleCase("居民身份证公开样张", "public-id.jpg", $rawfile("public-id.jpg"),
      1019, 644, false, "公开样张，展示的是带占位字符的身份号码。",
      new ImageCredit("People's Republic of China", "CC0",
        "https://commons.wikimedia.org/wiki/File:The_People%27s_Republic_of_China_resident_identity_card_%28SAMPLE%29_front.png")),
    new SampleCase("海关健康申明卡", "public-form.jpg", $rawfile("public-form.jpg"),
      600, 576, false, "公开空白表单，包含「境内有效手机号」字段。",
      new ImageCredit("中华人民共和国海关总署 (China Customs)", "PD-PRC-exempt",
        "https://commons.wikimedia.org/wiki/File:Health_Declaration_Card_of_China_%28January_2020%29.jpg")),
    new SampleCase("广东电子发票公开样例", "public-invoice.jpg", $rawfile("public-invoice.jpg"),
      1120, 712, false, "保留发票编号、金额等数字，遮盖二维码。",
      new ImageCredit("Supraios", "CC BY-SA 4.0",
        "https://commons.wikimedia.org/wiki/File:Standard_Fapiao.jpg")),
    new SampleCase("微信聊天界面公开示例", "public-chat.jpg", $rawfile("public-chat.jpg"),
      901, 1120, false, "真实应用界面截图，遮盖会话标题。",
      new ImageCredit("Anubhab91", "CC BY-SA 4.0",
        "https://commons.wikimedia.org/wiki/File:WeChat_%28screenshot_on_Android_device%29_chat_example.jpg")),
    new SampleCase("图书馆服务牌", "public-library.jpg", $rawfile("public-library.jpg"),
      731, 1120, false, "反光玻璃上的电话为带区号的固定电话。",
      new ImageCredit("HiSpeedSZ 2023 ZHEN", "CC0",
        "https://commons.wikimedia.org/wiki/File:SZ_%E6%B7%B1%E5%9C%B3_Shenzhen_%E9%B9%BD%E7%94%B0%E5%8D%80_Yantian_%E9%B9%BD%E6%A2%85%E8%B7%AF_Yanmei_Road_%E6%98%A5%E5%A4%A9%E6%B5%B7%E5%9C%96%E6%9B%B8%E9%A4%A8_Chun_Tian_Hai_Library_blue_building_facade_December_2023_R12S_05.jpg"))
  ];
}

import { common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { ImageScan, scanPhoto, scanSample } from './ImageScan';

import { publicSamples, SampleCase, syntheticSamples } from './SampleGallery';

class PhotoRow {
  id: string;
  title: string;
  uri: string;
  sample?: SampleCase;
  result?: ImageScan;
  startedAt: number = 0;
  elapsedMs: number = 0;
  failed: boolean = false;

  constructor(id: string, title: string, uri: string, sample?: SampleCase) {
    this.id = id;
    this.title = title;
    this.uri = uri;
    this.sample = sample;
  }
}

function galleryRows(showPublic: boolean): PhotoRow[] {
  const samples = showPublic ? publicSamples() : syntheticSamples();
  return samples.map((sample: SampleCase) => new PhotoRow(sample.file, sample.title, '', sample));
}

@Entry
@Component
struct Index {
  @State rows: PhotoRow[] = galleryRows(true);
  @State working: boolean = false;
  @State choosing: boolean = false;
  @State activeId: string = '';
  @State batchMs: number = -1;
  @State message: string = '';

  private async choose(): Promise<void> {
    this.choosing = true;
    try {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 9;
      const selection = await new photoAccessHelper.PhotoViewPicker().select(options);
      if (selection.photoUris.length > 0) {
        this.rows = selection.photoUris.map((uri: string, index: number) =>
          new PhotoRow('photo-' + index, '第 ' + (index + 1) + ' 张图片', uri));
        this.batchMs = -1;
        this.message = '';
      }
    } catch {
      this.message = '没有读取到选图结果。';
    } finally {
      this.choosing = false;
    }
  }

  private showSamples(showPublic: boolean): void {
    this.rows = galleryRows(showPublic);
    this.batchMs = -1;
    this.message = '';
  }

  private async openSource(url: string): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await context.openLink(url);
    } catch {
      this.message = '未能打开来源网页。';
    }
  }

  private async runScan(index?: number): Promise<void> {
    if (this.working || this.choosing || this.rows.length === 0) {
      return;
    }
    const rows = this.rows.slice();
    this.working = true;
    this.batchMs = -1;
    this.message = '';
    const batchStart = Date.now();
    const context = getContext(this) as common.UIAbilityContext;
    const first = index === undefined ? 0 : index;
    const end = index === undefined ? rows.length : index + 1;
    try {
      for (let i = first; i < end; i++) {
        const row = rows[i];
        const pending = new PhotoRow(row.id, row.title, row.uri, row.sample);
        pending.startedAt = Date.now();
        rows[i] = pending;
        this.activeId = row.id;
        this.rows = rows.slice();

        const update = new PhotoRow(row.id, row.title, row.uri, row.sample);
        update.startedAt = pending.startedAt;
        try {
          if (row.sample !== undefined) {
            const bytes = await context.resourceManager.getRawFileContent(row.sample.file);
            update.result = await scanSample(bytes);
          } else {
            update.result = await scanPhoto(row.uri);
          }
        } catch {
          update.failed = true;
        }
        update.elapsedMs = Date.now() - update.startedAt;
        rows[i] = update;
        this.rows = rows.slice();
      }
    } finally {
      if (index === undefined) {
        this.batchMs = Date.now() - batchStart;
      }
      this.activeId = '';
      this.working = false;
    }
  }

  private status(row: PhotoRow): string {
    if (row.failed) {
      return '无法读取或识别';
    }
    const result = row.result;
    if (result === undefined) {
      return this.activeId === row.id ? '正在检测…' : '待检测';
    }
    if (result.found) {
      return '可能含手机号';
    }
    return result.checked ? '未检出手机号' : '检测未完成';
  }

  private timingText(row: PhotoRow): string {
    const result = row.result;
    if (result === undefined) {
      return row.failed ? '耗时 ' + row.elapsedMs + ' ms' : '';
    }
    return '总计 ' + row.elapsedMs + ' ms · 解码 ' + result.decodeMs +
      ' ms · 原生扫描 ' + result.scanMs.toFixed(1) + ' ms';
  }

  private startText(startedAt: number): string {
    const start = new Date(startedAt);
    return '开始于 ' + start.getHours().toString().padStart(2, '0') + ':' +
      start.getMinutes().toString().padStart(2, '0') + ':' +
      start.getSeconds().toString().padStart(2, '0') + '.' +
      start.getMilliseconds().toString().padStart(3, '0');
  }

  private sampleOutcome(row: PhotoRow): string {
    const sample = row.sample;
    const result = row.result;
    if (sample === undefined || result === undefined || (!result.found && !result.checked)) {
      return '';
    }
    if (sample.hasPhone === result.found) {
      return '与样图标注一致';
    }
    return sample.hasPhone ? '漏检：样图里有手机号' : '误报：样图里没有手机号';
  }

  private percent(value: number): string {
    return (value * 100).toFixed(3) + '%';
  }

  private simulateSend(): void {
    const flagged: string[] = [];
    const incomplete: string[] = [];
    this.rows.forEach((row: PhotoRow): void => {
      const result = row.result;
      if (result?.found) {
        flagged.push(row.title);
      } else if (result === undefined || !result.checked) {
        incomplete.push(row.title);
      }
    });
    if (flagged.length === 0 && incomplete.length === 0) {
      this.message = '发送前检查完成，本次为发送演练。';
      return;
    }
    let summary = '';
    if (flagged.length > 0) {
      summary += flagged.join('、') + '可能含手机号。';
    }
    if (incomplete.length > 0) {
      summary += incomplete.join('、') + '的检测未完成。';
    }
    AlertDialog.show({
      title: '请检查选中的图片',
      message: summary,
      primaryButton: { value: '返回查看', action: () => { this.message = '已返回检查结果。'; } },
      secondaryButton: { value: '继续演练', action: () => { this.message = '已确认，本次为发送演练。'; } },
      cancel: () => { this.message = '已取消发送演练。'; }
    });
  }

  @Builder
  sampleImage(row: PhotoRow) {
    if (row.sample !== undefined) {
      Stack({ alignContent: Alignment.TopStart }) {
        Image(row.sample.source)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .accessibilityText(row.title)
        if (row.result?.hit !== undefined) {
          Row()
            .width(this.percent(row.result.hit.width))
            .height(this.percent(row.result.hit.height))
            .border({ width: 2, color: '#C2410C', radius: 2 })
            .position({ x: this.percent(row.result.hit.left), y: this.percent(row.result.hit.top) })
        }
      }
      .width('100%')
      .aspectRatio(row.sample.width / row.sample.height)
      .borderRadius(10)
      .clip(true)
    }
  }

  @Builder
  photoCard(row: PhotoRow, index: number) {
    Column({ space: 8 }) {
      Text(row.title).fontSize(18).fontWeight(FontWeight.Bold).fontColor('#15203A')
      if (row.sample !== undefined) {
        this.sampleImage(row)
        Text((row.sample.hasPhone ? '含手机号' : '无手机号') + ' · ' + row.sample.detail)
          .fontSize(13).fontColor('#485672')
        if (row.sample.credit !== undefined) {
          Row({ space: 6 }) {
            Text(row.sample.credit.author + ' · ' + row.sample.credit.license)
              .fontSize(12)
              .fontColor('#485672')
              .layoutWeight(1)
            Button('图源')
              .fontSize(12)
              .fontColor('#1C42AA')
              .backgroundColor('#EDF2FF')
              .height(30)
              .enabled(!this.working && !this.choosing)
              .onClick((): void => {
                const sourceUrl = row.sample?.credit?.sourceUrl;
                if (sourceUrl !== undefined) {
                  this.openSource(sourceUrl);
                }
              })
          }
          .width('100%')
        }
      } else {
        Image(row.uri)
          .width('100%')
          .height(240)
          .objectFit(ImageFit.Contain)
          .accessibilityText(row.title)
      }
      Row({ space: 8 }) {
        Text(this.status(row))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(row.result?.found || row.failed ? '#9A3412' : '#263853')
          .layoutWeight(1)
        Button(row.startedAt === 0 ? '检测这张' : '重新检测')
          .fontSize(14)
          .backgroundColor('#E5EDFF')
          .fontColor('#1C42AA')
          .enabled(!this.working && !this.choosing)
          .onClick((): void => { this.runScan(index); })
      }
      .width('100%')
      if (row.startedAt > 0) {
        Text(this.startText(row.startedAt)).fontSize(13).fontColor('#485672')
      }
      if (row.result !== undefined || row.failed) {
        Text(this.timingText(row)).fontSize(13).fontColor('#485672')
      }
      if (this.sampleOutcome(row).length > 0) {
        Text(this.sampleOutcome(row)).fontSize(13).fontColor('#485672')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(12)
    .backgroundColor('#FFFFFF')
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Text('图片号码检测')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#15203A')
          .width('100%')
        Text('查看原图后点「检测这张」或「开始全部检测」。')
          .fontSize(15)
          .fontColor('#485672')
          .width('100%')
        Row({ space: 10 }) {
          Button('公开样图')
            .backgroundColor('#E5EDFF')
            .fontColor('#1C42AA')
            .layoutWeight(1)
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.showSamples(true); })
          Button('合成对照')
            .backgroundColor('#E5EDFF')
            .fontColor('#1C42AA')
            .layoutWeight(1)
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.showSamples(false); })
          Button('选择图片')
            .backgroundColor('#E5EDFF')
            .fontColor('#1C42AA')
            .layoutWeight(1)
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.choose(); })
        }
        .width('100%')
        Row({ space: 10 }) {
          Button(this.working ? '正在检测…' : '开始全部检测')
            .backgroundColor('#1D4ED8')
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.runScan(); })
          Button('模拟发送')
            .backgroundColor('#E5EDFF')
            .fontColor('#1C42AA')
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.simulateSend(); })
        }
        .width('100%')
        if (this.batchMs >= 0) {
          Text('整批耗时 ' + this.batchMs + ' ms')
            .fontSize(14).fontColor('#485672').width('100%')
        }
        if (this.message.length > 0) {
          Text(this.message).fontSize(14).fontColor('#485672').width('100%')
        }
        ForEach(this.rows, (row: PhotoRow, index: number) => {
          this.photoCard(row, index)
        }, (row: PhotoRow): string =>
          row.id + ':' + row.startedAt + ':' + this.status(row) + ':' + row.elapsedMs)
      }
      .padding({ left: 16, right: 16, top: 20, bottom: 28 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F8FC')
  }
}

import { common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { ImageScan, initReview, releaseReview, scanPhoto, scanSample } from './ImageScan';

import { publicSamples, SampleCase, syntheticSamples } from './SampleGallery';

class PhotoRow {
  id: string;
  title: string;
  uri: string;
  sample?: SampleCase;
  fast?: ImageScan;
  review?: ImageScan;
  startedAt: number = 0;
  fastMs: number = 0;
  reviewMs: number = 0;
  fastFailed: boolean = false;
  reviewFailed: boolean = false;

  get result(): ImageScan | undefined {
    return this.review ?? this.fast;
  }

  withFastResult(): PhotoRow {
    const row = new PhotoRow(this.id, this.title, this.uri, this.sample);
    row.startedAt = this.startedAt;
    row.fast = this.fast;
    row.fastMs = this.fastMs;
    row.fastFailed = this.fastFailed;
    return row;
  }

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
  @State fastBatchMs: number = -1;
  @State reviewInitMs: number = -1;
  @State reviewing: boolean = false;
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
        this.resetTiming();
      }
    } catch {
      this.message = '没有读取到选图结果。';
    } finally {
      this.choosing = false;
    }
  }

  private showSamples(showPublic: boolean): void {
    this.rows = galleryRows(showPublic);
    this.resetTiming();
  }

  private resetTiming(): void {
    this.batchMs = -1;
    this.fastBatchMs = -1;
    this.reviewInitMs = -1;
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

  private async readRow(row: PhotoRow, context: common.UIAbilityContext, review: boolean): Promise<ImageScan> {
    if (row.sample !== undefined) {
      const bytes = await context.resourceManager.getRawFileContent(row.sample.file);
      return await scanSample(bytes, review);
    }
    return await scanPhoto(row.uri, review);
  }

  private publishRow(rows: PhotoRow[], index: number, row: PhotoRow): void {
    rows[index] = row;
    this.rows = rows.slice();
  }

  private async runScan(index?: number): Promise<void> {
    if (this.working || this.choosing || this.rows.length === 0) {
      return;
    }
    const rows = this.rows.slice();
    this.working = true;
    this.resetTiming();
    const batchStart = Date.now();
    const context = getContext(this) as common.UIAbilityContext;
    const first = index === undefined ? 0 : index;
    const end = index === undefined ? rows.length : index + 1;
    const pendingReview: number[] = [];
    let reviewReady = false;
    try {
      for (let i = first; i < end; i++) {
        const original = rows[i];
        const row = new PhotoRow(original.id, original.title, original.uri, original.sample);
        row.startedAt = Date.now();
        this.activeId = row.id;
        this.publishRow(rows, i, row.withFastResult());
        try {
          row.fast = await this.readRow(row, context, false);
        } catch {
          row.fastFailed = true;
        }
        row.fastMs = Date.now() - row.startedAt;
        if (row.fast?.found !== true) {
          pendingReview.push(i);
        }
        this.activeId = '';
        this.publishRow(rows, i, row);
      }
      if (index === undefined) {
        this.fastBatchMs = Date.now() - batchStart;
      }
      if (pendingReview.length === 0) {
        return;
      }

      this.reviewing = true;
      const setupStarted = Date.now();
      reviewReady = await initReview();
      this.reviewInitMs = Date.now() - setupStarted;
      if (!reviewReady) {
        this.message = '系统 OCR 不可用，快速未检出的图片仍需复查。';
      }
      for (const i of pendingReview) {
        const row = rows[i].withFastResult();
        if (reviewReady) {
          this.activeId = row.id;
          this.publishRow(rows, i, row.withFastResult());
          const reviewStarted = Date.now();
          try {
            row.review = await this.readRow(row, context, true);
          } catch {
            row.reviewFailed = true;
          }
          row.reviewMs = Date.now() - reviewStarted;
        } else {
          row.reviewFailed = true;
        }
        this.activeId = '';
        this.publishRow(rows, i, row);
      }
    } finally {
      if (reviewReady) {
        try {
          await releaseReview();
        } catch {
          if (this.message.length === 0) {
            this.message = 'OCR 资源释放出现异常。';
          }
        }
      }
      if (index === undefined) {
        this.batchMs = Date.now() - batchStart;
      }
      this.activeId = '';
      this.reviewing = false;
      this.working = false;
    }
  }

  private status(row: PhotoRow): string {
    if (this.activeId === row.id) {
      return this.reviewing ? '正在 OCR 复查…' : '正在快速检测…';
    }
    if (row.fast?.found === true) {
      return '快速检出疑似手机号';
    }
    if (row.review?.found === true) {
      return 'OCR 检出疑似手机号';
    }
    if (row.review?.checked === true) {
      return '复查未检出手机号';
    }
    if (row.review !== undefined || row.reviewFailed) {
      return '复查未完成';
    }
    if (row.startedAt > 0) {
      return row.fastFailed ? '快速检测失败，等待复查' : '快速未检出，等待复查';
    }
    return '待检测';
  }

  private timingText(row: PhotoRow): string {
    let text = '';
    if (row.fast !== undefined || row.fastFailed) {
      text = '快速 ' + row.fastMs + ' ms';
      if (row.fast !== undefined) {
        text += ' · 解码 ' + row.fast.decodeMs + ' ms · 原生 ' + row.fast.scanMs.toFixed(1) + ' ms';
      }
    }
    if (row.review !== undefined) {
      text += '\n复查 ' + row.reviewMs + ' ms · 解码 ' + row.review.decodeMs +
        ' ms · OCR ' + row.review.scanMs.toFixed(1) + ' ms';
    } else if (row.reviewFailed && row.reviewMs > 0) {
      text += '\n复查失败 · ' + row.reviewMs + ' ms';
    }
    return text;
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
    if (sample === undefined || result === undefined || (!result.found && row.review?.checked !== true)) {
      return '';
    }
    if (sample.hasPhone === result.found) {
      return '与样图标注一致';
    }
    return sample.hasPhone ? '漏检：样图里有手机号' : '误报：样图里没有手机号';
  }

  private detectedCount(): number {
    return this.rows.filter((row: PhotoRow): boolean => row.result?.found === true).length;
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
      } else if (row.review?.checked !== true) {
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
          .fontColor(row.result?.found || row.reviewFailed ? '#9A3412' : '#263853')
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
      if (this.timingText(row).length > 0) {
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
          Button(this.working ? (this.reviewing ? '正在复查…' : '快速检测中…') : '开始全部检测')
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
        if (this.detectedCount() > 0) {
          Text('已检出疑似手机号 ' + this.detectedCount() + ' 张')
            .fontSize(15).fontWeight(FontWeight.Medium).fontColor('#9A3412').width('100%')
        }
        if (this.fastBatchMs >= 0) {
          Text('整批快速检测 ' + this.fastBatchMs + ' ms')
            .fontSize(14).fontColor('#485672').width('100%')
        }
        if (this.reviewInitMs >= 0) {
          Text('OCR 初始化 ' + this.reviewInitMs + ' ms')
            .fontSize(14).fontColor('#485672').width('100%')
        }
        if (this.batchMs >= 0) {
          Text('整批结束耗时 ' + this.batchMs + ' ms')
            .fontSize(14).fontColor('#485672').width('100%')
        }
        if (this.message.length > 0) {
          Text(this.message).fontSize(14).fontColor('#485672').width('100%')
        }
        ForEach(this.rows, (row: PhotoRow, index: number) => {
          this.photoCard(row, index)
        }, (row: PhotoRow): string =>
          row.id + ':' + row.startedAt + ':' + this.status(row) + ':' + row.fastMs + ':' + row.reviewMs)
      }
      .padding({ left: 16, right: 16, top: 20, bottom: 28 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F8FC')
  }
}

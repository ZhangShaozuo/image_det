import { common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { ImageScan, scanPhoto, scanSample } from './ImageScan';

class PhotoRow {
  id: string;
  title: string;
  uri: string;
  sample: string;
  result?: ImageScan;
  failed: boolean = false;

  constructor(id: string, title: string, uri: string, sample: string = '') {
    this.id = id;
    this.title = title;
    this.uri = uri;
    this.sample = sample;
  }
}

@Entry
@Component
struct Index {
  @State rows: PhotoRow[] = [];
  @State working: boolean = false;
  @State choosing: boolean = false;
  @State batchMs: number = 0;
  @State message: string = '';

  private async choose(): Promise<void> {
    this.choosing = true;
    try {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 9;
      const selection = await new photoAccessHelper.PhotoViewPicker().select(options);
      if (selection.photoUris.length > 0) {
        const rows = selection.photoUris.map((uri: string, index: number) =>
          new PhotoRow(index.toString(), '第 ' + (index + 1) + ' 张图片', uri));
        await this.scanBatch(rows);
      }
    } catch {
      this.message = '没有读取到选图结果。';
    } finally {
      this.choosing = false;
    }
  }

  private async scanBatch(rows: PhotoRow[]): Promise<void> {
    this.working = true;
    this.rows = rows.slice();
    this.message = '';
    this.batchMs = 0;
    const started = Date.now();
    const context = getContext(this) as common.UIAbilityContext;
    try {
      for (let index = 0; index < rows.length; index++) {
        const row = rows[index];
        const update = new PhotoRow(row.id, row.title, row.uri, row.sample);
        try {
          if (row.sample.length > 0) {
            const bytes = await context.resourceManager.getRawFileContent(row.sample);
            update.result = await scanSample(bytes);
          } else {
            update.result = await scanPhoto(row.uri);
          }
        } catch {
          update.failed = true;
        }
        rows[index] = update;
        this.rows = rows.slice();
      }
    } finally {
      this.batchMs = Date.now() - started;
      this.working = false;
    }
  }

  private status(row: PhotoRow): string {
    if (row.failed) {
      return '无法读取或识别';
    }
    const result = row.result;
    if (result === undefined) {
      return this.working ? '等待检测' : '待检测';
    }
    if (result.found) {
      return '可能含手机号';
    }
    return result.checked ? '未检出手机号' : '检测未完成';
  }

  private timingText(row: PhotoRow): string {
    const result = row.result;
    if (result === undefined) {
      return '';
    }
    return '总计 ' + result.totalMs + ' ms · 解码 ' + result.decodeMs +
      ' ms · 原生扫描 ' + result.scanMs.toFixed(1) + ' ms';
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

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('图片号码检测')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#15203A')
          .width('100%')
        Text('选择最多 9 张图片，在发送前检查疑似中国大陆手机号。')
          .fontSize(15)
          .fontColor('#485672')
          .width('100%')
        Row({ space: 12 }) {
          Button('选择图片')
            .backgroundColor('#1D4ED8')
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.choose(); })
          Button('试用两张样图')
            .type(ButtonType.Normal)
            .backgroundColor('#E5EDFF')
            .fontColor('#1C42AA')
            .enabled(!this.working && !this.choosing)
            .onClick((): void => {
              const fixtures: PhotoRow[] = [
                new PhotoRow('positive', '样图 1', '', 'example-positive.png'),
                new PhotoRow('negative', '样图 2', '', 'example-negative.png')
              ];
              this.scanBatch(fixtures);
            })
        }
        .width('100%')
        if (this.working || this.rows.length > 0) {
          Text(this.working ? '正在检查已选图片…' : '整批耗时 ' + this.batchMs + ' ms')
            .fontSize(14)
            .fontColor('#485672')
            .width('100%')
        }
        ForEach(this.rows, (row: PhotoRow) => {
          Row({ space: 12 }) {
            if (row.uri.length > 0) {
              Image(row.uri)
                .width(58)
                .height(58)
                .objectFit(ImageFit.Cover)
                .borderRadius(8)
            }
            Column({ space: 4 }) {
              Text(row.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#15203A')
              Text(this.status(row))
                .fontSize(14)
                .fontColor(row.result?.found ? '#9A3412' : '#485672')
              if (row.result !== undefined) {
                Text(this.timingText(row)).fontSize(12).fontColor('#485672')
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .borderRadius(12)
          .backgroundColor('#FFFFFF')
        }, (row: PhotoRow): string => row.id + this.status(row) + this.timingText(row))
        if (this.rows.length > 0) {
          Button('模拟发送')
            .width('100%')
            .backgroundColor('#1D4ED8')
            .enabled(!this.working && !this.choosing)
            .onClick((): void => { this.simulateSend(); })
        }
        if (this.message.length > 0) {
          Text(this.message).fontSize(14).fontColor('#485672').width('100%')
        }
      }
      .padding({ left: 20, right: 20, top: 24, bottom: 28 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F8FC')
  }
}

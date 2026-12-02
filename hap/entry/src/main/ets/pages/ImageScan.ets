import { textRecognition } from '@kit.CoreVisionKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import nativeGuard from 'libphoneguard.so';
import { hasMobileNumber } from './PhoneText';

export class ScanBox {
  left: number;
  top: number;
  width: number;
  height: number;

  constructor(left: number, top: number, width: number, height: number) {
    this.left = left;
    this.top = top;
    this.width = width;
    this.height = height;
  }
}

export class ImageScan {
  found: boolean = false;
  checked: boolean = true;
  decodeMs: number = 0;
  scanMs: number = 0;
  totalMs: number = 0;
  hit?: ScanBox;
}

const FAST_MAX_EDGE: number = 1536;
const REVIEW_MAX_EDGE: number = 2048;
const LONG_IMAGE_RATIO: number = 3;
const MAX_TILES: number = 24;

export async function initReview(): Promise<boolean> {
  try {
    if (!canIUse('SystemCapability.AI.OCR.TextRecognition')) {
      return false;
    }
    return await textRecognition.init();
  } catch {
    return false;
  }
}

export async function releaseReview(): Promise<void> {
  await textRecognition.release();
}

function imageBox(x: number, y: number, width: number, height: number, info: image.ImageInfo,
  fullSize: image.Size, region?: image.Region): ScanBox {
  const offsetX = region?.x ?? 0;
  const offsetY = region?.y ?? 0;
  const scaleX = (region?.size.width ?? fullSize.width) / info.size.width;
  const scaleY = (region?.size.height ?? fullSize.height) / info.size.height;
  return new ScanBox((offsetX + x * scaleX) / fullSize.width, (offsetY + y * scaleY) / fullSize.height,
    width * scaleX / fullSize.width, height * scaleY / fullSize.height);
}

async function scanOcr(pixelMap: image.PixelMap, info: image.ImageInfo, fullSize: image.Size,
  summary: ImageScan, region?: image.Region): Promise<void> {
  const started = Date.now();
  const vision: textRecognition.VisionInfo = { pixelMap: pixelMap };
  const config: textRecognition.TextRecognitionConfiguration = { isDirectionDetectionSupported: true };
  const result = await textRecognition.recognizeText(vision, config);
  summary.scanMs += Date.now() - started;
  for (const block of result.blocks) {
    for (const line of block.lines) {
      if (!hasMobileNumber(line.value)) {
        continue;
      }
      summary.found = true;
      if (line.cornerPoints.length > 0) {
        let left = info.size.width;
        let right = 0;
        let top = info.size.height;
        let bottom = 0;
        for (const point of line.cornerPoints) {
          left = Math.min(left, point.x);
          right = Math.max(right, point.x);
          top = Math.min(top, point.y);
          bottom = Math.max(bottom, point.y);
        }
        if (right > left && bottom > top) {
          summary.hit = imageBox(left, top, right - left, bottom - top, info, fullSize, region);
        }
      }
      return;
    }
  }
  // Some results have full text but no line coordinates. Match each line on its own.
  summary.found = result.value.split(/[\r\n]+/).some(hasMobileNumber);
}

async function scanRegion(source: image.ImageSource, fullSize: image.Size, summary: ImageScan,
  review: boolean, region?: image.Region): Promise<void> {
  const width = region?.size.width ?? fullSize.width;
  const height = region?.size.height ?? fullSize.height;
  const longEdge = Math.max(width, height);
  const maxEdge = review ? REVIEW_MAX_EDGE : FAST_MAX_EDGE;
  // Upscale only small input for OCR. Large photos and tiles stay within the pixel budget.
  const scale = review && longEdge < 900 ? Math.min(2, 1536 / longEdge) : Math.min(1, maxEdge / longEdge);
  const started = Date.now();
  const options: image.DecodingOptions = {
    desiredSize: { width: Math.max(1, Math.round(width * scale)),
      height: Math.max(1, Math.round(height * scale)) },
    desiredPixelFormat: image.PixelMapFormat.RGBA_8888
  };
  if (region !== undefined) {
    options.desiredRegion = region;
    options.cropAndScaleStrategy = image.CropAndScaleStrategy.CROP_FIRST;
  }
  const pixelMap = await source.createPixelMap(options);
  try {
    const info = await pixelMap.getImageInfo();
    if (review) {
      summary.decodeMs += Date.now() - started;
      await scanOcr(pixelMap, info, fullSize, summary, region);
      return;
    }
    if (info.pixelFormat !== image.PixelMapFormat.RGBA_8888) {
      summary.checked = false;
      return;
    }
    const pixels = new ArrayBuffer(pixelMap.getPixelBytesNumber());
    await pixelMap.readPixelsToBuffer(pixels);
    summary.decodeMs += Date.now() - started;
    const output = await nativeGuard.scan(pixels, info.size.width, info.size.height,
      info.alphaType === image.AlphaType.PREMUL);
    summary.found = output.found;
    if (output.found && output.width > 0 && output.height > 0) {
      summary.hit = imageBox(output.x, output.y, output.width, output.height, info, fullSize, region);
    }
    summary.checked = summary.checked && output.complete;
    summary.scanMs += output.scanMs;
  } finally {
    await pixelMap.release();
  }
}

async function scanSource(source: image.ImageSource, started: number, review: boolean): Promise<ImageScan> {
  const summary = new ImageScan();
  try {
    const info = await source.getImageInfo();
    summary.checked = (await source.getFrameCount()) === 1;
    const width = info.size.width;
    const height = info.size.height;
    const longEdge = Math.max(width, height);
    const shortEdge = Math.min(width, height);
    if (longEdge <= LONG_IMAGE_RATIO * shortEdge) {
      await scanRegion(source, info.size, summary, review);
    } else {
      // Use overlapping strips so an entire digit run can fit across a tile boundary.
      const vertical = height > width;
      const tileLength = 2 * shortEdge;
      const step = shortEdge;
      const tiles = Math.ceil((longEdge - tileLength) / step) + 1;
      if (tiles > MAX_TILES) {
        summary.checked = false;
      }
      for (let tile = 0; tile < Math.min(tiles, MAX_TILES) && !summary.found; tile++) {
        const offset = Math.min(tile * step, longEdge - tileLength);
        const tileWidth = vertical ? width : tileLength;
        const tileHeight = vertical ? tileLength : height;
        const region: image.Region = {
          x: vertical ? 0 : offset, y: vertical ? offset : 0,
          size: { width: tileWidth, height: tileHeight }
        };
        await scanRegion(source, info.size, summary, review, region);
      }
    }
  } finally {
    await source.release();
  }
  summary.totalMs = Date.now() - started;
  return summary;
}

export async function scanPhoto(uri: string, review: boolean = false): Promise<ImageScan> {
  const started = Date.now();
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    return await scanSource(image.createImageSource(file.fd), started, review);
  } finally {
    await fileIo.close(file);
  }
}

export function scanSample(pixels: Uint8Array, review: boolean = false): Promise<ImageScan> {
  const started = Date.now();
  const buffer = new ArrayBuffer(pixels.byteLength);
  new Uint8Array(buffer).set(pixels);
  return scanSource(image.createImageSource(buffer), started, review);
}

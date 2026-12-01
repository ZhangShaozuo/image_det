import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import nativeGuard from 'libphoneguard.so';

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

const MAX_EDGE: number = 1536;
const LONG_IMAGE_RATIO: number = 3;
const MAX_TILES: number = 24;

async function scanRegion(source: image.ImageSource, width: number, height: number, summary: ImageScan,
  region?: image.Region): Promise<void> {
  const scale = Math.min(1, MAX_EDGE / Math.max(width, height));
  const start = Date.now();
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
    if (info.pixelFormat !== image.PixelMapFormat.RGBA_8888) {
      summary.checked = false;
      return;
    }
    const pixels = new ArrayBuffer(pixelMap.getPixelBytesNumber());
    await pixelMap.readPixelsToBuffer(pixels);
    summary.decodeMs += Date.now() - start;
    const output = await nativeGuard.scan(pixels, info.size.width, info.size.height,
      info.alphaType === image.AlphaType.PREMUL);
    summary.found = output.found;
    if (output.found && region === undefined && output.width > 0 && output.height > 0) {
      summary.hit = new ScanBox(output.x / info.size.width, output.y / info.size.height,
        output.width / info.size.width, output.height / info.size.height);
    }
    summary.checked = summary.checked && output.complete;
    summary.scanMs += output.scanMs;
  } finally {
    await pixelMap.release();
  }
}

async function scanSource(source: image.ImageSource, started: number): Promise<ImageScan> {
  const summary = new ImageScan();
  try {
    const info = await source.getImageInfo();
    summary.checked = (await source.getFrameCount()) === 1;
    const width = info.size.width;
    const height = info.size.height;
    const longEdge = Math.max(width, height);
    const shortEdge = Math.min(width, height);
    if (longEdge <= LONG_IMAGE_RATIO * shortEdge) {
      await scanRegion(source, width, height, summary);
    } else {
      // Use overlapping strips so an entire digit run fits across a tile boundary.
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
        await scanRegion(source, tileWidth, tileHeight, summary, region);
      }
    }
  } finally {
    await source.release();
  }
  summary.totalMs = Date.now() - started;
  return summary;
}

export async function scanPhoto(uri: string): Promise<ImageScan> {
  const started = Date.now();
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    return await scanSource(image.createImageSource(file.fd), started);
  } finally {
    await fileIo.close(file);
  }
}

export function scanSample(pixels: Uint8Array): Promise<ImageScan> {
  const started = Date.now();
  const buffer = new ArrayBuffer(pixels.byteLength);
  new Uint8Array(buffer).set(pixels);
  return scanSource(image.createImageSource(buffer), started);
}

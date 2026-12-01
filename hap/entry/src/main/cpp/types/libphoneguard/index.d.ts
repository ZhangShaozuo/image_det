export interface NativeScanResult {
  found: boolean;
  complete: boolean;
  x: number;
  y: number;
  width: number;
  height: number;
  confidence: number;
  scanMs: number;
}
export const scan: (pixels: ArrayBuffer, width: number, height: number, premultiplied: boolean) => Promise<NativeScanResult>;

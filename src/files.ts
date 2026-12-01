import { imageDataUrl } from './scene';

export function downloadJSON(fileName: string, data: unknown) {
  const url = URL.createObjectURL(new Blob([JSON.stringify(data, null, 2) + '\n'], { type: 'application/json' }));
  const link = document.createElement('a');
  link.href = url;
  link.download = fileName;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export async function readImage(file: File): Promise<string> {
  const image = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('Could not open the image.'));
    reader.onload = () => {
      if (imageDataUrl(reader.result)) resolve(reader.result);
      else reject(new Error('Choose a PNG, JPG, WebP, or GIF image.'));
    };
    reader.readAsDataURL(file);
  });
  const decoded = new Image();
  decoded.src = image;
  await decoded.decode().catch(() => { throw new Error('The image could not be decoded.'); });
  return image;
}

export function fileStem(name: string) {
  return name.trim().replace(/[^\p{L}\p{N}_-]+/gu, '-').replace(/^-|-$/g, '').toLowerCase() || 'animation';
}

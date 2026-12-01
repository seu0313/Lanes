import type { MotionColor } from '../vendor/project-c/react/src/core';

export type LayerKind = 'shape' | 'text' | 'image';

export interface Layer {
  id: string;
  name: string;
  kind: LayerKind;
  x: number;
  y: number;
  width: number;
  height: number;
  rotation: number;
  opacity: number;
  color: MotionColor;
  radius: number;
  text?: string;
  fontSize?: number;
  textColor?: MotionColor;
  image?: string;
  decoration?: 'boarding-pass';
  sourceIssue?: string;
}

export interface Scene {
  width: number;
  height: number;
  background: MotionColor;
  start: Layer[];
  end?: Layer[];
  matchBy?: 'id' | 'name';
}

export interface SceneFile {
  kind: 'motion-scene';
  version: 1;
  name: string;
  scene: Scene;
}

export const clear: MotionColor = { red: 0, green: 0, blue: 0, alpha: 0 };
export const white: MotionColor = { red: 1, green: 1, blue: 1, alpha: 1 };

export function hexColor(hex: string, alpha = 1): MotionColor {
  const value = Number.parseInt(hex.slice(1), 16);
  return { red: (value >> 16) / 255, green: ((value >> 8) & 255) / 255, blue: (value & 255) / 255, alpha };
}

export function colorHex(color: MotionColor) {
  return '#' + [color.red, color.green, color.blue].map(value => Math.round(value * 255).toString(16).padStart(2, '0')).join('');
}

export function cssColor(color: MotionColor) {
  return `color(srgb ${color.red} ${color.green} ${color.blue} / ${color.alpha})`;
}

export function layerId(name: string, used: ReadonlySet<string>) {
  const base = name.trim().toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '-').replace(/^-|-$/g, '') || 'layer';
  let id = base;
  for (let suffix = 2; used.has(id); suffix++) id = `${base}-${suffix}`;
  return id;
}

export function imageDataUrl(value: unknown): value is string {
  return typeof value === 'string' && /^data:image\/(?:png|jpeg|webp|gif);base64,[a-z0-9+/]+={0,2}$/i.test(value);
}

export function emptyScene(): Scene {
  return { width: 640, height: 440, background: hexColor('#151a2a'), start: [] };
}

export function makeLayer(id: string, name: string, kind: LayerKind, x: number, y: number, image?: string): Layer {
  return {
    id, name, kind, x, y, width: 160, height: kind === 'text' ? 44 : 96,
    rotation: 0, opacity: 1, color: kind === 'shape' ? hexColor('#7d71fb') : clear,
    radius: 0,
    ...(kind === 'text' && { text: name, fontSize: 21, textColor: white }),
    ...(image && { image }),
  };
}

export function validateScene(input: unknown): asserts input is Scene {
  const object = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null && !Array.isArray(value);
  const finite = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value);
  const positive = (value: unknown) => finite(value) && value > 0;
  const unit = (value: unknown) => finite(value) && value >= 0 && value <= 1;
  const color = (value: unknown) => object(value) && [value.red, value.green, value.blue, value.alpha].every(unit);
  const dimensions = (value: unknown) => finite(value) && value > 0 && value <= 32768;

  if (!object(input) || !dimensions(input.width) || !dimensions(input.height) || !color(input.background)
    || (input.matchBy !== undefined && input.matchBy !== 'id' && input.matchBy !== 'name')) {
    throw new Error('The scene needs a valid canvas size and background.');
  }

  function validateLayers(layers: unknown, label: string) {
    if (!Array.isArray(layers)) throw new Error(`${label} needs a layer list.`);
    const ids = new Set<string>();
    for (const layer of layers) {
      if (!object(layer) || typeof layer.id !== 'string' || !layer.id || ids.has(layer.id)
        || typeof layer.name !== 'string' || !layer.name || !['shape', 'text', 'image'].includes(String(layer.kind))
        || !finite(layer.x) || !finite(layer.y) || !dimensions(layer.width) || !dimensions(layer.height)
        || !finite(layer.rotation) || !unit(layer.opacity) || !color(layer.color)
        || !finite(layer.radius) || layer.radius < 0
        || (layer.kind === 'text' && (typeof layer.text !== 'string' || !positive(layer.fontSize) || !color(layer.textColor)))
        || (layer.kind === 'image' && !imageDataUrl(layer.image))
        || (layer.decoration !== undefined && layer.decoration !== 'boarding-pass')
        || (layer.sourceIssue !== undefined && typeof layer.sourceIssue !== 'string')) {
        throw new Error(`${label} contains an invalid layer or duplicate target ID.`);
      }
      ids.add(layer.id);
    }
  }

  validateLayers(input.start, 'Start state');
  if (input.end !== undefined) validateLayers(input.end, 'End state');
}

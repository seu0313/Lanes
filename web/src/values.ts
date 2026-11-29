export interface MotionColor {
  readonly red: number;
  readonly green: number;
  readonly blue: number;
  readonly alpha: number;
}

export const transformProperties = [
  'translateX', 'translateY', 'translateZ', 'scaleX', 'scaleY', 'scaleZ', 'rotateX', 'rotateY', 'rotateZ',
] as const;

export type MotionTransformProperty = typeof transformProperties[number];
export type MotionTransform = Record<MotionTransformProperty, number>;
export type MotionProperty = MotionTransformProperty | 'opacity' | 'backgroundColor';
export type MotionValues = Partial<MotionTransform & { opacity: number; backgroundColor: MotionColor }>;
export type MotionValue = number | MotionColor;

export const clear: MotionColor = Object.freeze({ red: 0, green: 0, blue: 0, alpha: 0 });

export const identityTransform: Readonly<MotionTransform> = Object.freeze({
  translateX: 0, translateY: 0, translateZ: 0,
  scaleX: 1, scaleY: 1, scaleZ: 1,
  rotateX: 0, rotateY: 0, rotateZ: 0,
});

export const identity = { ...identityTransform, opacity: 1, backgroundColor: clear };

const colorChannels = ['red', 'green', 'blue', 'alpha'] as const;

export function isObject(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

export function isFiniteNumber(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value);
}

export function inUnitRange(value: unknown): value is number {
  return isFiniteNumber(value) && value >= 0 && value <= 1;
}

export function isValue(property: MotionProperty, value: unknown): value is MotionValue {
  if (property === 'backgroundColor') {
    return isObject(value) && colorChannels.every(channel => inUnitRange(value[channel]));
  }
  return property === 'opacity' ? inUnitRange(value) : isFiniteNumber(value);
}

export function copyValue(value: MotionValue): MotionValue {
  if (typeof value === 'number') return value;
  const { red, green, blue, alpha } = value;
  return Object.freeze({ red, green, blue, alpha });
}

function decodeSRGB(value: number): number {
  return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
}

function encodeSRGB(value: number): number {
  if (value <= 0.0031308) return 12.92 * value;
  if (value >= 1) return 1;
  return 1.055 * value ** (1 / 2.4) - 0.055;
}

function mixColor(from: MotionColor, to: MotionColor, progress: number): MotionColor {
  if (progress === 0 || colorChannels.every(channel => from[channel] === to[channel])) return from;
  if (progress === 1) return to;

  const fromWeight = (1 - progress) * from.alpha;
  const toWeight = progress * to.alpha;
  const alpha = fromWeight + toWeight;
  if (alpha <= 0) return clear;

  const fromShare = fromWeight / alpha;
  const toShare = toWeight / alpha;
  const mix = (a: number, b: number) => encodeSRGB(fromShare * decodeSRGB(a) + toShare * decodeSRGB(b));
  return {
    red: mix(from.red, to.red),
    green: mix(from.green, to.green),
    blue: mix(from.blue, to.blue),
    alpha,
  };
}

export function interpolate(property: MotionProperty, from: MotionValue, to: MotionValue, progress: number): MotionValue {
  if (typeof from !== 'number' && typeof to !== 'number') {
    return mixColor(from, to, Math.min(1, Math.max(0, progress)));
  }
  if (typeof from !== 'number' || typeof to !== 'number') throw new TypeError('Motion value types must match');

  if (property === 'opacity') progress = Math.min(1, Math.max(0, progress));
  if (progress === 0 || from === to) return from;
  if (progress === 1) return to;
  if (progress >= 0 && progress <= 1) {
    return Math.min(Math.max(from, to), Math.max(Math.min(from, to), from * (1 - progress) + to * progress));
  }

  const delta = to - from;
  let value = from + delta * progress;
  if (!Number.isFinite(value)) {
    const magnitude = Math.max(Math.abs(from), Math.abs(to));
    const normalizedFrom = from / magnitude;
    value = (normalizedFrom + (to / magnitude - normalizedFrom) * progress) * magnitude;
  }
  return Math.min(Number.MAX_VALUE, Math.max(-Number.MAX_VALUE, value));
}

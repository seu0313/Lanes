import { inUnitRange, isFiniteNumber, isObject } from './values.js';

export type MotionEasing =
  | { type: 'linear' | 'ease' | 'easeIn' | 'easeOut' | 'easeInOut' }
  | { type: 'cubicBezier'; x1: number; y1: number; x2: number; y2: number }
  | { type: 'spring'; dampingRatio: number; stiffness: number };

/** Easing values for declared timelines. Each one is the Lanes JSON easing object. */
export const MotionEasing = {
  linear: { type: 'linear' },
  ease: { type: 'ease' },
  easeIn: { type: 'easeIn' },
  easeOut: { type: 'easeOut' },
  easeInOut: { type: 'easeInOut' },
  /** A timing curve with endpoints `(0, 0)` and `(1, 1)`. The x coordinates are in `0...1`. */
  cubicBezier: (x1: number, y1: number, x2: number, y2: number): MotionEasing => ({ type: 'cubicBezier', x1, y1, x2, y2 }),
  /** A zero-initial-velocity spring with unit mass. Stiffness is in seconds⁻². */
  spring: (dampingRatio: number, stiffness: number): MotionEasing => ({ type: 'spring', dampingRatio, stiffness }),
} as const satisfies Record<string, MotionEasing | ((...values: number[]) => MotionEasing)>;

type Curve = (progress: number) => number;

export function easingCurve(easing: unknown, duration: number, path: string): Curve {
  if (easing == null) return progress => progress;
  if (isObject(easing)) {
    switch (easing.type) {
      case 'linear': return progress => progress;
      case 'ease': return bezier(0.25, 0.1, 0.25, 1);
      case 'easeIn': return bezier(0.42, 0, 1, 1);
      case 'easeOut': return bezier(0, 0, 0.58, 1);
      case 'easeInOut': return bezier(0.42, 0, 0.58, 1);
      case 'cubicBezier': {
        const { x1, y1, x2, y2 } = easing;
        if (inUnitRange(x1) && isFiniteNumber(y1) && inUnitRange(x2) && isFiniteNumber(y2)) {
          return bezier(x1, y1, x2, y2);
        }
        break;
      }
      case 'spring': {
        const { dampingRatio, stiffness } = easing;
        if (isFiniteNumber(dampingRatio) && dampingRatio >= 0 && isFiniteNumber(stiffness) && stiffness > 0) {
          const phase = Math.sqrt(stiffness) * duration;
          if (Number.isFinite(phase)) return progress => springResponse(phase * progress, dampingRatio);
        }
        break;
      }
    }
  }
  throw new TypeError(`${path} is not a valid easing`);
}

function cubic(t: number, control1: number, control2: number): number {
  const u = 1 - t;
  return (3 * u * u * t) * control1 + (3 * u * t * t) * control2 + t * t * t;
}

function bezier(x1: number, y1: number, x2: number, y2: number): Curve {
  if (x1 === y1 && x2 === y2) return progress => progress;
  return progress => {
    let lower = 0;
    let upper = 1;
    for (let i = 0; i < 52; i += 1) {
      const middle = (lower + upper) / 2;
      const x = cubic(middle, x1, x2);
      if (x === progress) return cubic(middle, y1, y2);
      if (x < progress) lower = middle;
      else upper = middle;
    }
    return cubic((lower + upper) / 2, y1, y2);
  };
}

function springResponse(phase: number, dampingRatio: number): number {
  if (dampingRatio <= 1) {
    const decay = dampingRatio * phase;
    const angle = phase * Math.sqrt((1 - dampingRatio) * (1 + dampingRatio));
    const sinc = angle === 0 ? 1 : Math.sin(angle) / angle;
    const envelope = Math.exp(-decay);
    return 1 - (envelope * Math.cos(angle) + (decay * envelope) * sinc);
  }

  if (phase === 0) return 0;
  const root = Math.sqrt((dampingRatio - 1) / dampingRatio) * Math.sqrt(1 + 1 / dampingRatio);
  const slowDecay = Math.exp(-(phase / dampingRatio) / (1 + root));
  const rootSeparation = 2 * root * (dampingRatio * phase);
  return 1 - slowDecay * (1 - 0.5 * (1 / root - 1) * Math.expm1(-rootSeparation));
}

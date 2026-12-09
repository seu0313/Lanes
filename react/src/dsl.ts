import { compileMotion, type LanesDocument as Document, type MotionEffect, type MotionNode, type MotionStep } from './core.js';
import { MotionEasing } from './easing.js';
import type { MotionColor } from './values.js';

type Endpoints<Value> = { readonly from?: Value; readonly to: Value };

/**
 * One timed step, like the Swift `Motion`. The listed properties change together with the same
 * easing. A motion without properties holds for its duration. Lengths are in CSS pixels and
 * angles in radians. An omitted `from` starts from the value at that moment.
 */
export interface Motion {
  /** Defaults to `MotionEasing.easeInOut`, like the Swift initializer. */
  readonly easing?: MotionEasing;
  /** Seconds. Defaults to 0.3, like the Swift initializer. */
  readonly duration?: number;
  readonly translateX?: Endpoints<number>;
  readonly translateY?: Endpoints<number>;
  readonly translateZ?: Endpoints<number>;
  /** Scales all three axes uniformly. */
  readonly scale?: Endpoints<number>;
  readonly scaleX?: Endpoints<number>;
  readonly scaleY?: Endpoints<number>;
  readonly scaleZ?: Endpoints<number>;
  readonly rotateX?: Endpoints<number>;
  readonly rotateY?: Endpoints<number>;
  readonly rotateZ?: Endpoints<number>;
  readonly opacity?: Endpoints<number>;
  readonly backgroundColor?: Endpoints<MotionColor>;
}

/** How a timeline places its children in time. Matches the Swift `TimelinePlayback` cases. */
export type TimelinePlayback = 'serial' | 'parallel' | { readonly stagger: number };

export const TimelinePlayback = {
  /** Each child starts when the previous one ends. */
  serial: 'serial',
  /** Children start together, and the group ends when the last one finishes. */
  parallel: 'parallel',
  /** Each child starts `delay` seconds after the previous one, and the group ends when the last one finishes. */
  stagger: (delay: number): TimelinePlayback => ({ stagger: delay }),
} as const;

const effectProperties = [
  'translateX', 'translateY', 'translateZ', 'scale', 'scaleX', 'scaleY', 'scaleZ',
  'rotateX', 'rotateY', 'rotateZ', 'opacity', 'backgroundColor',
] as const satisfies readonly (keyof Motion)[];

/** Animates `target` with `motions` that play in order. The lane plays `playCount` times in a row. */
export function Lane({ target, playCount = 1, motions }: {
  readonly target: string;
  readonly playCount?: number;
  readonly motions: readonly Motion[];
}): MotionNode {
  return { type: 'lane', target, ...playCount === 1 ? {} : { playCount }, steps: motions.map(step) };
}

/** Groups lanes and nested timelines, like the Swift `Timeline`. Wrap the outermost one in `LanesDocument` to play it. */
export function Timeline({ playback = 'serial', children }: {
  readonly playback?: TimelinePlayback;
  readonly children: readonly MotionNode[];
}): MotionNode {
  if (playback === 'serial' || playback === 'parallel') return { type: playback, children };
  return { type: 'stagger', delay: playback.stagger, children };
}

/**
 * Builds a playable Lanes JSON document from a declared timeline and an optional reduced-motion
 * timeline, usually a short opacity-only sequence. Both are validated now and throw the same
 * errors as `compileMotion`. Pass the result to `useLanes`, `compileMotion`, or `JSON.stringify`.
 *
 * ```ts
 * const arrival = LanesDocument({
 *   timeline: Lane({
 *     target: 'icon',
 *     playCount: 2,
 *     motions: [{
 *       easing: MotionEasing.easeOut,
 *       duration: 0.16,
 *       translateY: { to: -18 },
 *       scale: { to: 1.1 },
 *     }, {
 *       easing: MotionEasing.spring(0.68, 220),
 *       duration: 0.36,
 *       translateY: { to: 0 },
 *       scale: { to: 1 },
 *     }],
 *   }),
 * });
 * ```
 */
export function LanesDocument({ timeline, reducedMotion }: {
  readonly timeline: MotionNode;
  readonly reducedMotion?: MotionNode;
}): Document {
  const document: Document = {
    version: 1,
    nodes: [timeline],
    ...reducedMotion === undefined ? {} : { reducedMotionNodes: [reducedMotion] },
  };
  compileMotion(document);
  compileMotion(document, { reducedMotion: true });
  return document;
}

function step({ easing = MotionEasing.easeInOut, duration = 0.3, ...properties }: Motion): MotionStep {
  const effects: MotionEffect[] = [];
  for (const property of effectProperties) {
    const value = properties[property];
    if (value === undefined) continue;
    const { from, to } = value as Endpoints<number | MotionColor>;
    effects.push({ property, ...from === undefined ? {} : { from }, to } as MotionEffect);
  }
  return { duration, easing, effects };
}

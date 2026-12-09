import { easingCurve, type MotionEasing } from './easing.js';
import {
  copyValue, identity, interpolate, isFiniteNumber, isObject, isValue, transformProperties,
  type MotionColor, type MotionProperty, type MotionValue, type MotionValues,
} from './values.js';

export type { MotionEasing } from './easing.js';
export { projectMotion, type MotionProjection } from './projection.js';
export type { MotionColor, MotionProperty, MotionTransform, MotionTransformProperty, MotionValues } from './values.js';

export type MotionEffect =
  | { property: Exclude<MotionProperty, 'backgroundColor'> | 'scale'; from?: number | null; to: number }
  | { property: 'backgroundColor'; from?: MotionColor | null; to: MotionColor };

export interface MotionStep {
  readonly duration: number;
  readonly easing?: MotionEasing | null;
  readonly effects: readonly MotionEffect[];
}

export type MotionNode =
  | { type: 'lane'; target: string; steps: readonly MotionStep[] }
  | { type: 'serial' | 'parallel'; children: readonly MotionNode[] }
  | { type: 'stagger'; delay: number; children: readonly MotionNode[] };

export interface MotionDocument {
  readonly version: 1;
  readonly nodes: readonly MotionNode[];
  readonly reducedMotionNodes?: readonly MotionNode[] | null;
}

export type MotionBaselines = Readonly<Record<string, Readonly<MotionValues>>>;
export type MotionSample = Record<string, MotionValues>;

export interface MotionSampler {
  sample(time: number): MotionSample;
}

export interface CompiledMotion {
  readonly duration: number;
  readonly targets: readonly { readonly id: string; readonly properties: readonly MotionProperty[] }[];
  resolve(baselines?: MotionBaselines): MotionSampler;
}

interface Segment {
  start: number;
  end: number;
  ease: (progress: number) => number;
  from: MotionValue | undefined;
  to: MotionValue;
}

type Channels = Map<MotionProperty, Segment[]>;
const properties = [...transformProperties, 'opacity', 'backgroundColor'] as const;
const scaleProperties = ['scaleX', 'scaleY', 'scaleZ'] as const;

function array(value: unknown, path: string): unknown[] {
  if (!Array.isArray(value)) throw new TypeError(`${path} must be an array`);
  return value;
}

function endpoint(property: MotionProperty, value: unknown, path: string): MotionValue {
  if (!isValue(property, value)) throw new TypeError(`${path} is invalid for ${property}`);
  return copyValue(value);
}

/** Validates a v1 document and returns its selected serial timeline. */
export function compileMotion(document: unknown, options: { reducedMotion?: boolean } = {}): CompiledMotion {
  if (!isObject(document) || document.version !== 1) throw new TypeError('Expected a Lanes JSON v1 document');
  const standard = compileNodes(array(document.nodes, 'nodes'), 'nodes');
  const reduced = document.reducedMotionNodes == null ? undefined
    : compileNodes(array(document.reducedMotionNodes, 'reducedMotionNodes'), 'reducedMotionNodes');
  return options.reducedMotion ? reduced ?? standard : standard;
}

function compileNodes(nodes: unknown[], rootPath: string): CompiledMotion {
  const segments = new Map<string, Channels>();

  function appendStep(step: unknown, id: string, start: number, path: string): number {
    if (!isObject(step)) throw new TypeError(`${path} must be an object`);
    const { duration } = step;
    if (!isFiniteNumber(duration) || duration <= 0) throw new RangeError(`${path}.duration must be positive and finite`);
    const end = start + duration;
    if (!Number.isFinite(end) || end <= start) throw new RangeError(`${path} overflows timeline time`);
    const ease = easingCurve(step.easing, duration, `${path}.easing`);

    array(step.effects, `${path}.effects`).forEach((effect, index) => {
      const effectPath = `${path}.effects[${index}]`;
      if (!isObject(effect)) throw new TypeError(`${effectPath} must be an object`);
      const property = effect.property === 'scale' ? 'scaleX' : properties.find(key => key === effect.property);
      if (property === undefined) throw new TypeError(`${effectPath}.property is unknown`);
      const from = effect.from == null ? undefined : endpoint(property, effect.from, `${effectPath}.from`);
      const to = endpoint(property, effect.to, `${effectPath}.to`);
      let channels = segments.get(id);
      if (!channels) {
        channels = new Map();
        segments.set(id, channels);
      }
      const segment = { start, end, ease, from, to };
      for (const key of effect.property === 'scale' ? scaleProperties : [property]) {
        const spans = channels.get(key);
        if (spans) spans.push(segment);
        else channels.set(key, [segment]);
      }
    });
    return end;
  }

  function appendSerial(children: unknown[], start: number, path: string): number {
    return children.reduce<number>((end, child, index) => appendNode(child, end, `${path}[${index}]`), start);
  }

  function appendNode(node: unknown, start: number, path: string): number {
    if (!isObject(node)) throw new TypeError(`${path} must be an object`);
    if (node.type === 'lane') {
      const { target } = node;
      if (typeof target !== 'string' || target.length === 0) throw new TypeError(`${path}.target must be a nonempty string`);
      return array(node.steps, `${path}.steps`).reduce<number>(
        (end, step, index) => appendStep(step, target, end, `${path}.steps[${index}]`), start,
      );
    }

    switch (node.type) {
      case 'serial':
        return appendSerial(array(node.children, `${path}.children`), start, `${path}.children`);
      case 'parallel':
      case 'stagger': {
        const delay = node.type === 'stagger' ? node.delay : 0;
        if (!isFiniteNumber(delay) || delay < 0) throw new RangeError(`${path}.delay must be nonnegative and finite`);
        let previousStart = start;
        let end = start;
        array(node.children, `${path}.children`).forEach((child, index) => {
          const offset = index * delay;
          const childStart = start + offset;
          if (!Number.isFinite(childStart) || (offset !== 0 && childStart <= previousStart)) {
            throw new RangeError(`${path}.children[${index}] overflows timeline time`);
          }
          end = Math.max(end, appendNode(child, childStart, `${path}.children[${index}]`));
          previousStart = childStart;
        });
        return end;
      }
      default:
        throw new TypeError(`${path}.type is unknown`);
    }
  }

  const duration = appendSerial(nodes, 0, rootPath);
  const targets = Array.from(segments, ([id, channels]) => {
    for (const [property, spans] of channels) {
      spans.sort((a, b) => a.start - b.start);
      for (let i = 1; i < spans.length; i += 1) {
        if (spans[i - 1].end > spans[i].start) throw new RangeError(`Overlapping writes for ${id}.${property}`);
      }
    }
    return Object.freeze({ id, properties: Object.freeze(properties.filter(property => channels.has(property))) });
  });

  return {
    duration,
    targets: Object.freeze(targets),
    resolve(baselines = {}) {
      const resolved = Array.from(segments, ([id, channels]) => {
        const provided = Object.hasOwn(baselines, id) ? baselines[id] : {};
        if (!isObject(provided)) throw new TypeError(`Invalid baseline for ${id}`);
        const tracks = Array.from(channels, ([property, spans]) => {
          const baseline = Object.hasOwn(provided, property)
            ? endpoint(property, provided[property], `Baseline for ${id}`)
            : identity[property];
          let previous = baseline;
          const resolvedSpans = spans.map(span => {
            const from = span.from ?? previous;
            previous = span.to;
            return { ...span, from };
          });
          return { property, baseline, spans: resolvedSpans };
        });
        return { id, tracks };
      });

      return {
        sample(time) {
          if (!Number.isFinite(time)) throw new RangeError('Sample time must be finite');
          return Object.fromEntries(resolved.map(({ id, tracks }) => [id, Object.fromEntries(
            tracks.map(track => [track.property, sampleTrack(track, time)]),
          )]));
        },
      };
    },
  };
}

function sampleTrack(track: {
  property: MotionProperty;
  baseline: MotionValue;
  spans: (Segment & { from: MotionValue })[];
}, time: number): MotionValue {
  let lower = 0;
  let upper = track.spans.length;
  while (lower < upper) {
    const middle = lower + Math.floor((upper - lower) / 2);
    if (track.spans[middle].start <= time) lower = middle + 1;
    else upper = middle;
  }
  if (lower === 0) return track.baseline;
  const span = track.spans[lower - 1];
  if (time >= span.end) return span.to;
  const progress = (time - span.start) / (span.end - span.start);
  if (progress <= 0) return span.from;
  if (progress >= 1) return span.to;
  return interpolate(track.property, span.from, span.to, span.ease(progress));
}

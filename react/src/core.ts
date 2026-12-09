import { easingCurve, type MotionEasing } from './easing.js';
import {
  copyValue, identity, interpolate, isFiniteNumber, isObject, isValue, transformProperties,
  type MotionColor, type MotionProperty, type MotionValue, type MotionValues,
} from './values.js';

export { MotionEasing } from './easing.js';
export { Lane, LanesDocument, Timeline, TimelinePlayback, type Motion } from './dsl.js';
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
  | { type: 'lane'; target: string; steps: readonly MotionStep[]; playCount?: number | null }
  | { type: 'serial' | 'parallel'; children: readonly MotionNode[] }
  | { type: 'stagger'; delay: number; children: readonly MotionNode[] };

export interface LanesDocument {
  readonly version: 1;
  readonly nodes: readonly MotionNode[];
  readonly reducedMotionNodes?: readonly MotionNode[] | null;
}

export type MotionBaselines = Readonly<Record<string, Readonly<MotionValues>>>;
export type MotionSample = Record<string, MotionValues>;

export interface MotionSampler {
  sample(time: number): MotionSample;
}

/** The time a step writes to a target, with the properties it writes. `scale` appears as its three axes. */
export interface MotionInterval {
  readonly target: string;
  readonly start: number;
  readonly end: number;
  readonly properties: readonly MotionProperty[];
}

export interface CompiledMotion {
  readonly duration: number;
  readonly targets: readonly { readonly id: string; readonly properties: readonly MotionProperty[] }[];
  /** Step intervals grouped by target in timeline order, then sorted by start time. For timeline displays. */
  readonly intervals: readonly MotionInterval[];
  resolve(baselines?: MotionBaselines): MotionSampler;
}

interface Segment {
  start: number;
  end: number;
  ease: (progress: number) => number;
  from: MotionValue | undefined;
  to: MotionValue;
  /** One iteration of a repeating lane, timed from zero. */
  cycle?: { duration: number; count: number; segments: Segment[] };
}

interface ResolvedSpan extends Segment {
  from: MotionValue;
  repeated?: { duration: number; track: ResolvedTrack };
}

interface ResolvedTrack {
  property: MotionProperty;
  baseline: MotionValue;
  spans: ResolvedSpan[];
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

  function appendStep(step: unknown, id: string, start: number, path: string, into = segments): number {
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
      let channels = into.get(id);
      if (!channels) {
        channels = new Map();
        into.set(id, channels);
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

  /** Stores one cycle and reserves its channels until the final iteration ends, like the Swift runtime. */
  function appendRepeatedLane(target: string, steps: unknown[], count: number, start: number, path: string): number {
    const cycle = new Map<string, Channels>();
    const duration = steps.reduce<number>(
      (end, step, index) => appendStep(step, target, end, `${path}.steps[${index}]`, cycle), 0,
    );
    if (duration === 0) return start;
    const end = start + duration * count;
    const lastStart = start + duration * (count - 1);
    if (!Number.isFinite(end) || start + duration <= start || lastStart >= end) {
      throw new RangeError(`${path} overflows timeline time`);
    }
    for (const [property, spans] of cycle.get(target) ?? []) {
      sortChannel(target, property, spans);
      let channels = segments.get(target);
      if (!channels) {
        channels = new Map();
        segments.set(target, channels);
      }
      const segment: Segment = {
        start, end, ease: progress => progress, from: undefined, to: spans[spans.length - 1].to,
        cycle: { duration, count, segments: spans },
      };
      const existing = channels.get(property);
      if (existing) existing.push(segment);
      else channels.set(property, [segment]);
    }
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
      const playCount = node.playCount ?? 1;
      if (!Number.isInteger(playCount) || (playCount as number) < 1 || (playCount as number) > 0x7fffffff) {
        throw new RangeError(`${path}.playCount must be a positive integer`);
      }
      const steps = array(node.steps, `${path}.steps`);
      if (playCount === 1) {
        return steps.reduce<number>((end, step, index) => appendStep(step, target, end, `${path}.steps[${index}]`), start);
      }
      return appendRepeatedLane(target, steps, playCount as number, start, path);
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
    for (const [property, spans] of channels) sortChannel(id, property, spans);
    return Object.freeze({ id, properties: Object.freeze(properties.filter(property => channels.has(property))) });
  });

  const intervals = Array.from(segments, ([target, channels]) => {
    const byTime = new Map<string, { start: number; end: number; written: Set<MotionProperty> }>();
    for (const [property, spans] of channels) {
      for (const [start, end] of spans.flatMap(activeTimes)) {
        const key = `${start}:${end}`;
        const interval = byTime.get(key) ?? { start, end, written: new Set<MotionProperty>() };
        interval.written.add(property);
        byTime.set(key, interval);
      }
    }
    return Array.from(byTime.values())
      .sort((a, b) => a.start - b.start || a.end - b.end)
      .map(({ start, end, written }) => Object.freeze({
        target, start, end, properties: Object.freeze(properties.filter(property => written.has(property))),
      }));
  }).flat();

  return {
    duration,
    targets: Object.freeze(targets),
    intervals: Object.freeze(intervals),
    resolve(baselines = {}) {
      const resolved = Array.from(segments, ([id, channels]) => {
        const provided = Object.hasOwn(baselines, id) ? baselines[id] : {};
        if (!isObject(provided)) throw new TypeError(`Invalid baseline for ${id}`);
        const tracks = Array.from(channels, ([property, spans]) => {
          const baseline = Object.hasOwn(provided, property)
            ? endpoint(property, provided[property], `Baseline for ${id}`)
            : identity[property];
          return { property, baseline, spans: resolveSpans(property, spans, baseline) };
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

function sortChannel(id: string, property: MotionProperty, spans: Segment[]): void {
  spans.sort((a, b) => a.start - b.start);
  for (let i = 1; i < spans.length; i += 1) {
    if (spans[i - 1].end > spans[i].start) throw new RangeError(`Overlapping writes for ${id}.${property}`);
  }
}

/** The active times of a segment, with each iteration of a repeated lane listed separately. */
function activeTimes(segment: Segment): [number, number][] {
  const { cycle } = segment;
  if (!cycle) return [[segment.start, segment.end]];
  const times: [number, number][] = [];
  for (let iteration = 0; iteration < cycle.count; iteration += 1) {
    const offset = segment.start + cycle.duration * iteration;
    for (const [start, end] of cycle.segments.flatMap(activeTimes)) times.push([offset + start, offset + end]);
  }
  return times;
}

/** Resolves omitted `from` values in order. Each iteration of a repeated lane restarts from the value before it. */
function resolveSpans(property: MotionProperty, spans: Segment[], baseline: MotionValue): ResolvedSpan[] {
  let previous = baseline;
  return spans.map(span => {
    const resolved: ResolvedSpan = span.cycle
      ? {
        ...span, from: previous,
        repeated: {
          duration: span.cycle.duration,
          track: { property, baseline: previous, spans: resolveSpans(property, span.cycle.segments, previous) },
        },
      }
      : { ...span, from: span.from ?? previous };
    previous = span.to;
    return resolved;
  });
}

/** Maps timeline time into one iteration. An exact iteration boundary starts the next iteration. */
function timeWithinIteration(time: number, start: number, duration: number): number {
  const elapsed = time - start;
  if (time < start + duration) return elapsed;
  // Compare in timeline coordinates so a nonzero start does not shift an exact boundary.
  const nearest = Math.floor(elapsed / duration + 0.5);
  if (nearest < 2 ** 52 && start + nearest * duration === time) return 0;
  return elapsed % duration;
}

function sampleTrack(track: ResolvedTrack, time: number): MotionValue {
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
  if (span.repeated) return sampleTrack(span.repeated.track, timeWithinIteration(time, span.start, span.repeated.duration));
  const progress = (time - span.start) / (span.end - span.start);
  if (progress <= 0) return span.from;
  if (progress >= 1) return span.to;
  return interpolate(track.property, span.from, span.to, span.ease(progress));
}

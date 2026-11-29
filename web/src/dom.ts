import { compileMotion, projectMotion, type MotionColor, type MotionProperty, type MotionSample, type MotionValues } from './core.js';
import { MotionPlayback, type MotionClock, type MotionDirection, type MotionOutcome, type MotionRepeat } from './playback.js';
import { identityTransform, transformProperties, type MotionTransform } from './values.js';

export interface MotionPlayOptions {
  /** Defaults to the OS preference when `matchMedia` is available. */
  reducedMotion?: boolean;
  repeating?: MotionRepeat;
  onComplete?: (outcome: MotionOutcome) => void;
}

interface Binding {
  element: HTMLElement;
  transform: MotionTransform;
}

const browserClock: MotionClock = {
  now: () => performance.now() / 1000,
  request: tick => requestAnimationFrame(time => tick(time / 1000)),
  cancel: handle => cancelAnimationFrame(handle),
};

// A singular transform collapses clipped targets without taking ownership of visibility or opacity.
const clippedTransform = 'matrix3d(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1)';

export function prefersReducedMotion(): boolean {
  return globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
}

/** Plays against addressed HTML elements and writes only the channels used by a run. */
export class MotionPlayer {
  private readonly session: MotionPlayback;
  private readonly bindings = new Map<string, Binding>();
  private readonly elements = new Set<HTMLElement>();
  private activeBindings?: Map<string, Binding>;

  constructor(clock: MotionClock = browserClock) {
    this.session = new MotionPlayback(clock);
  }

  get isRunning(): boolean { return this.session.isRunning; }
  get isPrepared(): boolean { return this.session.isPrepared; }
  get currentTime(): number { return this.session.currentTime; }
  get duration(): number { return this.session.duration; }

  /** Registers one element per ID. The returned release function is idempotent. */
  bind(id: string, element: HTMLElement): () => void {
    if (!id.length) throw new Error('Motion target ID must be nonempty');
    if (this.bindings.has(id)) throw new Error(`Motion target ${id} is already bound`);
    if (this.elements.has(element)) throw new Error('Motion element is already bound');
    const binding = { element, transform: { ...identityTransform } };
    this.bindings.set(id, binding);
    this.elements.add(element);
    return () => {
      if (this.bindings.get(id) !== binding) return;
      this.bindings.delete(id);
      this.elements.delete(element);
      if (this.activeBindings?.get(id) === binding) {
        this.session.targetLost();
        if (!this.session.isPrepared) this.activeBindings = undefined;
      }
    };
  }

  play(document: unknown, options: MotionPlayOptions = {}): void {
    this.configure(document, options, false);
  }

  /** Captures the targets for seekable playback, without applying a frame. */
  prepare(document: unknown, options: MotionPlayOptions = {}): void {
    this.configure(document, options, true);
  }

  resume(direction: MotionDirection = 'forward'): void { this.session.resume(direction); }
  pause(): void { this.session.pause(); }
  seek(seconds: number): void { this.session.seek(seconds); }

  private configure(document: unknown, options: MotionPlayOptions, prepareOnly: boolean): void {
    if (this.isPrepared) throw new Error('Motion player is already running');
    const reducedMotion = options.reducedMotion ?? prefersReducedMotion();
    const motion = compileMotion(document, { reducedMotion });
    const captured = new Map<string, Binding>();
    this.session.play(motion, options.repeating ?? 1, {
      capture: () => Object.fromEntries(motion.targets.map(({ id, properties }) => {
        const binding = this.bindings.get(id);
        if (!binding?.element.isConnected) throw new Error(`Missing Motion target ${id}`);
        const baseline = captureBaseline(binding, properties);
        captured.set(id, binding);
        return [id, baseline];
      })),
      available: () => {
        for (const [id, binding] of captured) {
          if (this.bindings.get(id) !== binding || !binding.element.isConnected) return false;
        }
        return true;
      },
      apply: frame => {
        this.activeBindings = captured;
        applyFrame(frame, captured);
      },
    }, outcome => {
      if (this.activeBindings === captured && (!prepareOnly || outcome !== 'finished')) this.activeBindings = undefined;
      options.onComplete?.(outcome);
    }, prepareOnly);
  }

  /** Stops the run and leaves the last applied styles in place. */
  cancel(): void {
    this.session.cancel();
    if (!this.session.isPrepared) this.activeBindings = undefined;
  }
}

function captureBaseline(binding: Binding, properties: readonly MotionProperty[]): MotionValues {
  const baseline: MotionValues = { ...binding.transform };
  const view = binding.element.ownerDocument.defaultView;
  if (view && (properties.includes('opacity') || properties.includes('backgroundColor'))) {
    const style = view.getComputedStyle(binding.element);
    if (properties.includes('opacity')) baseline.opacity = Number(style.opacity);
    if (properties.includes('backgroundColor')) baseline.backgroundColor = readBackground(binding.element, style.backgroundColor);
  }
  return baseline;
}

function readBackground(element: HTMLElement, value: string): MotionColor {
  const color = parseSRGB(value);
  if (color) return color;

  const document = element.ownerDocument;
  const probe = document.createElement('span');
  probe.style.setProperty('display', 'none', 'important');
  probe.style.setProperty('color', `color(from ${value} srgb r g b / alpha)`, 'important');
  if (probe.style.color && document.defaultView && document.body) {
    document.body.append(probe);
    try {
      const converted = parseSRGB(document.defaultView.getComputedStyle(probe).color);
      if (converted) return converted;
    } finally {
      probe.remove();
    }
  }
  throw new TypeError(`Cannot sample Motion background color ${value} in sRGB`);
}

function parseSRGB(value: string): MotionColor | undefined {
  const legacy = /^rgba?\((.*)\)$/.exec(value);
  const modern = /^color\(srgb (.*)\)$/.exec(value);
  const match = legacy ?? modern;
  if (!match) return undefined;
  const values = match[1].trim().split(/[\s,/]+/).map(Number);
  if ((values.length !== 3 && values.length !== 4) || !values.every(Number.isFinite)) return undefined;
  const [red, green, blue, alpha = 1] = values;
  const divisor = legacy ? 255 : 1;
  const clamp = (value: number) => Math.max(0, Math.min(1, value));
  return { red: clamp(red / divisor), green: clamp(green / divisor), blue: clamp(blue / divisor), alpha: clamp(alpha) };
}

function applyFrame(frame: MotionSample, captured: Map<string, Binding>): void {
  const rendered = Array.from(captured, ([id, binding]) => {
    const values = frame[id];
    let affectsTransform = false;
    for (const key of transformProperties) {
      if (values[key] === undefined) continue;
      binding.transform[key] = values[key];
      affectsTransform = true;
    }
    const { element } = binding;
    const projection = affectsTransform ? projectMotion(binding.transform, element.offsetWidth, element.offsetHeight) : undefined;
    return { element, values, projection };
  });

  // Read every border box before writing styles so layout is shared across targets.
  for (const { element, values, projection } of rendered) {
    if (projection) {
      element.style.transformOrigin = '50% 50%';
      element.style.transform = projection.isVisible ? `matrix3d(${projection.matrix.join(',')})` : clippedTransform;
    }
    if (values.opacity !== undefined) element.style.opacity = String(values.opacity);
    if (values.backgroundColor) {
      const { red, green, blue, alpha } = values.backgroundColor;
      element.style.backgroundColor = `color(srgb ${red} ${green} ${blue} / ${alpha})`;
    }
  }
}

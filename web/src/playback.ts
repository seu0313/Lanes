import type { CompiledMotion, MotionBaselines, MotionSample, MotionSampler } from './core.js';

export type MotionOutcome = 'finished' | 'cancelled' | 'targetLost';

/** Total iteration count, or an explicit infinite run. */
export type MotionRepeat = number | 'forever';

/** A one-shot, asynchronous frame source. `now` and frame timestamps are monotonic seconds. */
export interface MotionClock {
  now(): number;
  request(tick: (seconds: number) => void): number;
  cancel(handle: number): void;
}

interface Renderer {
  capture(): MotionBaselines;
  available(): boolean;
  apply(frame: MotionSample): void;
}

interface Run {
  start: number;
  elapsed: number;
  duration: number;
  totalDuration: number;
  sampler: MotionSampler;
  renderer: Renderer;
  completion?: (outcome: MotionOutcome) => void;
  handle?: number;
}

export class MotionPlayback {
  private run?: Run;
  private preparing = false;

  constructor(private readonly clock: MotionClock) {}

  get isRunning(): boolean { return this.run !== undefined; }

  play(
    motion: CompiledMotion,
    repeating: MotionRepeat,
    renderer: Renderer,
    completion?: (outcome: MotionOutcome) => void,
  ): void {
    if (this.run || this.preparing) throw new Error('Motion player is already running');
    if (repeating !== 'forever' && (!Number.isSafeInteger(repeating) || repeating <= 0)) {
      throw new RangeError('Motion repeat count must be a positive safe integer');
    }
    const totalDuration = repeating === 'forever' ? Infinity : motion.duration * repeating;
    if (repeating !== 'forever' && !Number.isFinite(totalDuration)) throw new RangeError('Motion repeat duration overflows timeline time');
    if (motion.targets.length === 0) {
      completion?.('finished');
      return;
    }

    let run: Run;
    this.preparing = true;
    try {
      const sampler = motion.resolve(renderer.capture());
      if (!renderer.available()) throw new Error('A Motion target was lost during preflight');
      const start = this.clock.now();
      if (!Number.isFinite(start)) throw new RangeError('Motion clock time must be finite');
      run = { start, elapsed: 0, duration: motion.duration, totalDuration, sampler, renderer, completion };
    } finally {
      this.preparing = false;
    }

    this.run = run;
    this.deliver(run, 0, false);
  }

  cancel(): void {
    if (this.run) this.finish(this.run, 'cancelled');
  }

  targetLost(): void {
    if (this.run) this.finish(this.run, 'targetLost');
  }

  private tick(run: Run, time: number): void {
    if (this.run !== run) return;
    run.handle = undefined;
    if (!Number.isFinite(time)) {
      this.requestFrame(run);
      return;
    }
    if (!run.renderer.available()) {
      this.finish(run, 'targetLost');
      return;
    }
    run.elapsed = Math.min(Number.MAX_VALUE, Math.max(run.elapsed, time - run.start));
    const finished = run.elapsed >= run.totalDuration;
    this.deliver(run, finished ? run.duration : iterationTime(run.elapsed, run.duration), finished);
  }

  private deliver(run: Run, time: number, finished: boolean): void {
    try {
      run.renderer.apply(run.sampler.sample(time));
      if (this.run !== run) return;
      if (finished) this.finish(run, 'finished');
      else this.requestFrame(run);
    } catch (error) {
      this.finish(run, 'cancelled');
      throw error;
    }
  }

  private requestFrame(run: Run): void {
    run.handle = this.clock.request(seconds => this.tick(run, seconds));
  }

  private finish(run: Run, outcome: MotionOutcome): void {
    if (this.run !== run) return;
    this.run = undefined;
    if (run.handle !== undefined) this.clock.cancel(run.handle);
    run.completion?.(outcome);
  }
}

function iterationTime(elapsed: number, duration: number): number {
  if (elapsed < duration) return elapsed;
  const nearest = Math.round(elapsed / duration);
  if (nearest < 2 ** 52 && nearest * duration === elapsed) return 0;
  return elapsed % duration;
}

import type { CompiledMotion, MotionBaselines, MotionSample, MotionSampler } from './core.js';

export type MotionOutcome = 'finished' | 'cancelled' | 'targetLost';
export type MotionDirection = 'forward' | 'backward';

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

interface Flight {
  start: number;
  position: number;
  direction: MotionDirection;
  elapsed: number;
  handle?: number;
}

interface Run {
  position: number;
  duration: number;
  totalDuration: number;
  retained: boolean;
  started: boolean;
  sampler: MotionSampler;
  renderer: Renderer;
  completion?: (outcome: MotionOutcome) => void;
  flight?: Flight;
}

export class MotionPlayback {
  private run?: Run;
  private preparing = false;

  constructor(private readonly clock: MotionClock) {}

  get isRunning(): boolean { return this.run?.flight !== undefined; }
  get isPrepared(): boolean { return this.run !== undefined; }
  get currentTime(): number { return this.run?.position ?? 0; }
  get duration(): number { return this.run?.totalDuration ?? 0; }

  play(
    motion: CompiledMotion,
    repeating: MotionRepeat,
    renderer: Renderer,
    completion?: (outcome: MotionOutcome) => void,
    prepareOnly = false,
  ): void {
    if (this.run || this.preparing) throw new Error('Motion player is already running');
    if (repeating !== 'forever' && (!Number.isSafeInteger(repeating) || repeating <= 0)) {
      throw new RangeError('Motion repeat count must be a positive safe integer');
    }
    const totalDuration = repeating === 'forever' ? Infinity : motion.duration * repeating;
    if (repeating !== 'forever' && !Number.isFinite(totalDuration)) throw new RangeError('Motion repeat duration overflows timeline time');
    if (motion.targets.length === 0) {
      if (!prepareOnly) completion?.('finished');
      return;
    }

    let start: number | undefined;
    let run: Run;
    this.preparing = true;
    try {
      const sampler = motion.resolve(renderer.capture());
      if (!renderer.available()) throw new Error('A Motion target was lost during preflight');
      if (!prepareOnly) start = this.clockTime();
      run = {
        position: 0, duration: motion.duration, totalDuration, retained: prepareOnly, started: false,
        sampler, renderer, completion,
      };
    } finally {
      this.preparing = false;
    }

    this.run = run;
    if (start !== undefined) this.begin(run, 'forward', start);
  }

  resume(direction: MotionDirection): void {
    const run = this.run;
    if (!run?.retained || run.flight?.direction === direction) return;
    const flight = run.flight;
    const time = this.clockTime();
    if (this.run !== run || run.flight !== flight) return;

    if (direction === 'forward' && run.position === run.totalDuration) run.position = 0;
    if (direction === 'backward' && run.position === 0) {
      run.position = Number.isFinite(run.totalDuration) ? run.totalDuration : run.duration;
    }
    this.begin(run, direction, time);
  }

  pause(): void {
    if (this.run?.retained) this.stopFlight(this.run);
  }

  seek(seconds: number): void {
    if (!Number.isFinite(seconds)) throw new RangeError('Motion seek time must be finite');
    const run = this.run;
    if (!run?.retained) return;
    const position = Math.max(0, Math.min(run.totalDuration, seconds));
    const flight = run.flight;
    if (flight) {
      const time = this.clockTime();
      if (this.run !== run || run.flight !== flight) return;
      run.position = position;
      this.begin(run, flight.direction, time);
    } else if (this.targetsAreAvailable(run)) {
      run.position = position;
      this.apply(run);
    }
  }

  cancel(): void {
    if (this.run) this.finish(this.run, 'cancelled');
  }

  targetLost(): void {
    if (this.run) this.finish(this.run, 'targetLost');
  }

  private clockTime(): number {
    const time = this.clock.now();
    if (!Number.isFinite(time)) throw new RangeError('Motion clock time must be finite');
    return time;
  }

  private begin(run: Run, direction: MotionDirection, start: number): void {
    this.stopFlight(run);
    const flight: Flight = { direction, start, position: run.position, elapsed: 0 };
    run.flight = flight;
    run.started = true;
    if (run.retained && !this.targetsAreAvailable(run)) return;
    if (this.run !== run || run.flight !== flight) return;
    this.apply(run);
    if (this.run === run && run.flight === flight) this.requestFrame(run, flight);
  }

  private targetsAreAvailable(run: Run): boolean {
    const available = run.renderer.available();
    if (this.run !== run) return false;
    if (!available) this.finish(run, 'targetLost');
    return available;
  }

  private tick(run: Run, flight: Flight, time: number): void {
    if (this.run !== run || run.flight !== flight) return;
    flight.handle = undefined;
    if (!Number.isFinite(time)) {
      this.requestFrame(run, flight);
      return;
    }
    if (!this.targetsAreAvailable(run) || run.flight !== flight) return;

    flight.elapsed = Math.min(Number.MAX_VALUE, Math.max(flight.elapsed, time - flight.start));
    if (flight.direction === 'forward') {
      run.position = Math.min(run.totalDuration, Number.MAX_VALUE, flight.position + flight.elapsed);
    } else {
      run.position = Math.max(0, flight.position - flight.elapsed);
    }
    const finished = flight.direction === 'forward' ? run.position === run.totalDuration : run.position === 0;
    this.apply(run);
    if (this.run !== run || run.flight !== flight) return;
    if (finished) this.finish(run, 'finished');
    else this.requestFrame(run, flight);
  }

  private apply(run: Run): void {
    try {
      const local = run.position === run.totalDuration ? run.duration : iterationTime(run.position, run.duration);
      run.renderer.apply(run.sampler.sample(local));
    } catch (error) {
      this.finish(run, 'cancelled');
      throw error;
    }
  }

  private requestFrame(run: Run, flight: Flight): void {
    try {
      flight.handle = this.clock.request(seconds => this.tick(run, flight, seconds));
    } catch (error) {
      this.finish(run, 'cancelled');
      throw error;
    }
  }

  private stopFlight(run: Run): void {
    const handle = run.flight?.handle;
    run.flight = undefined;
    if (handle !== undefined) this.clock.cancel(handle);
  }

  private finish(run: Run, outcome: MotionOutcome): void {
    if (this.run !== run) return;
    if (!run.retained || outcome !== 'finished') this.run = undefined;
    this.stopFlight(run);
    if (!run.started) return;
    run.started = false;
    run.completion?.(outcome);
  }
}

function iterationTime(elapsed: number, duration: number): number {
  if (elapsed < duration) return elapsed;
  const nearest = Math.round(elapsed / duration);
  if (nearest < 2 ** 52 && nearest * duration === elapsed) return 0;
  return elapsed % duration;
}

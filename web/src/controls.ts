import { prefersReducedMotion, type MotionPlayer, type MotionPlayOptions } from './dom.js';
import type { MotionDirection, MotionRepeat } from './playback.js';

export type UseMotionOptions = MotionPlayOptions;

export interface MotionPlaybackDirection {
  play(): void;
}

export interface MotionControls {
  /** Returns a stable ref for one target in this scene. */
  target(id: string): (element: HTMLElement | null) => void;
  readonly isPlaying: boolean;
  readonly currentTime: number;
  readonly duration: number;
  readonly forward: MotionPlaybackDirection;
  readonly backward: MotionPlaybackDirection;
  /** Starts or resumes forward playback. */
  play(): void;
  restart(): void;
  pause(): void;
  /** Applies the frame at an absolute time in seconds. */
  seek(seconds: number): void;
  /** Cancels the active run and leaves its last frame in place. */
  cancel(): void;
}

export function createMotionControls(
  player: MotionPlayer,
  inputs: () => { document: unknown; options?: UseMotionOptions },
): { controls: MotionControls; dispose(): void } {
  const refs = new Map<string, ReturnType<MotionControls['target']>>();
  let prepared: { document: unknown; reducedMotion: boolean; repeating: MotionRepeat } | undefined;

  function dispose(): void {
    prepared = undefined;
    player.cancel();
  }

  function prepare(): boolean {
    const { document, options } = inputs();
    const reducedMotion = options?.reducedMotion ?? prefersReducedMotion();
    const repeating = options?.repeating ?? 1;
    if (player.isPrepared && prepared && prepared.document === document &&
        prepared.reducedMotion === reducedMotion && prepared.repeating === repeating) return true;

    dispose();
    const snapshot = { document, reducedMotion, repeating };
    player.prepare(document, {
      reducedMotion, repeating,
      onComplete(outcome) {
        if (prepared === snapshot) inputs().options?.onComplete?.(outcome);
      },
    });
    if (!player.isPrepared) return false;
    prepared = snapshot;
    return true;
  }

  function play(direction: MotionDirection, restart = false): void {
    if (!prepare()) {
      inputs().options?.onComplete?.('finished');
      return;
    }
    if (restart) {
      player.pause();
      player.seek(0);
    }
    player.resume(direction);
  }

  return {
    dispose,
    controls: {
      target(id) {
        const cached = refs.get(id);
        if (cached) return cached;

        let binding: { element: HTMLElement; release: () => void } | undefined;
        const ref = (element: HTMLElement | null) => {
          if (!element) {
            const previous = binding;
            binding = undefined;
            previous?.release();
          } else if (!binding) {
            binding = { element, release: player.bind(id, element) };
          } else if (binding.element !== element) {
            throw new Error(`Motion target "${id}" is attached to more than one element`);
          }
        };
        refs.set(id, ref);
        return ref;
      },
      get isPlaying() { return player.isRunning; },
      get currentTime() { return player.currentTime; },
      get duration() { return player.duration; },
      forward: { play: () => play('forward') },
      backward: { play: () => play('backward') },
      play: () => play('forward'),
      restart: () => play('forward', true),
      pause() { player.pause(); },
      seek(seconds) {
        if (!Number.isFinite(seconds)) throw new RangeError('Motion seek time must be finite');
        if (prepare()) player.seek(seconds);
      },
      cancel() {
        player.cancel();
      },
    },
  };
}

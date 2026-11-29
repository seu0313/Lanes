import type { MotionPlayer, MotionPlayOptions } from './dom.js';

export type UseMotionOptions = MotionPlayOptions;

export interface MotionControls {
  /** Returns a stable ref for one target in this scene. */
  target(id: string): (element: HTMLElement | null) => void;
  /** Plays the current document, replacing any run started by these controls. */
  play(): void;
  /** Cancels the active run and leaves its last frame in place. */
  cancel(): void;
}

export function createMotionControls(
  player: MotionPlayer,
  inputs: () => { document: unknown; options?: UseMotionOptions },
): { controls: MotionControls; dispose(): void } {
  const refs = new Map<string, ReturnType<MotionControls['target']>>();
  let currentRun: object | undefined;

  function dispose(): void {
    currentRun = undefined;
    player.cancel();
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
      play() {
        dispose();
        const run = {};
        currentRun = run;
        const { document, options } = inputs();
        try {
          player.play(document, {
            ...options,
            onComplete(outcome) {
              if (currentRun !== run) return;
              currentRun = undefined;
              inputs().options?.onComplete?.(outcome);
            },
          });
        } catch (error) {
          if (currentRun === run) currentRun = undefined;
          throw error;
        }
      },
      cancel() {
        player.cancel();
      },
    },
  };
}

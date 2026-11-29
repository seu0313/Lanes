import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type RefCallback } from 'react';
import { createMotionControls, type MotionControls, type UseMotionOptions } from './controls.js';
import { MotionPlayer } from './dom.js';

const useCommitEffect = typeof window === 'undefined' ? useEffect : useLayoutEffect;

/** Owns a scene's target refs and playback. Start it after the targets mount. */
export function useMotion(document: unknown, options?: UseMotionOptions): MotionControls {
  const inputs = useRef({ document, options });
  const [scene] = useState(() => createMotionControls(new MotionPlayer(), () => inputs.current));

  useCommitEffect(() => { inputs.current = { document, options }; }, [document, options]);
  useCommitEffect(() => scene.dispose, [scene]);

  return scene.controls;
}

/** Owns a player and cancels it when the owner unmounts. */
export function useMotionPlayer(): MotionPlayer {
  const [player] = useState(() => new MotionPlayer());
  useEffect(() => () => player.cancel(), [player]);
  return player;
}

/** Attaches an addressed target while the element is mounted. Call once for each target. */
export function useMotionTarget<T extends HTMLElement = HTMLElement>(player: MotionPlayer, id: string): RefCallback<T> {
  const registration = useMemo<{ release?: () => void }>(() => ({}), [player, id]);
  return useCallback((element: T | null) => {
    registration.release?.();
    registration.release = element ? player.bind(id, element) : undefined;
  }, [id, player, registration]);
}

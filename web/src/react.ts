import { useCallback, useEffect, useMemo, useState, type RefCallback } from 'react';
import { MotionPlayer } from './dom.js';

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

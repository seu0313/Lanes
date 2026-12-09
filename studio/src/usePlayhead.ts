import { useEffect, useRef, useState } from 'react';
import { clampTime, initialPlayhead, play, seek, tick, type Direction, type Playhead } from './playhead';

export function usePlayhead(duration: number, startAtEnd: boolean) {
  const [head, setHead] = useState<Playhead>(() => ({ ...initialPlayhead, time: startAtEnd ? duration : 0 }));
  const live = useRef(head);

  function update(next: Playhead) {
    live.current = next;
    setHead(next);
  }

  useEffect(() => {
    if (!head.playing) return;
    let frame: number;
    function advance(now: number) {
      const next = tick(live.current, duration, now);
      update(next);
      if (next.playing) frame = requestAnimationFrame(advance);
    }
    frame = requestAnimationFrame(advance);
    return () => cancelAnimationFrame(frame);
  }, [duration, head.playing]);

  return {
    ...head,
    time: clampTime(head.time, duration),
    play: (direction: Direction) => update(play(live.current, duration, direction, performance.now())),
    pause: () => update({ ...tick(live.current, duration, performance.now()), playing: false }),
    seek: (time: number) => update(seek(live.current, time, duration, performance.now())),
    reset: (time = 0) => update({ ...initialPlayhead, time }),
  };
}

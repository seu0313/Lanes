export type Direction = 1 | -1;

export interface Playhead {
  time: number;
  originTime: number;
  direction: Direction;
  playing: boolean;
  timestamp: number;
}

export const initialPlayhead: Playhead = { time: 0, originTime: 0, direction: 1, playing: false, timestamp: 0 };

export function clampTime(time: number, duration: number) {
  return Math.min(duration, Math.max(0, time));
}

export function tick(head: Playhead, duration: number, now: number): Playhead {
  if (!head.playing) return head;
  const time = clampTime(head.originTime + head.direction * Math.max(0, now - head.timestamp) / 1000, duration);
  return { ...head, time, playing: head.direction === 1 ? time < duration : time > 0 };
}

export function play(head: Playhead, duration: number, direction: Direction, now: number): Playhead {
  const current = tick(head, duration, now);
  const time = direction === 1 && current.time >= duration ? 0
    : direction === -1 && current.time <= 0 ? duration : current.time;
  return { direction, time, originTime: time, playing: duration > 0, timestamp: now };
}

export function seek(head: Playhead, time: number, duration: number, now: number): Playhead {
  if (!Number.isFinite(time)) return head;
  const position = clampTime(time, duration);
  return { ...head, time: position, originTime: position, timestamp: now };
}

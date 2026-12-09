import { useReducer } from 'react';
import type { Project } from './project';

type Update = Project | ((previous: Project) => Project);

interface History {
  past: readonly Project[];
  present: Project;
  future: readonly Project[];
  merge?: { key: string; time: number };
}

type Action =
  | { type: 'edit'; update: Update; key?: string; time: number }
  | { type: 'undo' }
  | { type: 'redo' };

const limit = 50;

export function newHistory(present: Project): History {
  return { past: [], present, future: [] };
}

export function projectHistory(history: History, action: Action): History {
  const { past, present, future, merge } = history;
  if (action.type === 'undo') {
    const previous = past.at(-1);
    return previous ? { past: past.slice(0, -1), present: previous, future: [present, ...future] } : history;
  }
  if (action.type === 'redo') {
    const [next, ...remaining] = future;
    return next ? { past: [...past, present], present: next, future: remaining } : history;
  }
  const next = typeof action.update === 'function' ? action.update(present) : action.update;
  if (next === present) return history;
  const merged = action.key && merge?.key === action.key && action.time - merge.time < 600;
  return {
    past: merged ? past : [...past.slice(-(limit - 1)), present],
    present: next,
    future: [],
    ...(action.key && { merge: { key: action.key, time: action.time } }),
  };
}

export function useProjectHistory(initial: Project) {
  const [history, dispatch] = useReducer(projectHistory, initial, newHistory);
  return {
    project: history.present,
    edit: (update: Update, key?: string) => dispatch({ type: 'edit', update, ...(key && { key }), time: Date.now() }),
    undo: () => dispatch({ type: 'undo' }),
    redo: () => dispatch({ type: 'redo' }),
    canUndo: history.past.length > 0,
    canRedo: history.future.length > 0,
  };
}

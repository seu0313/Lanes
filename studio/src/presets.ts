import type { MotionStep } from '../../react/src/core.js';
import type { Layer } from './scene';

export const presetLabels = {
  fadeIn: 'Fade in',
  fadeOut: 'Fade out',
  slideIn: 'Slide up',
  pop: 'Pop in',
  pulse: 'Pulse',
  spin: 'Spin',
} as const;

export type Preset = keyof typeof presetLabels;

export function presetSteps(preset: Preset, layer: Layer): readonly MotionStep[] {
  const enter = { property: 'opacity', from: 0, to: layer.opacity || 1 } as const;

  switch (preset) {
    case 'fadeIn': return [{ duration: 0.3, easing: { type: 'easeOut' }, effects: [enter] }];
    case 'fadeOut': return [{ duration: 0.3, easing: { type: 'easeIn' }, effects: [{ property: 'opacity', to: 0 }] }];
    case 'slideIn': return [{ duration: 0.4, easing: { type: 'easeOut' },
      effects: [enter, { property: 'translateY', from: 28, to: 0 }] }];
    case 'pop': return [{ duration: 0.45, easing: { type: 'spring', dampingRatio: 0.62, stiffness: 160 },
      effects: [enter, { property: 'scale', from: 0.7, to: 1 }] }];
    case 'pulse': return [
      { duration: 0.18, easing: { type: 'easeOut' }, effects: [{ property: 'scale', to: 1.12 }] },
      { duration: 0.24, easing: { type: 'easeInOut' }, effects: [{ property: 'scale', to: 1 }] },
    ];
    case 'spin': return [{ duration: 0.7, easing: { type: 'easeInOut' },
      effects: [{ property: 'rotateZ', from: layer.rotation, to: layer.rotation + Math.PI * 2 }] }];
  }
}

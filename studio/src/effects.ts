import type { MotionEffect } from '../../react/src/core.js';
import { hexColor } from './scene';

export const effectLabels = {
  translateX: 'Move X', translateY: 'Move Y', translateZ: 'Move Z',
  scale: 'Scale', scaleX: 'Scale X', scaleY: 'Scale Y', scaleZ: 'Scale Z',
  rotateX: 'Rotate X', rotateY: 'Rotate Y', rotateZ: 'Rotate Z',
  opacity: 'Opacity', backgroundColor: 'Background color',
} as const;

type EffectProperty = MotionEffect['property'];
export const effectProperties = Object.keys(effectLabels) as EffectProperty[];
const scaleAxes: readonly EffectProperty[] = ['scaleX', 'scaleY', 'scaleZ'];

export function canAddEffect(effects: readonly MotionEffect[], property: EffectProperty) {
  return effects.every(effect => effect.property !== property
    && !(property === 'scale' && scaleAxes.includes(effect.property))
    && !(effect.property === 'scale' && scaleAxes.includes(property)));
}

export function defaultEffect(property: EffectProperty): MotionEffect {
  if (property === 'backgroundColor') return { property, to: hexColor('#7d71fb') };
  return { property, to: property === 'opacity' || property.startsWith('scale') ? 1 : 0 };
}

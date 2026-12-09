import { compileMotion, type MotionDocument, type MotionEffect, type MotionValues } from '../vendor/motion/core';
import arrival from '../vendor/motion/arrival.motion.json';
import { translator, type Translate } from './localization';
import { clear, emptyScene, hexColor, layerId, makeLayer, validateScene, white, type Layer, type Scene } from './scene';

export interface Project {
  kind: 'motion-project';
  version: 1;
  name: string;
  scene: Scene;
  motion: MotionDocument;
}

export function newProject(name = 'Untitled animation', scene = emptyScene()): Project {
  return { kind: 'motion-project', version: 1, name, scene, motion: { version: 1, nodes: [] } };
}

export function demoProject(t: Translate = translator('en')): Project {
  const scene = emptyScene();
  scene.background = hexColor('#14192b');
  const text = (id: string, name: string, content: string, x: number, y: number, width: number, fontSize: number, color = white): Layer => ({
    ...makeLayer(id, name, 'text', x, y), text: content, width, height: fontSize + 12, fontSize, textColor: color,
  });

  scene.start = [
    { ...makeLayer('card', t('Boarding pass'), 'shape', 128, 67), width: 384, height: 169, radius: 19,
      color: hexColor('#7162ec'), decoration: 'boarding-pass' },
    { ...makeLayer('badge', t('Confirmation badge'), 'text', 298, 254), width: 44, height: 44, radius: 22,
      color: hexColor('#273854'), fontSize: 25, text: '✓', textColor: hexColor('#9aedd1') },
    text('title', t('Arrival title'), t('Arrival confirmed'), 95, 309, 450, 30),
    text('detail', t('Supporting text'), t('Your Kyoto pass is ready.'), 135, 348, 370, 15, hexColor('#aeb9d6')),
    { ...text('action', t('Replay button'), t('Replay'), 276, 382, 88, 13), height: 29, radius: 6, color: hexColor('#303953') },
  ];
  const project = newProject(t('Arrival'), scene);
  compileMotion(arrival);
  return { ...project, motion: arrival as MotionDocument };
}

export function readProject(input: unknown, name: string): Project {
  if (typeof input !== 'object' || input === null) throw new Error('Choose a Motion JSON or Studio project file.');
  const file = input as Record<string, unknown>;
  if (file.kind === 'motion-project' || file.kind === 'motion-scene') {
    if (file.version !== 1 || typeof file.name !== 'string') throw new Error('Unsupported Studio file version.');
    validateScene(file.scene);
    if (file.kind === 'motion-scene') return newProject(file.name, file.scene);
    compileMotion(file.motion);
    return { ...newProject(file.name, file.scene), motion: file.motion as MotionDocument };
  }
  const regular = compileMotion(input);
  const reduced = compileMotion(input, { reducedMotion: true });
  const ids = [...new Set([...regular.targets, ...reduced.targets].map(target => target.id))];
  const scene = emptyScene();
  scene.height = Math.max(scene.height, Math.ceil(ids.length / 3) * 118 + 40);
  scene.start = ids.map((id, index) => ({
    ...makeLayer(id, id, 'text', 46 + index % 3 * 184, 45 + Math.floor(index / 3) * 118),
    color: hexColor('#374166'), radius: 8, height: 78,
  }));
  return { ...newProject(name, scene), motion: input as MotionDocument };
}

export function collectIds(project: Project) {
  return new Set([...project.scene.start, ...(project.scene.end ?? [])].map(layer => layer.id));
}

export const layerKindLabels = { shape: 'Rectangle', text: 'Text', image: 'Image' } as const;

export function addLayer(project: Project, state: 'start' | 'end', kind: Layer['kind'], image?: string,
  point?: { x: number; y: number }, name: string = layerKindLabels[kind]) {
  const id = layerId(layerKindLabels[kind], collectIds(project));
  const layers = project.scene[state] ?? [];
  const offset = layers.length % 5 * 14;
  const layer = makeLayer(id, name, kind, project.scene.width / 2 - 80 + offset, project.scene.height / 2 - 40 + offset, image);
  if (point) {
    layer.x = Math.round(point.x - layer.width / 2);
    layer.y = Math.round(point.y - layer.height / 2);
  }
  return { project: { ...project, scene: { ...project.scene, [state]: [...layers, layer] } }, layer };
}

export function layerBaseline(layer: Layer): MotionValues {
  return { rotateZ: layer.rotation, opacity: layer.opacity, backgroundColor: layer.color };
}

function sameColor(a = clear, b = clear) {
  return a.red === b.red && a.green === b.green && a.blue === b.blue && a.alpha === b.alpha;
}

export type MatchMode = 'id' | 'name';
export interface Pair {
  start: Layer;
  end: Layer;
}

export function matchLayers(scene: Scene, mode: MatchMode, manual: ReadonlyMap<string, string | null> = new Map()) {
  const end = scene.end ?? [];
  const claimed = new Set([...manual.values()].filter(id => id !== null));
  const used = new Set<string>();
  const candidates = new Map<string, string>();
  const pairs: Pair[] = [];
  const unmatched: Layer[] = [];
  const startKeys = new Map<string, number>();
  const endKeys = new Map<string, Layer[]>();
  for (const layer of scene.start) {
    const key = layer[mode];
    startKeys.set(key, (startKeys.get(key) ?? 0) + 1);
  }
  for (const layer of end) {
    const key = layer[mode];
    endKeys.set(key, [...(endKeys.get(key) ?? []), layer]);
  }
  for (const start of scene.start) {
    const explicit = manual.get(start.id);
    const options = endKeys.get(start[mode]) ?? [];
    const matched = explicit !== undefined ? end.find(layer => layer.id === explicit && !used.has(layer.id))
      : startKeys.get(start[mode]) === 1 && options.length === 1 && !claimed.has(options[0].id) ? options[0] : undefined;
    if (matched) {
      pairs.push({ start, end: matched });
      candidates.set(start.id, matched.id);
      used.add(matched.id);
    } else {
      unmatched.push(start);
    }
  }
  return { pairs, unmatched, missingInStart: end.filter(layer => !used.has(layer.id)), candidates };
}

export function pairEffects({ start, end }: Pair): MotionEffect[] {
  if (start.sourceIssue || end.sourceIssue) throw new Error(start.sourceIssue || end.sourceIssue);
  if (start.kind !== end.kind || start.decoration !== end.decoration
    || (start.kind === 'image' && start.image !== end.image)
    || (start.kind === 'text' && (start.text !== end.text || start.fontSize !== end.fontSize || !sameColor(start.textColor, end.textColor)))) {
    throw new Error('Layer appearance or content changed.');
  }

  const scaleX = end.width / start.width;
  const scaleY = end.height / start.height;
  const epsilon = 0.00001;
  if (Math.abs(start.radius * scaleX - end.radius) > epsilon || Math.abs(start.radius * scaleY - end.radius) > epsilon) {
    throw new Error('This change in the rendered corner radius needs manual editing.');
  }
  if (Math.abs(scaleX - scaleY) > epsilon && Math.abs(Math.sin(end.rotation)) > epsilon) {
    throw new Error('This non-uniform resize combined with rotation cannot match the end pose.');
  }
  const changes: MotionEffect[] = [];
  function number(property: Exclude<MotionEffect['property'], 'backgroundColor'>, from: number, to: number) {
    if (Math.abs(from - to) > epsilon) changes.push({ property, from, to });
  }
  const rotationDelta = Math.atan2(Math.sin(end.rotation - start.rotation), Math.cos(end.rotation - start.rotation));
  number('translateX', 0, end.x + end.width / 2 - (start.x + start.width / 2));
  number('translateY', 0, end.y + end.height / 2 - (start.y + start.height / 2));
  number('rotateZ', start.rotation, start.rotation + rotationDelta);
  number('scaleX', 1, scaleX);
  number('scaleY', 1, scaleY);
  number('opacity', start.opacity, end.opacity);
  if (!sameColor(start.color, end.color)) changes.push({ property: 'backgroundColor', from: start.color, to: end.color });
  return changes;
}

export function generateTransition(pairs: Pair[], excluded: ReadonlySet<string>): MotionDocument['nodes'] {
  const tracks = pairs.filter(pair => !excluded.has(pair.start.id)).flatMap(pair => {
    const effects = pairEffects(pair);
    return effects.length ? [{ type: 'track' as const, target: pair.start.id,
      steps: [{ duration: 0.3, easing: { type: 'easeInOut' as const }, effects }] }] : [];
  });
  return tracks.length ? [{ type: 'parallel', children: tracks }] : [];
}

export function duplicateLayer(project: Project, state: 'start' | 'end', id: string, t: Translate = translator('en')) {
  const source = project.scene[state]?.find(layer => layer.id === id);
  if (!source) return;
  const ids = collectIds(project);
  const names = new Set([...project.scene.start, ...(project.scene.end ?? [])].map(layer => layer.name));
  const base = t('{name} copy', { name: source.name });
  let name = base;
  for (let suffix = 2; names.has(name); suffix++) name = `${base} ${suffix}`;
  const copyId = layerId(name, ids);
  const pair = project.scene.end && matchLayers(project.scene, project.scene.matchBy ?? 'id').pairs
    .find(pair => pair[state].id === id);
  function copy(layers: Layer[], sourceId: string | undefined) {
    return layers.flatMap(layer => layer.id === sourceId ? [layer, {
      ...layer, id: copyId, name, x: layer.x + 16, y: layer.y + 16,
    }] : [layer]);
  }
  const scene = {
    ...project.scene,
    start: copy(project.scene.start, state === 'start' ? id : pair?.start.id),
    ...(project.scene.end && { end: copy(project.scene.end, state === 'end' ? id : pair?.end.id) }),
  };
  return { project: { ...project, scene }, id: copyId };
}

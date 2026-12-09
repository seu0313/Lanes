import assert from 'node:assert/strict';
import { test } from 'node:test';
import { compileMotion, type LanesDocument } from '../../react/src/core.js';
import { canAddEffect, defaultEffect } from '../src/effects';
import { newHistory, projectHistory } from '../src/history';
import { initialPlayhead, play, seek, tick } from '../src/playhead';
import { presetLabels, presetSteps, type Preset } from '../src/presets';
import { addLayer, demoProject, duplicateLayer, generateTransition, matchLayers, newProject, pairEffects, readProject } from '../src/project';
import { emptyScene, hexColor, makeLayer } from '../src/scene';
import { editNode, editNodes, editLaneSteps, layoutBlocks, nodeAt, nodesFor, setStepDuration } from '../src/timeline';

test('forward, reverse and seek produce the same Arrival frames', () => {
  for (const reducedMotion of [false, true]) {
    const compiled = compileMotion(demoProject().motion, { reducedMotion });
    const sampler = compiled.resolve();
    const duration = compiled.duration;
    const forward = play(initialPlayhead, duration, 1, 0);
    const reverse = play(initialPlayhead, duration, -1, 0);
    const boundary = reducedMotion ? duration : 0.25;
    for (const time of [0, boundary, duration * 0.5, duration]) {
      const position = seek(initialPlayhead, time, duration, 0).time;
      const fromStart = tick(forward, duration, time * 1000).time;
      const fromEnd = tick(reverse, duration, (duration - time) * 1000).time;
      assert.ok(Math.abs(position - fromEnd) < 1e-12);
      assert.deepEqual(sampler.sample(position), sampler.sample(fromStart));
      assert.deepEqual(sampler.sample(position), sampler.sample(Math.round(fromEnd * 1e12) / 1e12));
    }
  }
});

test('a running seek reanchors the clock and direction changes preserve the position', () => {
  let head = play(initialPlayhead, 3, -1, 100);
  head = seek(head, 1.5, 3, 1100);
  assert.equal(head.playing, true);
  assert.equal(head.direction, -1);
  assert.equal(tick(head, 3, 1350).time, 1.25);
  head = play(head, 3, 1, 1350);
  assert.equal(head.time, 1.25);
  assert.equal(tick(head, 3, 1600).time, 1.5);
  assert.equal(tick(head, 3, 4000).playing, false);
  assert.equal(play(seek(head, 9, 3, 1500), 3, 1, 1500).time, 0);
  assert.equal(seek(initialPlayhead, -10, 3, 0).time, 0);
  assert.equal(seek(initialPlayhead, 9, 3, 0).playing, false);
  assert.equal(play(initialPlayhead, 0, 1, 0).playing, false);
});

test('layout follows existing nested schedules and edits preserve sibling paths', () => {
  const project = demoProject();
  const original = nodesFor(project.motion, 'nodes');
  const blocks = layoutBlocks(original);
  assert.equal(Math.max(...blocks.map(block => block.end)), compileMotion(project.motion).duration);
  assert.equal(blocks.find(block => block.target === 'title' && block.start > 0)?.start, 0.35);
  const root = editNodes(original, [0], list => [...list, { type: 'serial', children: [] }]);
  const updated = editNode(root, [0, 2], group => group.type !== 'lane' ? { ...group, type: 'stagger', delay: 0.3 } : group);
  assert.deepEqual(nodeAt(updated, [0, 2]), { type: 'stagger', delay: 0.3, children: [] });
  assert.equal(nodeAt(original, [0, 2]), undefined);
});

test('two poses produce centered translation, rotation, color and opacity in a portable lane', () => {
  const start = { ...makeLayer('card', 'Card', 'shape', 20, 30), opacity: 0, radius: 0, rotation: 0.1 };
  const end = { ...start, x: 30, y: 40, width: start.width * 2, height: start.height * 2,
    opacity: 1, rotation: 0.4, color: hexColor('#4af0bc') };
  const motion: LanesDocument = { version: 1, nodes: generateTransition([{ start, end }], new Set()) };
  const compiled = compileMotion(JSON.parse(JSON.stringify(motion)));
  assert.equal(compiled.duration, 0.3);
  const sampler = compiled.resolve();
  assert.equal(sampler.sample(0).card?.opacity, 0);
  const frame = sampler.sample(0.3).card;
  assert.ok(frame, 'The card is sampled at the end of the transition');
  assert.equal(frame.translateX, 90);
  assert.equal(frame.translateY, 58);
  assert.ok(frame.rotateZ !== undefined && Math.abs(frame.rotateZ - 0.4) < 1e-10);
  assert.equal(frame.opacity, 1);
  assert.deepEqual(frame.backgroundColor, end.color);
  assert.throws(() => pairEffects({ start, end: { ...end, width: 50 } }), /non-uniform resize/);
  assert.throws(() => pairEffects({ start, end: { ...end, sourceIssue: 'Mask not supported' } }), /Mask/);
});

test('duplicate names require a mapping and every end layer is assigned at most once', () => {
  const scene = emptyScene();
  scene.start = [makeLayer('a', 'Tile', 'shape', 1, 2), makeLayer('b', 'Tile', 'shape', 3, 4)];
  scene.end = [makeLayer('c', 'Tile', 'shape', 2, 3), makeLayer('d', 'Tile', 'shape', 7, 8)];
  assert.equal(matchLayers(scene, 'name').unmatched.length, 2);
  const matches = matchLayers(scene, 'name', new Map([['a', 'd'], ['b', 'c']]));
  assert.deepEqual([...matches.candidates], [['a', 'd'], ['b', 'c']]);
  assert.deepEqual(matches.missingInStart, []);
  assert.equal(matchLayers(scene, 'name', new Map([['a', 'd'], ['b', 'd']])).pairs.length, 1);
});

test('reopening projects preserves target IDs and both branches, raw Motion gets stand-ins', () => {
  const demo = demoProject();
  assert.deepEqual(readProject(JSON.parse(JSON.stringify(demo)), ''), demo);
  const motion = readProject(demo.motion, 'Portable');
  assert.equal(motion.name, 'Portable');
  assert.deepEqual(new Set(motion.scene.start.map(layer => layer.id)), new Set(demo.scene.start.map(layer => layer.id)));
  assert.throws(() => readProject({ ...demo, scene: { ...demo.scene, start: [demo.scene.start[0], demo.scene.start[0]] } }, ''), /duplicate target/);
  const scene = readProject({ kind: 'lanes-scene', version: 1, name: 'Figma', scene: demo.scene }, '');
  assert.deepEqual(scene, newProject('Figma', demo.scene));
});

test('history groups rapid edits to one field and a new edit discards the redo branch', () => {
  const project = newProject('Initial');
  let history = newHistory(project);
  history = projectHistory(history, { type: 'edit', update: { ...project, name: 'One' }, key: 'name', time: 100 });
  history = projectHistory(history, { type: 'edit', update: { ...project, name: 'Two' }, key: 'name', time: 200 });
  assert.equal(history.past.length, 1);
  history = projectHistory(history, { type: 'undo' });
  assert.equal(history.present, project);
  history = projectHistory(history, { type: 'redo' });
  assert.equal(history.present.name, 'Two');
  history = projectHistory(history, { type: 'undo' });
  history = projectHistory(history, { type: 'edit', update: { ...project, name: 'Replacement' }, key: 'name', time: 300 });
  assert.equal(projectHistory(history, { type: 'redo' }).present.name, 'Replacement');
});

test('layer duplication keeps both imported poses paired with a new stable target ID', () => {
  const scene = emptyScene();
  scene.matchBy = 'name';
  scene.start = [makeLayer('start-card', 'Card', 'shape', 10, 20)];
  scene.end = [makeLayer('end-card', 'Card', 'shape', 60, 20)];
  const copy = duplicateLayer(newProject('Paired', scene), 'end', 'end-card');
  assert.ok(copy);
  const copied = matchLayers(copy.project.scene, 'name').pairs.find(pair => pair.start.id === copy.id);
  assert.ok(copied);
  assert.equal(copied.start.x, 26);
  assert.equal(copied.end.x, 76);
  assert.equal(copied.end.id, copy.id);
  assert.deepEqual([scene.start[0]?.id, scene.end[0]?.id], ['start-card', 'end-card']);
});

test('presets and nested trim edits remain portable timelines', () => {
  const layer = makeLayer('card', 'Card', 'shape', 0, 0);
  for (const preset of Object.keys(presetLabels) as Preset[]) {
    const steps = presetSteps(preset, layer);
    const nodes = [{ type: 'serial', children: [{ type: 'lane', target: layer.id, steps }] }] as const;
    const edited = setStepDuration(nodes, [0, 0], 0, 0.55);
    assert.equal(layoutBlocks(edited)[0]?.step.duration, 0.55);
    assert.equal(layoutBlocks(nodes)[0]?.step, steps[0]);
    assert.equal(setStepDuration(nodes, [0, 0], 0, -1), nodes);
    const compiled = compileMotion({ version: 1, nodes: edited });
    assert.ok(compiled.duration >= 0.55);
    assert.ok(compiled.resolve().sample(compiled.duration)[layer.id]);
  }
});

test('canvas additions center the new layer at the menu position', () => {
  const project = newProject();
  const point = { x: 96, y: 142 };
  const { layer, project: edited } = addLayer(project, 'start', 'shape', undefined, point);
  assert.equal(layer.x + layer.width / 2, point.x);
  assert.equal(layer.y + layer.height / 2, point.y);
  assert.deepEqual(edited.scene.start, [layer]);
  assert.deepEqual(project.scene.start, []);
});

test('clip effects prevent duplicate Motion channels and preserve sibling steps', () => {
  const lane = { type: 'lane', target: 'box', steps: [
    { duration: 0.2, effects: [defaultEffect('scale')] },
    { duration: 0.3, effects: [] },
  ] } as const;
  const [first, second] = lane.steps;
  assert.equal(canAddEffect(first.effects, 'scaleX'), false);
  assert.equal(canAddEffect([defaultEffect('scaleZ')], 'scale'), false);
  assert.equal(canAddEffect(first.effects, 'opacity'), true);
  const nodes = editLaneSteps([lane], [0], () => [
    { ...first, effects: [...first.effects, defaultEffect('opacity')] }, second,
  ]);
  assert.equal(lane.steps[0].effects.length, 1);
  assert.equal(layoutBlocks(nodes)[1]?.step, second);
  assert.equal(compileMotion({ version: 1, nodes }).duration, 0.5);
});

test('layout places nodes after every iteration of a repeating lane', () => {
  const nodes = [
    { type: 'lane' as const, target: 'dot', playCount: 3, steps: [{ duration: 0.25, effects: [] }] },
    { type: 'lane' as const, target: 'card', steps: [{ duration: 0.5, effects: [{ property: 'opacity' as const, to: 1 }] }] },
  ];
  const blocks = layoutBlocks(nodes);
  assert.equal(blocks.filter(block => block.target === 'dot').length, 1);
  assert.equal(blocks.find(block => block.target === 'card')?.start, 0.75);
  assert.equal(compileMotion({ version: 1, nodes }).duration, 1.25);
});

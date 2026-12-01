import assert from 'node:assert/strict';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';
import { buildSync } from 'esbuild';
import { localePreferenceKey } from '../src/localization';
import { matchLayers, pairEffects, readProject } from '../src/project';

const script = buildSync({ entryPoints: ['figma/main.ts'], bundle: true, write: false, format: 'iife' }).outputFiles[0].text;
const fill = { type: 'SOLID', color: { r: 1, g: 0.3, b: 0.5 } };

test('Figma bridge exports named states and rasterizes a zero-opacity layer in a temporary copy', async () => {
  let temporaryRemoved = false;
  let cloneRemoved = 0;
  const messages: { type: string; file?: unknown; message?: string; locale?: string }[] = [];
  const preferences = new Map<string, unknown>([[localePreferenceKey, 'ko']]);

  function layer(name: string, x: number, opacity: number, type = 'RECTANGLE') {
    return {
      name, type, visible: true, width: 40, height: 20, relativeTransform: [[1, 0, x], [0, 1, 0]],
      opacity, cornerRadius: 0, fills: [fill], strokes: [], effects: [],
      exportAsync() { throw new Error('The source layer must stay untouched'); },
      clone() {
        return {
          relativeTransform: [[1, 0, x], [0, 1, 0]], opacity, visible: true,
          async exportAsync() {
            assert.equal(this.opacity, 1);
            assert.equal(JSON.stringify(this.relativeTransform), '[[1,0,0],[0,1,0]]');
            return Uint8Array.of(1, 2, 3);
          },
          remove() { cloneRemoved++; },
        };
      },
    };
  }

  const frames = [
    { id: '1', name: 'Before', type: 'FRAME', width: 640, height: 400, fills: [],
      children: [layer('Card', 10, 1), layer('Title', 15, 0, 'TEXT')] },
    { id: '2', name: 'After', type: 'FRAME', width: 640, height: 400, fills: [],
      children: [layer('Card', 40, 1), layer('Title', 30, 1, 'TEXT')] },
  ];
  const figma = {
    ui: { postMessage: (message: typeof messages[number]) => messages.push(message), onmessage: async (_args: object) => {} },
    clientStorage: {
      getAsync: async (key: string) => preferences.get(key),
      setAsync: async (key: string, value: unknown) => { preferences.set(key, value); },
    },
    currentPage: { selection: frames },
    viewport: { bounds: { x: 0, y: 0 } },
    showUI() {}, on() {}, base64Encode: () => 'AQID',
    createFrame: () => ({ appendChild() {}, remove() { temporaryRemoved = true; } }),
  };
  runInNewContext(script, { __html__: '', figma });
  await figma.ui.onmessage({ type: 'ready' });
  assert.equal(messages[0].type, 'selection');
  assert.equal(messages.find(message => message.type === 'locale')?.locale, 'ko');
  await figma.ui.onmessage({ type: 'locale', locale: 'ja' });
  await figma.ui.onmessage({ type: 'locale', locale: 'unknown' });
  assert.equal(preferences.get(localePreferenceKey), 'ja');
  await figma.ui.onmessage({ type: 'capture', start: '1', end: '2' });
  const reply = messages.find(message => message.type === 'result');
  assert.ok(reply, messages.find(message => message.type === 'error')?.message);
  assert.equal(temporaryRemoved, true);
  assert.equal(cloneRemoved, 2);
  assert.equal(frames[0].children[1].opacity, 0);
  const project = readProject(JSON.parse(JSON.stringify(reply.file)), '');
  assert.equal(project.scene.matchBy, 'name');
  assert.equal(project.scene.start[0].color.green, 0.3);
  assert.equal(project.scene.start[1].kind, 'image');
  const { pairs } = matchLayers(project.scene, project.scene.matchBy);
  assert.equal(pairs.length, 2);
  assert.deepEqual(pairEffects(pairs[1]), [
    { property: 'translateX', from: 0, to: 15 },
    { property: 'opacity', from: 0, to: 1 },
  ]);
});

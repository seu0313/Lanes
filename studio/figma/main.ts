/// <reference types="@figma/plugin-typings" />
import { isLocale, localePreferenceKey, type Locale } from '../src/localization';
import { clear, layerId, type Layer, type SceneFile } from '../src/scene';

type Root = FrameNode | ComponentNode | InstanceNode;
type Capture = { type: 'capture'; start: string; end?: string };

figma.showUI(__html__, { width: 370, height: 380, themeColors: true });

function isRoot(node: SceneNode): node is Root {
  return node.type === 'FRAME' || node.type === 'COMPONENT' || node.type === 'INSTANCE';
}

function reportSelection() {
  const selection = figma.currentPage.selection;
  const frames = selection.length <= 2 && selection.every(isRoot) ? selection : [];
  figma.ui.postMessage({ type: 'selection', frames: frames.map(({ id, name }) => ({ id, name })) });
}

figma.on('selectionchange', reportSelection);
figma.on('currentpagechange', reportSelection);
let pendingPreference = Promise.resolve();
figma.ui.onmessage = async (message: Capture | { type: 'ready' } | { type: 'locale'; locale: Locale }) => {
  if (message.type === 'ready') {
    reportSelection();
    const saved = await figma.clientStorage.getAsync(localePreferenceKey).catch(() => undefined);
    if (isLocale(saved)) figma.ui.postMessage({ type: 'locale', locale: saved });
    return;
  }
  if (message.type === 'locale') {
    if (isLocale(message.locale)) {
      pendingPreference = pendingPreference.then(() => figma.clientStorage.setAsync(localePreferenceKey, message.locale)).catch(() => {});
      await pendingPreference;
    }
    return;
  }
  if (message.type !== 'capture') return;
  try {
    const roots = figma.currentPage.selection.filter(isRoot);
    const start = roots.find(root => root.id === message.start);
    const end = roots.find(root => root.id === message.end);
    if (!start || (message.end && (!end || start === end))) throw new Error('Select the frames again and retry.');
    if (end && (Math.abs(start.width - end.width) > 0.001 || Math.abs(start.height - end.height) > 0.001)) {
      throw new Error('Use frames with the same canvas dimensions.');
    }
    const background = paintColor(start.fills);
    if (!background) throw new Error('Use a transparent or single solid fill for the start frame background.');
    if (end && JSON.stringify(background) !== JSON.stringify(paintColor(end.fills))) {
      throw new Error('Use the same frame background in both states. Animate a child rectangle to change the background.');
    }
    const sourcePage = figma.currentPage;
    const temporary = figma.createFrame();
    temporary.name = 'Motion Studio (temporary export)';
    temporary.x = figma.viewport.bounds.x - 100000;
    temporary.y = figma.viewport.bounds.y - 100000;
    try {
      const file: SceneFile = {
        kind: 'motion-scene', version: 1, name: start.name,
        scene: {
          width: start.width, height: start.height, background,
          start: await captureLayers(start, temporary, ''),
          ...(end && { matchBy: 'name', end: await captureLayers(end, temporary, 'end-') }),
        },
      };
      if (sourcePage !== figma.currentPage) throw new Error('Return to the original page and export again.');
      figma.ui.postMessage({ type: 'result', file });
    } finally {
      temporary.remove();
    }
  } catch (error) {
    figma.ui.postMessage({ type: 'error', message: error instanceof Error ? error.message : String(error) });
  }
};

function paintColor(paints: ReadonlyArray<Paint> | PluginAPI['mixed']) {
  if (paints === figma.mixed) return undefined;
  const visible = paints.filter(paint => paint.visible !== false);
  if (visible.length === 0) return clear;
  const [paint] = visible;
  if (visible.length !== 1 || paint.type !== 'SOLID') return undefined;
  const { r: red, g: green, b: blue } = paint.color;
  return { red, green, blue, alpha: paint.opacity ?? 1 };
}

async function captureLayers(root: Root, temporary: FrameNode, prefix: string) {
  const used = new Set<string>();
  const layers: Layer[] = [];
  for (const node of root.children) {
    const name = node.name || 'Layer';
    const id = prefix + layerId(name, used);
    used.add(id.slice(prefix.length));
    layers.push(await captureLayer(node, temporary, id, name));
  }
  return layers;
}

async function captureLayer(node: SceneNode, temporary: FrameNode, id: string, name: string): Promise<Layer> {
  const layer: Layer = {
    id, name, kind: 'shape', x: 0, y: 0, width: 1, height: 1, rotation: 0, opacity: 1, color: clear, radius: 0,
  };
  if (!('relativeTransform' in node) || !('width' in node)) {
    return { ...layer, sourceIssue: 'This Figma layer has no supported geometry.' };
  }
  const [[a, c, x], [b, d, y]] = node.relativeTransform;
  const width = Math.max(node.width, 0.001);
  const height = Math.max(node.height, 0.001);
  const layerBox = {
    ...layer, x: x + (a * width + c * height - width) / 2, y: y + (b * width + d * height - height) / 2,
    width, height, rotation: Math.atan2(b, a), opacity: 'opacity' in node ? node.opacity : 1,
  };
  const epsilon = 0.001;
  const rigid = Math.abs(a - d) < epsilon && Math.abs(b + c) < epsilon && Math.abs(a * a + b * b - 1) < epsilon;
  const issue = !rigid ? 'Flipped, skewed, or non-planar Figma layers need manual editing.'
    : !node.visible ? 'Hidden layers need manual editing.'
    : 'isMask' in node && node.isMask ? 'Figma masks need manual editing.'
    : 'blendMode' in node && node.blendMode !== 'NORMAL' && node.blendMode !== 'PASS_THROUGH'
      ? 'Layer blend modes need manual editing.' : undefined;
  const result = { ...layerBox, opacity: node.visible ? layerBox.opacity : 0, ...(issue && { sourceIssue: issue }) };

  if (node.type === 'RECTANGLE') {
    const fill = paintColor(node.fills);
    const radius = node.cornerRadius;
    if (fill && typeof radius === 'number' && !node.strokes.some(stroke => stroke.visible !== false)
      && !node.effects.some(effect => effect.visible)) return { ...result, color: fill, radius };
  }

  if (!('clone' in node) || !('exportAsync' in node)) {
    return { ...result, sourceIssue: issue ?? 'This Figma layer cannot be rendered as a preview.' };
  }

  const clone = node.clone();
  try {
    temporary.appendChild(clone);
    if ('relativeTransform' in clone) clone.relativeTransform = [[1, 0, 0], [0, 1, 0]];
    if ('opacity' in clone) clone.opacity = 1;
    clone.visible = true;
    const bytes = await clone.exportAsync({
      format: 'PNG', colorProfile: 'SRGB', useAbsoluteBounds: true,
      constraint: { type: 'SCALE', value: Math.min(1, 1600 / Math.max(width, height)) },
    });
    return { ...result, kind: 'image', image: 'data:image/png;base64,' + figma.base64Encode(bytes) };
  } catch {
    return { ...result, sourceIssue: issue ?? 'Figma could not create a preview for this layer.' };
  } finally {
    clone.remove();
  }
}

import type { MotionDocument, MotionNode, MotionStep } from '../../react/src/core.js';

export type Branch = 'nodes' | 'reducedMotionNodes';
export type NodePath = readonly number[];
export type Group = Exclude<MotionNode, { type: 'track' }>;
export type Track = Extract<MotionNode, { type: 'track' }>;

export interface Block {
  path: NodePath;
  index: number;
  target: string;
  start: number;
  end: number;
  step: MotionStep;
}

export function nodesFor(motion: MotionDocument, branch: Branch) {
  return motion[branch] ?? (branch === 'reducedMotionNodes' ? motion.nodes : []);
}

export function nodeAt(nodes: readonly MotionNode[], path: NodePath): MotionNode | undefined {
  let node: MotionNode | undefined;
  for (const index of path) {
    node = nodes[index];
    nodes = node && node.type !== 'track' ? node.children : [];
  }
  return node;
}

export function editNodes(
  nodes: readonly MotionNode[],
  parent: NodePath,
  edit: (siblings: readonly MotionNode[]) => readonly MotionNode[],
): readonly MotionNode[] {
  if (!parent.length) return edit(nodes);
  const [position, ...rest] = parent;
  return nodes.map((node, index) => index === position && node.type !== 'track'
    ? { ...node, children: editNodes(node.children, rest, edit) } : node);
}

export function editNode(
  nodes: readonly MotionNode[],
  path: NodePath,
  edit: (node: MotionNode) => MotionNode,
) {
  return editNodes(nodes, path.slice(0, -1), siblings => siblings.map((node, i) => i === path.at(-1) ? edit(node) : node));
}

export function layoutBlocks(nodes: readonly MotionNode[]): Block[] {
  const blocks: Block[] = [];
  function visit(node: MotionNode, start: number, path: NodePath): number {
    if (node.type === 'track') {
      return node.steps.reduce((time, step, index) => {
        const end = time + step.duration;
        blocks.push({ path, index, target: node.target, start: time, end, step });
        return end;
      }, start);
    }
    if (node.type === 'serial') {
      return node.children.reduce((time, child, index) => visit(child, time, [...path, index]), start);
    }
    return node.children.reduce((end, child, index) => Math.max(end, visit(
      child, start + index * (node.type === 'stagger' ? node.delay : 0), [...path, index],
    )), start);
  }
  nodes.reduce((time, node, index) => visit(node, time, [index]), 0);
  return blocks;
}

export function samePath(a: NodePath | undefined, b: NodePath) {
  return a?.length === b.length && a.every((value, index) => value === b[index]);
}

export function editTrackSteps(nodes: readonly MotionNode[], path: NodePath, edit: (steps: readonly MotionStep[]) => readonly MotionStep[]) {
  const track = nodeAt(nodes, path);
  if (track?.type !== 'track') return nodes;
  const steps = edit(track.steps);
  return steps === track.steps ? nodes : editNode(nodes, path, () => ({ ...track, steps }));
}

export function setStepDuration(nodes: readonly MotionNode[], path: NodePath, index: number, duration: number) {
  const current = nodeAt(nodes, path);
  if (!Number.isFinite(duration) || duration <= 0 || current?.type !== 'track'
    || !current.steps[index] || current.steps[index].duration === duration) return nodes;
  return editTrackSteps(nodes, path, steps => steps.map((step, position) => position === index ? { ...step, duration } : step));
}

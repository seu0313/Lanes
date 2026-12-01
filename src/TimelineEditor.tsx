import { useMemo, useState, type PointerEvent } from 'react';
import { ChevronDown, ChevronFirst, ChevronLast, Layers3, Pause, Play, Plus, Workflow } from 'lucide-react';
import type { MotionNode } from '../vendor/motion/core';
import type { Layer } from './scene';
import { layoutBlocks, samePath, type Block, type Branch, type Group, type NodePath } from './timeline';
import type { usePlayhead } from './usePlayhead';

export interface SelectedStep { path: NodePath; index: number }

interface Props {
  nodes: readonly MotionNode[];
  layers: Layer[];
  duration: number;
  head: ReturnType<typeof usePlayhead>;
  branch: Branch;
  changeBranch: (branch: Branch) => void;
  selection: SelectedStep | undefined;
  select: (path: NodePath, index?: number) => void;
  add: (type: Group['type'] | 'track', root?: boolean) => void;
  hasLayer: boolean;
  valid: boolean;
  play: (direction: 1 | -1) => void;
  seek: (time: number) => void;
}

function timecode(seconds: number) {
  return seconds.toFixed(2).padStart(5, '0');
}

function RowBlock({ block, span, selection, select, lane }: {
  block: Block; span: number; selection: Props['selection']; select: Props['select']; lane: number;
}) {
  const selected = samePath(selection?.path, block.path) && block.index === selection?.index;
  const names = block.step.effects.map(effect => effect.property);
  const title = names.length ? names.join(', ') : 'Hold';
  return <button aria-label={`${block.target}, ${title}, step ${block.index + 1}`} title={`${title} · ${timecode(block.start)}s–${timecode(block.end)}s`}
    className={`timeline-block ${selected ? 'active' : ''} ${names.length ? '' : 'hold'}`}
    style={{ left: `${block.start / span * 100}%`, width: `${(block.end - block.start) / span * 100}%`, top: 7 + lane * 25 }}
    onClick={() => select(block.path, block.index)}>
    <span className="diamond" /> <span>{names[0] ?? 'Hold'}{names.length > 1 ? ` +${names.length - 1}` : ''}</span>
  </button>;
}

function Structure({ nodes, layers, select, selection, parent = [] }: {
  nodes: readonly MotionNode[]; layers: Layer[]; select: Props['select']; selection: Props['selection']; parent?: NodePath;
}) {
  return <ul className="structure-list">{nodes.map((node, index) => {
    const path = [...parent, index];
    const label = node.type === 'track' ? layers.find(layer => layer.id === node.target)?.name ?? node.target
      : node.type[0].toUpperCase() + node.type.slice(1);
    return <li key={index}>
      <button className={samePath(selection?.path, path) ? 'selected' : ''} onClick={() => select(path)}>
        {node.type === 'track' ? <Layers3 size={15}/> : <Workflow size={15}/>} {label}
        <small>{node.type === 'track' ? `${node.steps.length} steps` : `${node.children.length} nodes`}</small>
      </button>
      {node.type !== 'track' && <Structure nodes={node.children} layers={layers} select={select} selection={selection} parent={path}/>}
    </li>;
  })}</ul>;
}

export function TimelineEditor(props: Props) {
  const { nodes, layers, duration, head, branch, changeBranch, selection, select, add, hasLayer, valid, play, seek } = props;
  const [structure, setStructure] = useState(false);
  const [menu, setMenu] = useState(false);
  const blocks = useMemo(() => valid ? layoutBlocks(nodes) : [], [nodes, valid]);
  const byId = new Map<string, Block[]>();
  blocks.forEach(block => byId.set(block.target, [...(byId.get(block.target) ?? []), block]));
  const span = Math.max(1, duration > 10 ? duration : Math.ceil(duration * 4) / 4);
  const interval = span <= 2 ? 0.25 : span <= 6 ? 0.5 : 10 ** Math.floor(Math.log10(span / 5));
  const tickCount = Math.min(15, Math.floor(span / interval) + 1);

  function scrub(event: PointerEvent<HTMLDivElement>) {
    const { left, width } = event.currentTarget.getBoundingClientRect();
    seek(Math.max(0, Math.min(1, (event.clientX - left) / width)) * span);
  }

  return <section className="timeline panel" aria-label="Timeline editor">
    <div className="timeline-toolbar">
      <div className="timeline-views" aria-label="Timeline view">
        <button aria-pressed={!structure} onClick={() => setStructure(false)}>Timeline</button>
        <button aria-pressed={structure} onClick={() => setStructure(true)}>Structure</button>
      </div>
      <div className="transport" aria-label="Playback controls">
        <button className="icon-button edge" aria-label="Seek to start" title="Seek to start" disabled={!duration} onClick={() => seek(0)}><ChevronFirst size={18}/></button>
        <button className={`icon-button ${head.playing && head.direction === -1 ? 'engaged' : ''}`}
          aria-label="Play backward" title="Play backward" disabled={!duration} onClick={() => play(-1)}><Play className="reverse-icon" size={16}/></button>
        <button className={`icon-button play-button ${head.playing && head.direction === 1 ? 'engaged' : ''}`}
          aria-label="Play forward" title="Play forward" disabled={!duration} onClick={() => play(1)}><Play size={16} fill="currentColor"/></button>
        <button className="icon-button" aria-label="Pause" title="Pause" disabled={!head.playing} onClick={head.pause}><Pause size={16}/></button>
        <button className="icon-button edge" aria-label="Seek to end" title="Seek to end" disabled={!duration} onClick={() => seek(duration)}><ChevronLast size={18}/></button>
        <span className="time-readout" aria-label="Playback time"><strong>{timecode(head.time)}s</strong><span> / {timecode(duration)}s</span></span>
      </div>
      <div className="timeline-options">
        <select aria-label="Motion branch" value={branch} onChange={event => changeBranch(event.target.value as Branch)}>
          <option value="nodes">Standard motion</option><option value="reducedMotionNodes">Reduced motion</option>
        </select>
        <div className="menu-anchor">
          <button className="button small" aria-label="Add timeline node" aria-expanded={menu} onClick={() => setMenu(!menu)}><Plus size={16}/><ChevronDown size={12}/></button>
          {menu && <div className="popup timeline-menu">
            {(['track', 'serial', 'parallel', 'stagger'] as const).map(type => <button key={type}
              disabled={type === 'track' && !hasLayer} onClick={() => {
                add(type);
                setMenu(false);
                if (type !== 'track') setStructure(true);
              }}>{type === 'track' ? 'Add track' : `Add ${type} group`}</button>)}
            <button onClick={() => { add('serial', true); setMenu(false); setStructure(true); }}>Add root group</button>
          </div>}
        </div>
      </div>
    </div>
    {structure ? <div className="structure-scroll">
      {nodes.length ? <Structure nodes={nodes} layers={layers} select={select} selection={selection}/>
        : <p className="timeline-empty">Add a track or group to start this timeline.</p>}
    </div> : <div className="timeline-scroll">
      <div className="timeline-content">
        <div className="timeline-ruler">
          <div className="track-heading">TRACKS</div>
          <div className="ruler" onPointerDown={event => {
            if (event.button !== 0) return;
            event.currentTarget.setPointerCapture(event.pointerId);
            scrub(event);
          }} onPointerMove={event => { if (event.currentTarget.hasPointerCapture(event.pointerId)) scrub(event); }}>
            {Array.from({ length: tickCount }, (_, index) => {
              const time = index * interval;
              return <span className={`tick ${time / span > 0.95 ? 'last-tick' : ''}`} key={index}
                style={{ left: `${time / span * 100}%` }}>{time.toFixed(interval < 0.5 ? 2 : 1)}s</span>;
            })}
            <input className="seek-input" type="range" aria-label="Seek" min={0} max={duration || 1} step="any"
              value={head.time} disabled={!duration} onChange={event => seek(event.target.valueAsNumber)}
              onKeyDown={event => {
                if (['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) {
                  event.preventDefault();
                  seek(event.key === 'Home' ? 0 : event.key === 'End' ? duration : head.time + (event.key === 'ArrowLeft' ? -1 : 1) * 0.01);
                }
              }}/>
            <div className="playhead-thumb" style={{ left: `${head.time / span * 100}%` }} />
          </div>
        </div>
        {byId.size === 0 && <p className="timeline-empty">{valid ? 'Select a layer and add a track to start animating.' : 'Fix the timeline validation error to resume preview.'}</p>}
        {[...byId].map(([id, row]) => {
          const ends: number[] = [];
          const lanes = row.sort((a, b) => a.start - b.start).map(block => {
            let lane = ends.findIndex(end => end <= block.start);
            if (lane < 0) lane = ends.length;
            ends[lane] = block.end;
            return { lane, block };
          });
          const layer = layers.find(layer => layer.id === id);
          return <div className="track-row" key={id}>
            <button className="track-label" onClick={() => select(row[0].path, row[0].index)} title={layer?.name ?? id}>
              <span className="track-dot" /> <span>{layer?.name ?? id}</span>
            </button>
            <div className="track-lane" style={{ height: 14 + ends.length * 25, backgroundSize: `${interval / span * 100}% 100%` }}>
              {lanes.map(({ lane, block }) => <RowBlock key={`${block.path.join('.')}-${block.index}`}
                block={block} lane={lane} span={span} selection={selection} select={select}/>)}
              <div className="playhead-line" style={{ left: `${head.time / span * 100}%` }} />
            </div>
          </div>;
        })}
      </div>
    </div>}
  </section>;
}

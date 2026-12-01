import { useMemo, useRef, useState, type PointerEvent } from 'react';
import { ChevronDown, ChevronFirst, ChevronLast, GripVertical, Layers3, Minus, Pause, Play, Plus, WandSparkles, Workflow } from 'lucide-react';
import type { MotionNode } from '../vendor/motion/core';
import { menuKey, type MenuEvent } from './ContextMenu';
import { effectLabels } from './effects';
import { presetLabels, type Preset } from './presets';
import type { Layer } from './scene';
import { layoutBlocks, nodeAt, samePath, type Block, type Branch, type Group, type NodePath } from './timeline';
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
  structure: boolean;
  setStructure: (open: boolean) => void;
  play: (direction: 1 | -1) => void;
  seek: (time: number) => void;
  presetTarget: string | undefined;
  applyPreset: (preset: Preset) => void;
  resize: (path: NodePath, index: number, duration: number) => void;
  stepMenu: (event: MenuEvent, block: Block) => void;
  nodeMenu: (event: MenuEvent, path: NodePath, node: MotionNode) => void;
  trackMenu: (event: MenuEvent, time?: number) => void;
}

function timecode(seconds: number) {
  return seconds.toFixed(2).padStart(5, '0');
}

function SeekTime({ time, duration, seek }: { time: number; duration: number; seek: Props['seek'] }) {
  const [draft, setDraft] = useState<{ text: string; modified: boolean }>();
  return <label className="time-readout">
    <input type="number" aria-label="Seek to time in seconds" title="Enter a time in seconds" step="any" min={0}
      max={duration} disabled={!duration} value={draft?.text ?? time.toFixed(3)}
      onFocus={event => { setDraft({ text: event.currentTarget.value, modified: false }); event.currentTarget.select(); }}
      onChange={event => setDraft({ text: event.currentTarget.value, modified: true })}
      onBlur={event => {
        if (draft?.modified && Number.isFinite(event.currentTarget.valueAsNumber)) seek(event.currentTarget.valueAsNumber);
        setDraft(undefined);
      }}
      onKeyDown={event => { if (event.key === 'Enter') event.currentTarget.blur(); }}/>
    <span> / {timecode(duration)}s</span>
  </label>;
}

function RowBlock({ block, span, selection, select, lane, snap, resize, stepMenu }: {
  block: Block; span: number; selection: Props['selection']; select: Props['select']; lane: number;
  snap: boolean; resize: Props['resize']; stepMenu: Props['stepMenu'];
}) {
  const drag = useRef<{ pointer: number; startX: number; width: number } | undefined>(undefined);
  const [pending, setPending] = useState<number>();
  const selected = samePath(selection?.path, block.path) && block.index === selection?.index;
  const names = block.step.effects.map(effect => effectLabels[effect.property]);
  const title = names.length ? names.join(', ') : 'Hold';
  const shownDuration = pending ?? block.step.duration;

  function resized(event: PointerEvent<HTMLButtonElement>) {
    if (!drag.current || drag.current.pointer !== event.pointerId) return;
    const distance = event.clientX - drag.current.startX;
    if (Math.abs(distance) < 2) return;
    const duration = block.step.duration + distance * span / drag.current.width;
    const precision = snap && !event.altKey ? 20 : 1000;
    return Math.max(1, Math.round(duration * precision)) / precision;
  }

  function cancel() {
    drag.current = undefined;
    setPending(undefined);
  }

  return <div className={`timeline-clip ${pending !== undefined ? 'resizing' : ''}`}
    style={{ left: `${block.start / span * 100}%`, width: `${shownDuration / span * 100}%`, top: 6 + lane * 25 }}
    onContextMenu={event => stepMenu(event, block)}>
    <button aria-label={`${block.target}, ${title}, step ${block.index + 1}`} title={`${title} · ${timecode(block.start)}s–${timecode(block.end)}s`}
      aria-haspopup="menu" onKeyDown={event => { if (menuKey(event)) stepMenu(event, block); }}
      className={`timeline-block ${selected ? 'active' : ''} ${names.length ? '' : 'hold'}`}
      onClick={() => select(block.path, block.index)}>
      <span className="diamond" /><span>{pending !== undefined ? `${pending.toFixed(3)}s`
        : `${names[0] ?? 'Hold'}${names.length > 1 ? ` +${names.length - 1}` : ''}`}</span>
    </button>
    <button className="trim-handle" aria-label={`Resize ${block.target} step ${block.index + 1}`}
      title="Drag to resize. Alt disables snapping."
      onPointerDown={event => {
        if (event.button !== 0) return;
        const width = event.currentTarget.parentElement?.parentElement?.getBoundingClientRect().width;
        if (!width) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        drag.current = { pointer: event.pointerId, startX: event.clientX, width };
        select(block.path, block.index);
      }}
      onPointerMove={event => { if (drag.current) setPending(resized(event)); }}
      onPointerUp={event => {
        const duration = resized(event);
        cancel();
        if (duration !== undefined) resize(block.path, block.index, duration);
      }}
      onPointerCancel={cancel} onLostPointerCapture={cancel}
      onKeyDown={event => {
        if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
        event.preventDefault();
        const delta = (event.key === 'ArrowLeft' ? -1 : 1) * (snap && !event.altKey ? 0.05 : 0.01);
        resize(block.path, block.index, Math.max(0.001, Math.round((block.step.duration + delta) * 1000) / 1000));
      }}><GripVertical size={12}/></button>
  </div>;
}

function Structure({ nodes, layers, select, selection, nodeMenu, parent = [] }: {
  nodes: readonly MotionNode[]; layers: Layer[]; select: Props['select']; selection: Props['selection'];
  nodeMenu: Props['nodeMenu']; parent?: NodePath;
}) {
  return <ul className="structure-list">{nodes.map((node, index) => {
    const path = [...parent, index];
    const label = node.type === 'track' ? layers.find(layer => layer.id === node.target)?.name ?? node.target
      : node.type[0].toUpperCase() + node.type.slice(1);
    const count = node.type === 'track' ? node.steps.length : node.children.length;
    const unit = node.type === 'track' ? 'step' : 'node';
    return <li key={index}>
      <button className={samePath(selection?.path, path) ? 'selected' : ''} onClick={() => select(path)}
        aria-haspopup="menu" onContextMenu={event => nodeMenu(event, path, node)}
        onKeyDown={event => { if (menuKey(event)) nodeMenu(event, path, node); }}>
        {node.type === 'track' ? <Layers3 size={15}/> : <Workflow size={15}/>} {label}
        <small>{count} {unit}{count === 1 ? '' : 's'}</small>
      </button>
      {node.type !== 'track' && <Structure nodes={node.children} layers={layers} select={select}
        selection={selection} nodeMenu={nodeMenu} parent={path}/>}
    </li>;
  })}</ul>;
}

export function TimelineEditor(props: Props) {
  const { nodes, layers, duration, head, branch, changeBranch, selection, select, add, hasLayer, valid, play, seek,
    structure, setStructure, presetTarget, applyPreset, resize, stepMenu, nodeMenu, trackMenu } = props;
  const [menu, setMenu] = useState(false);
  const [presets, setPresets] = useState(false);
  const [zoom, setZoom] = useState(1);
  const [snap, setSnap] = useState(true);
  const scroll = useRef<HTMLDivElement>(null);
  const ruler = useRef<HTMLDivElement>(null);
  const blocks = useMemo(() => valid ? layoutBlocks(nodes) : [], [nodes, valid]);
  const byId = new Map<string, Block[]>();
  blocks.forEach(block => byId.set(block.target, [...(byId.get(block.target) ?? []), block]));
  const span = Math.max(1, duration > 10 ? duration : Math.ceil(duration * 4) / 4);
  const baseInterval = span <= 2 ? 0.25 : span <= 6 ? 0.5 : 10 ** Math.floor(Math.log10(span / 5));
  const interval = baseInterval / zoom;
  const tickCount = Math.min(100, Math.floor(span / interval) + 1);

  function zoomTimeline(next: number) {
    setZoom(next);
    if (next === 1 && scroll.current) scroll.current.scrollLeft = 0;
  }

  function scrub(event: PointerEvent<HTMLDivElement>) {
    const { left, width } = event.currentTarget.getBoundingClientRect();
    seek(Math.max(0, Math.min(1, (event.clientX - left) / width)) * span);
  }

  function timelineMenu(event: MenuEvent) {
    const bounds = ruler.current?.getBoundingClientRect();
    const time = bounds && 'clientX' in event && event.clientX >= bounds.left
      ? Math.max(0, Math.min(1, (event.clientX - bounds.left) / bounds.width)) * span : undefined;
    trackMenu(event, time);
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
        <SeekTime time={head.time} duration={duration} seek={seek}/>
      </div>
      <div className="timeline-options">
        <select aria-label="Motion branch" value={branch} onChange={event => changeBranch(event.target.value as Branch)}>
          <option value="nodes">Standard motion</option><option value="reducedMotionNodes">Reduced motion</option>
        </select>
        <div className="menu-anchor">
          <button className="button small" aria-label="Add timeline node" title="Add track or group" aria-expanded={menu}
            onClick={() => { setPresets(false); setMenu(!menu); }}><Plus size={16}/><ChevronDown size={12}/></button>
          {menu && <div className="popup timeline-menu">
            {(['track', 'serial', 'parallel', 'stagger'] as const).map(type => <button key={type}
              disabled={type === 'track' && !hasLayer} onClick={() => {
                add(type);
                setMenu(false);
              }}>{type === 'track' ? 'Add track' : `Add ${type} group`}</button>)}
            <button onClick={() => { add('serial', true); setMenu(false); }}>Add root group</button>
          </div>}
        </div>
      </div>
    </div>
    <div className="timeline-tools">
      <div className="menu-anchor">
        <button className="button small preset-button" aria-expanded={presets}
          disabled={!presetTarget || !valid} title={presetTarget ? `Add a preset to ${presetTarget}` : 'Select a start layer to add a motion preset'}
          onClick={() => { setMenu(false); setPresets(!presets); }}>
          <WandSparkles size={15}/> Motion presets <ChevronDown size={12}/>
        </button>
        {presets && presetTarget && valid && <div className="popup preset-menu">
          <p>Add to {presetTarget}</p>
          {(Object.keys(presetLabels) as Preset[]).map(preset => <button key={preset} onClick={() => {
            setPresets(false);
            applyPreset(preset);
          }}>{presetLabels[preset]}</button>)}
        </div>}
      </div>
      {!structure && <div className="timeline-tools-right">
        <label className="snap-toggle" title="Snap duration edits to 50 ms"><input type="checkbox" checked={snap}
          onChange={event => setSnap(event.currentTarget.checked)}/> Snap trim</label>
        <button className="icon-button" aria-label="Zoom out timeline" title="Zoom out timeline" disabled={zoom === 1}
          onClick={() => zoomTimeline(zoom / 2)}><Minus size={15}/></button>
        <button className="button small zoom-reset" title="Fit whole timeline" aria-label="Fit whole timeline"
          onClick={() => zoomTimeline(1)}>{zoom === 1 ? 'Fit' : `${zoom}×`}</button>
        <button className="icon-button" aria-label="Zoom in timeline" title="Zoom in timeline" disabled={zoom === 8}
          onClick={() => zoomTimeline(zoom * 2)}><Plus size={15}/></button>
      </div>}
    </div>
    {structure ? <div className="structure-scroll" tabIndex={0} aria-label="Timeline structure"
      onContextMenu={timelineMenu} onKeyDown={event => { if (event.target === event.currentTarget && menuKey(event)) timelineMenu(event); }}>
      {nodes.length ? <Structure nodes={nodes} layers={layers} select={select} selection={selection} nodeMenu={nodeMenu}/>
        : <p className="timeline-empty">Add a track or group to start this timeline.</p>}
    </div> : <div className="timeline-scroll" ref={scroll} tabIndex={0} aria-label="Timeline tracks"
      onContextMenu={timelineMenu} onKeyDown={event => { if (event.target === event.currentTarget && menuKey(event)) timelineMenu(event); }}>
      <div className="timeline-content" style={{ width: `${zoom * 100}%` }}>
        <div className="timeline-ruler">
          <div className="track-heading">TRACKS</div>
          <div className="ruler" ref={ruler} onPointerDown={event => {
            if (event.button !== 0) return;
            event.currentTarget.setPointerCapture(event.pointerId);
            scrub(event);
          }} onPointerMove={event => { if (event.currentTarget.hasPointerCapture(event.pointerId)) scrub(event); }}>
            {Array.from({ length: tickCount }, (_, index) => {
              const time = index * interval;
              return <span className={`tick ${time / span > 0.95 ? 'last-tick' : ''}`} key={index}
                style={{ left: `${time / span * 100}%` }}>{time.toFixed(interval < 0.1 ? 3 : interval < 0.5 ? 2 : 1)}s</span>;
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
        {byId.size === 0 && <p className="timeline-empty">{valid
          ? hasLayer ? 'Select a layer and choose a motion preset or add a track.' : 'Add a layer to start animating.'
          : 'Fix the timeline validation error to resume preview.'}</p>}
        {[...byId].map(([id, row]) => {
          const ends: number[] = [];
          const lanes = row.sort((a, b) => a.start - b.start).map(block => {
            let lane = ends.findIndex(end => end <= block.start);
            if (lane < 0) lane = ends.length;
            ends[lane] = block.end;
            return { lane, block };
          });
          const layer = layers.find(layer => layer.id === id);
          const first = row[0];
          if (!first) return null;
          const track = nodeAt(nodes, first.path);
          return <div className="track-row" key={id}>
            <button className="track-label" onClick={() => select(first.path, first.index)} title={layer?.name ?? id}
              aria-haspopup="menu"
              onContextMenu={event => { if (track) nodeMenu(event, first.path, track); }}
              onKeyDown={event => {
                if (track && menuKey(event)) nodeMenu(event, first.path, track);
              }}>
              <span className="track-dot" /> <span>{layer?.name ?? id}</span>
            </button>
            <div className="track-lane" style={{ height: 14 + ends.length * 25, backgroundSize: `${interval / span * 100}% 100%` }}>
              {lanes.map(({ lane, block }) => <RowBlock key={`${block.path.join('.')}-${block.index}`}
                block={block} lane={lane} span={span} selection={selection} select={select} snap={snap} resize={resize} stepMenu={stepMenu}/>)}
              <div className="playhead-line" style={{ left: `${head.time / span * 100}%` }} />
            </div>
          </div>;
        })}
      </div>
    </div>}
  </section>;
}

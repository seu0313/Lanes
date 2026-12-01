import { StrictMode, useEffect, useMemo, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import {
  AlertCircle, ArrowDownToLine, ChevronDown, Circle, Clapperboard, FilePlus2, FolderOpen,
  Image as ImageIcon, Layers3, Plus, Save, Settings2, Square, Type, WandSparkles, X,
} from 'lucide-react';
import { compileMotion, type MotionNode } from '../vendor/motion/core';
import { Canvas } from './Canvas';
import { downloadJSON, fileStem, readImage } from './files';
import { LayerInspector, MotionInspector } from './Inspector';
import { addLayer, demoProject, layerBaseline, newProject, readProject, type Project } from './project';
import { validateScene, type Layer } from './scene';
import { TimelineEditor, type SelectedStep } from './TimelineEditor';
import { editNode, editNodes, nodeAt, nodesFor, type Branch, type Group, type NodePath } from './timeline';
import { TransitionDialog } from './TransitionDialog';
import { usePlayhead } from './usePlayhead';
import './studio.css';

type View = 'preview' | 'start' | 'end';

const layerIcons = { shape: Square, text: Type, image: ImageIcon };

function Studio() {
  const [project, setProject] = useState(demoProject);
  const [branch, setBranch] = useState<Branch>('nodes');
  const [view, setView] = useState<View>('preview');
  const [selected, setSelected] = useState('card');
  const [selection, setSelection] = useState<SelectedStep>();
  const [panel, setPanel] = useState<'layer' | 'motion'>('layer');
  const [layerMenu, setLayerMenu] = useState(false);
  const [projectMenu, setProjectMenu] = useState(false);
  const [transition, setTransition] = useState(false);
  const [message, setMessage] = useState<{ text: string; error?: boolean }>();
  const fileInput = useRef<HTMLInputElement>(null);
  const imageInput = useRef<HTMLInputElement>(null);

  const nodes = nodesFor(project.motion, branch);
  const state = view === 'end' ? 'end' : 'start';
  const layers = project.scene[state] ?? [];
  const layer = layers.find(layer => layer.id === selected);
  const activeNode = selection && nodeAt(nodes, selection.path);
  const compilation = useMemo(() => {
    try { return { value: compileMotion(project.motion, { reducedMotion: branch === 'reducedMotionNodes' }) }; }
    catch (error) { return { error: (error as Error).message }; }
  }, [project.motion, branch]);
  const duration = compilation.value?.duration ?? 0;
  const head = usePlayhead(duration, true);

  const sampler = useMemo(() => compilation.value?.resolve(Object.fromEntries(
    project.scene.start.map(layer => [layer.id, layerBaseline(layer)]),
  )), [compilation.value, project.scene.start]);
  const sample = view === 'preview' ? sampler?.sample(head.time) ?? {} : {};
  const unbound = compilation.value?.targets.filter(target => !project.scene.start.some(layer => layer.id === target.id)) ?? [];

  function notify(text: string, error = false) { setMessage({ text, error }); }
  function selectLayer(id: string) { setSelected(id); setPanel('layer'); }
  function selectNode(path: NodePath, index = 0) {
    setSelection({ path, index });
    setPanel('motion');
    const node = nodeAt(nodes, path);
    if (node?.type === 'track') setSelected(node.target);
  }
  function playback(direction: 1 | -1) { setView('preview'); head.play(direction); }
  function seek(time: number) { setView('preview'); head.seek(time); }

  useEffect(() => {
    function shortcut(event: KeyboardEvent) {
      const target = event.target;
      if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey
        || (target instanceof Element && target.closest('input,textarea,select,button,dialog,[contenteditable]'))) return;
      if (event.code === 'Space' && duration) {
        event.preventDefault();
        if (head.playing) head.pause();
        else playback(event.shiftKey ? -1 : head.direction);
      }
    }
    window.addEventListener('keydown', shortcut);
    return () => window.removeEventListener('keydown', shortcut);
  });

  function switchView(next: View) {
    head.pause();
    if (next === 'end' && !project.scene.end) {
      setProject({ ...project, scene: { ...project.scene, matchBy: 'id', end: project.scene.start.map(layer => ({ ...layer })) } });
    }
    setView(next);
  }

  function chooseBranch(next: Branch) {
    setBranch(next);
    setSelection(undefined);
    setView('preview');
    head.reset();
  }

  function load(project: Project, demo = false) {
    setProject(project);
    setBranch('nodes');
    setView(demo || project.motion.nodes.length ? 'preview' : 'start');
    setSelection(undefined);
    setSelected(project.scene.start[0]?.id ?? '');
    setPanel('layer');
    setProjectMenu(false);
    head.reset(demo ? compileMotion(project.motion).duration : 0);
  }

  async function openFile(file: File) {
    try {
      const read = readProject(JSON.parse(await file.text()), file.name.replace(/(?:\.motion)?\.json$/i, ''));
      load(read);
      notify(`Opened ${read.name}.`);
    } catch (error) { notify((error as Error).message, true); }
  }

  function saveProject() {
    try {
      validateScene(project.scene);
      compileMotion(project.motion);
      downloadJSON(`${fileStem(project.name)}.motion-project.json`, project);
      notify('Editable project downloaded.');
    } catch (error) { notify((error as Error).message, true); }
  }

  function exportMotion() {
    try {
      compileMotion(project.motion);
      downloadJSON(`${fileStem(project.name)}.motion.json`, project.motion);
      notify('Motion JSON downloaded.');
    } catch (error) { notify((error as Error).message, true); }
  }

  function updateLayer(target: string, changes: Partial<Layer>) {
    head.pause();
    setProject(previous => ({ ...previous, scene: {
      ...previous.scene, [state]: (previous.scene[state] ?? []).map(layer => layer.id === target ? { ...layer, ...changes } : layer),
    } }));
  }

  function removeLayer() {
    head.pause();
    setProject(previous => ({ ...previous, scene: { ...previous.scene,
      [state]: (previous.scene[state] ?? []).filter(layer => layer.id !== selected),
    } }));
    setSelected('');
  }

  function insertLayer(kind: Layer['kind'], image?: string) {
    const next = addLayer(project, state, kind, image);
    setProject(next.project);
    selectLayer(next.layer.id);
    head.pause();
    setView(state);
  }

  function replaceNodes(next: readonly MotionNode[]) {
    head.pause();
    setProject(previous => ({ ...previous, motion: { ...previous.motion, [branch]: next } }));
  }

  function addNode(type: Group['type'] | 'track', root = false) {
    const target = project.scene.start.some(layer => layer.id === selected) ? selected : project.scene.start[0]?.id;
    if (type === 'track' && !target) return;
    const parent = !root && selection ? activeNode && activeNode.type !== 'track' ? selection.path : selection.path.slice(0, -1) : [];
    const group = parent.length ? nodeAt(nodes, parent) : undefined;
    const siblings = group && group.type !== 'track' ? group.children : nodes;
    const entry: MotionNode = type === 'track' ? { type, target: target!, steps: [{ duration: 0.3, effects: [] }] }
      : type === 'stagger' ? { type, delay: 0.1, children: [] } : { type, children: [] };
    replaceNodes(editNodes(nodes, parent, list => [...list, entry]));
    setSelection({ path: [...parent, siblings.length], index: 0 });
    setPanel('motion');
    if (type === 'track') setSelected(target!);
  }

  function updateNode(update: (node: MotionNode) => MotionNode) {
    if (selection) replaceNodes(editNode(nodes, selection.path, update));
  }

  function removeNode() {
    if (!selection) return;
    const path = selection.path;
    replaceNodes(editNodes(nodes, path.slice(0, -1), siblings => siblings.filter((_, index) => index !== path.at(-1))));
    setSelection(undefined);
  }

  function moveNode(amount: number) {
    if (!selection) return;
    const path = selection.path.slice(0, -1);
    const group = path.length ? nodeAt(nodes, path) : undefined;
    const siblings = group && group.type !== 'track' ? group.children : nodes;
    const from = selection.path.at(-1);
    if (from === undefined) return;
    const to = from + amount;
    const current = siblings[from];
    const adjacent = siblings[to];
    if (!current || !adjacent) return;
    replaceNodes(editNodes(nodes, path, list => {
      const ordered = [...list];
      ordered[from] = adjacent;
      ordered[to] = current;
      return ordered;
    }));
    setSelection({ ...selection, path: [...path, to] });
  }

  return <main className="app">
    <header className="workspace-header">
      <div className="identity">
        <span className="brand-mark"><Clapperboard size={20} strokeWidth={2.3}/></span>
        <span className="wordmark">Motion<span>Studio</span></span>
        <span className="header-divider" />
        <div className="menu-anchor project-anchor">
          <button className="project-toggle" aria-label="Project menu" aria-expanded={projectMenu} onClick={() => setProjectMenu(!projectMenu)}>
            <span>{project.name}</span><ChevronDown size={14}/>
          </button>
          {projectMenu && <div className="popup project-menu">
            <button onClick={() => { load(newProject()); notify('New project created.'); }}><FilePlus2 size={16}/> New project</button>
            <button onClick={() => { load(demoProject(), true); notify('Arrival example opened.'); }}><Clapperboard size={16}/> Open Arrival example</button>
          </div>}
        </div>
      </div>
      <div className="header-actions">
        <button className="button" onClick={() => fileInput.current?.click()} title="Open JSON, a Studio project, or a Figma scene"><FolderOpen size={16}/><span>Open file</span></button>
        <button className="button" onClick={saveProject} disabled={!!compilation.error}><Save size={16}/><span>Save project</span></button>
        <button className="button primary" onClick={exportMotion} disabled={!!compilation.error}><ArrowDownToLine size={16}/><span>Export JSON</span></button>
      </div>
      <input ref={fileInput} className="visually-hidden" aria-label="Open Studio, Figma scene, or Motion JSON" type="file" accept=".json,application/json"
        onChange={event => { const file = event.target.files?.[0]; event.target.value = ''; if (file) void openFile(file); }}/>
      <input ref={imageInput} className="visually-hidden" aria-label="Choose image asset" type="file" accept="image/png,image/jpeg,image/webp,image/gif"
        onChange={event => { const file = event.target.files?.[0]; event.target.value = ''; if (file)
          void readImage(file).then(image => insertLayer('image', image), error => notify((error as Error).message, true)); }}/>
    </header>

    <div className="studio-grid">
      <aside className="layers panel" aria-label="Layers">
        <div className="panel-header"><h2><Layers3 size={17}/> Layers</h2><div className="menu-anchor">
          <button className="icon-button" aria-label="Add layer" title="Add layer" aria-expanded={layerMenu} onClick={() => setLayerMenu(!layerMenu)}><Plus size={18}/></button>
          {layerMenu && <div className="popup layer-menu">{(['shape', 'text', 'image'] as const).map(kind => {
            const Icon = layerIcons[kind];
            return <button key={kind} onClick={() => {
              setLayerMenu(false);
              if (kind === 'image') imageInput.current?.click();
              else insertLayer(kind);
            }}><Icon size={16}/> {{ shape: 'Rectangle', text: 'Text', image: 'Image' }[kind]}</button>;
          })}</div>}
        </div></div>
        <div className="layer-list">
          {[...layers].reverse().map(item => {
            const Icon = layerIcons[item.kind];
            return <button key={item.id} title={item.name} className={`layer-row ${selected === item.id ? 'active' : ''}`}
              aria-pressed={selected === item.id} onClick={() => selectLayer(item.id)}><Icon size={16}/><span>{item.name}</span></button>;
          })}
          {!layers.length && <p className="layer-empty">Add a layer to start your scene, or open a Figma scene file.</p>}
        </div>
        <div className="layer-footer"><span className="status-dot" /> {layers.length} {layers.length === 1 ? 'layer' : 'layers'}</div>
      </aside>

      <section className="preview panel" aria-label="Canvas workspace">
        <div className="preview-toolbar">
          <div className="view-switch" aria-label="Scene view">
            <button aria-pressed={view === 'preview'} onClick={() => switchView('preview')}>Preview</button>
            <button aria-pressed={view === 'start'} onClick={() => switchView('start')}>Start</button>
            <button aria-pressed={view === 'end'} title={project.scene.end ? 'Edit end state' : 'Duplicate start as end state'}
              onClick={() => switchView('end')}>End{!project.scene.end && <Plus size={12}/>}</button>
          </div>
          <button className="button transition-button" disabled={!project.scene.end} onClick={() => { head.pause(); setTransition(true); }}>
            <WandSparkles size={16}/> Generate transition
          </button>
        </div>
        <Canvas scene={project.scene} layers={layers} sample={sample} selected={panel === 'layer' ? selected : ''}
          select={selectLayer} move={view === 'preview' ? undefined : (id, x, y) => updateLayer(id, { x, y })}/>
      </section>

      <aside className="inspector panel" aria-label="Inspector">
        <div className="panel-header"><h2><Settings2 size={17}/> Inspector</h2></div>
        <div className="inspector-tabs">
          <button aria-pressed={panel === 'layer'} onClick={() => setPanel('layer')}>Layer</button>
          <button aria-pressed={panel === 'motion'} onClick={() => setPanel('motion')}>Animation</button>
        </div>
        <div className="inspector-scroll">
          {panel === 'layer' ? <LayerInspector key={`${state}-${selected}`} layer={layer} scene={project.scene} isEnd={state === 'end'}
            changeLayer={changes => updateLayer(selected, changes)} remove={removeLayer} addTrack={() => addNode('track')}
            changeScene={changes => { head.pause(); setProject(previous => ({ ...previous, scene: { ...previous.scene, ...changes } })); }}/>
            : <MotionInspector key={selection?.path.join('.')} node={activeNode} stepIndex={selection?.index ?? 0}
              layers={project.scene.start} updateNode={updateNode} removeNode={removeNode} moveNode={moveNode}
              selectStep={index => { if (selection) setSelection({ ...selection, index }); }}/>}
          <label className="field project-name"><span>Project name</span><input value={project.name}
            onChange={event => setProject({ ...project, name: event.target.value })}
            onBlur={() => { if (!project.name.trim()) setProject({ ...project, name: 'Untitled animation' }); }}/></label>
        </div>
      </aside>

      <TimelineEditor nodes={nodes} layers={project.scene.start} duration={duration} head={head} branch={branch}
        changeBranch={chooseBranch} selection={selection} select={selectNode} add={addNode} hasLayer={project.scene.start.length > 0}
        valid={!compilation.error} play={playback} seek={seek}/>
    </div>

    <footer className="workspace-footer">
      {compilation.error ? <span className="error-status" role="alert"><AlertCircle size={14}/>{compilation.error}</span> :
        unbound.length ? <span className="error-status"><AlertCircle size={14}/> Unbound targets: {unbound.map(target => target.id).join(', ')}</span> :
        <span><Circle size={9} fill="currentColor" className="ready-dot"/> Motion JSON v1</span>}
      <span>iOS <b>·</b> Android <b>·</b> React</span>
    </footer>
    {message && <div className={`notification ${message.error ? 'error' : ''}`} role={message.error ? 'alert' : 'status'}>
      {message.text}<button className="icon-button" aria-label="Dismiss message" onClick={() => setMessage(undefined)}><X size={16}/></button>
    </div>}
    {transition && <TransitionDialog scene={project.scene} replaces={nodes.length > 0} close={() => setTransition(false)} apply={next => {
      replaceNodes(next);
      setTransition(false);
      setSelection(undefined);
      setView('preview');
      head.reset();
      notify('Transition generated. Select a block to refine it.');
    }}/>}
  </main>;
}

createRoot(document.getElementById('root')!).render(<StrictMode><Studio/></StrictMode>);

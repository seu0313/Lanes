import { StrictMode, useEffect, useLayoutEffect, useMemo, useRef, useState, type DragEvent } from 'react';
import { createRoot } from 'react-dom/client';
import {
  AlertCircle, ArrowDown, ArrowDownToLine, ArrowUp, ChevronDown, Circle, Clapperboard, Clock3, Copy, Ellipsis,
  FilePlus2, Focus, FolderOpen, Image as ImageIcon, Keyboard, Layers3, Plus, Redo2, Save, Settings2, Square,
  Trash2, Type, Undo2, Upload, WandSparkles, X,
} from 'lucide-react';
import { compileMotion, type MotionEffect, type MotionNode } from '../vendor/motion/core';
import { Canvas, type CanvasMenuControls } from './Canvas';
import { ContextMenu, menuFor, menuKey, type ContextMenuState, type MenuEvent, type MenuItems } from './ContextMenu';
import { readDraft, writeDraft } from './draft';
import { canAddEffect, defaultEffect, effectLabels, effectProperties } from './effects';
import { downloadJSON, fileStem, readImage } from './files';
import { useProjectHistory } from './history';
import { LayerInspector, MotionInspector } from './Inspector';
import { presetLabels, presetSteps, type Preset } from './presets';
import { addLayer, demoProject, duplicateLayer, layerBaseline, newProject, readProject, type Project } from './project';
import { validateScene, type Layer } from './scene';
import { TimelineEditor, type SelectedStep } from './TimelineEditor';
import { editNode, editNodes, editTrackSteps, nodeAt, nodesFor, setStepDuration,
  type Block, type Branch, type Group, type NodePath } from './timeline';
import { TransitionDialog } from './TransitionDialog';
import { usePlayhead } from './usePlayhead';
import './studio.css';

type View = 'preview' | 'start' | 'end';

const layerIcons = { shape: Square, text: Type, image: ImageIcon };
const groupLabels = { serial: 'Serial group', parallel: 'Parallel group', stagger: 'Stagger group' } as const;
const groupTypes = Object.keys(groupLabels) as Group['type'][];
type Point = CanvasMenuControls['point'];

function Studio({ initial }: { initial: Project }) {
  const { project, edit: setProject, undo, redo, canUndo, canRedo } = useProjectHistory(initial);
  const [branch, setBranch] = useState<Branch>('nodes');
  const [requestedView, setView] = useState<View>(initial.motion.nodes.length ? 'preview' : 'start');
  const [selected, setSelected] = useState(initial.scene.start[0]?.id ?? '');
  const [selection, setSelection] = useState<SelectedStep>();
  const [structure, setStructure] = useState(false);
  const [panel, setPanel] = useState<'layer' | 'motion'>('layer');
  const [layerMenu, setLayerMenu] = useState(false);
  const [filter, setFilter] = useState('');
  const [projectMenu, setProjectMenu] = useState(false);
  const [transition, setTransition] = useState(false);
  const [context, setContext] = useState<ContextMenuState>();
  const [dropping, setDropping] = useState(false);
  const [draftStatus, setDraftStatus] = useState<'saving' | 'saved' | 'unavailable'>('saving');
  const [message, setMessage] = useState<{ text: string; error?: boolean }>();
  const fileInput = useRef<HTMLInputElement>(null);
  const imageInput = useRef<HTMLInputElement>(null);
  const imagePoint = useRef<Point>(undefined);
  const shortcuts = useRef<HTMLDialogElement>(null);
  const liveProject = useRef(initial);
  const fileRequest = useRef(0);

  const nodes = nodesFor(project.motion, branch);
  const view = requestedView === 'end' && !project.scene.end ? 'start' : requestedView;
  const state = view === 'end' ? 'end' : 'start';
  const layers = project.scene[state] ?? [];
  const layer = layers.find(layer => layer.id === selected);
  const query = filter.trim().toLocaleLowerCase();
  const layersShown = [...layers].reverse().filter(layer => `${layer.name} ${layer.id}`.toLocaleLowerCase().includes(query));
  const layerIndex = layers.findIndex(layer => layer.id === selected);
  const presetLayer = view === 'end' ? undefined : project.scene.start.find(layer => layer.id === selected);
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

  useLayoutEffect(() => { liveProject.current = project; }, [project]);
  useEffect(() => {
    let latest = true;
    setDraftStatus('saving');
    void writeDraft(project).then(
      () => { if (latest) setDraftStatus('saved'); },
      () => { if (latest) setDraftStatus('unavailable'); },
    );
    return () => { latest = false; };
  }, [project]);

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

  function navigateHistory(direction: 'undo' | 'redo') {
    if (direction === 'undo' ? !canUndo : !canRedo) return;
    fileRequest.current += 1;
    head.pause();
    (direction === 'undo' ? undo : redo)();
    setSelection(undefined);
    setPanel('layer');
  }

  useEffect(() => {
    function shortcut(event: KeyboardEvent) {
      const target = event.target;
      if (event.defaultPrevented || event.altKey || (target instanceof Element && target.closest('dialog'))) return;
      const editing = target instanceof Element && target.closest('input,textarea,select,[contenteditable]');
      const key = event.key.toLowerCase();
      if (event.ctrlKey || event.metaKey) {
        if (key === 's') {
          event.preventDefault();
          if (editing instanceof HTMLElement) {
            editing.blur();
            window.setTimeout(saveProject, 0);
          } else saveProject();
        } else if (!editing && (key === 'z' || key === 'y')) {
          event.preventDefault();
          navigateHistory(key === 'y' || event.shiftKey ? 'redo' : 'undo');
        } else if (!editing && key === 'd' && layer && panel === 'layer') {
          event.preventDefault();
          copyLayer();
        }
        return;
      }
      if (editing) return;
      if (key === '?') { event.preventDefault(); shortcuts.current?.showModal(); }
      if (!duration) return;
      if (event.code === 'Space' && !(target instanceof Element && target.closest('button'))) {
        event.preventDefault();
        if (head.playing) head.pause();
        else playback(event.shiftKey ? -1 : head.direction);
      } else if (key === 'j' || key === 'k' || key === 'l') {
        event.preventDefault();
        if (key === 'k') head.pause();
        else playback(key === 'j' ? -1 : 1);
      } else if (key === 'arrowleft' || key === 'arrowright' || key === 'home' || key === 'end') {
        event.preventDefault();
        const amount = event.shiftKey ? 0.25 : 1 / 30;
        seek(key === 'home' ? 0 : key === 'end' ? duration : head.time + (key === 'arrowleft' ? -amount : amount));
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
    fileRequest.current += 1;
    setProject(project);
    setBranch('nodes');
    setView(demo || project.motion.nodes.length ? 'preview' : 'start');
    setSelection(undefined);
    setStructure(false);
    setSelected(project.scene.start[0]?.id ?? '');
    setPanel('layer');
    setFilter('');
    setProjectMenu(false);
    head.reset(demo ? compileMotion(project.motion).duration : 0);
  }

  async function openFile(file: File) {
    const request = ++fileRequest.current;
    try {
      const read = readProject(JSON.parse(await file.text()), file.name.replace(/(?:\.motion)?\.json$/i, ''));
      if (request !== fileRequest.current) return;
      load(read);
      notify(`Opened ${read.name}.`);
    } catch (error) {
      if (request === fileRequest.current) notify((error as Error).message, true);
    }
  }

  async function openImage(file: File, point?: Point) {
    const request = ++fileRequest.current;
    try {
      const image = await readImage(file);
      if (request === fileRequest.current) insertLayer('image', image, liveProject.current, point);
    } catch (error) {
      if (request === fileRequest.current) notify((error as Error).message, true);
    }
  }

  function dropFile(event: DragEvent<HTMLElement>) {
    setDropping(false);
    const [file] = event.dataTransfer.files;
    if (!file) return;
    event.preventDefault();
    if (file.type.startsWith('image/')) void openImage(file);
    else void openFile(file);
  }

  function saveProject() {
    try {
      const current = liveProject.current;
      validateScene(current.scene);
      compileMotion(current.motion);
      downloadJSON(`${fileStem(current.name)}.motion-project.json`, current);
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
    if (view === 'preview') setView('start');
    setProject(previous => {
      const layers = previous.scene[state] ?? [];
      const current = layers.find(layer => layer.id === target);
      if (!current || Object.entries(changes).every(([key, value]) => Object.is(current[key as keyof Layer], value))) return previous;
      return { ...previous, scene: { ...previous.scene,
        [state]: layers.map(layer => layer.id === target ? { ...layer, ...changes } : layer),
      } };
    }, `${state}:${target}:${Object.keys(changes).join(',')}`);
  }

  function removeLayer(id = selected) {
    head.pause();
    setProject(previous => ({ ...previous, scene: { ...previous.scene,
      [state]: (previous.scene[state] ?? []).filter(layer => layer.id !== id),
    } }));
    setSelected('');
  }

  function insertLayer(kind: Layer['kind'], image?: string, current = project, point?: Point) {
    const next = addLayer(current, state, kind, image, point);
    setProject(next.project);
    selectLayer(next.layer.id);
    head.pause();
    setView(state);
  }

  function copyLayer(id = selected) {
    const copy = duplicateLayer(liveProject.current, state, id);
    if (!copy) return;
    head.pause();
    setProject(copy.project);
    setFilter('');
    selectLayer(copy.id);
    setView(state);
  }

  function arrangeLayer(direction: -1 | 1, id = selected) {
    const currentLayers = liveProject.current.scene[state] ?? [];
    const index = currentLayers.findIndex(layer => layer.id === id);
    const current = currentLayers[index];
    const other = currentLayers[index + direction];
    if (!current || !other) return;
    const reordered = [...currentLayers];
    reordered[index] = other;
    reordered[index + direction] = current;
    head.pause();
    setProject(previous => ({ ...previous, scene: { ...previous.scene, [state]: reordered } }));
  }

  function replaceNodes(next: readonly MotionNode[]) {
    head.pause();
    setProject(previous => ({ ...previous, motion: { ...previous.motion, [branch]: next } }));
  }

  function applyPreset(preset: Preset, target = presetLayer) {
    if (!target || compilation.error) return;
    appendNode({ type: 'track', target: target.id, steps: presetSteps(preset, target) });
    setStructure(false);
    setView('preview');
    head.reset(duration);
    notify(`${presetLabels[preset]} added to ${target.name}.`);
  }

  function resizeStep(path: NodePath, index: number, duration: number) {
    const next = setStepDuration(currentNodes(), path, index, duration);
    commitStepEdit(next, path, index);
  }

  function commitStepEdit(next: readonly MotionNode[], path: NodePath, index: number) {
    if (next === currentNodes()) return;
    try {
      compileMotion({ ...liveProject.current.motion, [branch]: next });
      replaceNodes(next);
      selectNode(path, index);
    } catch (error) { notify((error as Error).message, true); }
  }

  function addNode(type: Group['type'] | 'track', root = false) {
    const parent = !root && selection ? activeNode && activeNode.type !== 'track' ? selection.path : selection.path.slice(0, -1) : [];
    if (type === 'track') addTrack(parent);
    else addGroup(type, parent);
  }

  function addTrack(parent: NodePath, target = project.scene.start.find(layer => layer.id === selected)?.id ?? project.scene.start[0]?.id) {
    if (target) appendNode({ type: 'track', target, steps: [{ duration: 0.3, effects: [] }] }, parent);
  }

  function addGroup(type: Group['type'], parent: NodePath) {
    appendNode(type === 'stagger' ? { type, delay: 0.1, children: [] } : { type, children: [] }, parent);
    setStructure(true);
  }

  function appendNode(entry: MotionNode, parent: NodePath = []) {
    const current = currentNodes();
    const group = nodeAt(current, parent);
    const siblings = parent.length ? group && group.type !== 'track' ? group.children : undefined : current;
    if (!siblings) return;
    replaceNodes(editNodes(current, parent, list => [...list, entry]));
    setSelection({ path: [...parent, siblings.length], index: 0 });
    setPanel('motion');
    if (entry.type === 'track') setSelected(entry.target);
  }

  function updateNode(update: (node: MotionNode) => MotionNode) {
    if (selection) replaceNodes(editNode(currentNodes(), selection.path, update));
  }

  function removeNode(path = selection?.path) {
    if (!path) return;
    replaceNodes(editNodes(currentNodes(), path.slice(0, -1), siblings => siblings.filter((_, index) => index !== path.at(-1))));
    setSelection(undefined);
  }

  function moveNode(amount: number, currentSelection = selection) {
    if (!currentSelection) return;
    const activeNodes = currentNodes();
    const path = currentSelection.path.slice(0, -1);
    const group = path.length ? nodeAt(activeNodes, path) : undefined;
    const siblings = group && group.type !== 'track' ? group.children : activeNodes;
    const from = currentSelection.path.at(-1);
    if (from === undefined) return;
    const to = from + amount;
    const current = siblings[from];
    const adjacent = siblings[to];
    if (!current || !adjacent) return;
    replaceNodes(editNodes(activeNodes, path, list => {
      const ordered = [...list];
      ordered[from] = adjacent;
      ordered[to] = current;
      return ordered;
    }));
    setSelection({ ...currentSelection, path: [...path, to] });
  }

  function currentNodes() {
    return nodesFor(liveProject.current.motion, branch);
  }

  function openContext(event: MenuEvent, title: string, items: MenuItems) {
    head.pause();
    setProjectMenu(false);
    setLayerMenu(false);
    setContext(menuFor(event, title, items));
  }

  function closeContext(restoreFocus: boolean) {
    setContext(undefined);
    if (restoreFocus && context?.anchor.isConnected) context.anchor.focus({ preventScroll: true });
  }

  function pickImage(point?: Point) {
    imagePoint.current = point;
    imageInput.current?.click();
  }

  function showCanvasMenu(event: MenuEvent, controls?: CanvasMenuControls) {
    const point = controls?.point;
    openContext(event, controls ? 'Canvas' : 'Layers', [
      { label: 'Add rectangle', icon: Square, action: () => insertLayer('shape', undefined, liveProject.current, point) },
      { label: 'Add text', icon: Type, action: () => insertLayer('text', undefined, liveProject.current, point) },
      { label: 'Import image', icon: ImageIcon, action: () => pickImage(point) },
      ...(controls ? [
        null,
        { label: 'Fit canvas', icon: Focus, action: controls.fit },
        { label: 'Actual size', action: controls.actualSize },
      ] : []),
    ]);
  }

  function showLayerMenu(event: MenuEvent, target: Layer) {
    selectLayer(target.id);
    const index = layers.findIndex(layer => layer.id === target.id);
    const animatable = state === 'start';
    openContext(event, target.name, [
      { label: 'Edit layer', icon: Settings2, action: () => { setView(state); selectLayer(target.id); } },
      ...(animatable ? [
        { label: 'Add animation track', icon: Plus, action: () => addTrack([], target.id) },
        { label: 'Motion presets', icon: WandSparkles, disabled: !!compilation.error,
          items: (Object.keys(presetLabels) as Preset[]).map(preset => ({
            label: presetLabels[preset], action: () => applyPreset(preset, target),
          })) },
      ] : []),
      null,
      { label: 'Duplicate layer', icon: Copy, hint: '⌘/Ctrl D', action: () => copyLayer(target.id) },
      { label: 'Bring forward', icon: ArrowUp, disabled: index === layers.length - 1, action: () => arrangeLayer(1, target.id) },
      { label: 'Send backward', icon: ArrowDown, disabled: index <= 0, action: () => arrangeLayer(-1, target.id) },
      null,
      { label: 'Delete layer', icon: Trash2, danger: true, action: () => removeLayer(target.id) },
    ]);
  }

  function showStepMenu(event: MenuEvent, block: Block) {
    const { path, index, step } = block;
    selectNode(path, index);
    const editStep = (action: 'copy' | 'hold' | 'delete' | MotionEffect['property']) => {
      const current = currentNodes();
      if (action === 'delete') {
        replaceNodes(editTrackSteps(current, path, steps => steps.filter((_, position) => position !== index)));
        setSelection({ path, index: Math.max(0, index - 1) });
        return;
      }
      const inserting = action === 'copy' || action === 'hold';
      const next = editTrackSteps(current, path, steps => {
        const active = steps[index];
        if (!active) return steps;
        if (inserting) return [
          ...steps.slice(0, index + 1), action === 'copy' ? active : { duration: 0.3, effects: [] }, ...steps.slice(index + 1),
        ];
        if (!canAddEffect(active.effects, action)) return steps;
        return steps.map((entry, position) => position === index
          ? { ...entry, effects: [...entry.effects, defaultEffect(action)] } : entry);
      });
      commitStepEdit(next, path, inserting ? index + 1 : index);
    };
    openContext(event, `Step ${index + 1} · ${block.target}`, [
      { label: 'Add effect', icon: Plus, items: effectProperties.map(property => ({
        label: effectLabels[property], disabled: !canAddEffect(step.effects, property), action: () => editStep(property),
      })) },
      { label: 'Duplicate step', icon: Copy, action: () => editStep('copy') },
      { label: 'Insert hold after', icon: Clock3, action: () => editStep('hold') },
      null,
      { label: 'Seek to start', action: () => seek(block.start) },
      { label: 'Seek to end', action: () => seek(block.end) },
      null,
      { label: 'Delete step', icon: Trash2, danger: true, action: () => editStep('delete') },
    ]);
  }

  function groupMenu(parent: NodePath) {
    return groupTypes.map(type => ({ label: groupLabels[type], action: () => addGroup(type, parent) }));
  }

  function showTrackMenu(event: MenuEvent, time?: number) {
    openContext(event, 'Timeline', [
      { label: 'Add track', icon: Plus, disabled: !project.scene.start.length, action: () => addTrack([]) },
      { label: 'Add group', icon: Layers3, items: groupMenu([]) },
      ...(time !== undefined && duration ? [null, { label: 'Seek here', icon: Clock3, action: () => seek(time) }] : []),
    ]);
  }

  function showNodeMenu(event: MenuEvent, path: NodePath, node: MotionNode) {
    const selected = { path, index: 0 };
    selectNode(path);
    openContext(event, node.type === 'track' ? node.target : groupLabels[node.type], [
      ...(node.type === 'track' ? [
        { label: 'Add step', icon: Plus, action: () => commitStepEdit(editTrackSteps(currentNodes(), path, steps => [
          ...steps, { duration: 0.3, effects: [] },
        ]), path, node.steps.length) },
      ] : [
        { label: 'Add child track', icon: Plus, disabled: !project.scene.start.length, action: () => addTrack(path) },
        { label: 'Add child group', icon: Layers3, items: groupMenu(path) },
      ]),
      null,
      { label: 'Move earlier', icon: ArrowUp, action: () => moveNode(-1, selected) },
      { label: 'Move later', icon: ArrowDown, action: () => moveNode(1, selected) },
      null,
      { label: node.type === 'track' ? 'Delete track' : 'Delete group', icon: Trash2, danger: true, action: () => removeNode(path) },
    ]);
  }

  return <main className="app" onDragOver={event => {
    if (!event.dataTransfer.types.includes('Files')) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = 'copy';
    setDropping(true);
  }} onDragLeave={event => {
    if (!(event.relatedTarget instanceof Node) || !event.currentTarget.contains(event.relatedTarget)) setDropping(false);
  }} onDrop={dropFile}>
    <header className="workspace-header">
      <div className="identity">
        <span className="brand-mark" aria-hidden="true"><i/><i/><i/></span>
        <span className="wordmark">Motion <span>Studio</span></span>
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
        <div className="history-actions" aria-label="Edit history">
          <button className="icon-button" title="Undo (Ctrl or ⌘ Z)" aria-label="Undo" disabled={!canUndo}
            onClick={() => navigateHistory('undo')}><Undo2 size={17}/></button>
          <button className="icon-button" title="Redo (Ctrl or ⌘ Shift Z)" aria-label="Redo" disabled={!canRedo}
            onClick={() => navigateHistory('redo')}><Redo2 size={17}/></button>
        </div>
        <button className="button" onClick={() => fileInput.current?.click()} title="Open JSON, a Studio project, or a Figma scene"><FolderOpen size={16}/><span>Open file</span></button>
        <button className="button" onClick={saveProject} disabled={!!compilation.error}><Save size={16}/><span>Save project</span></button>
        <button className="button primary" onClick={exportMotion} disabled={!!compilation.error}><ArrowDownToLine size={16}/><span>Export JSON</span></button>
      </div>
      <input ref={fileInput} className="visually-hidden" aria-label="Open Studio, Figma scene, or Motion JSON" type="file" accept=".json,application/json"
        onChange={event => { const file = event.target.files?.[0]; event.target.value = ''; if (file) void openFile(file); }}/>
      <input ref={imageInput} className="visually-hidden" aria-label="Choose image asset" type="file" accept="image/png,image/jpeg,image/webp,image/gif"
        onChange={event => {
          const file = event.target.files?.[0];
          const point = imagePoint.current;
          imagePoint.current = undefined;
          event.target.value = '';
          if (file) void openImage(file, point);
        }}/>
    </header>

    <div className="studio-grid">
      <aside className="layers panel" aria-label="Layers">
        <div className="panel-header"><h2>Layers</h2><div className="menu-anchor">
          <button className="icon-button" aria-label="Add layer" title="Add layer" aria-expanded={layerMenu} onClick={() => setLayerMenu(!layerMenu)}><Plus size={18}/></button>
          {layerMenu && <div className="popup layer-menu">{(['shape', 'text', 'image'] as const).map(kind => {
            const Icon = layerIcons[kind];
            return <button key={kind} onClick={() => {
              setLayerMenu(false);
              if (kind === 'image') pickImage();
              else insertLayer(kind);
            }}><Icon size={16}/> {{ shape: 'Rectangle', text: 'Text', image: 'Image' }[kind]}</button>;
          })}</div>}
        </div></div>
        <div className="layer-search"><input type="search" aria-label="Search layers" placeholder="Find layers…" value={filter}
          onChange={event => setFilter(event.target.value)}/></div>
        <div className="layer-list" onContextMenu={event => showCanvasMenu(event)}>
          {layersShown.map(item => {
            const Icon = layerIcons[item.kind];
            return <div key={item.id} className={`layer-entry ${selected === item.id ? 'active' : ''}`}
              onContextMenu={event => showLayerMenu(event, item)}>
              <button title={item.name} className="layer-row" aria-pressed={selected === item.id} aria-haspopup="menu"
                onClick={() => selectLayer(item.id)} onKeyDown={event => { if (menuKey(event)) showLayerMenu(event, item); }}>
                <Icon size={15}/><span>{item.name}</span>
              </button>
              <button className="icon-button layer-more" aria-label={`Actions for ${item.name}`} aria-haspopup="menu"
                onClick={event => showLayerMenu(event, item)}><Ellipsis size={17}/></button>
            </div>;
          })}
          {!layers.length && <div className="layer-empty">
            <p>Add a layer to start your scene.</p>
            <button className="button" onClick={() => insertLayer('shape')}><Plus size={15}/> Add rectangle</button>
          </div>}
          {!!layers.length && !layersShown.length && <p className="layer-empty">No layers match your search.</p>}
        </div>
        <div className="layer-footer">
          <span>{filter ? `${layersShown.length} / ${layers.length}` : layers.length} {layers.length === 1 ? 'layer' : 'layers'}</span>
          <div className="layer-actions">
            <button className="icon-button" title="Duplicate layer" aria-label="Duplicate layer" disabled={!layer} onClick={() => copyLayer()}><Copy size={15}/></button>
            <button className="icon-button" title="Bring layer forward" aria-label="Bring layer forward"
              disabled={!layer || layerIndex === layers.length - 1} onClick={() => arrangeLayer(1)}><ArrowUp size={15}/></button>
            <button className="icon-button" title="Send layer backward" aria-label="Send layer backward"
              disabled={!layer || layerIndex <= 0} onClick={() => arrangeLayer(-1)}><ArrowDown size={15}/></button>
          </div>
        </div>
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
          select={selectLayer} move={view === 'preview' ? undefined : (id, x, y) => updateLayer(id, { x, y })}
          canvasMenu={showCanvasMenu} layerMenu={showLayerMenu}/>
      </section>

      <aside className="inspector panel" aria-label="Inspector">
        <div className="panel-header"><h2>Inspector</h2></div>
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
            onChange={event => {
              const name = event.target.value;
              setProject(previous => previous.name === name ? previous : { ...previous, name }, 'project-name');
            }}
            onBlur={() => {
              if (!project.name.trim()) setProject(previous => ({ ...previous, name: 'Untitled animation' }), 'project-name');
            }}/></label>
        </div>
      </aside>

      <TimelineEditor nodes={nodes} layers={project.scene.start} duration={duration} head={head} branch={branch}
        changeBranch={chooseBranch} selection={selection} select={selectNode} add={addNode} hasLayer={project.scene.start.length > 0}
        valid={!compilation.error} play={playback} seek={seek}
        structure={structure} setStructure={setStructure} presetTarget={presetLayer?.name} applyPreset={applyPreset} resize={resizeStep}
        stepMenu={showStepMenu} nodeMenu={showNodeMenu} trackMenu={showTrackMenu}/>
    </div>

    <footer className="workspace-footer">
      {compilation.error ? <span className="error-status" role="alert"><AlertCircle size={14}/>{compilation.error}</span> :
        unbound.length ? <span className="error-status"><AlertCircle size={14}/> Unbound targets: {unbound.map(target => target.id).join(', ')}</span> :
        <span><Circle size={9} fill="currentColor" className="ready-dot"/> Motion JSON v1</span>}
      <div className="workspace-status">
        <span className={draftStatus === 'unavailable' ? 'error-status' : ''} aria-live="polite">
          {draftStatus === 'saving' ? 'Saving draft…' : draftStatus === 'saved' ? 'Draft saved locally' : 'Local draft unavailable'}
        </span>
        <button className="icon-button" title="Keyboard shortcuts (?)" aria-label="Keyboard shortcuts"
          onClick={() => shortcuts.current?.showModal()}><Keyboard size={17}/></button>
      </div>
    </footer>
    {dropping && <div className="drop-target"><div><Upload size={25}/><strong>Drop a project, Figma scene, Motion JSON, or image</strong></div></div>}
    {context && <ContextMenu key={`${context.title}-${context.x}-${context.y}`} menu={context} close={closeContext}/>}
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
    <dialog ref={shortcuts} className="transition-dialog shortcut-dialog" aria-labelledby="shortcut-title">
      <header>
        <h2 id="shortcut-title"><Keyboard size={18}/> Keyboard shortcuts</h2>
        <button className="icon-button" aria-label="Close shortcuts" onClick={() => shortcuts.current?.close()}><X size={17}/></button>
      </header>
      <dl>
        <div><dt>Play or pause</dt><dd><kbd>Space</kbd></dd></div>
        <div><dt>Reverse / pause / forward</dt><dd><kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd></dd></div>
        <div><dt>Seek by 1/30 s</dt><dd><kbd>←</kbd> <kbd>→</kbd></dd></div>
        <div><dt>Seek by 0.25 s</dt><dd><kbd>Shift</kbd> <kbd>← / →</kbd></dd></div>
        <div><dt>Seek to start / end</dt><dd><kbd>Home</kbd> <kbd>End</kbd></dd></div>
        <div><dt>Undo / redo</dt><dd><kbd>Ctrl / ⌘</kbd> <kbd>Z / Shift Z</kbd></dd></div>
        <div><dt>Duplicate layer</dt><dd><kbd>Ctrl / ⌘</kbd> <kbd>D</kbd></dd></div>
        <div><dt>Open context menu</dt><dd><kbd>Shift</kbd> <kbd>F10</kbd></dd></div>
        <div><dt>Download project</dt><dd><kbd>Ctrl / ⌘</kbd> <kbd>S</kbd></dd></div>
      </dl>
    </dialog>
  </main>;
}

const root = createRoot(document.getElementById('root')!);
void readDraft().catch(() => undefined).then(project => {
  root.render(<StrictMode><Studio initial={project ?? demoProject()}/></StrictMode>);
});

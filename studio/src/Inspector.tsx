import { useState, type ReactNode } from 'react';
import { ChevronDown, ChevronUp, CircleHelp, Clock3, Copy, Plus, Trash2 } from 'lucide-react';
import type { MotionColor, MotionEasing, MotionEffect, MotionNode, MotionStep } from '../../react/src/core.js';
import { canAddEffect, defaultEffect, effectLabels, effectProperties } from './effects';
import { useTranslate } from './LocaleProvider';
import { localizeDiagnostic } from './localization';
import { colorHex, hexColor, type Layer, type Scene } from './scene';

const easingTypes = ['linear', 'ease', 'easeIn', 'easeOut', 'easeInOut', 'cubicBezier', 'spring'] as const;
const easingLabels = {
  linear: 'Linear', ease: 'Ease', easeIn: 'Ease in', easeOut: 'Ease out',
  easeInOut: 'Ease in out', cubicBezier: 'Cubic Bézier', spring: 'Spring',
} as const;

export function NumberField({ label, value, change, step = 'any', min, max }: {
  label: string; value: number; change: (value: number) => void; step?: string; min?: number; max?: number;
}) {
  const [draft, setDraft] = useState<string | null>(null);
  return <label className="field">
    <span>{label}</span>
    <input type="number" value={draft ?? String(value)} min={min} max={max} step={step}
      onFocus={event => event.target.select()}
      onChange={event => setDraft(event.target.value)}
      onBlur={event => {
        const number = event.target.valueAsNumber;
        if (Number.isFinite(number) && (min === undefined || number >= min) && (max === undefined || number <= max)) change(number);
        setDraft(null);
      }}
      onKeyDown={event => { if (event.key === 'Enter') event.currentTarget.blur(); }}
    />
  </label>;
}

type ColorLabel = 'Background' | 'Fill' | 'Text color' | 'From' | 'To';

function ColorField({ label, value, change }: { label: ColorLabel; value: MotionColor; change: (color: MotionColor) => void }) {
  const t = useTranslate();
  return <div className="field-pair">
    <label className="field"><span>{t(label)}</span><div className="swatch-input">
      <input aria-label={t(label)} type="color" value={colorHex(value)} onChange={event => change(hexColor(event.target.value, value.alpha))}/>
      <span>{colorHex(value).toUpperCase()}</span>
    </div></label>
    <NumberField label={t(`${label} alpha`)} value={value.alpha} change={alpha => change({ ...value, alpha })} min={0} max={1} step="0.01"/>
  </div>;
}

function PanelSection({ title, children }: { title: string; children: ReactNode }) {
  return <section className="inspector-section"><h3>{title}</h3>{children}</section>;
}

interface LayerInspectorProps {
  layer: Layer | undefined;
  scene: Scene;
  changeLayer: (changes: Partial<Layer>) => void;
  changeScene: (changes: Partial<Scene>) => void;
  remove: () => void;
  addTrack: () => void;
  isEnd: boolean;
}

export function LayerInspector({ layer, scene, changeLayer, changeScene, remove, addTrack, isEnd }: LayerInspectorProps) {
  const t = useTranslate();
  if (!layer) return <PanelSection title={t('Canvas')}>
    <div className="field-pair">
      <NumberField label={t('Width')} value={scene.width} change={width => changeScene({ width })} min={1} max={32768}/>
      <NumberField label={t('Height')} value={scene.height} change={height => changeScene({ height })} min={1} max={32768}/>
    </div>
    <ColorField label="Background" value={scene.background} change={background => changeScene({ background })}/>
  </PanelSection>;

  return <>
    <PanelSection title={t('Layer')}>
      <label className="field"><span>{t('Name')}</span>
        <input value={layer.name} onChange={event => changeLayer({ name: event.target.value })}
          onBlur={() => { if (!layer.name.trim()) changeLayer({ name: layer.id }); }} />
      </label>
      <label className="field"><span>{t('Target ID')}</span><input value={layer.id} readOnly title={t('Bind this ID to the app view')}/></label>
      {layer.sourceIssue && <p className="field-message">{localizeDiagnostic(t, layer.sourceIssue)}</p>}
    </PanelSection>
    <PanelSection title={t('Transform')}>
      <div className="field-pair">
        <NumberField label="X" value={layer.x} change={x => changeLayer({ x })}/>
        <NumberField label="Y" value={layer.y} change={y => changeLayer({ y })}/>
        <NumberField label={t('Width')} value={layer.width} change={width => changeLayer({ width })} min={0.001} max={32768}/>
        <NumberField label={t('Height')} value={layer.height} change={height => changeLayer({ height })} min={0.001} max={32768}/>
        <NumberField label={t('Rotation °')} value={Number((layer.rotation * 180 / Math.PI).toFixed(2))}
          change={degrees => changeLayer({ rotation: degrees * Math.PI / 180 })}/>
        <NumberField label={t('Opacity')} value={layer.opacity} min={0} max={1} step="0.01" change={opacity => changeLayer({ opacity })}/>
      </div>
    </PanelSection>
    <PanelSection title={t('Appearance')}>
      <ColorField label="Fill" value={layer.color} change={color => changeLayer({ color })}/>
      <NumberField label={t('Corner radius')} value={layer.radius} change={radius => changeLayer({ radius })} min={0}/>
      {layer.kind === 'text' && <>
        <label className="field"><span>{t('Text')}</span><input value={layer.text} onChange={event => changeLayer({ text: event.target.value })}/></label>
        <NumberField label={t('Font size')} value={layer.fontSize ?? 21} change={fontSize => changeLayer({ fontSize })} min={1}/>
        {layer.textColor && <ColorField label="Text color" value={layer.textColor} change={textColor => changeLayer({ textColor })}/>}
      </>}
    </PanelSection>
    <div className="inspector-actions">
      {!isEnd && <button className="button" onClick={addTrack}><Plus size={15}/> {t('Add track')}</button>}
      <button className="icon-button danger" title={t('Delete layer')} aria-label={t('Delete layer')} onClick={remove}><Trash2 size={17}/></button>
    </div>
  </>;
}

function EffectEditor({ effect, change, remove }: {
  effect: MotionEffect; change: (effect: MotionEffect) => void; remove: () => void;
}) {
  const t = useTranslate();
  const inherit = effect.from == null;
  return <div className="effect-editor">
    <div className="effect-heading">
      <select aria-label={t('Animated property')} value={effect.property} onChange={event => change(defaultEffect(event.target.value as MotionEffect['property']))}>
        {effectProperties.map(property => <option key={property} value={property}>{t(effectLabels[property])}</option>)}
      </select>
      <button className="icon-button danger" aria-label={t('Remove effect')} title={t('Remove effect')} onClick={remove}><Trash2 size={15}/></button>
    </div>
    <label className="check-row">
      <input type="checkbox" checked={inherit} onChange={event => {
        const from = event.target.checked ? undefined : effect.to;
        if (effect.property === 'backgroundColor') change({ ...effect, from: from as MotionColor | undefined });
        else change({ ...effect, from: from as number | undefined });
      }}/> {t('Inherit start')}
    </label>
    {effect.property === 'backgroundColor' ? <>
      {effect.from != null && <ColorField label="From" value={effect.from} change={from => change({ ...effect, from })}/>}
      <ColorField label="To" value={effect.to} change={to => change({ ...effect, to })}/>
    </> : <div className="field-pair">
      {effect.from != null && <NumberField label={t('From')} value={effect.from}
        change={from => change({ ...effect, from })} min={effect.property === 'opacity' ? 0 : undefined} max={effect.property === 'opacity' ? 1 : undefined}/>}
      <NumberField label={t('To')} value={effect.to} change={to => change({ ...effect, to })}
        min={effect.property === 'opacity' ? 0 : undefined} max={effect.property === 'opacity' ? 1 : undefined}/>
    </div>}
  </div>;
}

function defaultEasing(type: MotionEasing['type']): MotionEasing {
  if (type === 'spring') return { type, dampingRatio: 0.7, stiffness: 160 };
  if (type === 'cubicBezier') return { type, x1: 0.42, y1: 0, x2: 0.58, y2: 1 };
  return { type };
}

interface MotionInspectorProps {
  node: MotionNode | undefined;
  stepIndex: number;
  layers: Layer[];
  updateNode: (update: (node: MotionNode) => MotionNode) => void;
  selectStep: (index: number) => void;
  removeNode: () => void;
  moveNode: (amount: number) => void;
}

export function MotionInspector({ node, stepIndex, layers, updateNode, selectStep, removeNode, moveNode }: MotionInspectorProps) {
  const t = useTranslate();
  if (!node) return <div className="inspector-empty"><Clock3 size={24}/><p>{t('Select a step in the timeline or a node in Structure.')}</p></div>;

  const step = node.type === 'track' ? node.steps[stepIndex] : undefined;
  const nextEffect = step && effectProperties.find(property => canAddEffect(step.effects, property));
  function updateStep(edit: (step: MotionStep) => MotionStep) {
    updateNode(current => current.type === 'track'
      ? { ...current, steps: current.steps.map((item, index) => index === stepIndex ? edit(item) : item) } : current);
  }
  function newStep() {
    if (node?.type !== 'track') return;
    updateNode(current => current.type === 'track'
      ? { ...current, steps: [...current.steps, { duration: 0.3, effects: [] }] } : current);
    selectStep(node.steps.length);
  }
  function duplicateStep() {
    if (!step) return;
    updateNode(current => current.type === 'track' ? {
      ...current, steps: [...current.steps.slice(0, stepIndex + 1), step, ...current.steps.slice(stepIndex + 1)],
    } : current);
    selectStep(stepIndex + 1);
  }
  function moveStep(offset: number) {
    if (node?.type !== 'track' || stepIndex + offset < 0 || stepIndex + offset >= node.steps.length) return;
    const next = stepIndex + offset;
    updateNode(current => {
      if (current.type !== 'track') return current;
      const steps = [...current.steps];
      [steps[stepIndex], steps[next]] = [steps[next], steps[stepIndex]];
      return { ...current, steps };
    });
    selectStep(next);
  }

  return <>
    <PanelSection title={t(node.type === 'track' ? 'Track' : 'Group')}>
      {node.type === 'track' ? <label className="field"><span>{t('Target')}</span>
        <select value={node.target} onChange={event => updateNode(current => current.type === 'track' ? { ...current, target: event.target.value } : current)}>
          {!layers.some(layer => layer.id === node.target) && <option value={node.target}>{t('{target} (unbound)', { target: node.target })}</option>}
          {layers.map(layer => <option key={layer.id} value={layer.id}>{layer.name}</option>)}
        </select>
      </label> : <>
        <label className="field"><span>{t('Playback')}</span><select value={node.type} onChange={event => {
          const type = event.target.value as 'serial' | 'parallel' | 'stagger';
          updateNode(current => current.type === 'track' ? current
            : type === 'stagger' ? { type, children: current.children, delay: 0.1 } : { type, children: current.children });
        }}><option value="serial">{t('Serial')}</option><option value="parallel">{t('Parallel')}</option><option value="stagger">{t('Stagger')}</option></select></label>
        {node.type === 'stagger' && <NumberField label={t('Delay (s)')} value={node.delay} min={0}
          change={delay => updateNode(current => current.type === 'stagger' ? { ...current, delay } : current)}/>}
        <p className="field-message">{t(node.children.length === 1 ? '{count} child' : '{count} children', { count: node.children.length })}</p>
      </>}
      <div className="inspector-actions padded">
        <button className="icon-button" title={t('Move node earlier')} aria-label={t('Move node earlier')} onClick={() => moveNode(-1)}><ChevronUp size={17}/></button>
        <button className="icon-button" title={t('Move node later')} aria-label={t('Move node later')} onClick={() => moveNode(1)}><ChevronDown size={17}/></button>
        <button className="icon-button danger" title={t('Delete node')} aria-label={t('Delete node')} onClick={removeNode}><Trash2 size={17}/></button>
      </div>
    </PanelSection>
    {node.type === 'track' && <PanelSection title={t('Steps')}>
      <div className="step-picker">
        <select aria-label={t('Selected step')} value={step ? stepIndex : ''} onChange={event => selectStep(Number(event.target.value))}>
          {!step && <option value="">{t('Select a step')}</option>}
          {node.steps.map((item, index) => <option key={index} value={index}>
            {t('Step {index}', { index: index + 1 })} · {item.duration.toFixed(2)}s
          </option>)}
        </select>
        <button className="icon-button" aria-label={t('Add step')} title={t('Add step')} onClick={newStep}><Plus size={17}/></button>
      </div>
      {step && <>
        <div className="field-pair">
          <NumberField label={t('Duration (s)')} value={step.duration} min={0.000001} change={duration => updateStep(item => ({ ...item, duration }))}/>
          <label className="field"><span>{t('Easing')}</span><select value={step.easing?.type ?? 'linear'}
            onChange={event => updateStep(item => ({ ...item, easing: defaultEasing(event.target.value as MotionEasing['type']) }))}>
            {easingTypes.map(type => <option key={type} value={type}>{t(easingLabels[type])}</option>)}
          </select></label>
        </div>
        {step.easing?.type === 'spring' && <div className="field-pair">
          <NumberField label={t('Damping ratio')} value={step.easing.dampingRatio} min={0} change={dampingRatio =>
            updateStep(item => item.easing?.type === 'spring' ? { ...item, easing: { ...item.easing, dampingRatio } } : item)}/>
          <NumberField label={t('Stiffness')} value={step.easing.stiffness} min={0.000001} change={stiffness =>
            updateStep(item => item.easing?.type === 'spring' ? { ...item, easing: { ...item.easing, stiffness } } : item)}/>
        </div>}
        {step.easing?.type === 'cubicBezier' && <div className="field-pair">
          {(['x1', 'y1', 'x2', 'y2'] as const).map(key => <NumberField key={key} label={key} value={(step.easing as Extract<MotionEasing, { type: 'cubicBezier' }>)[key]}
            min={key.startsWith('x') ? 0 : undefined} max={key.startsWith('x') ? 1 : undefined} change={value =>
              updateStep(item => item.easing?.type === 'cubicBezier' ? { ...item, easing: { ...item.easing, [key]: value } } : item)}/>)}
        </div>}
        <div className="inspector-actions padded">
          <button className="icon-button" title={t('Move step earlier')} aria-label={t('Move step earlier')} onClick={() => moveStep(-1)}><ChevronUp size={17}/></button>
          <button className="icon-button" title={t('Move step later')} aria-label={t('Move step later')} onClick={() => moveStep(1)}><ChevronDown size={17}/></button>
          <button className="icon-button" title={t('Duplicate step')} aria-label={t('Duplicate step')} onClick={duplicateStep}><Copy size={16}/></button>
          <button className="icon-button danger" aria-label={t('Delete step')} title={t('Delete step')} onClick={() => {
            updateNode(current => current.type === 'track' ? { ...current, steps: current.steps.filter((_, index) => index !== stepIndex) } : current);
            selectStep(Math.max(0, stepIndex - 1));
          }}><Trash2 size={17}/></button>
        </div>
      </>}
    </PanelSection>}
    {step && <PanelSection title={t('Effects')}>
      {!step.effects.length && <p className="field-message"><CircleHelp size={15}/> {t('This step holds for its duration.')}</p>}
      {step.effects.map((effect, index) => <EffectEditor key={`${stepIndex}-${index}`} effect={effect}
        change={value => updateStep(item => ({ ...item, effects: item.effects.map((entry, i) => i === index ? value : entry) }))}
        remove={() => updateStep(item => ({ ...item, effects: item.effects.filter((_, i) => i !== index) }))}/>)}
      <button className="button" disabled={!nextEffect} onClick={() => {
        if (nextEffect) updateStep(item => ({ ...item, effects: [...item.effects, defaultEffect(nextEffect)] }));
      }}><Plus size={15}/> {t('Add effect')}</button>
    </PanelSection>}
  </>;
}

import { useEffect, useMemo, useRef, useState } from 'react';
import { WandSparkles, X } from 'lucide-react';
import type { MotionDocument } from '../../react/src/core.js';
import { useTranslate } from './LocaleProvider';
import { localizeDiagnostic } from './localization';
import { generateTransition, matchLayers, pairEffects } from './project';
import type { Scene } from './scene';

export function TransitionDialog({ scene, replaces, close, apply }: {
  scene: Scene; replaces: boolean; close: () => void; apply: (nodes: MotionDocument['nodes']) => void;
}) {
  const t = useTranslate();
  const dialog = useRef<HTMLDialogElement>(null);
  const [mapping, setMapping] = useState(new Map<string, string | null>());
  const [excluded, setExcluded] = useState(new Set<string>());

  useEffect(() => { if (dialog.current && !dialog.current.open) dialog.current.showModal(); }, []);
  const mode = scene.matchBy ?? 'id';
  const result = useMemo(() => matchLayers(scene, mode, mapping), [scene, mode, mapping]);
  const valid = new Map<string, { count?: number; issue?: string }>(result.pairs.map(pair => {
    try { return [pair.start.id, { count: pairEffects(pair).length }]; }
    catch (error) { return [pair.start.id, { issue: localizeDiagnostic(t, (error as Error).message) }]; }
  }));
  const endOrder = new Map(scene.end?.map((layer, index) => [layer.id, index]));
  const reordered = new Set<string>();
  result.pairs.forEach((pair, index) => {
    const position = endOrder.get(pair.end.id)!;
    for (const previous of result.pairs.slice(0, index)) {
      if (endOrder.get(previous.end.id)! > position) {
        reordered.add(previous.start.id);
        reordered.add(pair.start.id);
      }
    }
  });
  const issues = [
    ...result.unmatched.map(layer => ({ id: layer.id, name: layer.name, issue: t('Choose a matching end layer or exclude this start layer.') })),
    ...result.missingInStart.map(layer => ({ id: 'end:' + layer.id, name: layer.name, issue: t('This layer appears only in the end state.') })),
    ...result.pairs.flatMap(({ start }) => {
      const issue = valid.get(start.id)?.issue ?? (reordered.has(start.id) ? t('The layer stacking order changed.') : undefined);
      return issue ? [{ id: start.id, name: start.name, issue }] : [];
    }),
  ];
  const unresolved = issues.some(issue => !excluded.has(issue.id));
  const changed = result.pairs.filter(pair => !excluded.has(pair.start.id) && (valid.get(pair.start.id)?.count ?? 0) > 0).length;

  function exclude(id: string, checked: boolean) {
    setExcluded(previous => {
      const next = new Set(previous);
      if (checked) next.add(id);
      else next.delete(id);
      return next;
    });
  }

  return <dialog ref={dialog} className="transition-dialog" onCancel={event => { event.preventDefault(); close(); }}>
    <header><div><h2><WandSparkles size={20}/> {t('Generate transition')}</h2>
      <p>{t('Match start and end layers to build a 300 ms transition.')}</p></div>
      <button className="icon-button" aria-label={t('Close transition dialog')} onClick={close}><X size={19}/></button>
    </header>
    <div className="transition-body">
      <div className="match-labels"><span>{t('START LAYER')}</span><span>{t('END LAYER')}</span></div>
      {scene.start.map(layer => {
        const selected = result.candidates.get(layer.id) ?? '';
        const available = scene.end?.filter(end => end.id === selected || ![...mapping.values()].includes(end.id)) ?? [];
        return <div className="match-row" key={layer.id}><span>{layer.name}</span>
          <select aria-label={t('Match {name}', { name: layer.name })} value={selected} onChange={event => {
            const next = new Map(mapping);
            next.set(layer.id, event.target.value || null);
            setMapping(next);
          }}><option value="">{t('Choose a layer')}</option>
            {available.map(end => <option key={end.id} value={end.id}>{end.name} · {end.id}</option>)}
          </select>
        </div>;
      })}
      {issues.map(issue => <label className="issue" key={issue.id}>
        <input type="checkbox" checked={excluded.has(issue.id)} onChange={event => exclude(issue.id, event.target.checked)}/>
        <span><strong>{t('Exclude {name}', { name: issue.name })}</strong><small>{issue.issue}</small></span>
      </label>)}
    </div>
    <footer><span>{changed
      ? t(changed === 1 ? '{count} animated layer' : '{count} animated layers', { count: changed })
      : t('No supported changes selected')}</span>
      <button className="button" onClick={close}>{t('Cancel')}</button>
      <button className="button primary" disabled={unresolved || !changed} onClick={() => apply(generateTransition(result.pairs, excluded))}>
        {t(replaces ? 'Replace branch' : 'Generate tracks')}
      </button>
    </footer>
  </dialog>;
}

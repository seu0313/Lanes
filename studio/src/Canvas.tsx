import { useLayoutEffect, useRef, useState, type CSSProperties } from 'react';
import { Focus, Minus, Plus } from 'lucide-react';
import { projectMotion, type MotionSample } from '../../react/src/core.js';
import { menuKey, type MenuEvent } from './ContextMenu';
import { useTranslate } from './LocaleProvider';
import { cssColor, type Layer, type Scene } from './scene';

interface Props {
  scene: Scene;
  layers: Layer[];
  sample: MotionSample;
  selected: string;
  select: (id: string) => void;
  move: ((id: string, x: number, y: number) => void) | undefined;
  layerMenu: (event: MenuEvent, layer: Layer) => void;
  canvasMenu: (event: MenuEvent, controls: CanvasMenuControls) => void;
}

export interface CanvasMenuControls {
  point?: { x: number; y: number };
  fit: () => void;
  actualSize: () => void;
}

export function Canvas({ scene, layers, sample, selected, select, move, layerMenu, canvasMenu }: Props) {
  const t = useTranslate();
  const viewport = useRef<HTMLDivElement>(null);
  const artboard = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState({ width: 800, height: 470 });
  const [zoom, setZoom] = useState<number | null>(null);
  const [dragged, setDragged] = useState<{ id: string; x: number; y: number }>();

  useLayoutEffect(() => {
    const element = viewport.current;
    if (!element) return;
    const observer = new ResizeObserver(([entry]) => setSize({ width: entry.contentRect.width, height: entry.contentRect.height }));
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  const fit = Math.min(1.25, Math.max(0.03, Math.min((size.width - 72) / scene.width, (size.height - 61) / scene.height)));
  const scale = zoom ?? fit;

  function openCanvasMenu(event: MenuEvent) {
    const box = artboard.current?.getBoundingClientRect();
    const point = box && 'clientX' in event && event.clientX >= box.left && event.clientX <= box.right
      && event.clientY >= box.top && event.clientY <= box.bottom
      ? { x: (event.clientX - box.left) / scale, y: (event.clientY - box.top) / scale } : undefined;
    canvasMenu(event, { ...(point && { point }), fit: () => setZoom(null), actualSize: () => setZoom(1) });
  }

  return <div className="canvas-viewport" ref={viewport} aria-label={t('Canvas')} tabIndex={0}
    onContextMenu={openCanvasMenu}
    onKeyDown={event => { if (event.target === event.currentTarget && menuKey(event)) openCanvasMenu(event); }}>
    <div className="canvas-scroll">
      <div className="artboard-space" style={{ width: scene.width * scale, height: scene.height * scale }}>
        <div className="artboard" ref={artboard} aria-label={t('Animation preview')} onClick={() => select('')} style={{
          width: scene.width, height: scene.height, transform: `scale(${scale})`, background: cssColor(scene.background),
        }}>
          {layers.map(layer => {
            const frame = Object.hasOwn(sample, layer.id) ? sample[layer.id] : {};
            const projection = projectMotion({ rotateZ: layer.rotation, ...frame }, layer.width, layer.height);
            const style: CSSProperties = {
              left: dragged?.id === layer.id ? dragged.x : layer.x,
              top: dragged?.id === layer.id ? dragged.y : layer.y,
              width: layer.width, height: layer.height,
              opacity: frame.opacity ?? layer.opacity,
              background: cssColor(frame.backgroundColor ?? layer.color),
              borderRadius: layer.radius, fontSize: layer.fontSize,
              color: layer.textColor && cssColor(layer.textColor),
              transform: `matrix3d(${projection.matrix.join(',')})`,
              visibility: projection.isVisible ? undefined : 'hidden',
            };
            return <div key={layer.id} className={`art-layer ${selected === layer.id ? 'selected' : ''}`}
              title={layer.name} data-motion-target={layer.id} style={style}
              onContextMenu={event => layerMenu(event, layer)}
              onClick={event => { event.stopPropagation(); select(layer.id); }}
              onPointerDown={event => {
                if (!move || event.button !== 0) return;
                const element = event.currentTarget;
                const x = event.clientX;
                const y = event.clientY;
                element.setPointerCapture(event.pointerId);
                select(layer.id);
                const position = (next: PointerEvent) => {
                  const dx = (next.clientX - x) / scale;
                  const dy = (next.clientY - y) / scale;
                  return { id: layer.id, x: Math.round(layer.x + dx), y: Math.round(layer.y + dy) };
                };
                const drag = (next: PointerEvent) => { if (next.pointerId === event.pointerId) setDragged(position(next)); };
                const cleanup = () => {
                  element.removeEventListener('pointermove', drag);
                  element.removeEventListener('pointerup', finish);
                  element.removeEventListener('lostpointercapture', cleanup);
                  setDragged(undefined);
                };
                const finish = (next: PointerEvent) => {
                  if (next.pointerId !== event.pointerId) return;
                  const value = position(next);
                  cleanup();
                  if (next.clientX !== x || next.clientY !== y) move(value.id, value.x, value.y);
                };
                element.addEventListener('pointermove', drag);
                element.addEventListener('pointerup', finish);
                element.addEventListener('lostpointercapture', cleanup);
              }}>
              {layer.kind === 'image' && <img src={layer.image} alt="" draggable={false} />}
              {layer.kind === 'text' && layer.text}
              {layer.decoration === 'boarding-pass' && <div className="ticket-art" aria-hidden="true">
                <div className="ticket-main"><span>✦ &nbsp; MOTION AIR</span><strong>{t('Kyoto')}</strong><small>{t('DESTINATION / JAPAN')}</small></div>
                <div className="ticket-stub"><span>{t('BOARDING PASS')}</span><div className="barcode" /><small>MO 024</small></div>
              </div>}
            </div>;
          })}
        </div>
      </div>
    </div>
    <div className="canvas-size">{scene.width} × {scene.height}</div>
    <div className="zoom-bar">
      <button className="icon-button" title={t('Zoom out')} aria-label={t('Zoom out')} onClick={() => setZoom(Math.max(0.05, scale / 1.2))}><Minus size={15}/></button>
      <span>{Math.round(scale * 100)}%</span>
      <button className="icon-button" title={t('Zoom in')} aria-label={t('Zoom in')} onClick={() => setZoom(Math.min(4, scale * 1.2))}><Plus size={15}/></button>
      <button className="icon-button" title={t('Fit canvas')} aria-label={t('Fit canvas')} onClick={() => setZoom(null)}><Focus size={15}/></button>
    </div>
  </div>;
}

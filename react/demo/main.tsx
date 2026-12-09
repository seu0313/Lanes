import { StrictMode, useCallback, useLayoutEffect, useMemo, useRef, useState, type RefObject } from 'react';
import { createRoot } from 'react-dom/client';
import arrival from '../../shared/arrival.lanes.json';
import { prefersReducedMotion } from '../src/dom.js';
import { compileMotion, useLanes, type CompiledMotion, type MotionControls, type MotionInterval } from '../src/index.js';
import './style.css';

function Arrival() {
  const [actionReady, setActionReady] = useState(false);
  const playback: MotionControls = useLanes(arrival, { onComplete: () => syncAction() });
  // The same branch useLanes selects, compiled once to draw the lanes.
  const compiled = useMemo(() => compileMotion(arrival, { reducedMotion: prefersReducedMotion() }), []);

  function syncAction() {
    setActionReady(!playback.isPlaying && playback.duration > 0 && playback.currentTime === playback.duration);
  }

  const replay = useCallback(() => {
    setActionReady(false);
    playback.restart();
  }, [playback]);

  useLayoutEffect(replay, [replay]);

  return (
    <main className="arrival">
      <section className="scene" aria-labelledby="arrival-title">
        <article className="ticket" ref={playback.target('card')} data-lane-target="card" aria-label="Arrival in Kyoto">
          <div className="ticket-face" aria-hidden="true">
            <div className="ticket-type">Arrival</div>
            <div className="ticket-destination">Kyoto</div>
            <div className="ticket-ribbon" />
          </div>
          <div className="ticket-stub" aria-hidden="true"><div className="ticket-barcode" /></div>
        </article>

        <div className="confirmation">
          <div className="badge" ref={playback.target('badge')} data-lane-target="badge" aria-hidden="true"><span /></div>
          <h1 id="arrival-title" ref={playback.target('title')} data-lane-target="title">Arrival confirmed</h1>
          <p ref={playback.target('detail')} data-lane-target="detail">Your Kyoto pass is ready.</p>
          <button className="replay" ref={playback.target('action')} data-lane-target="action" onClick={replay} disabled={!actionReady} type="button">Replay</button>
        </div>
      </section>

      <PlaybackPanel playback={playback} compiled={compiled} onChange={syncAction} onReplay={replay} />
    </main>
  );
}

function PlaybackPanel({ playback, compiled, onChange, onReplay }: {
  playback: MotionControls;
  compiled: CompiledMotion;
  onChange: () => void;
  onReplay: () => void;
}) {
  const slider = useRef<HTMLInputElement>(null);
  const time = useRef<HTMLSpanElement>(null);
  const pause = useRef<HTMLButtonElement>(null);
  const chart = useRef<HTMLDivElement>(null);
  const caption = useRef<HTMLParagraphElement>(null);

  useLayoutEffect(() => {
    let frame: number;
    function refresh() {
      const position = String(playback.currentTime);
      const duration = String(playback.duration);
      const value = `${playback.currentTime.toFixed(2)} / ${playback.duration.toFixed(2)} s`;
      const input = slider.current;
      const output = time.current;
      if (input) {
        if (input.max !== duration) input.max = duration;
        if (input.value !== position) input.value = position;
      }
      if (output && output.textContent !== value) output.textContent = value;
      if (pause.current) pause.current.disabled = !playback.isPlaying;
      if (chart.current && caption.current) drawPlayhead(chart.current, caption.current, compiled, playback.currentTime);
      frame = requestAnimationFrame(refresh);
    }
    refresh();
    return () => cancelAnimationFrame(frame);
  }, [playback, compiled]);

  function apply(command: () => void) {
    command();
    onChange();
  }

  return (
    <section className="playback-panel" aria-labelledby="lanes-heading">
      <header>
        <h2 id="lanes-heading">Lanes</h2>
        <p>Each row is a target. A bar is a step writing its properties. Scrub to see the same moment on every row.</p>
      </header>
      <LaneChart compiled={compiled} chart={chart} />
      <p ref={caption} className="lane-caption" aria-live="off" />
      <div className="playback-buttons">
        <button type="button" onClick={onReplay}>Replay</button>
        <button type="button" onClick={() => apply(playback.backward.play)}>Backward</button>
        <button type="button" ref={pause} onClick={() => apply(playback.pause)}>Pause</button>
        <button type="button" onClick={() => apply(playback.play)}>Forward</button>
      </div>
      <input ref={slider} type="range" min="0" max={playback.duration} step="any" defaultValue={playback.currentTime}
             aria-label="Timeline position in seconds"
             onChange={event => apply(() => playback.seek(event.currentTarget.valueAsNumber))} />
      <span ref={time} className="playback-time" aria-hidden="true" />
    </section>
  );
}

function LaneChart({ compiled, chart }: { compiled: CompiledMotion; chart: RefObject<HTMLDivElement | null> }) {
  const rows = useMemo(() => {
    const byTarget = new Map<string, MotionInterval[]>();
    for (const interval of compiled.intervals) {
      byTarget.set(interval.target, [...byTarget.get(interval.target) ?? [], interval]);
    }
    return [...byTarget];
  }, [compiled]);
  const percent = (time: number) => `${compiled.duration > 0 ? time / compiled.duration * 100 : 0}%`;

  return (
    <div ref={chart} className="lane-chart" style={{ gridTemplateRows: `repeat(${rows.length}, 1.1rem)` }} aria-hidden="true">
      {rows.map(([target, intervals], row) => (
        <div key={target} className="lane-row" style={{ gridRow: row + 1 }}>
          <span className="lane-label">{target}</span>
          <span className="lane-track">
            {intervals.map(interval => (
              <span key={interval.start} className="lane-bar" title={describe(interval)}
                    data-start={interval.start} data-end={interval.end}
                    style={{ left: percent(interval.start), width: percent(interval.end - interval.start) }} />
            ))}
          </span>
        </div>
      ))}
      <span className="lane-playhead" />
    </div>
  );
}

/** Moves the playhead and lists what each lane writes at this moment. Runs every frame without rendering. */
function drawPlayhead(chart: HTMLDivElement, caption: HTMLParagraphElement, compiled: CompiledMotion, time: number) {
  chart.style.setProperty('--playhead', compiled.duration > 0 ? String(time / compiled.duration) : '0');
  for (const bar of chart.querySelectorAll<HTMLElement>('.lane-bar')) {
    bar.classList.toggle('active', Number(bar.dataset.start) <= time && time < Number(bar.dataset.end));
  }
  const active = compiled.intervals.filter(interval => interval.start <= time && time < interval.end);
  const text = active.length > 0 ? active.map(describe).join(' · ')
    : time <= 0 ? 'Ready: no lane has started.'
    : time >= compiled.duration ? 'Finished: every lane holds its last value.'
    : 'Between steps: values hold until the next bar.';
  if (caption.textContent !== text) caption.textContent = text;
}

/** Shows uniform scale as one property, the way it is written in Lanes JSON. */
function describe(interval: MotionInterval): string {
  const axes: readonly string[] = ['scaleX', 'scaleY', 'scaleZ'];
  const uniform = axes.every(axis => interval.properties.includes(axis as MotionInterval['properties'][number]));
  const names = interval.properties.flatMap(name =>
    !uniform || !axes.includes(name) ? [name] : name === 'scaleX' ? ['scale'] : []);
  return `${interval.target}: ${names.join(', ')}`;
}

createRoot(document.getElementById('root')!).render(<StrictMode><Arrival /></StrictMode>);

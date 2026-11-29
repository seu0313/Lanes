import { StrictMode, useCallback, useLayoutEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import arrival from '../../shared/arrival.motion.json';
import { useMotion, type MotionControls } from '../src/index.js';
import './style.css';

function Arrival() {
  const [actionReady, setActionReady] = useState(false);
  const [showsPlayback, setShowsPlayback] = useState(false);
  const motion: MotionControls = useMotion(arrival, { onComplete: () => syncAction() });

  function syncAction() {
    setActionReady(!motion.isPlaying && motion.duration > 0 && motion.currentTime === motion.duration);
  }

  const replay = useCallback(() => {
    setActionReady(false);
    motion.restart();
  }, [motion]);

  useLayoutEffect(replay, [replay]);

  return (
    <main className="arrival">
      <div className="playback-toolbar">
        <button className="playback-toggle" aria-expanded={showsPlayback}
                onClick={() => setShowsPlayback(value => !value)} type="button">Playback</button>
        {showsPlayback && <PlaybackPanel motion={motion} onChange={syncAction} onReplay={replay} />}
      </div>

      <section className="scene" aria-labelledby="arrival-title">
        <article className="ticket" ref={motion.target('card')} data-motion-target="card" aria-label="Arrival in Kyoto">
          <div className="ticket-face" aria-hidden="true">
            <div className="ticket-type">Arrival</div>
            <div className="ticket-destination">Kyoto</div>
            <div className="ticket-ribbon" />
          </div>
          <div className="ticket-stub" aria-hidden="true"><div className="ticket-barcode" /></div>
        </article>

        <div className="confirmation">
          <div className="badge" ref={motion.target('badge')} data-motion-target="badge" aria-hidden="true"><span /></div>
          <h1 id="arrival-title" ref={motion.target('title')} data-motion-target="title">Arrival confirmed</h1>
          <p ref={motion.target('detail')} data-motion-target="detail">Your Kyoto pass is ready.</p>
          <button className="replay" ref={motion.target('action')} data-motion-target="action" onClick={replay} disabled={!actionReady} type="button">Replay</button>
        </div>
      </section>
    </main>
  );
}

function PlaybackPanel({ motion, onChange, onReplay }: {
  motion: MotionControls;
  onChange: () => void;
  onReplay: () => void;
}) {
  const slider = useRef<HTMLInputElement>(null);
  const time = useRef<HTMLSpanElement>(null);
  const pause = useRef<HTMLButtonElement>(null);

  useLayoutEffect(() => {
    let frame: number;
    function refresh() {
      const position = String(motion.currentTime);
      const duration = String(motion.duration);
      const value = `${motion.currentTime.toFixed(2)} / ${motion.duration.toFixed(2)} s`;
      const input = slider.current;
      const output = time.current;
      if (input) {
        if (input.max !== duration) input.max = duration;
        if (input.value !== position) input.value = position;
      }
      if (output && output.textContent !== value) output.textContent = value;
      if (pause.current) pause.current.disabled = !motion.isPlaying;
      frame = requestAnimationFrame(refresh);
    }
    refresh();
    return () => cancelAnimationFrame(frame);
  }, [motion]);

  function apply(command: () => void) {
    command();
    onChange();
  }

  return (
    <section className="playback-panel" aria-label="Playback controls">
      <div className="playback-buttons">
        <button type="button" onClick={onReplay}>Replay</button>
        <button type="button" onClick={() => apply(motion.backward.play)}>Backward</button>
        <button type="button" ref={pause} onClick={() => apply(motion.pause)}>Pause</button>
        <button type="button" onClick={() => apply(motion.play)}>Forward</button>
      </div>
      <input ref={slider} type="range" min="0" max={motion.duration} step="any" defaultValue={motion.currentTime}
             aria-label="Timeline position in seconds"
             onChange={event => apply(() => motion.seek(event.currentTarget.valueAsNumber))} />
      <span ref={time} className="playback-time" aria-hidden="true" />
    </section>
  );
}

createRoot(document.getElementById('root')!).render(<StrictMode><Arrival /></StrictMode>);

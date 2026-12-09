import { StrictMode, useCallback, useLayoutEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import arrival from '../../shared/arrival.lanes.json';
import { useLanes, type MotionControls } from '../src/index.js';
import './style.css';

function Arrival() {
  const [actionReady, setActionReady] = useState(false);
  const [showsPlayback, setShowsPlayback] = useState(false);
  const playback: MotionControls = useLanes(arrival, { onComplete: () => syncAction() });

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
      <div className="playback-toolbar">
        <button className="playback-toggle" aria-expanded={showsPlayback}
                onClick={() => setShowsPlayback(value => !value)} type="button">Playback</button>
        {showsPlayback && <PlaybackPanel playback={playback} onChange={syncAction} onReplay={replay} />}
      </div>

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
    </main>
  );
}

function PlaybackPanel({ playback, onChange, onReplay }: {
  playback: MotionControls;
  onChange: () => void;
  onReplay: () => void;
}) {
  const slider = useRef<HTMLInputElement>(null);
  const time = useRef<HTMLSpanElement>(null);
  const pause = useRef<HTMLButtonElement>(null);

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
      frame = requestAnimationFrame(refresh);
    }
    refresh();
    return () => cancelAnimationFrame(frame);
  }, [playback]);

  function apply(command: () => void) {
    command();
    onChange();
  }

  return (
    <section className="playback-panel" aria-label="Playback controls">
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

createRoot(document.getElementById('root')!).render(<StrictMode><Arrival /></StrictMode>);

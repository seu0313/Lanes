import { StrictMode, useCallback, useLayoutEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import arrival from '../../shared/arrival.motion.json';
import { useMotion } from '../src/index.js';
import './style.css';

function Arrival() {
  const [playing, setPlaying] = useState(true);
  const motion = useMotion(arrival, { onComplete: () => setPlaying(false) });

  const replay = useCallback(() => {
    setPlaying(true);
    motion.play();
  }, [motion]);

  useLayoutEffect(replay, [replay]);

  return (
    <main className="arrival">
      <button className="toolbar-replay" onClick={replay} type="button">Replay animation</button>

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
          <button className="replay" ref={motion.target('action')} data-motion-target="action" onClick={replay} disabled={playing} type="button">Replay</button>
        </div>
      </section>
    </main>
  );
}

createRoot(document.getElementById('root')!).render(<StrictMode><Arrival /></StrictMode>);

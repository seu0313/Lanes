import { useCallback, useLayoutEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import arrival from '../../shared/arrival.motion.json';
import { useMotionPlayer, useMotionTarget } from '../src/index.js';
import './style.css';

function Arrival() {
  const player = useMotionPlayer();
  const [playing, setPlaying] = useState(true);
  const card = useMotionTarget<HTMLElement>(player, 'card');
  const badge = useMotionTarget<HTMLDivElement>(player, 'badge');
  const title = useMotionTarget<HTMLHeadingElement>(player, 'title');
  const detail = useMotionTarget<HTMLParagraphElement>(player, 'detail');
  const action = useMotionTarget<HTMLButtonElement>(player, 'action');

  const replay = useCallback(() => {
    player.cancel();
    setPlaying(true);
    player.play(arrival, { onComplete: () => setPlaying(false) });
  }, [player]);

  useLayoutEffect(replay, [replay]);

  return (
    <main className="arrival">
      <button className="toolbar-replay" onClick={replay} type="button">Replay animation</button>

      <section className="scene" aria-labelledby="arrival-title">
        <article className="ticket" ref={card} data-motion-target="card" aria-label="Arrival in Kyoto">
          <div className="ticket-face" aria-hidden="true">
            <div className="ticket-type">Arrival</div>
            <div className="ticket-destination">Kyoto</div>
            <div className="ticket-ribbon" />
          </div>
          <div className="ticket-stub" aria-hidden="true"><div className="ticket-barcode" /></div>
        </article>

        <div className="confirmation">
          <div className="badge" ref={badge} data-motion-target="badge" aria-hidden="true"><span /></div>
          <h1 id="arrival-title" ref={title} data-motion-target="title">Arrival confirmed</h1>
          <p ref={detail} data-motion-target="detail">Your Kyoto pass is ready.</p>
          <button className="replay" ref={action} data-motion-target="action" onClick={replay} disabled={playing} type="button">Replay</button>
        </div>
      </section>
    </main>
  );
}

createRoot(document.getElementById('root')!).render(<Arrival />);

import { useEffect, useState } from 'react';
import { useGame } from '../context/GameContext';
import type { CategoryMeta } from '../types';
import { Wordmark, IconArrow, CourtArc, CATEGORY_ICONS } from './Icons';
import InfoSheet from './InfoSheet';
import SoundToggle from './SoundToggle';
import { sfx } from '../sound';

// The launch whistle plays once per app session, not on every return to Home.
let playedLoadSound = false;

export default function Home() {
  const { state, dispatch, loadCategories, savedGame, resumeGame, storageWarning } = useGame();
  const [info, setInfo] = useState<'rules' | 'privacy' | 'category' | null>(null);
  const [category, setCategory] = useState<CategoryMeta>();

  // The bundled bank makes the board playable immediately; this refreshes it
  // from the online bank in the background.
  useEffect(() => {
    void loadCategories();
  }, [loadCategories]);

  useEffect(() => {
    if (state.categories.length > 0 && !playedLoadSound) {
      playedLoadSound = true;
      sfx.load();
    }
  }, [state.categories.length]);

  const totalQ = state.categories.reduce((s, c) => s + c.questionCount, 0);
  const savedFinished = savedGame?.state.phase === 'game-over';
  const startGame = () => dispatch({ type: 'START_SETUP' });

  return (
    <div className="ht-app">
      <div className="ht-paper-grain" />
      <div className={`ht-shell ${savedGame ? 'has-saved' : ''}`}>
        {/* Top bar */}
        <div className="ht-topbar">
          <Wordmark />
          <div className="ht-topbar-right">
            <button className="ht-text-button" onClick={() => setInfo('rules')}>How to play</button>
            <SoundToggle />
          </div>
        </div>

        {/* Hero section */}
        <div className="home-hero">
          <CourtArc style={{
            position: 'absolute', top: -120, right: -140, width: 360, height: 360, opacity: 1
          }} opacity={0.09} />

          <div className="home-tagline">
            <span className="ht-mono">Season 26 · Vol. 01</span>
            <span style={{ flex: 1, height: 1, background: 'rgba(17,17,17,0.18)' }} />
          </div>

          <h1 className="ht-display home-title">
            Drop<br />
            <em>Dimes.</em>
          </h1>

          <p className="home-sub">
            Two teams. Five categories. One scoreboard. Pick your slots and prove you watch every game.
          </p>

          {savedGame ? (
            <section className="resume-card" aria-label="Saved match">
              <div className="resume-top">
                <span className="ht-label">{savedFinished ? 'Your last game' : 'Still on the clock'}</span>
                <span className="ht-mono">
                  {Object.keys(savedGame.state.answeredSlots).length}/{savedGame.state.totalSlots} played
                </span>
              </div>
              <p className="resume-score">
                <span>{savedGame.state.teams[0].name}</span>
                <strong>{savedGame.state.teams[0].score} : {savedGame.state.teams[1].score}</strong>
                <span>{savedGame.state.teams[1].name}</span>
              </p>
              <div className="resume-actions">
                <button className="ht-btn-primary is-orange" onClick={resumeGame}>
                  <span>{savedFinished ? 'Results' : 'Resume'}</span>
                  <span className="arrow"><IconArrow color="#fff" /></span>
                </button>
                <button className="ht-btn-ghost" onClick={startGame} disabled={state.categories.length === 0}>
                  New Game
                </button>
              </div>
            </section>
          ) : (
            <button
              className="ht-btn-primary is-orange"
              onClick={startGame}
              disabled={state.categories.length === 0}
            >
              <span>Start Game</span>
              <span className="arrow"><IconArrow color="#fff" /></span>
            </button>
          )}
          {storageWarning && <p className="ht-notice" role="status">{storageWarning}</p>}
        </div>

        {/* Stats row */}
        <div className="home-stats-wrap">
          <div className="home-stats">
            <div className="home-stat">
              <div className="home-stat-num">{totalQ || '—'}</div>
              <div className="home-stat-lbl">Questions</div>
            </div>
            <div className="home-stat">
              <div className="home-stat-num">{state.categories.length || '—'}</div>
              <div className="home-stat-lbl">Categories</div>
            </div>
            <div className="home-stat">
              <div className="home-stat-num">2×</div>
              <div className="home-stat-lbl">Power-ups</div>
            </div>
          </div>
        </div>

        {/* Categories list — each row opens a preview */}
        <div className="home-cats-title">
          <div className="ht-label">The Categories</div>
          <div className="ht-mono">Tap to preview</div>
        </div>
        <div className="home-cats">
          {state.categories.map((cat, i) => {
            const CatIcon = CATEGORY_ICONS[cat.id];
            return (
              <button
                key={cat.id}
                className="home-cat-row"
                style={{ '--cat-color': cat.color } as React.CSSProperties}
                onClick={() => { setCategory(cat); setInfo('category'); }}
                aria-label={`Preview ${cat.label}`}
              >
                <span className="home-cat-num">{String(i + 1).padStart(2, '0')}</span>
                <span className="home-cat-name">
                  <span className="home-cat-stripe" />
                  {CatIcon && <CatIcon size={16} />}
                  <span className="home-cat-label">{cat.label}</span>
                </span>
                <span className="home-cat-count">{cat.questionCount} Q</span>
              </button>
            );
          })}
        </div>

        {/* Footer */}
        <div className="ht-footer">
          <button className="ht-privacy-link" onClick={() => setInfo('privacy')}>
            Privacy
          </button>
        </div>
      </div>
      {info && <InfoSheet view={info} category={category} onClose={() => setInfo(null)} />}
    </div>
  );
}

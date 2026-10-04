import { useState } from 'react';
import { useGame } from '../context/GameContext';
import Scoreboard from './Scoreboard';
import InfoSheet from './InfoSheet';
import Modal from './Modal';
import { Wordmark, IconBolt, IconTarget, IconCheck, IconCross, CATEGORY_ICONS } from './Icons';
import SoundToggle from './SoundToggle';

export default function GameBoard() {
  const { state, selectSlot, dispatch, loading, error, clearError, storageWarning } = useGame();
  const [paused, setPaused] = useState(false);
  const [rules, setRules] = useState(false);

  const handleSlotClick = (slotKey: string) => {
    if (state.answeredSlots[slotKey] || loading) return;
    selectSlot(slotKey);
  };

  const currentTeam = state.teams[state.currentTeamIndex];
  const currentPU = state.powerUps[state.currentTeamIndex];
  const answeredCount = Object.keys(state.answeredSlots).length;

  return (
    <div className="ht-app">
      <div className="ht-paper-grain" />
      <div className="ht-shell board-shell">
        {/* Top bar */}
        <div className="ht-topbar" style={{ paddingBottom: 8 }}>
          <button className="ht-back-btn" onClick={() => setPaused(true)}>Pause</button>
          <div className="ht-mono">Q {Math.min(answeredCount + 1, state.totalSlots)} / {state.totalSlots}</div>
          <div className="ht-topbar-right">
            <Wordmark />
            <SoundToggle />
          </div>
        </div>

        {/* Score & turn indicator */}
        <div className="board-top">
          <Scoreboard />

          <div
            className="turn-bar"
            style={{ '--team-color': currentTeam.color } as React.CSSProperties}
          >
            <div className="left">
              <span className="turn-dot" style={{ background: currentTeam.color }} />
              <span>{currentTeam.name} · On the Ball</span>
            </div>
            <div className="turn-pus">
              {!currentPU.usedDouble && (
                <span className="pu-pill"><IconBolt size={9} /> 2×</span>
              )}
              {!currentPU.usedFiftyFifty && (
                <span className="pu-pill"><IconTarget size={9} /> 50·50</span>
              )}
            </div>
          </div>
        </div>

        {error && (
          <div className="ht-error-banner" role="alert">
            <span>{error}</span>
            <button className="ht-error-dismiss" onClick={clearError} aria-label="Dismiss error">✕</button>
          </div>
        )}

        {/* Jeopardy-style board */}
        <div className="board-body">
          {loading && (
            <div className="loading-indicator" role="status">
              <span>Loading question...</span>
            </div>
          )}
          {/* One row per category: its name, then its point tiles side by side.
              Rows share the height under the scoreboard, so the board never scrolls. */}
          <div className="board-rows">
            {state.categories.map((cat, i) => {
              const CatIcon = CATEGORY_ICONS[cat.id];
              const complete = cat.slots.every((slot) => state.answeredSlots[slot.key]);
              return (
                <section
                  key={cat.id}
                  className={`board-row ${complete ? 'is-complete' : ''}`}
                  style={{ '--cat-color': cat.color, '--row': i } as React.CSSProperties}
                  aria-label={cat.label}
                >
                  <div className="row-head">
                    <span className="row-icon">{CatIcon && <CatIcon size={16} />}</span>
                    <h3 className="row-label">{cat.label}</h3>
                    <span className="row-num">{String(i + 1).padStart(2, '0')}</span>
                  </div>
                  <div className="row-slots" style={{ '--slots': cat.slots.length } as React.CSSProperties}>
                    {cat.slots.map((slot) => {
                      const answered = state.answeredSlots[slot.key];
                      if (answered) {
                        const teamColor = state.teams[answered.answeredByTeam].color;
                        return (
                          <button
                            key={slot.key}
                            className={`slot answered ${answered.correct ? 'correct' : 'wrong'}`}
                            style={{ borderColor: teamColor }}
                            disabled
                            aria-label={`${cat.label}, ${slot.points}: ${state.teams[answered.answeredByTeam].name}, ${answered.correct ? 'correct' : 'wrong'}`}
                          >
                            {answered.correct
                              ? <IconCheck size={20} color="#fff" />
                              : <IconCross size={20} color="#F2EEE5" />
                            }
                            <span className="stamp">
                              T{answered.answeredByTeam + 1}·{slot.points}
                            </span>
                          </button>
                        );
                      }
                      return (
                        <button
                          key={slot.key}
                          className="slot"
                          onClick={() => handleSlotClick(slot.key)}
                          disabled={loading}
                          aria-label={`${cat.label}, ${slot.points} ${slot.points === 1 ? 'point' : 'points'}`}
                        >
                          <span className="slot-points">{slot.points}</span>
                          <span className="slot-unit">{slot.points === 1 ? 'Point' : 'Points'}</span>
                        </button>
                      );
                    })}
                  </div>
                </section>
              );
            })}
          </div>
        </div>
      </div>

      {paused && (
        <Modal title="Time out." onClose={() => setPaused(false)}>
          <div className="info-copy">
            <p>
              {storageWarning
                ? 'Your match is paused. Keep playing to finish this game.'
                : 'Your match is saved on this device. Come back whenever you’re ready.'}
            </p>
          </div>
          <div className="pause-actions">
            <button className="ht-btn-primary is-orange" onClick={() => setPaused(false)}>
              <span>Keep Playing</span>
            </button>
            <button className="ht-btn-ghost" onClick={() => { setPaused(false); setRules(true); }}>
              How to Play
            </button>
            <button className="ht-text-button" onClick={() => dispatch({ type: 'GO_HOME' })}>
              Save &amp; Exit
            </button>
          </div>
        </Modal>
      )}
      {rules && <InfoSheet view="rules" onClose={() => setRules(false)} />}
    </div>
  );
}

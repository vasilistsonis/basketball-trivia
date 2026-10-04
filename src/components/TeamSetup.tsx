import React, { useState } from 'react';
import { useGame } from '../context/GameContext';
import { Team } from '../types';
import { Wordmark, IconArrow } from './Icons';

const COLORS = ['#E85D1E', '#10523A', '#3B4D8A', '#B5311A', '#6B4E2E'];
const COLOR_NAMES: Record<string, string> = {
  '#E85D1E': 'Orange',
  '#10523A': 'Court Green',
  '#3B4D8A': 'Navy Blue',
  '#B5311A': 'Crimson',
  '#6B4E2E': 'Leather Brown',
};

export default function TeamSetup() {
  const { state, dispatch, savedGame } = useGame();

  const [team1, setTeam1Raw] = useState<Team>({ ...state.teams[0] });
  const [team2, setTeam2Raw] = useState<Team>({ ...state.teams[1] });
  const [error, setError] = useState('');
  const setTeam1 = (t: Team) => { setError(''); setTeam1Raw(t); };
  const setTeam2 = (t: Team) => { setError(''); setTeam2Raw(t); };

  const totalSlots = state.categories.reduce((sum, cat) => sum + cat.slots.length, 0);

  const handleStart = (e: React.FormEvent) => {
    e.preventDefault();
    const name1 = team1.name.trim() || 'Team 1';
    const name2 = team2.name.trim() || 'Team 2';
    if (name1.toLocaleLowerCase() === name2.toLocaleLowerCase()) {
      setError('Give each team a different name so you can follow the score.');
      return;
    }
    (document.activeElement as HTMLElement | null)?.blur();
    dispatch({
      type: 'SET_TEAMS',
      teams: [
        { ...team1, name: name1, score: 0 },
        { ...team2, name: name2, score: 0 },
      ],
    });
    dispatch({ type: 'START_GAME', totalSlots });
  };

  const handleBack = () => {
    dispatch({ type: 'GO_HOME' });
  };

  return (
    <div className="ht-app">
      <div className="ht-paper-grain" />
      <div className="ht-shell">
        {/* Top bar */}
        <div className="ht-topbar">
          <button className="ht-back-btn" onClick={handleBack}>← Back</button>
          <Wordmark />
          <span style={{ width: 32 }} />
        </div>

        {/* Header */}
        <div className="setup-head">
          <h1 className="ht-display setup-h1">
            <small>Step 01 / 02 — Roster</small>
            Pick<br />your sides.
          </h1>
        </div>

        {/* Team 1 card */}
        <div className="team-card" style={{ '--team-color': team1.color } as React.CSSProperties}>
          <div className="team-card-head">
            <div>
              <div className="team-num">Team 01</div>
              <div className="ht-mono" style={{ marginTop: 4 }}>Captain · Pick a name</div>
            </div>
            <div className="team-jersey">1</div>
          </div>
          <input
            className="team-input"
            value={team1.name}
            aria-label="Team 1 name"
            onChange={(e) => setTeam1({ ...team1, name: e.target.value })}
            onKeyDown={(e) => e.key === 'Enter' && e.currentTarget.blur()}
            placeholder="TEAM NAME"
            maxLength={16}
            enterKeyHint="done"
            autoCapitalize="characters"
            autoCorrect="off"
          />
          <div className="team-colors">
            {COLORS.map((c) => (
              <button
                type="button"
                key={`t1-${c}`}
                className={`team-swatch ${team1.color === c ? 'is-selected' : ''}`}
                style={{ background: c }}
                aria-label={`Team 1 colour: ${COLOR_NAMES[c]}`}
                aria-pressed={team1.color === c}
                onClick={() => setTeam1({ ...team1, color: c })}
              />
            ))}
          </div>
        </div>

        {/* Team 2 card */}
        <div className="team-card" style={{ '--team-color': team2.color } as React.CSSProperties}>
          <div className="team-card-head">
            <div>
              <div className="team-num">Team 02</div>
              <div className="ht-mono" style={{ marginTop: 4 }}>Captain · Pick a name</div>
            </div>
            <div className="team-jersey">2</div>
          </div>
          <input
            className="team-input"
            value={team2.name}
            aria-label="Team 2 name"
            onChange={(e) => setTeam2({ ...team2, name: e.target.value })}
            onKeyDown={(e) => e.key === 'Enter' && e.currentTarget.blur()}
            placeholder="TEAM NAME"
            maxLength={16}
            enterKeyHint="done"
            autoCapitalize="characters"
            autoCorrect="off"
          />
          <div className="team-colors">
            {COLORS.map((c) => (
              <button
                type="button"
                key={`t2-${c}`}
                className={`team-swatch ${team2.color === c ? 'is-selected' : ''}`}
                style={{ background: c }}
                aria-label={`Team 2 colour: ${COLOR_NAMES[c]}`}
                aria-pressed={team2.color === c}
                onClick={() => setTeam2({ ...team2, color: c })}
              />
            ))}
          </div>
        </div>

        {/* Start button */}
        <div className="setup-cta">
          <form onSubmit={handleStart}>
            {error && <p className="ht-notice is-error" role="alert">{error}</p>}
            {!error && savedGame && (
              <p className="ht-notice">Tip off starts a fresh game and replaces your saved match.</p>
            )}
            <button type="submit" className="ht-btn-primary" disabled={totalSlots === 0}>
              <span>Tip Off · {totalSlots} Questions</span>
              <span className="arrow"><IconArrow color="currentColor" /></span>
            </button>
          </form>
        </div>
      </div>
    </div>
  );
}

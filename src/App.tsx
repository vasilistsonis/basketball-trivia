import { useEffect } from 'react';
import { App as NativeApp } from '@capacitor/app';
import { Capacitor } from '@capacitor/core';
import { useGame } from './context/GameContext';
import Home from './components/Home';
import TeamSetup from './components/TeamSetup';
import GameBoard from './components/GameBoard';
import QuestionCard from './components/QuestionCard';
import GameOver from './components/GameOver';
import { setStatusBar } from './native';

export default function App() {
  const { state } = useGame();

  // The results screen is dark; flip the status-bar text to light there.
  // iOS can reset the style while backgrounded (or after the share sheet),
  // so reapply it whenever the app becomes active again.
  useEffect(() => {
    const dark = state.phase === 'game-over';
    setStatusBar(dark);
    if (!Capacitor.isNativePlatform()) return;
    const listener = NativeApp.addListener('appStateChange', ({ isActive }) => {
      if (isActive) setStatusBar(dark);
    });
    return () => {
      void listener.then((handle) => handle.remove()).catch(() => {});
    };
  }, [state.phase]);

  switch (state.phase) {
    case 'team-setup':
      return <TeamSetup />;
    case 'playing':
    case 'question':
      // Same tree shape in both phases, so the board stays mounted — and keeps
      // its scores and entrance state — while the question sheet comes and goes.
      return (
        <>
          <GameBoard />
          {state.phase === 'question' && <QuestionCard key={state.currentQuestion?.id} />}
        </>
      );
    case 'game-over':
      return <GameOver />;
    default:
      return <Home />;
  }
}

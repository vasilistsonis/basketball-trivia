// ── Native touches (iOS) ──
// Thin wrappers around Capacitor plugins. Everything here is a no-op (or a web
// fallback) in a plain browser, so the web build and headless checks run
// without them.

import { Capacitor } from '@capacitor/core';
import { StatusBar, Style } from '@capacitor/status-bar';
import { Haptics, ImpactStyle, NotificationType } from '@capacitor/haptics';
import { Share } from '@capacitor/share';

const native = Capacitor.isNativePlatform();

/**
 * Light status-bar text over dark surfaces (the results screen, or any open
 * sheet's dimmed backdrop), dark text over paper elsewhere.
 */
export function setStatusBar(darkBackground: boolean) {
  if (!native) return;
  const dark = darkBackground || !!document.querySelector('.modal-portal');
  // Capacitor names the style after the background it sits on: Dark = light text.
  StatusBar.setStyle({ style: dark ? Style.Dark : Style.Light }).catch(() => {});
}

// Reserved for the moments that matter — picking an answer, the verdict,
// the final buzzer — so they stay meaningful.
export const haptic = {
  select: () => {
    if (native) Haptics.selectionChanged().catch(() => {});
  },
  correct: () => {
    if (native) Haptics.notification({ type: NotificationType.Success }).catch(() => {});
  },
  wrong: () => {
    if (native) Haptics.notification({ type: NotificationType.Warning }).catch(() => {});
  },
  final: () => {
    if (native) Haptics.impact({ style: ImpactStyle.Heavy }).catch(() => {});
  },
};

/** Native share sheet on iOS; Web Share or the clipboard elsewhere. */
export async function shareResult(text: string): Promise<'shared' | 'copied' | 'cancelled'> {
  try {
    if (native) {
      await Share.share({ title: 'Hoops Trivia · Final score', text, dialogTitle: 'Share the final score' });
      return 'shared';
    }
    if (navigator.share) {
      await navigator.share({ title: 'Hoops Trivia · Final score', text });
      return 'shared';
    }
    await navigator.clipboard.writeText(text);
    return 'copied';
  } catch (error) {
    if (error instanceof Error && /cancel|abort|dismiss/i.test(error.message + error.name)) return 'cancelled';
    throw error;
  }
}

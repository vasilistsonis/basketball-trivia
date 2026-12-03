/// The game board (GameBoard.tsx): the scoreboard, whose turn it is, and
/// one row of point tiles per category. While a question is open the
/// question sheet slides up over it.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import '../game/game_controller.dart';
import '../game/game_scope.dart';
import '../game/models.dart';
import '../game/reducer.dart';
import '../ui/ui.dart';
import '../ui/widgets/sound_toggle.dart';
import 'info_sheet.dart';
import 'question_sheet.dart';
import 'scoreboard.dart';

/// The board, for both the `playing` and `question` phases.
///
/// The tree has the same shape in both phases, so the board stays mounted
/// (and keeps its scores and entrance state) while the question sheet,
/// keyed by its question, comes and goes above it.
class BoardScreen extends StatefulWidget {
  const BoardScreen({super.key});

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

enum _PauseChoice { keepPlaying, rules, saveAndExit }

class _BoardScreenState extends State<BoardScreen> {
  void _select(String slotKey) {
    final controller = GameScope.read(context);
    if (controller.loading ||
        controller.state.answeredSlots.containsKey(slotKey)) {
      return;
    }
    unawaited(controller.selectSlot(slotKey));
  }

  Future<void> _pause() async {
    final controller = GameScope.read(context);
    final choice = await showHoopsSheet<_PauseChoice>(
      context,
      title: 'Time out.',
      builder: (context) => _PauseSheet(controller: controller),
    );
    if (!mounted) return;
    // The sheet is popped before the match moves on, so it never lingers
    // over the next screen.
    switch (choice) {
      case _PauseChoice.rules:
        unawaited(showInfoSheet(context, InfoView.rules));
      case _PauseChoice.saveAndExit:
        controller.dispatch(const GoHome());
      case _PauseChoice.keepPlaying || null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = GameScope.of(context);
    final state = controller.state;
    final team = state.currentTeamIndex;
    final question = state.phase == GamePhase.question
        ? state.currentQuestion
        : null;
    final number = math.min(state.answeredSlots.length + 1, state.totalSlots);
    return Stack(
      fit: StackFit.expand,
      children: [
        ScreenShell(
          children: [
            TopBar(
              leading: BackTextButton(
                label: 'Pause',
                arrow: false,
                onPressed: _pause,
              ),
              middle: MonoText('Q $number / ${state.totalSlots}'),
              trailing: const [Wordmark(), SoundToggle()],
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                HoopsLayout.dvh(context, 1.4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Scoreboard(teams: state.teams),
                  const SizedBox(height: 10),
                  _TurnBar(
                    team: state.teams[team],
                    powerUps: state.powerUps[team],
                  ),
                ],
              ),
            ),
            if (controller.error case final error?)
              ErrorBanner(message: error, onDismiss: controller.clearError),
            Expanded(
              child: _Board(
                state: state,
                loading: controller.loading,
                onSelect: _select,
              ),
            ),
          ],
        ),
        if (question != null)
          QuestionSheet(key: ValueKey(question.id), question: question),
      ],
    );
  }
}

/// `.turn-bar`: whose turn it is, with the team's pulsing dot, and the
/// power-ups they still hold.
class _TurnBar extends StatelessWidget {
  const _TurnBar({required this.team, required this.powerUps});

  final Team team;
  final PowerUps powerUps;

  static const BorderSide _rule = BorderSide(
    color: HoopsColors.ink,
    width: 1.5,
  );

  @override
  Widget build(BuildContext context) {
    final pills = [
      if (!powerUps.usedDouble)
        const _PowerUpPill(icon: HoopsIcon.bolt, label: '2×'),
      if (!powerUps.usedFiftyFifty)
        const _PowerUpPill(icon: HoopsIcon.target, label: '50·50'),
    ];
    return Entrance(
      keyframes: Keyframes.fadeSlideDown,
      duration: const Duration(milliseconds: 350),
      delay: const Duration(milliseconds: 50),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: const BoxDecoration(
          color: HoopsColors.paper2,
          border: Border(left: _rule, right: _rule, bottom: _rule),
        ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                spacing: 8,
                children: [
                  _TurnDot(color: hexColor(team.color)),
                  Flexible(
                    child: MonoText(
                      '${team.name} · On the Ball',
                      tracking: 0.14,
                      color: HoopsColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            // Only when the team has a power-up left: a spaced Row with no
            // children measures -4 pt wide, which breaks the shell's
            // intrinsic layout.
            if (pills.isNotEmpty)
              Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: pills),
          ],
        ),
      ),
    );
  }
}

/// `.turn-dot`: the team colour, pulsing, in a faint orange ring. The colour
/// crossfades as the turn passes.
class _TurnDot extends StatelessWidget {
  const _TurnDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => _Pulse(
    period: const Duration(milliseconds: 1500),
    curve: HoopsMotion.ease,
    child: AnimatedContainer(
      duration: HoopsMotion.state,
      curve: HoopsMotion.ease,
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Color.fromRGBO(232, 93, 30, 0.18), spreadRadius: 3),
        ],
      ),
    ),
  );
}

/// `.pu-pill`: a power-up the team on the ball can still use.
class _PowerUpPill extends StatelessWidget {
  const _PowerUpPill({required this.icon, required this.label});

  final HoopsIcon icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: HoopsColors.white,
      border: Border.all(color: HoopsColors.ink),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        HoopsIconView(icon, size: 9, color: HoopsColors.ink),
        MonoText(label, size: 9, tracking: 0.1, color: HoopsColors.ink),
      ],
    ),
  );
}

/// The CSS `pulse` keyframes: opacity dips to half and back, forever.
/// Reduce Motion holds it still.
class _Pulse extends StatefulWidget {
  const _Pulse({
    required this.period,
    required this.curve,
    required this.child,
  });

  final Duration period;
  final Curve curve;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: widget.period,
  );
  late final Animation<double> _opacity = _clock.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.5,
        ).chain(CurveTween(curve: widget.curve)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.5,
          end: 1.0,
        ).chain(CurveTween(curve: widget.curve)),
        weight: 1,
      ),
    ]),
  );
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = HoopsMotion.reduced(context);
    if (_reduced) {
      _clock.value = 0;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _reduced
      ? widget.child
      : FadeTransition(opacity: _opacity, child: widget.child);
}

/// `.board-body`: the rows, and the loading veil over them.
class _Board extends StatelessWidget {
  const _Board({
    required this.state,
    required this.loading,
    required this.onSelect,
  });

  final GameState state;
  final bool loading;
  final ValueChanged<String> onSelect;

  /// Rows share the height under the scoreboard, so the board never
  /// scrolls, but stop growing at five 124 pt rows and their gaps, so tiles
  /// never stretch past a comfortable size.
  static const double _maxHeight = 5 * 124 + 4 * 12;

  @override
  Widget build(BuildContext context) {
    final inset = HoopsLayout.isNarrow(context) ? 12.0 : 14.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _maxHeight),
            child: Padding(
              padding: EdgeInsets.fromLTRB(inset, 4, inset, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: HoopsLayout.clampDvh(context, 6, 1.2, 12),
                children: [
                  for (final (index, category) in state.categories.indexed)
                    Expanded(
                      child: _CategoryRow(
                        category: category,
                        index: index,
                        state: state,
                        loading: loading,
                        onSelect: onSelect,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (loading)
          Positioned(
            left: inset,
            top: 4,
            right: inset,
            bottom: 0,
            child: const _LoadingIndicator(),
          ),
      ],
    );
  }
}

/// `.board-row`: the category's icon, name and number, then its point tiles
/// side by side. A row whose tiles are all played dims its name.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.index,
    required this.state,
    required this.loading,
    required this.onSelect,
  });

  final GameCategory category;
  final int index;
  final GameState state;
  final bool loading;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final answered = state.answeredSlots;
    final complete = category.slots.every(
      (slot) => answered.containsKey(slot.key),
    );
    final labelSize = HoopsLayout.clampDvh(context, 15, 2.2, 19);
    return Entrance(
      duration: const Duration(milliseconds: 300),
      delay: HoopsMotion.stagger(
        index,
        start: const Duration(milliseconds: 100),
        step: const Duration(milliseconds: 40),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 5,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: AnimatedOpacity(
                  opacity: complete ? 0.4 : 1,
                  duration: HoopsMotion.state,
                  curve: HoopsMotion.ease,
                  child: Row(
                    spacing: 8,
                    children: [
                      HoopsIconView(
                        categoryIconFor(category.id.id),
                        size: 16,
                        color: hexColor(category.color),
                      ),
                      Flexible(
                        child: DisplayText(
                          category.label,
                          size: labelSize,
                          tracking: 0.01,
                          height: 1,
                          maxLines: 1,
                          header: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              MonoText((index + 1).toString().padLeft(2, '0')),
            ],
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                for (final slot in category.slots)
                  Expanded(
                    child: switch (answered[slot.key]) {
                      final result? => _AnsweredTile(
                        label: category.label,
                        points: slot.points,
                        result: result,
                        team: state.teams[result.answeredByTeam],
                      ),
                      null => _OpenTile(
                        label: category.label,
                        points: slot.points,
                        onPressed: loading ? null : () => onSelect(slot.key),
                      ),
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.slot`: a tile's frame, never shorter than 40 pt.
class _TileFrame extends StatelessWidget {
  const _TileFrame({
    required this.fill,
    required this.border,
    required this.child,
  });

  final Color fill;
  final Color border;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 40),
    decoration: BoxDecoration(
      color: fill,
      border: Border.all(color: border, width: 1.5),
    ),
    child: child,
  );
}

/// An open tile: its points, which open a question. It shrinks while
/// pressed, and stops responding while a question is loading.
class _OpenTile extends StatelessWidget {
  const _OpenTile({
    required this.label,
    required this.points,
    required this.onPressed,
  });

  final String label;
  final int points;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final size = HoopsLayout.clampDvh(context, 24, 4.4, 40);
    final one = points == 1;
    return PressScale(
      onPressed: onPressed,
      scale: 0.96,
      semanticLabel: '$label, $points ${one ? 'point' : 'points'}',
      child: _TileFrame(
        fill: HoopsColors.white,
        border: HoopsColors.ink,
        child: Center(
          // Scales down rather than overflowing a narrow tile at large
          // text sizes.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 7,
              children: [
                Text(
                  '$points',
                  // Buttons reset letter-spacing to normal.
                  style: HoopsType.display(
                    size,
                    tracking: 0,
                    height: 1,
                    color: HoopsColors.ink,
                    tabular: true,
                  ),
                ),
                MonoText(one ? 'Point' : 'Points', tracking: 0.14, height: 1),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A played tile: a check on court green or a cross on ink, framed in the
/// answering team's colour and stamped with team and points ("T1·2"). It
/// settles into place as it turns over.
class _AnsweredTile extends StatelessWidget {
  const _AnsweredTile({
    required this.label,
    required this.points,
    required this.result,
    required this.team,
  });

  final String label;
  final int points;
  final AnsweredSlot result;
  final Team team;

  @override
  Widget build(BuildContext context) {
    final reduced = HoopsMotion.reduced(context);
    final correct = result.correct;
    final (fill, foreground) = correct
        ? (HoopsColors.court, HoopsColors.white)
        : (HoopsColors.ink, HoopsColors.paper);
    return Semantics(
      container: true,
      button: true,
      enabled: false,
      label: '$label, $points: ${team.name}, ${correct ? 'correct' : 'wrong'}',
      excludeSemantics: true,
      child: Entrance(
        keyframes: reduced ? Keyframes.fadeIn : Keyframes.slotStamp,
        duration: Duration(milliseconds: reduced ? 200 : 300),
        curve: reduced ? HoopsMotion.ease : HoopsMotion.easeOut,
        child: _TileFrame(
          fill: fill,
          border: hexColor(team.color),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Center(
                child: HoopsIconView(
                  correct ? HoopsIcon.check : HoopsIcon.cross,
                  size: 20,
                  color: foreground,
                ),
              ),
              Positioned(
                right: 5,
                bottom: 4,
                child: MonoText(
                  'T${result.answeredByTeam + 1}·$points',
                  tracking: 0.1,
                  height: 1,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.loading-indicator`: a frosted veil over the board. It only appears if
/// a question takes longer than 200 ms to arrive, so quick loads never
/// flash it, and it lets taps through to nothing (the tiles are disabled).
class _LoadingIndicator extends StatefulWidget {
  const _LoadingIndicator();

  @override
  State<_LoadingIndicator> createState() => _LoadingIndicatorState();
}

class _LoadingIndicatorState extends State<_LoadingIndicator>
    with SingleTickerProviderStateMixin {
  static const Duration _delay = Duration(milliseconds: 200);
  static const Duration _fade = Duration(milliseconds: 150);

  late final AnimationController _appear = AnimationController(
    vsync: this,
    duration: _delay + _fade,
  )..forward();

  // The blur and the wash fade in together. (An Opacity around the blur
  // would blur nothing: the backdrop filter would only see its own layer.)
  late final Animation<double> _shown = CurvedAnimation(
    parent: _appear,
    curve: Interval(
      _delay.inMicroseconds / (_delay + _fade).inMicroseconds,
      1,
      curve: HoopsMotion.ease,
    ),
  );

  @override
  void dispose() {
    _appear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Semantics(
      container: true,
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _shown,
        builder: (context, child) {
          final shown = _shown.value;
          return ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 2 * shown, sigmaY: 2 * shown),
              child: ColoredBox(
                color: Color.fromRGBO(242, 238, 229, 0.55 * shown),
                child: Opacity(opacity: shown, child: child),
              ),
            ),
          );
        },
        child: const Center(
          child: _Pulse(
            period: Duration(seconds: 1),
            curve: Curves.easeInOut,
            child: MonoText('Loading question...', size: 11, tracking: 0.1),
          ),
        ),
      ),
    ),
  );
}

/// The pause sheet's content ("Time out."): whether the match is safe on
/// the device, and the ways on from here. It pops the sheet with the
/// player's choice.
class _PauseSheet extends StatelessWidget {
  const _PauseSheet({required this.controller});

  /// Passed in rather than looked up: the sheet lives on the root
  /// navigator, which may sit above the [GameScope].
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    // `@media (max-height: 700px)`: tighter copy on short phones.
    final short = HoopsLayout.isShort(context);
    void choose(_PauseChoice choice) =>
        Navigator.pop<_PauseChoice>(context, choice);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Text(
            controller.storageWarning == null
                ? 'Your match is saved on this device. Come back whenever '
                      'you’re ready.'
                : 'Your match is paused. Keep playing to finish this game.',
            style: HoopsType.body(
              size: short ? 14 : 15,
              height: short ? 1.45 : 1.6,
              color: HoopsColors.ink2,
            ),
          ),
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Keep Playing',
          tone: ButtonTone.orange,
          showArrow: false,
          onPressed: () => choose(_PauseChoice.keepPlaying),
        ),
        const SizedBox(height: 10),
        GhostButton(
          label: 'How to Play',
          onPressed: () => choose(_PauseChoice.rules),
        ),
        // The link keeps its legacy 36 pt, so the sheet keeps its height,
        // and the 10 pt gap above it takes taps too.
        HitSlop(
          padding: const EdgeInsets.only(top: 10),
          child: Center(
            child: HoopsTextButton(
              label: 'Save & Exit',
              onPressed: () => choose(_PauseChoice.saveAndExit),
            ),
          ),
        ),
      ],
    );
  }
}

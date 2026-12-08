/// The question card (QuestionCard.tsx): a sheet over the board with the
/// question, its four options and the power-ups, then the verdict.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/catalog.dart';
import '../game/game_scope.dart';
import '../game/models.dart';
import '../game/reducer.dart';
import '../native/native.dart';
import '../ui/ui.dart';

String _pts(int points) => points == 1 ? 'PT' : 'PTS';

String _letter(int index) => String.fromCharCode(0x41 + index);

/// The open [question], over the board. Give it a key per question so each
/// question gets a fresh sheet.
///
/// An answer is required: the sheet can't be dismissed by a tap on the
/// backdrop or a drag. Selection and reveal live in the saved match, so a
/// match resumed mid-question comes back exactly as it was left.
class QuestionSheet extends StatefulWidget {
  const QuestionSheet({super.key, required this.question});

  final Question question;

  @override
  State<QuestionSheet> createState() => _QuestionSheetState();
}

class _QuestionSheetState extends State<QuestionSheet> {
  bool _closing = false;

  String get _id => widget.question.id;

  @override
  void initState() {
    super.initState();
    Sfx.instance.open();
  }

  void _select(int index) {
    final controller = GameScope.read(context);
    final state = controller.state;
    if (state.answerRevealed || state.fiftyFiftyEliminated.contains(index)) {
      return;
    }
    Haptics.select();
    controller.dispatch(SelectAnswer(index, questionId: _id));
  }

  void _lockIn() {
    final controller = GameScope.read(context);
    final state = controller.state;
    final selected = state.selectedAnswerIndex;
    if (selected == null || state.answerRevealed) return;
    if (selected == widget.question.correctIndex) {
      Sfx.instance.correct();
      Haptics.correct();
    } else {
      Sfx.instance.wrong();
      Haptics.wrong();
    }
    controller.dispatch(RevealAnswer(questionId: _id));
  }

  void _useDouble() {
    Sfx.instance.powerUp();
    GameScope.read(context).dispatch(UseDouble(questionId: _id));
  }

  void _useFiftyFifty() {
    Sfx.instance.powerUp();
    GameScope.read(context).dispatch(UseFiftyFifty(questionId: _id));
  }

  /// The sheet slides away first; the turn passes once it's gone. (Scoring
  /// already happened, and was saved, at the reveal.)
  void _continue() {
    if (_closing || !GameScope.read(context).state.answerRevealed) return;
    setState(() => _closing = true);
  }

  void _closed() =>
      GameScope.read(context).dispatch(ContinueQuestion(questionId: _id));

  @override
  Widget build(BuildContext context) {
    final state = GameScope.of(context).state;
    final question = widget.question;
    final category = state.categories
        .where((category) => category.id == question.category)
        .firstOrNull;
    final label = category?.label ?? question.category.id;
    final team = state.currentTeamIndex;
    final powerUps = state.powerUps[team];
    final revealed = state.answerRevealed;
    final selected = state.selectedAnswerIndex;
    final eliminated = state.fiftyFiftyEliminated;
    final fiftyFifty = eliminated.isNotEmpty;
    final points = effectivePoints(state);
    final imageUrl = switch (question.imageUrl) {
      final url? => parseHttpsUrl(url),
      null => null,
    };
    // After the reveal this question is already counted among the answered
    // slots.
    final last = state.answeredSlots.length >= state.totalSlots;

    return HoopsSheetOverlay(
      closing: _closing,
      onClosed: _closed,
      semanticLabel: label,
      child: HoopsSheetPanel(
        padding: HoopsSheetPanel.questionPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              label: label,
              icon: categoryIconFor(question.category.id),
              color: switch (category) {
                final category? => hexColor(category.color),
                null => HoopsColors.orange,
              },
              points: points,
              suffix: state.activeDouble
                  ? '2× ${_pts(points)}'
                  : fiftyFifty
                  ? '50/50'
                  : _pts(points),
              doubled: state.activeDouble,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: MonoText(
                '${state.teams[team].name} · '
                '${revealed ? 'Result' : 'Lock in your answer'}',
              ),
            ),
            if (imageUrl != null) _QuestionImage(url: imageUrl),
            _QuestionText(question.question),
            Padding(
              padding: EdgeInsets.only(
                bottom: HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  for (final (index, option) in question.options.indexed)
                    _Option(
                      index: index,
                      text: option,
                      look: switch (index) {
                        _ when eliminated.contains(index) => _Look.eliminated,
                        _ when revealed && index == question.correctIndex =>
                          _Look.correct,
                        _ when revealed => _Look.wrong,
                        _ when index == selected => _Look.selected,
                        _ => _Look.idle,
                      },
                      missed:
                          revealed &&
                          index == selected &&
                          index != question.correctIndex,
                      onPressed: revealed || eliminated.contains(index)
                          ? null
                          : () => _select(index),
                    ),
                ],
              ),
            ),
            if (revealed) ...[
              _Verdict(
                correct: selected == question.correctIndex,
                points: points,
                answer: question.options[question.correctIndex],
              ),
              PrimaryButton(
                label: last
                    ? 'See the Final Score'
                    : 'Next Up · ${state.teams[1 - team].name}',
                onPressed: _closing ? null : _continue,
              ),
            ] else ...[
              _PowerUps(
                onDouble:
                    !powerUps.usedDouble && !state.activeDouble && !fiftyFifty
                    ? _useDouble
                    : null,
                onFiftyFifty:
                    !powerUps.usedFiftyFifty &&
                        !fiftyFifty &&
                        !state.activeDouble
                    ? _useFiftyFifty
                    : null,
                doubleActive: state.activeDouble,
                fiftyFiftyActive: fiftyFifty,
              ),
              PrimaryButton(
                label: switch (selected) {
                  final index? => 'Lock In ${_letter(index)}',
                  null => 'Select an Answer',
                },
                tone: ButtonTone.orange,
                onPressed: selected == null ? null : _lockIn,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// `.q-head`: the category, tagged with its colour and icon, and what the
/// question is worth: ink normally, orange when doubled, "50/50" after a
/// Fifty Fifty.
class _Header extends StatelessWidget {
  const _Header({
    required this.label,
    required this.icon,
    required this.color,
    required this.points,
    required this.suffix,
    required this.doubled,
  });

  final String label;
  final HoopsIcon icon;
  final Color color;
  final int points;
  final String suffix;
  final bool doubled;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.2)),
    ),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Row(
            spacing: 8,
            children: [
              Stripe(color: color, width: 22, height: 5),
              HoopsIconView(icon, size: 14, color: HoopsColors.ink),
              Flexible(
                child: MonoText(label, tracking: 0.18, color: HoopsColors.ink),
              ),
            ],
          ),
        ),
        Container(
          color: doubled ? HoopsColors.orange : HoopsColors.ink,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Text(
                '$points',
                style: HoopsType.display(
                  32,
                  // The page's -0.005 em of 16 pt, inherited.
                  tracking: -0.08 / 32,
                  height: 1,
                  color: HoopsColors.paper,
                  tabular: true,
                ),
              ),
              MonoText(
                suffix,
                tracking: 0.1,
                height: 1,
                color: HoopsColors.paper,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// `.q-image`: the question's picture, at most 180 pt (or a fifth of the
/// screen) tall. A placeholder holds its place while it loads, and a broken
/// image says so; neither stops the team answering.
class _QuestionImage extends StatelessWidget {
  const _QuestionImage({required this.url});

  final Uri url;

  @override
  Widget build(BuildContext context) {
    final maxHeight = math.min(180.0, HoopsLayout.dvh(context, 20));
    Widget placeholder([String? message]) => SizedBox(
      width: maxHeight * 4 / 3,
      height: maxHeight,
      child: ColoredBox(
        color: HoopsColors.paper2,
        child: Center(child: message == null ? null : MonoText(message)),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(
        top: HoopsLayout.dvh(context, 0.6),
        bottom: HoopsLayout.dvh(context, 0.4),
      ),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: BoxDecoration(
            border: Border.all(color: HoopsColors.ink, width: 1.5),
          ),
          child: Image.network(
            url.toString(),
            fit: BoxFit.contain,
            semanticLabel: 'Question image',
            frameBuilder: (context, child, frame, synchronous) =>
                synchronous || frame != null ? child : placeholder(),
            errorBuilder: (context, error, stackTrace) =>
                placeholder('Image unavailable'),
          ),
        ),
      ),
    );
  }
}

/// A "Who's Missing?" question split into its parts: a title, a context line
/// and five `POS Name` rows, one of which is `POS ?`.
typedef _Lineup = ({
  String title,
  String context,
  List<({String position, String name})> players,
});

final RegExp _lineupRow = RegExp(r'^([A-Z]{1,3})\s+(.+)$');

/// The lineup in [text], or null for any other question.
_Lineup? _parseLineup(String text) {
  final lines = text.split('\n').map((line) => line.trim()).toList();
  // A title, an optional context line, then five players.
  if (lines.length != 6 && lines.length != 7) return null;
  final players = <({String position, String name})>[];
  for (final line in lines.skip(lines.length - 5)) {
    final match = _lineupRow.firstMatch(line);
    if (match == null) return null;
    players.add((position: match.group(1)!, name: match.group(2)!));
  }
  if (players.where((player) => player.name == '?').length != 1) return null;
  return (
    title: lines[0],
    context: lines.length == 7 ? lines[1] : '',
    players: players,
  );
}

/// `.q-text`: the question, in bold body type. A starting five is set as a
/// lineup card instead of a block of lines.
class _QuestionText extends StatelessWidget {
  const _QuestionText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    if (_parseLineup(text) case final lineup?) {
      return _LineupCard(lineup: lineup);
    }
    // `@media (max-width: 600px)` fixes it at 18 pt on phones.
    final size = HoopsLayout.isNarrow(context)
        ? 18.0
        : HoopsLayout.clampDvh(context, 17, 2.5, 22);
    return Padding(
      padding: EdgeInsets.only(
        top: HoopsLayout.gap(context, HoopsLayout.dvh(context, 0.8)),
        bottom: HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.8)),
      ),
      child: Text(
        text,
        style: HoopsType.body(
          size: size,
          weight: FontWeight.w700,
          tracking: -0.01,
          height: 1.2,
          color: HoopsColors.ink,
        ),
      ),
    );
  }
}

/// The starting five: the game it comes from over one row per player, with
/// the missing player's row dashed and marked.
class _LineupCard extends StatelessWidget {
  const _LineupCard({required this.lineup});

  final _Lineup lineup;

  @override
  Widget build(BuildContext context) {
    final narrow = HoopsLayout.isNarrow(context);
    final nameSize = narrow ? 16.0 : 18.0;
    return Padding(
      padding: EdgeInsets.only(
        top: HoopsLayout.gap(context, HoopsLayout.dvh(context, 0.8)),
        bottom: HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            lineup.title,
            style: HoopsType.body(
              size: narrow ? 18 : 20,
              weight: FontWeight.w700,
              tracking: -0.01,
              height: 1.2,
              color: HoopsColors.ink,
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              top: lineup.context.isEmpty ? 0 : 4,
              bottom: 10,
            ),
            child: lineup.context.isEmpty ? null : MonoText(lineup.context),
          ),
          Container(
            decoration: BoxDecoration(
              color: HoopsColors.white,
              border: Border.all(color: HoopsColors.ink, width: 1.5),
            ),
            child: Column(
              children: [
                for (final (index, player) in lineup.players.indexed)
                  _LineupRow(
                    position: player.position,
                    name: player.name,
                    size: nameSize,
                    last: index == lineup.players.length - 1,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LineupRow extends StatelessWidget {
  const _LineupRow({
    required this.position,
    required this.name,
    required this.size,
    required this.last,
  });

  final String position;
  final String name;
  final double size;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final missing = name == '?';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: missing ? HoopsColors.errorWash : null,
        border: last
            ? null
            : const Border(
                bottom: BorderSide(color: HoopsColors.paperEdge, width: 1),
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            Container(
              width: 34,
              padding: const EdgeInsets.symmetric(vertical: 3),
              alignment: Alignment.center,
              color: missing ? HoopsColors.orange : HoopsColors.ink,
              child: Text(
                position,
                style: HoopsType.display(
                  14,
                  color: HoopsColors.white,
                  tracking: 0.04,
                  height: 1,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                missing ? 'Who is it?' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HoopsType.body(
                  size: size,
                  weight: missing ? FontWeight.w700 : FontWeight.w500,
                  height: 1.2,
                  color: missing ? HoopsColors.orangeInk : HoopsColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How an option looks: its fill, outline and text, and the same for its
/// letter badge.
enum _Look {
  idle(
    fill: HoopsColors.white,
    edge: HoopsColors.ink,
    text: HoopsColors.ink,
    badge: HoopsColors.paper2,
    badgeEdge: HoopsColors.ink,
    badgeText: HoopsColors.ink,
  ),

  /// Lifted off the page onto an orange offset shadow, the badge tilted.
  selected(
    fill: HoopsColors.ink,
    edge: HoopsColors.ink,
    text: HoopsColors.paper,
    badge: HoopsColors.orange,
    badgeEdge: HoopsColors.orange,
    badgeText: HoopsColors.white,
  ),
  correct(
    fill: HoopsColors.court,
    edge: HoopsColors.court,
    text: HoopsColors.white,
    badge: HoopsColors.white,
    badgeEdge: HoopsColors.white,
    badgeText: HoopsColors.court,
  ),
  wrong(
    fill: HoopsColors.white,
    edge: HoopsColors.ink3,
    text: HoopsColors.ink3,
    badge: HoopsColors.crimson,
    badgeEdge: HoopsColors.crimson,
    badgeText: HoopsColors.white,
  ),

  /// Removed by Fifty Fifty: struck through and faded.
  eliminated(
    fill: HoopsColors.white,
    edge: HoopsColors.ink,
    text: HoopsColors.ink,
    badge: HoopsColors.paper2,
    badgeEdge: HoopsColors.ink,
    badgeText: HoopsColors.ink,
  );

  const _Look({
    required this.fill,
    required this.edge,
    required this.text,
    required this.badge,
    required this.badgeEdge,
    required this.badgeText,
  });

  final Color fill;
  final Color edge;
  final Color text;
  final Color badge;
  final Color badgeEdge;
  final Color badgeText;
}

const Duration _colorChange = Duration(milliseconds: 220);
const Duration _lift = Duration(milliseconds: 240);

/// `.q-opt`: one answer, lettered A to D. The options slide in one after
/// another as the sheet arrives.
class _Option extends StatelessWidget {
  const _Option({
    required this.index,
    required this.text,
    required this.look,
    required this.missed,
    required this.onPressed,
  });

  final int index;
  final String text;
  final _Look look;

  /// The team's wrong pick, marked with a cross after the reveal.
  final bool missed;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Entrance(
    keyframes: Keyframes.fadeSlideRight,
    duration: const Duration(milliseconds: 300),
    delay: HoopsMotion.stagger(
      index,
      start: const Duration(milliseconds: 150),
      step: const Duration(milliseconds: 40),
    ),
    child: _OptionMotion(
      look: look,
      child: Pressable(
        onPressed: onPressed,
        selected: look == _Look.selected,
        builder: (context, pressed) => _OptionFace(
          letter: _letter(index),
          text: text,
          look: look,
          // Only an untouched option gives under the finger.
          pressed: pressed && look == _Look.idle,
          mark: switch (look) {
            _Look.correct => const _Mark(
              HoopsIcon.check,
              size: 16,
              color: HoopsColors.white,
            ),
            _ when missed => const _Mark(
              HoopsIcon.cross,
              size: 14,
              color: HoopsColors.crimson,
            ),
            _ => null,
          },
        ),
      ),
    ),
  );
}

/// The look of an option for its state. Selection is animated with
/// transitions only, so choosing another option never replays the
/// entrance of the one just left.
class _OptionFace extends StatelessWidget {
  const _OptionFace({
    required this.letter,
    required this.text,
    required this.look,
    required this.pressed,
    required this.mark,
  });

  final String letter;
  final String text;
  final _Look look;
  final bool pressed;
  final Widget? mark;

  @override
  Widget build(BuildContext context) {
    final travel = !HoopsMotion.reduced(context);
    final selected = look == _Look.selected;
    final lifted = selected && travel;
    final struck = look == _Look.eliminated
        ? TextDecoration.lineThrough
        : TextDecoration.none;
    return AnimatedScale(
      scale: pressed ? 0.985 : 1,
      // A quick 80 ms press, eased back at the lift's pace.
      duration: pressed ? const Duration(milliseconds: 80) : _lift,
      curve: HoopsMotion.easeOut,
      child: AnimatedContainer(
        duration: _lift,
        curve: HoopsMotion.easeOut,
        transform: lifted
            ? Matrix4.translationValues(3, -3, 0)
            : Matrix4.identity(),
        decoration: BoxDecoration(
          boxShadow: selected
              ? const [
                  BoxShadow(color: HoopsColors.orange, offset: Offset(-5, 5)),
                ]
              : null,
        ),
        child: AnimatedContainer(
          duration: _colorChange,
          curve: HoopsMotion.ease,
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: HoopsLayout.gap(
              context,
              HoopsLayout.clampDvh(context, 9, 1.5, 14),
            ),
          ),
          decoration: BoxDecoration(
            color: look.fill,
            border: Border.all(color: look.edge, width: 1.5),
          ),
          child: Row(
            spacing: 12,
            children: [
              _Badge(
                letter: letter,
                look: look,
                tilted: lifted,
                decoration: struck,
              ),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: _colorChange,
                  curve: HoopsMotion.ease,
                  // Buttons reset letter-spacing to normal.
                  style: HoopsType.body(
                    size: 15,
                    weight: FontWeight.w500,
                    tracking: 0,
                    height: null,
                    color: look.text,
                  ).copyWith(decoration: struck, decorationThickness: 2),
                  child: Text(text),
                ),
              ),
              ?mark,
            ],
          ),
        ),
      ),
    );
  }
}

/// `.q-opt-letter`: the option's letter in a square badge, which pops and
/// tilts when the option is selected.
class _Badge extends StatelessWidget {
  const _Badge({
    required this.letter,
    required this.look,
    required this.tilted,
    required this.decoration,
  });

  final String letter;
  final _Look look;
  final bool tilted;
  final TextDecoration decoration;

  static const Duration _pop = Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: tilted ? 1.05 : 1,
    duration: _pop,
    curve: HoopsMotion.easePop,
    child: AnimatedRotation(
      turns: tilted ? -3 / 360 : 0,
      duration: _pop,
      curve: HoopsMotion.easePop,
      child: AnimatedContainer(
        duration: _colorChange,
        curve: HoopsMotion.ease,
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: look.badge,
          border: Border.all(color: look.badgeEdge, width: 1.5),
        ),
        child: AnimatedDefaultTextStyle(
          duration: _colorChange,
          curve: HoopsMotion.ease,
          style: HoopsType.display(
            18,
            tracking: 0,
            height: 1,
            color: look.badgeText,
          ).copyWith(decoration: decoration, decorationThickness: 2),
          child: Text(letter),
        ),
      ),
    ),
  );
}

/// `.q-opt-mark`: the verdict glyph at the end of an option. It sits on the
/// baseline of a 20 pt Anton line, as the inline SVG did, so a marked
/// option is that line's height at least.
class _Mark extends StatelessWidget {
  const _Mark(this.icon, {required this.size, required this.color});

  final HoopsIcon icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Text.rich(
    WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: HoopsIconView(icon, size: size, color: color),
    ),
    style: HoopsType.display(20, height: null),
  );
}

/// The one-off motions an option plays when its state changes: the correct
/// answer swells with a green ring, and a Fifty Fifty option dips and fades
/// to 35 %. The tree keeps its shape throughout, so the colour transitions
/// underneath carry on uninterrupted.
class _OptionMotion extends StatefulWidget {
  const _OptionMotion({required this.look, required this.child});

  final _Look look;
  final Widget child;

  @override
  State<_OptionMotion> createState() => _OptionMotionState();
}

class _OptionMotionState extends State<_OptionMotion>
    with SingleTickerProviderStateMixin {
  /// `optionRevealCorrect`: up to 102 % and back.
  static const Keyframes _reveal = Keyframes([
    (0, MotionPose.rest),
    (0.5, MotionPose(scale: 1.02)),
    (1, MotionPose.rest),
  ]);

  static const Color _ring = Color.fromRGBO(16, 82, 58, 0.3);

  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void didUpdateWidget(_OptionMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.look != oldWidget.look) _play();
  }

  void _play() {
    if (widget.look case _Look.correct || _Look.eliminated) {
      _clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  ({double opacity, double scale, double ring}) _frame(bool reduced) {
    final t = _clock.value;
    switch (widget.look) {
      case _Look.correct when reduced:
        // Reduce Motion: the correct answer fades in over 200 ms instead.
        return (
          opacity: HoopsMotion.ease.transform(math.min(t * 2, 1)),
          scale: 1,
          ring: 0,
        );
      case _Look.correct:
        final scale = _reveal.at(t, HoopsMotion.easeOut).scale;
        return (opacity: 1, scale: scale, ring: (scale - 1) / 0.02);
      case _Look.eliminated:
        final pose = Keyframes.optionElim.at(t, HoopsMotion.ease);
        return (
          opacity: pose.opacity,
          scale: reduced ? 1 : pose.scale,
          ring: 0,
        );
      case _Look.idle || _Look.selected || _Look.wrong:
        return (opacity: 1, scale: 1, ring: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = HoopsMotion.reduced(context);
    return AnimatedBuilder(
      animation: _clock,
      child: widget.child,
      builder: (context, child) {
        final (:opacity, :scale, :ring) = _frame(reduced);
        return Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: ring > 0
                    ? [
                        BoxShadow(
                          color: _ring.withValues(alpha: _ring.a * ring),
                          spreadRadius: 4 * ring,
                        ),
                      ]
                    : null,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// `.q-powerups`: Double Up and Fifty Fifty, side by side. A null callback
/// disables one; the active one stays dimmed with the other.
class _PowerUps extends StatelessWidget {
  const _PowerUps({
    required this.onDouble,
    required this.onFiftyFifty,
    required this.doubleActive,
    required this.fiftyFiftyActive,
  });

  final VoidCallback? onDouble;
  final VoidCallback? onFiftyFifty;
  final bool doubleActive;
  final bool fiftyFiftyActive;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.4)),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Expanded(
            child: _PowerUpButton(
              icon: HoopsIcon.bolt,
              label: 'Double Up',
              detail: '2× the points',
              active: doubleActive,
              onPressed: onDouble,
            ),
          ),
          Expanded(
            child: _PowerUpButton(
              icon: HoopsIcon.target,
              label: 'Fifty Fifty',
              detail: 'Drop two wrong',
              active: fiftyFiftyActive,
              onPressed: onFiftyFifty,
            ),
          ),
        ],
      ),
    ),
  );
}

/// `.q-pu`: a dashed power-up card that shrinks while pressed and fades to
/// 30 % once it can't be used.
class _PowerUpButton extends StatelessWidget {
  const _PowerUpButton({
    required this.icon,
    required this.label,
    required this.detail,
    required this.active,
    required this.onPressed,
  });

  final HoopsIcon icon;
  final String label;
  final String detail;

  /// In use on this question; announced as selected.
  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: onPressed == null ? 0.3 : 1,
    duration: HoopsMotion.state,
    curve: HoopsMotion.ease,
    child: PressScale(
      onPressed: onPressed,
      selected: active,
      child: CustomPaint(
        foregroundPainter: const _DashedOutline(color: HoopsColors.ink),
        child: ColoredBox(
          color: HoopsColors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 12 + _DashedOutline.width,
              vertical: 10 + _DashedOutline.width,
            ),
            child: Row(
              spacing: 10,
              children: [
                SizedBox.square(
                  dimension: 28,
                  child: ColoredBox(
                    color: HoopsColors.ink,
                    child: Center(
                      child: HoopsIconView(
                        icon,
                        size: 14,
                        color: HoopsColors.paper,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DisplayText(
                        label,
                        size: 16,
                        height: 1,
                        tracking: 0,
                        color: HoopsColors.ink,
                      ),
                      const SizedBox(height: 2),
                      MonoText(detail, size: 9, height: null),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A 1.5 pt dashed outline, the way WebKit draws `border: dashed`: dashes
/// twice as long as the line is thick, spaced to start and end on a dash
/// at every corner.
class _DashedOutline extends CustomPainter {
  const _DashedOutline({required this.color});

  final Color color;

  static const double width = 1.5;
  static const double _dash = 3;
  static const double _gap = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final (start, end) in _dashes(size.width)) {
      canvas
        ..drawRect(Rect.fromLTRB(start, 0, end, width), paint)
        ..drawRect(
          Rect.fromLTRB(start, size.height - width, end, size.height),
          paint,
        );
    }
    for (final (start, end) in _dashes(size.height)) {
      canvas
        ..drawRect(Rect.fromLTRB(0, start, width, end), paint)
        ..drawRect(
          Rect.fromLTRB(size.width - width, start, size.width, end),
          paint,
        );
    }
  }

  static Iterable<(double, double)> _dashes(double length) sync* {
    final count = math.max(1, ((length + _gap) / (_dash + _gap)).round());
    final gap = count == 1 ? 0.0 : (length - count * _dash) / (count - 1);
    for (var index = 0; index < count; index += 1) {
      final start = index * (_dash + gap);
      yield (start, math.min(start + _dash, length));
    }
  }

  @override
  bool shouldRepaint(_DashedOutline oldDelegate) => oldDelegate.color != color;
}

/// `.q-result`: the verdict after the reveal, "Bucket!" on court green or
/// "Wrong call." on ink, with what it scored. VoiceOver announces it.
class _Verdict extends StatelessWidget {
  const _Verdict({
    required this.correct,
    required this.points,
    required this.answer,
  });

  final bool correct;
  final int points;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final reduced = HoopsMotion.reduced(context);
    final (fill, foreground) = correct
        ? (HoopsColors.court, HoopsColors.white)
        : (HoopsColors.ink, HoopsColors.paper);
    return Padding(
      padding: EdgeInsets.only(
        bottom: HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.2)),
      ),
      child: Entrance(
        keyframes: reduced ? Keyframes.fadeIn : Keyframes.resultSlam,
        duration: Duration(milliseconds: reduced ? 200 : 350),
        curve: reduced ? HoopsMotion.ease : HoopsMotion.easeOut,
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: HoopsLayout.gap(
                context,
                HoopsLayout.clampDvh(context, 8, 1.4, 12),
              ),
            ),
            decoration: BoxDecoration(
              color: fill,
              border: Border.all(color: fill, width: 1.5),
            ),
            child: Row(
              spacing: 10,
              children: [
                HoopsIconView(
                  correct ? HoopsIcon.check : HoopsIcon.cross,
                  size: 20,
                  color: foreground,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      LabelText(
                        correct ? 'Bucket!' : 'Wrong call.',
                        size: 13,
                        tracking: 0.04,
                        color: foreground,
                      ),
                      MonoText(
                        correct
                            ? '+$points ${_pts(points)}'
                            : '+0 PTS · Answer was $answer',
                        tracking: 0.14,
                        color: foreground.withValues(alpha: 0.8),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

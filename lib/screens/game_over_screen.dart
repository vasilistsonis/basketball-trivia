/// The results screen (GameOver.tsx): the winner, the final scores, the
/// match in numbers, and the way back in.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/game_scope.dart';
import '../game/models.dart';
import '../game/reducer.dart';
import '../native/native.dart';
import '../ui/ui.dart';
import '../ui/widgets/sound_toggle.dart';

/// The final buzzer, on the dark `.go-shell`. The buzzer sound and haptic
/// play once, when the screen first appears.
class GameOverScreen extends StatefulWidget {
  const GameOverScreen({super.key});

  @override
  State<GameOverScreen> createState() => _GameOverScreenState();
}

class _GameOverScreenState extends State<GameOverScreen> {
  final GlobalKey _shareButton = GlobalKey(debugLabel: 'Share Result');
  bool _sharing = false;
  String _shareStatus = '';

  @override
  void initState() {
    super.initState();
    final summary = _Summary.of(GameScope.read(context).state);
    Sfx.instance.finalBuzzer(tie: summary.winner == null);
    Haptics.finalBuzzer();
  }

  /// The share button's bounds, which anchor the share sheet's popover on
  /// iPad.
  Rect? _shareOrigin() =>
      switch (_shareButton.currentContext?.findRenderObject()) {
        final RenderBox box when box.hasSize =>
          box.localToGlobal(Offset.zero) & box.size,
        _ => null,
      };

  // The status bar needs no re-applying afterwards, as it did on the web:
  // the share sheet hands it back to the view controller, which still
  // reports the light style of this screen's shell.
  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final text = _Summary.of(GameScope.read(context).state).shareText;
    String status;
    try {
      status = switch (await shareResult(text, origin: _shareOrigin())) {
        ShareOutcome.copied => 'Final score copied. Paste it anywhere.',
        ShareOutcome.shared || ShareOutcome.cancelled => '',
      };
    } on ShareUnavailableException {
      status = 'Sharing is unavailable right now.';
    }
    if (!mounted) return;
    setState(() {
      _sharing = false;
      _shareStatus = status;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = GameScope.of(context);
    final state = controller.state;
    final summary = _Summary.of(state);
    return ScreenShell(
      dark: true,
      children: [
        TopBar(
          leading: const Wordmark(light: true),
          trailing: [
            MonoText(
              'Final · ${summary.answered}/${state.totalSlots}',
              color: const Color.fromRGBO(255, 255, 255, 0.6),
            ),
            const SoundToggle(light: true),
          ],
        ),
        _Headline(summary: summary),
        _FinalScores(summary: summary),
        _Stats(summary: summary),
        // `margin-top: auto`: the actions sit at the foot of the screen.
        const Spacer(),
        Entrance(
          duration: _rise,
          delay: const Duration(seconds: 1),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: HoopsLayout.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    PrimaryButton(
                      label: 'Run It Back',
                      tone: ButtonTone.orange,
                      onPressed: () => controller.dispatch(const StartSetup()),
                    ),
                    GhostButton(
                      key: _shareButton,
                      label: _sharing ? 'Opening share…' : 'Share Result',
                      light: true,
                      onPressed: _sharing ? null : _share,
                    ),
                    if (_shareStatus.isNotEmpty) _ShareStatus(_shareStatus),
                  ],
                ),
                // The link keeps its legacy 36 pt, so the actions sit where
                // they did, and the 8 pt gap above it takes taps too, for a
                // 44 pt target.
                HitSlop(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(
                    child: HoopsTextButton(
                      label: 'Back to Home',
                      light: true,
                      onPressed: () => controller.dispatch(const GoHome()),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One team's line of the final table.
typedef _TeamLine = ({Team team, int answered, int correct});

/// What the results screen shows, worked out from the finished match.
final class _Summary {
  _Summary._({
    required this.lines,
    required this.winner,
    required this.answered,
    required this.powerUps,
  });

  factory _Summary.of(GameState state) {
    final answered = state.answeredSlots.values;
    _TeamLine line(int index) => (
      team: state.teams[index],
      answered: answered.where((slot) => slot.answeredByTeam == index).length,
      correct: answered
          .where((slot) => slot.answeredByTeam == index && slot.correct)
          .length,
    );
    final [home, away] = state.teams;
    return _Summary._(
      lines: [line(0), line(1)],
      winner: home.score > away.score
          ? 0
          : away.score > home.score
          ? 1
          : null,
      answered: answered.length,
      powerUps: state.powerUps.fold(
        0,
        (sum, used) =>
            sum + (used.usedDouble ? 1 : 0) + (used.usedFiftyFifty ? 1 : 0),
      ),
    );
  }

  final List<_TeamLine> lines;

  /// The winning team's index, or null for a tie.
  final int? winner;
  final int answered;
  final int powerUps;

  Team get home => lines[0].team;
  Team get away => lines[1].team;
  Team? get winningTeam => switch (winner) {
    final index? => lines[index].team,
    null => null,
  };
  int get margin => (home.score - away.score).abs();
  int get correct => lines[0].correct + lines[1].correct;
  int get misses => answered - correct;

  String get shareText {
    final verdict = switch (winningTeam) {
      final team? => '${team.name} take it!',
      null => 'Dead even!',
    };
    return 'Hoops Trivia · Final score\n'
        '${home.name} ${home.score} — ${away.score} ${away.name}\n'
        '$verdict\n'
        '$correct of $answered questions correct. Think you can do better?';
  }
}

/// The results screen's sections rise into place one after another.
const Duration _rise = Duration(milliseconds: 450);

/// `.go-head`: the court lines behind "Final buzzer", the winner (or the
/// tie) and the margin.
class _Headline extends StatelessWidget {
  const _Headline({required this.summary});

  final _Summary summary;

  @override
  Widget build(BuildContext context) {
    final reduced = HoopsMotion.reduced(context);
    final winner = summary.winningTeam;
    // Long team names drop a size instead of wrapping mid-word.
    final size = winner != null && winner.name.length > 8
        ? HoopsLayout.clampDvh(context, 34, 6.6, 60)
        : HoopsLayout.clampDvh(context, 48, 9.5, 88);
    final marginSize = HoopsLayout.clampDvh(context, 20, 3, 26);
    final margin = summary.margin;
    // `overflow: hidden`: the court lines are cropped to the headline.
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        const Positioned(
          top: -100,
          right: -120,
          width: 300,
          height: 300,
          child: CourtArc(stroke: HoopsColors.white, opacity: 0.15),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            HoopsLayout.gutter,
            HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.6)),
            HoopsLayout.gutter,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Entrance(
                delay: Duration(milliseconds: 150),
                child: Kicker(
                  'Final buzzer',
                  color: HoopsColors.orange,
                  tracking: 0.22,
                ),
              ),
              Entrance(
                keyframes: reduced ? Keyframes.fadeIn : Keyframes.goTitleSlam,
                duration: Duration(milliseconds: reduced ? 200 : 600),
                delay: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                curve: reduced ? HoopsMotion.ease : HoopsMotion.easeOut,
                child: DisplayText(
                  switch (winner) {
                    final team? => '${team.name}\nTake It.',
                    null => "It's a\nTie!",
                  },
                  size: size,
                  // The page's -0.005 em of 16 pt, inherited.
                  tracking: -0.08 / size,
                  // The `<h1>` keeps the browser's bold, synthesized from
                  // Anton's one weight.
                  weight: FontWeight.w700,
                  color: HoopsColors.white,
                  header: true,
                ),
              ),
              Entrance(
                duration: _rise,
                delay: const Duration(milliseconds: 550),
                // The title's 4 pt bottom margin collapses into this 6.
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: DisplayText(
                    winner == null
                        ? 'Dead even.'
                        : '+$margin ${margin == 1 ? 'PT' : 'PTS'} Margin',
                    size: marginSize,
                    tracking: 0.01,
                    height: HoopsType.bodyLineHeight,
                    color: HoopsColors.orange,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// `.go-final`: both teams' final lines, the winner's tinted orange.
class _FinalScores extends StatelessWidget {
  const _FinalScores({required this.summary});

  final _Summary summary;

  @override
  Widget build(BuildContext context) {
    final gap = HoopsLayout.gap(context, HoopsLayout.dvh(context, 2.4));
    return Entrance(
      duration: _rise,
      delay: const Duration(milliseconds: 700),
      child: Container(
        margin: EdgeInsets.fromLTRB(
          HoopsLayout.gutter,
          gap,
          HoopsLayout.gutter,
          gap,
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: const Color.fromRGBO(255, 255, 255, 0.4),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, line) in summary.lines.indexed) ...[
              if (index > 0)
                const CustomPaint(
                  size: Size.fromHeight(1),
                  painter: _DashedRule(Color.fromRGBO(255, 255, 255, 0.25)),
                ),
              _FinalRow(
                number: index + 1,
                line: line,
                winner: summary.winner == index,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// `.go-final-row`: jersey number, name, record and score.
class _FinalRow extends StatelessWidget {
  const _FinalRow({
    required this.number,
    required this.line,
    required this.winner,
  });

  final int number;
  final _TeamLine line;
  final bool winner;

  @override
  Widget build(BuildContext context) {
    final (:team, :answered, :correct) = line;
    final percent = answered > 0 ? (correct / answered * 100).round() : 0;
    return Container(
      color: winner ? const Color.fromRGBO(232, 93, 30, 0.12) : null,
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: HoopsLayout.gap(
          context,
          HoopsLayout.clampDvh(context, 8, 1.5, 14),
        ),
      ),
      child: MergeSemantics(
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: hexColor(team.color),
                border: Border.all(color: HoopsColors.white, width: 1.5),
              ),
              child: ExcludeSemantics(
                child: Text(
                  '$number',
                  style: HoopsType.display(
                    24,
                    tracking: -0.08 / 24,
                    height: 1,
                    color: HoopsColors.white,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DisplayText(
                    team.name,
                    size: 22,
                    tracking: -0.08 / 22,
                    height: HoopsType.bodyLineHeight,
                    color: HoopsColors.white,
                  ),
                  MonoText(
                    '$correct / $answered correct · $percent%',
                    size: 9,
                    tracking: 0.14,
                    color: const Color.fromRGBO(255, 255, 255, 0.5),
                  ),
                ],
              ),
            ),
            Entrance(
              keyframes: Keyframes.countUp,
              duration: const Duration(milliseconds: 500),
              delay: const Duration(milliseconds: 850),
              child: Text(
                '${team.score}',
                style: HoopsType.display(
                  44,
                  tracking: -0.08 / 44,
                  height: 1,
                  color: HoopsColors.white,
                  tabular: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 1 pt dashed rule (`border-bottom: 1px dashed`) across its width,
/// starting and ending on a dash.
class _DashedRule extends CustomPainter {
  const _DashedRule(this.color);

  final Color color;

  static const double _dash = 3;
  static const double _gap = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final count = math.max(1, ((size.width + _gap) / (_dash + _gap)).round());
    final gap = count == 1 ? 0.0 : (size.width - count * _dash) / (count - 1);
    for (var index = 0; index < count; index += 1) {
      final start = index * (_dash + gap);
      canvas.drawRect(
        Rect.fromLTWH(start, 0, math.min(_dash, size.width), size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedRule oldDelegate) => oldDelegate.color != color;
}

/// `.go-stats`: correct answers, misses and power-ups used, across both
/// teams.
class _Stats extends StatelessWidget {
  const _Stats({required this.summary});

  final _Summary summary;

  static const BorderSide _rule = BorderSide(
    color: Color.fromRGBO(255, 255, 255, 0.18),
  );

  @override
  Widget build(BuildContext context) => Entrance(
    duration: _rise,
    delay: const Duration(milliseconds: 900),
    child: Container(
      margin: EdgeInsets.fromLTRB(
        HoopsLayout.gutter,
        0,
        HoopsLayout.gutter,
        HoopsLayout.gap(context, HoopsLayout.dvh(context, 2)),
      ),
      decoration: const BoxDecoration(
        border: Border(top: _rule, bottom: _rule),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, (value, label)) in [
              (summary.correct, 'Correct'),
              (summary.misses, 'Misses'),
              (summary.powerUps, 'Power-ups'),
            ].indexed)
              Expanded(
                child: _Stat(value: value, label: label, first: index == 0),
              ),
          ],
        ),
      ),
    ),
  );
}

/// `.go-stat`: a number over its label, ruled off from the one before.
class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.first});

  final int value;
  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      4,
      HoopsLayout.gap(context, HoopsLayout.dvh(context, 1.2)),
      4,
      HoopsLayout.gap(context, HoopsLayout.dvh(context, 1)),
    ),
    decoration: first
        ? null
        : const BoxDecoration(
            border: Border(
              left: BorderSide(color: Color.fromRGBO(255, 255, 255, 0.12)),
            ),
          ),
    child: MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            '$value',
            style: HoopsType.display(
              26,
              tracking: -0.08 / 26,
              height: 1,
              color: HoopsColors.white,
              tabular: true,
            ),
          ),
          MonoText(
            label,
            size: 9,
            tracking: 0.16,
            color: const Color.fromRGBO(255, 255, 255, 0.6),
          ),
        ],
      ),
    ),
  );
}

/// `.share-status`: how the share went, when there's something to say.
/// VoiceOver announces it.
class _ShareStatus extends StatelessWidget {
  const _ShareStatus(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: HoopsType.mono(
        size: 11,
        // Not the mono caps: it keeps the page's tracking and its case.
        tracking: -0.08 / 11,
        color: const Color.fromRGBO(255, 255, 255, 0.7),
      ),
    ),
  );
}

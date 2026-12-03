/// The scoreboard at the top of the board (Scoreboard.tsx): both teams'
/// names and scores on ink, split by the VS divider.
library;

import 'package:flutter/widgets.dart';

import '../game/models.dart';
import '../ui/ui.dart';

/// `.scoreboard`: team 1 on the left, team 2 on the right. A score pops
/// and flashes orange each time it changes.
class Scoreboard extends StatelessWidget {
  const Scoreboard({super.key, required this.teams});

  /// The match's two teams, in order.
  final List<Team> teams;

  static const double _border = 1.5;

  @override
  Widget build(BuildContext context) => Entrance(
    keyframes: Keyframes.fadeSlideDown,
    duration: const Duration(milliseconds: 350),
    child: Container(
      decoration: BoxDecoration(
        color: HoopsColors.ink,
        border: Border.all(color: HoopsColors.ink, width: _border),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _TeamScore(label: 'Team 01', team: teams[0]),
            ),
            const _Divider(),
            Expanded(
              child: _TeamScore(label: 'Team 02', team: teams[1], end: true),
            ),
          ],
        ),
      ),
    ),
  );
}

/// `.sb-team`: the team's tag and stripe, its name, and its score. [end]
/// mirrors it for the right-hand team.
class _TeamScore extends StatelessWidget {
  const _TeamScore({required this.label, required this.team, this.end = false});

  final String label;
  final Team team;
  final bool end;

  static const Color _tag = Color.fromRGBO(242, 238, 229, 0.6);

  @override
  Widget build(BuildContext context) {
    // `@media (max-width: 600px)` steps the name and score down a size.
    final narrow = HoopsLayout.isNarrow(context);
    final nameSize = narrow ? 14.0 : 17.0;
    final scoreSize = narrow ? 36.0 : 46.0;
    final align = end ? TextAlign.right : TextAlign.left;
    final stripe = Stripe(color: hexColor(team.color), width: 14, height: 3);
    final tag = MonoText(label, size: 9, tracking: 0.16, color: _tag);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: end
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              spacing: 6,
              children: end ? [tag, stripe] : [stripe, tag],
            ),
            const SizedBox(height: 2),
            DisplayText(
              team.name,
              size: nameSize,
              tracking: 0.01,
              height: 1,
              color: HoopsColors.white,
              textAlign: align,
            ),
            const SizedBox(height: 4),
            // Full width, so the pop scales about the column's centre as
            // the legacy block did.
            ScorePop(
              value: team.score,
              textAlign: align,
              style: HoopsType.display(
                scoreSize,
                // The page's -0.005 em of 16 pt, inherited.
                tracking: -0.08 / scoreSize,
                height: 0.9,
                color: HoopsColors.white,
                tabular: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.sb-divider`: a faint 28 pt strip down the middle with the orange "VS"
/// on an ink tab.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 28,
    child: ColoredBox(
      color: const Color.fromRGBO(242, 238, 229, 0.18),
      child: Center(
        child: ExcludeSemantics(
          child: ColoredBox(
            color: HoopsColors.ink,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'VS',
                style: HoopsType.display(
                  14,
                  tracking: 0.08,
                  height: HoopsType.bodyLineHeight,
                  color: HoopsColors.orange,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

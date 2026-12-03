import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/models.dart';
import '../native/native.dart';
import '../ui/ui.dart';

/// The full privacy policy on the web, linked from the end of the privacy
/// sheet. It is also the Privacy Policy URL of the App Store listing
/// (appstore/listing.md), whose text is appstore/privacy-policy.md.
const String privacyPolicyUrl = 'https://hoopstrivia.com/privacy.html';

/// What an info sheet explains.
enum InfoView { rules, privacy, category }

/// Opens the info sheet for [view] (`InfoSheet.tsx`): how to play, the
/// privacy notes, or the preview of a [category] from the home screen.
/// Completes once the sheet has closed.
Future<void> showInfoSheet(
  BuildContext context,
  InfoView view, {
  GameCategory? category,
}) => showHoopsSheet<void>(
  context,
  title: switch (view) {
    InfoView.rules => 'How to play',
    InfoView.privacy => 'Your privacy',
    InfoView.category => category?.label ?? 'The categories',
  },
  builder: (context) => _InfoSheetContent(view: view, category: category),
);

/// `.info-copy` and `.info-actions`.
class _InfoSheetContent extends StatelessWidget {
  const _InfoSheetContent({required this.view, required this.category});

  final InfoView view;
  final GameCategory? category;

  @override
  Widget build(BuildContext context) {
    final metrics = _CopyMetrics.of(context);
    // Short phones (SE): keep How to play on one screen by dropping its note.
    final rulesNote = !metrics.short;
    final copy = switch (view) {
      InfoView.rules => _Rules(metrics: metrics, showNote: rulesNote),
      InfoView.privacy => _Privacy(metrics: metrics),
      InfoView.category => _CategoryPreview(category: category),
    };
    final actionsGap = metrics.short ? 12.0 : 20.0;
    // Without its note, the rules end on a step's bottom margin, which
    // collapses into the actions' top margin.
    final gap = view == InfoView.rules && !rulesNote
        ? math.max(metrics.stepGap, actionsGap)
        : actionsGap;
    return DefaultTextStyle(
      style: HoopsType.body(
        size: metrics.fontSize,
        height: metrics.lineHeight,
        color: HoopsColors.ink2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          copy,
          SizedBox(height: gap),
          PrimaryButton(
            label: view == InfoView.rules ? 'Got it. Let’s play.' : 'Done',
            showArrow: false,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

/// The type scale of `.info-copy`, smaller on short phones.
final class _CopyMetrics {
  _CopyMetrics.of(BuildContext context)
    : short = HoopsLayout.isShort(context),
      stepGap = HoopsLayout.dvh(context, 1.4);

  final bool short;

  /// `.info-step { margin-bottom: 1.4dvh }`.
  final double stepGap;

  double get fontSize => short ? 14 : 15;
  double get lineHeight => short ? 1.45 : 1.6;
  double get headingSize => short ? 17 : 19;

  /// The space between the last step and the note: the step's bottom margin
  /// and the note's 16 pt top margin collapse into the larger of the two.
  double get noteGap => math.max(stepGap, 16);
}

class _Rules extends StatelessWidget {
  const _Rules({required this.metrics, required this.showNote});

  final _CopyMetrics metrics;
  final bool showNote;

  static const _strong = TextStyle(
    fontWeight: FontWeight.w700,
    color: HoopsColors.ink,
  );

  @override
  Widget build(BuildContext context) {
    final steps = [
      _Step(
        metrics: metrics,
        title: 'Pick your sides',
        paragraphs: const [
          TextSpan(
            text:
                'Name two teams. Team 1 starts; turns alternate after every '
                'answer.',
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'Call your shot',
        paragraphs: const [
          TextSpan(
            text:
                'Pick any open tile. Higher points, harder question. Choose '
                'an answer, then lock it in.',
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'Score',
        paragraphs: const [
          TextSpan(
            text:
                'Right answer: the tile’s points. Wrong answer: zero, nothing '
                'taken away.',
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'Power-ups',
        paragraphs: const [
          TextSpan(
            children: [
              TextSpan(text: 'One of each per team, one per question. '),
              TextSpan(text: 'Double Up', style: _strong),
              TextSpan(text: ' doubles the points. '),
              TextSpan(text: 'Fifty Fifty', style: _strong),
              TextSpan(
                text: ' removes two wrong answers for half points, rounded up.',
              ),
            ],
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'Final buzzer',
        paragraphs: const [
          TextSpan(text: 'When every tile is played, the higher score wins.'),
        ],
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, step) in steps.indexed) ...[
          if (index > 0) SizedBox(height: metrics.stepGap),
          _ListItem(number: index + 1, child: step),
        ],
        if (showNote) ...[
          SizedBox(height: metrics.noteGap),
          const _Note(
            'Need a timeout? Pause, then Save & Exit. Your match waits on '
            'this device.',
          ),
        ],
      ],
    );
  }
}

class _Privacy extends StatelessWidget {
  const _Privacy({required this.metrics});

  final _CopyMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final sections = [
      _Step(
        metrics: metrics,
        title: 'Your game stays on your device',
        paragraphs: const [
          // The one deliberate change to the legacy copy, which said "this
          // app’s local storage": that was the web view's localStorage. The
          // app now saves files in its own container on the device, as its
          // App Store privacy answers say (appstore/listing.md).
          TextSpan(
            text:
                'Team names, scores, and game progress are saved in this '
                'app’s storage on this device so you can resume a game. The '
                'app does not upload them to a server.',
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'Questions and connections',
        paragraphs: const [
          TextSpan(
            text:
                'The app includes a question bank for offline play. When '
                'online question updates are configured, it can request '
                'questions from Supabase. Those requests include ordinary '
                'network information, such as your IP address, device '
                'request headers, and the question content requested.',
          ),
          TextSpan(
            text:
                'Questions that use images hosted elsewhere may request those '
                'images from their hosts. Those hosts also receive ordinary '
                'network request information.',
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'No advertising or tracking',
        paragraphs: const [
          TextSpan(
            text:
                'This app does not include advertising, analytics, or '
                'cross-app tracking. It does not request your contacts, '
                'camera, microphone, or precise location.',
          ),
        ],
      ),
      _Step(
        metrics: metrics,
        title: 'Sharing is your choice',
        paragraphs: const [
          TextSpan(
            text:
                'A result is shared only when you choose the share action. '
                'You control the app or person you share it with.',
          ),
        ],
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Hoops Trivia is a game you share with the people beside you. You '
          'do not need an account to play.',
        ),
        for (final (index, section) in sections.indexed) ...[
          if (index > 0) SizedBox(height: metrics.stepGap),
          section,
        ],
        SizedBox(height: metrics.noteGap),
        const _Note(
          'These details describe the behavior of this version of Hoops '
          'Trivia. This information is included in the app and is available '
          'offline.',
        ),
        // The policy in full, in the player's browser (Safari unless they
        // chose another). Its 44 pt tap area spaces it from the note.
        Center(
          child: HoopsLinkButton(
            label: 'Read the full privacy policy',
            link: true,
            onPressed: () => unawaited(openUrl(privacyPolicyUrl)),
          ),
        ),
      ],
    );
  }
}

class _CategoryPreview extends StatelessWidget {
  const _CategoryPreview({required this.category});

  final GameCategory? category;

  @override
  Widget build(BuildContext context) {
    final category = this.category;
    if (category == null) {
      return const Text('Pick a category to explore its questions.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: HoopsIconView(
              categoryIconFor(category.id.id),
              size: 36,
              color: hexColor(category.color),
            ),
          ),
        ),
        Text(category.description),
        const SizedBox(height: 10),
        Text(_tipFor(category.id)),
        const SizedBox(height: 10),
        _Note(
          '${_withThousands(category.questionCount)} questions in this '
          'category. Each points tile draws a question from its pool when '
          'you play.',
        ),
      ],
    );
  }
}

String _tipFor(CategoryId id) => switch (id) {
  CategoryId.geography =>
    'Think home courts, host cities, and the places behind basketball’s '
        'biggest teams.',
  CategoryId.history =>
    'Put your knowledge of champions, records, awards, and memorable '
        'seasons to the test.',
  CategoryId.logo =>
    'Recognize the teams behind the crests, colors, and visual clues.',
  CategoryId.guessWhosMissing =>
    'Read the lineup and find the player who completes the five.',
  CategoryId.guessThePlayer =>
    'Follow the career clues, clubs, and achievements to name the player.',
};

/// `toLocaleString()` in English: 1234 becomes "1,234".
String _withThousands(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// `.info-step`: an Anton heading over one or more paragraphs.
class _Step extends StatelessWidget {
  const _Step({
    required this.metrics,
    required this.title,
    required this.paragraphs,
  });

  final _CopyMetrics metrics;
  final String title;
  final List<InlineSpan> paragraphs;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DisplayText(
        title,
        size: metrics.headingSize,
        // The heading inherits the page's tracking and the copy's leading.
        tracking: -0.005,
        height: metrics.lineHeight,
        color: HoopsColors.ink,
        header: true,
      ),
      const SizedBox(height: 3),
      for (final (index, paragraph) in paragraphs.indexed) ...[
        if (index > 0) const SizedBox(height: 10),
        Text.rich(paragraph),
      ],
    ],
  );
}

/// An `<ol>` item: the number hangs in the list's 20 pt gutter, on the
/// baseline of the item's first line.
class _ListItem extends StatelessWidget {
  const _ListItem({required this.number, required this.child});

  final int number;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      // The marker ends a space short of the item, which is inset 2 pt.
      SizedBox(width: 16, child: Text('$number.', textAlign: TextAlign.right)),
      const SizedBox(width: 6),
      Expanded(child: child),
    ],
  );
}

/// `.info-note`: a mono aside on a paper-2 panel with an orange rule.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: HoopsColors.paper2,
      border: Border(left: BorderSide(color: HoopsColors.orange, width: 3)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(17, 12, 14, 12),
      child: Text(
        text,
        style: HoopsType.mono(
          size: 11,
          tracking: 0.02,
          height: 1.55,
          color: HoopsColors.ink2,
        ),
      ),
    ),
  );
}

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../game/game_scope.dart';
import '../game/models.dart';
import '../game/reducer.dart';
import '../native/native.dart';
import '../ui/ui.dart';
import '../ui/widgets/sound_toggle.dart';

import 'info_sheet.dart';

/// The cover of the app (`Home.tsx`): the title, the saved match or a fresh
/// start, the numbers, and the five categories, each with a preview.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.sfx});

  /// Plays the launch sound; [Sfx.instance], the app's session, unless a
  /// test brings a session of its own.
  final Sfx? sfx;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // The bundled bank makes the board playable immediately; this refreshes
    // it from the online bank in the background.
    unawaited(GameScope.read(context).loadCategories());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The launch sound plays once per app session (Sfx keeps count), not on
    // every return to Home.
    if (GameScope.of(context).state.categories.isNotEmpty) {
      (widget.sfx ?? Sfx.instance).launch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = GameScope.of(context);
    final categories = controller.state.categories;
    final startSetup = categories.isEmpty
        ? null
        : () => controller.dispatch(const StartSetup());
    return ScreenShell(
      children: [
        TopBar(
          leading: const Wordmark(),
          trailing: [
            HoopsTextButton(
              label: 'How to play',
              onPressed: () => showInfoSheet(context, InfoView.rules),
            ),
            const SoundToggle(),
          ],
        ),
        _Hero(
          savedGame: controller.savedGame,
          storageWarning: controller.storageWarning,
          onStart: startSetup,
          onResume: controller.resumeGame,
        ),
        _Stats(categories: categories),
        const _CategoriesHeading(),
        Expanded(
          child: _CategoryList(
            categories: categories,
            onPreview: (category) =>
                showInfoSheet(context, InfoView.category, category: category),
          ),
        ),
        // `.ht-footer`: the link keeps its legacy size, so the category rows
        // keep theirs, and taps in the footer's padding still reach it.
        HitSlop(
          padding: EdgeInsets.fromLTRB(
            HoopsLayout.gutter,
            _spacing(context, HoopsLayout.dvh(context, 0.6)),
            HoopsLayout.gutter,
            0,
          ),
          child: Center(
            child: HoopsLinkButton(
              label: 'Privacy',
              onPressed: () => showInfoSheet(context, InfoView.privacy),
            ),
          ),
        ),
      ],
    );
  }
}

/// [space], one of the cover's screen-relative gaps, given back to the text
/// as Dynamic Type makes it larger, so more of the cover fits
/// ([HoopsLayout.gap]).
double _spacing(BuildContext context, double space) =>
    HoopsLayout.gap(context, space);

/// Whether the screen is short for its text: a short phone
/// ([HoopsLayout.isShort]), or one whose height holds no more lines of the
/// larger text than a short phone holds at the default size.
bool _isShort(BuildContext context) =>
    HoopsLayout.gap(context, MediaQuery.sizeOf(context).height) <=
    HoopsLayout.shortScreenHeight;

/// `.home-hero`: the season line, the title, the pitch and the way in,
/// with the court lines behind.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.savedGame,
    required this.storageWarning,
    required this.onStart,
    required this.onResume,
  });

  final SavedGame? savedGame;
  final String? storageWarning;

  /// Null while there is no board to play.
  final VoidCallback? onStart;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final savedGame = this.savedGame;
    final storageWarning = this.storageWarning;
    final hasSaved = savedGame != null;
    // Short phones with a saved match, or with larger text: the season line
    // goes, and the title steps down a size, so the resume card, or the
    // larger text, still fits.
    final compact =
        _isShort(context) && (hasSaved || HoopsLayout.textScale(context) > 1);
    final titleSize = compact
        ? HoopsLayout.clampDvh(context, 44, 8.4, 96)
        : HoopsLayout.clampDvh(context, 52, 10, 96);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            HoopsLayout.gutter,
            _spacing(context, HoopsLayout.dvh(context, 1)),
            HoopsLayout.gutter,
            _spacing(context, HoopsLayout.dvh(context, 1.8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: _spacing(context, HoopsLayout.dvh(context, 1.4)),
                  ),
                  child: const Entrance(
                    duration: Duration(milliseconds: 350),
                    delay: Duration(milliseconds: 50),
                    child: _SeasonLine(),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(
                  bottom: _spacing(
                    context,
                    HoopsLayout.dvh(context, hasSaved ? 1.8 : 1.4),
                  ),
                ),
                child: Entrance(
                  keyframes: Keyframes.titleReveal,
                  duration: const Duration(milliseconds: 550),
                  delay: const Duration(milliseconds: 100),
                  child: _Title(size: titleSize),
                ),
              ),
              // Returning players don't need the pitch; it makes room for
              // the resume card.
              if (!hasSaved)
                Entrance(
                  delay: const Duration(milliseconds: 300),
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: _spacing(context, HoopsLayout.dvh(context, 2.2)),
                    ),
                    child: const _Pitch(
                      'Two teams. Five categories. One scoreboard. Pick your '
                      'slots and prove you watch every game.',
                    ),
                  ),
                ),
              if (savedGame != null)
                Entrance(
                  delay: const Duration(milliseconds: 300),
                  child: _ResumeCard(
                    savedGame: savedGame,
                    onResume: onResume,
                    onNewGame: onStart,
                  ),
                )
              else
                PrimaryButton(
                  label: 'Start Game',
                  tone: ButtonTone.orange,
                  onPressed: onStart,
                ),
              if (storageWarning != null)
                Notice(storageWarning, liveRegion: true),
            ],
          ),
        ),
        const Positioned(
          top: -120,
          right: -140,
          width: 360,
          height: 360,
          child: IgnorePointer(child: CourtArc(opacity: 0.09)),
        ),
      ],
    );
  }
}

/// "Season 26 · Vol. 01" and a hairline to the edge.
class _SeasonLine extends StatelessWidget {
  const _SeasonLine();

  @override
  Widget build(BuildContext context) => const Row(
    spacing: 10,
    children: [
      MonoText('Season 26 · Vol. 01'),
      Expanded(
        child: SizedBox(
          height: 1,
          child: ColoredBox(color: Color.fromRGBO(17, 17, 17, 0.18)),
        ),
      ),
    ],
  );
}

/// "Drop / Dimes.", the second line in orange sliding in after the first.
class _Title extends StatelessWidget {
  const _Title({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: 'Drop Dimes.',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DisplayText('Drop', size: size),
        Entrance(
          keyframes: Keyframes.fadeSlideRight,
          duration: const Duration(milliseconds: 450),
          delay: const Duration(milliseconds: 300),
          child: DisplayText('Dimes.', size: size, color: HoopsColors.orange),
        ),
      ],
    ),
  );
}

/// `.home-sub`: body copy, at most 420 pt wide.
class _Pitch extends StatelessWidget {
  const _Pitch(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Text(
        text,
        style: HoopsType.body(size: 14, height: 1.55, color: HoopsColors.ink2),
      ),
    ),
  );
}

/// `.resume-card`: the saved match, in place of the Start button, with the
/// same footprint plus one compact line so the screen still fits.
class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.savedGame,
    required this.onResume,
    required this.onNewGame,
  });

  final SavedGame savedGame;
  final VoidCallback onResume;
  final VoidCallback? onNewGame;

  @override
  Widget build(BuildContext context) {
    final match = savedGame.state;
    final finished = match.phase == GamePhase.gameOver;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Saved match',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: HoopsColors.white,
          border: Border.all(color: HoopsColors.ink, width: 1.5),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 15.5,
            vertical:
                _spacing(context, HoopsLayout.clampDvh(context, 10, 1.4, 14)) +
                1.5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 12,
                children: [
                  Flexible(
                    child: LabelText(
                      finished ? 'Your last game' : 'Still on the clock',
                    ),
                  ),
                  MonoText(
                    '${match.answeredSlots.length}/${match.totalSlots} played',
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: _spacing(context, HoopsLayout.dvh(context, 0.8)),
                  bottom: _spacing(context, HoopsLayout.dvh(context, 1.2)),
                ),
                child: _ResumeScore(teams: match.teams),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Expanded(
                      flex: 14,
                      child: PrimaryButton(
                        label: finished ? 'Results' : 'Resume',
                        tone: ButtonTone.orange,
                        compact: true,
                        onPressed: onResume,
                      ),
                    ),
                    Expanded(
                      flex: 10,
                      child: GhostButton(
                        label: 'New Game',
                        compact: true,
                        onPressed: onNewGame,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.resume-score`: "HOME 3 : 5 AWAY", the names cut short to keep the score
/// centred.
class _ResumeScore extends StatelessWidget {
  const _ResumeScore({required this.teams});

  final List<Team> teams;

  @override
  Widget build(BuildContext context) {
    final [home, away] = teams;
    final scoreSize = HoopsLayout.clampDvh(context, 22, 3.2, 28);
    return Row(
      spacing: 10,
      children: [
        Expanded(child: _TeamName(home.name)),
        DisplayText(
          '${home.score} : ${away.score}',
          size: scoreSize,
          tracking: -0.005,
          height: HoopsType.bodyLineHeight,
          color: HoopsColors.orange,
          tabular: true,
        ),
        Expanded(child: _TeamName(away.name, textAlign: TextAlign.right)),
      ],
    );
  }
}

class _TeamName extends StatelessWidget {
  const _TeamName(this.name, {this.textAlign});

  final String name;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => DisplayText(
    name,
    size: 16,
    tracking: -0.005,
    height: HoopsType.bodyLineHeight,
    textAlign: textAlign,
    maxLines: 1,
  );
}

/// Rounds down to the leading digit and appends "+": 2855 becomes "2000+",
/// 35932 becomes "30000+". Counts under 1000 stay exact.
String _roundedCount(int count) {
  if (count <= 0) return '—';
  if (count < 1000) return '$count';
  var magnitude = 1;
  while (count ~/ magnitude >= 10) {
    magnitude *= 10;
  }
  return '${count ~/ magnitude * magnitude}+';
}

/// `.home-stats`: questions, categories and power-ups between two rules.
class _Stats extends StatelessWidget {
  const _Stats({required this.categories});

  final List<GameCategory> categories;

  @override
  Widget build(BuildContext context) {
    final questions = categories.fold(
      0,
      (total, category) => total + category.questionCount,
    );
    final stats = [
      (value: _roundedCount(questions), label: 'Questions'),
      (
        value: categories.isNotEmpty ? '${categories.length}' : '—',
        label: 'Categories',
      ),
      (value: '2×', label: 'Power-ups'),
    ];
    const rule = BorderSide(color: HoopsColors.ink, width: 1.5);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        HoopsLayout.gutter,
        0,
        HoopsLayout.gutter,
        _spacing(context, HoopsLayout.dvh(context, 1.6)),
      ),
      child: Entrance(
        delay: const Duration(milliseconds: 400),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: rule, bottom: rule),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, stat) in stats.indexed)
                    Expanded(
                      child: _Stat(
                        value: stat.value,
                        label: stat.label,
                        divided: index > 0,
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
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    required this.divided,
  });

  final String value;
  final String label;

  /// Every stat after the first has a hairline on its left.
  final bool divided;

  static const _divider = BorderSide(color: Color.fromRGBO(17, 17, 17, 0.2));

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: divided ? const Border(left: _divider) : null,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          divided ? 11 : 10,
          _spacing(context, HoopsLayout.dvh(context, 1.2)),
          10,
          _spacing(context, HoopsLayout.dvh(context, 1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Entrance(
              keyframes: Keyframes.countUp,
              duration: const Duration(milliseconds: 500),
              delay: const Duration(milliseconds: 500),
              child: DisplayText(
                value,
                size: HoopsLayout.clampDvh(context, 28, 4, 36),
                tracking: -0.005,
                height: 0.9,
                tabular: true,
              ),
            ),
            const SizedBox(height: 2),
            // One word on one line: a label too wide for its column, which
            // only larger text on a 320 pt screen makes, shrinks to fit
            // rather than breaking mid-word.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: MonoText(label, size: 9, tracking: 0.18, maxLines: 1),
            ),
          ],
        ),
      ),
    ),
  );
}

/// "The categories" and its hint.
class _CategoriesHeading extends StatelessWidget {
  const _CategoriesHeading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      HoopsLayout.gutter,
      0,
      HoopsLayout.gutter,
      _spacing(context, HoopsLayout.dvh(context, 0.8)),
    ),
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 12,
      children: [
        Flexible(child: LabelText('The Categories')),
        Flexible(child: MonoText('Tap to preview', textAlign: TextAlign.end)),
      ],
    ),
  );
}

/// `.home-cats`: the rows share whatever height is left between the stats
/// and the footer, between 36 and 64 pt each.
class _CategoryList extends StatelessWidget {
  const _CategoryList({required this.categories, required this.onPreview});

  final List<GameCategory> categories;
  final ValueChanged<GameCategory> onPreview;

  @override
  Widget build(BuildContext context) {
    final minHeight = _isShort(context) ? 32.0 : 36.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: HoopsLayout.gutter),
      child: Column(
        spacing: 1,
        children: [
          for (final (index, category) in categories.indexed)
            Flexible(
              child: Entrance(
                key: ValueKey(category.id),
                keyframes: Keyframes.fadeSlideRight,
                duration: const Duration(milliseconds: 350),
                delay: HoopsMotion.stagger(
                  index,
                  start: const Duration(milliseconds: 500),
                  step: const Duration(milliseconds: 50),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: minHeight,
                    maxHeight: 64,
                  ),
                  child: SizedBox(
                    height: double.infinity,
                    child: _CategoryRow(
                      number: index + 1,
                      category: category,
                      last: index == categories.length - 1,
                      onPressed: () => onPreview(category),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// `.home-cat-row`: number, colour stripe, icon, name and question count.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.number,
    required this.category,
    required this.last,
    required this.onPressed,
  });

  final int number;
  final GameCategory category;
  final bool last;
  final VoidCallback onPressed;

  static const _rule = BorderSide(color: Color.fromRGBO(17, 17, 17, 0.15));
  static const _pressedFill = Color.fromRGBO(17, 17, 17, 0.05);

  @override
  Widget build(BuildContext context) {
    // The numbers keep the page's tracking rather than the mono caps'.
    final count = HoopsType.mono(tracking: -0.005);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: 'Preview ${category.label}',
      builder: (context, pressed) => AnimatedContainer(
        duration: HoopsMotion.press,
        curve: HoopsMotion.ease,
        decoration: BoxDecoration(
          color: pressed ? _pressedFill : _pressedFill.withValues(alpha: 0),
          border: Border(top: _rule, bottom: last ? _rule : BorderSide.none),
        ),
        child: Row(
          spacing: 12,
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '$number'.padLeft(2, '0'),
                style: HoopsType.mono(size: 11, tracking: -0.005),
              ),
            ),
            Expanded(
              child: Row(
                spacing: 10,
                children: [
                  Stripe(color: hexColor(category.color)),
                  HoopsIconView(categoryIconFor(category.id.id), size: 16),
                  Flexible(
                    child: DisplayText(
                      category.label,
                      size: 18,
                      tracking: 0.005,
                      height: HoopsType.bodyLineHeight,
                    ),
                  ),
                ],
              ),
            ),
            Text('${category.questionCount} Q', style: count),
          ],
        ),
      ),
    );
  }
}

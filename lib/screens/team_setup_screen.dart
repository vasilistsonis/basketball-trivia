import 'dart:math' as math;

import 'package:flutter/cupertino.dart'
    show CupertinoColors, CupertinoTextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../game/game_controller.dart';
import '../game/game_scope.dart';
import '../game/models.dart';
import '../game/reducer.dart';
import '../ui/ui.dart';

/// The team colours, with the names VoiceOver reads for them.
const List<({String hex, String name})> teamColors = [
  (hex: '#E85D1E', name: 'Orange'),
  (hex: '#10523A', name: 'Court Green'),
  (hex: '#3B4D8A', name: 'Navy Blue'),
  (hex: '#B5311A', name: 'Crimson'),
  (hex: '#6B4E2E', name: 'Leather Brown'),
];

/// Shown when both teams would end up with the same name.
const String sameNameMessage =
    'Give each team a different name so you can follow the score.';

/// The roster (`TeamSetup.tsx`): a name and a colour for each team, then
/// tip off. Starting replaces any saved match.
class TeamSetupScreen extends StatefulWidget {
  const TeamSetupScreen({super.key});

  @override
  State<TeamSetupScreen> createState() => _TeamSetupScreenState();
}

class _TeamSetupScreenState extends State<TeamSetupScreen> {
  late final GameController _controller = GameScope.read(context);
  late final List<_CapsController> _names = [
    for (final team in _controller.state.teams) _CapsController(team.name),
  ];
  late final List<String> _colors = [
    for (final team in _controller.state.teams) team.color,
  ];
  final List<FocusNode> _focus = [
    FocusNode(debugLabel: 'Team 1 name'),
    FocusNode(debugLabel: 'Team 2 name'),
  ];
  String? _error;

  @override
  void dispose() {
    for (final name in _names) {
      name.dispose();
    }
    for (final node in _focus) {
      node.dispose();
    }
    super.dispose();
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _pickColor(int team, String color) => setState(() {
    _error = null;
    _colors[team] = color;
  });

  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _back() {
    _dismissKeyboard();
    _controller.dispatch(const GoHome());
  }

  void _tipOff() {
    final names = [
      for (final (index, name) in _names.indexed)
        switch (name.text.trim()) {
          '' => 'Team ${index + 1}',
          final trimmed => trimmed,
        },
    ];
    if (_fold(names[0]) == _fold(names[1])) {
      setState(() => _error = sameNameMessage);
      return;
    }
    _dismissKeyboard();
    _controller
      ..dispatch(
        SetTeams([
          for (final (index, name) in names.indexed)
            Team(name: name, color: _colors[index], score: 0),
        ]),
      )
      ..dispatch(const StartGame());
  }

  /// A name as the same-name check compares it: lower case, with every
  /// sigma the same letter. Dart lower-cases a word-final capital sigma to
  /// σ, not ς as JavaScript's `toLocaleLowerCase()` does, so without this
  /// ΆΡΗΣ and Άρης, which both read ΆΡΗΣ on the scoreboard, would pass as
  /// different names.
  static String _fold(String name) => name.toLowerCase().replaceAll('ς', 'σ');

  @override
  Widget build(BuildContext context) {
    final controller = GameScope.of(context);
    final totalSlots = controller.state.categories.fold(
      0,
      (total, category) => total + category.slots.length,
    );
    final error = _error;
    final cardGap = _spacing(context, HoopsLayout.dvh(context, 1.6));
    // Taps that land outside the fields put the keyboard away.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _dismissKeyboard,
      child: ScreenShell(
        children: [
          TopBar(
            leading: BackTextButton(onPressed: _back),
            middle: const Wordmark(),
            trailing: const [SizedBox(width: 32)],
          ),
          const _Heading(),
          // Cards grow into spare height on tall screens instead of leaving
          // a gap, up to 240 pt; what is left pushes Tip Off to the bottom.
          Expanded(
            child: Column(
              children: [
                for (var team = 0; team < 2; team++)
                  Flexible(
                    child: Entrance(
                      keyframes: Keyframes.cardSlideUp,
                      duration: const Duration(milliseconds: 450),
                      delay: HoopsMotion.stagger(
                        team,
                        start: const Duration(milliseconds: 250),
                        step: const Duration(milliseconds: 100),
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          HoopsLayout.gutter,
                          0,
                          HoopsLayout.gutter,
                          cardGap,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: SizedBox(
                            height: double.infinity,
                            child: _TeamCard(
                              team: team,
                              name: _names[team],
                              focusNode: _focus[team],
                              color: _colors[team],
                              onNameChanged: (_) => _clearError(),
                              onColor: (color) => _pickColor(team, color),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              HoopsLayout.gutter,
              _spacing(context, HoopsLayout.dvh(context, 1)),
              HoopsLayout.gutter,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null)
                  Notice(error, error: true)
                else if (controller.savedGame != null)
                  const Notice(
                    'Tip off starts a fresh game and replaces your saved '
                    'match.',
                  ),
                PrimaryButton(
                  label: 'Tip Off · $totalSlots Questions',
                  onPressed: totalSlots == 0 ? null : _tipOff,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [space], one of the roster's screen-relative gaps, given back to the text
/// as Dynamic Type makes it larger, so Tip Off stays on screen
/// ([HoopsLayout.gap]).
double _spacing(BuildContext context, double space) =>
    HoopsLayout.gap(context, space);

/// "Step 01 / 02 — Roster" over "Pick your sides."
class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      HoopsLayout.gutter,
      _spacing(context, HoopsLayout.dvh(context, 1.2)),
      HoopsLayout.gutter,
      _spacing(context, HoopsLayout.dvh(context, 2)),
    ),
    child: Entrance(
      duration: const Duration(milliseconds: 350),
      delay: const Duration(milliseconds: 50),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Entrance(
          keyframes: Keyframes.titleReveal,
          duration: const Duration(milliseconds: 550),
          delay: const Duration(milliseconds: 100),
          child: MergeSemantics(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The kicker sits inside the title and keeps its tight
                  // 0.86 leading.
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: MonoText(
                      'Step 01 / 02 — Roster',
                      tracking: 0.18,
                      height: 0.86,
                    ),
                  ),
                  DisplayText(
                    'Pick\nyour sides.',
                    size: HoopsLayout.clampDvh(context, 38, 6.4, 56),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// `.team-card`: a white ticket with a punched hole, the team's number and
/// jersey, its name field and its colours.
class _TeamCard extends StatelessWidget {
  const _TeamCard({
    required this.team,
    required this.name,
    required this.focusNode,
    required this.color,
    required this.onNameChanged,
    required this.onColor,
  });

  final int team;
  final TextEditingController name;
  final FocusNode focusNode;
  final String color;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onColor;

  static const double _inset = 18;

  @override
  Widget build(BuildContext context) {
    final padding = _spacing(context, HoopsLayout.clampDvh(context, 12, 2, 18));
    return Container(
      decoration: BoxDecoration(
        color: HoopsColors.white,
        border: Border.all(color: HoopsColors.ink, width: 1.5),
      ),
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  _inset,
                  padding,
                  _inset,
                  _spacing(context, HoopsLayout.dvh(context, 0.6)),
                ),
                child: _CardHead(number: team + 1, color: color),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _inset),
                child: _NameField(
                  team: team,
                  controller: name,
                  focusNode: focusNode,
                  onChanged: onNameChanged,
                ),
              ),
              _Swatches(
                team: team,
                selected: color,
                onSelect: onColor,
                inset: _inset,
                top: _spacing(context, HoopsLayout.dvh(context, 1.6)),
                bottom: padding,
              ),
            ],
          ),
          // The ticket's punched hole, cut through the left edge.
          const Positioned(
            left: -8,
            top: 22,
            width: 14,
            height: 14,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: HoopsColors.paper,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Team 01 / Captain · Pick a name" beside the jersey number.
class _CardHead extends StatelessWidget {
  const _CardHead({required this.number, required this.color});

  final int number;
  final String color;

  @override
  Widget build(BuildContext context) {
    final jersey = HoopsLayout.clampDvh(context, 44, 6.4, 56);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DisplayText(
                'Team ${'$number'.padLeft(2, '0')}',
                size: 14,
                tracking: 0.14,
                height: HoopsType.bodyLineHeight,
                color: HoopsColors.ink3,
              ),
              const SizedBox(height: 4),
              const MonoText('Captain · Pick a name'),
            ],
          ),
        ),
        ExcludeSemantics(
          child: AnimatedContainer(
            duration: HoopsMotion.state,
            curve: HoopsMotion.ease,
            width: jersey,
            height: jersey,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hexColor(color),
              border: Border.all(color: HoopsColors.ink, width: 1.5),
            ),
            child: Text(
              '$number',
              style: HoopsType.display(
                HoopsLayout.clampDvh(context, 34, 5, 44),
                tracking: -0.005,
                height: 1,
                color: HoopsColors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// `.team-input`: the team name in Anton caps over a dashed rule.
class _NameField extends StatelessWidget {
  const _NameField({
    required this.team,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  final int team;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  static const double _rule = 1.5;

  @override
  Widget build(BuildContext context) {
    final style = HoopsType.display(
      HoopsLayout.clampDvh(context, 24, 3.4, 30),
      tracking: 0.01,
      height: null,
      color: HoopsColors.ink,
    );
    return CustomPaint(
      foregroundPainter: const _DashedRule(
        color: Color.fromRGBO(17, 17, 17, 0.35),
        width: _rule,
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: _rule),
        child: Semantics(
          label: 'Team ${team + 1} name',
          child: CupertinoTextField.borderless(
            controller: controller,
            focusNode: focusNode,
            padding: const EdgeInsets.symmetric(vertical: 4),
            style: style,
            placeholder: 'TEAM NAME',
            placeholderStyle: style.copyWith(
              color: CupertinoColors.placeholderText,
            ),
            cursorColor: HoopsColors.orange,
            keyboardAppearance: Brightness.light,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            textInputAction: TextInputAction.done,
            inputFormatters: const [_NameLengthLimit(16)],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

/// The legacy `<input maxLength={16}>`, counted as WebKit counts it: in
/// UTF-16 code units. WebKit only keeps surrogate pairs whole; this never
/// splits any character, so a flag or a family emoji that doesn't fit is
/// left out rather than broken. ([LengthLimitingTextInputFormatter] counts
/// whole characters, so a field would hold 16 emoji, 32 units and more, and
/// the match's 30-unit cap on names would then cut one in half.)
///
/// Text typed or pasted into a field that can't hold all of it keeps as many
/// of its first characters as fit, as WebKit does, and nothing already in
/// the field is lost. Text being composed (a Japanese or Chinese keyboard)
/// is let through until it's committed, as on iOS generally, and is then
/// cut the same way.
class _NameLengthLimit extends TextInputFormatter {
  const _NameLengthLimit(this.maxLength);

  /// The most UTF-16 code units a name can hold.
  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length <= maxLength || newValue.composing.isValid) {
      return newValue;
    }
    if (_keepWhatFits(oldValue, newValue) case final kept?) return kept;
    final text = _prefix(newValue.text, maxLength);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: math.min(newValue.selection.extentOffset, text.length),
      ),
    );
  }

  /// [newValue] as [oldValue] with the part the edit replaced (the text
  /// being composed, which the edit commits, or else the selection) replaced
  /// by as much of the new text as fits, or null when [newValue] isn't that
  /// kind of edit. As in WebKit, only the new text is cut: what was already
  /// in the field stays, even past the limit.
  TextEditingValue? _keepWhatFits(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final old = oldValue.text;
    final TextRange replaced = oldValue.composing.isValid
        ? oldValue.composing
        : oldValue.selection;
    final text = newValue.text;
    if (!replaced.isValid || replaced.end > old.length) return null;
    final before = old.substring(0, replaced.start);
    final after = old.substring(replaced.end);
    final insertedEnd = text.length - after.length;
    if (insertedEnd < before.length ||
        !text.startsWith(before) ||
        !text.endsWith(after)) {
      return null;
    }
    final inserted = _prefix(
      text.substring(before.length, insertedEnd),
      maxLength - before.length - after.length,
    );
    return TextEditingValue(
      text: '$before$inserted$after',
      selection: TextSelection.collapsed(
        offset: before.length + inserted.length,
      ),
    );
  }

  /// The longest run of whole characters from the start of [text] that is at
  /// most [units] UTF-16 code units long.
  static String _prefix(String text, int units) {
    final kept = StringBuffer();
    for (final character in text.characters) {
      if (kept.length + character.length > units) break;
      kept.write(character);
    }
    return kept.toString();
  }
}

/// `border-bottom: 1.5px dashed`, drawn the way WebKit drew it: 3 pt dashes
/// with 2 pt gaps, starting flush with the left edge.
class _DashedRule extends CustomPainter {
  const _DashedRule({required this.color, required this.width});

  final Color color;
  final double width;

  static const double _dash = 3;
  static const double _gap = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final top = size.height - width;
    for (var x = 0.0; x < size.width; x += _dash + _gap) {
      canvas.drawRect(
        Rect.fromLTWH(x, top, math.min(_dash, size.width - x), width),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedRule oldDelegate) =>
      oldDelegate.color != color || oldDelegate.width != width;
}

/// `.team-colors`: five 26 pt swatches, 10 pt apart.
///
/// Each swatch answers taps 9 pt beyond its edges, a 44 pt target, like the
/// legacy `::before { inset: -9px }`: the row sits in a [HitSlop] that
/// reaches into the card's padding, and each swatch owns half the gap to
/// its neighbours. The layout is unchanged.
class _Swatches extends StatelessWidget {
  const _Swatches({
    required this.team,
    required this.selected,
    required this.onSelect,
    required this.inset,
    required this.top,
    required this.bottom,
  });

  final int team;
  final String selected;
  final ValueChanged<String> onSelect;

  /// The card's side padding, where the row starts.
  final double inset;

  /// The gap above the row and the card's padding below it.
  final double top;
  final double bottom;

  static const double _size = 26;
  static const double _gap = 10;
  static const double _slop = 9;

  @override
  Widget build(BuildContext context) {
    const half = _gap / 2;
    const side = _slop - half;
    final above = math.min(_slop, top);
    final below = math.min(_slop, bottom);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        inset - half - side,
        top - above,
        0,
        bottom - below,
      ),
      child: HitSlop(
        padding: EdgeInsets.fromLTRB(side, above, side, below),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final color in teamColors)
              SizedBox(
                width: _size + _gap,
                height: _size,
                child: _Swatch(
                  color: hexColor(color.hex),
                  label: 'Team ${team + 1} colour: ${color.name}',
                  selected: color.hex == selected,
                  onPressed: () => onSelect(color.hex),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.team-swatch`: grows a little while selected, with an outline that pops
/// into place; shrinks while pressed.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  /// `swatchSelect`, landing on the outline's resting size. (The CSS ended at
  /// 105 % and then snapped back to 100 % when the animation finished.)
  static const _select = Keyframes([
    (0, MotionPose(scale: 0.7)),
    (0.6, MotionPose(scale: 1.15)),
    (1, MotionPose.rest),
  ]);

  @override
  Widget build(BuildContext context) {
    final travel = !HoopsMotion.reduced(context);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: label,
      selected: selected,
      builder: (context, pressed) => Center(
        child: AnimatedScale(
          scale: switch ((selected, pressed && travel)) {
            (true, _) => 1.05,
            (false, true) => 0.95,
            (false, false) => 1,
          },
          duration: HoopsMotion.press,
          curve: HoopsMotion.easeOut,
          child: SizedBox.square(
            dimension: _Swatches._size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      border: Border.all(color: HoopsColors.ink, width: 1.5),
                    ),
                  ),
                ),
                if (selected)
                  const Positioned.fill(
                    left: -5,
                    top: -5,
                    right: -5,
                    bottom: -5,
                    child: Entrance(
                      keyframes: _select,
                      duration: Duration(milliseconds: 200),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.fromBorderSide(
                            BorderSide(color: HoopsColors.ink, width: 1.5),
                          ),
                        ),
                      ),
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

/// Shows the name in capitals, like the legacy `text-transform: uppercase`,
/// while keeping the text as typed: "Dime Squad" is saved as typed and only
/// drawn as "DIME SQUAD".
class _CapsController extends TextEditingController {
  _CapsController(String text) : super(text: text);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // VoiceOver reads, and moves through, the name as typed, as it did
    // under the legacy `text-transform`: each span labels its capitals with
    // the typed text they show. They are the same length, so the caret and
    // the selection still line up.
    final shown = _capitals(text);
    final composing = value.composing;
    if (!withComposing || !value.isComposingRangeValid) {
      return TextSpan(style: style, text: shown, semanticsLabel: text);
    }
    return TextSpan(
      style: style,
      children: [
        TextSpan(
          text: composing.textBefore(shown),
          semanticsLabel: composing.textBefore(text),
        ),
        TextSpan(
          style: const TextStyle(decoration: TextDecoration.underline),
          text: composing.textInside(shown),
          semanticsLabel: composing.textInside(text),
        ),
        TextSpan(
          text: composing.textAfter(shown),
          semanticsLabel: composing.textAfter(text),
        ),
      ],
    );
  }

  /// Capitals, letter for letter. A letter whose capital form is longer
  /// (ß becomes SS) keeps its typed form, so the caret and selection still
  /// line up with the text.
  static String _capitals(String text) {
    final upper = text.toUpperCase();
    if (upper.length == text.length) return upper;
    return text.runes.map((rune) {
      final letter = String.fromCharCode(rune);
      final capital = letter.toUpperCase();
      return capital.length == letter.length ? capital : letter;
    }).join();
  }
}

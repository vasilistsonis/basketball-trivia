import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show
        DefaultMaterialLocalizations,
        MaterialBasedCupertinoThemeData,
        Theme,
        ThemeData;
import 'package:flutter/services.dart';

import 'game/game_controller.dart';
import 'game/game_scope.dart';
import 'game/models.dart';
import 'game/question_bank.dart';
import 'game/reducer.dart';
import 'native/native.dart';
import 'screens/board_screen.dart';
import 'screens/game_over_screen.dart';
import 'screens/home_screen.dart';
import 'screens/recovery_screen.dart';
import 'screens/team_setup_screen.dart';
import 'ui/ui.dart';

/// The root of Hoops Trivia (`main.tsx` and `App.tsx`): the theme, the match
/// controller, one screen per game phase, and the app's lifecycle.
///
/// The match is saved whenever the app leaves the screen, and the question
/// bank refreshes when the app comes back and when the connection returns.
/// If a screen fails to build, a recovery screen takes over until the
/// player reloads.
class HoopsTriviaApp extends StatefulWidget {
  const HoopsTriviaApp({
    super.key,
    required this.createController,
    this.connectivityChanges,
  });

  /// Builds the match controller, which reads any saved match from storage.
  /// Called at launch, and again to reload after an error.
  final GameController Function() createController;

  /// Reports of the connection coming and going; [Connectivity.instance]
  /// when null.
  final Stream<bool>? connectivityChanges;

  @override
  State<HoopsTriviaApp> createState() => _HoopsTriviaAppState();
}

class _HoopsTriviaAppState extends State<HoopsTriviaApp> {
  final ThemeData _theme = buildHoopsTheme();
  late GameController _controller = widget.createController();
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<bool> _connectivity;

  @override
  void initState() {
    super.initState();
    // iOS always passes through hidden on the way to paused, so saving on
    // hide covers both.
    _lifecycle = AppLifecycleListener(
      onHide: () => _controller.saveNow(),
      onResume: _onResume,
    );
    _connectivity =
        (widget.connectivityChanges ?? Connectivity.instance.changes)
            .where((online) => online)
            .listen((_) => _refreshQuestions());
  }

  @override
  void dispose() {
    unawaited(_connectivity.cancel());
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _refreshQuestions() => unawaited(_controller.loadCategories());

  void _onResume() {
    _refreshQuestions();
    _reapplyStatusBar();
  }

  /// iOS can reset the status bar while the app is away, or under the share
  /// sheet, but Flutter only sends a style when it changes. An empty style,
  /// which iOS ignores, clears Flutter's record of the last one, so the next
  /// frame sends the screen's own style (its AnnotatedRegion) again.
  void _reapplyStatusBar() {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle());
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Starts over from what is saved on the device, after an error.
  void _reload() {
    final failed = _controller;
    setState(() => _controller = widget.createController());
    failed.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoApp(
    title: 'Hoops Trivia',
    debugShowCheckedModeBanner: false,
    theme: MaterialBasedCupertinoThemeData(materialTheme: _theme),
    locale: const Locale('en'),
    supportedLocales: const [Locale('en')],
    localizationsDelegates: const [
      DefaultCupertinoLocalizations.delegate,
      DefaultMaterialLocalizations.delegate,
      DefaultWidgetsLocalizations.delegate,
    ],
    // Above the navigator, so sheets share the theme, the text size, Reduce
    // Motion and the controller. ReduceMotionScope is what rebuilds the
    // screens when the player turns Reduce Motion on or off mid-match.
    builder: (context, navigator) => Theme(
      data: _theme,
      child: DynamicType(
        child: ReduceMotionScope(
          child: RecoveryBoundary(
            onReload: _reload,
            child: GameScope(
              controller: _controller,
              child: navigator ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    ),
    home: const _PhaseSwitcher(),
  );
}

/// Sizes the text below it with the player's Dynamic Type setting, the way
/// UIKit's text styles grow ([DynamicTypeScaler]), up to [maxBodyScale].
class DynamicType extends StatelessWidget {
  const DynamicType({super.key, required this.child});

  /// The most body text grows: 130 %, between XXL and XXXL.
  ///
  /// It is a cap, not what every layout holds. With larger type growing
  /// only by the points body text gains, and the cover and the roster
  /// giving their spacing to the text, those two mostly still fit on one
  /// screen up to it (the cover on the iPhone SE up to XL). A screen with
  /// more than fits scrolls, with its way forward (Start Game, Tip Off, Run
  /// It Back) still in view at the top. The legacy app never scaled its
  /// text, so every screen always fit.
  static const double maxBodyScale = 1.3;

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: DynamicTypeScaler.of(
        MediaQuery.textScalerOf(context),
        maxBodyScale: maxBodyScale,
      ),
    ),
    child: child,
  );
}

/// Dynamic Type the way UIKit's own text styles take it.
///
/// iOS reports the Text Size setting as the body style's scale (19 / 17 pt
/// at XL), and the embedder applies that one factor to every font size, so
/// a 96 pt title would grow by 29 pt at a 1.3 scale. UIKit instead grows
/// every style by the same points as body text: from Large to XXXL, Body
/// goes from 17 to 23 pt and Large Title from 34 to only 40. This does the
/// same: text up to body size scales by [bodyScale], and larger text, the
/// Anton titles, scores and buttons, grows by the points body text gains.
/// So larger text never grows more than in proportion; at the smaller text
/// sizes, it shrinks by points too.
@immutable
final class DynamicTypeScaler extends TextScaler {
  const DynamicTypeScaler(this.bodyScale) : assert(bodyScale >= 0);

  /// The scale the platform asks for, as [bodyScale], capped at
  /// [maxBodyScale].
  factory DynamicTypeScaler.of(
    TextScaler platform, {
    required double maxBodyScale,
  }) => DynamicTypeScaler(
    math.min(platform.scale(bodySize) / bodySize, maxBodyScale),
  );

  /// UIKit's body size, the size iOS measures Text Size by.
  static const double bodySize = 17;

  /// How much body text scales.
  final double bodyScale;

  @override
  double scale(double fontSize) => fontSize <= bodySize
      ? fontSize * bodyScale
      : fontSize + bodySize * (bodyScale - 1);

  @override
  @Deprecated('Use scale() instead.')
  double get textScaleFactor => bodyScale;

  @override
  bool operator ==(Object other) =>
      other is DynamicTypeScaler && other.bodyScale == bodyScale;

  @override
  int get hashCode => bodyScale.hashCode;

  @override
  String toString() => 'DynamicTypeScaler(${bodyScale}x body)';
}

/// Shows the screen for the current phase, cross-fading between screens.
/// A fade is all the motion it adds, which Reduce Motion keeps; each screen
/// brings its own entrance.
///
/// The leaving screen goes on showing the match as it last showed it (see
/// [_MatchAsShown]); the legacy app swapped screens at once, so a screen was
/// never drawn with the next phase's state.
class _PhaseSwitcher extends StatelessWidget {
  const _PhaseSwitcher();

  static const Duration _fade = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    final ({String key, Widget screen}) page = switch (GameScope.of(context)
        .state
        .phase) {
      GamePhase.home => (key: 'home', screen: const HomeScreen()),
      GamePhase.teamSetup => (
        key: 'team-setup',
        screen: const TeamSetupScreen(),
      ),
      // Same screen for both phases, so the board stays mounted, and
      // keeps its scores and entrance state, while the question sheet
      // comes and goes.
      GamePhase.playing ||
      GamePhase.question => (key: 'board', screen: const BoardScreen()),
      GamePhase.gameOver => (key: 'game-over', screen: const GameOverScreen()),
    };
    return AnimatedSwitcher(
      duration: _fade,
      switchInCurve: HoopsMotion.ease,
      switchOutCurve: HoopsMotion.ease,
      layoutBuilder: _layout,
      child: KeyedSubtree(
        key: ValueKey(page.key),
        child: _MatchAsShown(child: page.screen),
      ),
    );
  }

  /// The incoming screen over the outgoing one, which no longer takes taps
  /// or VoiceOver focus while it fades. Every child is wrapped the same way,
  /// under its own key, so a screen keeps its state as it starts to leave.
  static Widget _layout(Widget? current, List<Widget> previous) => Stack(
    fit: StackFit.expand,
    children: [
      for (final child in previous) _wrap(child, leaving: true),
      if (current != null) _wrap(current, leaving: false),
    ],
  );

  static Widget _wrap(Widget child, {required bool leaving}) => IgnorePointer(
    key: child.key,
    ignoring: leaving,
    child: ExcludeSemantics(
      excluding: leaving,
      child: _Leaving(leaving: leaving, child: child),
    ),
  );
}

/// Whether the screen below is the one fading out.
class _Leaving extends InheritedWidget {
  const _Leaving({required this.leaving, required super.child});

  final bool leaving;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Leaving>()?.leaving ?? false;

  @override
  bool updateShouldNotify(_Leaving oldWidget) => leaving != oldWidget.leaving;
}

/// What a screen shows of the match.
typedef _Shown = ({
  GameState state,
  bool loading,
  String? error,
  SavedGame? savedGame,
  String? storageWarning,
});

_Shown _shownBy(GameController match) => (
  state: match.state,
  loading: match.loading,
  error: match.error,
  savedGame: match.savedGame,
  storageWarning: match.storageWarning,
);

/// Serves a screen the live match while it is the current screen, and the
/// match as it last showed it once it starts to leave.
///
/// The phase changes before the fade starts, so the leaving screen would
/// otherwise redraw with the state that replaced its own: Back to Home
/// resets the match, and the results would read "It's a tie! Final · 0/0"
/// as they faded; Tip Off saves a match, and the roster would flash its
/// "replaces your saved match" notice.
class _MatchAsShown extends StatefulWidget {
  const _MatchAsShown({required this.child});

  final Widget child;

  @override
  State<_MatchAsShown> createState() => _MatchAsShownState();
}

class _MatchAsShownState extends State<_MatchAsShown> {
  _Shown? _shown;
  _FrozenMatch? _frozen;

  @override
  void dispose() {
    _frozen?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = GameScope.of(context);
    // The tree keeps one shape, so the screen keeps its state as it leaves.
    if (!_Leaving.of(context)) {
      // A screen called back while it faded (Save & Exit, then Resume at
      // once) is current again: the switcher takes the fading one back. When
      // it next leaves, it shows the match as it is then, not as it was the
      // first time. Its scope lets go of the old view in this build;
      // ChangeNotifier allows that after dispose.
      _frozen?.dispose();
      _frozen = null;
      // This builds whenever the match changes, as the screen below does,
      // so this is what the screen is showing.
      _shown = _shownBy(live);
      return GameScope(controller: live, child: widget.child);
    }
    final frozen = _frozen ??= _FrozenMatch(live, _shown ?? _shownBy(live));
    return GameScope(controller: frozen, child: widget.child);
  }
}

/// A leaving screen's view of the match: what it showed last, which never
/// changes. Whatever the screen still asks of the match goes to the live
/// [GameController].
final class _FrozenMatch extends GameController {
  _FrozenMatch(this._live, this._shown) : super(bank: _NoQuestions());

  final GameController _live;
  final _Shown _shown;

  @override
  GameState get state => _shown.state;

  @override
  bool get loading => _shown.loading;

  @override
  String? get error => _shown.error;

  @override
  SavedGame? get savedGame => _shown.savedGame;

  @override
  String? get storageWarning => _shown.storageWarning;

  @override
  void dispatch(GameAction incoming) => _live.dispatch(incoming);

  @override
  void saveNow() => _live.saveNow();

  @override
  Future<void> loadCategories() => _live.loadCategories();

  @override
  Future<void> selectSlot(String slotKey) => _live.selectSlot(slotKey);

  @override
  void clearError() => _live.clearError();

  @override
  void resumeGame() => _live.resumeGame();

  @override
  void discardSavedGame() => _live.discardSavedGame();
}

/// No questions: a [_FrozenMatch] never builds a board of its own.
final class _NoQuestions extends QuestionBankClient {
  @override
  List<GameCategory> getCategories() => const [];
}

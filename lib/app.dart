import 'dart:async';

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
  /// The largest Dynamic Type scale the one-screen layouts survive.
  static const double _maxTextScale = 1.3;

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
    // Above the navigator, so sheets share the theme and the controller.
    builder: (context, navigator) => Theme(
      data: _theme,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: _maxTextScale,
        child: RecoveryBoundary(
          onReload: _reload,
          child: GameScope(
            controller: _controller,
            child: navigator ?? const SizedBox.shrink(),
          ),
        ),
      ),
    ),
    home: const _PhaseSwitcher(),
  );
}

/// Shows the screen for the current phase, cross-fading between screens.
/// A fade is all the motion it adds, which Reduce Motion keeps; each screen
/// brings its own entrance.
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
      child: KeyedSubtree(key: ValueKey(page.key), child: page.screen),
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
    child: ExcludeSemantics(excluding: leaving, child: child),
  );
}

/// Makes the [GameController] available to the widget tree.
library;

import 'package:flutter/widgets.dart';

import 'game_controller.dart';

/// Provides a [GameController] to its descendants and rebuilds dependents
/// whenever the controller notifies.
class GameScope extends InheritedNotifier<GameController> {
  const GameScope({
    super.key,
    required GameController controller,
    required super.child,
  }) : super(notifier: controller);

  /// The nearest controller; [context] rebuilds when it changes.
  static GameController of(BuildContext context) =>
      _controllerOf(context.dependOnInheritedWidgetOfExactType<GameScope>());

  /// The nearest controller, without subscribing [context] to changes. Use
  /// it in callbacks.
  static GameController read(BuildContext context) =>
      _controllerOf(context.getInheritedWidgetOfExactType<GameScope>());

  static GameController _controllerOf(GameScope? scope) =>
      switch (scope?.notifier) {
        final controller? => controller,
        null => throw FlutterError(
          'GameScope.of() was called with a context that has no GameScope '
          'ancestor.',
        ),
      };
}

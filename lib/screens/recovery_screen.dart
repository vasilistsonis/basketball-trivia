import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../ui/ui.dart';

/// Replaces [child] with the [RecoveryScreen] when a build error escapes
/// from it, like the legacy `ErrorBoundary`: rather than a broken screen,
/// the player gets a calm way back in. "Reload app" calls [onReload], which
/// rebuilds the app state from storage, then shows a fresh [child].
///
/// While mounted it takes over [ErrorWidget.builder]; errors are still
/// reported through [FlutterError.onError] as usual.
class RecoveryBoundary extends StatefulWidget {
  const RecoveryBoundary({
    super.key,
    required this.onReload,
    required this.child,
  });

  final VoidCallback onReload;
  final Widget child;

  @override
  State<RecoveryBoundary> createState() => _RecoveryBoundaryState();
}

class _RecoveryBoundaryState extends State<RecoveryBoundary> {
  final ErrorWidgetBuilder _previousBuilder = ErrorWidget.builder;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    ErrorWidget.builder = _buildError;
  }

  @override
  void dispose() {
    if (ErrorWidget.builder == _buildError) {
      ErrorWidget.builder = _previousBuilder;
    }
    super.dispose();
  }

  Widget _buildError(FlutterErrorDetails details) =>
      _FailureSignal(fallback: _previousBuilder(details));

  void _fail() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  void _reload() {
    widget.onReload();
    setState(() => _failed = false);
  }

  @override
  Widget build(BuildContext context) => _failed
      ? RecoveryScreen(onReload: _reload)
      : _RecoveryScope(onFailure: _fail, child: widget.child);
}

class _RecoveryScope extends InheritedWidget {
  const _RecoveryScope({required this.onFailure, required super.child});

  final VoidCallback onFailure;

  @override
  bool updateShouldNotify(_RecoveryScope oldWidget) => false;
}

/// Stands in for a widget that failed to build. Inside a [RecoveryBoundary]
/// it draws nothing and asks the boundary to recover once the frame is
/// done; anywhere else it shows the usual error widget.
class _FailureSignal extends StatefulWidget {
  const _FailureSignal({required this.fallback});

  final Widget fallback;

  @override
  State<_FailureSignal> createState() => _FailureSignalState();
}

class _FailureSignalState extends State<_FailureSignal> {
  late final _RecoveryScope? _scope = context
      .getInheritedWidgetOfExactType<_RecoveryScope>();

  @override
  void initState() {
    super.initState();
    if (_scope case final scope?) {
      // The boundary can't rebuild in the middle of this frame's build.
      SchedulerBinding.instance.addPostFrameCallback((_) => scope.onFailure());
    }
  }

  @override
  Widget build(BuildContext context) =>
      _scope == null ? widget.fallback : const SizedBox.shrink();
}

/// The recovery screen (the legacy `ErrorBoundary` fallback): a basketball,
/// "A quick timeout" and a way back in.
class RecoveryScreen extends StatelessWidget {
  const RecoveryScreen({super.key, required this.onReload});

  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) => ScreenShell(
    children: [
      const TopBar(leading: Wordmark()),
      Semantics(
        container: true,
        liveRegion: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            HoopsLayout.gutter,
            HoopsLayout.dvh(context, 6),
            HoopsLayout.gutter,
            HoopsLayout.dvh(context, 1.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              // The icon sat on the baseline of a line of body text.
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: HoopsIconView(HoopsIcon.basketball, size: 42),
                ),
              ),
              const MonoText('A quick timeout'),
              DisplayText(
                'Let’s get\nback in play.',
                size: HoopsLayout.clampDvh(context, 44, 8, 64),
                header: true,
              ),
              Entrance(
                delay: const Duration(milliseconds: 300),
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: HoopsLayout.dvh(context, 2.2),
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Text(
                        'Something interrupted the app. Reload to try again. '
                        'Your saved game will stay on this device.',
                        style: HoopsType.body(
                          size: 14,
                          height: 1.55,
                          color: HoopsColors.ink2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PrimaryButton(
                label: 'Reload app',
                tone: ButtonTone.orange,
                onPressed: onReload,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

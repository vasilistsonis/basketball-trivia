import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/game/game_controller.dart';
import 'package:hoops_trivia/game/game_scope.dart';
import 'package:hoops_trivia/game/game_storage.dart';
import 'package:hoops_trivia/game/question_bank.dart';
import 'package:hoops_trivia/game/reducer.dart';

void main() {
  testWidgets('of() rebuilds on every change; read() does not subscribe', (
    tester,
  ) async {
    final controller = GameController(
      bank: QuestionBankClient(),
      storage: MemoryGameStorage(),
    );
    addTearDown(controller.dispose);
    var watching = 0;
    var reading = 0;
    GameController? found;
    await tester.pumpWidget(
      GameScope(
        controller: controller,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              Builder(
                builder: (context) {
                  watching += 1;
                  return Text(GameScope.of(context).state.phase.id);
                },
              ),
              Builder(
                builder: (context) {
                  reading += 1;
                  found = GameScope.read(context);
                  return const SizedBox();
                },
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('home'), findsOneWidget);
    expect(found, same(controller));

    controller.dispatch(const StartSetup());
    await tester.pump();
    expect(find.text('team-setup'), findsOneWidget);
    expect(watching, 2);
    expect(reading, 1);
  });

  testWidgets('of() without a GameScope fails with a clear error', (
    tester,
  ) async {
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          GameScope.of(context);
          return const SizedBox();
        },
      ),
    );
    expect(tester.takeException(), isA<FlutterError>());
  });
}

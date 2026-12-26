import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/main.dart';

void main() {
  testWidgets('opens the dialer and preserves the AI audio workspace', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    expect(find.text('CallMind'), findsOneWidget);
    expect(find.text('Keypad'), findsWidgets);
    expect(find.text('Enter number'), findsOneWidget);

    await tester.tap(find.text('AI Notes'));
    await tester.pumpAndSettle();

    expect(find.text('Your conversations.\nYour private memory.'), findsOneWidget);
    expect(find.text('New recording'), findsOneWidget);
    expect(find.text('Import audio'), findsOneWidget);
  });

  testWidgets('keypad appends digits to the dial field', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    await tester.tap(find.text('2').first);
    await tester.tap(find.text('5').first);
    await tester.pump();

    expect(find.text('25'), findsOneWidget);
  });
}

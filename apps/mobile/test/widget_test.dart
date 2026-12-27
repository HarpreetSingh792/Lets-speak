import 'package:flutter/widgets.dart' show EditableText, ListView;
import 'package:flutter/services.dart' show TextSelection;
import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/main.dart';

void main() {
  testWidgets('opens the dialer and preserves the AI audio workspace', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    expect(find.text('Keypad'), findsOneWidget);
    expect(find.text('Dial'), findsNothing);
    expect(find.text('CallMind'), findsNothing);
    expect(find.byTooltip('Search contacts'), findsOneWidget);
    expect(find.byType(EditableText), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('AI Notes'));
    // Recents and Contacts keep indeterminate loading indicators alive in the IndexedStack.
    // pumpAndSettle waits forever for those animations; advance the tab transition instead.
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Your conversations.\nYour private memory.'), findsOneWidget);
    expect(find.text('New recording'), findsOneWidget);

    // The audio workspace uses a lazy ListView, so Import audio may not
    // exist in the widget tree until the list is scrolled far enough.
    final audioList = find.byType(ListView);
    expect(audioList, findsOneWidget);
    await tester.drag(audioList, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Import audio'), findsOneWidget);
  });

  testWidgets('keypad appends digits to the dial field', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    await tester.tap(find.text('2').first);
    await tester.tap(find.text('5').first);
    await tester.pump();

    expect(find.text('25'), findsOneWidget);
  });

  testWidgets('backspace deletes the character before the cursor', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    await tester.tap(find.text('2').first);
    await tester.tap(find.text('5').first);
    await tester.tap(find.text('8').first);
    await tester.pump();

    final editable = tester.widget<EditableText>(find.byType(EditableText).first);
    editable.controller.selection = const TextSelection.collapsed(offset: 1);
    await tester.pump();

    await tester.tap(find.byTooltip('Tap to delete. Hold to clear all.'));
    await tester.pump();

    expect(find.text('58'), findsOneWidget);
  });
}

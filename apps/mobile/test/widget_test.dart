import 'package:flutter/widgets.dart' show EditableText, GestureDetector, ListView, Semantics;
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
    expect(find.byTooltip('Video call'), findsNothing);
    expect(find.byTooltip('Filter starred contacts'), findsNothing);
    expect(find.textContaining('Show all'), findsNothing);
    expect(find.byType(EditableText), findsOneWidget);

    await tester.tap(find.byTooltip('AI Notes'));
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
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    await tester.pumpWidget(const CallMindApp());

    await tester.tap(find.text('2').first);
    await tester.tap(find.text('5').first);
    await tester.tap(find.text('8').first);
    await tester.pump();

    final editable = tester.widget<EditableText>(find.byType(EditableText).first);
    editable.controller.selection = const TextSelection.collapsed(offset: 1);
    await tester.pump();

    await tester.tap(find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.onTap != null &&
          widget.onLongPress != null &&
          widget.child is Semantics &&
          (widget.child as Semantics).properties.label ==
              'Delete one digit. Hold to clear the entire number.',
    ));
    await tester.pump();

    expect(find.text('58'), findsOneWidget);
  });

  testWidgets('holding backspace clears the entire dial field', (tester) async {
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    await tester.pumpWidget(const CallMindApp());

    await tester.tap(find.text('8').first);
    await tester.tap(find.text('0').first);
    await tester.tap(find.text('5').first);
    await tester.pump();

    await tester.longPress(
      find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.onTap != null &&
          widget.onLongPress != null &&
          widget.child is Semantics &&
          (widget.child as Semantics).properties.label ==
              'Delete one digit. Hold to clear the entire number.',
    ),
    );
    await tester.pump();

    expect(find.text('805'), findsNothing);
    expect(
      find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.onTap != null &&
          widget.onLongPress != null &&
          widget.child is Semantics &&
          (widget.child as Semantics).properties.label ==
              'Delete one digit. Hold to clear the entire number.',
    ),
      findsNothing,
    );
  });
  testWidgets('long-pressing zero inserts a plus sign', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    await tester.longPress(find.text('0').first);
    await tester.pump();

    expect(
      tester.widget<EditableText>(find.byType(EditableText).first).controller.text,
      '+',
    );
  });

}

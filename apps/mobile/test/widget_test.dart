import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/main.dart';

void main() {
  testWidgets('shows the CallMind audio workspace', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    expect(find.text('CallMind'), findsOneWidget);
    expect(find.text('Your conversations.\\nYour private memory.'), findsOneWidget);
    expect(find.text('New recording'), findsOneWidget);
    expect(find.text('Import audio'), findsOneWidget);

    // The pipeline card is below the initial viewport in the ListView.
    await tester.scrollUntilVisible(
      find.text('Cloud AI pipeline'),
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cloud AI pipeline'), findsOneWidget);
  });
}

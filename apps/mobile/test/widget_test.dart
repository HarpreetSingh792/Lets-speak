import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/main.dart';

void main() {
  testWidgets('shows the CallMind audio workspace', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    expect(find.text('CallMind'), findsOneWidget);
    expect(find.text('Your conversations.\nYour private memory.'), findsOneWidget);
    expect(find.text('New recording'), findsOneWidget);
    expect(find.text('Import audio'), findsOneWidget);
    expect(find.text('On-device AI pipeline'), findsOneWidget);
  });
}

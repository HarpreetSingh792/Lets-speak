import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/main.dart';

void main() {
  testWidgets('shows the CallMind privacy-first landing screen', (tester) async {
    await tester.pumpWidget(const CallMindApp());

    expect(find.text('CallMind'), findsOneWidget);
    expect(find.text('Private by design'), findsOneWidget);
    expect(find.textContaining('required consent'), findsOneWidget);
  });
}

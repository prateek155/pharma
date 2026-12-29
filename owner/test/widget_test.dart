import 'package:flutter_test/flutter_test.dart';
import 'package:pharmahub_owner/main.dart';

void main() {
  testWidgets('Owner app boots cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const PharmaHubOwnerApp());
    expect(find.byType(PharmaHubOwnerApp), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}

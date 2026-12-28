import 'package:flutter_test/flutter_test.dart';
import 'package:pharmahub_super_admin/main.dart';

void main() {
  testWidgets('Super Admin app boots cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const PharmaHubSuperAdminApp());
    expect(find.byType(PharmaHubSuperAdminApp), findsOneWidget);
  });
}

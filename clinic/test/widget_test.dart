import 'package:flutter_test/flutter_test.dart';
import 'package:pharmahub_clinic/main.dart';

void main() {
  testWidgets('ClinicHub app boots cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const ClinicHubApp());
    expect(find.byType(ClinicHubApp), findsOneWidget);
    await tester.pump();
  });
}

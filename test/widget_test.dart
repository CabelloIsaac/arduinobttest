import 'package:flutter_test/flutter_test.dart';

import 'package:arduinobttest/main.dart';

void main() {
  testWidgets('Scan page renders', (WidgetTester tester) async {
    await tester.pumpWidget(const FeederApp());
    expect(find.text('Scan Devices'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';

import 'package:blueretro_controller/main.dart';

void main() {
  testWidgets('BlueRetroApp renders main port control screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BlueRetroApp());
    await tester.pump();

    expect(find.text('BlueRetro Control'), findsOneWidget);
    expect(find.text('Puerto 1'), findsOneWidget);
    expect(find.text('Puerto 4'), findsOneWidget);
  });
}

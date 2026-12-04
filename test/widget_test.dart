import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/main.dart';

void main() {
  testWidgets('FocusNFlow displays its welcome screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const FocusNFlowApp());

    expect(find.text('FocusNFlow'), findsOneWidget);
    expect(find.text('Plan smarter. Study together.'), findsOneWidget);
    expect(find.text('Smart Study Planner'), findsOneWidget);
    expect(find.text('Campus Collaboration'), findsOneWidget);
    expect(find.text('Focused Study Sessions'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';

void main() {
  testWidgets('an empty state can still be pulled to refresh', (tester) async {
    var refreshed = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RefreshableStateView(
            onRefresh: () async => refreshed++,
            child: const Text('Nothing here'),
          ),
        ),
      ),
    );

    await tester.drag(find.text('Nothing here'), const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(refreshed, 1);
  });
}

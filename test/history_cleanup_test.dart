import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/main.dart';

import 'widget_test.dart' as helpers;

void main() {
  testWidgets('opening history purges expired trash before reading a page', (
    tester,
  ) async {
    final store = helpers.FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    expect(store.purgeCalls, 1);
    expect(store.events.indexOf('purge'), isNonNegative);
    expect(
      store.events.indexOf('purge'),
      lessThan(store.events.indexOf('page')),
    );
  });
}

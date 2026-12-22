import 'package:flutter_test/flutter_test.dart';

import 'package:tutor1on1/ui/progress_display.dart';

void main() {
  test('server weighted progress is preserved', () {
    expect(
      resolveProgressDisplayPercent(
        lit: false,
        percent: 25,
      ),
      equals(25),
    );
  });

  test('surplus progress is capped in the tree', () {
    expect(
      resolveProgressDisplayPercent(
        lit: false,
        percent: 150,
      ),
      equals(100),
    );
  });

  test('medium weighted progress is preserved', () {
    expect(
      resolveProgressDisplayPercent(
        lit: false,
        percent: 50,
      ),
      equals(50),
    );
  });

  test('earned completion remains full even with a stale percentage', () {
    expect(
      resolveProgressDisplayPercent(
        lit: true,
        percent: 66,
      ),
      equals(100),
    );
  });
}

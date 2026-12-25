import 'package:flutter_test/flutter_test.dart';
import 'package:alasad_app/ui/widgets/waveform.dart';

void main() {
  test('bar heights stay in range and are stable per seed', () {
    final a = barsFor('abc', 40);
    expect(a.length, 40);
    expect(a.every((v) => v >= 0.18 && v <= 1), isTrue);
    expect(barsFor('abc', 40), a);
    expect(barsFor('abd', 40), isNot(a));
  });
}

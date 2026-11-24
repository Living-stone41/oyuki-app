import 'package:flutter_test/flutter_test.dart';
import 'package:oyuki/core/format.dart';

void main() {
  test('formats Naira amounts', () {
    expect(naira(12500), '₦12,500');
    expect(naira(1500.5), '₦1,500.50');
    expect(naira(0), '₦0');
  });
}

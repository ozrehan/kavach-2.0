import 'package:flutter_test/flutter_test.dart';
import 'package:kavach/services/local_check.dart';

void main() {
  test('offline check flags OTP fraud', () {
    final r = localCheck('OTP bhejo warna account band ho jayega', 'hi-IN');
    expect(r.verdict, 'FRAUD');
  });
  test('offline check safe advice is not fraud', () {
    final r = localCheck('OTP kisi ko mat do, bank kabhi nahi mangta', 'hi-IN');
    expect(r.verdict, 'SAFE');
  });
}

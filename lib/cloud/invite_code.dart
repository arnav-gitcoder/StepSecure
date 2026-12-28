import 'dart:math';

/// One-time codes that link a caregiver to a wearer.
class InviteCode {
  InviteCode._();

  /// No 0/O, 1/I/L: codes are read out over the phone.
  static const String alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const int length = 8;
  static const Duration lifetime = Duration(minutes: 15);

  static final Random _random = Random.secure();

  static String generate() => List.generate(
        length,
        (_) => alphabet[_random.nextInt(alphabet.length)],
      ).join();

  /// "abcd-efgh" and "ABCD EFGH" both become "ABCDEFGH". Null if it can't be
  /// a code.
  static String? normalize(String input) {
    final code = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    if (code.length != length) return null;
    if (code.split('').any((c) => !alphabet.contains(c))) return null;
    return code;
  }

  static String display(String code) =>
      '${code.substring(0, 4)} ${code.substring(4)}';
}

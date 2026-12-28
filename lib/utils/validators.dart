/// Reusable input validators. Each returns an error message, or null when the
/// value is valid (the shape `TextFormField.validator` expects).
class Validators {
  Validators._();

  static final RegExp _emailRule = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

  static bool isValidEmail(String? value) =>
      _emailRule.hasMatch((value ?? '').trim());

  static String? email(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Email is required';
    if (!_emailRule.hasMatch(trimmed)) return 'Enter a valid email address';
    return null;
  }

  static const String passwordHint =
      'At least 8 characters, with a number and a symbol';

  static String? newPassword(String? value) {
    final v = value ?? '';
    final strong = v.length >= 8 &&
        v.contains(RegExp(r'\d')) &&
        v.contains(RegExp(r'[^A-Za-z0-9\s]'));
    if (!strong) return passwordHint;
    if (v.contains(RegExp(r'\s'))) return "A password can't contain spaces";
    return null;
  }
}

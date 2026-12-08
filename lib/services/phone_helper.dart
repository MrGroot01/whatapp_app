import '../core/app_localization.dart';

class CountryCode {
  final String code;
  final String label;

  const CountryCode(this.code, this.label);
}

class PhoneHelper {
  static const String defaultCode = '+91';

  static const List<CountryCode> countries = [
    CountryCode('+91', '+91 IN'),
    CountryCode('+1', '+1 US/CA'),
    CountryCode('+44', '+44 UK'),
    CountryCode('+61', '+61 AU'),
    CountryCode('+971', '+971 UAE'),
  ];

  static String clean(String value) {
    return value.replaceAll(RegExp(r'[\s()\-]'), '');
  }

  static String? validateLocalized(AppLocalizations l, String? value) {
    final phone = clean(value ?? '');

    if (phone.isEmpty) return l.enterPhone;
    if (!RegExp(r'^[0-9]+$').hasMatch(phone)) return l.digitsOnly;
    if (phone.length < 6 || phone.length > 15) return l.invalidPhone;
    return null;
  }

  static String indexKey(String countryCode, String phone) {
    final codeDigits = countryCode.replaceAll(RegExp(r'[^0-9]'), '');
    return '$codeDigits${clean(phone)}';
  }

  static String display(String countryCode, String phone) {
    return '$countryCode $phone';
  }
}
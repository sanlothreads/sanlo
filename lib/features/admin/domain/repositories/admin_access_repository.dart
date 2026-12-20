import 'package:equatable/equatable.dart';

/// A matched admin record from the Firebase `admin` node.
class AdminAccount extends Equatable {
  const AdminAccount({required this.name, required this.mobile});

  /// Display name, e.g. "SANLO THREADS".
  final String name;

  /// Stored mobile number (E.164, e.g. "+917665773775").
  final String mobile;

  @override
  List<Object?> get props => [name, mobile];
}

/// Decides whether the signed-in user is a shop admin and, when they are,
/// returns the matching admin record.
///
/// A user is an admin when the `admin` node has an entry keyed by their
/// Firebase uid, or an entry whose `email` equals their Firebase-verified
/// email. Backed by the Firebase Realtime Database in production; a mock
/// implementation is used in tests.
abstract interface class AdminAccessRepository {
  /// Returns the matching [AdminAccount], or null when the user is not an
  /// admin. Pass only a Firebase-verified email as [verifiedEmail]: the
  /// profile email is user-editable and must never grant admin access.
  Future<AdminAccount?> lookupAdmin({String? uid, String? verifiedEmail});

  /// Convenience: true when [lookupAdmin] finds an admin record.
  Future<bool> isAdmin({String? uid, String? verifiedEmail});
}

/// Normalises a phone number to its last 10 digits for comparison, so
/// country-code and spacing differences do not matter
/// (e.g. "+91 76657 73775" and "7665773775" compare equal).
String normalizeMobile(String? mobile) {
  if (mobile == null) return '';
  final String digits = mobile.replaceAll(RegExp(r'\D'), '');
  if (digits.length <= 10) return digits;
  return digits.substring(digits.length - 10);
}

/// Normalises an email for comparison: trimmed and lower-cased.
String normalizeEmail(String? email) => (email ?? '').trim().toLowerCase();

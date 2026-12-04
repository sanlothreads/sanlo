import 'package:equatable/equatable.dart';

import '../../../../core/entities/gender.dart';

/// Sentinel used by [AuthUser.copyWith] to distinguish "leave unchanged" from
/// "set to null" for nullable fields (e.g. clearing an email or address).
const Object _unset = Object();

/// The currently signed-in user.
///
/// A [null] [id] denotes a guest: use the [AuthUser.guest] factory to create a
/// guest session where [isGuest] is `true` and all other fields are `null`.
class AuthUser extends Equatable {
  /// Backend identifier. `null` means this is a guest session.
  final String? id;

  /// Whether this user is a guest (no credentials).
  final bool isGuest;

  /// Mobile number (e.g. "+91..."), if known.
  final String? mobile;

  final String? firstName;
  final String? lastName;
  final String? email;
  final Gender? gender;

  /// Optional postal address the user can add/edit on their profile.
  final String? address;

  final String? createdAt;
  final String? lastAppOpened;
  final String? lastOtpLogin;

  /// The email address Firebase has verified for this session (Google sign-in,
  /// or an email/password account whose address was confirmed). Never persisted.
  /// Admin access is granted only from this value, because [email] on the
  /// profile is user-editable and [mobile] is no longer verified.
  final String? verifiedEmail;

  const AuthUser({
    this.id,
    this.isGuest = false,
    this.mobile,
    this.firstName,
    this.lastName,
    this.email,
    this.gender,
    this.address,
    this.createdAt,
    this.lastAppOpened,
    this.lastOtpLogin,
    this.verifiedEmail,
  });

  /// Creates a guest session: no id, [isGuest] is `true`, and no personal
  /// details.
  const AuthUser.guest()
    : id = null,
      isGuest = true,
      mobile = null,
      firstName = null,
      lastName = null,
      email = null,
      gender = null,
      address = null,
      createdAt = null,
      lastAppOpened = null,
      lastOtpLogin = null,
      verifiedEmail = null;

  /// Returns a copy with the given fields replaced.
  ///
  /// Nullable fields ([email], [address], [gender]) use a sentinel so omitting
  /// an argument leaves the current value, while passing `null` explicitly
  /// clears it — needed when a user removes their email or address while
  /// editing their profile.
  AuthUser copyWith({
    String? id,
    bool? isGuest,
    String? mobile,
    String? firstName,
    String? lastName,
    Object? email = _unset,
    Object? gender = _unset,
    Object? address = _unset,
    Object? createdAt = _unset,
    Object? lastAppOpened = _unset,
    Object? lastOtpLogin = _unset,
    Object? verifiedEmail = _unset,
  }) {
    return AuthUser(
      id: id ?? this.id,
      isGuest: isGuest ?? this.isGuest,
      mobile: mobile ?? this.mobile,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: identical(email, _unset) ? this.email : email as String?,
      gender: identical(gender, _unset) ? this.gender : gender as Gender?,
      address: identical(address, _unset) ? this.address : address as String?,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as String?,
      lastAppOpened: identical(lastAppOpened, _unset)
          ? this.lastAppOpened
          : lastAppOpened as String?,
      lastOtpLogin: identical(lastOtpLogin, _unset)
          ? this.lastOtpLogin
          : lastOtpLogin as String?,
      verifiedEmail: identical(verifiedEmail, _unset)
          ? this.verifiedEmail
          : verifiedEmail as String?,
    );
  }

  /// The key used to look this user up on the admin allow-list: the
  /// Firebase-verified email, or `null` when none (guests, unverified email
  /// accounts), in which case the user can never be an admin.
  String? get adminKey {
    final String? e = verifiedEmail?.trim();
    return (e == null || e.isEmpty) ? null : e;
  }

  @override
  List<Object?> get props => [
    id,
    isGuest,
    mobile,
    firstName,
    lastName,
    email,
    gender,
    address,
    createdAt,
    lastAppOpened,
    lastOtpLogin,
    verifiedEmail,
  ];
}

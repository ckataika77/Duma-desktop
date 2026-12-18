/// The signed-in account, exactly as `UserResource` returns it
/// (swivt-api `app/Http/Resources/Api/V1/UserResource.php`).
class User {
  const User({
    required this.id,
    required this.name,
    this.email,
    this.emailVerifiedAt,
    this.phone,
    this.phoneCountry,
    this.phoneVerifiedAt,
    this.hasPassword = false,
    this.hasVerifiedContact = false,
    this.roles = const [],
    this.linkedProviders = const [],
    this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        email: json['email'] as String?,
        emailVerifiedAt: _date(json['email_verified_at']),
        phone: json['phone'] as String?,
        phoneCountry: json['phone_country'] as String?,
        phoneVerifiedAt: _date(json['phone_verified_at']),
        hasPassword: json['has_password'] as bool? ?? false,
        hasVerifiedContact: json['has_verified_contact'] as bool? ?? false,
        roles: _strings(json['roles']),
        linkedProviders: _strings(json['linked_providers']),
        createdAt: _date(json['created_at']),
      );

  final int id;
  final String name;
  final String? email;
  final DateTime? emailVerifiedAt;
  final String? phone;
  final String? phoneCountry;
  final DateTime? phoneVerifiedAt;
  final bool hasPassword;
  final bool hasVerifiedContact;

  /// Platform (Spatie) role names, e.g. `restaurant_owner`, `restaurant_staff`.
  /// A member's role inside a restaurant comes from its membership instead.
  final List<String> roles;
  final List<String> linkedProviders;
  final DateTime? createdAt;

  /// Up to two initials for the avatar.
  String get initials {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  /// The contact to show under the name.
  String? get primaryContact => email ?? phone;

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  static List<String> _strings(Object? value) => value is List
      ? List.unmodifiable(value.whereType<String>())
      : const [];
}

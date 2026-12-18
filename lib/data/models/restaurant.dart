/// Restaurant workspace data, exactly as swivt-api returns it
/// (`app/Http/Resources/Api/V1/*Resource.php`).
library;

import 'restaurant_access.dart';

export 'menu.dart';
export 'restaurant_access.dart';

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

int? _int(Object? value) => value is num ? value.toInt() : null;

List<int> _ints(Object? value) =>
    value is List ? List.unmodifiable(value.whereType<num>().map((n) => n.toInt())) : const [];

/// Human label for a restaurant role (`RestaurantRole::ALL`).
String roleLabel(String role) => switch (role) {
      'owner' => 'Owner',
      'manager' => 'Manager',
      'cashier' => 'Cashier',
      'kitchen' => 'Kitchen',
      'dispatcher' => 'Dispatcher',
      _ => role.isEmpty ? role : role[0].toUpperCase() + role.substring(1),
    };

/// Sentence-case a status such as `active` or `pending_review`.
String statusLabel(String status) {
  final s = status.replaceAll('_', ' ').trim();
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// The signed-in user's membership in a restaurant (`my_membership`).
class Membership {
  Membership({
    required this.id,
    required this.role,
    this.branchIds = const [],
    List<String>? apiAbilities,
  }) : access =
            RestaurantAccess.resolve(role: role, apiAbilities: apiAbilities);

  factory Membership.fromJson(Map<String, dynamic> json) => Membership(
        id: (json['id'] as num).toInt(),
        role: json['role'] as String? ?? '',
        branchIds: _ints(json['branch_ids']),
        // Not sent by the API yet; used as soon as it is.
        apiAbilities: json['abilities'] is List
            ? (json['abilities'] as List).whereType<String>().toList()
            : null,
      );

  final int id;
  final String role;

  /// Empty means every branch.
  final List<int> branchIds;

  /// Navigation hints only; the backend authorizes every request.
  final RestaurantAccess access;

  bool get isOwner => role == 'owner';

  /// Whether this member may work at [branchId].
  bool coversBranch(int branchId) =>
      branchIds.isEmpty || branchIds.contains(branchId);
}

/// `RestaurantResource`.
class Restaurant {
  const Restaurant({
    required this.id,
    required this.name,
    this.slug,
    this.phone,
    this.email,
    this.status = '',
    this.description,
    this.currency,
    this.cuisines = const [],
    this.membership,
    this.createdAt,
  });

  factory Restaurant.fromJson(Map<String, dynamic> json) => Restaurant(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        slug: json['slug'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        status: json['status'] as String? ?? '',
        description: json['description'] as String?,
        currency: json['currency'] as String?,
        cuisines: json['cuisines'] is List
            ? List.unmodifiable((json['cuisines'] as List)
                .whereType<Map<String, dynamic>>()
                .map((c) => c['name'])
                .whereType<String>())
            : const [],
        membership: json['my_membership'] is Map<String, dynamic>
            ? Membership.fromJson(json['my_membership'] as Map<String, dynamic>)
            : null,
        createdAt: _date(json['created_at']),
      );

  final int id;
  final String name;
  final String? slug;
  final String? phone;
  final String? email;
  final String status;
  final String? description;
  /// ISO code; null until the owner sets it.
  final String? currency;
  final List<String> cuisines;
  final Membership? membership;
  final DateTime? createdAt;
}

/// `RestaurantBranchResource`.
class Branch {
  const Branch({
    required this.id,
    required this.name,
    this.address,
    this.city,
    this.phone,
    this.timezone,
    this.hasCoordinates = false,
    this.isActive = false,
  });

  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        address: json['address'] as String?,
        city: json['city'] as String?,
        phone: json['phone'] as String?,
        timezone: json['timezone'] as String?,
        hasCoordinates: json['has_coordinates'] as bool? ?? false,
        isActive: json['is_active'] as bool? ?? false,
      );

  final int id;
  final String name;
  final String? address;
  final String? city;
  final String? phone;
  final String? timezone;
  final bool hasCoordinates;
  final bool isActive;

  /// Address and city on one line, whichever are set.
  String get location =>
      [address, city].whereType<String>().where((s) => s.trim().isNotEmpty).join(', ');
}

/// `OrganisationMemberResource`.
class TeamMember {
  const TeamMember({
    required this.id,
    required this.userId,
    required this.name,
    required this.role,
    required this.status,
    this.branchIds = const [],
    this.joinedAt,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return TeamMember(
      id: (json['id'] as num).toInt(),
      userId: _int(user['id']) ?? 0,
      name: user['name'] as String? ?? 'Unknown member',
      role: json['role'] as String? ?? '',
      status: json['status'] as String? ?? '',
      branchIds: _ints(json['branch_ids']),
      joinedAt: _date(json['joined_at']),
    );
  }

  final int id;
  final int userId;
  final String name;
  final String role;
  final String status;
  final List<int> branchIds;
  final DateTime? joinedAt;

  String get initials {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}

/// `OrganisationInvitationResource`.
class Invitation {
  const Invitation({
    required this.id,
    required this.target,
    required this.role,
    required this.status,
    this.expiresAt,
  });

  factory Invitation.fromJson(Map<String, dynamic> json) => Invitation(
        id: (json['id'] as num).toInt(),
        target: json['target'] as String? ?? '',
        role: json['role'] as String? ?? '',
        status: json['status'] as String? ?? '',
        expiresAt: _date(json['expires_at']),
      );

  final int id;
  final String target;
  final String role;

  /// `pending`, `accepted`, `revoked` or `expired`.
  final String status;
  final DateTime? expiresAt;
}

/// The restaurant's team, as far as the signed-in member may see it.
class Team {
  const Team({required this.members, required this.invitations});
  final List<TeamMember> members;
  final List<Invitation> invitations;
}

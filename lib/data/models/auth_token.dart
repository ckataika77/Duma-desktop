/// A Sanctum bearer token, as `IssuedTokenResource` returns it
/// (`data.token` of `POST /auth/login`): `access_token`, `token_type`,
/// `expires_at`. The same keys are used when it is stored on this device.
class AuthToken {
  const AuthToken({
    required this.accessToken,
    this.tokenType = 'Bearer',
    this.expiresAt,
  });

  factory AuthToken.fromJson(Map<String, dynamic> json) {
    final accessToken = json['access_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw const FormatException('access_token is missing');
    }
    final expiresAt = json['expires_at'];
    return AuthToken(
      accessToken: accessToken,
      tokenType: json['token_type'] as String? ?? 'Bearer',
      expiresAt: expiresAt is String ? DateTime.tryParse(expiresAt) : null,
    );
  }

  final String accessToken;
  final String tokenType;

  /// UTC expiry. Null means the server set no expiry.
  final DateTime? expiresAt;

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !now.toUtc().isBefore(expiresAt!.toUtc());

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'token_type': tokenType,
        'expires_at': expiresAt?.toUtc().toIso8601String(),
      };

  /// Never prints the secret.
  @override
  String toString() => 'AuthToken($tokenType, expires: $expiresAt)';
}

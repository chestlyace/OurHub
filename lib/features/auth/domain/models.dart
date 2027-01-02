class Couple {
  const Couple({
    required this.id,
    required this.inviteCode,
    required this.accentColor,
    required this.createdAt,
  });

  final int id;
  final String inviteCode;
  final String accentColor;
  final DateTime createdAt;

  factory Couple.fromJson(Map<String, dynamic> json) {
    return Couple(
      id: json['id'] as int,
      inviteCode: json['invite_code'] as String,
      accentColor: json['accent_color'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class OurUser {
  const OurUser({
    required this.id,
    required this.name,
    required this.role,
    this.favoriteColor,
    this.photo,
    this.about,
  });

  final int id;
  final String name;
  final String role;
  final String? favoriteColor;

  /// Like the photos of the chat, see `MediaStore`.
  final String? photo;
  final String? about;

  factory OurUser.fromJson(Map<String, dynamic> json) {
    return OurUser(
      id: json['id'] as int,
      name: json['name'] as String,
      role: json['role'] as String,
      favoriteColor: json['favorite_color'] as String?,
      photo: json['photo_ref'] as String?,
      about: json['about'] as String?,
    );
  }
}

class CoupleWithUser {
  const CoupleWithUser({
    required this.couple,
    required this.user,
    this.partner,
    this.hasRecoveryCode = true,
  });

  final Couple couple;
  final OurUser user;
  final OurUser? partner;

  /// False for accounts from before there were recovery codes.
  final bool hasRecoveryCode;

  factory CoupleWithUser.fromJson(Map<String, dynamic> json) {
    return CoupleWithUser(
      couple: Couple.fromJson(Map<String, dynamic>.from(json['couple'] as Map)),
      user: OurUser.fromJson(Map<String, dynamic>.from(json['user'] as Map)),
      partner: json['partner'] == null
          ? null
          : OurUser.fromJson(Map<String, dynamic>.from(json['partner'] as Map)),
      hasRecoveryCode: json['has_recovery_code'] as bool? ?? true,
    );
  }
}

class TokenResponse {
  const TokenResponse({
    required this.userId,
    required this.accessToken,
    required this.refreshToken,
    this.recoveryCode,
  });

  final int userId;
  final String accessToken;
  final String refreshToken;

  /// Only after signing up or choosing a new password with the last one.
  final String? recoveryCode;

  factory TokenResponse.fromJson(Map<String, dynamic> json) {
    return TokenResponse(
      userId: json['user_id'] as int,
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      recoveryCode: json['recovery_code'] as String?,
    );
  }
}

class RefreshTokenResponse {
  const RefreshTokenResponse({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;

  factory RefreshTokenResponse.fromJson(Map<String, dynamic> json) {
    return RefreshTokenResponse(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
    );
  }
}

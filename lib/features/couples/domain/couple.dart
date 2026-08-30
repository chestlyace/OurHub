import 'package:ourhub/core/models/uuid.dart';

/// Domain entity for a couple account.
class Couple {
  const Couple({
    required this.id,
    required this.inviteCode,
    required this.accentColor,
    required this.pinHash,
  });

  final String id;
  final String inviteCode;
  final String accentColor;
  final String pinHash;

  Couple copyWith({
    String? id,
    String? inviteCode,
    String? accentColor,
    String? pinHash,
  }) =>
      Couple(
        id: id ?? this.id,
        inviteCode: inviteCode ?? this.inviteCode,
        accentColor: accentColor ?? this.accentColor,
        pinHash: pinHash ?? this.pinHash,
      );
}

/// DTO: (de)serialization of [Couple] to/from the backend JSON.
class CoupleModel {
  const CoupleModel._();

  static Couple fromJson(Map<String, dynamic> json) => Couple(
        id: json['id'] as String,
        inviteCode: json['invite_code'] as String,
        accentColor: json['accent_color'] as String,
        pinHash: json['pin_hash'] as String,
      );

  static Map<String, dynamic> toJson(Couple c) => {
        'id': c.id,
        'invite_code': c.inviteCode,
        'accent_color': c.accentColor,
        'pin_hash': c.pinHash,
      };

  static Map<String, dynamic> createJson({
    required String inviteCode,
    required String accentColor,
    required String pinHash,
  }) =>
      {
        'id': newUuid(),
        'invite_code': inviteCode,
        'accent_color': accentColor,
        'pin_hash': pinHash,
      };
}

import 'package:ourhub/core/models/uuid.dart';
/// Domain entity for a user within a couple.
class User {
  const User({
    required this.id,
    required this.coupleId,
    required this.name,
    this.favoriteColor,
    required this.role,
  });

  final String id;
  final String coupleId;
  final String name;
  final String? favoriteColor;
  final String role;
}

/// DTO for [User].
class UserModel {
  const UserModel._();

  static User fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as String,
        coupleId: json['couple_id'] as String,
        name: json['name'] as String,
        favoriteColor: json['favorite_color'] as String?,
        role: json['role'] as String,
      );

  static Map<String, dynamic> toJson(User u) => {
        'id': u.id,
        'couple_id': u.coupleId,
        'name': u.name,
        'favorite_color': u.favoriteColor,
        'role': u.role,
      };

  static Map<String, dynamic> createJson({
    required String coupleId,
    required String name,
    required String role,
    String? favoriteColor,
  }) =>
      {
        'id': newUuid(),
        'couple_id': coupleId,
        'name': name,
        'favorite_color': favoriteColor,
        'role': role,
      };
}

/// Couche DOMAIN — entité métier. Aucun import Flutter ni Dio ici (F1).
library;

import 'package:equatable/equatable.dart';

enum UserRole { teacher, student }

class User extends Equatable {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.role,
  });

  final String id;
  final String email;
  final String displayName;
  final UserRole role;

  bool get isTeacher => role == UserRole.teacher;

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: json['displayName'] as String? ?? '',
    role: UserRole.values.firstWhere(
      (r) => r.name == json['role'],
      orElse: () => UserRole.student,
    ),
  );

  @override
  List<Object?> get props => [id, email, displayName, role];
}

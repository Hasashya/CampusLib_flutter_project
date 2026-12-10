import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const _apiBaseUrl = String.fromEnvironment(
  'LIBRARY_API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8001',
);

class BackendIdentity {
  final String accessToken;
  final int userId;
  final String fullName;
  final String email;
  final String role;
  final bool isActive;
  final bool isOwner;
  final String? profilePhotoFileId;

  const BackendIdentity({
    required this.accessToken,
    required this.userId,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    required this.isOwner,
    required this.profilePhotoFileId,
  });

  factory BackendIdentity.fromLoginJson(Map<String, dynamic> json) {
    final user = json['user'];
    if (user is! Map<String, dynamic> ||
        json['access_token'] is! String ||
        user['user_id'] is! int ||
        user['full_name'] is! String ||
        user['email'] is! String ||
        user['role'] is! String ||
        user['is_active'] is! bool ||
        user['is_owner'] is! bool) {
      throw const BackendAuthException(
        'The backend returned an invalid login response.',
      );
    }

    return BackendIdentity(
      accessToken: json['access_token'] as String,
      userId: user['user_id'] as int,
      fullName: user['full_name'] as String,
      email: user['email'] as String,
      role: user['role'] as String,
      isActive: user['is_active'] as bool,
      isOwner: user['is_owner'] as bool,
      profilePhotoFileId: user['profile_photo_file_id'] as String?,
    );
  }

  factory BackendIdentity.fromProfileJson(
    Map<String, dynamic> json, {
    required String accessToken,
  }) {
    if (json['user_id'] is! int ||
        json['full_name'] is! String ||
        json['email'] is! String ||
        json['role'] is! String ||
        json['is_active'] is! bool ||
        json['is_owner'] is! bool) {
      throw const BackendAuthException(
        'The backend returned an invalid profile response.',
      );
    }

    return BackendIdentity(
      accessToken: accessToken,
      userId: json['user_id'] as int,
      fullName: json['full_name'] as String,
      email: json['email'] as String,
      role: json['role'] as String,
      isActive: json['is_active'] as bool,
      isOwner: json['is_owner'] as bool,
      profilePhotoFileId: json['profile_photo_file_id'] as String?,
    );
  }
}

class BackendAuthException implements Exception {
  final String message;
  final int? statusCode;

  const BackendAuthException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class BackendAuth {
  final http.Client _client;

  BackendAuth({http.Client? client}) : _client = client ?? http.Client();

  Future<void> register({
    required String fullName,
    required String email,
    required String password,
    required String accountType,
  }) async {
    final response = await _send(
      () => _client.post(
        Uri.parse('$_apiBaseUrl/auth/register'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'full_name': fullName,
          'email': email,
          'password': password,
          'account_type': accountType,
        }),
      ),
    );
    if (response.statusCode != 201) {
      throw BackendAuthException(
        _errorMessage(
          _decodeResponse(response),
          'Account registration failed.',
        ),
        statusCode: response.statusCode,
      );
    }
    _decodeResponse(response);
  }

  Future<void> createPasswordRecoveryRequest(String email) async {
    final response = await _send(
      () => _client.post(
        Uri.parse('$_apiBaseUrl/auth/password-recovery-requests'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      ),
    );
    final json = _decodeResponse(response);
    if (response.statusCode != 202) {
      throw BackendAuthException(
        _errorMessage(json, 'Could not submit the recovery request.'),
        statusCode: response.statusCode,
      );
    }
  }

  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    final response = await _send(
      () => _client.post(
        Uri.parse('$_apiBaseUrl/auth/reset-password'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'reset_token': resetToken,
          'new_password': newPassword,
        }),
      ),
    );
    final json = _decodeResponse(response);
    if (response.statusCode != 200) {
      throw BackendAuthException(
        _errorMessage(json, 'Password reset failed.'),
        statusCode: response.statusCode,
      );
    }
  }

  Future<BackendIdentity> login(String email, String password) async {
    final response = await _send(
      () => _client.post(
        Uri.parse('$_apiBaseUrl/auth/login'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      ),
    );
    final json = _decodeResponse(response);
    if (response.statusCode != 200) {
      throw BackendAuthException(
        _errorMessage(json, 'Login failed.'),
        statusCode: response.statusCode,
      );
    }
    return BackendIdentity.fromLoginJson(json);
  }

  Future<BackendIdentity> currentUser(String accessToken) async {
    final response = await _send(
      () => _client.get(
        Uri.parse('$_apiBaseUrl/auth/me'),
        headers: {'Authorization': 'Bearer $accessToken'},
      ),
    );
    final json = _decodeResponse(response);
    if (response.statusCode != 200) {
      throw BackendAuthException(
        _errorMessage(json, 'Could not verify the signed-in account.'),
        statusCode: response.statusCode,
      );
    }
    return BackendIdentity.fromProfileJson(json, accessToken: accessToken);
  }

  Future<void> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _send(
      () => _client.post(
        Uri.parse('$_apiBaseUrl/auth/change-password'),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      ),
    );
    if (response.statusCode != 200) {
      throw BackendAuthException(
        _errorMessage(_decodeResponse(response), 'Password change failed.'),
        statusCode: response.statusCode,
      );
    }
  }

  void close() => _client.close();

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 10));
    } on http.ClientException {
      throw const BackendAuthException(
        'Could not reach the library backend. Start it and try again.',
      );
    } on TimeoutException {
      throw const BackendAuthException(
        'The library backend did not respond in time. Try again.',
      );
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      throw const BackendAuthException(
        'The backend returned an unreadable response.',
      );
    }
    throw const BackendAuthException(
      'The backend returned an invalid response.',
    );
  }

  String _errorMessage(Map<String, dynamic> response, String fallback) {
    final detail = response['detail'];
    return detail is String ? detail : fallback;
  }
}

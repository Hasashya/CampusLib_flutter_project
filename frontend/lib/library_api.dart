import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

const libraryApiBaseUrl = String.fromEnvironment(
  'LIBRARY_API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8001',
);

class LibraryApiException implements Exception {
  final String message;
  final int? statusCode;

  const LibraryApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class LibraryApi {
  final http.Client _client;

  LibraryApi({http.Client? client}) : _client = client ?? http.Client();

  Future<dynamic> get(
    String path, {
    required String accessToken,
    Map<String, String>? query,
  }) {
    return request('GET', path, accessToken: accessToken, query: query);
  }

  Future<dynamic> post(
    String path, {
    required String accessToken,
    Object? body,
  }) {
    return request('POST', path, accessToken: accessToken, body: body);
  }

  Future<dynamic> put(
    String path, {
    required String accessToken,
    Object? body,
  }) {
    return request('PUT', path, accessToken: accessToken, body: body);
  }

  Future<dynamic> patch(
    String path, {
    required String accessToken,
    Object? body,
  }) {
    return request('PATCH', path, accessToken: accessToken, body: body);
  }

  Future<dynamic> delete(String path, {required String accessToken}) {
    return request('DELETE', path, accessToken: accessToken);
  }

  Future<dynamic> request(
    String method,
    String path, {
    required String accessToken,
    Map<String, String>? query,
    Object? body,
  }) async {
    final uri = Uri.parse(
      '$libraryApiBaseUrl$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final headers = <String, String>{
      'Authorization': 'Bearer $accessToken',
      if (body != null) 'Content-Type': 'application/json',
    };
    final encodedBody = body == null ? null : jsonEncode(body);

    late final http.Response response;
    try {
      final future = switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'POST' => _client.post(uri, headers: headers, body: encodedBody),
        'PUT' => _client.put(uri, headers: headers, body: encodedBody),
        'PATCH' => _client.patch(uri, headers: headers, body: encodedBody),
        'DELETE' => _client.delete(uri, headers: headers),
        _ => throw ArgumentError.value(
          method,
          'method',
          'Unsupported HTTP method',
        ),
      };
      response = await future.timeout(const Duration(seconds: 20));
    } on http.ClientException {
      throw const LibraryApiException(
        'Could not reach the library backend. Check the connection and try again.',
      );
    } on TimeoutException {
      throw const LibraryApiException(
        'The library backend did not respond in time. Try again.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LibraryApiException(
        _errorMessage(response.body, 'The library request failed.'),
        statusCode: response.statusCode,
      );
    }
    if (response.bodyBytes.isEmpty) return null;
    return _decode(response.bodyBytes);
  }

  Future<Map<String, dynamic>> uploadFile(
    String path, {
    required String accessToken,
    required Uint8List bytes,
    required String filename,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$libraryApiBaseUrl$path'),
    )..headers['Authorization'] = 'Bearer $accessToken';
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );

    late final http.StreamedResponse streamed;
    try {
      streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));
    } on http.ClientException {
      throw const LibraryApiException(
        'Could not reach the library backend. Check the connection and try again.',
      );
    } on TimeoutException {
      throw const LibraryApiException(
        'The file upload timed out. Try again with a smaller file.',
      );
    }
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LibraryApiException(
        _errorMessage(response.body, 'The file could not be uploaded.'),
        statusCode: response.statusCode,
      );
    }
    final payload = _decode(response.bodyBytes);
    if (payload is! Map<String, dynamic>) {
      throw const LibraryApiException(
        'The backend returned an invalid file response.',
      );
    }
    return payload;
  }

  Future<Uint8List> downloadFile(
    String fileId, {
    required String accessToken,
  }) async {
    final uri = Uri.parse(
      '$libraryApiBaseUrl/files/${Uri.encodeComponent(fileId)}',
    );
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 60));
    } on http.ClientException {
      throw const LibraryApiException(
        'Could not reach the library backend. Check the connection and try again.',
      );
    } on TimeoutException {
      throw const LibraryApiException(
        'The file download timed out. Try again.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LibraryApiException(
        _errorMessage(response.body, 'The file could not be downloaded.'),
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  Uri fileUri(String fileId) =>
      Uri.parse('$libraryApiBaseUrl/files/${Uri.encodeComponent(fileId)}');

  void close() => _client.close();

  dynamic _decode(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const LibraryApiException(
        'The backend returned an unreadable response.',
      );
    }
  }

  String _errorMessage(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String) return detail;
        if (detail is List) {
          final messages = detail
              .whereType<Map<String, dynamic>>()
              .map((item) => item['msg'])
              .whereType<String>()
              .toList();
          if (messages.isNotEmpty) return messages.join(' ');
        }
      }
    } on FormatException {
      return fallback;
    }
    return fallback;
  }
}

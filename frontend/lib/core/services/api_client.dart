import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../constants/api_constants.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String errorCode;

  ApiException({
    required this.statusCode,
    required this.message,
    this.errorCode = 'api_error',
  });

  @override
  String toString() => 'ApiException($statusCode, $errorCode): $message';
}

/// REST & SSE streaming API client communicating with the FastAPI backend.
class ApiClient {
  String baseUrl;
  String? _token;
  final http.Client _client;

  ApiClient({
    String? baseUrl,
    http.Client? client,
  })  : baseUrl = baseUrl ?? ApiConstants.defaultBaseUrl,
        _client = client ?? http.Client();

  void setToken(String? token) {
    _token = token;
  }

  String? get token => _token;

  Map<String, String> _headers({bool jsonBody = true}) {
    final headers = <String, String>{};
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final raw = '$cleanBase$path';
    return Uri.parse(raw).replace(queryParameters: query);
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final resp = await _client
        .get(_uri(path, query), headers: _headers(jsonBody: false))
        .timeout(const Duration(seconds: 30));
    return _handleResponse(resp);
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) async {
    final resp = await _client
        .post(
          _uri(path),
          headers: _headers(),
          body: jsonEncode(body ?? <String, dynamic>{}),
        )
        .timeout(const Duration(seconds: 45));
    return _handleResponse(resp);
  }

  /// Streams Server-Sent Events (`data: {...}`) from a POST SSE endpoint.
  Stream<Map<String, dynamic>> postSse(
    String path, {
    Map<String, dynamic>? body,
  }) async* {
    final req = http.Request('POST', _uri(path));
    req.headers.addAll(_headers());
    req.headers['Accept'] = 'text/event-stream';
    req.body = jsonEncode(body ?? <String, dynamic>{});

    final streamed = await _client.send(req).timeout(const Duration(seconds: 45));
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      final raw = await streamed.stream.bytesToString();
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        throw ApiException(
          statusCode: streamed.statusCode,
          message: (decoded['message'] ?? decoded['detail'] ?? 'Stream failed').toString(),
          errorCode: decoded['error']?.toString() ?? 'api_error',
        );
      } catch (e) {
        if (e is ApiException) rethrow;
        throw ApiException(statusCode: streamed.statusCode, message: raw);
      }
    }

    var buffer = '';
    await for (final chunk in streamed.stream.transform(utf8.decoder)) {
      buffer += chunk;
      final lines = buffer.split('\n');
      buffer = lines.removeLast();
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.startsWith('data:')) {
          final payload = trimmed.substring(5).trim();
          if (payload.isEmpty) continue;
          final decoded = jsonDecode(payload);
          if (decoded is Map<String, dynamic>) {
            yield decoded;
          }
        }
      }
    }
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) async {
    final resp = await _client
        .patch(
          _uri(path),
          headers: _headers(),
          body: jsonEncode(body ?? <String, dynamic>{}),
        )
        .timeout(const Duration(seconds: 30));
    return _handleResponse(resp);
  }

  Future<void> delete(String path) async {
    final resp = await _client
        .delete(_uri(path), headers: _headers(jsonBody: false))
        .timeout(const Duration(seconds: 30));
    _handleResponse(resp);
  }

  Future<dynamic> uploadBytes(
    String path, {
    required String fieldName,
    required String filename,
    required Uint8List bytes,
    Map<String, String>? fields,
  }) async {
    final req = http.MultipartRequest('POST', _uri(path));
    if (_token != null && _token!.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $_token';
    }
    if (fields != null) {
      req.fields.addAll(fields);
    }
    req.files.add(
      http.MultipartFile.fromBytes(fieldName, bytes, filename: filename),
    );
    final streamed = await _client.send(req).timeout(const Duration(seconds: 60));
    final resp = await http.Response.fromStream(streamed);
    return _handleResponse(resp);
  }

  dynamic _handleResponse(http.Response resp) {
    if (resp.statusCode == 204 || resp.body.isEmpty) {
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return null;
      }
      throw ApiException(
        statusCode: resp.statusCode,
        message: 'Request failed (${resp.statusCode})',
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(resp.body);
    } catch (_) {
      decoded = resp.body;
    }

    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return decoded;
    }

    if (decoded is Map<String, dynamic>) {
      final msg = decoded['message'] ?? decoded['detail'] ?? 'Request failed';
      final code = decoded['error']?.toString() ?? 'api_error';
      throw ApiException(
        statusCode: resp.statusCode,
        message: msg.toString(),
        errorCode: code,
      );
    }
    throw ApiException(
      statusCode: resp.statusCode,
      message: decoded.toString(),
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4000',
  );
  static String get baseUrl =>
      _rawBaseUrl.replaceAll(RegExp(r'/+$'), '');
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class OwnerApiClient {
  OwnerApiClient._();
  static final OwnerApiClient instance = OwnerApiClient._();

  static const _tokenKey = 'pharmahub_owner_jwt';
  String? _token;
  String? get token => _token;

  Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  Future<void> setToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null) {
      await prefs.remove(_tokenKey);
    } else {
      await prefs.setString(_tokenKey, token);
    }
  }

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>> _handle(http.Response res) async {
    Map<String, dynamic> body = {};
    if (res.body.isNotEmpty) {
      try {
        body = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {}
    }
    if (res.statusCode >= 400) {
      throw ApiException(
        body['error']?.toString() ?? 'Request failed (${res.statusCode})',
        statusCode: res.statusCode,
        code: body['code']?.toString(),
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final res = await http.get(Uri.parse('${ApiConfig.baseUrl}$path'), headers: _headers());
    return _handle(res);
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> payload) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> payload) async {
    final res = await http.put(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final res = await http.delete(Uri.parse('${ApiConfig.baseUrl}$path'), headers: _headers());
    return _handle(res);
  }

  /// Uploads an image from Web or Mobile to the backend encrypted .webp Firestore vault.
  Future<Map<String, dynamic>> uploadEncryptedDocument({
    required Uint8List bytes,
    required String filename,
    required String category,
    String mimeType = 'image/jpeg',
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/documents/upload');
    final request = http.MultipartRequest('POST', uri);
    if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
    request.fields['category'] = category;

    final parts = mimeType.split('/');
    request.files.add(http.MultipartFile.fromBytes(
      'file',
      bytes,
      filename: filename,
      contentType: MediaType(parts[0], parts.length > 1 ? parts[1] : 'jpeg'),
    ));

    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    return _handle(res);
  }
}

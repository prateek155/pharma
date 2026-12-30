import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ClinicApiConfig {
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4000',
  );
  static String get baseUrl => _rawBaseUrl.replaceAll(RegExp(r'/+$'), '');
}

class ClinicApiException implements Exception {
  ClinicApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class ClinicApiClient {
  ClinicApiClient._();
  static final ClinicApiClient instance = ClinicApiClient._();

  // Separate storage key so it NEVER shares JWT with Pharmacy Owner or Admin!
  static const _tokenKey = 'clinichub_owner_jwt';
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
      throw ClinicApiException(
        body['error']?.toString() ?? 'Request failed (${res.statusCode})',
        statusCode: res.statusCode,
        code: body['code']?.toString(),
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final res = await http.get(
      Uri.parse('${ClinicApiConfig.baseUrl}$path'),
      headers: _headers(),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> payload) async {
    final res = await http.post(
      Uri.parse('${ClinicApiConfig.baseUrl}$path'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> payload) async {
    final res = await http.put(
      Uri.parse('${ClinicApiConfig.baseUrl}$path'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> payload) async {
    final res = await http.patch(
      Uri.parse('${ClinicApiConfig.baseUrl}$path'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final res = await http.delete(
      Uri.parse('${ClinicApiConfig.baseUrl}$path'),
      headers: _headers(),
    );
    return _handle(res);
  }
}

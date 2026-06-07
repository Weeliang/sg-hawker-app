import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';

class ApiKeyService {
  static final ApiKeyService instance = ApiKeyService._();
  ApiKeyService._();

  static const _keyPref = 'contributor_api_key';
  static const _emailPref = 'contributor_email';

  Future<String?> getStoredKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyPref);
  }

  Future<String?> getStoredEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_emailPref);
  }

  Future<({String apiKey, String message})> register(String email) async {
    final uri = Uri.parse('${Config.baseUrl}/keys/register');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'email': email.trim()}),
    ).timeout(const Duration(seconds: 15));

    final body = json.decode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = body['data'] as Map<String, dynamic>;
      final key = data['api_key'] as String;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyPref, key);
      await prefs.setString(_emailPref, email.trim());
      return (apiKey: key, message: data['message'] as String? ?? 'Registered!');
    }

    final detail = (body['detail'] as String?) ?? 'Registration failed';
    throw ApiKeyException(response.statusCode, detail);
  }

  Future<void> clearKey() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyPref);
    await prefs.remove(_emailPref);
  }
}

class ApiKeyException implements Exception {
  final int statusCode;
  final String detail;
  ApiKeyException(this.statusCode, this.detail);

  @override
  String toString() => detail;
}

import 'dart:convert';

import 'package:android_id/android_id.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';

/// Talks to the Creator Ai server, which holds the fal.ai key and the credit balance.
/// The AI key never ships inside the app.
class Api {
  static const _base = 'https://project--b49a4d42-6ca0-45f4-85b3-3d31d1f10fb3.lovable.app/api/public/app';
  static String? _deviceId;

  static Future<Map<String, String>> _headers() async {
    final token = await AuthService.user?.getIdToken();
    if (token == null) throw const ApiError('Please sign in again.');
    try {
      _deviceId ??= await const AndroidId().getId();
    } catch (_) {}
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      if (_deviceId != null) 'x-device-id': _deviceId!,
    };
  }

  static Future<Map<String, dynamic>> _send(Future<http.Response> Function(Map<String, String>) call) async {
    late http.Response res;
    try {
      res = await call(await _headers()).timeout(const Duration(seconds: 60));
    } on ApiError {
      rethrow;
    } catch (_) {
      throw const ApiError('No internet connection.');
    }
    Map<String, dynamic> body;
    try {
      body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    } catch (_) {
      throw ApiError('Server error (${res.statusCode}). Please try again.');
    }
    if (res.statusCode >= 400) {
      throw ApiError(body['error']?.toString() ?? 'Something went wrong.',
          code: body['code']?.toString(), credits: body['credits'] as int?);
    }
    return body;
  }

  static Future<Map<String, dynamic>> me() => _send((h) => http.get(Uri.parse('$_base/me'), headers: h));

  static Future<Map<String, dynamic>> generate(Map<String, dynamic> body) =>
      _send((h) => http.post(Uri.parse('$_base/generate'), headers: h, body: jsonEncode(body)));

  static Future<Map<String, dynamic>> generation(String id) =>
      _send((h) => http.get(Uri.parse('$_base/generation?id=$id'), headers: h));

  static Future<Map<String, dynamic>> chat(List<Map<String, dynamic>> messages) =>
      _send((h) => http.post(Uri.parse('$_base/chat'), headers: h, body: jsonEncode({'messages': messages})));

  static Future<Map<String, dynamic>> purchase(String productId, String token) => _send((h) => http.post(
        Uri.parse('$_base/purchase'),
        headers: h,
        body: jsonEncode({'productId': productId, 'purchaseToken': token}),
      ));
}

class ApiError implements Exception {
  const ApiError(this.message, {this.code, this.credits});
  final String message;
  final String? code;
  final int? credits;
  @override
  String toString() => message;
}

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'voice_recorder.dart';

/// Where the backend runs by default.
/// Browser: the same computer. Android emulator: 10.0.2.2 is the host computer.
/// A real phone needs the computer's address on the same Wi-Fi, typed on the sign-in screen.
String defaultBaseUrl() => kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

String friendlyError(Object error) {
  if (error is ApiException) return error.message;
  return 'Cannot reach the server. Check the address and that the service is running.';
}

class ApiClient {
  ApiClient({required this.baseUrl});

  String baseUrl;
  String? token;
  String? role;

  static const _json = {'Content-Type': 'application/json'};

  Map<String, String> get _auth => token == null ? {} : {'Authorization': 'Bearer $token'};

  Future<void> register(String username, String password, String role, {String? inviteCode}) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/register'),
      headers: _json,
      body: jsonEncode({
        'username': username,
        'password': password,
        'role': role,
        'invite_code': inviteCode,
      }),
    );
    _check(resp);
  }

  Future<void> login(String username, String password) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/login'),
      headers: _json,
      body: jsonEncode({'username': username, 'password': password}),
    );
    _check(resp);
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    token = data['token'] as String;
    role = data['role'] as String;
  }

  Future<List<Map<String, dynamic>>> listRequests() async {
    final resp = await http.get(Uri.parse('$baseUrl/requests'), headers: _auth);
    _check(resp);
    return (jsonDecode(resp.body) as List).cast<Map<String, dynamic>>();
  }

  Future<void> createRequest({
    required String patientName,
    required String details,
    String? languageNote,
    required bool consent,
    AudioData? audio,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/requests'))
      ..headers.addAll(_auth)
      ..fields['patient_name'] = patientName
      ..fields['details'] = details
      ..fields['consent'] = consent.toString();
    if (languageNote != null && languageNote.isNotEmpty) {
      request.fields['language_note'] = languageNote;
    }
    if (audio != null) {
      request.fields['audio_type'] = audio.baseType;
      request.files.add(
        http.MultipartFile.fromBytes('audio', audio.bytes, filename: audio.filename),
      );
    }
    final streamed = await request.send();
    final resp = await http.Response.fromStream(streamed);
    _check(resp);
  }

  Future<AudioData> fetchAudio(int id) async {
    final resp = await http.get(Uri.parse('$baseUrl/requests/$id/audio'), headers: _auth);
    _check(resp);
    return AudioData(
      bytes: resp.bodyBytes,
      mimeType: resp.headers['content-type'] ?? 'audio/webm',
    );
  }

  Future<void> writeRecord(
    int id, {
    required String englishRecord,
    required String interpreterNameRole,
    required bool confirmed,
  }) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/requests/$id/record'),
      headers: {..._json, ..._auth},
      body: jsonEncode({
        'english_record': englishRecord,
        'interpreter_name_role': interpreterNameRole,
        'confirmed': confirmed,
      }),
    );
    _check(resp);
  }

  Future<void> deleteRequest(int id) async {
    final resp = await http.delete(Uri.parse('$baseUrl/requests/$id'), headers: _auth);
    _check(resp);
  }

  void signOut() {
    token = null;
    role = null;
  }

  void _check(http.Response resp) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
    var message = 'Something went wrong (${resp.statusCode})';
    try {
      final data = jsonDecode(resp.body);
      if (data is Map && data['detail'] is String) message = data['detail'] as String;
    } catch (_) {}
    throw ApiException(message);
  }
}

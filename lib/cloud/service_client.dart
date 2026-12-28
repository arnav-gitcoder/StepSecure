import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Calls the notification service in `backend/`.
class ServiceClient {
  ServiceClient({
    required FirebaseAuth auth,
    http.Client? client,
    String? baseUrl,
    this.retryDelays = const [
      Duration(seconds: 3),
      Duration(seconds: 15),
      Duration(seconds: 60),
    ],
  })  : _auth = auth,
        _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? AppConfig.serviceUrl;

  final FirebaseAuth _auth;
  final http.Client _client;
  final String _baseUrl;
  final List<Duration> retryDelays;

  bool get available => _baseUrl.isNotEmpty;

  Future<http.Response> _post(String path) async {
    final token = await _auth.currentUser?.getIdToken();
    if (token == null) throw StateError('Not signed in');
    return _client.post(
      Uri.parse('$_baseUrl$path'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
      },
      body: jsonEncode(const <String, Object>{}),
    ).timeout(const Duration(seconds: 20));
  }

  /// Asks the service to push an alert to the linked caregivers. Retries, and
  /// never throws. The service sends each state of an alert only once.
  Future<bool> notify(String alertId) async {
    if (!available) return false;
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _post('/v1/alerts/$alertId/notify');
        if (response.statusCode < 300) return true;
        // A refusal won't change by asking again; a server error might.
        if (response.statusCode < 500 && response.statusCode != 429) {
          debugPrint('Notify refused: ${response.statusCode}');
          return false;
        }
      } catch (e) {
        debugPrint('Notify failed: $e');
      }
      if (attempt >= retryDelays.length) return false;
      await Future<void>.delayed(retryDelays[attempt]);
    }
  }

  /// Deletes the account and all of its data on the server.
  Future<void> deleteAccount() async {
    final response = await _post('/v1/account/delete');
    if (response.statusCode >= 300) {
      throw http.ClientException('Status ${response.statusCode}');
    }
  }
}

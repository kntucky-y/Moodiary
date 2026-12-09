import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'demo_config.dart';
import 'demo_store.dart';

/// Calls the Groq proxy in `ai-proxy/`. Every method returns null when the
/// proxy is not configured, is rate limited or fails, so the demo backend can
/// answer from its on-device fallback instead of showing an error.
class DemoGroq {
  DemoGroq(this._network, {String baseUrl = kAiProxyUrl}) : _baseUrl = baseUrl;

  /// A client created outside the demo zone, so requests reach the network.
  final http.Client _network;
  final String _baseUrl;

  bool get enabled => _baseUrl.isNotEmpty;

  Future<Json?> _post(String operation, Json body) async {
    if (!enabled) return null;
    try {
      final response = await _network
          .post(
            Uri.parse('$_baseUrl$operation'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Json ? decoded : null;
    } catch (_) {
      // Offline, CORS or timeout: all mean "use the fallback".
      return null;
    }
  }

  Future<String?> chat({
    required String companionName,
    required String message,
    required List<Json> history,
  }) async {
    final result = await _post('/chat', {
      'companionName': companionName,
      'message': message,
      'history': [
        for (final m
            in history.length > 20
                ? history.sublist(history.length - 20)
                : history)
          {'role': m['role'], 'text': m['text']},
      ],
    });
    final reply = result?['reply'];
    return reply is String && reply.trim().isNotEmpty ? reply.trim() : null;
  }

  /// `{aiMessage, tasks}` for the home screen's insight card.
  Future<Json?> insights({
    required List<int?> last7,
    required String trendLabel,
    required List<String> activities,
    required List<String> journalSnippets,
  }) async {
    final result = await _post('/insights', {
      'last7': last7,
      'trendLabel': trendLabel,
      'activities': activities,
      'journalSnippets': journalSnippets,
    });
    final tasks = result?['tasks'];
    if (tasks is! List || tasks.isEmpty) return null;
    return result;
  }

  /// `{detectedMood, links}` for analyze-day.
  Future<Json?> analyze({
    required String scope,
    required List<Json> moodHistory,
  }) async {
    final result = await _post('/analyze', {
      'scope': scope,
      'moodHistory': moodHistory,
    });
    final mood = result?['detectedMood'];
    final links = result?['links'];
    if (mood is! String || mood.isEmpty || links is! List || links.length < 3) {
      return null;
    }
    return result;
  }

  /// `[{id, reason}]` in the order the model ranked the catalog.
  Future<List<Json>?> rankResources(Json context) async {
    final result = await _post('/resources', {'context': context});
    final recommendations = result?['recommendations'];
    if (recommendations is! List) return null;
    final ranked = recommendations.whereType<Json>().toList();
    return ranked.isEmpty ? null : ranked;
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'demo_store.dart';

// Port of backend/utils/clinic_search.js. The demo queries the same public
// OpenStreetMap services straight from the browser, so the map shows real
// clinics near the visitor rather than invented ones.

const _overpassUrl = 'https://overpass-api.de/api/interpreter';
const _nominatimUrl = 'https://nominatim.openstreetmap.org/search';
const _cacheTtl = Duration(minutes: 5);

final Map<String, (DateTime, Json)> _cache = {};

double _haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  double rad(double deg) => deg * pi / 180;
  const earthRadius = 6371000.0;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * earthRadius * atan2(sqrt(a), sqrt(1 - a));
}

String _text(Object? value) =>
    value == null ? '' : value.toString().trim().toLowerCase();

bool _isRelevantClinic(Map<String, dynamic> tags) {
  final haystack = [
    tags['name'],
    tags['brand'],
    tags['operator'],
    tags['amenity'],
    tags['healthcare'],
    tags['healthcare:speciality'],
    tags['description'],
    tags['note'],
    tags['website'],
  ].map(_text).join(' ');
  const keywords = [
    'mental health',
    'psychi',
    'psycholog',
    'psychother',
    'counsel',
    'therapy',
    'behavioral health',
    'behavioural health',
    'wellness center',
    'wellness centre',
    'behavioral medicine',
    'addiction',
    'therapy clinic',
  ];
  return keywords.any(haystack.contains);
}

String _address(Map<String, dynamic> tags) => [
  tags['addr:housenumber'],
  tags['addr:street'],
  tags['addr:suburb'],
  tags['addr:city'],
  tags['addr:state'],
  tags['addr:country'],
].map((v) => v?.toString().trim() ?? '').where((v) => v.isNotEmpty).join(', ');

Json? _normalizeElement(Map<String, dynamic> element, double lat, double lng) {
  final tags = (element['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
  double? latOf(Object? v) => v is num ? v.toDouble() : null;
  final center = element['center'] as Map?;
  final cLat = latOf(element['lat']) ?? latOf(center?['lat']);
  final cLng = latOf(element['lon']) ?? latOf(center?['lon']);
  if (cLat == null || cLng == null) return null;

  final specialty =
      tags['healthcare:speciality'] ??
      tags['healthcare'] ??
      tags['amenity'] ??
      '';
  final address = _address(tags);
  return {
    'id': 'osm:${element['type']}:${element['id']}',
    'name': tags['name'] ?? tags['operator'] ?? 'Mental health clinic',
    'description':
        tags['description'] ??
        (specialty.toString().isNotEmpty
            ? specialty
            : 'Nearby mental health service and support provider.'),
    'address': address.isNotEmpty ? address : (tags['addr:full'] ?? ''),
    'phone': tags['phone'] ?? tags['contact:phone'] ?? '',
    'website': tags['website'] ?? tags['contact:website'] ?? '',
    'openingHours': tags['opening_hours'] ?? '',
    'latitude': cLat,
    'longitude': cLng,
    'distanceMeters': _haversineMeters(lat, lng, cLat, cLng),
    'source': 'openstreetmap',
    'tags': {
      'amenity': tags['amenity'] ?? '',
      'healthcare': tags['healthcare'] ?? '',
      'speciality': tags['healthcare:speciality'] ?? '',
      'operator': tags['operator'] ?? '',
      'wheelchair': tags['wheelchair'] ?? '',
    },
    'relevance': _isRelevantClinic(tags) ? 'high' : 'medium',
  };
}

List<Json> _dedupe(List<Json> clinics) {
  final seen = <String>{};
  return clinics.where((clinic) {
    final key = [
      _text(clinic['name']),
      clinic['address'],
      (clinic['latitude'] as double).toStringAsFixed(5),
      (clinic['longitude'] as double).toStringAsFixed(5),
    ].join('|');
    return seen.add(key);
  }).toList();
}

Future<List<Json>> _queryOverpass(
  http.Client client,
  double lat,
  double lng,
  int radius,
) async {
  final query =
      '''
[out:json][timeout:20];
(
  node(around:$radius,$lat,$lng)["healthcare"];
  way(around:$radius,$lat,$lng)["healthcare"];
  relation(around:$radius,$lat,$lng)["healthcare"];
  node(around:$radius,$lat,$lng)["amenity"~"clinic|hospital|doctors",i];
  way(around:$radius,$lat,$lng)["amenity"~"clinic|hospital|doctors",i];
  relation(around:$radius,$lat,$lng)["amenity"~"clinic|hospital|doctors",i];
);
out center tags;''';
  final response = await client
      .post(
        Uri.parse(_overpassUrl),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: 'data=${Uri.encodeQueryComponent(query)}',
      )
      .timeout(const Duration(seconds: 20));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Overpass request failed with ${response.statusCode}');
  }
  final payload = jsonDecode(response.body);
  final elements = payload is Map && payload['elements'] is List
      ? (payload['elements'] as List).whereType<Map<String, dynamic>>()
      : const <Map<String, dynamic>>[];
  final clinics =
      elements
          .map((e) => _normalizeElement(e, lat, lng))
          .whereType<Json>()
          .where((c) => c['relevance'] == 'high')
          .toList()
        ..sort(
          (a, b) => (a['distanceMeters'] as double).compareTo(
            b['distanceMeters'] as double,
          ),
        );
  return _dedupe(clinics);
}

Future<List<Json>> _queryNominatim(
  http.Client client,
  double lat,
  double lng,
  int radius,
  int limit,
) async {
  final delta = radius / 111000;
  final viewbox = [
    lng - delta,
    lat + delta,
    lng + delta,
    lat - delta,
  ].join(',');
  const queries = [
    'mental health clinic',
    'psychiatrist',
    'psychologist',
    'therapy center',
    'counselling center',
  ];
  final results = <Json>[];
  for (final query in queries) {
    final uri = Uri.parse(_nominatimUrl).replace(
      queryParameters: {
        'format': 'jsonv2',
        'addressdetails': '1',
        'limit': '$limit',
        'bounded': '1',
        'viewbox': viewbox,
        'q': query,
      },
    );
    final response = await client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) continue;
    final payload = jsonDecode(response.body);
    if (payload is! List) continue;
    for (final item in payload.whereType<Map<String, dynamic>>()) {
      final itemLat = double.tryParse('${item['lat']}');
      final itemLng = double.tryParse('${item['lon']}');
      if (itemLat == null || itemLng == null) continue;
      final displayName = item['display_name']?.toString() ?? '';
      results.add({
        'id': 'nominatim:${item['place_id']}',
        'name': displayName.split(',').first.trim().isNotEmpty
            ? displayName.split(',').first.trim()
            : (item['name'] ?? query),
        'description':
            item['type'] ?? item['class'] ?? 'Mental health service nearby.',
        'address': displayName,
        'phone': '',
        'website': '',
        'openingHours': '',
        'latitude': itemLat,
        'longitude': itemLng,
        'distanceMeters': _haversineMeters(lat, lng, itemLat, itemLng),
        'source': 'nominatim',
        'tags': {'query': query},
        'relevance': 'fallback',
      });
    }
  }
  final unique = _dedupe(results)
    ..sort(
      (a, b) => (a['distanceMeters'] as double).compareTo(
        b['distanceMeters'] as double,
      ),
    );
  return unique.take(limit).toList();
}

/// Same response shape as GET /api/resources/clinics/nearby.
Future<Json> nearbyClinics(
  http.Client client, {
  required String? lat,
  required String? lng,
  String? radius,
  String? limit,
}) async {
  final latitude = double.tryParse(lat ?? '');
  final longitude = double.tryParse(lng ?? '');
  if (latitude == null || longitude == null) {
    throw ArgumentError('Invalid coordinates');
  }
  final safeRadius = (int.tryParse(radius ?? '') ?? 5000).clamp(1000, 25000);
  final safeLimit = (int.tryParse(limit ?? '') ?? 25).clamp(1, 50);
  final key = [
    latitude.toStringAsFixed(3),
    longitude.toStringAsFixed(3),
    safeRadius,
    safeLimit,
  ].join(':');
  final cached = _cache[key];
  if (cached != null && cached.$1.isAfter(DateTime.now())) return cached.$2;

  var clinics = <Json>[];
  try {
    clinics = await _queryOverpass(client, latitude, longitude, safeRadius);
  } catch (_) {
    // Falls through to Nominatim, as the API did.
  }
  if (clinics.isEmpty) {
    try {
      clinics = await _queryNominatim(
        client,
        latitude,
        longitude,
        safeRadius,
        safeLimit,
      );
    } catch (_) {
      // An empty list renders the map's empty state.
    }
  }

  final data = <String, dynamic>{
    'clinics': clinics.take(safeLimit).toList(),
    'center': {'lat': latitude, 'lng': longitude},
    'radiusMeters': safeRadius,
    'total': clinics.length,
    'source': clinics.isNotEmpty ? clinics.first['source'] : 'none',
  };
  _cache[key] = (DateTime.now().add(_cacheTtl), data);
  return data;
}

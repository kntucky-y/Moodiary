import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/realtime_notifications.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/in_app_notifications.dart';
import '../../widgets/glass.dart';
import '../../widgets/loading_shapes.dart';
import '../../widgets/motion.dart';

part 'resources_laptop.dart';

const _kResourcesCacheKey = 'resources_cache_v1';

/// Why the person's location could not be used, in words for them.
class _LocationOff implements Exception {
  const _LocationOff(this.message);

  final String message;
}

class ResourcesScreen extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;

  const ResourcesScreen({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
  });

  @override
  State<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends State<ResourcesScreen> {
  final MapController _mapController = MapController();
  bool _isMapReady = false;
  LatLng? _pendingMapCenter;
  double _pendingMapZoom = 13;
  StreamSubscription<Map<String, dynamic>>? _realtimeSub;

  final List<String> _categories = [
    'All',
    'Mental Health',
    'Mindfulness',
    'Wellness',
    'Social',
  ];
  final List<int> _radiusOptions = [2000, 5000, 10000, 20000];

  String _selectedCategory = 'All';
  int _radiusMeters = 5000;
  bool _loadingResources = false;
  bool _loadingClinics = false;
  String? _resourcesError;
  String? _clinicError;
  LatLng? _currentCenter;
  List<Map<String, dynamic>> _resources = const [];
  List<Map<String, dynamic>> _clinics = const [];
  Map<String, dynamic>? _selectedClinic;
  List<Map<String, dynamic>> _moodLinks = const [];
  String? _analysisScope;

  @override
  void initState() {
    super.initState();
    _loadCachedResources();
    unawaited(_loadResources());
    unawaited(_bootstrapNearbyClinics());
    _realtimeSub = RealtimeNotifications.instance.stream.listen(
      _handleRealtimeEvent,
    );
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    super.dispose();
  }

  void _handleRealtimeEvent(Map<String, dynamic> payload) {
    final type = payload['type']?.toString();
    if (type == 'mood_analysis_updated') {
      if (!_loadingResources && mounted) {
        _loadResources();
      }
    }
  }

  Future<void> _loadCachedResources() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCache = prefs.getString(_kResourcesCacheKey);
    if (rawCache == null || rawCache.isEmpty || !mounted) return;
    try {
      final payload = jsonDecode(rawCache) as Map<String, dynamic>;
      final rawResources = payload['resources'] as List<dynamic>? ?? const [];
      final rawMoodLinks = payload['moodLinks'] as List<dynamic>? ?? const [];
      setState(() {
        _resources = rawResources.cast<Map<String, dynamic>>();
        _moodLinks = rawMoodLinks.cast<Map<String, dynamic>>();
        _analysisScope = payload['analysisScope']?.toString();
      });
    } catch (_) {
      // Ignore malformed cache and let the network refresh replace it.
    }
  }

  Future<void> _loadResources() async {
    setState(() {
      _loadingResources = true;
      _resourcesError = null;
    });

    try {
      final payload = await AuthService.instance.getResources(
        authToken: await SessionStore.instance.readToken(),
      );
      final rawResources = payload['resources'] as List<dynamic>? ?? const [];
      final rawMoodLinks = payload['moodLinks'] as List<dynamic>? ?? const [];
      final analysisScope = payload['analysisScope']?.toString();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kResourcesCacheKey, jsonEncode(payload));
      if (!mounted) return;
      setState(() {
        _resources = rawResources.cast<Map<String, dynamic>>();
        _moodLinks = rawMoodLinks.cast<Map<String, dynamic>>();
        _analysisScope = analysisScope;
        _loadingResources = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        // What was saved earlier stays.
        _resourcesError = error.toString();
        _loadingResources = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_loadResources(), _bootstrapNearbyClinics()]);
  }

  Uri? _normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final withoutMarkdown = trimmed
        .replaceAll(RegExp(r'^<|>$'), '')
        .replaceFirst(RegExp(r'^\[([^\]]+)\]\(([^)]+)\)$'), r'$2')
        .trim();
    final withoutTrailing = withoutMarkdown.replaceFirst(
      RegExp(r'[\)\],.;!?]+$'),
      '',
    );

    String withScheme =
        withoutTrailing.startsWith('http://') ||
            withoutTrailing.startsWith('https://')
        ? withoutTrailing
        : 'https://$withoutTrailing';

    for (var i = 0; i < 3; i++) {
      final parsed = Uri.tryParse(withScheme);
      if (parsed == null) return null;
      final redirectParam =
          parsed.queryParameters['url'] ??
          parsed.queryParameters['u'] ??
          parsed.queryParameters['q'] ??
          parsed.queryParameters['target'] ??
          parsed.queryParameters['dest'] ??
          parsed.queryParameters['destination'] ??
          parsed.queryParameters['redirect'];
      if (redirectParam == null) {
        return (parsed.scheme == 'http' || parsed.scheme == 'https')
            ? parsed
            : null;
      }

      final decoded = Uri.decodeFull(redirectParam).trim();
      if (!(decoded.startsWith('http://') || decoded.startsWith('https://'))) {
        return (parsed.scheme == 'http' || parsed.scheme == 'https')
            ? parsed
            : null;
      }
      withScheme = decoded;
    }

    final parsed = Uri.tryParse(withScheme);
    if (parsed == null) return null;
    return (parsed.scheme == 'http' || parsed.scheme == 'https')
        ? parsed
        : null;
  }

  void _showLaunchError() {
    if (!mounted) return;
    showProblem('That link could not be opened.');
  }

  Future<void> _launchUrl(String url) async {
    final uri = _normalizeUrl(url);
    if (uri == null) return;
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        _showLaunchError();
      }
    } catch (_) {
      _showLaunchError();
    }
  }

  Future<void> _launchPhone(String phone) async {
    final sanitized = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (sanitized.isEmpty) return;
    final uri = Uri.parse('tel:$sanitized');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String _clinicReason(Object error) => error is _LocationOff
      ? error.message
      : plainReason(
          error,
          'Could not find clinics right now. Please try again.',
        );

  Future<LatLng> _getCurrentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const _LocationOff('Turn on location on this device first.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw const _LocationOff(
        'Allow Moodiary to use your location to see clinics near you.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw const _LocationOff(
        'Location is blocked for Moodiary. Allow it in your settings, then '
        'try again.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
      ),
    );
    return LatLng(position.latitude, position.longitude);
  }

  Future<void> _bootstrapNearbyClinics() async {
    try {
      final current = await _getCurrentLocation();
      if (!mounted) return;
      setState(() {
        _currentCenter = current;
        _clinicError = null;
      });
      _moveMapSafely(current, _zoomForRadius(_radiusMeters));
      await _loadNearbyClinics(center: current);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _clinicError = _clinicReason(error);
        _clinics = const [];
        _selectedClinic = null;
      });
    }
  }

  Future<void> _loadNearbyClinics({LatLng? center}) async {
    final queryCenter = center ?? _currentCenter;
    if (queryCenter == null) return;

    setState(() {
      _loadingClinics = true;
      _clinicError = null;
    });

    try {
      final payload = await AuthService.instance.getNearbyClinics(
        latitude: queryCenter.latitude,
        longitude: queryCenter.longitude,
        radiusMeters: _radiusMeters,
        limit: 15,
      );

      if (!mounted) return;
      final rawClinics = payload['clinics'] as List<dynamic>? ?? const [];
      setState(() {
        _clinics = rawClinics.cast<Map<String, dynamic>>();
        _selectedClinic = _clinics.isNotEmpty ? _clinics.first : null;
        _loadingClinics = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _clinicError = _clinicReason(error);
        _clinics = const [];
        _selectedClinic = null;
        _loadingClinics = false;
      });
    }
  }

  Future<void> _centerOnCurrentLocation() async {
    try {
      final current = await _getCurrentLocation();
      if (!mounted) return;
      setState(() {
        _currentCenter = current;
        _clinicError = null;
      });
      _moveMapSafely(current, _zoomForRadius(_radiusMeters));
      await _loadNearbyClinics(center: current);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _clinicError = _clinicReason(error);
      });
    }
  }

  Future<void> _searchAroundPoint(LatLng center) async {
    if (!mounted) return;
    setState(() {
      _currentCenter = center;
      _clinicError = null;
    });
    _moveMapSafely(center, _zoomForRadius(_radiusMeters));
    await _loadNearbyClinics(center: center);
  }

  double _zoomForRadius(int radiusMeters) {
    if (radiusMeters <= 3000) return 13.5;
    if (radiusMeters <= 6000) return 12.5;
    if (radiusMeters <= 10000) return 11.5;
    if (radiusMeters <= 20000) return 10.5;
    return 10.0;
  }

  void _updateMapZoomForRadius() {
    final center = _currentCenter ?? _pendingMapCenter;
    if (center == null) return;
    _moveMapSafely(center, _zoomForRadius(_radiusMeters));
  }

  LatLng _clinicPoint(Map<String, dynamic> clinic) {
    final latitude = (clinic['latitude'] as num).toDouble();
    final longitude = (clinic['longitude'] as num).toDouble();
    return LatLng(latitude, longitude);
  }

  double _distanceKm(Map<String, dynamic> clinic) {
    final current = _currentCenter;
    if (current == null) return 0;
    final clinicPoint = _clinicPoint(clinic);
    final meters = Geolocator.distanceBetween(
      current.latitude,
      current.longitude,
      clinicPoint.latitude,
      clinicPoint.longitude,
    );
    return meters / 1000;
  }

  void _moveMapSafely(LatLng center, double zoom) {
    if (!_isMapReady) {
      _pendingMapCenter = center;
      _pendingMapZoom = zoom;
      return;
    }

    _mapController.move(center, zoom);
  }

  String _formatDistance(double km) {
    if (km < 1) {
      return '${(km * 1000).round()} m away';
    }
    return '${km.toStringAsFixed(km >= 10 ? 0 : 1)} km away';
  }

  Future<void> _askToCall(Map<String, dynamic> clinic) => _confirmClinicAction(
    title: 'Call ${clinic['name'] as String? ?? 'Clinic'}',
    description: clinic['phone'] as String? ?? '',
    address: clinic['address'] as String? ?? '',
    actionLabel: 'Call',
    onAction: () => _launchPhone(clinic['phone'] as String? ?? ''),
  );

  Future<void> _askToOpenWebsite(Map<String, dynamic> clinic) =>
      _confirmClinicAction(
        title: 'Open website',
        description: clinic['website'] as String? ?? '',
        address: clinic['address'] as String? ?? '',
        actionLabel: 'Open',
        onAction: () => _launchUrl(clinic['website'] as String? ?? ''),
      );

  Future<void> _confirmClinicAction({
    required String title,
    required String description,
    required String address,
    required String actionLabel,
    required VoidCallback onAction,
  }) async {
    final trimmedDescription = description.trim();
    final trimmedAddress = address.trim();
    final messageParts = <String>[];
    if (trimmedDescription.isNotEmpty) {
      messageParts.add(trimmedDescription);
    }
    if (trimmedAddress.isNotEmpty) {
      messageParts.add(trimmedAddress);
    }
    final message = messageParts.join('\n');
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: message.isEmpty ? null : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(actionLabel),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      onAction();
    }
  }

  List<Map<String, dynamic>> get _filteredResources {
    if (_selectedCategory == 'All') return _resources;
    return _resources.where((resource) {
      final category = resource['category']?.toString() ?? '';
      return category.toLowerCase() == _selectedCategory.toLowerCase();
    }).toList();
  }

  List<Map<String, dynamic>> get _featuredResources {
    return _filteredResources
        .where((resource) => resource['featured'] as bool? ?? false)
        .toList();
  }

  List<Map<String, dynamic>> get _dailyRandomResources {
    if (_resources.isEmpty) return const [];
    final now = DateTime.now();
    final seed = now.year * 10000 + now.month * 100 + now.day;
    final shuffled = List<Map<String, dynamic>>.from(_resources)
      ..shuffle(Random(seed));
    return shuffled.take(3).toList();
  }

  Future<void> _setCategory(String category) async {
    setState(() => _selectedCategory = category);
  }

  Widget _clinicMap(LatLng center) {
    final markers = <Marker>[
      Marker(
        point: center,
        width: 44,
        height: 44,
        child: Icon(Icons.my_location, color: context.mdAccentText, size: 28),
      ),
      ..._clinics.map(
        (clinic) => Marker(
          point: _clinicPoint(clinic),
          width: 44,
          height: 44,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selectedClinic = clinic),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Icon(
                  Icons.location_pin,
                  color: _selectedClinic == clinic
                      ? context.mdAccentText
                      : context.mdMutedText,
                  size: 34,
                ),
              ),
            ),
          ),
        ),
      ),
    ];

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: center,
        initialZoom: 13,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all,
        ),
        onTap: (tapPosition, point) {
          if (_selectedClinic != null) {
            setState(() => _selectedClinic = null);
          }
        },
        onLongPress: (tapPosition, point) {
          _searchAroundPoint(point);
        },
        onMapReady: () {
          _isMapReady = true;
          final pendingCenter = _pendingMapCenter;
          if (pendingCenter != null) {
            _mapController.move(pendingCenter, _pendingMapZoom);
            _pendingMapCenter = null;
          }
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.moodiary.app',
        ),
        MarkerLayer(markers: markers),
      ],
    );
  }

  void _selectClinic(Map<String, dynamic> clinic) {
    setState(() => _selectedClinic = clinic);
    _moveMapSafely(_clinicPoint(clinic), 14.5);
  }

  void _setRadius(int value) {
    setState(() => _radiusMeters = value);
    _updateMapZoomForRadius();
    _loadNearbyClinics();
  }

  @override
  Widget build(BuildContext context) => _ResourcesLaptop(page: this);
}

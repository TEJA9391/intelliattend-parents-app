import 'package:geocoding/geocoding.dart' as geo;

/// Resolves real human-readable place names from coordinates using the device's
/// on-device geocoder (no API key, no invented text, works offline). Results
/// are cached per rounded coordinate so repeated map rebuilds never re-query.
class PlaceNameService {
  PlaceNameService._();
  static final PlaceNameService instance = PlaceNameService._();

  final Map<String, String> _cache = {};

  /// Best short, human-readable label for [lat]/[lng].
  /// Returns null when coordinates are missing/invalid or no name is available.
  Future<String?> resolve(double? lat, double? lng) async {
    if (lat == null || lng == null) return null;
    if (lat.abs() <= 0.0001 && lng.abs() <= 0.0001) return null;

    // ~11 m bucket: stable enough for a fixed pickup spot, avoids repeat calls.
    final key = '${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}';
    final cached = _cache[key];
    if (cached != null) return cached;

    try {
      final places = await geo.Geocoding().placemarkFromCoordinates(lat, lng);
      if (places.isEmpty) return null;
      final p = places.first;

      final parts = <String>[];
      final thoroughfare = (p.thoroughfare ?? '').trim();
      final subThoroughfare = (p.subThoroughfare ?? '').trim();
      final locality = (p.locality ?? '').trim();
      final subLocality = (p.subLocality ?? '').trim();
      final administrative = (p.administrativeArea ?? '').trim();

      final street = subThoroughfare.isNotEmpty && thoroughfare.isNotEmpty
          ? '$subThoroughfare $thoroughfare'
          : (thoroughfare.isNotEmpty
              ? thoroughfare
              : subThoroughfare);
      if (street.isNotEmpty) parts.add(street);

      final area = subLocality.isNotEmpty ? subLocality : locality;
      if (area.isNotEmpty && !parts.contains(area)) parts.add(area);
      if (administrative.isNotEmpty && !parts.contains(administrative)) {
        parts.add(administrative);
      }

      final label = parts.join(', ').trim();
      if (label.isEmpty) return null;
      _cache[key] = label;
      return label;
    } catch (_) {
      return null; // Geocoder unavailable — caller keeps its fallback text.
    }
  }
}

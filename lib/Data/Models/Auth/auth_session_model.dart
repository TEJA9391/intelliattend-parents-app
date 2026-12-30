class AuthSession {
  final String sessionId;
  final String deviceModel;
  final String osVersion;
  final String deviceType;
  final DateTime lastActive;
  final bool isCurrentDevice;
  final String ipAddress;
  final String manufacturer;
  final String deviceName;
  final String location;
  final DateTime? loginTime;
  final String sessionStatus;
  final String browserName;
  final String browserVersion;

  AuthSession({
    required this.sessionId,
    required this.deviceModel,
    required this.osVersion,
    required this.deviceType,
    required this.lastActive,
    this.isCurrentDevice = false,
    this.ipAddress = '',
    this.manufacturer = '',
    this.deviceName = '',
    this.location = '',
    this.loginTime,
    this.sessionStatus = 'active',
    this.browserName = '',
    this.browserVersion = '',
  });

  String get displayName {
    if (manufacturer.isNotEmpty && deviceModel.isNotEmpty) {
      return '$manufacturer $deviceModel';
    }
    if (deviceModel.isNotEmpty && deviceModel != 'Unknown') return deviceModel;
    if (deviceName.isNotEmpty) return deviceName;
    return _platformDisplayName;
  }

  String get _platformDisplayName {
    switch (deviceType) {
      case 'android': return 'Android Device';
      case 'ios': return 'iOS Device';
      case 'desktop': return 'Desktop';
      case 'web': return 'Web Browser';
      default: return 'Unknown Device';
    }
  }

  String get osDisplay {
    if (deviceType == 'web' && browserName.isNotEmpty) {
      return browserVersion.isNotEmpty ? '$browserName $browserVersion' : browserName;
    }
    return osVersion;
  }

  bool get isActive => sessionStatus == 'active';
  bool get isExpired => sessionStatus == 'expired';

  static bool _parseBool(dynamic val) {
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) {
      final lower = val.trim().toLowerCase();
      return lower == 'true' || lower == '1' || lower == 'yes';
    }
    return false;
  }

  static DateTime? _parseDate(dynamic val) {
    if (val == null) return null;
    return DateTime.tryParse(val.toString());
  }

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final isCurrentRaw = json.containsKey('is_current')
        ? json['is_current']
        : json['is_current_device'];

    return AuthSession(
      sessionId: (json['session_id'] ?? json['id'] ?? json['jti'] ?? '').toString(),
      deviceModel: (json['device_model'] ?? json['model'] ?? 'Unknown').toString(),
      osVersion: (json['os_version'] ?? json['os_version_name'] ?? '').toString(),
      deviceType: (json['device_type'] ?? json['platform'] ?? 'unknown').toString().toLowerCase(),
      lastActive: _parseDate(json['last_active_at'] ?? json['last_active'] ?? json['updated_at']) ??
          DateTime.now(),
      isCurrentDevice: _parseBool(isCurrentRaw),
      ipAddress: (json['ip_address'] ?? '').toString(),
      manufacturer: (json['manufacturer'] ?? '').toString(),
      deviceName: (json['device_name'] ?? '').toString(),
      location: (json['location'] ?? json['city'] ?? '').toString(),
      loginTime: _parseDate(json['login_time'] ?? json['created_at']),
      sessionStatus: (json['session_status'] ?? json['status'] ?? 'active').toString(),
      browserName: (json['browser_name'] ?? '').toString(),
      browserVersion: (json['browser_version'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'session_id': sessionId,
    'device_model': deviceModel,
    'os_version': osVersion,
    'device_type': deviceType,
    'last_active': lastActive.toIso8601String(),
    'is_current': isCurrentDevice,
    'is_current_device': isCurrentDevice,
    'ip_address': ipAddress,
    'manufacturer': manufacturer,
    'device_name': deviceName,
    'location': location,
    'login_time': loginTime?.toIso8601String(),
    'session_status': sessionStatus,
    'browser_name': browserName,
    'browser_version': browserVersion,
  };
}

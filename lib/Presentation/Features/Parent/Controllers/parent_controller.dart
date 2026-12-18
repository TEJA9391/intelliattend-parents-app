import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../Core/Models/websocket_event.dart';
import '../../../../Core/Network/api_client.dart';
import '../../../../Core/Services/force_logout_service.dart';
import '../../../../Core/Services/hardware_service.dart';
import '../../../../Core/Services/key_enrollment_service.dart';
import '../../../../Data/Services/messaging_identity.dart';
import '../../../../Services/faculty_service.dart';
import '../../../../Services/notification_service.dart';
import '../../../../Services/eta_notification_bridge.dart';
import '../Models/trip_eta_status.dart';
import '../../../../Services/parent_secure_storage.dart';
import '../../../../Services/persistence_service.dart';
import '../../../../Services/sync_fcm_handler.dart';
import '../../../../Services/websocket_service.dart';
import '../../../../Theme/theme_controller.dart';
import '../Models/parent_models.dart';

class ParentController extends ChangeNotifier with WidgetsBindingObserver {
  StreamSubscription<WebSocketEvent>? _wsSubscription;
  StreamSubscription<WsConnectionState>? _wsConnSubscription;
  StreamSubscription<Map<String, dynamic>>? _fcmSubscription;
  final DateTime Function() _clock;
  final bool Function()? _isWsConnectedOverride;

  ParentController({
    DateTime Function()? clock,
    bool Function()? isWsConnectedOverride,
  })  : _clock = clock ?? DateTime.now,
        _isWsConnectedOverride = isWsConnectedOverride {
    // Only seed mock data in debug mode for offline/demo development.
    // In production, children come from the server/cache only, so the
    // dashboard never briefly shows stale placeholder children.
    if (kDebugMode) {
      _initMockData();
    }
    _wsSubscription = WebSocketService().events.listen(_handleWsEvent);
    _wsConnSubscription =
        WebSocketService().connectionState.listen(_handleWsConnectionState);
    _fcmSubscription = SyncFcmHandler.parentEvents.listen(_handleFcmEvent);
    // Clear any notification left over from a previous process/session.
    EtaNotificationBridge.instance.stop();
    WidgetsBinding.instance.addObserver(this);
    _bootstrapLocalStorageAndSync();
  }

  Future<void> _bootstrapLocalStorageAndSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _purgeLegacyDummyPrefsIfNeeded(prefs);
      await ParentSecureStorage.migrateLegacyPreferences(
        prefs,
        childIds: _children.map((c) => c.id).toList(),
      );
      await _loadSavedLinkedChildren();
      await ParentSecureStorage.migrateLegacyPreferences(
        prefs,
        childIds: _children.map((c) => c.id).toList(),
      );
      await _loadSavedVisibleChildIds();
      await _loadSavedParentName();
      await _loadSavedChildAvatars(prefs);
      await _loadSavedHealthRecords();
      // Single notify after cache load (avoid multiple rebuilds).
      notifyListeners();
      await fetchProfileFromServer();
      // One final notify after server sync (covers both mock and server mode).
      if (!_initialTransitLoaded) {
        _initialTransitLoaded = true;
      }
      notifyListeners();
      if (_hasServerChildren) {
        unawaited(refreshActiveTransit());
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ParentSync] Bootstrap error: $e');
      }
    }
  }

  bool _hasServerChildren = false;

  Future<void> _loadSavedLinkedChildren() async {
    try {
      final raw = await ParentSecureStorage.readLinkedChildrenJson();
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      const legacyMockIds = {'child_1', 'child_2', 'child_3'};
      final loaded = decoded
          .whereType<Map>()
          .map((e) => ChildProfile.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.id.isNotEmpty && c.name.isNotEmpty)
          .where((c) => !legacyMockIds.contains(c.id))
          .toList();
      if (loaded.isNotEmpty) {
        _children
          ..clear()
          ..addAll(loaded);
        _childrenLoaded = true;
        if (!_children.any((c) => c.id == _activeChildId)) {
          _activeChildId = _children.first.id;
        }
      } else {
        // No valid cached children; keep empty until server sync.
        _children.clear();
        _childrenLoaded = false;
      }
    } catch (e) {
      debugPrint('[ParentSync] Failed to load cached children: $e');
    }
  }

  Future<void> _purgeLegacyDummyPrefsIfNeeded(SharedPreferences prefs) async {
    if (prefs.getBool('profile_dummy_purged_v1') == true) return;

    // Clear pre-update hardcoded mock defaults so Profile starts empty until
    // server provides data or the guardian saves their real details.
    if (prefs.getString('parent_full_name') == 'Mr. & Mrs. Sharma') {
      await prefs.remove('parent_full_name');
    }
    if (prefs.getBool('guardian_sync_pending') != true) {
      for (final key in const [
        'parent_phone',
        'parent_email',
        'parent_city',
        'guardian_relationship',
        'emergency_contact_phone',
      ]) {
        await prefs.remove(key);
      }
    }
    for (final child in _children) {
      if (prefs.getBool('health_sync_pending_${child.id}') != true) {
        for (final prefix in const [
          'health_blood_',
          'health_allergies_',
          'health_conditions_',
          'health_meds_',
          'health_directives_',
          'health_ins_provider_',
          'health_ins_policy_',
          'health_opd_',
          'health_doc_name_',
          'health_doc_phone_',
          'health_hospital_',
          'health_donor_',
          'health_diet_',
          'health_height_',
          'health_weight_',
          'health_sensory_',
        ]) {
          await prefs.remove('$prefix${child.id}');
        }
      }
    }
    await prefs.setBool('profile_dummy_purged_v1', true);
  }

  Future<void> updateChildAvatar(String childId, String newAvatarUrl) async {
    final idx = _children.indexWhere((c) => c.id == childId);
    if (idx != -1) {
      _children[idx] = _children[idx].copyWith(avatarUrl: newAvatarUrl);
      notifyListeners();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('child_avatar_$childId', newAvatarUrl);
      } catch (e) {
        debugPrint('Error saving child avatar to SharedPreferences: $e');
      }
      try {
        await ApiClient().dio.put(
          '/api/v1/parent/students/$childId/avatar',
          data: {'avatar_url': newAvatarUrl},
        );
      } catch (e) {
        debugPrint('[ParentSync] Child avatar sync skipped/offline: $e');
      }
    }
  }

  Future<void> _loadSavedChildAvatars(
      [SharedPreferences? existingPrefs]) async {
    try {
      final prefs = existingPrefs ?? await SharedPreferences.getInstance();
      for (int i = 0; i < _children.length; i++) {
        final saved = prefs.getString('child_avatar_${_children[i].id}');
        if (saved != null && saved.isNotEmpty) {
          _children[i] = _children[i].copyWith(avatarUrl: saved);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  String _parentName = '';
  String get parentName => _parentName;

  void setParentName(String name, {bool save = true}) {
    final clean = name.trim();
    _parentName = clean;
    MessagingIdentity.setParentName(clean);

    if (clean.isNotEmpty && !_hasServerChildren) {
      final parts =
          clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.length >= 2) {
        final surname = parts.last;
        for (int i = 0; i < _children.length; i++) {
          final current = _children[i];
          if (current.id == 'child_1' ||
              current.id == 'child_2' ||
              current.id == 'child_3') {
            final childFirst = current.id == 'child_1'
                ? 'Aarav'
                : (current.id == 'child_2' ? 'Ananya' : 'Rohan');
            _children[i] = current.copyWith(name: '$childFirst $surname');
          }
        }
      }
    }

    if (save) {
      unawaited(ParentSecureStorage.setParentFullName(clean));
    }
    notifyListeners();
  }

  Future<void> _loadSavedParentName() async {
    try {
      final details = await ParentSecureStorage.readGuardianDetails();
      final saved = details['full_name'];
      if (saved != null && saved.trim().isNotEmpty) {
        setParentName(saved, save: false);
      }
      _parentPhone = details['phone'] ?? '';
      _parentEmail = details['email'] ?? '';
      _parentCity = details['city'] ?? '';
      _guardianRelationship = details['relationship'] ?? '';
      _emergencyContactPhone = details['emergency_phone'] ?? '';
      _guardianSyncPending = details['sync_pending'] == 'true';
      notifyListeners();
    } catch (_) {}
  }

  String _parentPhone = '';
  String get parentPhone => _parentPhone;

  String _parentEmail = '';
  String get parentEmail => _parentEmail;

  String _parentCity = '';
  String get parentCity => _parentCity;

  String _guardianRelationship = '';
  String get guardianRelationship => _guardianRelationship;

  String _emergencyContactPhone = '';
  String get emergencyContactPhone => _emergencyContactPhone;

  bool _guardianSyncPending = false;
  bool get hasPendingProfileSync =>
      _guardianSyncPending || _pendingHealthSyncIds.isNotEmpty;
  final Set<String> _pendingHealthSyncIds = {};

  /// Pulls official Guardian, Linked Children, Academic Attendance, Leaves,
  /// Bus Transit, Notices, Notifications & Medical Records from the school server.
  Future<void> fetchProfileFromServer() async {
    try {
      final dio = ApiClient().dio;

      // 1. Sync any locally queued offline changes first
      await syncPendingProfileChanges();

      // 1b. Refresh current authenticated parent profile & linked students
      //     from /api/v1/parent/auth/me in the background (best-effort; never
      //     logs out when offline, timed out, or unimplemented).
      try {
        final meRes = await dio.get('/api/v1/parent/auth/me');
        if (meRes.statusCode == 200 && meRes.data is Map) {
          final bodyMap = Map<String, dynamic>.from(meRes.data as Map);
          final raw = bodyMap['data'] is Map ? bodyMap['data'] : bodyMap;
          final data = Map<String, dynamic>.from(raw as Map);
          final rawSessionId =
              (data['session_id'] ?? bodyMap['session_id'])?.toString().trim();
          if (rawSessionId != null && rawSessionId.isNotEmpty) {
            final currentSessionId =
                await ParentSecureStorage.getAuthSessionId();
            if (currentSessionId == null || currentSessionId.isEmpty) {
              await ParentSecureStorage.setAuthSessionId(rawSessionId);
            }
          }
          final userMap = data['user'] is Map
              ? Map<String, dynamic>.from(data['user'] as Map)
              : null;
          final guardianRaw = data['guardian'] is Map
              ? Map<String, dynamic>.from(data['guardian'] as Map)
              : (userMap ??
                  (data['name'] != null || data['full_name'] != null
                      ? data
                      : null));
          if (guardianRaw != null) {
            await _applyGuardianServerData(guardianRaw);
          }
          final studentsRaw =
              data['students'] ?? data['children'] ?? data['items'];
          if (studentsRaw is List) {
            await _applyServerChildrenList(studentsRaw);
          }
        }
      } catch (e) {
        debugPrint('[ParentSync] auth/me refresh skipped/offline: $e');
      }

      // 2. Fetch guardian info from server
      try {
        final res = await dio.get('/api/v1/parent/guardian');
        if (res.statusCode == 200 && res.data is Map) {
          final raw = res.data['data'] is Map ? res.data['data'] : res.data;
          final data = Map<String, dynamic>.from(raw as Map);
          await _applyGuardianServerData(data);
        }
      } catch (e) {
        debugPrint('[ParentSync] Guardian fetch skipped/offline: $e');
      }

      // 3. Fetch linked children from server
      try {
        final res = await dio.get('/api/v1/parent/students');
        if (res.statusCode == 200) {
          final nested = res.data is Map && res.data['data'] is Map
              ? res.data['data'] as Map
              : null;
          final raw = res.data is Map
              ? (nested?['students'] ??
                  nested?['items'] ??
                  nested?['children'] ??
                  res.data['students'] ??
                  res.data['items'] ??
                  res.data['children'] ??
                  res.data['data'])
              : res.data;
          if (raw is List) {
            await _applyServerChildrenList(raw);
          }
        }
      } catch (e) {
        debugPrint('[ParentSync] Children fetch skipped/offline: $e');
      }

      // 4. Fetch per-child data from server
      for (final child in _children) {
        // 4a. Health record
        try {
          final res = await dio
              .get('/api/v1/parent/students/${child.id}/health-record');
          if (res.statusCode == 200 && res.data is Map) {
            final raw = res.data['data'] is Map ? res.data['data'] : res.data;
            final record = StudentHealthRecord.fromJson(
              child.id,
              Map<String, dynamic>.from(raw as Map),
            );
            _healthRecords[child.id] = record;
            await _persistHealthRecordLocally(child.id, record);
            if (record.bloodGroup.isNotEmpty) {
              final idx = _children.indexWhere((c) => c.id == child.id);
              if (idx != -1) {
                _children[idx] =
                    _children[idx].copyWith(bloodGroup: record.bloodGroup);
              }
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ParentSync] Health fetch skipped for ${child.id}: $e');
          }
        }

        // 4b & 4c. Combined attendance (with fallback to /attendance/today & /attendance/subjects)
        await _fetchChildAttendance(child.id);

        // 4d. Leaves
        try {
          final res =
              await dio.get('/api/v1/parent/students/${child.id}/leaves');
          if (res.statusCode == 200) {
            final raw = res.data is Map
                ? (res.data['requests'] ??
                    res.data['leaves'] ??
                    res.data['data'])
                : res.data;
            if (raw is List) {
              final serverLeaves = raw
                  .whereType<Map>()
                  .map((e) => LeaveRequest.fromJson(
                      Map<String, dynamic>.from(e), child.id))
                  .toList();
              _leaveRequests.removeWhere((l) => l.childId == child.id);
              _leaveRequests.addAll(serverLeaves);
            }
          }
        } catch (_) {}

        // 4e. Bus transit
        try {
          final res =
              await dio.get('/api/v1/parent/students/${child.id}/transit');
          if (res.statusCode == 200 && res.data is Map) {
            final raw = res.data['data'] is Map ? res.data['data'] : res.data;
            final rawMap = Map<String, dynamic>.from(raw as Map);
            final transit = StudentBusTransit.fromJson(child.id, rawMap);
            final isRecentBoarding = transit.isOnBus &&
                DateTime.now().difference(transit.boardedAt).inMinutes <= 2;
            _applyLiveTransitUpdate(
              child.id,
              transit,
              emitLocalPush: isRecentBoarding,
              addInboxEntry: isRecentBoarding,
              rawPayload: rawMap,
              shouldNotifyListeners: false,
            );
          }
        } catch (_) {}

        // 4f. Mentors directory
        try {
          final res =
              await dio.get('/api/v1/parent/students/${child.id}/mentors');
          if (res.statusCode == 200) {
            final raw = res.data is Map
                ? (res.data['mentors'] ?? res.data['data'] ?? res.data['items'])
                : res.data;
            if (raw is List) {
              final serverMentors = raw
                  .whereType<Map>()
                  .map((e) =>
                      FacultyMentor.fromJson(Map<String, dynamic>.from(e)))
                  .where((m) => m.name.isNotEmpty)
                  .toList();
              if (serverMentors.isNotEmpty) {
                _childMentors[child.id] = serverMentors;
              }
            }
          }
        } catch (_) {}

        // 4g. Report card
        try {
          final res =
              await dio.get('/api/v1/parent/students/${child.id}/report-cards');
          if (res.statusCode == 200 && res.data is Map) {
            final raw = res.data['data'] is Map ? res.data['data'] : res.data;
            final card = ParentReportCard.fromJson(
                Map<String, dynamic>.from(raw as Map));
            if (card.subjects.isNotEmpty) {
              _childReportCards[child.id] = card;
            }
          }
        } catch (_) {}

        // 4h. Weekly timetable (Monday..Saturday)
        try {
          final res =
              await dio.get('/api/v1/parent/students/${child.id}/timetable');
          if (res.statusCode == 200 && res.data is Map) {
            final raw = res.data['data'] is Map ? res.data['data'] : res.data;
            if (raw is Map) {
              final schedule = <String, List<PeriodAttendance>>{};
              for (final entry in raw.entries) {
                if (entry.value is List) {
                  schedule[entry.key.toString()] = (entry.value as List)
                      .whereType<Map>()
                      .map((p) => PeriodAttendance.fromJson(
                          Map<String, dynamic>.from(p)))
                      .toList();
                }
              }
              if (schedule.isNotEmpty) {
                _childWeeklyTimetable[child.id] = schedule;
              }
            }
          }
        } catch (_) {}

        // 4i. Daily homework & diary
        try {
          final res =
              await dio.get('/api/v1/parent/students/${child.id}/homework');
          if (res.statusCode == 200) {
            final raw = res.data is Map
                ? (res.data['items'] ??
                    res.data['data'] ??
                    res.data['homework'])
                : res.data;
            if (raw is List) {
              final list = raw
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
              if (list.isNotEmpty) {
                _childHomeworks[child.id] = list;
              }
            }
          }
        } catch (_) {}
      }

      // 5. Notices & Circulars
      try {
        final res = await dio.get(
          '/api/v1/parent/notices',
          queryParameters: {'page': 1, 'per_page': 20},
        );
        if (res.statusCode == 200) {
          final raw = res.data is Map
              ? (res.data['notices'] ?? res.data['data'] ?? res.data['items'])
              : res.data;
          if (raw is List) {
            final serverNotices = raw
                .whereType<Map>()
                .map((e) => CampusNotice.fromJson(Map<String, dynamic>.from(e)))
                .toList();
            if (serverNotices.isNotEmpty) {
              _notices
                ..clear()
                ..addAll(serverNotices);
            }
          }
        }
      } catch (_) {}

      // 6. Campus Notifications Inbox
      try {
        final res = await dio.get('/api/v1/user/notifications',
            queryParameters: {'page': 1, 'per_page': 50, 'unread_first': true});
        if (res.statusCode == 200 && res.data is Map) {
          final raw = res.data['notifications'] ?? res.data['data'];
          if (raw is List) {
            final serverNotifs = raw
                .whereType<Map>()
                .map((e) => ParentNotificationMessage.fromJson(
                    Map<String, dynamic>.from(e)))
                .toList();
            if (serverNotifs.isNotEmpty) {
              _notifications
                ..clear()
                ..addAll(serverNotifs);
            }
          }
        }
      } catch (_) {}

      // 7. Support Contacts, Preferences & Hardware Enrollment + Realtime Socket
      try {
        final res = await dio.get('/api/v1/parent/support/contacts');
        if (res.statusCode == 200) {
          final raw = res.data is Map
              ? (res.data['contacts'] ?? res.data['data'] ?? res.data['items'])
              : res.data;
          if (raw is List) {
            final parsed = raw
                .whereType<Map>()
                .map((c) => {
                      'title': (c['title'] ?? c['name'] ?? '').toString(),
                      'phone': (c['phone'] ?? '').toString(),
                    })
                .where((c) => c['title']!.isNotEmpty && c['phone']!.isNotEmpty)
                .toList();
            if (parsed.isNotEmpty) {
              _supportContacts
                ..clear()
                ..addAll(parsed);
            }
          }
        }
      } catch (_) {}

      try {
        final res = await dio.get('/api/v1/parent/preferences');
        if (res.statusCode == 200 && res.data is Map) {
          final raw = res.data['data'] is Map ? res.data['data'] : res.data;
          final data = Map<String, dynamic>.from(raw as Map);
          if (data['daily_attendance_alerts'] is bool) {
            _dailyAttendanceAlerts = data['daily_attendance_alerts'] as bool;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool(
              'daily_attendance_alerts_enabled',
              _dailyAttendanceAlerts,
            );
          }
          final themeStr = data['theme_mode']?.toString().toLowerCase();
          if (themeStr == 'dark' || themeStr == 'light') {
            ThemeController.setDarkMode(themeStr == 'dark');
          }
          if (data['visible_child_ids'] is List) {
            final valid = (data['visible_child_ids'] as List)
                .map((e) => e.toString())
                .where((id) => _children.any((c) => c.id == id))
                .toSet();
            if (valid.isNotEmpty) {
              _visibleChildIds
                ..clear()
                ..addAll(valid);
              await ParentSecureStorage.writeVisibleChildIds(valid.toList());
              final visible = children;
              if (visible.isNotEmpty &&
                  !visible.any((c) => c.id == _activeChildId)) {
                _activeChildId = visible.first.id;
              }
            }
          }
        }
      } catch (_) {}

      unawaited(KeyEnrollmentService.synchronizeWithServer());
      if (!WebSocketService().isConnected) {
        WebSocketService().connectMessaging();
      }

      notifyListeners();
    } catch (e) {
      debugPrint('[ParentSync] fetchProfileFromServer error: $e');
    }
  }

  Future<ChildProfile?> fetchStudentDetail(String childId) async {
    try {
      final res = await ApiClient().dio.get('/api/v1/parent/students/$childId');
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['data'] is Map
            ? res.data['data']
            : (res.data['student'] is Map ? res.data['student'] : res.data);
        final profile = ChildProfile.fromJson(
          Map<String, dynamic>.from(raw as Map),
        );
        if (profile.id.isNotEmpty) {
          final idx = _children.indexWhere((c) => c.id == profile.id);
          if (idx != -1) {
            _children[idx] = profile;
          } else {
            _children.add(profile);
          }
          notifyListeners();
          return profile;
        }
      }
    } catch (e) {
      debugPrint('[ParentSync] Student detail fetch failed for $childId: $e');
    }
    return null;
  }

  Future<void> _applyServerChildrenList(List raw) async {
    final serverChildren = raw
        .whereType<Map>()
        .map((e) => ChildProfile.fromJson(Map<String, dynamic>.from(e)))
        .where((c) => c.id.isNotEmpty && c.name.isNotEmpty)
        .toList();
    if (serverChildren.isEmpty) return;

    // Dedupe: skip if the list is identical to current children.
    final currentIds = _children.map((c) => c.id).toList();
    final newIds = serverChildren.map((c) => c.id).toList();
    if (currentIds.length == newIds.length &&
        currentIds.toSet().containsAll(newIds) &&
        newIds.toSet().containsAll(currentIds)) {
      // Same set of children — only update fields if changed, no notify storm.
      bool changed = false;
      for (final sc in serverChildren) {
        final idx = _children.indexWhere((c) => c.id == sc.id);
        if (idx >= 0 && _children[idx] != sc) {
          _children[idx] = sc;
          changed = true;
        }
      }
      if (changed) notifyListeners();
      return;
    }

    _children
      ..clear()
      ..addAll(serverChildren);
    _hasServerChildren = true;
    _childrenLoaded = true;
    if (!_children.any((c) => c.id == _activeChildId)) {
      _activeChildId = _children.first.id;
    }
    await ParentSecureStorage.writeLinkedChildrenJson(
      jsonEncode(_children.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> _applyGuardianServerData(Map<String, dynamic> data) async {
    final name = (data['name'] ?? data['full_name'] ?? '').toString().trim();
    final phone = (data['phone'] ?? data['mobile'] ?? '').toString().trim();
    final email = (data['email'] ?? '').toString().trim();
    final city = (data['city'] ?? data['address'] ?? '').toString().trim();
    final rel = (data['relationship'] ?? '').toString().trim();
    final emerg = (data['emergency_phone'] ?? data['emergencyPhone'] ?? '')
        .toString()
        .trim();

    if (name.isNotEmpty) setParentName(name, save: true);
    _parentPhone = phone;
    _parentEmail = email;
    _parentCity = city;
    _guardianRelationship = rel;
    _emergencyContactPhone = emerg;
    _guardianSyncPending = false;
    final primaryChildId = data['primary_child_id']?.toString().trim() ?? '';
    if (primaryChildId.isNotEmpty &&
        _visibleChildIds.isEmpty &&
        _children.any((c) => c.id == primaryChildId)) {
      _activeChildId = primaryChildId;
    }

    await ParentSecureStorage.writeGuardianDetails(
      phone: _parentPhone,
      email: _parentEmail,
      city: _parentCity,
      relationship: _guardianRelationship,
      emergencyPhone: _emergencyContactPhone,
      syncPending: false,
    );
  }

  Future<bool> _pushGuardianToServer() async {
    try {
      final res = await ApiClient().dio.put(
        '/api/v1/parent/guardian',
        data: {
          'name': _parentName,
          'phone': _parentPhone,
          'email': _parentEmail,
          'city': _parentCity,
          'relationship': _guardianRelationship,
          'emergency_phone': _emergencyContactPhone,
        },
      );
      return res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 300;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ParentSync] Guardian sync to server deferred: $e');
      }
      return false;
    }
  }

  Future<bool> _pushHealthToServer(
      String childId, StudentHealthRecord record) async {
    try {
      final res = await ApiClient().dio.put(
            '/api/v1/parent/students/$childId/health-record',
            data: record.toJson(),
          );
      return res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 300;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[ParentSync] Health sync to server deferred for $childId: $e');
      }
      return false;
    }
  }

  /// Retries syncing any pending local edits to the server.
  Future<void> syncPendingProfileChanges() async {
    if (_guardianSyncPending) {
      final ok = await _pushGuardianToServer();
      if (ok) {
        _guardianSyncPending = false;
        await ParentSecureStorage.setGuardianSyncPending(false);
      }
    }
    for (final childId in _pendingHealthSyncIds.toList()) {
      final record = _healthRecords[childId];
      if (record != null) {
        final ok = await _pushHealthToServer(childId, record);
        if (ok) {
          _pendingHealthSyncIds.remove(childId);
          await ParentSecureStorage.setHealthSyncPending(childId, false);
        }
      }
    }
  }

  /// Saves guardian edits locally and immediately syncs to server.
  /// Returns true if server sync succeeded, false if queued offline.
  Future<bool> updateGuardianInfo({
    required String name,
    required String phone,
    required String email,
    required String city,
    required String relationship,
    required String emergencyPhone,
  }) async {
    setParentName(name, save: true);
    _parentPhone = phone.trim();
    _parentEmail = email.trim();
    _parentCity = city.trim();
    _guardianRelationship = relationship.trim();
    _emergencyContactPhone = emergencyPhone.trim();
    notifyListeners();

    try {
      await ParentSecureStorage.writeGuardianDetails(
        phone: _parentPhone,
        email: _parentEmail,
        city: _parentCity,
        relationship: _guardianRelationship,
        emergencyPhone: _emergencyContactPhone,
      );

      final synced = await _pushGuardianToServer();
      _guardianSyncPending = !synced;
      await ParentSecureStorage.setGuardianSyncPending(_guardianSyncPending);
      notifyListeners();
      return synced;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error saving guardian info: $e');
      }
      return false;
    }
  }

  // Student Health & Emergency Vault Records (empty by default until server/user populates)
  final Map<String, StudentHealthRecord> _healthRecords = {};

  StudentHealthRecord healthRecordForChild(String childId) {
    if (!_healthRecords.containsKey(childId)) {
      _healthRecords[childId] = StudentHealthRecord(childId: childId);
    }
    return _healthRecords[childId]!;
  }

  StudentHealthRecord get activeChildHealthRecord =>
      healthRecordForChild(_activeChildId);

  Future<void> _persistHealthRecordLocally(
      String childId, StudentHealthRecord record) async {
    await ParentSecureStorage.writeHealthRecord(childId, record);
  }

  /// Saves health record locally and immediately syncs to server.
  /// Returns true if server sync succeeded, false if queued offline.
  Future<bool> updateChildHealthRecord(
      String childId, StudentHealthRecord record) async {
    _healthRecords[childId] = record;

    final idx = _children.indexWhere((c) => c.id == childId);
    if (idx != -1 && record.bloodGroup.isNotEmpty) {
      _children[idx] = _children[idx].copyWith(bloodGroup: record.bloodGroup);
    }
    notifyListeners();

    try {
      await _persistHealthRecordLocally(childId, record);
      final synced = await _pushHealthToServer(childId, record);
      if (synced) {
        _pendingHealthSyncIds.remove(childId);
      } else {
        _pendingHealthSyncIds.add(childId);
      }
      await ParentSecureStorage.setHealthSyncPending(childId, !synced);
      notifyListeners();
      return synced;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error saving health record: $e');
      }
      return false;
    }
  }

  Future<void> _loadSavedHealthRecords() async {
    try {
      for (final child in _children) {
        final stored = await ParentSecureStorage.readHealthRecord(child.id);
        final pending = await ParentSecureStorage.isHealthSyncPending(child.id);
        if (pending) {
          _pendingHealthSyncIds.add(child.id);
        }
        if (stored != null) {
          _healthRecords[child.id] = stored;
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;
  bool _childrenLoaded = false;
  bool get childrenLoaded => _childrenLoaded;

  String _activeChildId = ''; // set when children load
  String get activeChildId => _activeChildId;

  final List<ChildProfile> _children = [];
  final Set<String> _visibleChildIds = {};

  /// Full list of linked children before display filtering.
  List<ChildProfile> get allChildren => List.unmodifiable(_children);

  /// Visible children currently selected to display across the app.
  List<ChildProfile> get children {
    if (_visibleChildIds.isEmpty) return List.unmodifiable(_children);
    final filtered =
        _children.where((c) => _visibleChildIds.contains(c.id)).toList();
    if (filtered.isEmpty && _children.isNotEmpty) {
      return List.unmodifiable([_children.first]);
    }
    return List.unmodifiable(filtered);
  }

  bool isChildVisible(String childId) =>
      _visibleChildIds.isEmpty || _visibleChildIds.contains(childId);

  Future<void> _loadSavedVisibleChildIds() async {
    try {
      final saved = await ParentSecureStorage.readVisibleChildIds();
      if (saved.isEmpty) return;
      final valid =
          saved.where((id) => _children.any((c) => c.id == id)).toSet();
      if (valid.isNotEmpty) {
        _visibleChildIds
          ..clear()
          ..addAll(valid);
        final visible = children;
        if (visible.isNotEmpty && !visible.any((c) => c.id == _activeChildId)) {
          _activeChildId = visible.first.id;
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setVisibleChildren(Set<String> selectedIds) async {
    final valid =
        selectedIds.where((id) => _children.any((c) => c.id == id)).toSet();
    if (valid.isEmpty) return;

    _visibleChildIds
      ..clear()
      ..addAll(valid);

    final visible = children;
    if (visible.isNotEmpty && !visible.any((c) => c.id == _activeChildId)) {
      _activeChildId = visible.first.id;
    }
    notifyListeners();

    try {
      await ParentSecureStorage.writeVisibleChildIds(valid.toList());
    } catch (_) {}

    unawaited(_syncPreferencesToServer());
  }

  bool _dailyAttendanceAlerts = true;
  bool get dailyAttendanceAlerts => _dailyAttendanceAlerts;

  Future<void> setDailyAttendanceAlerts(bool enabled) async {
    _dailyAttendanceAlerts = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('daily_attendance_alerts_enabled', enabled);
    } catch (_) {}
    unawaited(_syncPreferencesToServer());
  }

  Future<void> syncPreferences() => _syncPreferencesToServer();

  Future<void> _syncPreferencesToServer() async {
    try {
      await ApiClient().dio.put(
        '/api/v1/parent/preferences',
        data: {
          'visible_child_ids': (_visibleChildIds.isNotEmpty
                  ? _visibleChildIds
                  : _children.map((c) => c.id))
              .toList(),
          'daily_attendance_alerts': _dailyAttendanceAlerts,
          'theme_mode': ThemeController.themeMode.value == ThemeMode.dark
              ? 'dark'
              : 'light',
          'biometric_enabled': false,
        },
      );
    } catch (_) {}
  }

  ChildProfile get activeChild {
    final visible = children;
    if (visible.isNotEmpty) {
      return visible.firstWhere(
        (c) => c.id == _activeChildId,
        orElse: () => visible.first,
      );
    }
    if (_children.isNotEmpty) {
      return _children.firstWhere(
        (c) => c.id == _activeChildId,
        orElse: () => _children.first,
      );
    }
    return const ChildProfile(
      id: '',
      name: '',
      rollNumber: '',
      program: '',
      semester: '',
      avatarUrl: '',
      bloodGroup: '',
      mentorName: '',
      mentorPhone: '',
      overallAttendance: 0,
      academicYear: '',
    );
  }

  // Today's classes for active child
  final Map<String, List<PeriodAttendance>> _childTodayClasses = {};
  List<PeriodAttendance> get todayClasses =>
      _childTodayClasses[_activeChildId] ?? [];

  // Subject attendance for active child
  final Map<String, List<SubjectAttendance>> _childSubjects = {};
  List<SubjectAttendance> get subjects => _childSubjects[_activeChildId] ?? [];

  // Leave requests for active child (newest applications first)
  final List<LeaveRequest> _leaveRequests = [];
  List<LeaveRequest> get activeChildLeaveRequests {
    final list =
        _leaveRequests.where((l) => l.childId == _activeChildId).toList();
    list.sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
    return list;
  }

  Future<void> refreshActiveChildLeaves() => _fetchChildLeaves(_activeChildId);

  // College notices (global for parents)
  final List<CampusNotice> _notices = [];
  List<CampusNotice> get notices => List.unmodifiable(_notices);

  // Campus support contacts (hydrated from /api/v1/parent/support/contacts)
  final List<Map<String, String>> _supportContacts = [
    {'title': 'Academic Office Helpdesk', 'phone': '+91 80 2345 6789'},
    {'title': 'Student Health Centre', 'phone': '+91 80 2345 6700'},
    {'title': 'Dean of Student Affairs', 'phone': '+91 80 2345 6750'},
  ];
  List<Map<String, String>> get supportContacts =>
      List.unmodifiable(_supportContacts);

  // Faculty mentors (per-child server list with global fallback)
  final List<FacultyMentor> _mentors = [];
  final Map<String, List<FacultyMentor>> _childMentors = {};
  List<FacultyMentor> get mentors {
    final serverList = _childMentors[_activeChildId];
    if (serverList != null && serverList.isNotEmpty) {
      return List.unmodifiable(serverList);
    }
    return List.unmodifiable(_mentors);
  }

  // Server-backed Report Cards, Weekly Timetable & Homework
  final Map<String, ParentReportCard> _childReportCards = {};
  ParentReportCard? reportCardForChild(String childId) =>
      _childReportCards[childId];

  final Map<String, Map<String, List<PeriodAttendance>>> _childWeeklyTimetable =
      {};
  Map<String, List<PeriodAttendance>>? weeklyTimetableForChild(
          String childId) =>
      _childWeeklyTimetable[childId];

  final Map<String, List<Map<String, dynamic>>> _childHomeworks = {};
  List<Map<String, dynamic>>? homeworksForChild(String childId) =>
      _childHomeworks[childId];

  // Notifications from Faculty & Authorities
  final List<ParentNotificationMessage> _notifications = [];
  List<ParentNotificationMessage> get notifications =>
      List.unmodifiable(_notifications);
  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.isRead && !n.isArchived).length;
  int get archivedNotificationsCount =>
      _notifications.where((n) => n.isArchived).length;

  void markNotificationAsRead(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1 && !_notifications[idx].isRead) {
      _notifications[idx].isRead = true;
      notifyListeners();
      unawaited(ApiClient()
          .dio
          .patch('/api/v1/user/notifications/$id/read')
          .then<void>((_) {})
          .catchError((_) {}));
    }
  }

  void markAllNotificationsAsRead() {
    bool changed = false;
    for (var n in _notifications) {
      if (!n.isRead && !n.isArchived) {
        n.isRead = true;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      unawaited(ApiClient()
          .dio
          .post('/api/v1/user/notifications/mark-all-read')
          .then<void>((_) {})
          .catchError((_) {}));
    }
  }

  void toggleNotificationRead(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _notifications[idx].isRead = !_notifications[idx].isRead;
      notifyListeners();
      if (_notifications[idx].isRead) {
        unawaited(ApiClient()
            .dio
            .patch('/api/v1/user/notifications/$id/read')
            .then<void>((_) {})
            .catchError((_) {}));
      }
    }
  }

  void toggleNotificationStar(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _notifications[idx].isStarred = !_notifications[idx].isStarred;
      notifyListeners();
      unawaited(ApiClient()
          .dio
          .patch('/api/v1/user/notifications/$id/star',
              data: {'is_starred': _notifications[idx].isStarred})
          .then<void>((_) {})
          .catchError((_) {}));
    }
  }

  void archiveNotification(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _notifications[idx].isArchived = true;
      notifyListeners();
      unawaited(ApiClient()
          .dio
          .patch('/api/v1/user/notifications/$id/archive',
              data: {'is_archived': true})
          .then<void>((_) {})
          .catchError((_) {}));
    }
  }

  void unarchiveNotification(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1) {
      _notifications[idx].isArchived = false;
      notifyListeners();
      unawaited(ApiClient()
          .dio
          .patch('/api/v1/user/notifications/$id/archive',
              data: {'is_archived': false})
          .then<void>((_) {})
          .catchError((_) {}));
    }
  }

  void clearReadNotifications() {
    _notifications.removeWhere((n) => n.isRead && !n.isArchived);
    notifyListeners();
    unawaited(() async {
      try {
        await ApiClient().dio.delete('/api/v1/user/notifications/clear-read');
      } on DioException catch (e) {
        if (e.response?.statusCode == 405 || e.response?.statusCode == 404) {
          try {
            await ApiClient().dio.post('/api/v1/user/notifications/clear-read');
          } catch (_) {}
        }
      } catch (_) {}
    }());
  }

  void deleteNotification(String id) {
    _notifications.removeWhere((n) => n.id == id);
    notifyListeners();
    unawaited(ApiClient()
        .dio
        .delete('/api/v1/user/notifications/$id')
        .then<void>((_) {})
        .catchError((_) {}));
  }

  void addNotification(ParentNotificationMessage message) {
    _notifications.insert(0, message);
    notifyListeners();
  }

  // Real-time Bus Transit Tracking
  final Map<String, StudentBusTransit> _childTransits = {};

  /// In-app ETA card state (active child). Updated by transit sync.
  final ValueNotifier<TripEtaViewData?> activeEtaCard =
      ValueNotifier<TripEtaViewData?>(null);
  final Map<String, double> _etaProgressByChild = {};

  /// Progress derived from live bus coordinates (0..1). Shared by the
  /// in-app ETA card and the Android notification so both bars move together.
  double etaProgressFor(String childId) => _etaProgressByChild[childId] ?? 0.0;

  double _lastEtaProgress = 0.0;
  String? _lastEtaTripId;
  Timer? _transitSimulationTimer;
  Timer? _liveTransitPollTimer;
  Duration? _activePollInterval;
  final Map<String, Timer> _reachedAutoExitTimers = {};
  final Map<String, int> _unconfirmedOffBusCounts = {};
  final Map<String, DateTime> _lastLivePositionFixAt = {};
  final Map<String, String> _lastLocationTripId = {};
  final Map<String, String> _lastLocationRunId = {};
  final Map<String, int> _lastLocationSeq = {};
  final Map<String, DateTime> _lastLocationWallAt = {};
  // Last accepted GPS fix per child (lat, lng, received-at, tripId). Used to
  // reject implausible/backward position jumps from stale polls.
  final Map<String, (double, double, DateTime, String)> _lastAcceptedFix = {};
  final Set<String> _reboardResetPending = {};
  final Map<String, bool> _busOnlineState = {};
  final Map<String, DateTime> _busLastSeenState = {};
  bool _disposed = false;
  final Set<String> _notifiedTransitStages = {};

  StudentBusTransit? get activeChildTransit => _childTransits[_activeChildId];
  StudentBusTransit? childTransit(String childId) => _childTransits[childId];
  bool get isChildOnBus => _childTransits[_activeChildId]?.isOnBus ?? false;
  bool isChildIdOnBus(String childId) =>
      _childTransits[childId]?.isOnBus ?? false;

  /// First child currently on an active bus trip, if any.
  String? get onBusChildId {
    for (final e in _childTransits.entries) {
      if (e.value.isOnBus) return e.key;
    }
    return null;
  }

  StudentBusTransit? get onBusTransit {
    final id = onBusChildId;
    return id == null ? null : _childTransits[id];
  }

  bool get _isWsConnected =>
      _isWsConnectedOverride?.call() ?? WebSocketService().isConnected;

  @visibleForTesting
  Duration? get activeTransitPollIntervalForTest => _activePollInterval;

  @visibleForTesting
  void handleWsConnectionStateForTest(WsConnectionState state) =>
      _handleWsConnectionState(state);

  @visibleForTesting
  void handleWsEventForTest(WebSocketEvent event) => _handleWsEvent(event);

  /// Applies an incoming transit FCM payload (e.g. from tapping a notification).
  void applyTransitNotificationPayload(Map<String, dynamic> data) =>
      _handleFcmEvent(data);

  @visibleForTesting
  void handleFcmEventForTest(Map<String, dynamic> data) =>
      _handleFcmEvent(data);

  Future<void> fetchChildTransit(
    String childId, {
    bool notifyAlert = true,
  }) async {
    if (_disposed || childId.trim().isEmpty) return;
    try {
      final dio = ApiClient().dio;
      final res = await dio.get('/api/v1/parent/students/$childId/transit');
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['data'] is Map ? res.data['data'] : res.data;
        final rawMap = Map<String, dynamic>.from(raw as Map);
        final transit = StudentBusTransit.fromJson(childId, rawMap);
        _applyLiveTransitUpdate(
          childId,
          transit,
          emitLocalPush: notifyAlert,
          addInboxEntry: notifyAlert,
          rawPayload: rawMap,
        );
      }
    } catch (_) {}
  }

  bool _initialTransitLoaded = false;

  /// True once the first full transit refresh has completed. The dashboard
  /// shows a loading placeholder until then instead of flashing the
  /// Enrolled card before (possibly) switching to the live bus map.
  bool get initialTransitLoaded => _initialTransitLoaded;
  bool get hasServerChildren => _hasServerChildren;

  Future<void> refreshActiveTransit() async {
    if (_disposed) return;
    try {
      final liveIds = _childTransits.entries
          .where((e) => e.value.isOnBus && e.value.isServerStream)
          .map((e) => e.key)
          .toSet();
      if (_hasServerChildren) {
        // Cold start/resume: the on-bus child may not be the selected child,
        // so refresh every visible child's transit (few children; cheap).
        liveIds.addAll(children.map((c) => c.id));
        if (_activeChildId.isNotEmpty) liveIds.add(_activeChildId);
      }
      for (final childId in liveIds) {
        if (_disposed) return;
        await fetchChildTransit(childId, notifyAlert: true);
      }
    } finally {
      // Only release the placeholder once real (cached/server) children are
      // known AND a refresh ran for them. A refresh that raced ahead of
      // child loading (dummy seed ids) must not lift the placeholder.
      if (!_initialTransitLoaded && !_disposed && _hasServerChildren) {
        _initialTransitLoaded = true;
        notifyListeners();
      }
    }
  }

  void _handleWsConnectionState(WsConnectionState state) {
    if (_disposed) return;
    if (state == WsConnectionState.connected) {
      unawaited(refreshActiveTransit());
    }
    _syncLiveTransitPolling();
  }

  void _syncLiveTransitPolling() {
    if (_disposed) return;
    final hasLiveBus =
        _childTransits.values.any((t) => t.isOnBus && t.isServerStream);
    if (hasLiveBus) {
      final desiredInterval = _isWsConnected
          ? const Duration(seconds: 60)
          : const Duration(seconds: 12);
      if (_liveTransitPollTimer == null ||
          !_liveTransitPollTimer!.isActive ||
          _activePollInterval != desiredInterval) {
        _liveTransitPollTimer?.cancel();
        _activePollInterval = desiredInterval;
        _liveTransitPollTimer = Timer.periodic(
          desiredInterval,
          (_) {
            if (_disposed) return;
            unawaited(refreshActiveTransit());
          },
        );
      }
    } else {
      _liveTransitPollTimer?.cancel();
      _liveTransitPollTimer = null;
      _activePollInterval = null;
    }
  }

  void _resetLocationSeqTracking(String childId) {
    _lastLocationSeq.remove(childId);
    _lastLocationRunId.remove(childId);
    _lastLocationWallAt.remove(childId);
    _lastAcceptedFix.remove(childId);
  }

  void _applyLiveTransitUpdate(
    String childId,
    StudentBusTransit incoming, {
    required bool emitLocalPush,
    required bool addInboxEntry,
    Map<String, dynamic>? rawPayload,
    bool shouldNotifyListeners = true,
  }) {
    if (_disposed) return;
    _transitSimulationTimer?.cancel();
    _transitSimulationTimer = null;

    var incomingTransit = incoming;
    final previous = _childTransits[childId];
    if (previous != null &&
        previous.isServerStream &&
        incomingTransit.tripId != null &&
        incomingTransit.tripId!.isNotEmpty &&
        _lastLocationTripId[childId] != null &&
        _lastLocationTripId[childId] != incomingTransit.tripId) {
      _resetLocationSeqTracking(childId);
      _reboardResetPending.remove(childId);
      _lastLocationTripId[childId] = incomingTransit.tripId!;
    } else if (incomingTransit.tripId != null &&
        incomingTransit.tripId!.isNotEmpty) {
      _lastLocationTripId[childId] = incomingTransit.tripId!;
    }

    // Reset seq tracking on confirmed arrival (OUT) and on a new IN after OUT.
    final isNewInAfterOut = incomingTransit.isOnBus &&
        !incomingTransit.isConfirmedArrival &&
        (_reboardResetPending.remove(childId) ||
            (previous != null &&
                (!previous.isOnBus || previous.isConfirmedArrival)) ||
            (incomingTransit.stage == TransitStage.boarded &&
                previous != null &&
                incomingTransit.hasExplicitBoardedAt &&
                incomingTransit.boardedAt.isAfter(
                    previous.boardedAt.add(const Duration(seconds: 1)))));
    if (incomingTransit.isConfirmedArrival) {
      _resetLocationSeqTracking(childId);
      _reboardResetPending.add(childId);
    } else if (isNewInAfterOut) {
      _resetLocationSeqTracking(childId);
    }

    final incomingRunId = incomingTransit.runId;
    final prevRunId = _lastLocationRunId[childId] ?? previous?.runId;
    final runChanged = incomingRunId != null &&
        incomingRunId.isNotEmpty &&
        prevRunId != null &&
        prevRunId.isNotEmpty &&
        incomingRunId != prevRunId;
    if (runChanged) {
      _lastLocationSeq.remove(childId);
      _lastLocationWallAt.remove(childId);
    }
    if (incomingRunId != null && incomingRunId.isNotEmpty) {
      _lastLocationRunId[childId] = incomingRunId;
    }

    // Never allow /transit polls or stale snapshots to overwrite newer WS coordinates
    // within the same trip_id and run_id.
    final knownSeq = _lastLocationSeq[childId];
    final sameTripAsPrevious = previous == null ||
        incomingTransit.tripId == null ||
        previous.tripId == null ||
        incomingTransit.tripId == previous.tripId;
    final sameRunAsKnown = incomingRunId == null ||
        prevRunId == null ||
        incomingRunId == prevRunId;
    if (previous != null &&
        previous.isServerStream &&
        previous.isOnBus &&
        sameTripAsPrevious &&
        sameRunAsKnown &&
        !isNewInAfterOut &&
        !incomingTransit.isConfirmedArrival &&
        incomingTransit.lastSeq != null &&
        knownSeq != null &&
        incomingTransit.lastSeq! <= knownSeq) {
      incomingTransit = incomingTransit.copyWith(
        currentLat: previous.currentLat,
        currentLng: previous.currentLng,
        currentSpeed: previous.currentSpeed,
        isMoving: previous.isMoving,
        heading: previous.heading,
        lastSeq: previous.lastSeq,
        runId: previous.runId,
        lastFixReceivedAt: previous.lastFixReceivedAt,
        updateIntervalMs: previous.updateIntervalMs,
      );
    } else if (!incomingTransit.isConfirmedArrival &&
        incomingTransit.lastSeq != null &&
        (knownSeq == null || incomingTransit.lastSeq! > knownSeq)) {
      _lastLocationSeq[childId] = incomingTransit.lastSeq!;
    }

    // Monotonic position guard (observed on device: bus moving forwards then
    // jumping backwards between WS frames and REST polls). Reject a fix when:
    //  - implied speed from the last accepted fix is implausible (>140 km/h), or
    //  - it has no newer sequence and moves the bus >150 m farther from the
    //    destination than the last accepted fix while the bus was moving.
    // Rejected fixes keep the previous position/speed so the puck never
    // teleports backwards; other trip fields still update.
    if (previous != null &&
        previous.isServerStream &&
        previous.isOnBus &&
        incomingTransit.isOnBus &&
        !incomingTransit.isConfirmedArrival &&
        sameTripAsPrevious &&
        sameRunAsKnown &&
        !isNewInAfterOut &&
        incomingTransit.currentLat.abs() > 0.0001 &&
        incomingTransit.currentLng.abs() > 0.0001) {
      final lastFix = _lastAcceptedFix[childId];
      final tripKey = incomingTransit.tripId ?? previous.tripId ?? '';
      var rejectPosition = false;
      if (lastFix != null && lastFix.$4 == tripKey) {
        final dtSec = _clock().difference(lastFix.$3).inMilliseconds / 1000.0;
        final hopKm = _haversineKm(lastFix.$1, lastFix.$2,
            incomingTransit.currentLat, incomingTransit.currentLng);
        final impliedKmh =
            dtSec > 0.5 ? (hopKm / dtSec) * 3600.0 : double.infinity;
        if (impliedKmh > 140) rejectPosition = true;

        final destLat = incomingTransit.destLat;
        final destLng = incomingTransit.destLng;
        final hasDest = destLat.abs() > 0.0001 || destLng.abs() > 0.0001;
        if (!rejectPosition &&
            hasDest &&
            incomingTransit.lastSeq == null &&
            previous.isVehicleMoving) {
          final prevToDest =
              _haversineKm(lastFix.$1, lastFix.$2, destLat, destLng);
          final newToDest = _haversineKm(incomingTransit.currentLat,
              incomingTransit.currentLng, destLat, destLng);
          if (newToDest > prevToDest + 0.15) rejectPosition = true;
        }
      }
      if (rejectPosition) {
        incomingTransit = incomingTransit.copyWith(
          currentLat: previous.currentLat,
          currentLng: previous.currentLng,
          currentSpeed: previous.currentSpeed,
          isMoving: previous.isMoving,
          heading: previous.heading,
        );
      } else {
        _lastAcceptedFix[childId] = (
          incomingTransit.currentLat,
          incomingTransit.currentLng,
          _clock(),
          tripKey,
        );
      }
    }

    if (incomingTransit.isOnBus) {
      _unconfirmedOffBusCounts[childId] = 0;
      if (incomingTransit.hasValidGps ||
          previous == null ||
          !previous.isOnBus) {
        _lastLivePositionFixAt[childId] = _clock();
      }
    } else if (previous != null &&
        previous.isOnBus &&
        previous.isServerStream &&
        !incomingTransit.isConfirmedArrival) {
      final streak = (_unconfirmedOffBusCounts[childId] ?? 0) + 1;
      final lastFixAt = _lastLivePositionFixAt[childId] ?? previous.boardedAt;
      final noFixAge = _clock().difference(lastFixAt);
      final staleNoFix = noFixAge >= const Duration(minutes: 5);
      if (streak < 3 && !staleNoFix) {
        _unconfirmedOffBusCounts[childId] = streak;
        if (kDebugMode) {
          debugPrint(
            '[ParentTransit] Ignored unconfirmed is_on_bus=false during IN trip '
            'for child=$childId (streak=$streak/3, noFixAge=${noFixAge.inSeconds}s, '
            'stage=${incomingTransit.stage.name}, reachedAt=${incomingTransit.reachedAt})',
          );
        }
        return;
      }
      if (kDebugMode) {
        debugPrint(
          '[ParentTransit] Releasing stale live trip for child=$childId '
          '(unconfirmedStreak=$streak, noFixAge=${noFixAge.inSeconds}s)',
        );
      }
      _unconfirmedOffBusCounts.remove(childId);
      _lastLivePositionFixAt.remove(childId);
    } else if (incomingTransit.isConfirmedArrival) {
      _unconfirmedOffBusCounts.remove(childId);
      _lastLivePositionFixAt.remove(childId);
    }
    var transit = (previous != null && previous.isServerStream)
        ? incomingTransit.mergeWithPrevious(previous)
        : incomingTransit;
    final confirmedEnd =
        transit.isServerStream ? transit.isConfirmedArrival : transit.isReached;
    if (confirmedEnd &&
        transit.reachedAt == null &&
        transit.deboardedAt == null) {
      transit = transit.copyWith(reachedAt: DateTime.now());
    }
    // Keep ZomatoBusTrackingCard visible for 5 s on OUT arrival before
    // returning to Enrolled Student card (matches FullscreenOnlyMapView).
    if (previous != null &&
        previous.isOnBus &&
        confirmedEnd &&
        !transit.isOnBus) {
      transit = transit.copyWith(isOnBus: true);
    }
    _childTransits[childId] = transit;
    _syncLiveTransitPolling();
    _updateBusTripProgressNotification(childId, transit);

    if (transit.isOnBus && confirmedEnd) {
      _reachedAutoExitTimers[childId] ??= Timer(
        const Duration(seconds: 5),
        () {
          _reachedAutoExitTimers.remove(childId);
          if (_disposed) return;
          final active = _childTransits[childId];
          final activeConfirmed = active != null &&
              (active.isServerStream
                  ? active.isConfirmedArrival
                  : active.isReached);
          if (active != null && active.isOnBus && activeConfirmed) {
            tapRfidDeboardBus(childId);
          }
        },
      );
    } else {
      _reachedAutoExitTimers.remove(childId)?.cancel();
    }

    final isBoardingTransition = transit.isOnBus &&
        (previous == null || !previous.isOnBus || !previous.isServerStream);
    final isStageTransition = previous != null &&
        previous.isServerStream &&
        previous.stage != transit.stage &&
        (transit.stage == TransitStage.approachingCampus ||
            transit.stage == TransitStage.droppedAtCampus ||
            transit.stage == TransitStage.reachedSchool ||
            transit.stage == TransitStage.reachedHome);
    final isInitialReached = previous == null &&
        (transit.stage == TransitStage.droppedAtCampus ||
            transit.stage == TransitStage.reachedSchool ||
            transit.stage == TransitStage.reachedHome);

    if (isBoardingTransition || isStageTransition || isInitialReached) {
      final stageKey = isBoardingTransition ? 'boarded' : transit.stage.name;
      final tripKey = (transit.tripId?.isNotEmpty == true)
          ? transit.tripId!
          : '${transit.boardedAt.millisecondsSinceEpoch ~/ 60000}';
      final dedupKey = '$childId:$tripKey:$stageKey';

      if (!_notifiedTransitStages.contains(dedupKey)) {
        _notifiedTransitStages.add(dedupKey);
        final child = _children.firstWhere(
          (c) => c.id == childId,
          orElse: () => _children.first,
        );
        final pickup = transit.pickupLocation.trim().isNotEmpty
            ? transit.pickupLocation.trim()
            : (transit.routeName.trim().isNotEmpty
                ? transit.routeName.trim()
                : 'Pick Up Point');
        final busLabel = transit.busNumber.trim().isNotEmpty
            ? transit.busNumber.trim()
            : 'school bus';
        final destLabel = transit.destinationCampus.trim().isNotEmpty
            ? transit.destinationCampus.trim()
            : transit.destinationTitle;

        final String alertTitle;
        final String alertBody;
        if (transit.isReached) {
          alertTitle = transit.reachedCelebrationTitle;
          alertBody =
              '${child.name} safely alighted from $busLabel at $destLabel.';
        } else if (transit.stage == TransitStage.approachingCampus) {
          alertTitle = 'Bus Approaching ${transit.destinationTitle}';
          alertBody = '${child.name}\'s bus ($busLabel) is nearing $destLabel.';
        } else {
          alertTitle = 'Bus Started from $pickup';
          alertBody =
              '${child.name} tapped RFID and boarded $busLabel. Live GPS tracking is active.';
        }

        if (addInboxEntry) {
          final inboxId = 'transit_${dedupKey.hashCode}';
          if (!_notifications.any((n) => n.id == inboxId)) {
            _notifications.insert(
              0,
              ParentNotificationMessage(
                id: inboxId,
                title: alertTitle,
                message: alertBody,
                senderName: 'Campus Transport Authority',
                senderRole: 'RFID Bus Telemetry',
                senderDepartment: 'Security & Fleet Operations',
                senderType: NotificationSenderType.authority,
                childId: childId,
                childName: child.name,
                timestamp: DateTime.now(),
                priority: NotificationPriority.info,
                actionLabel: 'View Live Map',
                actionRoute: 'bus_transit:$childId',
                isRead: false,
              ),
            );
          }
        }

        // Keep the Uber-style live notification in sync with every transit update.
        _updateBusTripProgressNotification(childId, transit);

        if (emitLocalPush &&
            SyncFcmHandler.claimTransitNotification(childId, stageKey)) {
          final pushPrefix = transit.isReached ? '✅ ' : '🚌 ';
          try {
            unawaited(
              NotificationService()
                  .showNotification(
                    id: (childId.hashCode ^ stageKey.hashCode) & 0x7FFFFFFF,
                    title: '$pushPrefix$alertTitle',
                    body: alertBody,
                    payload: 'bus_transit_update:$childId',
                  )
                  .catchError((_) {}),
            );
          } catch (_) {}
        }
      }
    }

    if (shouldNotifyListeners && !_disposed) {
      notifyListeners();
    }
  }

  static double _haversineKm(
      double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * (pi / 180.0);
    final dLng = (lng2 - lng1) * (pi / 180.0);
    final a = (sin(dLat / 2) * sin(dLat / 2)) +
        (cos(lat1 * (pi / 180.0)) *
            cos(lat2 * (pi / 180.0)) *
            sin(dLng / 2) *
            sin(dLng / 2));
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  void _updateBusTripProgressNotification(
      String childId, StudentBusTransit transit) {
    final notifId = 7000 + childId.hashCode.abs() % 1000;
    final confirmedEnd =
        transit.isServerStream ? transit.isConfirmedArrival : transit.isReached;

    // Compute progress (0..1) from real movement.
    final startLat = transit.pickupLat;
    final startLng = transit.pickupLng;
    final destLat = transit.destLat;
    final destLng = transit.destLng;
    final busPos = transit.liveBusPosition;
    final busLat = busPos.$1;
    final busLng = busPos.$2;

    double? totalKm = transit.distanceKm;
    if ((totalKm == null || totalKm <= 0) &&
        startLat != null &&
        startLng != null &&
        (destLat.abs() > 0.0001 || destLng.abs() > 0.0001)) {
      final d = _haversineKm(startLat, startLng, destLat, destLng);
      if (d > 0.05) totalKm = d;
    }

    double? movedKm;
    if (startLat != null && startLng != null && busLat.abs() > 0.0001) {
      final d = _haversineKm(startLat, startLng, busLat, busLng);
      if (d >= 0.03) movedKm = d; // ignore GPS jitter (<30m)
    }
    if (transit.distanceKm != null &&
        transit.distanceKm! > 0 &&
        transit.remainingKm > 0) {
      movedKm = (transit.distanceKm! - transit.remainingKm)
          .clamp(0.0, transit.distanceKm!);
    }

    double progress = 0.0;
    if (movedKm != null && totalKm != null && totalKm > 0) {
      progress = (movedKm / totalKm).clamp(0.0, 1.0);
    } else if (transit.progressFraction > 0.01) {
      progress = transit.progressFraction.clamp(0.0, 1.0);
    }

    // Never jump backwards on late/out-of-order updates unless trip restarted.
    final tripId = transit.tripId ?? '';
    final tripChanged = tripId.isNotEmpty && tripId != (_lastEtaTripId ?? '');
    if (tripChanged) {
      _lastEtaProgress = 0.0;
      _lastEtaTripId = tripId;
      EtaNotificationBridge.instance.reset();
    } else {
      if (tripId.isNotEmpty) _lastEtaTripId = tripId;
      if (!confirmedEnd && progress < _lastEtaProgress - 0.03) {
        progress = _lastEtaProgress;
      }
    }
    if (progress > _lastEtaProgress) _lastEtaProgress = progress;
    if (confirmedEnd) progress = 1.0;

    _etaProgressByChild[childId] = progress;

    final isHomeTrip = transit.destinationType == TransitDestinationType.home;
    final destLabel = isHomeTrip ? 'Home' : 'Campus';
    final busLabel = transit.busNumber.split('(').first.trim();

    final etaStatus =
        TripEtaStatus.fromTransit(transit, computedProgress: progress);
    final viewData = TripEtaViewData(
      childId: childId,
      busNumber: busLabel,
      destinationLabel: destLabel,
      driverName: transit.driverName,
      driverPhone: transit.driverPhone,
      driverPhotoUrl: null,
      status: etaStatus,
      progressPercent: (progress * 100).round().clamp(0, 100),
    );

    // Update in-app card for active child.
    if (childId == _activeChildId) {
      if (!transit.isOnBus && !confirmedEnd) {
        activeEtaCard.value = null;
      } else {
        activeEtaCard.value = viewData;
      }
    }

    if (!transit.isOnBus || confirmedEnd) {
      if (confirmedEnd) {
        // Show completed state once, then stop after a short natural lifecycle via native timeout.
        EtaNotificationBridge.instance.update(
          title: etaStatus.title,
          statusText: etaStatus.statusText,
          etaLabel: etaStatus.etaLabel,
          etaSubLabel: etaStatus.etaSubLabel,
          etaCaption: etaStatus.etaCaption,
          progressPercent: 100,
          driverName: transit.driverName,
          driverPhone: transit.driverPhone,
          completed: true,
          isHomeTrip: isHomeTrip,
          force: true,
        );
      } else {
        EtaNotificationBridge.instance.stop();
      }
      return;
    }

    // Throttled native ETA notification (Android). No-op on other platforms.
    EtaNotificationBridge.instance.update(
      title: etaStatus.title,
      statusText: etaStatus.statusText,
      etaLabel: etaStatus.etaLabel,
      etaSubLabel: etaStatus.etaSubLabel,
      etaCaption: etaStatus.etaCaption,
      progressPercent: (progress * 100).round().clamp(0, 100),
      driverName: transit.driverName,
      driverPhone: transit.driverPhone,
      completed: false,
      isHomeTrip: isHomeTrip,
    );
  }

  void tapRfidBoardBus(String childId) {
    final existing = _childTransits[childId];
    if (existing == null) return;

    // Automatic Morning vs Evening Transit:
    // 1. If child was last deboarded at School -> next trip is return to Home!
    // 2. If child was last deboarded at Home -> next trip is morning to School!
    // 3. Otherwise determined by time of day: before 12:00 PM is to School, 12:00 PM onwards is to Home.
    final TransitDestinationType destType;
    if (existing.deboardedAt != null) {
      destType = existing.destinationType == TransitDestinationType.school
          ? TransitDestinationType.home
          : TransitDestinationType.school;
    } else {
      destType = DateTime.now().hour < 12
          ? TransitDestinationType.school
          : TransitDestinationType.home;
    }

    final destTitle = destType == TransitDestinationType.school
        ? 'School Campus Gate'
        : 'Home';

    final routeTitle = destType == TransitDestinationType.school
        ? 'Route 14B • Morning School Express'
        : 'Route 14B • Evening Home Express';

    _childTransits[childId] = existing.copyWith(
      isOnBus: true,
      boardedAt: DateTime.now(),
      stage: TransitStage.boarded,
      destinationType: destType,
      destinationCampus: destTitle,
      routeName: routeTitle,
    );

    _startTransitTimer();
    _updateBusTripProgressNotification(childId, _childTransits[childId]!);
    notifyListeners();

    // Trigger instant system push alert to parent
    final child = _children.firstWhere((c) => c.id == childId,
        orElse: () => _children.first);
    unawaited(
      NotificationService()
          .showNotification(
            id: childId.hashCode,
            title: '🚌 Bus Boarded Alert',
            body:
                '${child.name} has tapped their RFID card and boarded ${existing.busNumber}. Live tracking is active.',
          )
          .catchError((_) {}),
    );
    addNotification(
      ParentNotificationMessage(
        id: 'rfid_board_${DateTime.now().millisecondsSinceEpoch}',
        title: 'Bus Boarded: RFID Scan Confirmed',
        message:
            '${child.name} tapped their student RFID card and boarded ${existing.busNumber}. Real-time bus GPS tracking is currently active.',
        senderName: 'Campus Transport Authority',
        senderRole: 'RFID Gate & Fleet Logistics',
        senderDepartment: 'Security & Fleet Operations',
        senderType: NotificationSenderType.authority,
        childId: childId,
        childName: child.name,
        timestamp: DateTime.now(),
        priority: NotificationPriority.info,
        isRead: false,
      ),
    );
  }

  /// Called when student taps RFID on the physical reader device on the bus to exit / deboard
  void tapRfidDeboardBus(String childId) {
    final existing = _childTransits[childId];
    if (existing == null) return;
    EtaNotificationBridge.instance.stop();

    final reachedStage =
        existing.destinationType == TransitDestinationType.school
            ? TransitStage.reachedSchool
            : TransitStage.reachedHome;

    _childTransits[childId] = existing.copyWith(
      isOnBus: false, // Stops map tracking and restores Enrolled Student Card
      stage: reachedStage,
      deboardedAt: DateTime.now(),
      currentSpeed: 0.0,
      progressFraction: 0.0,
    );

    final anyOnBus = _childTransits.values.any((t) => t.isOnBus);
    if (!anyOnBus) {
      _transitSimulationTimer?.cancel();
      _transitSimulationTimer = null;
    }

    notifyListeners();

    // Trigger arrival / deboard alert to parent
    final child = _children.firstWhere((c) => c.id == childId,
        orElse: () => _children.first);
    final placeName = existing.destinationType == TransitDestinationType.school
        ? 'Campus'
        : 'Home';
    unawaited(
      NotificationService()
          .showNotification(
            id: childId.hashCode + 1,
            title: '🏡 Safely Arrived at $placeName',
            body:
                '${child.name} has safely reached $placeName (${existing.destinationCampus}). Live location tracking exited.',
          )
          .catchError((_) {}),
    );
    addNotification(
      ParentNotificationMessage(
        id: 'rfid_deboard_${DateTime.now().millisecondsSinceEpoch}',
        title: 'Safe Arrival: Deboarded at $placeName',
        message:
            '${child.name} tapped RFID and safely deboarded ${existing.busNumber} at $placeName. Transit logged successfully.',
        senderName: 'Campus Transport Authority',
        senderRole: 'RFID Gate & Fleet Logistics',
        senderDepartment: 'Security & Fleet Operations',
        senderType: NotificationSenderType.authority,
        childId: childId,
        childName: child.name,
        timestamp: DateTime.now(),
        priority: NotificationPriority.info,
        isRead: false,
      ),
    );
  }

  void toggleBusTransit(String childId) {
    final existing = _childTransits[childId];
    if (existing == null) return;
    if (existing.isOnBus) {
      tapRfidDeboardBus(childId);
    } else {
      tapRfidBoardBus(childId);
    }
  }

  List<StudentTransitStop> _updateStopsProgress(
      List<StudentTransitStop> stops, double progress) {
    return stops.map((stop) {
      final isCompleted = progress >= stop.progressFraction;
      final isNext = !isCompleted && (progress < stop.progressFraction);
      return stop.copyWith(
        isCompleted: isCompleted,
        isNext: isNext,
      );
    }).toList();
  }

  void _startTransitTimer() {
    _transitSimulationTimer?.cancel();
    _transitSimulationTimer =
        Timer.periodic(const Duration(milliseconds: 1500), (timer) {
      bool anyUpdated = false;

      for (final childId in _childTransits.keys) {
        final current = _childTransits[childId];
        // NEVER simulate movement/ETA for real server-stream trips.
        // Server/WS is the only source of truth for live bus GPS/ETA.
        if (current != null && current.isOnBus && !current.isServerStream) {
          // If already reached destination, automatically exit live tracking
          if (current.isReached) {
            final targetChildId = childId;
            Timer(const Duration(seconds: 5), () {
              final active = _childTransits[targetChildId];
              if (active != null && active.isOnBus) {
                tapRfidDeboardBus(targetChildId);
              }
            });
            continue;
          }

          double newProgress = current.progressFraction + 0.024;
          if (newProgress >= 1.0) {
            newProgress = 1.0;
          }

          // Interpolate GPS coordinates along the route
          final startLat = 12.9141;
          final startLng = 77.6411;
          final destLat = current.destLat;
          final destLng = current.destLng;
          final curLat = startLat + (destLat - startLat) * newProgress;
          final curLng = startLng + (destLng - startLng) * newProgress;

          if (newProgress >= 0.98) {
            // REACHED DESTINATION! Bus arrives at campus or home
            final reachedStage =
                current.destinationType == TransitDestinationType.school
                    ? TransitStage.reachedSchool
                    : TransitStage.reachedHome;

            _childTransits[childId] = current.copyWith(
              progressFraction: 1.0,
              estimatedMinutes: 0,
              remainingKm: 0.0,
              currentSpeed: 0.0,
              stage: reachedStage,
              reachedAt: DateTime.now(),
              currentLat: destLat,
              currentLng: destLng,
              stops: current.stops
                  .map((s) => s.copyWith(isCompleted: true, isNext: false))
                  .toList(),
            );
            anyUpdated = true;

            // Automatically exit location tracking and return to dashboard after 5s
            final targetChildId = childId;
            Timer(const Duration(seconds: 5), () {
              final active = _childTransits[targetChildId];
              if (active != null && active.isOnBus) {
                tapRfidDeboardBus(targetChildId);
              }
            });
          } else {
            final estMins = ((1.0 - newProgress) * 15).ceil().clamp(1, 20);
            final remKm = double.parse(
                ((1.0 - newProgress) * 5.2).clamp(0.1, 5.2).toStringAsFixed(1));
            final randomFluct = 34.0 + (sin(newProgress * 20) * 8.0).abs();

            TransitStage newStage;
            if (newProgress < 0.18) {
              newStage = TransitStage.boarded;
            } else if (newProgress < 0.88) {
              newStage = TransitStage.inTransit;
            } else {
              newStage = TransitStage.approachingCampus;
            }

            _childTransits[childId] = current.copyWith(
              progressFraction: newProgress,
              estimatedMinutes: estMins,
              remainingKm: remKm,
              currentSpeed: double.parse(randomFluct.toStringAsFixed(1)),
              stage: newStage,
              currentLat: curLat,
              currentLng: curLng,
              stops: _updateStopsProgress(current.stops, newProgress),
            );
            anyUpdated = true;
          }
        }
      }

      if (anyUpdated) {
        notifyListeners();
      }
    });
  }

  Future<void> _fetchChildAttendance(String childId) async {
    final dio = ApiClient().dio;
    try {
      final res = await dio.get('/api/v1/parent/students/$childId/attendance');
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['data'] is Map ? res.data['data'] : res.data;
        final map = Map<String, dynamic>.from(raw as Map);
        if (map['today_periods'] is List) {
          _childTodayClasses[childId] = (map['today_periods'] as List)
              .whereType<Map>()
              .map((e) =>
                  PeriodAttendance.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
        if (map['subjects'] is List) {
          _childSubjects[childId] = (map['subjects'] as List)
              .whereType<Map>()
              .map((e) =>
                  SubjectAttendance.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
        final overallRaw = map['overall_percentage'];
        if (overallRaw is num) {
          final idx = _children.indexWhere((c) => c.id == childId);
          if (idx != -1) {
            _children[idx] = _children[idx]
                .copyWith(overallAttendance: overallRaw.toDouble());
          }
        }
        return;
      }
    } catch (_) {}

    // Fallback to split endpoints (/attendance/today or alias /attendance/logs)
    try {
      Response<dynamic> res;
      try {
        res =
            await dio.get('/api/v1/parent/students/$childId/attendance/today');
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        if (code == 404 || code == 405) {
          res =
              await dio.get('/api/v1/parent/students/$childId/attendance/logs');
        } else {
          rethrow;
        }
      }
      if (res.statusCode == 200) {
        final raw = res.data is Map
            ? (res.data['periods'] ??
                res.data['logs'] ??
                res.data['data'] ??
                res.data['items'])
            : res.data;
        if (raw is List) {
          _childTodayClasses[childId] = raw
              .whereType<Map>()
              .map((e) =>
                  PeriodAttendance.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (_) {}

    try {
      final res =
          await dio.get('/api/v1/parent/students/$childId/attendance/subjects');
      if (res.statusCode == 200) {
        final raw = res.data is Map
            ? (res.data['subjects'] ?? res.data['data'] ?? res.data['items'])
            : res.data;
        if (raw is List) {
          _childSubjects[childId] = raw
              .whereType<Map>()
              .map((e) =>
                  SubjectAttendance.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (_) {}
  }

  Future<void> _fetchChildLeaves(String childId) async {
    try {
      final res =
          await ApiClient().dio.get('/api/v1/parent/students/$childId/leaves');
      if (res.statusCode == 200) {
        final raw = res.data is Map
            ? (res.data['requests'] ?? res.data['leaves'] ?? res.data['data'])
            : res.data;
        if (raw is List) {
          final serverLeaves = raw
              .whereType<Map>()
              .map((e) =>
                  LeaveRequest.fromJson(Map<String, dynamic>.from(e), childId))
              .toList();
          _leaveRequests.removeWhere((l) => l.childId == childId);
          _leaveRequests.addAll(serverLeaves);
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshInboxAndNotices() async {
    final dio = ApiClient().dio;
    try {
      final res = await dio.get(
        '/api/v1/parent/notices',
        queryParameters: {'page': 1, 'per_page': 20},
      );
      if (res.statusCode == 200) {
        final raw = res.data is Map
            ? (res.data['notices'] ?? res.data['data'] ?? res.data['items'])
            : res.data;
        if (raw is List) {
          final serverNotices = raw
              .whereType<Map>()
              .map((e) => CampusNotice.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (serverNotices.isNotEmpty) {
            _notices
              ..clear()
              ..addAll(serverNotices);
          }
        }
      }
    } catch (_) {}

    try {
      final res = await dio.get('/api/v1/user/notifications',
          queryParameters: {'page': 1, 'per_page': 50, 'unread_first': true});
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['notifications'] ?? res.data['data'];
        if (raw is List) {
          final serverNotifs = raw
              .whereType<Map>()
              .map((e) => ParentNotificationMessage.fromJson(
                  Map<String, dynamic>.from(e)))
              .toList();
          if (serverNotifs.isNotEmpty) {
            _notifications
              ..clear()
              ..addAll(serverNotifs);
          }
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  void _handleFcmEvent(Map<String, dynamic> data) {
    final type = (data['type'] ?? data['notification_type'] ?? '')
        .toString()
        .toLowerCase();
    final studentId =
        (data['student_id'] ?? data['child_id'] ?? _activeChildId).toString();
    switch (type) {
      case 'bus_transit_update':
      case 'bus_location_update':
      case 'bus_position_update':
      case 'bus_gps_update':
      case 'rfid_tap':
        final rawPayload = data['transit'] is Map
            ? Map<String, dynamic>.from(data['transit'] as Map)
            : (data['data'] is Map
                ? Map<String, dynamic>.from(data['data'] as Map)
                : Map<String, dynamic>.from(data));
        final transit = StudentBusTransit.fromJson(studentId, rawPayload);
        // Background/foreground FCM banner is handled by SyncFcmHandler;
        // update live map immediately and record an in-app notification item.
        _applyLiveTransitUpdate(
          studentId,
          transit,
          emitLocalPush: false,
          addInboxEntry: true,
          rawPayload: rawPayload,
        );
      case 'gate_scan_alert':
        unawaited(_refreshInboxAndNotices());
      case 'attendance_alert':
        unawaited(
            _fetchChildAttendance(studentId).then((_) => notifyListeners()));
      case 'leave_status_updated':
        unawaited(_fetchChildLeaves(studentId));
      default:
        unawaited(_refreshInboxAndNotices());
    }
  }

  void _handleWsEvent(WebSocketEvent event) {
    final data = event.data;
    switch (event.type) {
      case WsEventType.busTransitUpdate:
        final rawPayload = data['transit'] is Map
            ? Map<String, dynamic>.from(data['transit'] as Map)
            : (data['data'] is Map
                ? Map<String, dynamic>.from(data['data'] as Map)
                : Map<String, dynamic>.from(data));
        final targetChildId = (rawPayload['child_id'] ??
                rawPayload['student_id'] ??
                data['child_id'] ??
                data['student_id'] ??
                _activeChildId)
            .toString();
        if (targetChildId.isEmpty) return;
        final transit = StudentBusTransit.fromJson(targetChildId, rawPayload);
        _applyLiveTransitUpdate(
          targetChildId,
          transit,
          emitLocalPush: true,
          addInboxEntry: true,
          rawPayload: rawPayload,
        );

      case WsEventType.busLocationUpdate:
        _handleBusLocationUpdate(data);

      case WsEventType.busLinkStatus:
        _handleBusLinkStatus(data);

      case WsEventType.gateScanAlert:
        final rawPayload = data['data'] is Map
            ? Map<String, dynamic>.from(data['data'] as Map)
            : Map<String, dynamic>.from(data);
        final childId = (rawPayload['child_id'] ??
                rawPayload['student_id'] ??
                _activeChildId)
            .toString();
        final child = _children.firstWhere(
          (c) => c.id == childId,
          orElse: () => _children.first,
        );
        final direction = (rawPayload['direction'] ?? 'SCAN').toString();
        final gateName = (rawPayload['gate_name'] ?? 'Campus Gate').toString();
        final studentName =
            (rawPayload['student_name'] ?? child.name).toString();
        addNotification(
          ParentNotificationMessage(
            id: rawPayload['log_id']?.toString() ??
                rawPayload['id']?.toString() ??
                'gate_${DateTime.now().millisecondsSinceEpoch}',
            title: rawPayload['title']?.toString() ??
                'Campus Gate $direction Alert',
            message: rawPayload['message']?.toString() ??
                '$studentName recorded $direction at $gateName.',
            senderName: 'Campus Security Desk',
            senderRole: 'Gate Access Control',
            senderType: NotificationSenderType.authority,
            childId: childId,
            childName: studentName,
            timestamp: DateTime.now(),
            priority: NotificationPriority.info,
          ),
        );

      case WsEventType.attendanceAlert:
        final studentId =
            (data['student_id'] ?? data['child_id'] ?? _activeChildId)
                .toString();
        unawaited(
            _fetchChildAttendance(studentId).then((_) => notifyListeners()));
        final studentName = (data['student_name'] ?? '').toString();
        final status = (data['status'] ?? 'updated').toString();
        if (status == 'absent') {
          addNotification(
            ParentNotificationMessage(
              id: 'att_${DateTime.now().millisecondsSinceEpoch}',
              title: 'Attendance Alert: Marked Absent',
              message:
                  '${studentName.isNotEmpty ? studentName : 'Your ward'} was marked absent (${data['source'] ?? 'Class Register'}).',
              senderName: 'Attendance System',
              senderRole: 'Academic Office',
              senderType: NotificationSenderType.authority,
              childId: studentId,
              childName: studentName,
              timestamp: DateTime.now(),
              priority: NotificationPriority.urgent,
            ),
          );
        }

      case WsEventType.leaveStatusUpdated:
        final studentId =
            (data['student_id'] ?? data['child_id'] ?? _activeChildId)
                .toString();
        unawaited(_fetchChildLeaves(studentId));

      case WsEventType.parentNotification:
        unawaited(_refreshInboxAndNotices());

      case WsEventType.parentConnected:
        if (kDebugMode) {
          debugPrint(
            '[ParentWS] Connected greeting for user=${data['user_id']} students=${data['student_ids']}',
          );
        }

      default:
        break;
    }
  }

  void _handleBusLocationUpdate(Map<String, dynamic> data) {
    final rawPayload = data['transit'] is Map
        ? Map<String, dynamic>.from(data['transit'] as Map)
        : (data['data'] is Map
            ? Map<String, dynamic>.from(data['data'] as Map)
            : Map<String, dynamic>.from(data));
    final targetChildId = (rawPayload['child_id'] ??
            rawPayload['student_id'] ??
            data['child_id'] ??
            data['student_id'] ??
            _activeChildId)
        .toString();
    if (targetChildId.isEmpty) return;

    final previous = _childTransits[targetChildId];
    final incomingTripId =
        (rawPayload['trip_id'] ?? data['trip_id'])?.toString();
    final prevTripId = _lastLocationTripId[targetChildId] ?? previous?.tripId;

    if (incomingTripId != null &&
        incomingTripId.isNotEmpty &&
        prevTripId != null &&
        prevTripId.isNotEmpty &&
        incomingTripId != prevTripId) {
      _resetLocationSeqTracking(targetChildId);
      _reboardResetPending.remove(targetChildId);
    }
    if (incomingTripId != null && incomingTripId.isNotEmpty) {
      _lastLocationTripId[targetChildId] = incomingTripId;
    }

    final rawRunId =
        (rawPayload['run_id'] ?? data['run_id'])?.toString().trim();
    final incomingRunId =
        (rawRunId != null && rawRunId.isNotEmpty) ? rawRunId : null;
    final prevRunId = _lastLocationRunId[targetChildId] ?? previous?.runId;
    if (incomingRunId != null &&
        prevRunId != null &&
        prevRunId.isNotEmpty &&
        incomingRunId != prevRunId) {
      _lastLocationSeq.remove(targetChildId);
      _lastLocationWallAt.remove(targetChildId);
    }
    if (incomingRunId != null) {
      _lastLocationRunId[targetChildId] = incomingRunId;
    }

    final sameRun = incomingRunId == null ||
        prevRunId == null ||
        prevRunId.isEmpty ||
        incomingRunId == prevRunId;

    final rawSeq = rawPayload['seq'] ?? data['seq'];
    final seq = rawSeq is num
        ? rawSeq.toInt()
        : (rawSeq == null ? null : int.tryParse('$rawSeq'));
    if (seq != null) {
      final prevSeq = _lastLocationSeq[targetChildId];
      if (sameRun && prevSeq != null && seq <= prevSeq) {
        if (kDebugMode) {
          debugPrint(
            '[ParentWS] Ignored stale/duplicate bus_location_update '
            'trip=${incomingTripId ?? prevTripId ?? ''} run=${incomingRunId ?? prevRunId ?? ''} seq=$seq <= $prevSeq',
          );
        }
        return;
      }
      _lastLocationSeq[targetChildId] = seq;
    }

    // Ignore trailing location frames if arrival was already confirmed for the same trip.
    if (previous != null &&
        previous.isConfirmedArrival &&
        (incomingTripId == null ||
            incomingTripId.isEmpty ||
            previous.tripId == null ||
            incomingTripId == previous.tripId)) {
      return;
    }

    final nowLocal = _clock();
    final nowUtc = nowLocal.toUtc();
    final srvTxRaw =
        rawPayload['server_received_at'] ?? rawPayload['recorded_at_utc'];
    final srvTx = srvTxRaw != null
        ? DateTime.tryParse(srvTxRaw.toString())?.toUtc()
        : null;
    final lagMs = srvTx != null ? nowUtc.difference(srvTx).inMilliseconds : -1;
    if (kDebugMode) {
      debugPrint(
        '[HOP:PARENT_RECV] trip=${incomingTripId ?? prevTripId ?? ''} seq=$seq lag_ms=$lagMs',
      );
    }

    final prevWall = _lastLocationWallAt[targetChildId];
    _lastLocationWallAt[targetChildId] = nowLocal;
    final rawIntervalMs =
        prevWall != null ? nowLocal.difference(prevWall).inMilliseconds : 2000;
    final clampedIntervalMs = rawIntervalMs.clamp(900, 3000);

    _busOnlineState[targetChildId] = true;
    _busLastSeenState[targetChildId] = nowLocal;

    final parsed = StudentBusTransit.fromJson(targetChildId, rawPayload);
    final enriched = parsed.copyWith(
      isOnBus: true,
      lastSeq: seq ?? parsed.lastSeq,
      lastFixReceivedAt: nowLocal,
      updateIntervalMs: clampedIntervalMs,
      busOnline: true,
      busLastSeenAt: nowLocal,
    );

    _applyLiveTransitUpdate(
      targetChildId,
      enriched,
      emitLocalPush: false,
      addInboxEntry: false,
      rawPayload: rawPayload,
    );
  }

  void _handleBusLinkStatus(Map<String, dynamic> data) {
    final targetChildId =
        (data['child_id'] ?? data['student_id'] ?? _activeChildId).toString();
    if (targetChildId.isEmpty) return;

    final online = data['online'] == true;
    final lastSeen =
        StudentBusTransit.parseServerDateTime(data['last_seen_at']) ?? _clock();

    _busOnlineState[targetChildId] = online;
    _busLastSeenState[targetChildId] = lastSeen;

    final current = _childTransits[targetChildId];
    if (current == null) return;
    _childTransits[targetChildId] = current.copyWith(
      busOnline: online,
      busLastSeenAt: lastSeen,
    );
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<bool> cancelLeaveRequest(String leaveId) async {
    final childId = _activeChildId;
    try {
      final res = await ApiClient().dio.post(
            '/api/v1/parent/students/$childId/leaves/$leaveId/cancel',
          );
      if (res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 300) {
        _leaveRequests.removeWhere((l) => l.id == leaveId);
        notifyListeners();
        return true;
      }
    } catch (_) {
      if (!_hasServerChildren || leaveId.startsWith('leave_')) {
        _leaveRequests.removeWhere((l) => l.id == leaveId);
        notifyListeners();
        return true;
      }
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // Pause polling while backgrounded to save battery.
      _liveTransitPollTimer?.cancel();
      _liveTransitPollTimer = null;
      _transitSimulationTimer?.cancel();
      _transitSimulationTimer = null;
    } else if (state == AppLifecycleState.resumed) {
      // Resume polling only if a child is on a live trip.
      final active = activeChildTransit;
      if (active != null && active.isOnBus && !active.isReached) {
        _syncLiveTransitPolling();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    _wsSubscription?.cancel();
    activeEtaCard.dispose();
    _wsConnSubscription?.cancel();
    _fcmSubscription?.cancel();
    _transitSimulationTimer?.cancel();
    _liveTransitPollTimer?.cancel();
    for (final t in _reachedAutoExitTimers.values) {
      t.cancel();
    }
    _reachedAutoExitTimers.clear();
    _unconfirmedOffBusCounts.clear();
    _lastLivePositionFixAt.clear();
    _lastLocationTripId.clear();
    _lastLocationRunId.clear();
    _lastLocationSeq.clear();
    _lastLocationWallAt.clear();
    _reboardResetPending.clear();
    _busOnlineState.clear();
    _busLastSeenState.clear();
    super.dispose();
  }

  void switchChild(String childId) {
    final changed = _activeChildId != childId;
    _activeChildId = childId;
    if (changed) {
      notifyListeners();
    }
    if (_hasServerChildren || !childId.startsWith('child_')) {
      unawaited(fetchChildTransit(childId, notifyAlert: false));
    }
  }

  /// Explicit user-initiated logout only:
  /// 1. `DELETE /api/v1/parent/device/enrollment/{deviceId}` (best effort)
  /// 2. `POST /api/v1/parent/auth/logout` with `{fcm_token, device_id}` (best effort)
  /// 3. `await FirebaseAuth.instance.signOut()` and wipe local session state.
  static Future<void> logout(BuildContext context) async {
    await EtaNotificationBridge.instance.stop();
    final dio = ApiClient().dio;
    final prefs = await SharedPreferences.getInstance();

    String deviceId = '';
    try {
      final snapshot = await HardwareService.getDeviceSnapshot()
          .timeout(const Duration(seconds: 3));
      if (snapshot.deviceId.isNotEmpty && snapshot.deviceId != 'error') {
        deviceId = snapshot.deviceId;
      }
    } catch (_) {}

    String fcmToken = prefs.getString('fcm_token') ?? '';
    if (fcmToken.isEmpty) {
      try {
        fcmToken = await FirebaseMessaging.instance
                .getToken()
                .timeout(const Duration(seconds: 2)) ??
            '';
      } catch (_) {}
    }

    if (deviceId.isNotEmpty) {
      try {
        await dio
            .delete(
              '/api/v1/parent/device/enrollment/$deviceId',
              options: Options(extra: {'retry_count': 2}),
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }

    final authSessionId = await ParentSecureStorage.getAuthSessionId();

    try {
      await dio
          .post(
            '/api/v1/parent/auth/logout',
            data: {
              'fcm_token': fcmToken,
              'device_id': deviceId,
              if (authSessionId != null && authSessionId.isNotEmpty)
                'session_id': authSessionId,
            },
            options: Options(extra: {'retry_count': 2}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}

    // Shared wipe (same as 401/ForceLogoutService): WS, Firebase, secure
    // storage, prefs, Hive, hardware key, enrollment state.
    await ForceLogoutService().wipeLocalState();

    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
      '/login',
      (route) => false,
    );
  }

  Future<void> refreshData() async {
    _isLoading = true;
    notifyListeners();
    await fetchProfileFromServer();
    _isLoading = false;
    notifyListeners();
  }

  void submitLeaveRequest({
    required String leaveType,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
    List<String>? attachmentIds,
  }) {
    final childId = _activeChildId;
    final startIso = startDate.toIso8601String().split('T').first;
    final endIso = endDate.toIso8601String().split('T').first;
    final newLeave = LeaveRequest(
      id: 'leave_${DateTime.now().millisecondsSinceEpoch}',
      childId: childId,
      leaveType: leaveType,
      startDate: startDate,
      endDate: endDate,
      reason: reason,
      status: LeaveStatus.pending,
      appliedAt: DateTime.now(),
      reviewRemarks: 'Under review by Department Class Advisor.',
    );

    _leaveRequests.insert(0, newLeave);
    notifyListeners();

    unawaited(() async {
      try {
        await ApiClient().dio.post(
          '/api/v1/parent/students/$childId/leaves',
          data: {
            'leave_type': leaveType,
            'start_date': startIso,
            'end_date': endIso,
            'from_date': startIso,
            'to_date': endIso,
            'reason': reason,
            if (attachmentIds != null && attachmentIds.isNotEmpty)
              'attachment_ids': attachmentIds,
          },
        );
        await _fetchChildLeaves(childId);
      } catch (_) {}
    }());
  }

  void _initMockData() {
    // 1. Linked Children (School Configuration)
    // NOTE: Mock children are NOT seeded here. Children come from the
    // server/cache only, so the dashboard never briefly shows placeholder
    // children that disappear after sync (fixes the 3->1 flicker).
    // Mock schedules/subjects/etc. below are retained for demo/offline dev.

    // 2. Child 1 Classes Today (Class 10 School Routine)
    _childTodayClasses['child_1'] = [
      const PeriodAttendance(
        periodNumber: 'Period 1',
        subjectName: 'Mathematics',
        subjectCode: 'MTH-10',
        startTime: '09:00 AM',
        endTime: '09:45 AM',
        room: 'Class 10-A',
        facultyName: 'Mrs. Sunita Sharma',
        status: PeriodStatus.present,
        timeMarked: '09:02 AM via RFID Gate',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 2',
        subjectName: 'English Language & Literature',
        subjectCode: 'ENG-10',
        startTime: '09:50 AM',
        endTime: '10:35 AM',
        room: 'Class 10-A',
        facultyName: 'Mrs. Ananya Gupta',
        status: PeriodStatus.present,
        timeMarked: '09:52 AM via Smart Register',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 3',
        subjectName: 'Science (Physics & Chemistry)',
        subjectCode: 'SCI-10',
        startTime: '10:50 AM',
        endTime: '11:35 AM',
        room: 'Science Lab 2',
        facultyName: 'Mr. R. K. Verma',
        status: PeriodStatus.present,
        timeMarked: '10:53 AM via Bluetooth BLE',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 4',
        subjectName: 'Social Science (History & Civics)',
        subjectCode: 'SST-10',
        startTime: '11:40 AM',
        endTime: '12:25 PM',
        room: 'Class 10-A',
        facultyName: 'Mrs. Kavita Reddy',
        status: PeriodStatus.upcoming,
      ),
      const PeriodAttendance(
        periodNumber: 'Period 5',
        subjectName: 'Hindi / Regional Language',
        subjectCode: 'HIN-10',
        startTime: '01:10 PM',
        endTime: '01:50 PM',
        room: 'Class 10-A',
        facultyName: 'Mr. Arvind Joshi',
        status: PeriodStatus.upcoming,
      ),
      const PeriodAttendance(
        periodNumber: 'Period 6',
        subjectName: 'Computer Science & AI Coding',
        subjectCode: 'CS-10',
        startTime: '01:55 PM',
        endTime: '02:40 PM',
        room: 'Computer Lab 1',
        facultyName: 'Ms. Priya Nair',
        status: PeriodStatus.upcoming,
      ),
      const PeriodAttendance(
        periodNumber: 'Period 7',
        subjectName: 'Physical Education & Games',
        subjectCode: 'PET-10',
        startTime: '02:45 PM',
        endTime: '03:30 PM',
        room: 'School Playground',
        facultyName: 'Coach Vikram Singh',
        status: PeriodStatus.upcoming,
      ),
    ];

    // Child 2 Classes Today (Class 7 School Routine)
    _childTodayClasses['child_2'] = [
      const PeriodAttendance(
        periodNumber: 'Period 1',
        subjectName: 'General Science',
        subjectCode: 'SCI-07',
        startTime: '09:00 AM',
        endTime: '09:45 AM',
        room: 'Class 7-B',
        facultyName: 'Mrs. Kavita Reddy',
        status: PeriodStatus.present,
        timeMarked: '09:02 AM',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 2',
        subjectName: 'Mathematics',
        subjectCode: 'MTH-07',
        startTime: '09:50 AM',
        endTime: '10:35 AM',
        room: 'Class 7-B',
        facultyName: 'Mr. P. N. Rao',
        status: PeriodStatus.absent,
        timeMarked: 'Late Arrival Recorded',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 3',
        subjectName: 'Social Studies',
        subjectCode: 'SST-07',
        startTime: '10:50 AM',
        endTime: '11:35 AM',
        room: 'Class 7-B',
        facultyName: 'Mrs. Sunita Sharma',
        status: PeriodStatus.present,
        timeMarked: '10:52 AM',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 4',
        subjectName: 'English Grammar',
        subjectCode: 'ENG-07',
        startTime: '11:40 AM',
        endTime: '12:25 PM',
        room: 'Class 7-B',
        facultyName: 'Ms. Priya Nair',
        status: PeriodStatus.upcoming,
      ),
      const PeriodAttendance(
        periodNumber: 'Period 5',
        subjectName: 'Art & Craft',
        subjectCode: 'ART-07',
        startTime: '01:10 PM',
        endTime: '01:50 PM',
        room: 'Art Studio',
        facultyName: 'Mrs. Meera Roy',
        status: PeriodStatus.upcoming,
      ),
    ];

    // Child 3 Classes Today (Class 4 School Routine)
    _childTodayClasses['child_3'] = [
      const PeriodAttendance(
        periodNumber: 'Period 1',
        subjectName: 'Mathematics',
        subjectCode: 'MTH-04',
        startTime: '09:00 AM',
        endTime: '09:45 AM',
        room: 'Class 4-C',
        facultyName: 'Mrs. Meera Roy',
        status: PeriodStatus.present,
        timeMarked: '09:01 AM via RFID Gate',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 2',
        subjectName: 'English Reading',
        subjectCode: 'ENG-04',
        startTime: '09:50 AM',
        endTime: '10:35 AM',
        room: 'Class 4-C',
        facultyName: 'Ms. Priya Nair',
        status: PeriodStatus.present,
        timeMarked: '09:52 AM',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 3',
        subjectName: 'Environmental Science',
        subjectCode: 'EVS-04',
        startTime: '10:50 AM',
        endTime: '11:35 AM',
        room: 'Class 4-C',
        facultyName: 'Mrs. Meera Roy',
        status: PeriodStatus.present,
        timeMarked: '10:51 AM',
      ),
      const PeriodAttendance(
        periodNumber: 'Period 4',
        subjectName: 'Drawing & Games',
        subjectCode: 'ART-04',
        startTime: '11:40 AM',
        endTime: '12:25 PM',
        room: 'Activity Room',
        facultyName: 'Mr. Arvind Joshi',
        status: PeriodStatus.upcoming,
      ),
    ];

    // 3. Child 1 School Subjects
    _childSubjects['child_1'] = [
      const SubjectAttendance(
        subjectName: 'Mathematics',
        code: 'MTH-10',
        facultyName: 'Mrs. Sunita Sharma',
        attendedClasses: 45,
        totalClasses: 48,
      ),
      const SubjectAttendance(
        subjectName: 'Science (Physics, Chem, Bio)',
        code: 'SCI-10',
        facultyName: 'Mr. R. K. Verma',
        attendedClasses: 44,
        totalClasses: 46,
      ),
      const SubjectAttendance(
        subjectName: 'English Language & Literature',
        code: 'ENG-10',
        facultyName: 'Mrs. Ananya Gupta',
        attendedClasses: 42,
        totalClasses: 44,
      ),
      const SubjectAttendance(
        subjectName: 'Social Science (History, Geo, Civics)',
        code: 'SST-10',
        facultyName: 'Mrs. Kavita Reddy',
        attendedClasses: 39,
        totalClasses: 42,
      ),
      const SubjectAttendance(
        subjectName: 'Hindi / Regional Language',
        code: 'HIN-10',
        facultyName: 'Mr. Arvind Joshi',
        attendedClasses: 40,
        totalClasses: 42,
      ),
      const SubjectAttendance(
        subjectName: 'Computer Science & AI Coding',
        code: 'CS-10',
        facultyName: 'Ms. Priya Nair',
        attendedClasses: 30,
        totalClasses: 32,
      ),
    ];

    // Child 2 School Subjects
    _childSubjects['child_2'] = [
      const SubjectAttendance(
        subjectName: 'Mathematics',
        code: 'MTH-07',
        facultyName: 'Mr. P. N. Rao',
        attendedClasses: 40,
        totalClasses: 44,
      ),
      const SubjectAttendance(
        subjectName: 'General Science',
        code: 'SCI-07',
        facultyName: 'Mrs. Kavita Reddy',
        attendedClasses: 42,
        totalClasses: 44,
      ),
      const SubjectAttendance(
        subjectName: 'English Grammar',
        code: 'ENG-07',
        facultyName: 'Ms. Priya Nair',
        attendedClasses: 38,
        totalClasses: 40,
      ),
      const SubjectAttendance(
        subjectName: 'Social Studies',
        code: 'SST-07',
        facultyName: 'Mrs. Sunita Sharma',
        attendedClasses: 36,
        totalClasses: 40,
      ),
      const SubjectAttendance(
        subjectName: 'Hindi Language',
        code: 'HIN-07',
        facultyName: 'Mr. Arvind Joshi',
        attendedClasses: 39,
        totalClasses: 42,
      ),
    ];

    // Child 3 School Subjects
    _childSubjects['child_3'] = [
      const SubjectAttendance(
        subjectName: 'Mathematics',
        code: 'MTH-04',
        facultyName: 'Mrs. Meera Roy',
        attendedClasses: 44,
        totalClasses: 45,
      ),
      const SubjectAttendance(
        subjectName: 'English Reading & Writing',
        code: 'ENG-04',
        facultyName: 'Ms. Priya Nair',
        attendedClasses: 41,
        totalClasses: 42,
      ),
      const SubjectAttendance(
        subjectName: 'Environmental Science',
        code: 'EVS-04',
        facultyName: 'Mrs. Meera Roy',
        attendedClasses: 38,
        totalClasses: 40,
      ),
      const SubjectAttendance(
        subjectName: 'Hindi Phonics',
        code: 'HIN-04',
        facultyName: 'Mr. Arvind Joshi',
        attendedClasses: 35,
        totalClasses: 38,
      ),
    ];

    // 4. Leave applications
    _leaveRequests.addAll([
      LeaveRequest(
        id: 'leave_101',
        childId: 'child_1',
        leaveType: 'Medical Leave (Viral Fever)',
        startDate: DateTime.now().subtract(const Duration(days: 8)),
        endDate: DateTime.now().subtract(const Duration(days: 6)),
        reason: 'Severe fever and cough. Medical certificate submitted to HOD.',
        status: LeaveStatus.approved,
        appliedAt: DateTime.now().subtract(const Duration(days: 9)),
        approvedBy: 'Dr. Rajeshwari Raman (Class Advisor)',
        reviewRemarks:
            'Approved upon doctor certificate verification. Attendance excused.',
      ),
      LeaveRequest(
        id: 'leave_102',
        childId: 'child_1',
        leaveType: 'Academic Workshop / Hackathon',
        startDate: DateTime.now().subtract(const Duration(days: 2)),
        endDate: DateTime.now().subtract(const Duration(days: 2)),
        reason: 'Representing university in inter-collegiate AI Hackathon.',
        status: LeaveStatus.approved,
        appliedAt: DateTime.now().subtract(const Duration(days: 3)),
        approvedBy: 'HOD Computer Science',
        reviewRemarks: 'On-Duty attendance credit granted.',
      ),
      LeaveRequest(
        id: 'leave_201',
        childId: 'child_2',
        leaveType: 'Family Function Leave',
        startDate: DateTime.now().add(const Duration(days: 4)),
        endDate: DateTime.now().add(const Duration(days: 6)),
        reason: 'Attending elder sister wedding ceremony out of town.',
        status: LeaveStatus.pending,
        appliedAt: DateTime.now().subtract(const Duration(hours: 4)),
        reviewRemarks: 'Forwarded to HOD for final sign-off.',
      ),
    ]);

    // 5. Notices
    _notices.addAll([
      CampusNotice(
        id: 'notice_1',
        title: 'Half-Yearly Examination Schedule Announced (Class 1 to 10)',
        summary:
            'Half-yearly exams commence Dec 08. Minimum 75% attendance mandatory for admit cards.',
        fullContent:
            'The Examination Directorate has released the official routine for the Half-Yearly Examinations. Admit cards will be handed over by respective Class Teachers next week. Students must be present in proper school uniform.',
        publishedDate: DateTime.now().subtract(const Duration(hours: 4)),
        category: NoticeCategory.exam,
        isUrgent: true,
        publishedBy: 'Office of the Principal & Exam Cell',
      ),
      CampusNotice(
        id: 'notice_2',
        title: 'Term-1 Parent-Teacher Meeting (PTM)',
        summary:
            'Scheduled for Saturday, Nov 29 from 9:00 AM to 1:00 PM in respective classrooms.',
        fullContent:
            'All parents are warmly invited to attend the Term-1 PTM to discuss their ward\'s academic progress, class performance, and homework submissions with the Class Teacher and Subject Teachers.',
        publishedDate: DateTime.now().subtract(const Duration(days: 1)),
        category: NoticeCategory.event,
        publishedBy: 'School Administration',
      ),
      CampusNotice(
        id: 'notice_3',
        title: 'Annual Sports Day & Winter Uniform Notification',
        summary:
            'Switch to winter uniform from Dec 01. Sports Day house trials start next week.',
        fullContent:
            'Starting Monday, Dec 01, all students are required to wear the official navy blue school blazer. Inter-house sports selection trials for track events and football will take place during zero periods.',
        publishedDate: DateTime.now().subtract(const Duration(days: 2)),
        category: NoticeCategory.academic,
        publishedBy: 'Physical Education Department',
      ),
      CampusNotice(
        id: 'notice_4',
        title: 'Upcoming Festival Holiday Declaration',
        summary:
            'School and administrative offices will remain closed on Friday.',
        fullContent:
            'The school will remain closed for all students and staff this Friday on account of the festive holiday. Regular morning classes will resume on Monday at 8:00 AM sharp.',
        publishedDate: DateTime.now().subtract(const Duration(days: 4)),
        category: NoticeCategory.holiday,
        publishedBy: 'Principal\'s Office',
      ),
    ]);

    // 6. Faculty Mentors
    _mentors.addAll([
      const FacultyMentor(
        id: 'fac_1',
        name: 'Dr. Rajeshwari Raman',
        designation: 'Professor & Class Advisor (CSE VI Sem)',
        department: 'Computer Science & Engineering',
        email: 'rajeshwari.r@intelliattend.edu',
        phone: '+91 98450 12345',
        officeRoom: 'Tech Block 3, Room 314',
        availableHours: 'Mon - Fri (03:30 PM - 05:00 PM)',
      ),
      const FacultyMentor(
        id: 'fac_2',
        name: 'Prof. Ananth Kumar',
        designation: 'Associate Professor & First-Year Mentor',
        department: 'Electronics & Communication',
        email: 'ananth.k@intelliattend.edu',
        phone: '+91 98450 67890',
        officeRoom: 'Admin Annex, Cabin 108',
        availableHours: 'Tue & Thu (02:00 PM - 04:00 PM)',
      ),
      const FacultyMentor(
        id: 'fac_3',
        name: 'Dr. K. Srinivas',
        designation: 'Head of Department (Mathematics)',
        department: 'Applied Sciences',
        email: 'srinivas.k@intelliattend.edu',
        phone: '+91 98450 99887',
        officeRoom: 'Sciences Block, Room 201',
        availableHours: 'Wed (11:00 AM - 01:00 PM)',
      ),
    ]);

    // 7. Student Bus Transit Profiles
    final isMorning = DateTime.now().hour < 12;
    _childTransits['child_1'] = StudentBusTransit(
      childId: 'child_1',
      isOnBus:
          false, // Inactive by default: Gray & non-clickable until student enters bus and taps RFID
      busNumber: 'Bus #14',
      vehiclePlate: 'KA-04-E-2048',
      routeName: isMorning
          ? 'Route 14B • Morning School Express'
          : 'Route 14B • Evening Home Express',
      driverName: 'Ramesh Sharma',
      driverPhone: '+91 98450 77665',
      driverRating: '4.9',
      driverExperience: '8 Yrs Exp',
      rfidCardNumber: 'RFID-88391-A',
      boardedAt: DateTime.now().subtract(const Duration(minutes: 6)),
      pickupLocation: isMorning
          ? 'Green Valley Sector 4 Stop'
          : 'Campus Main North Tech Gate',
      destinationCampus: isMorning
          ? 'Campus Main North Tech Gate'
          : 'Green Valley Residence (Home)',
      destinationType: isMorning
          ? TransitDestinationType.school
          : TransitDestinationType.home,
      estimatedMinutes: 14,
      remainingKm: 4.8,
      currentSpeed: 38.0,
      progressFraction: 0.15,
      stage: TransitStage.inTransit,
      stops: const [
        StudentTransitStop(
          stopId: 'stop_1',
          name: 'Green Valley Sec 4 (Pickup)',
          scheduledTime: '08:12 AM',
          isCompleted: true,
          progressFraction: 0.05,
        ),
        StudentTransitStop(
          stopId: 'stop_2',
          name: 'HSR 5th Main Junction',
          scheduledTime: '08:18 AM',
          isCompleted: false,
          isNext: true,
          progressFraction: 0.28,
        ),
        StudentTransitStop(
          stopId: 'stop_3',
          name: 'Silk Board Tech Flyover',
          scheduledTime: '08:25 AM',
          isCompleted: false,
          progressFraction: 0.52,
        ),
        StudentTransitStop(
          stopId: 'stop_4',
          name: 'Electronic City Tollway',
          scheduledTime: '08:32 AM',
          isCompleted: false,
          progressFraction: 0.75,
        ),
        StudentTransitStop(
          stopId: 'stop_5',
          name: 'Campus Main North Gate',
          scheduledTime: '08:40 AM',
          isCompleted: false,
          progressFraction: 0.98,
        ),
      ],
    );

    _childTransits['child_2'] = StudentBusTransit(
      childId: 'child_2',
      isOnBus: false, // In normal time, stays as Enrolled Student Card!
      busNumber: 'Bus #08',
      vehiclePlate: 'KA-04-F-1102',
      routeName: 'Route 08A • North Campus Shuttler',
      driverName: 'Manjunath Gowda',
      driverPhone: '+91 98450 33211',
      driverRating: '4.8',
      driverExperience: '6 Yrs Exp',
      rfidCardNumber: 'RFID-99412-B',
      boardedAt: DateTime.now().subtract(const Duration(minutes: 4)),
      pickupLocation: 'Koramangala 4th Block Stop',
      destinationCampus: 'Campus Science Block Gate',
      estimatedMinutes: 18,
      remainingKm: 6.2,
      currentSpeed: 34.0,
      progressFraction: 0.12,
      stage: TransitStage.inTransit,
      stops: const [
        StudentTransitStop(
          stopId: 'stop_c2_1',
          name: 'Koramangala 4th Block (Pickup)',
          scheduledTime: '08:10 AM',
          isCompleted: true,
          progressFraction: 0.05,
        ),
        StudentTransitStop(
          stopId: 'stop_c2_2',
          name: 'Sony World Junction',
          scheduledTime: '08:16 AM',
          isCompleted: false,
          isNext: true,
          progressFraction: 0.35,
        ),
        StudentTransitStop(
          stopId: 'stop_c2_3',
          name: 'Indiranagar 100ft Rd',
          scheduledTime: '08:25 AM',
          isCompleted: false,
          progressFraction: 0.65,
        ),
        StudentTransitStop(
          stopId: 'stop_c2_4',
          name: 'Campus Science Block Gate',
          scheduledTime: '08:35 AM',
          isCompleted: false,
          progressFraction: 0.98,
        ),
      ],
    );

    _childTransits['child_3'] = StudentBusTransit(
      childId: 'child_3',
      isOnBus: false,
      busNumber: 'Bus #08',
      vehiclePlate: 'KA-04-F-1102',
      routeName: 'Route 08A • Junior Wing Express',
      driverName: 'Manjunath Gowda',
      driverPhone: '+91 98450 33211',
      driverRating: '4.8',
      driverExperience: '6 Yrs Exp',
      rfidCardNumber: 'RFID-77204-C',
      boardedAt: DateTime.now().subtract(const Duration(minutes: 4)),
      pickupLocation: 'Koramangala 4th Block Stop',
      destinationCampus: 'Junior Wing Gate 2',
      estimatedMinutes: 16,
      remainingKm: 5.1,
      currentSpeed: 32.0,
      progressFraction: 0.14,
      stage: TransitStage.inTransit,
      stops: const [
        StudentTransitStop(
          stopId: 'stop_c3_1',
          name: 'Koramangala 4th Block (Pickup)',
          scheduledTime: '08:15 AM',
          isCompleted: true,
          progressFraction: 0.1,
        ),
        StudentTransitStop(
          stopId: 'stop_c3_2',
          name: 'Junior Wing Gate 2',
          scheduledTime: '08:35 AM',
          isCompleted: false,
          isNext: true,
          progressFraction: 0.95,
        ),
      ],
    );

    // 8. Notifications from Faculty & Campus Authorities
    _notifications.addAll([
      ParentNotificationMessage(
        id: 'notif_1',
        title: 'DAA Lab Performance & Practical Review',
        message:
            'Aarav has been demonstrating commendable consistency in Design & Analysis of Algorithms lab sessions. His aggregate attendance is strong at 84.6%. Please ensure he prepares for the upcoming complex algorithms evaluation next Tuesday.',
        senderName: 'Dr. Rajeshwari Raman',
        senderRole: 'Class Advisor & Mentor (CSE VI Sem)',
        senderDepartment: 'Computer Science & Engineering',
        senderPhone: '+91 98450 12345',
        senderEmail: 'rajeshwari.r@intelliattend.edu',
        senderType: NotificationSenderType.faculty,
        childId: 'child_1',
        childName: 'Aarav Boora',
        timestamp: DateTime.now().subtract(const Duration(minutes: 25)),
        priority: NotificationPriority.info,
        actionLabel: 'Call Mentor',
        actionRoute: 'call_mentor',
        isRead: false,
      ),
      ParentNotificationMessage(
        id: 'notif_2',
        title: 'Attendance Alert: Basic Electrical Engineering',
        message:
            'Dear Parent, Ananya\'s attendance in Basic Electrical Engineering (EE201) is currently at 60.0% (needs 21 consecutive lectures to achieve 75% cutoff). A special remedial clarification tutorial is scheduled this Thursday at 4:00 PM in Admin Block Room 108. Please advise her to attend.',
        senderName: 'Prof. Ananth Kumar',
        senderRole: 'HOD & First-Year Mentor (ECE)',
        senderDepartment: 'Electronics & Communication',
        senderPhone: '+91 98450 67890',
        senderEmail: 'ananth.k@intelliattend.edu',
        senderType: NotificationSenderType.faculty,
        childId: 'child_2',
        childName: 'Ananya Boora',
        timestamp: DateTime.now().subtract(const Duration(hours: 2)),
        priority: NotificationPriority.important,
        actionLabel: 'Call Faculty',
        actionRoute: 'call_mentor',
        isRead: false,
      ),
      ParentNotificationMessage(
        id: 'notif_3',
        title: 'Annual Parent-Teacher Conference (PTM) Invitation',
        message:
            'Dear Parents, the Semester IV & II Parent-Teacher Conference will convene this Saturday, 28th Nov at 10:00 AM. We encourage all parents to interact with department faculty regarding academic progress, semester milestones, and placements.',
        senderName: 'Office of the Principal',
        senderRole: 'Executive Office • College Administration',
        senderDepartment: 'Office of Principal Dr. V. Chandrasekhar',
        senderPhone: '+91 80 2345 6700',
        senderEmail: 'principal@intelliattend.edu',
        senderType: NotificationSenderType.authority,
        timestamp: DateTime.now().subtract(const Duration(hours: 5)),
        priority: NotificationPriority.important,
        actionLabel: 'View Circular',
        actionRoute: 'notices',
        isRead: false,
      ),
      ParentNotificationMessage(
        id: 'notif_4',
        title: 'Semester Examination Hall Ticket Eligibility Criterion',
        message:
            'Official Advisory: Mandatory 75% minimum aggregate attendance is strictly required for generating exam hall tickets. The condonation window for medical certificates closes on 30th Nov. Defaulter lists have been published on the departmental boards.',
        senderName: 'Controller of Examinations',
        senderRole: 'University Examination Branch',
        senderDepartment: 'Office of the COE',
        senderEmail: 'exams@intelliattend.edu',
        senderType: NotificationSenderType.authority,
        timestamp: DateTime.now().subtract(const Duration(hours: 22)),
        priority: NotificationPriority.urgent,
        actionLabel: 'View Attendance',
        actionRoute: 'attendance',
        isRead: true,
      ),
      ParentNotificationMessage(
        id: 'notif_5',
        title: 'Compiler Design Assignment #3 Grade Published',
        message:
            'Aarav\'s parsing algorithms assignment #3 has been evaluated and marked with Grade A (19/20). On-duty attendance for representing the university in the AI Hackathon has also been officially credited.',
        senderName: 'Dr. Sunita Rao',
        senderRole: 'Subject Professor (Compiler Design)',
        senderDepartment: 'Computer Science & Engineering',
        senderPhone: '+91 98450 33441',
        senderEmail: 'sunita.rao@intelliattend.edu',
        senderType: NotificationSenderType.faculty,
        childId: 'child_1',
        childName: 'Aarav Boora',
        timestamp: DateTime.now().subtract(const Duration(days: 1, hours: 4)),
        priority: NotificationPriority.info,
        actionLabel: 'Call Faculty',
        actionRoute: 'call_mentor',
        isRead: true,
      ),
      ParentNotificationMessage(
        id: 'notif_6',
        title: 'Bus Route #14 Schedule Adjustment Notice',
        message:
            'Due to highway flyover construction along Koramangala Outer Ring Road, Bus #14 (Morning School Express) will depart 10 minutes earlier starting Monday. Real-time RFID card entry and exit notifications remain operational on your mobile app.',
        senderName: 'Transport Department',
        senderRole: 'Campus Fleet & Safety Division',
        senderDepartment: 'Transport Office',
        senderPhone: '+91 80 2345 6788',
        senderType: NotificationSenderType.authority,
        timestamp: DateTime.now().subtract(const Duration(days: 2)),
        priority: NotificationPriority.info,
        isRead: true,
      ),
      ParentNotificationMessage(
        id: 'notif_7',
        title: 'Medical Leave Sanctioned (Viral Fever)',
        message:
            'Medical leave application (leave_101) for viral fever (14 Nov – 16 Nov) has been validated by the medical officer and officially approved. On-Duty attendance credit for 6 missed classes has been recorded in the central ERP.',
        senderName: 'Dean of Student Affairs',
        senderRole: 'Student Welfare & Leave Sanctioning Authority',
        senderDepartment: 'Academic Affairs Council',
        senderType: NotificationSenderType.authority,
        childId: 'child_1',
        childName: 'Aarav Boora',
        timestamp: DateTime.now().subtract(const Duration(days: 3)),
        priority: NotificationPriority.info,
        actionLabel: 'View Leave Record',
        actionRoute: 'leaves',
        isRead: true,
      ),
    ]);
  }
}

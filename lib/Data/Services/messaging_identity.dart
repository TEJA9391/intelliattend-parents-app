import 'package:firebase_auth/firebase_auth.dart';
import 'package:intelli_attend_faculty/Services/faculty_service.dart';

/// Resolves the active sender identity for shared messaging, WebSocket frames,
/// and notification filtering in both Parent and Faculty contexts.
class MessagingIdentity {
  MessagingIdentity._();

  static String? _parentNameOverride;

  static void setParentName(String? name) {
    final clean = name?.trim() ?? '';
    _parentNameOverride = clean.isEmpty ? null : clean;
  }

  /// Authoritative ID for the currently signed-in user.
  static String get currentUserId {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.trim().isNotEmpty) {
        return uid.trim();
      }
    } catch (_) {}

    final facultyId = FacultyService.canonicalId;
    if (facultyId != null && facultyId.trim().isNotEmpty) {
      return facultyId.trim();
    }

    return 'parent_user';
  }

  /// Display name attached to outgoing messages when creating local/optimistic records.
  static String get currentUserName {
    if (_parentNameOverride != null && _parentNameOverride!.isNotEmpty) {
      return _parentNameOverride!;
    }

    try {
      final displayName = FirebaseAuth.instance.currentUser?.displayName;
      if (displayName != null && displayName.trim().isNotEmpty) {
        return displayName.trim();
      }
    } catch (_) {}

    final facultyName = FacultyService.profile.value?.name;
    if (facultyName != null && facultyName.trim().isNotEmpty) {
      return facultyName.trim();
    }

    return 'Parent';
  }

  static bool isSelf(String? senderId) {
    if (senderId == null) return false;
    final clean = senderId.trim();
    if (clean.isEmpty) return false;
    if (clean == currentUserId) return true;
    final facultyId = FacultyService.canonicalId;
    return facultyId != null && facultyId.trim() == clean;
  }
}

import 'package:flutter/material.dart';

import 'package:intelli_attend_faculty/Data/Models/Messaging/messaging_models.dart';
import 'package:intelli_attend_faculty/Data/Repositories/Messaging/messaging_repository.dart';
import 'package:intelli_attend_faculty/Data/Services/message_cache_service.dart';
import 'package:intelli_attend_faculty/main.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Messaging/chat_screen.dart';
import 'package:intelli_attend_faculty/Services/sync_fcm_handler.dart';

/// Opens screens from notification payloads.
///
/// Supported payloads:
///   - `chat:<conversationId>` → opens the conversation in the chat screen.
///   - `bus_transit_update:<studentId>` → opens Home tab and focuses the student bus map.
class MessagingRouter {
  MessagingRouter._();

  static String? _pendingConversationId;

  /// Called when a notification with a `chat:` or `bus_transit_update:` payload is tapped.
  static void openChatFromPayload(String payload) {
    if (payload.startsWith('bus_transit_update:') ||
        payload.startsWith('bus_transit:')) {
      final idx = payload.indexOf(':');
      final studentId = idx != -1 ? payload.substring(idx + 1).trim() : '';
      if (studentId.isNotEmpty) {
        SyncFcmHandler.notifyTransitTap(studentId);
      }
      return;
    }
    if (!payload.startsWith('chat:')) return;
    final conversationId = payload.substring('chat:'.length).trim();
    if (conversationId.isEmpty) return;

    final navigator = IntelliAttendApp.navigatorKey.currentState;
    if (navigator == null) {
      _pendingConversationId = conversationId;
      return;
    }
    _openConversation(navigator, conversationId);
  }

  /// Invoked by the app shell once the navigator is ready (e.g. right after
  /// first frame) to flush any pending deep-link.
  static void flushPending() {
    final pending = _pendingConversationId;
    if (pending == null) return;
    _pendingConversationId = null;
    final navigator = IntelliAttendApp.navigatorKey.currentState;
    if (navigator != null) {
      _openConversation(navigator, pending);
    }
  }

  static Future<void> _openConversation(
      NavigatorState navigator, String conversationId) async {
    final cache = MessageCacheService.instance;
    final conversations = cache.loadConversations();

    ChatConversation? conversation;
    for (final c in conversations) {
      if (c.id == conversationId) {
        conversation = c;
        break;
      }
    }

    if (conversation == null) {
      final repo = MessagingRepository();
      if (await repo.isBackendAvailable) {
        final res = await repo.fetchConversation(conversationId);
        if (res.success && res.data != null) {
          conversation = res.data;
        }
      }
    }

    if (conversation == null) {
      // Reconstruct a shell from a direct peer id.
      final peerId = conversationId.startsWith('direct_')
          ? conversationId.substring('direct_'.length)
          : conversationId;
      final peer = StudentContact(
        id: peerId,
        name: 'Faculty',
        isFaculty: true,
      );
      conversation = ChatConversation(
        id: conversationId,
        peer: peer,
        createdAt: DateTime.now(),
      );
      await cache.upsertConversation(conversation);
    }

    if (!navigator.mounted) return;
    navigator.push(
      MaterialPageRoute(builder: (_) => ChatScreen(conversation: conversation!)),
    );
  }
}

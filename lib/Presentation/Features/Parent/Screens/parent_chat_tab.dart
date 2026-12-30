import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../Data/Models/Messaging/messaging_models.dart';
import '../../../../Data/Repositories/Messaging/messaging_repository.dart';
import '../../../../Data/Services/message_cache_service.dart';
import '../../../../Services/chat_outbox_service.dart';
import '../../../../Services/chat_realtime_service.dart';
import '../../../../Services/persistence_service.dart';
import '../../../../Theme/app_theme.dart';
import '../../Messaging/chat_screen.dart';
import '../../Messaging/Widgets/peer_avatar.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/student_photo_viewer_dialog.dart';

/// School Parent Chat Tab — Exclusively shows:
/// 1. Class Teacher (pinned with role badge)
/// 2. Principal (pinned with administration badge)
/// 3. Teaching Faculty according to the student's daily timetable
class ParentChatTab extends StatefulWidget {
  const ParentChatTab({super.key});

  @override
  State<ParentChatTab> createState() => _ParentChatTabState();
}

class _ParentChatTabState extends State<ParentChatTab> {
  static const String _readChatsPrefKey = 'parent_read_chats_v1';

  final TextEditingController _searchController = TextEditingController();
  int _filterCategoryIndex =
      0; // 0: All, 1: Class Teacher, 2: Principal, 3: Timetable Faculty
  late Set<String> _readConversationIds;
  final Map<String, List<ChatConversation>> _serverConversationsByChild = {};
  String? _lastLoadedChildId;
  StreamSubscription<ChatRealtimeEvent>? _realtimeSub;
  bool _isLoadingConversations = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _readConversationIds = PersistenceService.isInitialized
        ? Set<String>.from(
            PersistenceService.prefs.getStringList(_readChatsPrefKey) ??
                const <String>[],
          )
        : <String>{};
    ChatRealtimeService.instance.connect();
    ChatOutboxService.instance.start();
    _realtimeSub = ChatRealtimeService.instance.events.listen((event) {
      if (!mounted) return;
      if (event.kind == 'message_new' ||
          event.kind == 'sync' ||
          event.kind == 'receipt') {
        final activeId = _lastLoadedChildId;
        if (activeId != null) {
          _loadServerConversations(studentId: activeId);
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final activeId = context.read<ParentController>().activeChild.id;
      _lastLoadedChildId = activeId;
      _loadServerConversations(studentId: activeId);
    });
  }

  Future<void> _loadServerConversations({
    required String studentId,
    bool forceRefresh = false,
  }) async {
    if (mounted) setState(() { _isLoadingConversations = true; _loadError = null; });
    try {
      final repo = MessagingRepository();
      if (forceRefresh) {
        repo.invalidateHealthCache();
        ChatRealtimeService.instance.connect();
      }
      if (!await repo.isBackendAvailable) {
        // Offline: don't show an error, just show empty state.
        if (mounted) setState(() { _isLoadingConversations = false; _loadError = null; });
        return;
      }
      final res = await repo.fetchConversations(studentId: studentId);
      if (res.success && res.data != null) {
        var list = res.data!;
        if (list.isEmpty) {
          final contactsRes = await repo.fetchContacts();
          if (contactsRes.success && contactsRes.data != null) {
            list = contactsRes.data!
                .map(
                  (peer) => ChatConversation(
                    id: 'contact_${peer.id}',
                    peer: peer,
                    lastMessage: peer.department ?? 'Tap to start a conversation',
                    lastMessageTime: DateTime.now(),
                  ),
                )
                .toList();
          }
        }
        for (final conv in res.data!) {
          await MessageCacheService.instance.upsertConversation(conv);
        }
        if (!mounted) return;
        setState(() {
          _serverConversationsByChild[studentId] = list;
          _isLoadingConversations = false;
        });
      } else {
        if (mounted) setState(() { _isLoadingConversations = false; _loadError = 'Failed to load conversations'; });
      }
    } catch (e) {
      if (mounted) setState(() { _isLoadingConversations = false; _loadError = 'Failed to load conversations'; });
    }
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _openChat(BuildContext context, ChatConversation conversation) async {
    HapticFeedback.selectionClick();
    final activeChildId = context.read<ParentController>().activeChild.id;

    // Clear unread highlight immediately once the newly arrived chat is opened
    final readConversation = conversation.resetUnread();
    if (!_readConversationIds.contains(conversation.id)) {
      setState(() {
        _readConversationIds.add(conversation.id);
      });
      if (PersistenceService.isInitialized) {
        await PersistenceService.prefs.setStringList(
          _readChatsPrefKey,
          _readConversationIds.toList(),
        );
      }
    }

    var targetConversation = readConversation;
    final repo = MessagingRepository();
    final backendReady = await repo.isBackendAvailable;
    if (backendReady &&
        (readConversation.id.startsWith('school_') ||
            readConversation.id.startsWith('contact_'))) {
      final opened = await repo.openConversationWith(
        readConversation.peer.id,
        studentId: activeChildId,
      );
      if (opened.success && opened.data != null && opened.data!.id.isNotEmpty) {
        targetConversation = opened.data!.resetUnread();
      }
    }

    // Cache conversation so ChatScreen can load history
    await MessageCacheService.instance.upsertConversation(targetConversation);

    // No fabricated chat history: when offline/unseeded, leave the
    // conversation empty rather than seeding demo messages.

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(conversation: targetConversation),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  void _confirmCall(BuildContext context, StudentContact peer) {
    HapticFeedback.mediumImpact();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.card(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.phone_in_talk_rounded,
                color: AppTheme.text(ctx),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Confirm Call',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.text(context),
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Would you like to call ${peer.name}?',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.text(context),
              ),
            ),
            if (peer.department != null && peer.department!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                peer.department!,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.phone_android_rounded,
                      size: 16, color: AppTheme.text(ctx)),
                  const SizedBox(width: 8),
                  Text(
                    peer.phone ?? 'Not available',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: AppTheme.text(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This will open your phone dialer to place the call.',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: AppTheme.textSecondary(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              _callFaculty(peer.phone);
            },
            icon: const Icon(Icons.call_rounded, size: 16),
            label: const Text('Call Now',
                style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2DD4BF),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  void _callFaculty(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    HapticFeedback.lightImpact();
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final parentController = context.watch<ParentController>();
    final child = parentController.activeChild;

    if (_lastLoadedChildId != child.id) {
      _lastLoadedChildId = child.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadServerConversations(studentId: child.id);
        }
      });
    }

    final serverList = _serverConversationsByChild[child.id];
    // No fake/demo conversations: show only real server data. Before the
    // server responds, _isLoadingConversations keeps the spinner visible.
    final baseConversations = serverList ?? const <ChatConversation>[];
    final allConversations = baseConversations
        .map((c) => _readConversationIds.contains(c.id) ? c.resetUnread() : c)
        .toList();
    final query = _searchController.text.trim().toLowerCase();

    // Category filter
    var filtered = allConversations.where((c) {
      if (_filterCategoryIndex == 1) {
        return c.peer.department?.contains('Class Teacher') ?? false;
      } else if (_filterCategoryIndex == 2) {
        return c.peer.department?.contains('Principal') ?? false;
      } else if (_filterCategoryIndex == 3) {
        return !(c.peer.department?.contains('Class Teacher') ?? false) &&
            !(c.peer.department?.contains('Principal') ?? false);
      }
      return true;
    }).toList();

    // Text search
    if (query.isNotEmpty) {
      filtered = filtered.where((c) {
        final name = c.peer.name.toLowerCase();
        final dept = (c.peer.department ?? '').toLowerCase();
        final last = (c.lastMessage ?? '').toLowerCase();
        return name.contains(query) ||
            dept.contains(query) ||
            last.contains(query);
      }).toList();
    }

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.bg(context),
        elevation: 0,
        centerTitle: false,
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Faculty Chat',
              style: GoogleFonts.inter(
                color: AppTheme.text(context),
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Class Teacher • Principal • Timetable Faculty',
              style: TextStyle(
                color: AppTheme.textSecondary(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // 1. Child Selection Pills (hidden when only 1 child is selected)
          if (parentController.children.length > 1)
            SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    for (int i = 0;
                        i < parentController.children.length;
                        i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      _buildChildPill(
                        context,
                        parentController,
                        parentController.children[i],
                        i,
                        child.id,
                        isDark,
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // 2. Search Input Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                ),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: AppTheme.text(context), fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Search by teacher name or subject...',
                  hintStyle: TextStyle(
                      color: AppTheme.textSecondary(context), fontSize: 13),
                  prefixIcon: Icon(Icons.search_rounded,
                      size: 20, color: AppTheme.textSecondary(context)),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // 3. Category Filter Chips — exact same pill style as the Notices tab.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildFilterChip(
                  context,
                  label: 'All (${allConversations.length})',
                  isSelected: _filterCategoryIndex == 0,
                  onTap: () => setState(() => _filterCategoryIndex = 0),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  context,
                  label: 'Class Teacher',
                  isSelected: _filterCategoryIndex == 1,
                  icon: Icons.person_outline,
                  onTap: () => setState(() => _filterCategoryIndex = 1),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  context,
                  label: 'Principal',
                  isSelected: _filterCategoryIndex == 2,
                  icon: Icons.admin_panel_settings_outlined,
                  onTap: () => setState(() => _filterCategoryIndex = 2),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  context,
                  label: 'Teaching Faculty',
                  isSelected: _filterCategoryIndex == 3,
                  icon: Icons.school_outlined,
                  onTap: () => setState(() => _filterCategoryIndex = 3),
                ),
              ],
            ),
          ),

          const SizedBox(height: 6),
          const Divider(height: 1),

          // 4. Conversations List
          Expanded(
            child: _isLoadingConversations
                ? const Center(
                    child: CircularProgressIndicator(
                        color: AppTheme.accentTeal))
                : _loadError != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                size: 40, color: Color(0xFFEF4444)),
                            const SizedBox(height: 12),
                            Text(_loadError!,
                                style: TextStyle(
                                    color: AppTheme.textSecondary(context),
                                    fontSize: 13)),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () => _loadServerConversations(
                                  studentId: child.id, forceRefresh: true),
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('Retry'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.accentTeal,
                                side: BorderSide(
                                    color: AppTheme.accentTeal
                                        .withValues(alpha: 0.4)),
                              ),
                            ),
                          ],
                        ),
                      )
                    : filtered.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.forum_outlined,
                                    size: 48,
                                    color: AppTheme.textSecondary(context)),
                                const SizedBox(height: 12),
                                Text(
                                  'No faculty found matching search',
                                  style: TextStyle(
                                      color: AppTheme.textSecondary(context),
                                      fontSize: 14),
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                    color: const Color(0xFF2DD4BF),
                    onRefresh: () => _loadServerConversations(
                      studentId: child.id,
                      forceRefresh: true,
                    ),
                    child: ListView.separated(
                      cacheExtent: 600,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(0, 6, 0, 100),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      indent: 74,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (ctx, idx) {
                      final c = filtered[idx];
                      final peer = c.peer;
                      final isUnread = c.unreadCount > 0;
                      final isClassTeacher =
                          peer.department?.contains('Class Teacher') ?? false;
                      final isPrincipal =
                          peer.department?.contains('Principal') ?? false;

                      final roleBadgeBg = isClassTeacher
                          ? const Color(0xFF2DD4BF).withValues(alpha: 0.15)
                          : isPrincipal
                              ? const Color(0xFFF59E0B).withValues(alpha: 0.15)
                              : (isDark
                                  ? Colors.white10
                                  : const Color(0xFFF1F5F9));

                      final roleBadgeFg = isClassTeacher
                          ? const Color(0xFF2DD4BF)
                          : isPrincipal
                              ? const Color(0xFFF59E0B)
                              : AppTheme.textSecondary(ctx);

                      final roleBadgeText = isClassTeacher
                          ? 'Class Teacher'
                          : isPrincipal
                              ? 'Principal'
                              : 'Timetable Faculty';

                      return InkWell(
                        onTap: () => _openChat(context, c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              // Avatar with live presence indicator
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  PeerAvatar(
                                    name: peer.name,
                                    radius: 24,
                                    imageUrl: peer.avatarUrl,
                                  ),
                                  if (peer.isOnline)
                                    Positioned(
                                      bottom: 0,
                                      right: 0,
                                      child: Container(
                                        width: 13,
                                        height: 13,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppTheme.bg(ctx),
                                            width: 2.2,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 14),

                              // Chat Info: Name + Role Chip & Last Message only
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            peer.name,
                                            style: TextStyle(
                                              color: isUnread
                                                  ? AppTheme.text(ctx)
                                                  : AppTheme.text(ctx)
                                                      .withValues(alpha: 0.78),
                                              fontSize: 15,
                                              fontWeight: isUnread
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: roleBadgeBg,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            roleBadgeText,
                                            style: TextStyle(
                                              color: roleBadgeFg,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      c.lastMessage ??
                                          'Tap to start conversation',
                                      style: TextStyle(
                                        color: isUnread
                                            ? (isDark
                                                ? const Color(0xFF2DD4BF)
                                                : const Color(0xFF0F766E))
                                            : AppTheme.textSecondary(ctx),
                                        fontSize: 13,
                                        fontWeight: isUnread
                                            ? FontWeight.w700
                                            : FontWeight.normal,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),

                              // Right side: Call button only
                              IconButton(
                                icon: Icon(
                                  Icons.phone_outlined,
                                  size: 20,
                                  color: AppTheme.textSecondary(ctx),
                                ),
                                tooltip: 'Call Faculty',
                                onPressed: () => _confirmCall(context, peer),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildChildPill(
    BuildContext context,
    ParentController parentController,
    ChildProfile item,
    int index,
    String activeChildId,
    bool isDark,
  ) {
    final isSelected = item.id == activeChildId;
    final fallbackPreset = fallbackAvatarPresetFor(item, index);
    final avatarSize = isSelected ? 24.0 : 28.0;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${item.name} (${item.program} - ${item.semester})',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          parentController.switchChild(item.id);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 12 : 4,
            vertical: isSelected ? 6 : 4,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF2DD4BF)
                : (isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF2DD4BF)
                  : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
            ),
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: avatarSize,
                  height: avatarSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? Colors.black.withValues(alpha: 0.16)
                          : (isDark
                              ? Colors.white24
                              : const Color(0xFFCBD5E1)),
                      width: 1.3,
                    ),
                  ),
                  child: ClipOval(
                    child: buildSmartAvatarImage(
                      item.avatarUrl,
                      width: avatarSize,
                      height: avatarSize,
                      iconSize: 16,
                      fallbackPreset: fallbackPreset,
                    ),
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${item.name} (${item.program} - ${item.semester})',
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Same pill style as the Notices tab category chips.
  Widget _buildFilterChip(
    BuildContext context, {
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    const activeBg = Color(0xFF2DD4BF);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? activeBg
                : (isDark ? const Color(0xFF161616) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? activeBg
                  : AppTheme.border(context).withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: isSelected
                      ? Colors.black
                      : AppTheme.textSecondary(context),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? Colors.black : AppTheme.text(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

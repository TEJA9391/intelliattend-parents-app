import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intelli_attend_faculty/Theme/app_theme.dart';
import 'package:intelli_attend_faculty/Data/Models/Auth/auth_session_model.dart';
import 'package:intelli_attend_faculty/Services/session_management_service.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Core/Models/device_data.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Faculty/device_detail_screen.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Controllers/parent_controller.dart';

class LoginDevicesScreen extends StatefulWidget {
  const LoginDevicesScreen({super.key});

  @override
  State<LoginDevicesScreen> createState() => _LoginDevicesScreenState();
}

class _LoginDevicesScreenState extends State<LoginDevicesScreen> {
  DeviceData? _localDevice;
  List<AuthSession> _serverSessions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);

    final localResult = await HardwareService.getDeviceSnapshot(forceRefresh: true);
    if (mounted) setState(() => _localDevice = localResult);

    try {
      final sessions = await SessionManagementService().getActiveSessions();
      if (mounted) setState(() => _serverSessions = sessions);
    } catch (_) {
      if (mounted) setState(() => _serverSessions = []);
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _revokeSession(AuthSession session) async {
    if (session.isCurrentDevice) {
      await _handleLogoutThisDevice();
      return;
    }
    if (session.sessionId.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Session ID unavailable for this device."),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    final name = session.displayName;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text("Log Out Device?"),
        content: Text("End the session on $name?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text("CANCEL", style: TextStyle(color: AppTheme.textSecondary(context))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("LOG OUT"),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isLoading = true);
    final success = await SessionManagementService().revokeSession(session.sessionId);
    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Logged out from $name"),
            backgroundColor: AppTheme.accentTeal,
            duration: const Duration(seconds: 3),
          ),
        );
        await _loadAll();
      } else {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to log out device"),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _revokeAllOtherSessions(String? currentSessionId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text("Log Out Other Devices?"),
        content: const Text("All other active devices will be signed out immediately."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text("CANCEL", style: TextStyle(color: AppTheme.textSecondary(context))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("LOG OUT ALL"),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);
    final revoked = await SessionManagementService().revokeAllOtherSessions(
      currentSessionId: currentSessionId,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          revoked > 0
              ? 'Logged out $revoked other ${revoked == 1 ? 'device' : 'devices'}'
              : 'Could not log out other devices',
        ),
        backgroundColor: revoked > 0 ? AppTheme.accentTeal : null,
        duration: const Duration(seconds: 3),
      ),
    );
    await _loadAll();
  }

  Future<void> _handleLogoutThisDevice() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text("Log Out This Device?"),
        content: const Text("You will be signed out from this device."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text("CANCEL", style: TextStyle(color: AppTheme.textSecondary(context))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("LOG OUT"),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await ParentController.logout(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to log out."),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  IconData _deviceIconForType(String deviceType) {
    switch (deviceType.toLowerCase()) {
      case 'ios':
        return Icons.phone_iphone_rounded;
      case 'web':
        return Icons.public_rounded;
      case 'desktop':
        return Icons.computer_rounded;
      case 'android':
        return Icons.android_rounded;
      default:
        return Icons.devices_other_rounded;
    }
  }

  String _formatLastActive(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return 'Active now';
    if (diff.inMinutes < 60) return 'Active ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Active ${diff.inHours}h ago';
    return 'Active ${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final currentSessions = _serverSessions.where((s) => s.isCurrentDevice).toList();
    final currentSession = currentSessions.isNotEmpty ? currentSessions.first : null;
    final otherSessions = _serverSessions.where((s) => !s.isCurrentDevice).toList();

    final currentName = (currentSession != null && currentSession.displayName != 'Unknown Device')
        ? currentSession.displayName
        : (_localDevice?.displayName ?? 'This Device');
    final currentOs = (currentSession != null && currentSession.osDisplay.isNotEmpty)
        ? currentSession.osDisplay
        : (_localDevice?.osDisplay ?? '');
    final currentIp = (currentSession != null && currentSession.ipAddress.isNotEmpty)
        ? currentSession.ipAddress
        : (_localDevice?.localIpAddress ?? '');

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.bg(context),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
        title: Text("Your devices", style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 20)),
      ),
      body: _isLoading && _localDevice == null
          ? const Center(child: CircularProgressIndicator(color: AppTheme.accentTeal))
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadAll,
                    color: AppTheme.accentTeal,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      children: [
                        if (_localDevice != null || currentSession != null)
                          _buildDeviceCard(
                            deviceName: currentName,
                            subtitle: currentOs,
                            ipAddress: currentIp,
                            location: currentSession?.location ?? '',
                            deviceIcon: _deviceIconForType(currentSession?.deviceType ?? 'android'),
                            isCurrentDevice: true,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DeviceDetailScreen(
                                  deviceName: currentName,
                                  ipAddress: currentIp,
                                  osDisplay: currentOs,
                                  location: currentSession?.location,
                                  isCurrentDevice: true,
                                ),
                              ),
                            ),
                          ),

                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "OTHER DEVICES",
                              style: TextStyle(
                                color: AppTheme.textSecondary(context).withValues(alpha: 0.5),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                letterSpacing: 1.2,
                              ),
                            ),
                            if (otherSessions.length > 1)
                              TextButton(
                                onPressed: _isLoading
                                    ? null
                                    : () => _revokeAllOtherSessions(currentSession?.sessionId),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.redAccent,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'Log out all',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (otherSessions.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.card(context),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppTheme.border(context)),
                            ),
                            child: Text(
                              'No other active sessions found.',
                              style: TextStyle(
                                color: AppTheme.textSecondary(context),
                                fontSize: 13,
                              ),
                            ),
                          )
                        else
                          ...otherSessions.map((s) {
                            final subtitleParts = <String>[
                              if (s.osDisplay.isNotEmpty) s.osDisplay,
                              if (s.ipAddress.isNotEmpty) s.ipAddress,
                              _formatLastActive(s.lastActive),
                            ];
                            return _buildDeviceCard(
                              deviceName: s.displayName,
                              subtitle: subtitleParts.join(' • '),
                              ipAddress: s.ipAddress,
                              location: s.location,
                              deviceIcon: _deviceIconForType(s.deviceType),
                              isCurrentDevice: false,
                              onRevoke: s.sessionId.isNotEmpty && !_isLoading
                                  ? () => _revokeSession(s)
                                  : null,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DeviceDetailScreen(
                                    deviceName: s.displayName,
                                    ipAddress: s.ipAddress,
                                    osDisplay: s.osDisplay,
                                    location: s.location,
                                    isCurrentDevice: false,
                                    onRevoke: s.sessionId.isNotEmpty
                                        ? () {
                                            Navigator.pop(context);
                                            _revokeSession(s);
                                          }
                                        : null,
                                  ),
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: _buildActionBtn("Log Out This Device", Icons.logout_rounded, Colors.redAccent, _handleLogoutThisDevice),
                ),
              ],
            ),
    );
  }

  Widget _buildDeviceCard({
    required String deviceName,
    required String subtitle,
    required String ipAddress,
    required IconData deviceIcon,
    required bool isCurrentDevice,
    String location = '',
    VoidCallback? onRevoke,
    VoidCallback? onTap,
  }) {
    final secondaryText = subtitle.isNotEmpty
        ? subtitle
        : (ipAddress.isNotEmpty
            ? ipAddress
            : (location.isNotEmpty ? location : 'Active session'));

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(16),
          border: isCurrentDevice
              ? Border.all(color: AppTheme.accentTeal.withValues(alpha: 0.35), width: 1.5)
              : Border.all(color: AppTheme.border(context)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF3DDC84).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(deviceIcon, color: const Color(0xFF3DDC84), size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          deviceName,
                          style: TextStyle(color: AppTheme.text(context), fontWeight: FontWeight.bold, fontSize: 15),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isCurrentDevice) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.accentTeal.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            "This device",
                            style: TextStyle(
                              color: AppTheme.accentTeal,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    secondaryText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppTheme.textSecondary(context), fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (!isCurrentDevice && onRevoke != null)
              TextButton(
                onPressed: onRevoke,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.35)),
                  ),
                ),
                child: const Text(
                  'Log out',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              )
            else
              Icon(Icons.chevron_right_rounded, color: AppTheme.textSecondary(context).withValues(alpha: 0.3), size: 22),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBtn(String label, IconData icon, Color color, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.4), width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label, style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14)),
      ),
    );
  }
}

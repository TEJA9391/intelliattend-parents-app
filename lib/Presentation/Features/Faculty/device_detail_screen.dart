import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intelli_attend_faculty/Theme/app_theme.dart';

class DeviceDetailScreen extends StatelessWidget {
  final String deviceName;
  final String ipAddress;
  final bool isCurrentDevice;
  final String? osDisplay;
  final String? location;
  final VoidCallback? onRevoke;

  const DeviceDetailScreen({
    super.key,
    required this.deviceName,
    required this.ipAddress,
    required this.isCurrentDevice,
    this.osDisplay,
    this.location,
    this.onRevoke,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.bg(context),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
        title: Text("Device Details", style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 20)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF3DDC84).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.android_rounded, color: Color(0xFF3DDC84), size: 56),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: Text(
              deviceName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppTheme.text(context), fontWeight: FontWeight.bold, fontSize: 22),
              textAlign: TextAlign.center,
            ),
          ),
          if (isCurrentDevice) ...[
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.accentTeal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'This device',
                  style: TextStyle(
                    color: AppTheme.accentTeal,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 32),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.border(context)),
            ),
            child: Column(
              children: [
                _buildRow(context, Icons.devices_other_rounded, "Device Name", deviceName),
                if (osDisplay != null && osDisplay!.trim().isNotEmpty) ...[
                  Divider(height: 1, color: AppTheme.border(context)),
                  _buildRow(context, Icons.info_outline_rounded, "Platform", osDisplay!),
                ],
                Divider(height: 1, color: AppTheme.border(context)),
                _buildRow(context, Icons.language_rounded, "IP Address", ipAddress.isNotEmpty ? ipAddress : "Not available"),
                if (location != null && location!.trim().isNotEmpty) ...[
                  Divider(height: 1, color: AppTheme.border(context)),
                  _buildRow(context, Icons.location_on_outlined, "Location", location!),
                ],
              ],
            ),
          ),
          if (!isCurrentDevice && onRevoke != null) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onRevoke,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.45), width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  'Log out this device',
                  style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppTheme.textSecondary(context)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppTheme.textSecondary(context), fontSize: 12, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppTheme.text(context), fontSize: 15, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

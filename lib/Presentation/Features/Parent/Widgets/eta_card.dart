import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Models/trip_eta_status.dart';

class EtaCard extends StatelessWidget {
  final String busNumber;
  final String destinationLabel; // Campus / Home
  final TripEtaStatus status;
  final String driverName;
  final String driverPhone;
  final String? driverPhotoUrl;

  const EtaCard({
    super.key,
    required this.busNumber,
    required this.destinationLabel,
    required this.status,
    required this.driverName,
    required this.driverPhone,
    this.driverPhotoUrl,
  });

  Future<void> _callDriver() async {
    final phone = driverPhone.trim();
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final busLabel = busNumber.split('(').first.trim();
    final subtitle = '$busLabel · $destinationLabel';
    final name = driverName.trim().isEmpty ? 'Driver' : driverName.trim();
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : 'D';
    final hasPhone = driverPhone.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            status.statusText,
            style: const TextStyle(
                color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
                color: Color(0xFFB5B5B5),
                fontSize: 12,
                fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _EtaBlock(status: status),
              const Spacer(),
              _DriverBlock(
                name: name,
                initial: initial,
                photoUrl: driverPhotoUrl,
              ),
              if (hasPhone) ...[
                const SizedBox(width: 10),
                _CallButton(onTap: _callDriver),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _EtaBlock extends StatelessWidget {
  final TripEtaStatus status;
  const _EtaBlock({required this.status});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status.etaLabel,
              style: const TextStyle(
                  color: Color(0xFF35F26F),
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  height: 1.0),
            ),
            if (status.etaSubLabel.isNotEmpty)
              Text(
                status.etaSubLabel,
                style: const TextStyle(
                    color: Color(0xFF35F26F),
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.1),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            status.etaCaption,
            style: const TextStyle(
                color: Color(0xFFB5B5B5),
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _DriverBlock extends StatelessWidget {
  final String name;
  final String initial;
  final String? photoUrl;
  const _DriverBlock(
      {required this.name, required this.initial, this.photoUrl});

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (photoUrl ?? '').trim().isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: const Color(0xFF2E2E2E),
          backgroundImage: hasPhoto ? NetworkImage(photoUrl!.trim()) : null,
          child: hasPhoto
              ? null
              : Text(initial,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const Text(
              'Bus Driver',
              style: TextStyle(
                  color: Color(0xFFB5B5B5),
                  fontSize: 11,
                  fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ],
    );
  }
}

class _CallButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CallButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0F3D22),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(Icons.call_rounded, color: Color(0xFF35F26F), size: 22),
        ),
      ),
    );
  }
}

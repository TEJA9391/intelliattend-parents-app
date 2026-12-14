import 'package:flutter/material.dart';

import '../Models/parent_models.dart';

class TripTimelineCard extends StatelessWidget {
  final StudentBusTransit transit;

  const TripTimelineCard({super.key, required this.transit});

  @override
  Widget build(BuildContext context) {
    // Only used on the dark BusTripLiveScreen: translucent dark fill, no blur.
    const textMuted = Colors.white54;
    const textPrimary = Colors.white;
    final events = transit.tripTimeline ?? const <TripTimelineEvent>[];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Trip Timeline',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary)),
          const SizedBox(height: 8),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No events yet.',
                  style: TextStyle(fontSize: 12, color: textMuted)),
            )
          else
            ...events.map((e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(top: 5, right: 10),
                        decoration: const BoxDecoration(
                          color: Color(0xFF2DD4BF),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.label,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary)),
                            if (e.at != null)
                              Text(
                                e.at!.toLocal().toString().substring(11, 16),
                                style: TextStyle(fontSize: 11, color: textMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
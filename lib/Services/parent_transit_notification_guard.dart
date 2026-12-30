/// Guard for bus live-tracking alerts.
///
/// A `bus_transit_update` FCM can also carry arrival/stale status updates.
/// Live-tracking notifications must only appear when the server payload
/// confirms the child is actually on the bus after an RFID tap.
class ParentTransitNotificationGuard {
  ParentTransitNotificationGuard._();

  static const Set<String> activeStages = {
    'boarded',
    'in_transit',
    'approaching_campus',
    'approaching',
    'on_route',
    'in_trip',
    'started',
    'active',
  };

  static bool isConfirmedOnBus(Map<String, dynamic> data) {
    final isOnBus = data['is_on_bus'];
    final isOnBusStr = isOnBus?.toString().trim().toLowerCase();
    if (isOnBusStr == 'false') return false;

    final confirmedFlag = isOnBus == true || isOnBusStr == 'true';
    final rawStage = data['stage'] ?? data['status'];
    final stage = rawStage?.toString().trim().toLowerCase() ?? '';
    // `stage: boarded` is the server's RFID tap record even when the flag is
    // omitted; any other active stage requires an explicit on-bus flag.
    if (!confirmedFlag && stage != 'boarded') return false;
    if (stage.isEmpty) return confirmedFlag;
    return activeStages.contains(stage);
  }
}

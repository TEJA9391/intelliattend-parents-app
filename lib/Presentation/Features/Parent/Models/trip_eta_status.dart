import 'parent_models.dart';

class TripEtaViewData {
  final String childId;
  final String busNumber;
  final String destinationLabel;
  final String driverName;
  final String driverPhone;
  final String? driverPhotoUrl;
  final TripEtaStatus status;
  final int progressPercent;

  const TripEtaViewData({
    required this.childId,
    required this.busNumber,
    required this.destinationLabel,
    required this.driverName,
    required this.driverPhone,
    required this.driverPhotoUrl,
    required this.status,
    required this.progressPercent,
  });
}

/// Single source of truth for ETA-card wording (in-app + Android notification).
class TripEtaStatus {
  final String title;
  final String etaLabel; // e.g. "12m", "1h", or "Reached"/"Arrived"
  final String etaSubLabel; // e.g. "24m" when >= 60 min, else ""
  final String etaCaption; // "Estimated\nArrival time" or ""
  final String statusText;
  final bool completed;
  final double progress; // 0..1

  const TripEtaStatus({
    required this.title,
    required this.etaLabel,
    required this.etaSubLabel,
    required this.etaCaption,
    required this.statusText,
    required this.completed,
    required this.progress,
  });

  static TripEtaStatus fromTransit(StudentBusTransit t,
      {double? computedProgress}) {
    final isHomeTrip = t.destinationType == TransitDestinationType.home;
    final toSchool = !isHomeTrip;
    final busLabel = t.busNumber.split('(').first.trim();
    final destLabel = toSchool ? 'Campus' : 'Home';

    final p = (computedProgress ?? t.progressFraction).clamp(0.0, 1.0);
    final confirmedEnd = t.isServerStream ? t.isConfirmedArrival : t.isReached;
    final completed = confirmedEnd ||
        (t.estimatedMinutes <= 0 &&
            p >= 0.97 &&
            t.isOnBus == false &&
            t.reachedAt != null);

    if (completed) {
      return TripEtaStatus(
        title: '$busLabel · $destLabel',
        etaLabel: toSchool ? 'Reached' : 'Arrived',
        etaSubLabel: '',
        etaCaption: '',
        statusText:
            toSchool ? 'Bus has reached school' : 'Bus has arrived home',
        completed: true,
        progress: 1.0,
      );
    }

    final notStarted =
        p <= 0.01 && !t.isVehicleMoving && (t.currentSpeed < 1.0);
    final statusText = notStarted
        ? 'Bus is waiting for departure'
        : (toSchool ? 'On the way to school' : 'Bus is arriving');

    final mins = t.estimatedMinutes;
    String etaLabel;
    String etaSub = '';
    String caption = 'Estimated\nArrival time';
    if (mins > 0) {
      if (mins >= 60) {
        etaLabel = '${mins ~/ 60}h';
        final rem = mins % 60;
        etaSub = rem > 0 ? '${rem}m' : '';
      } else {
        etaLabel = '${mins}m';
      }
    } else {
      etaLabel = '--';
      caption = 'ETA\nunavailable';
    }

    return TripEtaStatus(
      title: '$busLabel · $destLabel',
      etaLabel: etaLabel,
      etaSubLabel: etaSub,
      etaCaption: caption,
      statusText: statusText,
      completed: false,
      progress: p,
    );
  }
}

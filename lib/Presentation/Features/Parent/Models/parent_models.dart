import 'package:flutter/material.dart';

/// Represents a linked child profile for a parent.
class ChildProfile {
  final String id;
  final String name;
  final String rollNumber;
  final String program; // e.g. "B.Tech Computer Science & Engineering"
  final String semester; // e.g. "6th Sem - Section A"
  final String avatarUrl;
  final String bloodGroup;
  final String mentorName;
  final String mentorPhone;
  final double overallAttendance; // percentage e.g. 84.5
  final String academicYear;

  const ChildProfile({
    required this.id,
    required this.name,
    required this.rollNumber,
    required this.program,
    required this.semester,
    required this.avatarUrl,
    required this.bloodGroup,
    required this.mentorName,
    required this.mentorPhone,
    required this.overallAttendance,
    this.academicYear = '2026 - 2027',
  });

  ChildProfile copyWith({
    String? id,
    String? name,
    String? rollNumber,
    String? program,
    String? semester,
    String? avatarUrl,
    String? bloodGroup,
    String? mentorName,
    String? mentorPhone,
    double? overallAttendance,
    String? academicYear,
  }) {
    return ChildProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      rollNumber: rollNumber ?? this.rollNumber,
      program: program ?? this.program,
      semester: semester ?? this.semester,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      mentorName: mentorName ?? this.mentorName,
      mentorPhone: mentorPhone ?? this.mentorPhone,
      overallAttendance: overallAttendance ?? this.overallAttendance,
      academicYear: academicYear ?? this.academicYear,
    );
  }

  String get department => program;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'roll_number': rollNumber,
        'program': program,
        'semester': semester,
        'avatar_url': avatarUrl,
        'blood_group': bloodGroup,
        'mentor_name': mentorName,
        'mentor_phone': mentorPhone,
        'overall_attendance': overallAttendance,
        'academic_year': academicYear,
      };

  factory ChildProfile.fromJson(Map<String, dynamic> json) {
    String str(String a, [String? b]) =>
        (json[a] ?? (b != null ? json[b] : null) ?? '').toString().trim();
    final mentorMap = json['mentor'] is Map
        ? Map<String, dynamic>.from(json['mentor'] as Map)
        : null;
    final attRaw = json['overall_attendance'] ?? json['overallAttendance'];
    final att = attRaw is num
        ? attRaw.toDouble()
        : (double.tryParse(attRaw?.toString() ?? '') ?? 0.0);
    final className = str('program', 'class_name');
    final sectionVal = str('semester', 'section');
    return ChildProfile(
      id: str('id', 'student_id'),
      name: str('name', 'full_name'),
      rollNumber: str('roll_number', 'rollNumber'),
      program: className,
      semester: sectionVal,
      avatarUrl: str('avatar_url', 'avatarUrl'),
      bloodGroup: str('blood_group', 'bloodGroup'),
      mentorName: (mentorMap?['name'] ?? str('mentor_name', 'mentorName'))
          .toString()
          .trim(),
      mentorPhone: (mentorMap?['phone'] ?? str('mentor_phone', 'mentorPhone'))
          .toString()
          .trim(),
      overallAttendance: att,
      academicYear: str('academic_year', 'academicYear').isNotEmpty
          ? str('academic_year', 'academicYear')
          : '2026 - 2027',
    );
  }

  Color get attendanceColor {
    if (overallAttendance >= 75.0) {
      return const Color(0xFF2DD4BF); // Teal Green
    } else if (overallAttendance >= 65.0) {
      return const Color(0xFFFBBF24); // Amber
    } else {
      return const Color(0xFFEF4444); // Red Critical
    }
  }

  String get attendanceStatusLabel {
    if (overallAttendance >= 75.0) {
      return 'Safe (Eligible)';
    } else if (overallAttendance >= 65.0) {
      return 'Warning (Near Cutoff)';
    } else {
      return 'Critical Defaulter';
    }
  }
}

/// Comprehensive Student Health & Medical ID Record (Apple Health Style)
class StudentHealthRecord {
  final String childId;
  final String bloodGroup;
  final String allergies;
  final String chronicConditions;
  final String dailyMedications;
  final String criticalDirectives;
  final String insuranceProvider;
  final String insurancePolicyNumber;
  final String campusClinicOpdId;
  final String primaryDoctorName;
  final String primaryDoctorPhone;
  final String preferredHospital;
  final bool isOrganDonor;
  final String dietaryNeeds;
  final String heightCm;
  final String weightKg;
  final String sensoryAids;

  const StudentHealthRecord({
    required this.childId,
    this.bloodGroup = '',
    this.allergies = '',
    this.chronicConditions = '',
    this.dailyMedications = '',
    this.criticalDirectives = '',
    this.insuranceProvider = '',
    this.insurancePolicyNumber = '',
    this.campusClinicOpdId = '',
    this.primaryDoctorName = '',
    this.primaryDoctorPhone = '',
    this.preferredHospital = '',
    this.isOrganDonor = false,
    this.dietaryNeeds = '',
    this.heightCm = '',
    this.weightKg = '',
    this.sensoryAids = '',
  });

  bool get isEmpty =>
      bloodGroup.trim().isEmpty &&
      allergies.trim().isEmpty &&
      chronicConditions.trim().isEmpty &&
      dailyMedications.trim().isEmpty &&
      criticalDirectives.trim().isEmpty &&
      insuranceProvider.trim().isEmpty &&
      insurancePolicyNumber.trim().isEmpty &&
      campusClinicOpdId.trim().isEmpty &&
      primaryDoctorName.trim().isEmpty &&
      primaryDoctorPhone.trim().isEmpty &&
      preferredHospital.trim().isEmpty &&
      dietaryNeeds.trim().isEmpty &&
      heightCm.trim().isEmpty &&
      weightKg.trim().isEmpty &&
      sensoryAids.trim().isEmpty;

  Map<String, dynamic> toJson() => {
        'child_id': childId,
        'blood_group': bloodGroup,
        'allergies': allergies,
        'chronic_conditions': chronicConditions,
        'daily_medications': dailyMedications,
        'critical_directives': criticalDirectives,
        'insurance_provider': insuranceProvider,
        'insurance_policy_number': insurancePolicyNumber,
        'campus_clinic_opd_id': campusClinicOpdId,
        'primary_doctor_name': primaryDoctorName,
        'primary_doctor_phone': primaryDoctorPhone,
        'preferred_hospital': preferredHospital,
        'is_organ_donor': isOrganDonor,
        'dietary_needs': dietaryNeeds,
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'sensory_aids': sensoryAids,
      };

  factory StudentHealthRecord.fromJson(
      String childId, Map<String, dynamic> json) {
    String str(String a, [String? b]) =>
        (json[a] ?? (b != null ? json[b] : null) ?? '').toString().trim();
    return StudentHealthRecord(
      childId: childId,
      bloodGroup: str('blood_group', 'bloodGroup'),
      allergies: str('allergies'),
      chronicConditions: str('chronic_conditions', 'chronicConditions'),
      dailyMedications: str('daily_medications', 'dailyMedications'),
      criticalDirectives: str('critical_directives', 'criticalDirectives'),
      insuranceProvider: str('insurance_provider', 'insuranceProvider'),
      insurancePolicyNumber:
          str('insurance_policy_number', 'insurancePolicyNumber'),
      campusClinicOpdId: str('campus_clinic_opd_id', 'campusClinicOpdId'),
      primaryDoctorName: str('primary_doctor_name', 'primaryDoctorName'),
      primaryDoctorPhone: str('primary_doctor_phone', 'primaryDoctorPhone'),
      preferredHospital: str('preferred_hospital', 'preferredHospital'),
      isOrganDonor:
          json['is_organ_donor'] == true || json['isOrganDonor'] == true,
      dietaryNeeds: str('dietary_needs', 'dietaryNeeds'),
      heightCm: str('height_cm', 'heightCm'),
      weightKg: str('weight_kg', 'weightKg'),
      sensoryAids: str('sensory_aids', 'sensoryAids'),
    );
  }

  StudentHealthRecord copyWith({
    String? childId,
    String? bloodGroup,
    String? allergies,
    String? chronicConditions,
    String? dailyMedications,
    String? criticalDirectives,
    String? insuranceProvider,
    String? insurancePolicyNumber,
    String? campusClinicOpdId,
    String? primaryDoctorName,
    String? primaryDoctorPhone,
    String? preferredHospital,
    bool? isOrganDonor,
    String? dietaryNeeds,
    String? heightCm,
    String? weightKg,
    String? sensoryAids,
  }) {
    return StudentHealthRecord(
      childId: childId ?? this.childId,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      allergies: allergies ?? this.allergies,
      chronicConditions: chronicConditions ?? this.chronicConditions,
      dailyMedications: dailyMedications ?? this.dailyMedications,
      criticalDirectives: criticalDirectives ?? this.criticalDirectives,
      insuranceProvider: insuranceProvider ?? this.insuranceProvider,
      insurancePolicyNumber: insurancePolicyNumber ?? this.insurancePolicyNumber,
      campusClinicOpdId: campusClinicOpdId ?? this.campusClinicOpdId,
      primaryDoctorName: primaryDoctorName ?? this.primaryDoctorName,
      primaryDoctorPhone: primaryDoctorPhone ?? this.primaryDoctorPhone,
      preferredHospital: preferredHospital ?? this.preferredHospital,
      isOrganDonor: isOrganDonor ?? this.isOrganDonor,
      dietaryNeeds: dietaryNeeds ?? this.dietaryNeeds,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      sensoryAids: sensoryAids ?? this.sensoryAids,
    );
  }
}

/// Represents attendance for a single period/lecture today.
enum PeriodStatus { present, absent, late, upcoming, cancelled }

class PeriodAttendance {
  final String periodNumber;
  final String subjectName;
  final String subjectCode;
  final String startTime;
  final String endTime;
  final String room;
  final String facultyName;
  final PeriodStatus status;
  final String? timeMarked;

  const PeriodAttendance({
    required this.periodNumber,
    required this.subjectName,
    required this.subjectCode,
    required this.startTime,
    required this.endTime,
    required this.room,
    required this.facultyName,
    required this.status,
    this.timeMarked,
  });

  factory PeriodAttendance.fromJson(Map<String, dynamic> json) {
    final rawStatus =
        (json['status'] ?? 'upcoming').toString().trim().toLowerCase();
    final status = switch (rawStatus) {
      'present' => PeriodStatus.present,
      'absent' => PeriodStatus.absent,
      'late' => PeriodStatus.late,
      'cancelled' => PeriodStatus.cancelled,
      _ => PeriodStatus.upcoming,
    };
    final explicitTimeMarked =
        (json['time_marked'] ?? json['timeMarked'])?.toString();
    final checkInTime = json['check_in_time']?.toString().trim() ?? '';
    final checkInMethod = json['check_in_method']?.toString().trim() ?? '';
    final derivedTimeMarked = (explicitTimeMarked != null &&
            explicitTimeMarked.trim().isNotEmpty)
        ? explicitTimeMarked
        : (checkInTime.isNotEmpty
            ? (checkInMethod.isNotEmpty
                ? '$checkInTime via $checkInMethod'
                : checkInTime)
            : null);

    return PeriodAttendance(
      periodNumber:
          (json['period_number'] ?? json['periodNumber'] ?? '').toString(),
      subjectName:
          (json['subject_name'] ?? json['subjectName'] ?? '').toString(),
      subjectCode:
          (json['subject_code'] ?? json['subjectCode'] ?? '').toString(),
      startTime: (json['start_time'] ?? json['startTime'] ?? '').toString(),
      endTime: (json['end_time'] ?? json['endTime'] ?? '').toString(),
      room: (json['room'] ?? json['room_id'] ?? '').toString(),
      facultyName:
          (json['faculty_name'] ?? json['facultyName'] ?? '').toString(),
      status: status,
      timeMarked: derivedTimeMarked,
    );
  }

  Color get statusColor {
    switch (status) {
      case PeriodStatus.present:
        return const Color(0xFF2DD4BF);
      case PeriodStatus.absent:
        return const Color(0xFFEF4444);
      case PeriodStatus.late:
        return const Color(0xFFFBBF24);
      case PeriodStatus.upcoming:
        return const Color(0xFF94A3B8);
      case PeriodStatus.cancelled:
        return const Color(0xFF64748B);
    }
  }

  String get statusText {
    switch (status) {
      case PeriodStatus.present:
        return 'Present';
      case PeriodStatus.absent:
        return 'Absent';
      case PeriodStatus.late:
        return 'Late Check-in';
      case PeriodStatus.upcoming:
        return 'Upcoming';
      case PeriodStatus.cancelled:
        return 'Cancelled';
    }
  }

  IconData get statusIcon {
    switch (status) {
      case PeriodStatus.present:
        return Icons.check_circle_rounded;
      case PeriodStatus.absent:
        return Icons.cancel_rounded;
      case PeriodStatus.late:
        return Icons.access_time_filled_rounded;
      case PeriodStatus.upcoming:
        return Icons.schedule_rounded;
      case PeriodStatus.cancelled:
        return Icons.event_busy_rounded;
    }
  }
}

/// Represents course-level cumulative attendance.
class SubjectAttendance {
  final String subjectName;
  final String code;
  final String facultyName;
  final int attendedClasses;
  final int totalClasses;

  const SubjectAttendance({
    required this.subjectName,
    required this.code,
    required this.facultyName,
    required this.attendedClasses,
    required this.totalClasses,
  });

  factory SubjectAttendance.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
    return SubjectAttendance(
      subjectName: (json['subject_name'] ??
              json['subjectName'] ??
              json['course_code'] ??
              '')
          .toString(),
      code: (json['code'] ?? json['course_code'] ?? '').toString(),
      facultyName:
          (json['faculty_name'] ?? json['facultyName'] ?? '').toString(),
      attendedClasses: parseInt(
          json['attended_classes'] ?? json['attended_sessions'] ?? 0),
      totalClasses:
          parseInt(json['total_classes'] ?? json['total_sessions'] ?? 0),
    );
  }

  double get percentage =>
      totalClasses > 0 ? (attendedClasses / totalClasses) * 100 : 0.0;

  /// Number of classes needed to reach 75%, or how many can be missed
  int get safeMarginOrNeededClasses {
    if (percentage >= 75.0) {
      final canMiss = ((4 * attendedClasses - 3 * totalClasses) / 3).floor();
      return canMiss < 0 ? 0 : canMiss;
    } else {
      final needed = 3 * totalClasses - 4 * attendedClasses;
      return needed < 0 ? 0 : needed;
    }
  }

  Color get statusColor {
    if (percentage >= 75.0) {
      return const Color(0xFF2DD4BF);
    } else if (percentage >= 65.0) {
      return const Color(0xFFFBBF24);
    } else {
      return const Color(0xFFEF4444);
    }
  }
}

/// Represents a Leave application.
enum LeaveStatus { pending, approved, rejected }

class LeaveRequest {
  final String id;
  final String childId;
  final String leaveType; // e.g. "Medical Leave", "Family Event", "Academic On-Duty"
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
  final LeaveStatus status;
  final DateTime appliedAt;
  final String? approvedBy;
  final String? reviewRemarks;

  const LeaveRequest({
    required this.id,
    required this.childId,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.reason,
    required this.status,
    required this.appliedAt,
    this.approvedBy,
    this.reviewRemarks,
  });

  factory LeaveRequest.fromJson(
      Map<String, dynamic> json, String fallbackChildId) {
    final rawStatus =
        (json['status'] ?? 'pending').toString().trim().toLowerCase();
    final status = switch (rawStatus) {
      'approved' => LeaveStatus.approved,
      'rejected' => LeaveStatus.rejected,
      _ => LeaveStatus.pending,
    };
    DateTime parseDt(dynamic v) =>
        DateTime.tryParse(v?.toString() ?? '') ?? DateTime.now();
    return LeaveRequest(
      id: (json['id'] ?? '').toString(),
      childId: (json['child_id'] ?? json['childId'] ?? fallbackChildId)
          .toString(),
      leaveType: (json['leave_type'] ?? json['leaveType'] ?? 'Leave').toString(),
      startDate: parseDt(json['start_date'] ?? json['from_date']),
      endDate: parseDt(json['end_date'] ?? json['to_date']),
      reason: (json['reason'] ?? '').toString(),
      status: status,
      appliedAt: parseDt(json['applied_at'] ?? json['created_at']),
      approvedBy: (json['approved_by'] ?? json['reviewer_name'])?.toString(),
      reviewRemarks:
          (json['review_remarks'] ?? json['review_comment'])?.toString(),
    );
  }

  Color get statusColor {
    switch (status) {
      case LeaveStatus.pending:
        return const Color(0xFFFBBF24);
      case LeaveStatus.approved:
        return const Color(0xFF2DD4BF);
      case LeaveStatus.rejected:
        return const Color(0xFFEF4444);
    }
  }

  String get statusLabel {
    switch (status) {
      case LeaveStatus.pending:
        return 'Pending Approval';
      case LeaveStatus.approved:
        return 'Approved';
      case LeaveStatus.rejected:
        return 'Rejected';
    }
  }
}

/// Represents a campus announcement or circular.
enum NoticeCategory { academic, exam, holiday, event, emergency }

class CampusNotice {
  final String id;
  final String title;
  final String summary;
  final String fullContent;
  final DateTime publishedDate;
  final NoticeCategory category;
  final bool isUrgent;
  final String publishedBy;

  const CampusNotice({
    required this.id,
    required this.title,
    required this.summary,
    required this.fullContent,
    required this.publishedDate,
    required this.category,
    this.isUrgent = false,
    required this.publishedBy,
  });

  factory CampusNotice.fromJson(Map<String, dynamic> json) {
    final rawCat =
        (json['category'] ?? 'academic').toString().trim().toLowerCase();
    final cat = switch (rawCat) {
      'exam' => NoticeCategory.exam,
      'holiday' => NoticeCategory.holiday,
      'event' => NoticeCategory.event,
      'emergency' => NoticeCategory.emergency,
      _ => NoticeCategory.academic,
    };
    return CampusNotice(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      summary: (json['summary'] ?? json['body'] ?? '').toString(),
      fullContent:
          (json['full_content'] ?? json['fullContent'] ?? json['body'] ?? '')
              .toString(),
      publishedDate: DateTime.tryParse(
              (json['published_date'] ?? json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      category: cat,
      isUrgent: json['is_urgent'] == true || json['isUrgent'] == true,
      publishedBy: (json['published_by'] ??
              json['publishedBy'] ??
              'School Administration')
          .toString(),
    );
  }

  Color get categoryColor {
    switch (category) {
      case NoticeCategory.academic:
        return const Color(0xFF38BDF8);
      case NoticeCategory.exam:
        return const Color(0xFFF43F5E);
      case NoticeCategory.holiday:
        return const Color(0xFF34D399);
      case NoticeCategory.event:
        return const Color(0xFFF59E0B);
      case NoticeCategory.emergency:
        return const Color(0xFFEF4444);
    }
  }
}

/// Represents a faculty mentor or subject professor.
class FacultyMentor {
  final String id;
  final String name;
  final String designation;
  final String department;
  final String email;
  final String phone;
  final String officeRoom;
  final String availableHours;
  final String? avatarUrl;

  const FacultyMentor({
    required this.id,
    required this.name,
    required this.designation,
    required this.department,
    required this.email,
    required this.phone,
    required this.officeRoom,
    required this.availableHours,
    this.avatarUrl,
  });

  factory FacultyMentor.fromJson(Map<String, dynamic> json) {
    return FacultyMentor(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      designation: (json['designation'] ?? json['role'] ?? 'Faculty Mentor').toString(),
      department: (json['department'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      officeRoom: (json['office_room'] ?? json['officeRoom'] ?? '').toString(),
      availableHours: (json['available_hours'] ?? json['availableHours'] ?? '').toString(),
      avatarUrl: json['avatar_url']?.toString(),
    );
  }
}

/// Represents the destination of the bus transit (Morning to school or evening to home)
enum TransitDestinationType {
  school,
  home,
}

/// Represents the stages of a student's bus transit
enum TransitStage {
  boarded,
  inTransit,
  approachingCampus,
  droppedAtCampus,
  reachedSchool,
  reachedHome,
}

/// Represents an individual stop along the bus route
class StudentTransitStop {
  final String stopId;
  final String name;
  final String scheduledTime;
  final bool isCompleted;
  final bool isNext;
  final double progressFraction;
  final double? lat;
  final double? lng;

  const StudentTransitStop({
    required this.stopId,
    required this.name,
    required this.scheduledTime,
    this.isCompleted = false,
    this.isNext = false,
    required this.progressFraction,
    this.lat,
    this.lng,
  });

  StudentTransitStop copyWith({
    bool? isCompleted,
    bool? isNext,
    double? lat,
    double? lng,
  }) {
    return StudentTransitStop(
      stopId: stopId,
      name: name,
      scheduledTime: scheduledTime,
      isCompleted: isCompleted ?? this.isCompleted,
      isNext: isNext ?? this.isNext,
      progressFraction: progressFraction,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
    );
  }
}

double _asDouble(dynamic v, double fallback) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  final s = v.toString().trim();
  if (s.isEmpty) return fallback;
  return double.tryParse(s) ?? fallback;
}

int _asInt(dynamic v, int fallback) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  final s = v.toString().trim();
  if (s.isEmpty) return fallback;
  return int.tryParse(s) ?? fallback;
}

double? _nullableDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final s = v.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return double.tryParse(s);
}

int? _nullableInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  final s = v.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return int.tryParse(s);
}

List<T>? _nullableList<T>(dynamic v, T Function(dynamic) factory) {
  if (v == null) return null;
  if (v is! List) return null;
  return v.map(factory).toList(growable: false);
}

/// One per-km split in a bus trip (Apple-Fitness-style).
class TripSplit {
  final int km;
  final double timeSec;
  final double avgSpeedKph;

  const TripSplit({
    required this.km,
    this.timeSec = 0.0,
    this.avgSpeedKph = 0.0,
  });

  factory TripSplit.fromJson(dynamic raw) {
    if (raw is Map) {
      final km = _asInt(raw['km'] ?? raw['split_km'] ?? raw['index'], 0);
      return TripSplit(
        km: km,
        timeSec: _asDouble(raw['time_sec'] ?? raw['time'] ?? raw['duration_sec'], 0.0),
        avgSpeedKph: _asDouble(raw['avg_speed_kph'] ?? raw['avg_speed'] ?? raw['speed_kph'], 0.0),
      );
    }
    return const TripSplit(km: 0);
  }

  Map<String, dynamic> toJson() => {
        'km': km,
        'time_sec': timeSec,
        'avg_speed_kph': avgSpeedKph,
      };
}

/// One event in the trip timeline.
class TripTimelineEvent {
  final String label;
  final DateTime? at;

  const TripTimelineEvent({required this.label, this.at});

  factory TripTimelineEvent.fromJson(dynamic raw) {
    if (raw is Map) {
      return TripTimelineEvent(
        label: (raw['label'] ?? raw['event'] ?? raw['title'] ?? '').toString(),
        at: StudentBusTransit.parseServerDateTime(raw['at'] ?? raw['time'] ?? raw['timestamp']),
      );
    }
    if (raw is String) {
      return TripTimelineEvent(label: raw);
    }
    return const TripTimelineEvent(label: '');
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'at': at?.toIso8601String(),
      };
}

/// Represents real-time bus transit tracking when RFID is scanned on the bus
class StudentBusTransit {
  final String childId;
  final bool isOnBus;
  final String busNumber;
  final String vehiclePlate;
  final String routeName;
  final String driverName;
  final String driverPhone;
  final String driverRating;
  final String driverExperience;
  final String rfidCardNumber;
  final DateTime boardedAt;
  final String pickupLocation;
  final String destinationCampus;
  final int estimatedMinutes;
  final double remainingKm;
  final double currentSpeed;
  final double progressFraction; // 0.0 to 1.0 along route polyline
  final List<StudentTransitStop> stops;
  final TransitStage stage;
  final TransitDestinationType destinationType;
  final double currentLat;
  final double currentLng;
  final double destLat;
  final double destLng;
  final double? pickupLat;
  final double? pickupLng;
  final String? tripId;
  final List<List<double>> serverRoutePoints;
  final DateTime? reachedAt;
  final DateTime? deboardedAt;
  final bool isServerStream;
  final bool isMoving;
  final List<Map<String, dynamic>> recentEvents;
  final int? lastSeq;
  final String? runId;
  final double? heading;
  final bool busOnline;
  final DateTime? busLastSeenAt;
  final DateTime? lastFixReceivedAt;
  final int updateIntervalMs;
  final bool hasExplicitBoardedAt;

  // Additive trip-stats (Apple-Fitness-style). Null when the server omits them
  // (old payloads / older app versions). All nullable.
  final double? tripTimeSec;
  final double? elapsedSec;
  final double? distanceKm;
  final double? avgSpeedKph;
  final double? maxSpeedKph;
  final double? haltedTimeSec;
  final int? stopsCount;
  final List<TripSplit>? splits;
  final List<TripTimelineEvent>? tripTimeline;

  // Additive share-link fields from the server (null on old payloads).
  final String? shareToken;
  final String? sharePath;
  const StudentBusTransit({
    required this.childId,
    this.isOnBus = false,
    required this.busNumber,
    required this.vehiclePlate,
    required this.routeName,
    required this.driverName,
    required this.driverPhone,
    this.driverRating = '4.9',
    this.driverExperience = '8 Yrs Exp',
    required this.rfidCardNumber,
    required this.boardedAt,
    required this.pickupLocation,
    required this.destinationCampus,
    required this.estimatedMinutes,
    required this.remainingKm,
    required this.currentSpeed,
    required this.progressFraction,
    required this.stops,
    required this.stage,
    this.destinationType = TransitDestinationType.school,
    this.currentLat = 12.8912,
    this.currentLng = 77.6495,
    this.destLat = 12.8452,
    this.destLng = 77.6602,
    this.pickupLat,
    this.pickupLng,
    this.tripId,
    this.serverRoutePoints = const [],
    this.reachedAt,
    this.deboardedAt,
    this.isServerStream = false,
    this.isMoving = false,
    this.recentEvents = const [],
    this.lastSeq,
    this.runId,
    this.heading,
    this.busOnline = true,
    this.busLastSeenAt,
    this.lastFixReceivedAt,
    this.updateIntervalMs = 2000,
    this.hasExplicitBoardedAt = true,
    this.tripTimeSec,
    this.elapsedSec,
    this.distanceKm,
    this.avgSpeedKph,
    this.maxSpeedKph,
    this.haltedTimeSec,
    this.stopsCount,
    this.splits,
    this.tripTimeline,
    this.shareToken,
    this.sharePath,
  });

  /// Parses naive UTC ISO strings as UTC or timezone-aware strings to local time.
  static DateTime? parseServerDateTime(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return null;
    final hasOffset = s.endsWith('Z') ||
        s.endsWith('z') ||
        RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(s);
    final normalized = hasOffset ? s : '${s.replaceFirst(' ', 'T')}Z';
    return DateTime.tryParse(normalized)?.toLocal() ??
        DateTime.tryParse(s)?.toLocal();
  }

  factory StudentBusTransit.fromJson(
      String childId, Map<String, dynamic> json) {
    double dbl(dynamic v, double fallback) =>
        v is num ? v.toDouble() : (double.tryParse('$v') ?? fallback);
    double? optDbl(dynamic v) =>
        v is num ? v.toDouble() : (v == null ? null : double.tryParse('$v'));
    int integer(dynamic v, int fallback) =>
        v is num ? v.toInt() : (int.tryParse('$v') ?? fallback);

    final busMap = json['bus'] is Map
        ? Map<String, dynamic>.from(json['bus'] as Map)
        : const <String, dynamic>{};
    final activeTripRaw = json['active_trip'];
    final tripMap = activeTripRaw is Map
        ? Map<String, dynamic>.from(activeTripRaw)
        : const <String, dynamic>{};
    final locMap = json['current_location'] is Map
        ? Map<String, dynamic>.from(json['current_location'] as Map)
        : (json['location'] is Map
            ? Map<String, dynamic>.from(json['location'] as Map)
            : const <String, dynamic>{});
    final pickupLocMap = json['pickup_location'] is Map
        ? Map<String, dynamic>.from(json['pickup_location'] as Map)
        : (tripMap['pickup_location'] is Map
            ? Map<String, dynamic>.from(tripMap['pickup_location'] as Map)
            : const <String, dynamic>{});
    final destLocMap = json['destination_location'] is Map
        ? Map<String, dynamic>.from(json['destination_location'] as Map)
        : const <String, dynamic>{};
    final recentEventsRaw = json['recent_events'] is List
        ? (json['recent_events'] as List)
        : const [];
    final recentEvents = recentEventsRaw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final rawStops = json['stops'] is List
        ? (json['stops'] as List)
        : (tripMap['stops'] is List ? (tripMap['stops'] as List) : const []);
    final stops = rawStops
        .whereType<Map>()
        .map((s) => StudentTransitStop(
              stopId: (s['stop_id'] ?? s['id'] ?? '').toString(),
              name: (s['name'] ?? s['stop_name'] ?? s['title'] ?? '').toString(),
              scheduledTime:
                  (s['scheduled_time'] ?? s['eta'] ?? s['arrival_time'] ?? '')
                      .toString(),
              isCompleted:
                  s['is_completed'] == true || s['completed'] == true,
              isNext: s['is_next'] == true ||
                  s['current'] == true ||
                  s['is_current'] == true,
              progressFraction: dbl(s['progress_fraction'], 0.0),
              lat: optDbl(s['lat'] ?? s['latitude']),
              lng: optDbl(s['lng'] ?? s['lon'] ?? s['longitude']),
            ))
        .toList();

    final rawRoutePoints = json['route_points'] ??
        json['polyline'] ??
        json['track'] ??
        tripMap['route_points'] ??
        tripMap['polyline'] ??
        tripMap['track'];
    final parsedRoutePoints = <List<double>>[];
    if (rawRoutePoints is List) {
      for (final point in rawRoutePoints) {
        double? pLat;
        double? pLng;
        if (point is List && point.length >= 2) {
          pLat = optDbl(point[0]);
          pLng = optDbl(point[1]);
        } else if (point is Map) {
          pLat = optDbl(point['lat'] ?? point['latitude']);
          pLng = optDbl(point['lng'] ?? point['lon'] ?? point['longitude']);
        }
        if (pLat != null &&
            pLng != null &&
            (pLat.abs() > 0.0001 || pLng.abs() > 0.0001)) {
          parsedRoutePoints.add([pLat, pLng]);
        }
      }
    }

    final rawDirection = (json['direction'] ??
            json['trip_direction'] ??
            tripMap['direction'] ??
            '')
        .toString()
        .toUpperCase();
    final rawDestType =
        (json['destination_type'] ?? tripMap['destination_type'] ?? '')
            .toString()
            .toLowerCase();
    final destType =
        (rawDestType == 'home' || (rawDestType.isEmpty && rawDirection == 'OUT'))
            ? TransitDestinationType.home
            : TransitDestinationType.school;

    final rawStage = (json['stage'] ??
            json['status'] ??
            json['tap_status'] ??
            tripMap['status'] ??
            'in_transit')
        .toString()
        .toLowerCase();
    final stage = switch (rawStage) {
      'boarded' => TransitStage.boarded,
      'approaching_campus' || 'approaching' => TransitStage.approachingCampus,
      'dropped_at_campus' || 'dropped' => TransitStage.droppedAtCampus,
      'alighted' => destType == TransitDestinationType.home
          ? TransitStage.reachedHome
          : TransitStage.droppedAtCampus,
      'reached_school' => TransitStage.reachedSchool,
      'reached_home' => TransitStage.reachedHome,
      _ => TransitStage.inTransit,
    };

    final deboardedAt = parseServerDateTime(
        json['deboarded_at'] ?? tripMap['deboarded_at']);
    final hasActiveTrip = json['is_on_bus'] is bool
        ? json['is_on_bus'] as bool
        : (activeTripRaw == false ||
                rawStage == 'idle' ||
                rawStage == 'none' ||
                rawStage == 'not_on_bus' ||
                deboardedAt != null)
            ? false
            : (activeTripRaw == true ||
                (tripMap.isNotEmpty &&
                    tripMap['active'] != false &&
                    tripMap['is_active'] != false) ||
                rawStage == 'boarded' ||
                rawStage == 'in_transit' ||
                rawStage == 'approaching_campus' ||
                rawStage == 'approaching' ||
                rawStage == 'reached_school' ||
                rawStage == 'reached_home' ||
                rawStage == 'dropped_at_campus' ||
                rawStage == 'dropped' ||
                rawStage == 'alighted');

    final parsedCurrentLat = dbl(
      json['current_lat'] ??
          locMap['lat'] ??
          locMap['latitude'] ??
          tripMap['current_lat'] ??
          json['lat'] ??
          json['latitude'],
      0.0,
    );
    final parsedCurrentLng = dbl(
      json['current_lng'] ??
          locMap['lng'] ??
          locMap['lon'] ??
          locMap['longitude'] ??
          tripMap['current_lng'] ??
          json['lng'] ??
          json['lon'] ??
          json['longitude'],
      0.0,
    );

    final stopCoords = stops
        .where((s) =>
            s.lat != null &&
            s.lng != null &&
            (s.lat!.abs() > 0.0001 || s.lng!.abs() > 0.0001))
        .toList();

    final parsedPickupLat = optDbl(
          json['pickup_lat'] ??
              pickupLocMap['lat'] ??
              pickupLocMap['latitude'] ??
              json['origin_lat'] ??
              tripMap['pickup_lat'],
        ) ??
        (stopCoords.isNotEmpty ? stopCoords.first.lat : null) ??
        (parsedRoutePoints.isNotEmpty ? parsedRoutePoints.first[0] : null);
    final parsedPickupLng = optDbl(
          json['pickup_lng'] ??
              pickupLocMap['lng'] ??
              pickupLocMap['lon'] ??
              pickupLocMap['longitude'] ??
              json['origin_lng'] ??
              tripMap['pickup_lng'],
        ) ??
        (stopCoords.isNotEmpty ? stopCoords.first.lng : null) ??
        (parsedRoutePoints.isNotEmpty ? parsedRoutePoints.first[1] : null);

    var parsedDestLat = dbl(
      json['dest_lat'] ??
          destLocMap['lat'] ??
          destLocMap['latitude'] ??
          tripMap['dest_lat'],
      stopCoords.isNotEmpty
          ? stopCoords.last.lat!
          : (parsedRoutePoints.length >= 2 ? parsedRoutePoints.last[0] : 0.0),
    );
    var parsedDestLng = dbl(
      json['dest_lng'] ??
          destLocMap['lng'] ??
          destLocMap['lon'] ??
          destLocMap['longitude'] ??
          tripMap['dest_lng'],
      stopCoords.isNotEmpty
          ? stopCoords.last.lng!
          : (parsedRoutePoints.length >= 2 ? parsedRoutePoints.last[1] : 0.0),
    );

    // Fallback destination when server doesn't provide one (G4: no route/stops coords).
    // Test/default coords (Nandyal): home = Vadhan IT present location, campus = Sri Chaitanya School CBSE.
    const campusLat = 15.4812341; // Sri Chaitanya School CBSE, Nandyal (Railway Station Rd)
    const campusLng = 78.4746565;
    const homeLat = 15.46513145; // Vadhan IT / present home-side location
    const homeLng = 78.45345472;
    final hasDest = parsedDestLat.abs() > 0.0001 || parsedDestLng.abs() > 0.0001;
    if (!hasDest) {
      if (destType == TransitDestinationType.school) {
        // Boarding from home side -> going to campus.
        parsedDestLat = campusLat;
        parsedDestLng = campusLng;
      } else {
        // Boarding from campus -> going home.
        parsedDestLat = homeLat;
        parsedDestLng = homeLng;
      }
    }

    final resolvedCurrentLat = parsedCurrentLat != 0.0
        ? parsedCurrentLat
        : (parsedRoutePoints.isNotEmpty
            ? parsedRoutePoints.last[0]
            : (parsedPickupLat ?? 0.0));
    final resolvedCurrentLng = parsedCurrentLng != 0.0
        ? parsedCurrentLng
        : (parsedRoutePoints.isNotEmpty
            ? parsedRoutePoints.last[1]
            : (parsedPickupLng ?? 0.0));

    final pickupName = pickupLocMap.isNotEmpty
        ? (pickupLocMap['name'] ??
                pickupLocMap['label'] ??
                pickupLocMap['stop_name'] ??
                '')
            .toString()
        : (json['pickup_location'] ??
                json['pickup_stop'] ??
                tripMap['pickup_location'] ??
                '')
            .toString();

    final rawBoardedAt =
        json['boarded_at'] ?? json['detected_at_utc'] ?? tripMap['boarded_at'];
    final parsedBoardedAt = parseServerDateTime(rawBoardedAt);
    final rawSeq = json['seq'] ?? locMap['seq'];
    final parsedSeq = rawSeq is num
        ? rawSeq.toInt()
        : (rawSeq == null ? null : int.tryParse('$rawSeq'));
    final rawRunId = (json['run_id'] ?? locMap['run_id'])?.toString().trim();
    final parsedRunId =
        (rawRunId != null && rawRunId.isNotEmpty) ? rawRunId : null;
    final parsedHeading = optDbl(json['heading'] ?? locMap['heading']);
    final parsedBusLastSeenAt = parseServerDateTime(
      json['bus_last_seen_at'] ?? json['last_seen_at'],
    );
    final parsedFixAt = parseServerDateTime(
      json['server_received_at'] ??
          json['recorded_at_utc'] ??
          locMap['recorded_at'] ??
          json['bus_last_seen_at'],
    );
    final parsedBusOnline = json['bus_online'] is bool
        ? json['bus_online'] as bool
        : (json['online'] is bool ? json['online'] as bool : true);

    return StudentBusTransit(
      childId: (json['child_id'] ?? json['student_id'] ?? childId).toString(),
      isOnBus: hasActiveTrip,
      busNumber: (json['bus_number'] ??
              busMap['bus_number'] ??
              busMap['number'] ??
              busMap['name'] ??
              '')
          .toString(),
      vehiclePlate: (json['vehicle_plate'] ??
              busMap['vehicle_plate'] ??
              busMap['plate_number'] ??
              busMap['registration_number'] ??
              '')
          .toString(),
      routeName: (json['route_name'] ??
              tripMap['route_name'] ??
              busMap['route_name'] ??
              '')
          .toString(),
      driverName:
          (json['driver_name'] ?? busMap['driver_name'] ?? '').toString(),
      driverPhone:
          (json['driver_phone'] ?? busMap['driver_phone'] ?? '').toString(),
      driverRating:
          (json['driver_rating'] ?? busMap['driver_rating'] ?? '4.9')
              .toString(),
      driverExperience: (json['driver_experience'] ??
              busMap['driver_experience'] ??
              '8 Yrs Exp')
          .toString(),
      rfidCardNumber: (json['rfid_card_number'] ??
              json['card_uid'] ??
              busMap['rfid_card_number'] ??
              tripMap['rfid_card_number'] ??
              tripMap['card_uid'] ??
              '')
          .toString(),
      boardedAt: parsedBoardedAt ?? DateTime.now(),
      hasExplicitBoardedAt: parsedBoardedAt != null,
      pickupLocation: pickupName,
      destinationCampus:
          (json['destination_campus'] ?? tripMap['destination_campus'] ?? '')
              .toString(),
      estimatedMinutes: integer(
        json['estimated_minutes'] ??
            json['eta_minutes'] ??
            tripMap['eta_minutes'],
        0,
      ),
      remainingKm: dbl(json['remaining_km'] ?? tripMap['remaining_km'], 0.0),
      currentSpeed: dbl(
        json['current_speed'] ??
            json['speed_kph'] ??
            json['speed'] ??
            locMap['speed_kph'] ??
            locMap['speed'] ??
            busMap['speed_kph'] ??
            busMap['speed'],
        0.0,
      ),
      tripTimeSec: _nullableDouble(json['trip_time_sec'] ?? json['trip_time'] ?? tripMap['trip_time_sec']),
      elapsedSec: _nullableDouble(json['elapsed_sec'] ?? json['elapsed'] ?? tripMap['elapsed_sec']),
      distanceKm: _nullableDouble(json['distance_km'] ?? json['distance'] ?? tripMap['distance_km']),
      avgSpeedKph: _nullableDouble(json['avg_speed_kph'] ?? json['avg_speed'] ?? tripMap['avg_speed_kph']),
      maxSpeedKph: _nullableDouble(json['max_speed_kph'] ?? json['max_speed'] ?? tripMap['max_speed_kph']),
      haltedTimeSec: _nullableDouble(json['halted_time_sec'] ?? json['halted_time'] ?? tripMap['halted_time_sec']),
      stopsCount: _nullableInt(json['stops_count'] ?? json['stops'] ?? tripMap['stops_count']),
      splits: _nullableList(json['splits'] ?? tripMap['splits'], TripSplit.fromJson),
      tripTimeline: _nullableList(json['trip_timeline'] ?? json['timeline'] ?? tripMap['trip_timeline'], TripTimelineEvent.fromJson),
      shareToken: (json['share_token'] ?? tripMap['share_token'])?.toString(),
      sharePath: (json['share_path'] ?? tripMap['share_path'])?.toString(),
      progressFraction:
          dbl(json['progress_fraction'] ?? tripMap['progress_fraction'], 0.0),
      stops: stops,
      stage: stage,
      destinationType: destType,
      currentLat: resolvedCurrentLat,
      currentLng: resolvedCurrentLng,
      destLat: parsedDestLat,
      destLng: parsedDestLng,
      pickupLat: parsedPickupLat,
      pickupLng: parsedPickupLng,
      tripId: (json['trip_id'] ?? tripMap['trip_id'] ?? tripMap['id'])?.toString(),
      serverRoutePoints: parsedRoutePoints,
      reachedAt: parseServerDateTime(
        json['reached_at'] ?? tripMap['reached_at'],
      ),
      deboardedAt: deboardedAt,
      isServerStream: true,
      isMoving: json['is_moving'] is bool
          ? json['is_moving'] as bool
          : dbl(
                json['current_speed'] ??
                    json['speed_kph'] ??
                    json['speed'] ??
                    locMap['speed_kph'] ??
                    locMap['speed'] ??
                    busMap['speed_kph'] ??
                    busMap['speed'],
                0.0,
              ) >=
              2.0,
      recentEvents: recentEvents,
      lastSeq: parsedSeq,
      runId: parsedRunId,
      heading: parsedHeading,
      busOnline: parsedBusOnline,
      busLastSeenAt: parsedBusLastSeenAt,
      lastFixReceivedAt: parsedFixAt,
    );
  }

  /// Formats Google Maps-style freshness label:
  /// - <= 10 s: "Live"
  /// - 11..60 s: "Updated Xs ago"
  /// - > 60 s: "Last seen <time>" (muted)
  static ({String label, bool isMuted}) formatFreshnessLabel({
    required DateTime? lastFixAt,
    required DateTime now,
    bool busOnline = true,
    DateTime? lastSeenAt,
  }) {
    final ref = lastFixAt ?? lastSeenAt;
    if (ref == null) {
      return (
        label: busOnline ? 'Live' : 'Last seen —',
        isMuted: !busOnline,
      );
    }
    final diffSec = now.difference(ref).inSeconds;
    final ageSec = diffSec < 0 ? 0 : diffSec;
    if (ageSec <= 10) {
      return (label: 'Live', isMuted: false);
    }
    if (ageSec <= 60) {
      return (label: 'Updated ${ageSec}s ago', isMuted: !busOnline);
    }
    final local = ref.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return (label: 'Last seen $hour12:$min $suffix', isMuted: true);
  }

  bool get isReached =>
      progressFraction >= 0.98 ||
      stage == TransitStage.reachedSchool ||
      stage == TransitStage.reachedHome ||
      stage == TransitStage.droppedAtCampus;

  bool get isConfirmedArrival =>
      reachedAt != null ||
      deboardedAt != null ||
      stage == TransitStage.droppedAtCampus ||
      stage == TransitStage.reachedSchool ||
      stage == TransitStage.reachedHome;

  String get destinationTitle =>
      destinationType == TransitDestinationType.school
          ? 'School Campus'
          : 'Home';

  String get reachedCelebrationTitle =>
      destinationType == TransitDestinationType.school
          ? 'REACHED SCHOOL'
          : 'REACHED HOME';

  bool get hasValidGps {
    final pos = liveBusPosition;
    return pos.$1.abs() > 0.0001 || pos.$2.abs() > 0.0001;
  }

  List<List<double>> get routePoints {
    if (!isServerStream) {
      if (destinationType == TransitDestinationType.school) {
        return const [
          [12.9121, 77.6446],
          [12.9080, 77.6480],
          [12.9176, 77.6238],
          [12.8750, 77.6410],
          [12.8550, 77.6530],
          [12.8452, 77.6602],
        ];
      } else {
        return const [
          [12.8452, 77.6602],
          [12.8550, 77.6530],
          [12.8750, 77.6410],
          [12.9176, 77.6238],
          [12.9080, 77.6480],
          [12.9121, 77.6446],
        ];
      }
    }

    if (serverRoutePoints.isNotEmpty) {
      return serverRoutePoints;
    }

    final stopPts = stops
        .where((s) =>
            s.lat != null &&
            s.lng != null &&
            (s.lat!.abs() > 0.0001 || s.lng!.abs() > 0.0001))
        .map((s) => [s.lat!, s.lng!])
        .toList();
    if (stopPts.length >= 2) {
      return stopPts;
    }

    final points = <List<double>>[];
    void addUnique(double? lat, double? lng) {
      if (lat == null || lng == null) return;
      if (lat.abs() <= 0.0001 && lng.abs() <= 0.0001) return;
      if (points.isNotEmpty &&
          (points.last[0] - lat).abs() < 0.00001 &&
          (points.last[1] - lng).abs() < 0.00001) {
        return;
      }
      points.add([lat, lng]);
    }

    addUnique(pickupLat, pickupLng);
    addUnique(currentLat, currentLng);
    addUnique(destLat, destLng);
    return points;
  }

  (double, double) get liveBusPosition {
    if (isServerStream) {
      if (currentLat.abs() > 0.0001 || currentLng.abs() > 0.0001) {
        return (currentLat, currentLng);
      }
      if (pickupLat != null &&
          pickupLng != null &&
          (pickupLat!.abs() > 0.0001 || pickupLng!.abs() > 0.0001)) {
        return (pickupLat!, pickupLng!);
      }
      if (serverRoutePoints.isNotEmpty) {
        return (serverRoutePoints.last[0], serverRoutePoints.last[1]);
      }
      if (destLat.abs() > 0.0001 || destLng.abs() > 0.0001) {
        return (destLat, destLng);
      }
      return (0.0, 0.0);
    }
    final points = routePoints;
    if (points.isEmpty) return (currentLat, currentLng);
    if (progressFraction <= 0.0) return (points.first[0], points.first[1]);
    if (progressFraction >= 1.0) return (points.last[0], points.last[1]);

    final totalSegments = points.length - 1;
    final scaled = (progressFraction * totalSegments).clamp(0.0, totalSegments.toDouble());
    final index = scaled.floor().clamp(0, totalSegments - 1);
    final frac = scaled - index;

    final p1 = points[index];
    final p2 = points[index + 1];

    final lat = p1[0] + (p2[0] - p1[0]) * frac;
    final lng = p1[1] + (p2[1] - p1[1]) * frac;
    return (lat, lng);
  }

  bool get isVehicleMoving => !isReached && (isMoving || currentSpeed >= 2.0);

  StudentBusTransit copyWith({
    bool? isOnBus,
    int? estimatedMinutes,
    double? remainingKm,
    double? currentSpeed,
    double? progressFraction,
    TransitStage? stage,
    TransitDestinationType? destinationType,
    double? currentLat,
    double? currentLng,
    double? destLat,
    double? destLng,
    double? pickupLat,
    double? pickupLng,
    String? tripId,
    List<List<double>>? serverRoutePoints,
    DateTime? reachedAt,
    DateTime? deboardedAt,
    List<StudentTransitStop>? stops,
    DateTime? boardedAt,
    String? destinationCampus,
    String? pickupLocation,
    String? routeName,
    String? rfidCardNumber,
    bool? isServerStream,
    bool? isMoving,
    List<Map<String, dynamic>>? recentEvents,
    int? lastSeq,
    String? runId,
    double? heading,
    bool? busOnline,
    DateTime? busLastSeenAt,
    DateTime? lastFixReceivedAt,
    int? updateIntervalMs,
    bool? hasExplicitBoardedAt,
    double? tripTimeSec,
    double? elapsedSec,
    double? distanceKm,
    double? avgSpeedKph,
    double? maxSpeedKph,
    double? haltedTimeSec,
    int? stopsCount,
    List<TripSplit>? splits,
    List<TripTimelineEvent>? tripTimeline,
    String? shareToken,
    String? sharePath,
  }) {
    return StudentBusTransit(
      childId: childId,
      isOnBus: isOnBus ?? this.isOnBus,
      busNumber: busNumber,
      vehiclePlate: vehiclePlate,
      routeName: routeName ?? this.routeName,
      driverName: driverName,
      driverPhone: driverPhone,
      driverRating: driverRating,
      driverExperience: driverExperience,
      rfidCardNumber: rfidCardNumber ?? this.rfidCardNumber,
      boardedAt: boardedAt ?? this.boardedAt,
      pickupLocation: pickupLocation ?? this.pickupLocation,
      destinationCampus: destinationCampus ?? this.destinationCampus,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      remainingKm: remainingKm ?? this.remainingKm,
      currentSpeed: currentSpeed ?? this.currentSpeed,
      progressFraction: progressFraction ?? this.progressFraction,
      stops: stops ?? this.stops,
      stage: stage ?? this.stage,
      destinationType: destinationType ?? this.destinationType,
      currentLat: currentLat ?? this.currentLat,
      currentLng: currentLng ?? this.currentLng,
      destLat: destLat ?? this.destLat,
      destLng: destLng ?? this.destLng,
      pickupLat: pickupLat ?? this.pickupLat,
      pickupLng: pickupLng ?? this.pickupLng,
      tripId: tripId ?? this.tripId,
      serverRoutePoints: serverRoutePoints ?? this.serverRoutePoints,
      reachedAt: reachedAt ?? this.reachedAt,
      deboardedAt: deboardedAt ?? this.deboardedAt,
      isServerStream: isServerStream ?? this.isServerStream,
      isMoving: isMoving ?? this.isMoving,
      recentEvents: recentEvents ?? this.recentEvents,
      lastSeq: lastSeq ?? this.lastSeq,
      runId: runId ?? this.runId,
      heading: heading ?? this.heading,
      busOnline: busOnline ?? this.busOnline,
      busLastSeenAt: busLastSeenAt ?? this.busLastSeenAt,
      lastFixReceivedAt: lastFixReceivedAt ?? this.lastFixReceivedAt,
      updateIntervalMs: updateIntervalMs ?? this.updateIntervalMs,
      hasExplicitBoardedAt: hasExplicitBoardedAt ?? this.hasExplicitBoardedAt,
      tripTimeSec: tripTimeSec ?? this.tripTimeSec,
      elapsedSec: elapsedSec ?? this.elapsedSec,
      distanceKm: distanceKm ?? this.distanceKm,
      avgSpeedKph: avgSpeedKph ?? this.avgSpeedKph,
      maxSpeedKph: maxSpeedKph ?? this.maxSpeedKph,
      haltedTimeSec: haltedTimeSec ?? this.haltedTimeSec,
      stopsCount: stopsCount ?? this.stopsCount,
      splits: splits ?? this.splits,
      tripTimeline: tripTimeline ?? this.tripTimeline,
      shareToken: shareToken ?? this.shareToken,
      sharePath: sharePath ?? this.sharePath,
    );
  }

  String get stageLabel {
    if (isReached) {
      return destinationType == TransitDestinationType.school
          ? 'Reached School • Bus Stopped'
          : 'Reached Home • Bus Stopped';
    }
    switch (stage) {
      case TransitStage.boarded:
        return 'Student Boarded Bus';
      case TransitStage.inTransit:
        return 'In Transit to $destinationTitle';
      case TransitStage.approachingCampus:
        return 'Approaching $destinationTitle';
      case TransitStage.droppedAtCampus:
      case TransitStage.reachedSchool:
        return 'Reached School • Bus Stopped';
      case TransitStage.reachedHome:
        return 'Reached Home • Bus Stopped';
    }
  }

  /// Merges partial server telemetry frames (e.g. incremental GPS updates) with
  /// the last known trip metadata so route/bus/driver details are preserved and
  /// live GPS coordinates accumulate into a trailing route polyline.
  StudentBusTransit mergeWithPrevious(StudentBusTransit previous) {
    final isNewTrip = tripId != null &&
        tripId!.isNotEmpty &&
        previous.tripId != null &&
        previous.tripId!.isNotEmpty &&
        tripId != previous.tripId;
    if (isNewTrip) return this;

    final mergedCurrentLat = (currentLat.abs() > 0.0001)
        ? currentLat
        : previous.currentLat;
    final mergedCurrentLng = (currentLng.abs() > 0.0001)
        ? currentLng
        : previous.currentLng;

    final isNewBoardingOnSameTrip =
        previous.isConfirmedArrival && isOnBus && !isConfirmedArrival;
    final mergedRoute = serverRoutePoints.isNotEmpty
        ? List<List<double>>.from(serverRoutePoints)
        : (isNewBoardingOnSameTrip
            ? <List<double>>[]
            : List<List<double>>.from(previous.serverRoutePoints));
    if (serverRoutePoints.isEmpty &&
        (mergedCurrentLat.abs() > 0.0001 || mergedCurrentLng.abs() > 0.0001)) {
      final hasLast = mergedRoute.isNotEmpty;
      final moved = !hasLast ||
          (mergedRoute.last[0] - mergedCurrentLat).abs() > 0.00005 ||
          (mergedRoute.last[1] - mergedCurrentLng).abs() > 0.00005;
      if (moved) {
        if (!hasLast &&
            previous.pickupLat != null &&
            previous.pickupLng != null &&
            (previous.pickupLat!.abs() > 0.0001 ||
                previous.pickupLng!.abs() > 0.0001)) {
          mergedRoute.add([previous.pickupLat!, previous.pickupLng!]);
        }
        mergedRoute.add([mergedCurrentLat, mergedCurrentLng]);
        if (mergedRoute.length > 400) {
          mergedRoute.removeRange(0, mergedRoute.length - 400);
        }
      }
    }

    return StudentBusTransit(
      childId: childId,
      isOnBus: isOnBus,
      busNumber: busNumber.isNotEmpty ? busNumber : previous.busNumber,
      vehiclePlate:
          vehiclePlate.isNotEmpty ? vehiclePlate : previous.vehiclePlate,
      routeName: routeName.isNotEmpty ? routeName : previous.routeName,
      driverName: driverName.isNotEmpty ? driverName : previous.driverName,
      driverPhone: driverPhone.isNotEmpty ? driverPhone : previous.driverPhone,
      driverRating:
          driverRating.isNotEmpty ? driverRating : previous.driverRating,
      driverExperience: driverExperience.isNotEmpty
          ? driverExperience
          : previous.driverExperience,
      rfidCardNumber:
          rfidCardNumber.isNotEmpty ? rfidCardNumber : previous.rfidCardNumber,
      boardedAt: hasExplicitBoardedAt ? boardedAt : previous.boardedAt,
      hasExplicitBoardedAt:
          hasExplicitBoardedAt || previous.hasExplicitBoardedAt,
      pickupLocation:
          pickupLocation.isNotEmpty ? pickupLocation : previous.pickupLocation,
      destinationCampus: destinationCampus.isNotEmpty
          ? destinationCampus
          : previous.destinationCampus,
      estimatedMinutes:
          estimatedMinutes > 0 ? estimatedMinutes : previous.estimatedMinutes,
      remainingKm: remainingKm > 0 ? remainingKm : previous.remainingKm,
      currentSpeed: currentSpeed,
      progressFraction: progressFraction > 0
          ? progressFraction
          : previous.progressFraction,
      stops: stops.isNotEmpty ? stops : previous.stops,
      stage: stage,
      destinationType: destinationType,
      currentLat: mergedCurrentLat,
      currentLng: mergedCurrentLng,
      destLat: destLat.abs() > 0.0001 ? destLat : previous.destLat,
      destLng: destLng.abs() > 0.0001 ? destLng : previous.destLng,
      pickupLat: pickupLat ?? previous.pickupLat,
      pickupLng: pickupLng ?? previous.pickupLng,
      tripId: (tripId?.isNotEmpty == true) ? tripId : previous.tripId,
      serverRoutePoints: mergedRoute,
      reachedAt:
          isNewBoardingOnSameTrip ? null : (reachedAt ?? previous.reachedAt),
      deboardedAt: isNewBoardingOnSameTrip
          ? null
          : (deboardedAt ?? previous.deboardedAt),
      isServerStream: isServerStream,
      isMoving: isMoving,
      recentEvents: recentEvents.isNotEmpty ? recentEvents : previous.recentEvents,
      lastSeq: lastSeq ?? previous.lastSeq,
      runId: (runId?.isNotEmpty == true) ? runId : previous.runId,
      shareToken: shareToken ?? previous.shareToken,
      sharePath: sharePath ?? previous.sharePath,
      heading: heading ?? previous.heading,
      busOnline: busOnline,
      busLastSeenAt: busLastSeenAt ?? previous.busLastSeenAt,
      lastFixReceivedAt: lastFixReceivedAt ?? previous.lastFixReceivedAt,
      updateIntervalMs:
          updateIntervalMs > 0 ? updateIntervalMs : previous.updateIntervalMs,
    );
  }
}

/// Type of sender for campus notifications to parents
enum NotificationSenderType {
  faculty, // Professors, Mentors, Class Advisors, HODs
  authority, // Principal, Dean, Exam Cell, Transport, Accounts, Security
}

/// Urgency / priority level of the notification
enum NotificationPriority {
  urgent, // Red badge (defaulter risk, exam deadlines)
  important, // Amber badge (PTM, attendance warnings)
  info, // Blue / Teal badge (regular updates, marks, approvals)
}

/// Represents a notification message sent by faculty or college authorities
class ParentNotificationMessage {
  final String id;
  final String title;
  final String message;
  final String senderName;
  final String senderRole;
  final String? senderDepartment;
  final String? senderPhone;
  final String? senderEmail;
  final NotificationSenderType senderType;
  final String? childId;
  final String? childName;
  final DateTime timestamp;
  final NotificationPriority priority;
  final String? actionLabel;
  final String? actionRoute;
  bool isRead;
  bool isArchived;
  bool isStarred;

  ParentNotificationMessage({
    required this.id,
    required this.title,
    required this.message,
    required this.senderName,
    required this.senderRole,
    this.senderDepartment,
    this.senderPhone,
    this.senderEmail,
    required this.senderType,
    this.childId,
    this.childName,
    required this.timestamp,
    this.priority = NotificationPriority.info,
    this.actionLabel,
    this.actionRoute,
    this.isRead = false,
    this.isArchived = false,
    this.isStarred = false,
  });

  factory ParentNotificationMessage.fromJson(Map<String, dynamic> json) {
    final extra = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : const <String, dynamic>{};
    T? pick<T>(String k1, [String? k2]) =>
        (json[k1] ?? (k2 != null ? json[k2] : null) ?? extra[k1] ?? (k2 != null ? extra[k2] : null))
            as T?;

    final rawPriority =
        (pick('priority') ?? 'info').toString().trim().toLowerCase();
    final priority = switch (rawPriority) {
      'urgent' || 'high' || 'critical' => NotificationPriority.urgent,
      'important' || 'medium' || 'warning' => NotificationPriority.important,
      _ => NotificationPriority.info,
    };

    final rawSenderType =
        (pick('sender_type', 'senderType') ?? 'authority')
            .toString()
            .trim()
            .toLowerCase();
    final senderType = rawSenderType == 'faculty'
        ? NotificationSenderType.faculty
        : NotificationSenderType.authority;

    return ParentNotificationMessage(
      id: (json['id'] ?? json['notification_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      message: (json['message'] ?? json['body'] ?? '').toString(),
      senderName:
          (pick('sender_name', 'senderName') ?? 'School Administration')
              .toString(),
      senderRole:
          (pick('sender_role', 'senderRole') ?? 'Official Notice').toString(),
      senderDepartment: pick('sender_department', 'senderDepartment')?.toString(),
      senderPhone: pick('sender_phone', 'senderPhone')?.toString(),
      senderEmail: pick('sender_email', 'senderEmail')?.toString(),
      senderType: senderType,
      childId: pick('child_id', 'childId')?.toString(),
      childName: pick('child_name', 'childName')?.toString(),
      timestamp: DateTime.tryParse(
              (json['timestamp'] ?? json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      priority: priority,
      actionLabel: pick('action_label', 'actionLabel')?.toString(),
      actionRoute: pick('action_route', 'actionRoute')?.toString(),
      isRead: json['is_read'] == true || json['read'] == true,
      isArchived:
          json['is_archived'] == true || json['dismissed'] == true,
      isStarred: json['is_starred'] == true,
    );
  }

  ParentNotificationMessage copyWith({
    String? id,
    String? title,
    String? message,
    String? senderName,
    String? senderRole,
    String? senderDepartment,
    String? senderPhone,
    String? senderEmail,
    NotificationSenderType? senderType,
    String? childId,
    String? childName,
    DateTime? timestamp,
    NotificationPriority? priority,
    String? actionLabel,
    String? actionRoute,
    bool? isRead,
    bool? isArchived,
    bool? isStarred,
  }) {
    return ParentNotificationMessage(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      senderName: senderName ?? this.senderName,
      senderRole: senderRole ?? this.senderRole,
      senderDepartment: senderDepartment ?? this.senderDepartment,
      senderPhone: senderPhone ?? this.senderPhone,
      senderEmail: senderEmail ?? this.senderEmail,
      senderType: senderType ?? this.senderType,
      childId: childId ?? this.childId,
      childName: childName ?? this.childName,
      timestamp: timestamp ?? this.timestamp,
      priority: priority ?? this.priority,
      actionLabel: actionLabel ?? this.actionLabel,
      actionRoute: actionRoute ?? this.actionRoute,
      isRead: isRead ?? this.isRead,
      isArchived: isArchived ?? this.isArchived,
      isStarred: isStarred ?? this.isStarred,
    );
  }

  Color get priorityColor {
    switch (priority) {
      case NotificationPriority.urgent:
        return const Color(0xFFEF4444);
      case NotificationPriority.important:
        return const Color(0xFFF59E0B);
      case NotificationPriority.info:
        return const Color(0xFF2DD4BF);
    }
  }

  String get priorityLabel {
    switch (priority) {
      case NotificationPriority.urgent:
        return 'Urgent';
      case NotificationPriority.important:
        return 'Important';
      case NotificationPriority.info:
        return 'Notice';
    }
  }
}

/// Evaluation data for one subject's Term report card.
class SubjectReportData {
  final String name;
  final String code;
  final String grade;
  final int totalMarks;
  final int maxMarks;
  final String summaryDetails;
  final Color accentColor;
  final String componentLabel;
  final int componentScored;
  final int componentMax;
  final String examLabel;
  final int examScored;
  final int examMax;
  final int classAverage;
  final int classHighest;
  final List<({String topic, String score, String grade})> unitBreakdown;

  const SubjectReportData({
    required this.name,
    required this.code,
    required this.grade,
    required this.totalMarks,
    this.maxMarks = 100,
    required this.summaryDetails,
    required this.accentColor,
    required this.componentLabel,
    required this.componentScored,
    required this.componentMax,
    required this.examLabel,
    required this.examScored,
    required this.examMax,
    required this.classAverage,
    required this.classHighest,
    required this.unitBreakdown,
  });

  double get percentage => maxMarks > 0 ? (totalMarks / maxMarks) * 100 : 0.0;

  /// Below 35% uses red; 35% and above uses green.
  Color get markColor =>
      percentage < 35.0 ? const Color(0xFFEF4444) : const Color(0xFF10B981);

  factory SubjectReportData.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v, [int fallback = 0]) =>
        v is num ? v.toInt() : (int.tryParse('$v') ?? fallback);
    Color parseColor(dynamic v) {
      final raw = v?.toString().trim() ?? '';
      if (raw.startsWith('#') && raw.length == 7) {
        final parsed = int.tryParse(raw.substring(1), radix: 16);
        if (parsed != null) return Color(0xFF000000 | parsed);
      }
      return const Color(0xFF2DD4BF);
    }

    final rawUnits = json['unit_breakdown'] is List
        ? (json['unit_breakdown'] as List)
        : const [];
    final units = rawUnits
        .whereType<Map>()
        .map((u) => (
              topic: (u['topic'] ?? '').toString(),
              score: (u['score'] ?? '').toString(),
              grade: (u['grade'] ?? '').toString(),
            ))
        .toList();

    return SubjectReportData(
      name: (json['name'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      grade: (json['grade'] ?? 'A1').toString(),
      totalMarks: parseInt(json['total_marks']),
      maxMarks: parseInt(json['max_marks'], 100),
      summaryDetails: (json['summary_details'] ?? '').toString(),
      accentColor: parseColor(json['accent_color']),
      componentLabel: (json['component_label'] ?? 'Internal / Lab').toString(),
      componentScored: parseInt(json['component_scored']),
      componentMax: parseInt(json['component_max'], 20),
      examLabel: (json['exam_label'] ?? 'Theory / Exam').toString(),
      examScored: parseInt(json['exam_scored']),
      examMax: parseInt(json['exam_max'], 80),
      classAverage: parseInt(json['class_average']),
      classHighest: parseInt(json['class_highest'], 100),
      unitBreakdown: units,
    );
  }
}

/// Term-level report card summary fetched from `/api/v1/parent/students/{id}/report-cards`.
class ParentReportCard {
  final String termLabel;
  final double overallPercentage;
  final String overallGrade;
  final String classRank;
  final double attendancePercentage;
  final String nextExamDate;
  final List<SubjectReportData> subjects;

  const ParentReportCard({
    required this.termLabel,
    required this.overallPercentage,
    required this.overallGrade,
    required this.classRank,
    required this.attendancePercentage,
    required this.nextExamDate,
    required this.subjects,
  });

  factory ParentReportCard.fromJson(Map<String, dynamic> json) {
    double parseDouble(dynamic v, [double fallback = 0.0]) =>
        v is num ? v.toDouble() : (double.tryParse('$v') ?? fallback);
    final rawSubjects =
        json['subjects'] is List ? (json['subjects'] as List) : const [];
    final parsedSubjects = rawSubjects
        .whereType<Map>()
        .map((s) => SubjectReportData.fromJson(Map<String, dynamic>.from(s)))
        .where((s) => s.name.isNotEmpty)
        .toList();

    return ParentReportCard(
      termLabel: (json['term_label'] ?? 'Term 1 Assessment').toString(),
      overallPercentage: parseDouble(json['overall_percentage']),
      overallGrade: (json['overall_grade'] ?? 'A1').toString(),
      classRank: (json['class_rank'] ?? '—').toString(),
      attendancePercentage: parseDouble(json['attendance_percentage']),
      nextExamDate: (json['next_exam_date'] ?? 'TBA').toString(),
      subjects: parsedSubjects,
    );
  }
}


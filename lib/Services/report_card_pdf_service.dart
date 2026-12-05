import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../Presentation/Features/Parent/Models/parent_models.dart';

/// Generates, saves, and opens/shares official PDF report cards for either
/// an individual subject or the full overall term assessment.
class ReportCardPdfService {
  ReportCardPdfService._();

  static Future<String> downloadOverallReportCard({
    required ChildProfile child,
    required List<SubjectReportData> subjects,
    required double overallPercentage,
    required String overallGrade,
    required String classRank,
    required double attendancePercentage,
    String? parentName,
  }) async {
    final pdf = pw.Document();
    final logo = await _loadLogo();
    final generatedOn = DateFormat('dd MMM yyyy').format(DateTime.now());
    final int obtainedTotal = subjects.fold(0, (a, b) => a + b.totalMarks);
    final int maxTotal = subjects.fold(0, (a, b) => a + b.maxMarks);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          _buildPdfHeader(
            logo: logo,
            subtitle: 'Official Overall Term-1 Report Card | ${child.academicYear}',
            badgeText: 'GRADE $overallGrade',
          ),
          pw.SizedBox(height: 14),
          _buildStudentMetaBox(
            child: child,
            parentName: parentName,
            generatedOn: generatedOn,
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: pw.BoxDecoration(
              color: PdfColors.teal50,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColors.teal200),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _metricCell('Total Marks', '$obtainedTotal / $maxTotal'),
                _metricCell('Percentage', '${overallPercentage.toStringAsFixed(1)}%'),
                _metricCell('Overall Grade', overallGrade),
                _metricCell('Class Rank', classRank),
                _metricCell('Attendance', '${attendancePercentage.toStringAsFixed(1)}%'),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Subject-Wise Marks Evaluation',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey800,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: const [
              'Subject',
              'Code',
              'Internal / Lab',
              'Theory / Exam',
              'Total',
              'Grade',
            ],
            data: subjects
                .map((s) => [
                      s.name,
                      s.code,
                      '${s.componentScored}/${s.componentMax}',
                      '${s.examScored}/${s.examMax}',
                      '${s.totalMarks}/${s.maxMarks}',
                      s.grade,
                    ])
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 10,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
            cellAlignments: const {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.center,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
              4: pw.Alignment.center,
              5: pw.Alignment.center,
            },
          ),
          pw.SizedBox(height: 20),
          _buildPdfFooter(),
        ],
      ),
    );

    final bytes = await pdf.save();
    final safeName = _sanitizeFileName(child.name);
    final fileName = 'IntelliAttend_Overall_ReportCard_$safeName.pdf';
    final path = await _saveBytes(fileName, bytes);
    await _openOrShare(path, bytes, fileName);
    return path;
  }

  static Future<String> downloadSubjectReportCard({
    required ChildProfile child,
    required SubjectReportData report,
    SubjectAttendance? attendance,
    String? parentName,
  }) async {
    final pdf = pw.Document();
    final logo = await _loadLogo();
    final generatedOn = DateFormat('dd MMM yyyy').format(DateTime.now());
    final String attStr = attendance != null
        ? '${attendance.percentage.toStringAsFixed(1)}% (${attendance.attendedClasses}/${attendance.totalClasses})'
        : 'N/A';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          _buildPdfHeader(
            logo: logo,
            subtitle: 'Subject Assessment Report Card | ${child.academicYear}',
            badgeText: 'GRADE ${report.grade}',
          ),
          pw.SizedBox(height: 14),
          _buildStudentMetaBox(
            child: child,
            parentName: parentName,
            generatedOn: generatedOn,
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColors.teal50,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColors.teal200),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        '${report.name} (${report.code})',
                        style: pw.TextStyle(
                          fontSize: 13.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.teal900,
                        ),
                      ),
                    ),
                    pw.Text(
                      '${report.totalMarks} / ${report.maxMarks}',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.teal800,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 10),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    _metricCell('Class Average', '${report.classAverage}%'),
                    _metricCell('Class Highest', '${report.classHighest}%'),
                    _metricCell(
                      'Status',
                      report.totalMarks >= 35 ? 'Distinction' : 'Pass',
                    ),
                    _metricCell('Attendance', attStr),
                  ],
                ),
                if (attendance != null && attendance.facultyName.isNotEmpty) ...[
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'Subject Faculty: ${attendance.facultyName}',
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Assessment Component Breakdown',
            style: pw.TextStyle(
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey800,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const ['Component', 'Marks Obtained', 'Maximum Marks'],
            data: [
              [
                report.componentLabel,
                '${report.componentScored}',
                '${report.componentMax}',
              ],
              [
                report.examLabel,
                '${report.examScored}',
                '${report.examMax}',
              ],
              [
                'Total Score',
                '${report.totalMarks}',
                '${report.maxMarks}',
              ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 10,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignments: const {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.center,
              2: pw.Alignment.center,
            },
          ),
          pw.SizedBox(height: 20),
          _buildPdfFooter(),
        ],
      ),
    );

    final bytes = await pdf.save();
    final safeChild = _sanitizeFileName(child.name);
    final safeCode = _sanitizeFileName(report.code);
    final fileName = 'IntelliAttend_${safeCode}_ReportCard_$safeChild.pdf';
    final path = await _saveBytes(fileName, bytes);
    await _openOrShare(path, bytes, fileName);
    return path;
  }

  /// Generates and opens/shares a Landscape Table-Format PDF for the full
  /// Mon–Sat weekly class timetable.
  static Future<String> downloadClassTimetablePdf({
    required ChildProfile child,
    required Map<String, List<PeriodAttendance>> weeklySchedule,
    String? parentName,
  }) async {
    final pdf = pw.Document();
    final logo = await _loadLogo();
    final generatedOn = DateFormat('dd MMM yyyy').format(DateTime.now());
    final days = weeklySchedule.keys.toList();

    int maxPeriods = 0;
    for (final list in weeklySchedule.values) {
      if (list.length > maxPeriods) maxPeriods = list.length;
    }
    if (maxPeriods == 0) maxPeriods = 1;

    // Pick representative time labels from the longest weekday schedule
    final longestList = weeklySchedule.values.fold<List<PeriodAttendance>>(
      const [],
      (best, cur) => cur.length >= best.length ? cur : best,
    );

    final headers = <String>[
      'Day',
      for (int i = 0; i < maxPeriods; i++)
        i < longestList.length
            ? 'P${i + 1}\n${_compactTimeRange(longestList[i].startTime, longestList[i].endTime)}'
            : 'Period ${i + 1}',
    ];

    final rows = days.map((day) {
      final list = weeklySchedule[day] ?? const [];
      return <String>[
        day.length > 3 ? day.substring(0, 3).toUpperCase() : day.toUpperCase(),
        for (int i = 0; i < maxPeriods; i++)
          i < list.length ? _simpleSubjectLabel(list[i].subjectName) : '-',
      ];
    }).toList();

    final colWidths = <int, pw.TableColumnWidth>{
      0: const pw.FixedColumnWidth(42),
      for (int i = 1; i <= maxPeriods; i++) i: const pw.FlexColumnWidth(1),
    };

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (ctx) => [
          _buildPdfHeader(
            logo: logo,
            subtitle: 'Weekly Class Timetable | ${child.academicYear}',
            badgeText: '${child.program} (${child.semester})',
          ),
          pw.SizedBox(height: 10),
          _buildStudentMetaBox(
            child: child,
            parentName: parentName,
            generatedOn: generatedOn,
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            columnWidths: colWidths,
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 9,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            cellStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey800,
            ),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.7),
            headerAlignment: pw.Alignment.center,
            cellAlignment: pw.Alignment.center,
          ),
          pw.SizedBox(height: 14),
          _buildPdfFooter(),
        ],
      ),
    );

    final bytes = await pdf.save();
    final safeChild = _sanitizeFileName(child.name);
    final fileName = 'IntelliAttend_Timetable_$safeChild.pdf';
    final path = await _saveBytes(fileName, bytes);
    await _openOrShare(path, bytes, fileName);
    return path;
  }

  static String _compactTimeRange(String start, String end) {
    final s = start.replaceAll(RegExp(r'\s*(AM|PM)', caseSensitive: false), '');
    final e = end.replaceAll(RegExp(r'\s*(AM|PM)', caseSensitive: false), '');
    return '$s - $e';
  }

  static String _simpleSubjectLabel(String raw) {
    // Strip parenthetical details like "(History & Civics)" to keep table clean
    var s = raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
    s = s.replaceAll('Language & Literature', '').trim();
    s = s.replaceAll('/ Regional Language', '').trim();
    s = s.replaceAll('Grammar & Reading', '').trim();
    s = s.replaceAll('& Outdoor Games', '').trim();
    return s.isEmpty ? raw : s;
  }

  static Future<pw.ImageProvider?> _loadLogo() async {
    try {
      final data = await rootBundle.load('assets/images/logo_square.png');
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _buildPdfHeader({
    required pw.ImageProvider? logo,
    required String subtitle,
    required String badgeText,
  }) {
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Row(
              children: [
                if (logo != null) ...[
                  pw.Image(logo, width: 38, height: 38),
                  pw.SizedBox(width: 10),
                ],
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'INTELLIATTEND PUBLIC SCHOOL',
                      style: pw.TextStyle(
                        fontSize: 15.5,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.teal800,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      subtitle,
                      style: const pw.TextStyle(
                        fontSize: 9.5,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: pw.BoxDecoration(
                color: PdfColors.teal50,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.teal600),
              ),
              child: pw.Text(
                badgeText,
                style: pw.TextStyle(
                  fontSize: 10.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.teal800,
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Divider(color: PdfColors.teal300, thickness: 1.5),
      ],
    );
  }

  static pw.Widget _buildStudentMetaBox({
    required ChildProfile child,
    required String? parentName,
    required String generatedOn,
  }) {
    final guardian =
        (parentName != null && parentName.trim().isNotEmpty) ? parentName : 'Parent / Guardian';
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        children: [
          _metaRow('Student Name', child.name, 'Roll Number', child.rollNumber),
          pw.SizedBox(height: 6),
          _metaRow('Class & Section', '${child.program} (${child.semester})',
              'Guardian', guardian),
          pw.SizedBox(height: 6),
          _metaRow('Class Advisor', child.mentorName, 'Generated On', generatedOn),
        ],
      ),
    );
  }

  static pw.Widget _metaRow(String l1, String v1, String l2, String v2) {
    return pw.Row(
      children: [
        pw.Expanded(
          child: pw.Row(
            children: [
              pw.Text('$l1: ',
                  style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              pw.Expanded(
                child: pw.Text(v1,
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Row(
            children: [
              pw.Text('$l2: ',
                  style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              pw.Expanded(
                child: pw.Text(v2,
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _metricCell(String label, String value) {
    return pw.Column(
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 11.5,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.teal900,
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildPdfFooter() {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Divider(color: PdfColors.grey300),
        pw.SizedBox(height: 6),
        pw.Text(
          'Computer-generated official academic report card via IntelliAttend Parent Portal. No physical signature required.',
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
        ),
      ],
    );
  }

  static String _sanitizeFileName(String input) {
    final cleaned = input.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    return cleaned.isEmpty ? 'Student' : cleaned;
  }

  static Future<String> _saveBytes(String fileName, Uint8List bytes) async {
    final dir = await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/report_cards');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    final filePath = '${folder.path}/$fileName';
    await File(filePath).writeAsBytes(bytes, flush: true);
    return filePath;
  }

  static Future<void> _openOrShare(
    String filePath,
    Uint8List bytes,
    String fileName,
  ) async {
    try {
      final result = await OpenFilex.open(filePath);
      if (result.type == ResultType.done) return;
    } catch (_) {}
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  }
}

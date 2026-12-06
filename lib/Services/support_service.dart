import '../Core/Network/api_client.dart';

class SupportTicketReply {
  final String id;
  final String sender;
  final String message;
  final DateTime createdAt;

  const SupportTicketReply({
    required this.id,
    required this.sender,
    required this.message,
    required this.createdAt,
  });

  factory SupportTicketReply.fromJson(Map<String, dynamic> json) {
    return SupportTicketReply(
      id: (json['id'] ?? json['reply_id'] ?? '').toString(),
      sender: (json['sender'] ?? json['author'] ?? json['role'] ?? 'Support')
          .toString(),
      message: (json['message'] ?? json['text'] ?? json['body'] ?? '').toString(),
      createdAt: DateTime.tryParse(
            (json['created_at'] ?? json['timestamp'] ?? '').toString(),
          ) ??
          DateTime.now(),
    );
  }
}

class SupportTicketSummary {
  final String id;
  final String category;
  final String subject;
  final String description;
  final String status;
  final String priority;
  final DateTime createdAt;
  final List<SupportTicketReply> replies;

  const SupportTicketSummary({
    required this.id,
    required this.category,
    required this.subject,
    required this.description,
    required this.status,
    required this.priority,
    required this.createdAt,
    this.replies = const [],
  });

  bool get isClosed {
    final s = status.toLowerCase();
    return s == 'closed' || s == 'resolved';
  }

  factory SupportTicketSummary.fromJson(Map<String, dynamic> json) {
    final rawReplies = json['replies'] is List
        ? json['replies'] as List
        : (json['messages'] is List ? json['messages'] as List : const []);
    return SupportTicketSummary(
      id: (json['ticket_id'] ?? json['id'] ?? '').toString(),
      category: (json['category'] ?? 'General').toString(),
      subject: (json['subject'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'open').toString(),
      priority: (json['priority'] ?? 'normal').toString(),
      createdAt: DateTime.tryParse(
            (json['created_at'] ?? json['updated_at'] ?? '').toString(),
          ) ??
          DateTime.now(),
      replies: rawReplies
          .whereType<Map>()
          .map((e) => SupportTicketReply.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// Client for `/api/v1/parent/support/*` endpoints.
class SupportService {
  SupportService._();

  static Future<List<SupportTicketSummary>> fetchTickets() async {
    final res = await ApiClient().dio.get('/api/v1/parent/support/tickets');
    final raw = res.data is Map
        ? (res.data['tickets'] ?? res.data['items'] ?? res.data['data'] ?? [])
        : (res.data ?? []);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => SupportTicketSummary.fromJson(Map<String, dynamic>.from(e)))
        .where((t) => t.id.isNotEmpty)
        .toList();
  }

  static Future<SupportTicketSummary?> fetchTicketDetail(String ticketId) async {
    final res = await ApiClient()
        .dio
        .get('/api/v1/parent/support/tickets/$ticketId');
    if (res.data is! Map) return null;
    final body = Map<String, dynamic>.from(res.data as Map);
    final raw = body['ticket'] is Map
        ? body['ticket']
        : (body['data'] is Map ? body['data'] : body);
    return SupportTicketSummary.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  static Future<SupportTicketReply?> replyToTicket({
    required String ticketId,
    required String message,
  }) async {
    final res = await ApiClient().dio.post(
      '/api/v1/parent/support/tickets/$ticketId/reply',
      data: {'message': message},
    );
    if (res.data is! Map) return null;
    final body = Map<String, dynamic>.from(res.data as Map);
    final raw = body['reply'] is Map
        ? body['reply']
        : (body['data'] is Map ? body['data'] : body);
    return SupportTicketReply.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  static Future<bool> closeTicket(String ticketId) async {
    final res = await ApiClient()
        .dio
        .post('/api/v1/parent/support/tickets/$ticketId/close');
    return res.statusCode != null &&
        res.statusCode! >= 200 &&
        res.statusCode! < 300;
  }
}

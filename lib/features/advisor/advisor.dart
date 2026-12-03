import 'dart:convert';

import '../../data/bee_store.dart';

typedef AskAdvisor = Future<AdvisorReply> Function(
    List<RecordData> catalog, List<AdvisorExchange> history, String question);

List<RecordData> advisorCatalog(Iterable<RecordData> source) => [
      for (final row in source)
        if (row['active'] == true &&
            row['id'] is String &&
            (row['id'] as String).isNotEmpty &&
            row['name'] is String &&
            (row['name'] as String).trim().isNotEmpty)
          {
            'id': row['id'],
            'name': row['name'],
            for (final key in ['category', 'description', 'unit'])
              if (row[key] is String) key: row[key],
            for (final key in ['price', 'duration'])
              if (row[key] is num && (row[key] as num).isFinite) key: row[key],
            for (final key in ['includes', 'excludes']) key: taskList(row[key]),
          }
    ];

List<String> taskList(dynamic value) {
  final items = value is List
      ? value.whereType<String>()
      : value is String
          ? value.split('|')
          : const <String>[];
  return items.map((v) => v.trim()).where((v) => v.isNotEmpty).toList();
}

class AdvisorReply {
  const AdvisorReply(this.text, [this.serviceIds = const []]);
  final String text;
  final List<String> serviceIds;

  factory AdvisorReply.parse(String raw, List<RecordData> catalog) {
    final data = jsonDecode(raw);
    if (data is! Map ||
        data['message'] is! String ||
        data['serviceIds'] is! List) {
      throw const FormatException('Thiếu trường phản hồi.');
    }
    final message = (data['message'] as String).trim();
    final kind = data['kind'];
    if (message.isEmpty ||
        !const {'chat', 'clarify', 'recommend', 'unavailable'}.contains(kind)) {
      throw const FormatException('Phản hồi không hợp lệ.');
    }
    if (kind != 'recommend') return AdvisorReply(message);
    final allowed = catalog.map((s) => s['id']).toSet();
    final ids = data['serviceIds'] as List;
    if (ids.isEmpty ||
        ids.any((id) => id is! String || !allowed.contains(id))) {
      return const AdvisorReply(
          'Mình chưa xác định được dịch vụ đang mở phù hợp. Bạn muốn ưu tiên làm việc gì?');
    }
    return AdvisorReply(message, ids.cast<String>().toSet().take(3).toList());
  }
}

class AdvisorExchange {
  const AdvisorExchange(this.question, this.reply);
  final String question;
  final AdvisorReply reply;
}

String advisorRequest(
    List<RecordData> catalog, List<AdvisorExchange> history, String question) {
  final previous =
      history.length > 6 ? history.sublist(history.length - 6) : history;
  return jsonEncode({
    'catalog': catalog,
    'previous': [
      for (final turn in previous)
        {
          'customer': turn.question,
          'assistant': turn.reply.text,
          'serviceIds': turn.reply.serviceIds
        }
    ],
    'customer': question,
  });
}

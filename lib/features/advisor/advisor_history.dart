import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'advisor.dart';

/// Thuộc về biểu tượng ong. Khi khung chat đóng, câu trả lời đang chờ vẫn
/// được ghi vào đúng cuộc trò chuyện, kể cả khi người dùng mở lại ngay.
class AdvisorHistory extends ChangeNotifier {
  AdvisorHistory()
      : _key = null,
        loading = false;
  AdvisorHistory.forUser(String? uid)
      : _key =
            'beehome.advisor.$_project.${uid == null ? 'guest' : 'user.$uid'}',
        loading = true;

  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const limit = 40;
  final String? _key;
  final turns = <AdvisorExchange>[];
  String? pending;
  String? warning;
  bool loading;
  bool _started = false;
  Future<void> _writes = Future.value();

  Future<void> load() async {
    if (_key == null || _started) return;
    _started = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final rows = jsonDecode(raw) as List;
      for (final row in rows.reversed.take(limit).toList().reversed) {
        if (row
            case {
              'question': String question,
              'answer': String text,
              'services': List ids
            }) {
          turns.add(AdvisorExchange(
              question, AdvisorReply(text, ids.whereType<String>().toList())));
        }
      }
    } catch (_) {
      warning = 'Chưa đọc được lịch sử trò chuyện trên thiết bị này.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void start(String question) {
    pending = question;
    notifyListeners();
  }

  void failed() {
    pending = null;
    notifyListeners();
  }

  void add(AdvisorExchange exchange) {
    pending = null;
    turns.add(exchange);
    if (turns.length > limit) turns.removeAt(0);
    _save();
  }

  void clear() {
    turns.clear();
    _save();
  }

  void _save() {
    notifyListeners();
    final key = _key;
    if (key == null) return;
    final text = turns.isEmpty
        ? null
        : jsonEncode([
            for (final turn in turns)
              {
                'question': turn.question,
                'answer': turn.reply.text,
                'services': turn.reply.serviceIds
              },
          ]);
    // Ghi lần lượt để thao tác xóa luôn diễn ra sau lần lưu gần nhất.
    _writes = _writes.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final ok = text == null
            ? await prefs.remove(key)
            : await prefs.setString(key, text);
        if (!ok) throw StateError('storage');
        warning = null;
      } catch (_) {
        warning = text == null
            ? 'Chưa xóa được lịch sử trên thiết bị.'
            : 'Chưa lưu được cuộc trò chuyện trên thiết bị.';
      }
      notifyListeners();
    });
  }
}

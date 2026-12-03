import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../account/pick_native.dart'
    if (dart.library.js_interop) '../account/pick_web.dart' show pickPhoto;
import '../account/prepare_photo.dart';
import '../../data/bee_store.dart';

typedef OperationRequest = Future<RecordData> Function(String action,
    [RecordData? data]);

String requestId() {
  final rng = Random.secure();
  return List.generate(
      16, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

Future<RecordData> operations(String action, [RecordData? data]) async {
  const configured = String.fromEnvironment('BEE_API_BASE');
  final base = configured.isNotEmpty
      ? configured
      : kDebugMode
          ? 'http://127.0.0.1:8787'
          : '';
  if (base.isEmpty) {
    throw StateError('Cần cấu hình địa chỉ HTTPS của máy chủ BeeHome.');
  }
  final uri = Uri.parse(base).resolve('/api/$action');
  if (uri.scheme != 'https' &&
      !((kDebugMode || const bool.fromEnvironment('BEE_EMULATORS')) &&
          ['127.0.0.1', 'localhost', '10.0.2.2'].contains(uri.host))) {
    throw StateError('Máy chủ BeeHome cần HTTPS cho địa chỉ này.');
  }
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  if (token == null) throw StateError('Hãy đăng nhập lại.');
  try {
    final result = await http
        .post(uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json'
            },
            body: jsonEncode(data ?? {}))
        .timeout(const Duration(seconds: 35));
    final body = jsonDecode(utf8.decode(result.bodyBytes));
    if (result.statusCode != 200) {
      throw StateError(
          body['error']?.toString() ?? 'Không thể thực hiện yêu cầu.');
    }
    return Map<String, dynamic>.from(body as Map);
  } on http.ClientException {
    throw StateError(
        'Không kết nối được máy chủ BeeHome. Kiểm tra máy chủ đang chạy và địa chỉ web được phép.');
  } on TimeoutException {
    throw StateError('Phản hồi chậm. Kiểm tra trạng thái trước khi gửi lại.');
  }
}

String message(Object e) => e is StateError
    ? e.message.toString()
    : 'Không thể hoàn tất. Vui lòng thử lại.';
List<RecordData> records(dynamic raw) => (raw as List? ?? [])
    .map((e) => Map<String, dynamic>.from(e as Map))
    .toList();
void feedback(BuildContext c, String text) {
  if (c.mounted) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));
  }
}

Future<String?> photo({bool camera = false}) async {
  final bytes = await pickPhoto(camera: camera);
  if (bytes == null) return null;
  return base64Encode(await preparePickedPhoto(bytes));
}

Future<void> showPrivatePhoto(
    BuildContext context, Future<RecordData> Function() get) async {
  try {
    final d = await get();
    if (!context.mounted) return;
    await showDialog<void>(
        context: context,
        builder: (c) => Dialog(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                  child: InteractiveViewer(
                      maxScale: 5,
                      child: Image.memory(base64Decode(d['data'] as String),
                          fit: BoxFit.contain))),
              TextButton(
                  onPressed: () => Navigator.pop(c), child: const Text('Đóng'))
            ])));
  } catch (e) {
    if (context.mounted) feedback(context, message(e));
  }
}

const stages = {
  'draft': 'Bản nháp',
  'changes': 'Cần bổ sung',
  'submitted': 'Đã gửi quản lý',
  'offered': 'Có đề nghị lương',
  'countered': 'Đang thương lượng',
  'approved': 'Đã chốt lương'
};
const presenceNames = {
  'free': 'Trống lịch',
  'assigned': 'Đã nhận việc',
  'working': 'Đang làm',
  'busy': 'Đang bận',
  'resting': 'Đang nghỉ'
};
const evidenceNames = {
  'portrait': 'Ảnh chân dung',
  'identity': 'Giấy tờ tùy thân',
  'health': 'Giấy khám sức khỏe',
  'resume': 'Sơ yếu lý lịch',
  'identityBack': 'Mặt sau giấy tờ tùy thân (nếu cần)',
  'certificate': 'Chứng chỉ, bằng cấp (nếu có)'
};
const reasonsVN = {
  'distance': 'Khoảng cách quá xa',
  'endShift': 'Sắp hết ca hoặc đến giờ nghỉ',
  'schedule': 'Trùng lịch cá nhân',
  'skill': 'Công việc chưa phù hợp chuyên môn',
  'personal': 'Lý do sức khỏe hoặc gia đình',
  'other': 'Lý do khác'
};
String dateLabel(dynamic ms) {
  if (ms is! num) return '—';
  final t = DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true)
      .add(const Duration(hours: 7));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)} · ${two(t.day)}/${two(t.month)}/${t.year}';
}

import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'advisor.dart';

String _words(String value) =>
    folded(value).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

AdvisorReply serviceScope(RecordData service, {String? introduction}) {
  final included = taskList(service['includes']);
  final excluded = taskList(service['excludes']);
  final parts = [
    introduction ??
        'Phạm vi của gói “${service['name']}” theo danh mục BeeHome.',
    if (included.isNotEmpty) 'Công việc trong gói\n• ${included.join('\n• ')}',
    if (excluded.isNotEmpty) 'Công việc ngoài gói\n• ${excluded.join('\n• ')}',
    if (included.isEmpty && excluded.isEmpty)
      'Danh mục chưa có danh sách công việc chi tiết cho gói này.',
  ];
  return AdvisorReply(parts.join('\n\n'), [service['id'] as String]);
}

// Match the whole task. In particular, "bên trong" and "bên ngoài" have
// different meanings, as do cleaning and repairing the same appliance.
String _taskKey(String value) =>
    _words(value).replaceFirst(RegExp(r'^(?:lam sach|ve sinh) '), 've sinh ');

AdvisorReply? catalogAnswer(
    List<RecordData> catalog, List<AdvisorExchange> history, String question) {
  var words = _words(question);
  if (words.isEmpty || catalog.isEmpty) return null;
  final names = catalog
      .where((s) => ' $words '.contains(' ${_words(s['name'] as String)} '))
      .toList();
  if (names.length > 1) return null;
  RecordData? service;
  if (names.length == 1) {
    service = names.single;
    final name = RegExp.escape(_words(service['name'] as String));
    words = words.replaceFirst(
        RegExp(r'\b(?:cua )?(?:(?:goi dich vu|dich vu|goi) )?' + name + r'\b'),
        ' ');
  } else if (history.isNotEmpty) {
    final ids = history.last.reply.serviceIds;
    if (ids.length == 1) {
      service = catalog.where((s) => s['id'] == ids.single).firstOrNull;
    }
  }
  if (service == null) return null;
  final name = service['name'] as String;
  final id = service['id'] as String;
  words = words
      .replaceAll(
          RegExp(r'\b(?:cua )?(?:goi dich vu|goi|dich vu) (?:nay|do)\b'), ' ')
      .replaceAll(RegExp(r' +'), ' ')
      .trim()
      .replaceFirst(
          RegExp(r'^(?:(?:vay thi|vay|the|cho minh hoi|cho toi hoi) )+'), '')
      .replaceFirst(RegExp(r' (?:nhi|a|nhe|vay)$'), '');

  if ((words.isEmpty && names.isNotEmpty) ||
      RegExp(r'^(?:(?:khong )?(?:bao gom|gom) (?:gi|nhung gi|nhung viec (?:gi|nao)|nhung hang muc nao)|pham vi(?: cong viec)?|co nhung viec gi)$')
          .hasMatch(words)) {
    return serviceScope(service);
  }
  if (RegExp(
          r'^(?:(?:don )?gia(?: (?:la )?bao nhieu(?: tien)?)?|bao nhieu tien)$')
      .hasMatch(words)) {
    final price = service['price'];
    final unit = service['unit'];
    final priceKnown = price is num &&
        price.isFinite &&
        price >= 0 &&
        unit is String &&
        unit.trim().isNotEmpty;
    return AdvisorReply(
        priceKnown
            ? 'Đơn giá của gói “$name” là ${money(price)} / $unit theo danh mục BeeHome.'
            : 'Danh mục chưa ghi đủ đơn giá và đơn vị của gói “$name”.',
        [id]);
  }
  if (RegExp(
          r'^(?:thoi luong|(?:(?:lam|mat|keo dai|thoi luong(?: la)?) )?(?:bao lau|(?:bao nhieu|may) (?:gio|tieng)))$')
      .hasMatch(words)) {
    final duration = service['duration'];
    if (duration is num && duration.isFinite && duration > 0) {
      final hours = duration
          .toString()
          .replaceFirst(RegExp(r'\.0$'), '')
          .replaceAll('.', ',');
      return AdvisorReply(
          'Thời lượng ghi trong danh mục cho gói “$name” là $hours giờ.', [id]);
    }
    return AdvisorReply('Danh mục chưa ghi thời lượng của gói “$name”.', [id]);
  }
  if (!words.endsWith(' khong')) return null;
  var task = words
      .replaceFirst(RegExp(r' (?:hay )?khong$'), '')
      .replaceFirst(RegExp(r'^co '), '');
  final asksInclusion = task.startsWith('bao gom ');
  if (asksInclusion) task = task.substring('bao gom '.length);
  final key = _taskKey(task);
  final included = taskList(service['includes'])
      .where((s) => _taskKey(s) == key)
      .firstOrNull;
  final excluded = taskList(service['excludes'])
      .where((s) => _taskKey(s) == key)
      .firstOrNull;
  if (included != null && excluded != null) {
    return AdvisorReply(
        'Danh mục của “$name” ghi “$included” ở cả hai mục trong và ngoài gói. '
        'Bạn nên xác nhận hạng mục này với BeeHome trước khi đặt.',
        [id]);
  }
  if (excluded != null) {
    return AdvisorReply(
        'Không. Theo danh mục BeeHome, “$excluded” nằm ngoài gói “$name”.',
        [id]);
  }
  if (included != null) {
    return AdvisorReply(
        'Có. Theo danh mục BeeHome, gói “$name” bao gồm “$included”.', [id]);
  }
  if (asksInclusion ||
      RegExp(r'^(?:ve sinh|lam sach|lau|quet|hut bui|giat|ui|thao|sua|cha|thay|don)\b')
          .hasMatch(task)) {
    return serviceScope(service,
        introduction:
            'Mình chưa thể xác nhận chính xác hạng mục bạn hỏi. Đây là phạm vi BeeHome đang ghi cho gói “$name”.');
  }
  return null;
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../operations/api.dart' as ops;

import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'advisor.dart';
import 'advisor_gemini.dart';
import 'advisor_history.dart';
import 'advisor_quota.dart';
import 'catalog_answers.dart';

final _gemini = GeminiAdvisor();

Future<String?> showAdvisorChat(
  BuildContext context, {
  required List<RecordData> Function() services,
  required AdvisorHistory history,
  AskAdvisor? ask,
}) =>
    showDialog<String>(
      context: context,
      barrierColor: const Color(0x220E231C),
      builder: (context) => Dialog(
        alignment: Alignment.bottomRight,
        insetPadding: const EdgeInsets.fromLTRB(12, 10, 14, 14),
        backgroundColor: cream,
        elevation: 14,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 420,
          height: (MediaQuery.sizeOf(context).height * .76)
              .clamp(0, 600)
              .toDouble(),
          child: AdvisorPage(services: services, history: history, ask: ask),
        ),
      ),
    );

class AdvisorPage extends StatefulWidget {
  const AdvisorPage(
      {super.key, required this.services, this.ask, this.history});
  final AdvisorHistory? history;
  final List<RecordData> Function() services;
  final AskAdvisor? ask;

  @override
  State<AdvisorPage> createState() => _AdvisorPageState();
}

class _AdvisorPageState extends State<AdvisorPage> {
  final input = TextEditingController();
  late final conversation = widget.history ?? AdvisorHistory();
  List<AdvisorExchange> get turns => conversation.turns;
  String? get pending => conversation.pending;
  bool get blocked => pending != null || picking || conversation.loading;
  String? error;
  AdvisorQuota? quota;
  Uint8List? image;
  bool picking = false;

  @override
  void initState() {
    super.initState();
    conversation.addListener(changed);
    conversation.load();
  }

  void changed() {
    if (mounted) setState(() {});
  }

  Future<void> clearChat() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('Xóa cuộc trò chuyện?'),
              content: const Text(
                  'Toàn bộ tin nhắn với trợ lý trên thiết bị này sẽ bị xóa.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Giữ lại')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Xóa')),
              ],
            ));
    if (!mounted || confirmed != true || blocked) return;
    error = null;
    conversation.clear();
  }

  Future<void> attach() async {
    final camera = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('Chụp khu vực cần dọn'),
                  onTap: () => Navigator.pop(c, true)),
              ListTile(
                  leading: const Icon(Icons.photo_outlined),
                  title: const Text('Chọn ảnh có sẵn'),
                  onTap: () => Navigator.pop(c, false)),
            ])));
    if (camera == null || !mounted) return;
    setState(() => picking = true);
    try {
      final encoded = await ops.photo(camera: camera);
      if (mounted && encoded != null) {
        setState(() {
          image = base64Decode(encoded);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = ops.message(e));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  void dispose() {
    conversation.removeListener(changed);
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final question = image != null && input.text.trim().isEmpty
        ? 'Khu vực trong ảnh phù hợp với dịch vụ nào?'
        : input.text.trim();
    if (question.isEmpty || blocked) return;
    final catalog = advisorCatalog(widget.services());
    final withImage = image != null;
    error = null;
    input.clear();
    conversation.start(question);
    try {
      final reply = await answer(catalog, question);
      image = null;
      conversation.add(
          AdvisorExchange(withImage ? '[Ảnh] $question' : question, reply));
    } catch (e) {
      conversation.failed();
      if (!mounted) return;
      setState(() {
        quota = e is AdvisorQuota ? e : null;
        error = switch (e) {
          AdvisorQuota limit => limit.message,
          AdvisorIssue issue => issue.message,
          _ => 'Chưa nhận được phản hồi. Bạn có thể gửi lại.',
        };
        input.value = TextEditingValue(
            text: question,
            selection: TextSelection.collapsed(offset: question.length));
      });
    }
  }

  Future<AdvisorReply> answer(List<RecordData> catalog, String question) async {
    if (catalog.isEmpty) {
      return const AdvisorReply(
          'Hiện chưa có dịch vụ đang mở để đối chiếu. Bạn có thể quay về trang chủ xem danh mục.');
    }
    final local =
        image == null ? catalogAnswer(catalog, turns, question) : null;
    if (local != null) return local;
    final limit = quota;
    if (limit != null && (limit.retryAt?.isAfter(DateTime.now()) ?? false)) {
      throw limit;
    }
    final history = List<AdvisorExchange>.unmodifiable(turns);
    final reply = image == null
        ? await (widget.ask ?? _gemini.ask)(catalog, history, question)
        : await _gemini.ask(catalog, history, question, image: image);
    quota = null;
    return reply;
  }

  Future<void> chooseCatalogService() async {
    final choices = advisorCatalog(widget.services())
      ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    final id = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
            child: ListView.builder(
                shrinkWrap: true,
                itemCount: choices.length,
                itemBuilder: (_, i) => ListTile(
                    title: Text(choices[i]['name'] as String),
                    onTap: () =>
                        Navigator.pop(sheet, choices[i]['id'] as String)))));
    if (!mounted || id == null) return;
    final service = advisorCatalog(widget.services())
        .where((s) => s['id'] == id)
        .firstOrNull;
    setState(() {
      if (service == null) {
        error =
            'Dịch vụ này vừa ngừng nhận lịch. Bạn có thể chọn dịch vụ khác.';
      } else {
        conversation.add(AdvisorExchange(
            'Xem phạm vi của gói “${service['name']}”', serviceScope(service)));
        error = null;
      }
    });
  }

  void openService(String id) {
    if (!advisorCatalog(widget.services()).any((s) => s['id'] == id)) {
      setState(() => error =
          'Dịch vụ này vừa ngừng nhận lịch. Bạn có thể hỏi về dịch vụ khác.');
      return;
    }
    Navigator.of(context).pop(id);
  }

  Widget bubble(String text, {bool fromCustomer = false}) => Align(
      alignment: fromCustomer ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
          constraints: const BoxConstraints(maxWidth: 530),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
          decoration: BoxDecoration(
              color: fromCustomer ? forest : Colors.white,
              border: fromCustomer ? null : Border.all(color: line),
              borderRadius: BorderRadius.circular(18)),
          child: SelectableText(text,
              style: TextStyle(
                  color: fromCustomer ? Colors.white : ink, height: 1.45))));

  Widget card(RecordData item) {
    final price = item['price'];
    final unit = item['unit'];
    final duration = item['duration'];
    final tasks = taskList(item['includes']);
    final facts = [
      if (price is num && unit is String && unit.trim().isNotEmpty)
        '${money(price)} / $unit',
      if (duration is num && duration > 0)
        'Thời lượng: ${duration.toString().replaceFirst(RegExp(r'\.0$'), '')} giờ',
    ];
    return Align(
        alignment: Alignment.centerLeft,
        child: Container(
            constraints: const BoxConstraints(maxWidth: 530),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: leaf, borderRadius: BorderRadius.circular(16)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item['name'] as String,
                  style: Theme.of(context).textTheme.titleMedium),
              if (facts.isNotEmpty) Text(facts.join(' · ')),
              if (tasks.isNotEmpty)
                Text('Có trong gói: ${tasks.take(2).join(' · ')}'),
              TextButton.icon(
                  onPressed: () => openService(item['id'] as String),
                  icon: const Icon(Icons.arrow_forward, size: 17),
                  label: const Text('Xem dịch vụ')),
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final available = {
      for (final s in advisorCatalog(widget.services())) s['id']: s
    };
    final messages = <Widget>[
      bubble(
          'Bạn cần làm việc gì trong nhà? Mình sẽ giúp bạn chọn trong các dịch vụ BeeHome đang mở.'),
      for (final turn in turns) ...[
        bubble(turn.question, fromCustomer: true),
        bubble(turn.reply.text),
        for (final id in turn.reply.serviceIds)
          if (available[id] != null) card(available[id]!),
      ],
      if (pending != null) ...[
        bubble(pending!, fromCustomer: true),
        const Align(
            alignment: Alignment.centerLeft,
            child: Text('Đang đối chiếu với danh mục…',
                semanticsLabel: 'Trợ lý đang trả lời')),
      ],
      if (conversation.warning != null)
        Text(conversation.warning!, style: const TextStyle(color: danger)),
      if (error != null)
        Semantics(
            liveRegion: true,
            child: Text(error!, style: const TextStyle(color: danger))),
      if ((quota != null || error != null && image != null) &&
          pending == null &&
          available.isNotEmpty)
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: chooseCatalogService,
                icon: const Icon(Icons.list_alt_rounded),
                label: const Text('Chọn dịch vụ để tra cứu'))),
    ];
    return Material(
        color: cream,
        child: LayoutBuilder(builder: (context, bounds) {
          final compact = bounds.maxHeight < 340;
          return Column(children: [
            Material(
                color: forest,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                    child: Row(children: [
                      const Icon(Icons.hive_outlined, color: honey, size: 22),
                      const SizedBox(width: 8),
                      const Expanded(
                          child: Text('Trợ lý BeeHome',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white))),
                      if (turns.isNotEmpty)
                        IconButton(
                            tooltip: 'Xóa lịch sử',
                            onPressed: blocked ? null : clearChat,
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.white, size: 20)),
                      IconButton(
                          tooltip: 'Đóng trợ lý',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: Colors.white)),
                    ]))),
            if (conversation.loading) const LinearProgressIndicator(),
            Expanded(
                child: ListView(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    children: messages.reversed.toList())),
            ConstrainedBox(
                constraints: BoxConstraints(maxHeight: bounds.maxHeight * .52),
                child: SingleChildScrollView(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (picking) const LinearProgressIndicator(),
                          if (image != null)
                            Row(children: [
                              ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(image!,
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover)),
                              const SizedBox(width: 10),
                              const Expanded(
                                  child: Text(
                                      'Khi bạn bấm gửi, Gemini sẽ nhận ảnh để tư vấn. Tránh ảnh có giấy tờ hoặc khuôn mặt.',
                                      style: TextStyle(fontSize: 12))),
                              IconButton(
                                  tooltip: 'Bỏ ảnh',
                                  onPressed: pending == null
                                      ? () => setState(() => image = null)
                                      : null,
                                  icon: const Icon(Icons.close)),
                            ])
                          else if (!compact)
                            const Padding(
                                padding: EdgeInsets.only(bottom: 6),
                                child: Text(
                                    'BeeHome tra cứu dịch vụ và dùng Gemini khi cần. Lịch sử lưu trên thiết bị này.',
                                    style:
                                        TextStyle(fontSize: 12, color: muted))),
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                IconButton(
                                    tooltip: 'Tư vấn bằng ảnh',
                                    icon: const Icon(
                                        Icons.add_photo_alternate_outlined),
                                    onPressed: !blocked ? attach : null),
                                Expanded(
                                    child: TextField(
                                        controller: input,
                                        readOnly: blocked,
                                        minLines: 1,
                                        maxLines: compact ? 1 : 3,
                                        maxLength: 700,
                                        textInputAction: TextInputAction.send,
                                        onSubmitted: (_) => send(),
                                        decoration: const InputDecoration(
                                            hintText: 'Mô tả việc bạn cần làm',
                                            counterText: ''))),
                                const SizedBox(width: 8),
                                IconButton.filled(
                                    onPressed: blocked ? null : send,
                                    tooltip: 'Gửi tin nhắn',
                                    icon: const Icon(Icons.send_rounded)),
                              ]),
                        ]))),
          ]);
        }));
  }
}

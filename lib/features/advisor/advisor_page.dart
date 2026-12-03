import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'advisor.dart';
import 'advisor_gemini.dart';
import 'advisor_quota.dart';
import 'catalog_answers.dart';

final _gemini = GeminiAdvisor();

class AdvisorPage extends StatefulWidget {
  const AdvisorPage({super.key, required this.services, this.ask});
  final List<RecordData> Function() services;
  final AskAdvisor? ask;

  @override
  State<AdvisorPage> createState() => _AdvisorPageState();
}

class _AdvisorPageState extends State<AdvisorPage> {
  final input = TextEditingController();
  final turns = <AdvisorExchange>[];
  String? pending;
  String? error;
  AdvisorQuota? quota;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final question = input.text.trim();
    if (question.isEmpty || pending != null) return;
    final catalog = advisorCatalog(widget.services());
    setState(() {
      pending = question;
      error = null;
      input.clear();
    });
    try {
      final reply = await answer(catalog, question);
      if (!mounted) return;
      setState(() {
        turns.add(AdvisorExchange(question, reply));
        pending = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        quota = e is AdvisorQuota ? e : null;
        error = switch (e) {
          AdvisorQuota limit => limit.message,
          AdvisorIssue issue => issue.message,
          _ => 'Chưa nhận được phản hồi. Bạn có thể gửi lại.',
        };
        pending = null;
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
    final local = catalogAnswer(catalog, turns, question);
    if (local != null) return local;
    final limit = quota;
    if (limit != null && (limit.retryAt?.isAfter(DateTime.now()) ?? false)) {
      throw limit;
    }
    final reply = await (widget.ask ?? _gemini.ask)(
        catalog, List.unmodifiable(turns), question);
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
        turns.add(AdvisorExchange(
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
      if (error != null)
        Semantics(
            liveRegion: true,
            child: Text(error!, style: const TextStyle(color: danger))),
      if (quota != null && pending == null && available.isNotEmpty)
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: chooseCatalogService,
                icon: const Icon(Icons.list_alt_rounded),
                label: const Text('Chọn dịch vụ để tra cứu'))),
    ];
    return Scaffold(
        backgroundColor: cream,
        appBar:
            AppBar(title: const Text('Trợ lý BeeHome'), backgroundColor: cream),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: Column(children: [
                      Expanded(
                          child: ListView(
                              reverse: true,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 14),
                              children: messages.reversed.toList())),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                    padding: EdgeInsets.only(bottom: 6),
                                    child: Text(
                                        'BeeHome tra cứu danh mục và dùng Gemini khi cần tư vấn. Hãy để địa chỉ và số điện thoại cho bước đặt lịch.',
                                        style: TextStyle(
                                            fontSize: 12, color: muted))),
                                Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                          child: TextField(
                                              controller: input,
                                              readOnly: pending != null,
                                              minLines: 1,
                                              maxLines: 3,
                                              maxLength: 700,
                                              textInputAction:
                                                  TextInputAction.send,
                                              onSubmitted: (_) => send(),
                                              decoration: const InputDecoration(
                                                  hintText:
                                                      'Mô tả việc bạn cần làm',
                                                  counterText: ''))),
                                      const SizedBox(width: 8),
                                      IconButton.filled(
                                          onPressed:
                                              pending == null ? send : null,
                                          tooltip: 'Gửi tin nhắn',
                                          icon: const Icon(Icons.send_rounded)),
                                    ]),
                              ])),
                    ])))));
  }
}

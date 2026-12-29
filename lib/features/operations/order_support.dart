import 'dart:collection';
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'api.dart';

const _caseNames = {
  'open': 'Đã tiếp nhận',
  'reviewing': 'Đang xử lý',
  'resolved': 'Đã giải quyết'
};

class OrderSupport extends StatelessWidget {
  const OrderSupport(
      {super.key,
      required this.order,
      required this.store,
      required this.request});
  final RecordData order;
  final BeeStore store;
  final OperationRequest request;
  @override
  Widget build(BuildContext context) {
    final states = Map<String, dynamic>.from(order['caseStates'] as Map? ?? {});
    final participant =
        store.role == 'customer' && order['customerId'] == store.uid ||
            store.role == 'worker' && order['workerId'] == store.uid;
    if (order['workerId'] == null || (!store.admin && !participant)) {
      return const SizedBox.shrink();
    }
    void ticket(String source) => showDialog<void>(
        context: context,
        builder: (c) => _CaseDialog(
            id: order['id'],
            source: source,
            admin: store.admin,
            existing: states.containsKey(source),
            request: request));
    return Wrap(spacing: 8, children: [
      if (participant) ...[
        TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) =>
                    OrderChat(store: store, order: order, request: request))),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: Text(
                'Trò chuyện${order['chatSeq'] == null ? '' : ' · ${order['chatSeq']}'}')),
        TextButton.icon(
            onPressed: () => ticket(store.role),
            icon: const Icon(Icons.support_agent),
            label: Text(_caseNames[states[store.role]] == null
                ? 'Gửi phản ánh'
                : 'Phản ánh · ${_caseNames[states[store.role]]}')),
      ],
      if (store.admin)
        for (final state in states.entries)
          OutlinedButton.icon(
              onPressed: () => ticket(state.key),
              icon: const Icon(Icons.assignment_outlined),
              label: Text(
                  '${state.key == 'worker' ? 'Người giúp việc' : 'Khách hàng'} · ${_caseNames[state.value]}')),
    ]);
  }
}

class OrderChat extends StatefulWidget {
  const OrderChat(
      {super.key,
      required this.order,
      required this.store,
      required this.request});
  final RecordData order;
  final BeeStore store;
  final OperationRequest request;
  @override
  State<OrderChat> createState() => _ChatState();
}

class _ChatState extends State<OrderChat> {
  final rows = SplayTreeMap<int, RecordData>();
  final input = TextEditingController();
  final scroll = ScrollController();
  bool loading = false, sending = false, more = false, pendingRefresh = false;
  String? error, previous;
  String key = requestId();
  late final String uid = widget.store.uid;
  late final String id = widget.order['id'];
  late RecordData order = widget.order;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(changed);
    load();
  }

  @override
  void dispose() {
    widget.store.removeListener(changed);
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void changed() {
    if (!mounted) return;
    if (widget.store.uid != uid || !widget.store.sessionActive) {
      Navigator.of(context).maybePop();
      return;
    }
    final next = widget.store.find('orders', id);
    if (next == null) return;
    final refresh = next['chatSeq'] != order['chatSeq'];
    setState(() => order = next);
    if (refresh) load();
  }

  Future<void> load({bool older = false}) async {
    if (loading) {
      if (!older) pendingRefresh = true;
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await widget.request(
          'messages', {'id': id, if (older) 'before': rows.firstKey()});
      if (!mounted) return;
      final list = records(response['items']);
      final first = rows.firstKey();
      setState(() {
        if (older ||
            first == null ||
            (list.isNotEmpty && list.first['seq'] <= first)) {
          more = response['more'] == true;
        }
        for (final row in list) {
          rows[row['seq']] = row;
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) {
        setState(() => loading = false);
        if (pendingRefresh) {
          pendingRefresh = false;
          load();
        }
      }
    }
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    if (previous != text) key = requestId();
    previous = text;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final row = await widget
          .request('sendMessage', {'id': id, 'text': text, 'requestKey': key});
      if (!mounted) return;
      setState(() {
        rows[row['seq']] = row;
        previous = null;
        input.clear();
      });
      if (scroll.hasClients) scroll.jumpTo(0);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name =
        order[widget.store.role == 'worker' ? 'customerName' : 'workerName'];
    final items = rows.values.toList().reversed.toList();
    final closed = ['completed', 'cancelled'].contains(order['status']);
    return Scaffold(
        backgroundColor: cream,
        appBar: AppBar(title: Text('${name ?? 'Trò chuyện'}'), actions: [
          IconButton(
              onPressed: loading ? null : () => load(),
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải tin mới')
        ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        child: Column(children: [
                          Text('${order['serviceName']} · $id',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: muted)),
                          if (loading) const LinearProgressIndicator(),
                          if (items.isEmpty && !loading)
                            const Expanded(
                                child: Center(
                                    child: Text(
                                        'Trao đổi về giờ đến hoặc công việc của buổi này.')))
                          else
                            Expanded(
                                child: ListView.builder(
                                    controller: scroll,
                                    reverse: true,
                                    itemCount: items.length + (more ? 1 : 0),
                                    itemBuilder: (c, i) {
                                      if (i == items.length) {
                                        return TextButton(
                                            onPressed: loading
                                                ? null
                                                : () => load(older: true),
                                            child: const Text('Xem tin trước'));
                                      }
                                      final item = items[i],
                                          mine = item['from'] == uid;
                                      return Align(
                                          alignment: mine
                                              ? Alignment.centerRight
                                              : Alignment.centerLeft,
                                          child: Container(
                                              constraints: BoxConstraints(
                                                  maxWidth: MediaQuery.sizeOf(c)
                                                          .width
                                                          .clamp(0.0, 700.0) *
                                                      .75),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 10),
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 5),
                                              decoration: BoxDecoration(
                                                  color: mine
                                                      ? forest
                                                      : Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          16)),
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    SelectableText(
                                                        item['text'] as String,
                                                        style: TextStyle(
                                                            color: mine
                                                                ? Colors.white
                                                                : ink)),
                                                    Text(dateLabel(item['at']),
                                                        style: TextStyle(
                                                            fontSize: 11,
                                                            color: mine
                                                                ? Colors.white70
                                                                : muted)),
                                                  ])));
                                    })),
                          if (error != null)
                            Text(error!,
                                style: const TextStyle(color: Colors.red)),
                          if (closed)
                            const Text(
                                'Đơn đã kết thúc. Bạn có thể xem lại tin nhắn.')
                          else
                            Row(children: [
                              Expanded(
                                  child: TextField(
                                      controller: input,
                                      maxLength: 1000,
                                      readOnly: sending,
                                      minLines: 1,
                                      maxLines: 4,
                                      textInputAction: TextInputAction.send,
                                      onSubmitted: (_) => send(),
                                      decoration: const InputDecoration(
                                          hintText: 'Nhập tin nhắn',
                                          counterText: ''))),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                  tooltip: 'Gửi tin',
                                  onPressed: sending ? null : send,
                                  icon: const Icon(Icons.send_rounded)),
                            ]),
                        ]))))));
  }
}

class _CaseDialog extends StatefulWidget {
  const _CaseDialog(
      {required this.id,
      required this.source,
      required this.admin,
      required this.existing,
      required this.request});
  final String id, source;
  final bool admin, existing;
  final OperationRequest request;
  @override
  State<_CaseDialog> createState() => _CaseState();
}

class _CaseState extends State<_CaseDialog> {
  String? topic, attachment, error;
  String detail = '', reply = '';
  final nonce = requestId();
  bool busy = false;
  RecordData? row;
  RecordData get args => {'id': widget.id, 'source': widget.source};
  @override
  void initState() {
    super.initState();
    if (widget.existing) read();
  }

  Future<void> execute(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> read() => execute(() async {
        row = await widget.request('readReport', args);
      });
  Future<void> attach() => execute(() async {
        attachment = await photo() ?? attachment;
      });
  Future<void> submit() => execute(() async {
        if (widget.admin) {
          await widget.request('handleReport', {
            ...args,
            'status': row!['status'] == 'open' ? 'reviewing' : 'resolved',
            'reply': reply
          });
        } else {
          await widget.request('report', {
            'id': widget.id,
            'topic': topic,
            'detail': detail,
            'requestKey': nonce,
            if (attachment != null) 'photo': attachment
          });
        }
        if (mounted) {
          feedback(
              context,
              widget.admin
                  ? 'Đã cập nhật phản ánh'
                  : 'Đã gửi phản ánh đến quản lý');
          Navigator.pop(context);
        }
      });

  @override
  Widget build(BuildContext context) {
    final data = row;
    final reviewing = data?['status'] == 'reviewing';
    return AlertDialog(
        scrollable: true,
        title: Text('Phản ánh · ${widget.id}'),
        content: SizedBox(
            width: 440,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!widget.existing) ...[
                    const Text(
                        'Nội dung và ảnh chỉ hiển thị với bạn và quản lý. Mỗi bên gửi một phản ánh cho mỗi đơn.'),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Vấn đề'),
                        items: [
                          for (final t in [
                            'Chất lượng công việc',
                            'Thời gian và lịch hẹn',
                            'Thanh toán',
                            'Thái độ ứng xử',
                            'Khác'
                          ])
                            DropdownMenuItem(value: t, child: Text(t))
                        ],
                        onChanged:
                            busy ? null : (v) => setState(() => topic = v)),
                    const SizedBox(height: 12),
                    TextField(
                        maxLength: 1500,
                        minLines: 3,
                        maxLines: 6,
                        enabled: !busy,
                        decoration:
                            const InputDecoration(labelText: 'Mô tả sự việc'),
                        onChanged: (v) => setState(() => detail = v.trim())),
                    OutlinedButton.icon(
                        onPressed: busy ? null : attach,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(attachment == null
                            ? 'Đính kèm ảnh'
                            : 'Đã đính kèm · Đổi ảnh')),
                    if (attachment != null)
                      TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() => attachment = null),
                          child: const Text('Bỏ ảnh')),
                  ] else if (data != null) ...[
                    Text('${data['topic']} · ${_caseNames[data['status']]}',
                        style: Theme.of(context).textTheme.titleMedium),
                    Text(dateLabel(data['at']),
                        style: const TextStyle(color: muted)),
                    const SizedBox(height: 8),
                    Text(data['detail']),
                    if (data['hasPhoto'] == true)
                      TextButton(
                          onPressed: () => showPrivatePhoto(
                              context,
                              () => widget.request(
                                  'readReport', {...args, 'photo': true})),
                          child: const Text('Xem ảnh phản ánh')),
                    if ((data['reply'] ?? '').isNotEmpty) ...[
                      const Divider(),
                      Text('Quản lý · ${data['reply']}')
                    ],
                    if (widget.admin && data['status'] != 'resolved') ...[
                      const SizedBox(height: 12),
                      TextField(
                          minLines: 2,
                          maxLines: 5,
                          maxLength: 1000,
                          enabled: !busy,
                          decoration: InputDecoration(
                              labelText: reviewing
                                  ? 'Hướng giải quyết'
                                  : 'Phản hồi ban đầu (tùy chọn)'),
                          onChanged: (v) => setState(() => reply = v.trim())),
                    ],
                  ],
                  if (busy) const LinearProgressIndicator(),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng')),
          if (!widget.existing)
            FilledButton(
                onPressed:
                    busy || detail.length < 5 || topic == null ? null : submit,
                child: const Text('Gửi phản ánh'))
          else if (data == null && !busy)
            TextButton(onPressed: read, child: const Text('Tải lại'))
          else if (widget.admin && data != null && data['status'] != 'resolved')
            FilledButton(
                onPressed:
                    busy || reviewing && reply.length < 3 ? null : submit,
                child: Text(reviewing ? 'Hoàn tất xử lý' : 'Tiếp nhận xử lý')),
        ]);
  }
}

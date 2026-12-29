import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'payment_code.dart';
import 'order_support.dart';
import 'work_quality.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'api.dart';

const progressLabels = {
  'pending': 'Chờ người nhận',
  'accepted': 'Nhận việc thành công',
  'enroute': 'Đang di chuyển',
  'arrived': 'Đã đến địa chỉ',
  'working': 'Bắt đầu làm việc',
  'checking': 'Chờ khách nghiệm thu',
  'rework': 'Cần làm lại',
  'awaitingPayment': 'Đã xong việc, chờ thanh toán',
  'completed': 'Đã thanh toán, hoàn thành',
  'cancelled': 'Đã hủy'
};
const settlementLabels = {
  'owed': 'Tiền mặt đang giữ hộ',
  'submitted': 'Đã báo nộp, chờ quản lý nhận',
  'settled': 'Quản lý đã nhận tiền',
  'bankVerified': 'Đã đối soát sao kê'
};

class _PendingOffer extends StatefulWidget {
  const _PendingOffer({required this.deadline, required this.child});
  final int? deadline;
  final Widget child;

  @override
  State<_PendingOffer> createState() => _PendingOfferState();
}

class _PendingOfferState extends State<_PendingOffer> {
  Timer? _timer;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(_PendingOffer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final end = widget.deadline;
    if (end == null) return;
    final ms = end - DateTime.now().millisecondsSinceEpoch;
    _seconds = (ms / 1000).ceil();
    if (ms > 0) {
      // Đồng bộ lại sau khi người dùng chuyển tab hoặc tạm dừng ứng dụng.
      _timer = Timer(Duration(milliseconds: (ms - 1) % 1000 + 1), () {
        setState(_schedule);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deadline == null) return widget.child;
    final expired = _seconds <= 0;
    final color = _seconds <= 300 ? danger : forest;
    String two(int n) => n.toString().padLeft(2, '0');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(Icons.timer_outlined, size: 21, color: color),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    expired
                        ? 'Đã hết thời gian nhận việc'
                        : 'Còn ${two(_seconds ~/ 60)}:${two(_seconds % 60)} để nhận việc',
                    style:
                        TextStyle(color: color, fontWeight: FontWeight.w700)),
                Text(
                    expired
                        ? 'Đang chờ máy chủ cập nhật trạng thái đơn.'
                        : 'Hạn nhận · ${dateLabel(widget.deadline)}',
                    style: const TextStyle(fontSize: 12, color: muted)),
              ])),
        ]),
      ),
      if (!expired) widget.child,
    ]);
  }
}

class SlideAction extends StatefulWidget {
  const SlideAction({super.key, required this.label, required this.onConfirm});
  final String label;
  final VoidCallback? onConfirm;
  @override
  State<SlideAction> createState() => _SlideState();
}

class _SlideState extends State<SlideAction> {
  double progress = 0;
  int? activePointer;
  void reset() {
    activePointer = null;
    if (mounted) setState(() => progress = 0);
  }

  void finish() {
    if (progress >= .88) widget.onConfirm?.call();
    reset();
  }

  @override
  Widget build(BuildContext c) => LayoutBuilder(builder: (c, b) {
        final travel = (b.maxWidth - 56).clamp(1.0, double.infinity);
        return Semantics(
            button: true,
            label: widget.label,
            onTap: widget.onConfirm,
            child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.enter): () =>
                      widget.onConfirm?.call(),
                  const SingleActivator(LogicalKeyboardKey.space): () =>
                      widget.onConfirm?.call()
                },
                child: Focus(
                    child: Listener(
                        onPointerDown: (e) {
                          activePointer ??= e.pointer;
                        },
                        onPointerCancel: (e) {
                          if (activePointer == e.pointer) reset();
                        },
                        onPointerUp: (e) {
                          if (activePointer == e.pointer) finish();
                        },
                        child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: widget.onConfirm == null
                                ? null
                                : (d) => setState(() => progress =
                                    (progress + d.delta.dx / travel)
                                        .clamp(0.0, 1.0)
                                        .toDouble()),
                            onHorizontalDragCancel: () =>
                                setState(() => progress = 0),
                            child: Container(
                                height: 52,
                                decoration: BoxDecoration(
                                    color: leaf,
                                    borderRadius: BorderRadius.circular(30)),
                                child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 52),
                                          child: Text(widget.label,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13))),
                                      Positioned(
                                          left: 4 + travel * progress,
                                          child: CircleAvatar(
                                              radius: 22,
                                              backgroundColor: forest,
                                              child: const Icon(
                                                  Icons.chevron_right,
                                                  color: Colors.white)))
                                    ])))))));
      });
}

class OrderProgress extends StatefulWidget {
  const OrderProgress(
      {super.key,
      required this.store,
      required this.order,
      this.request = operations});
  final OperationRequest request;
  final BeeStore store;
  final RecordData order;
  @override
  State<OrderProgress> createState() => _ProgressState();
}

class _ProgressState extends State<OrderProgress> {
  bool busy = false;
  String? localProof, error;
  Future<void> act(String action, [RecordData? fields]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.request('orderAction',
          {'id': widget.order['id'], 'action': action, ...?fields});
      if (mounted && action == 'finish') setState(() => localProof = null);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> take(bool camera) async {
    try {
      final img = await photo(camera: camera);
      if (mounted && img != null) setState(() => localProof = img);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    }
  }

  Future<void> decline() async {
    final reasons = <String>{};
    String note = '';
    final result = await showDialog<bool>(
        context: context,
        builder: (cx) => StatefulBuilder(
            builder: (c, change) => AlertDialog(
                    scrollable: true,
                    title: const Text('Lý do từ chối lời mời'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final e in reasonsVN.entries)
                        CheckboxListTile(
                            value: reasons.contains(e.key),
                            title: Text(e.value),
                            onChanged: (v) => change(() {
                                  v == true
                                      ? reasons.add(e.key)
                                      : reasons.remove(e.key);
                                })),
                      TextField(
                          decoration: const InputDecoration(
                              labelText: 'Chi tiết nếu chọn Khác'),
                          onChanged: (v) => change(() => note = v))
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Quay lại')),
                      FilledButton(
                          onPressed: reasons.isEmpty ||
                                  (reasons.contains('other') &&
                                      note.trim().length < 3)
                              ? null
                              : () => Navigator.pop(c, true),
                          child: const Text('Từ chối và mở đơn'))
                    ])));
    if (result == true && mounted) {
      await act('decline', {'reasons': reasons.toList(), 'note': note});
    }
  }

  Future<void> settle(String op) async {
    var note = '', reference = '', amount = '';
    final o = widget.order;
    final result = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                scrollable: true,
                title: Text(op == 'approveTransfer'
                    ? 'Đối chiếu sao kê'
                    : op == 'cancel'
                        ? 'Hủy đơn đang chờ?'
                        : 'Xác nhận giao nhận tiền'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Đơn ${o['id']} · ${money(o['total'])}'),
                  if (op == 'approveTransfer') ...[
                    Text(
                        'Tài khoản nhận · ${o['bank']?['bank']} · ${o['bank']?['number']}'),
                    TextField(
                        decoration: const InputDecoration(
                            labelText: 'Mã giao dịch từ sao kê'),
                        onChanged: (v) => reference = v),
                    TextField(
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Số tiền thực nhận theo sao kê (đồng)'),
                        onChanged: (v) => amount = v)
                  ],
                  if (['rejectTransfer', 'returnCash'].contains(op))
                    TextField(
                        decoration:
                            const InputDecoration(labelText: 'Lý do chưa khớp'),
                        onChanged: (v) => note = v)
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Quay lại')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Xác nhận'))
                ]));
    if (result == true && mounted) {
      await act(op, {
        'note': note,
        'reference': reference,
        'amount': int.tryParse(amount),
        'bank': o['bank']?['id']
      });
    }
  }

  Future<void> qr() async {
    try {
      final q = await widget.request('paymentQR', {'id': widget.order['id']});
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
                  scrollable: true,
                  title: const Text('Chuyển khoản VietQR'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        color: Colors.white,
                        child:
                            PaymentCode(rows: List<String>.from(q['pattern']))),
                    SelectableText(
                        '${q['bank']} · ${q['holder']}\n${q['number']}\n${money(q['amount'])}\nNội dung: ${q['memo']}'),
                    const Text(
                        'Kiểm tra tên người nhận, số tiền và nội dung trong ứng dụng ngân hàng trước khi xác nhận.')
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Đóng'))
                  ]));
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    }
  }

  @override
  Widget build(BuildContext c) {
    final s = widget.store, o = widget.order, st = o['status'];
    final worker = s.role == 'worker',
        mine = o['workerId'] == s.uid,
        customer = s.role == 'customer' && o['customerId'] == s.uid;
    final invited = o['invited'] == true;
    final event = Map<String, dynamic>.from(o['timeline'] as Map? ?? {});
    Widget slider(String text, VoidCallback fn) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SlideAction(label: text, onConfirm: busy ? null : fn));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (st == 'cancelled')
        Text(o['cancelReason'] == 'expired'
            ? 'Tự hủy sau một giờ chưa có người nhận.'
            : 'Khách đã hủy đơn.'),
      if (o['decline'] is Map && (customer || s.admin))
        Text(
            'Lời mời đã bị từ chối · ${(o['decline']['reasons'] as List).map((k) => reasonsVN[k]).join(', ')}'),
      if (o['workerId'] != null)
        OrderSupport(order: o, store: s, request: widget.request),
      if (event.isNotEmpty)
        ExpansionTile(
            tilePadding: EdgeInsets.zero,
            key: ValueKey('progress-steps-$st'),
            initiallyExpanded: ['accepted', 'enroute', 'arrived'].contains(st),
            title: const Text('Hành trình đơn'),
            children: [
              for (final e in progressLabels.entries.where((e) {
                if (st == 'cancelled') return event.containsKey(e.key);
                if (e.key == 'cancelled') return false;
                if (e.key == 'checking') return o['tasks'] != null;
                if (e.key == 'rework') return event.containsKey(e.key);
                return true;
              }))
                ListTile(
                    dense: true,
                    leading: Icon(
                        event.containsKey(e.key)
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: event.containsKey(e.key) ? forest : Colors.grey),
                    title: Text(e.value),
                    subtitle: event[e.key] != null
                        ? Text(dateLabel(event[e.key]))
                        : null)
            ]),
      if (o['workerId'] != null && (customer || worker && mine || s.admin))
        WorkQuality(
            order: o,
            worker: worker && mine,
            customer: customer,
            busy: busy,
            act: act,
            request: widget.request),
      if (st == 'pending')
        _PendingOffer(
            deadline: (o['expiresAtMs'] as num?)?.toInt(),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (worker) ...[
                    slider('Vuốt để nhận việc', () => act('accept')),
                    if (invited)
                      TextButton(
                          onPressed: busy ? null : decline,
                          child: const Text('Từ chối lời mời')),
                  ],
                  if (customer)
                    OutlinedButton(
                        onPressed: busy ? null : () => settle('cancel'),
                        child: const Text('Hủy đơn')),
                ])),
      if (mine && worker && st == 'accepted')
        slider('Vuốt khi bắt đầu di chuyển', () => act('enroute')),
      if (mine && worker && st == 'enroute')
        slider('Vuốt khi đã đến nơi', () => act('arrived')),
      if (mine && worker && st == 'arrived')
        slider('Vuốt để bắt đầu làm', () => act('working')),
      if (mine && worker && (st == 'working' || st == 'rework')) ...[
        Wrap(children: [
          TextButton.icon(
              onPressed: busy ? null : () => take(true),
              icon: const Icon(Icons.photo_camera),
              label: const Text('Chụp ảnh hoàn thành')),
          TextButton(
              onPressed: busy ? null : () => take(false),
              child: Text(localProof == null
                  ? 'Chọn ảnh có sẵn'
                  : 'Đã đính kèm · đổi ảnh'))
        ]),
        if (localProof != null)
          TextButton(
              onPressed: busy ? null : () => setState(() => localProof = null),
              child: const Text('Bỏ ảnh đính kèm')),
        if (records(o['tasks']).every((task) => task['done'] == true))
          slider(
              o['tasks'] == null
                  ? 'Vuốt khi hoàn tất công việc'
                  : 'Vuốt để gửi nghiệm thu',
              () => act('finish', {
                    if (o['qualityRevision'] != null)
                      'revision': o['qualityRevision'],
                    if (localProof != null) 'proof': localProof
                  }))
        else
          const Text('Đánh dấu đủ các hạng mục để gửi khách nghiệm thu.')
      ],
      if (st == 'awaitingPayment') ...[
        Text(
            'Cần thanh toán · ${money(o['total'])} · ${o['paymentMethod'] == 'bank' ? 'Chuyển khoản' : 'Tiền mặt'}'),
        if (customer && o['paymentMethod'] == 'bank') ...[
          OutlinedButton(
              onPressed: qr, child: const Text('Xem mã QR và tài khoản')),
          if (o['paymentStatus'] != 'reported')
            slider('Vuốt sau khi đã chuyển tiền', () => act('reportTransfer'))
          else
            const Text('Đang chờ quản lý đối chiếu sao kê.'),
          if (o['paymentNote'] != null) Text(o['paymentNote'])
        ],
        if (mine && worker && o['paymentMethod'] == 'cod')
          slider('Vuốt khi đã thu đủ tiền mặt', () => act('payCash')),
        if (s.admin && o['paymentStatus'] == 'reported')
          Wrap(children: [
            FilledButton(
                onPressed: busy ? null : () => settle('approveTransfer'),
                child: const Text('Xác nhận theo sao kê')),
            TextButton(
                onPressed: busy ? null : () => settle('rejectTransfer'),
                child: const Text('Chưa khớp'))
          ])
      ],
      if ((s.admin || worker && mine) && o['settlement'] != null) ...[
        Text(settlementLabels[o['settlement']] ?? ''),
        if (worker && o['settlement'] == 'owed')
          OutlinedButton(
              onPressed: busy ? null : () => settle('remit'),
              child: const Text('Báo đã nộp tiền cuối ca')),
        if (s.admin && o['settlement'] == 'submitted')
          Wrap(children: [
            FilledButton(
                onPressed: busy ? null : () => settle('receive'),
                child: const Text('Đã nhận tiền nộp')),
            TextButton(
                onPressed: busy ? null : () => settle('returnCash'),
                child: const Text('Chưa nhận đủ'))
          ])
      ],
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: const TextStyle(color: Colors.red))
    ]);
  }
}

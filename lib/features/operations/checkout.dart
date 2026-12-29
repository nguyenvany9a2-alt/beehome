import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'api.dart';
import 'maps.dart';
import '../advisor/advisor.dart' show taskList;

List<String> visitDates(String date, String cadence, int count) {
  final first = DateTime.parse('${date}T00:00:00Z');
  return List.generate(count, (i) {
    final month = first.month + i;
    final end = DateTime.utc(first.year, month + 1, 0).day;
    final day = cadence == 'monthly'
        ? DateTime.utc(first.year, month, first.day.clamp(1, end))
        : first.add(Duration(days: 7 * i));
    return day.toIso8601String().substring(0, 10);
  });
}

class BookingOptions extends StatefulWidget {
  const BookingOptions(
      {super.key,
      required this.store,
      required this.service,
      required this.address,
      required this.date,
      required this.time,
      required this.hours,
      this.request = operations,
      required this.total});
  final OperationRequest request;
  final BeeStore store;
  final RecordData service, address;
  final String date, time;
  final int hours;
  final num total;
  @override
  State<BookingOptions> createState() => _OptionsState();
}

class _OptionsState extends State<BookingOptions> {
  String method = 'cod', cadence = 'once';
  int visits = 1;
  final couponInput = TextEditingController();
  String? couponCode, couponError;
  num discount = 0;
  bool checkingCode = false;
  num get payable => widget.total - discount;
  bool get unapplied =>
      couponCode == null && couponInput.text.trim().isNotEmpty;

  @override
  void dispose() {
    couponInput.dispose();
    super.dispose();
  }

  Future<void> applyCode() async {
    if (checkingCode || sending || !unapplied) return;
    FocusScope.of(context).unfocus();
    setState(() {
      checkingCode = true;
      couponError = error = null;
    });
    try {
      final result = await widget.request('quoteCoupon', {
        'code': couponInput.text.trim().toUpperCase(),
        'service': widget.service['id'],
        'hours': widget.hours,
        'total': widget.total,
      });
      if (!mounted) return;
      final saved = result['discount'];
      if (result['couponCode'] is! String ||
          saved is! num ||
          saved <= 0 ||
          saved >= widget.total ||
          widget.total - saved != result['total']) {
        throw StateError('Giá đã thay đổi. Hãy chọn lại dịch vụ.');
      }
      setState(() {
        couponCode = result['couponCode'];
        discount = saved;
      });
    } catch (e) {
      if (mounted) setState(() => couponError = message(e));
    } finally {
      if (mounted) setState(() => checkingCode = false);
    }
  }

  void clearCode() => setState(() {
        couponInput.clear();
        discount = 0;
        couponCode = couponError = error = null;
      });

  Widget couponField() {
    if (couponCode != null) {
      return Container(
        decoration:
            BoxDecoration(color: leaf, borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(children: [
          const Icon(Icons.local_offer_outlined, color: forest, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(couponCode!,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Giảm ${money(discount)} mỗi buổi'),
              ])),
          IconButton(
              tooltip: 'Bỏ mã giảm giá',
              onPressed: sending ? null : clearCode,
              icon: const Icon(Icons.close)),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: TextField(
                controller: couponInput,
                enabled: !sending && !checkingCode,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                maxLength: 24,
                onSubmitted: (_) => applyCode(),
                onChanged: (_) => setState(() => couponError = null),
                decoration: const InputDecoration(
                    labelText: 'Mã giảm giá', counterText: ''))),
        const SizedBox(width: 8),
        OutlinedButton(
            onPressed: sending || checkingCode || !unapplied ? null : applyCode,
            child: const Text('Áp dụng')),
      ]),
      if (checkingCode)
        const LinearProgressIndicator()
      else if (unapplied)
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(couponError ?? 'Áp dụng mã trước khi đặt.',
              style: TextStyle(
                  color: couponError == null ? muted : danger, fontSize: 13)),
          TextButton(onPressed: clearCode, child: const Text('Bỏ mã')),
        ])
    ]);
  }

  List<String> get dates => visitDates(widget.date, cadence, visits);
  List<String> get scope {
    final tasks = taskList(widget.service['includes']).toSet();
    return tasks.isEmpty ? ['${widget.service['name']}'] : tasks.toList();
  }

  void repeat(String type, int count) {
    setState(() {
      cadence = type;
      visits = count;
      name = preferred = error = null;
    });
  }

  String? bank, preferred, name, error;
  bool sending = false;
  late final String nonce = requestId();
  late RecordData address = {...widget.address};
  String get location => [address['detail'], address['area']]
      .whereType<String>()
      .where((v) => v.isNotEmpty)
      .join(', ');
  late final Future<RecordData> banks = widget.request('banks');
  Future<void> selectWorker() async {
    if (latLng(address['point']) == null) {
      final p = await choosePoint(context, null);
      if (!mounted || p == null) return;
      try {
        await widget.store.saveAddress({...address, 'point': coordinates(p)});
      } catch (e) {
        if (mounted) setState(() => error = message(e));
        return;
      }
      if (!mounted) return;
      setState(() => address = {...address, 'point': coordinates(p)});
    }
    final selected = await showDialog<RecordData>(
        context: context,
        builder: (c) => Dialog(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Align(
                          alignment: Alignment.centerRight,
                          child:
                              CloseButton(onPressed: () => Navigator.pop(c))),
                      WorkerDirectory(
                          request: widget.request,
                          select: true,
                          criteria: {
                            'service': widget.service['id'],
                            'date': widget.date,
                            'time': widget.time,
                            'hours': widget.hours,
                            'cadence': cadence,
                            'visits': visits,
                            'point': address['point']
                          })
                    ])))));
    if (mounted && selected != null) {
      setState(() {
        preferred = selected['id'];
        name = selected['name'];
      });
    }
  }

  Future<void> book() async {
    if (sending || checkingCode || unapplied) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final r = await widget.request('book', {
        'requestKey': nonce,
        'scope': scope,
        'visits': visits,
        'cadence': cadence,
        'dates': dates,
        'seriesTotal': payable * visits,
        if (couponCode != null) ...{
          'couponCode': couponCode,
          'discount': discount,
          'payable': payable,
        },
        'service': widget.service['id'],
        'address': address['id'],
        'total': widget.total,
        'confirmedPoint': address['point'],
        'confirmedAddress': location,
        'date': widget.date,
        'time': widget.time,
        'hours': widget.hours,
        'method': method,
        'bank': bank,
        'preferred': preferred
      });
      if (mounted) {
        Navigator.pop(
            context,
            visits == 1
                ? r['id']
                : '${r['id']} và ${visits - 1} buổi tiếp theo');
      }
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
          scrollable: true,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          title: const Text('Xác nhận lịch đặt'),
          content: SizedBox(
              width: 500,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.service['name'],
                        style: Theme.of(c).textTheme.titleLarge),
                    Text(
                        '${widget.date} · ${widget.time} · ${widget.hours} giờ'),
                    Text(location),
                    const SizedBox(height: 8),
                    Text(scope.join(' • '),
                        style: const TextStyle(color: muted)),
                    const Divider(),
                    Wrap(spacing: 6, children: [
                      for (final e in const {
                        'once': 'Một lần',
                        'weekly': 'Hằng tuần',
                        'monthly': 'Hằng tháng'
                      }.entries)
                        ChoiceChip(
                            label: Text(e.value),
                            selected: cadence == e.key,
                            onSelected: sending
                                ? null
                                : (_) => repeat(e.key,
                                    e.key == 'once' ? 1 : visits.clamp(2, 4))),
                    ]),
                    if (visits > 1) ...[
                      Wrap(spacing: 6, children: [
                        for (int n = 2; n <= 4; n++)
                          ChoiceChip(
                              label: Text('$n buổi'),
                              selected: n == visits,
                              onSelected:
                                  sending ? null : (_) => repeat(cadence, n))
                      ]),
                      Text(dates
                          .map((day) => day.split('-').reversed.join('/'))
                          .join('  •  ')),
                      Text('Mỗi buổi có mã đơn và thanh toán riêng.'),
                    ],
                    const SizedBox(height: 8),
                    couponField(),
                    const SizedBox(height: 10),
                    if (discount > 0) ...[
                      Text('Tạm tính · ${money(widget.total * visits)}',
                          style: const TextStyle(color: muted)),
                      Text('Đã giảm · −${money(discount * visits)}',
                          style: const TextStyle(
                              color: forest, fontWeight: FontWeight.w600)),
                    ],
                    if (visits > 1) Text('$visits buổi × ${money(payable)}'),
                    Text('Tổng thanh toán · ${money(payable * visits)}',
                        style: Theme.of(c).textTheme.titleMedium),
                    const Divider(),
                    Text(name ??
                        'Bất kỳ người giúp việc phù hợp nào cũng có thể nhận.'),
                    Wrap(children: [
                      OutlinedButton.icon(
                          onPressed: sending ? null : selectWorker,
                          icon: const Icon(Icons.map_outlined),
                          label: const Text('Gợi ý người trên bản đồ')),
                      if (preferred != null)
                        TextButton(
                            onPressed: sending
                                ? null
                                : () => setState(() {
                                      preferred = null;
                                      name = null;
                                    }),
                            child: const Text('Bỏ lựa chọn'))
                    ]),
                    const Text(
                        'Sau 1 giờ kể từ lúc đặt, những buổi chưa có người nhận sẽ tự hủy.'),
                    const Divider(),
                    Wrap(spacing: 8, children: [
                      for (final e in {
                        'cod': 'Tiền mặt',
                        'bank': 'Chuyển khoản'
                      }.entries)
                        ChoiceChip(
                            label: Text(e.value),
                            selected: method == e.key,
                            onSelected: sending
                                ? null
                                : (_) => setState(() => method = e.key))
                    ]),
                    if (method == 'bank')
                      FutureBuilder<RecordData>(
                          future: banks,
                          builder: (c, s) {
                            if (s.hasError) return Text(message(s.error!));
                            if (!s.hasData) {
                              return const LinearProgressIndicator();
                            }
                            final list = records(s.data!['items']);
                            if (list.isEmpty) {
                              return const Text(
                                  'Quản lý chưa cấu hình tài khoản nhận chuyển khoản.');
                            }
                            return DropdownButtonFormField<String>(
                                initialValue: bank,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                    labelText: 'Tài khoản nhận'),
                                items: [
                                  for (final b in list)
                                    DropdownMenuItem(
                                        value: '${b['id']}',
                                        child: Text(
                                            '${b['bank']} · ${b['holder']} · …${b['last']}'))
                                ],
                                onChanged: sending
                                    ? null
                                    : (v) => setState(() => bank = v));
                          }),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    if (sending) const LinearProgressIndicator()
                  ])),
          actions: [
            TextButton(
                onPressed: sending ? null : () => Navigator.pop(c),
                child: const Text('Quay lại')),
            FilledButton(
                onPressed: sending ||
                        checkingCode ||
                        unapplied ||
                        method == 'bank' && bank == null
                    ? null
                    : book,
                child: const Text('Đặt dịch vụ'))
          ]);
}

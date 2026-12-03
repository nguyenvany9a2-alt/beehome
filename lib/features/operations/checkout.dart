import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'api.dart';
import 'maps.dart';

class BookingOptions extends StatefulWidget {
  const BookingOptions(
      {super.key,
      required this.store,
      required this.service,
      required this.address,
      required this.date,
      required this.time,
      required this.hours,
      required this.total});
  final BeeStore store;
  final RecordData service, address;
  final String date, time;
  final int hours;
  final num total;
  @override
  State<BookingOptions> createState() => _OptionsState();
}

class _OptionsState extends State<BookingOptions> {
  String method = 'cod';
  String? bank, preferred, name, error;
  bool sending = false;
  late final String nonce = requestId();
  late RecordData address = {...widget.address};
  late final Future<RecordData> banks = operations('banks');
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
                      WorkerDirectory(select: true, criteria: {
                        'service': widget.service['id'],
                        'date': widget.date,
                        'time': widget.time,
                        'hours': widget.hours,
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
    if (sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final r = await operations('book', {
        'requestKey': nonce,
        'service': widget.service['id'],
        'address': address['id'],
        'total': widget.total,
        'confirmedPoint': address['point'],
        'confirmedAddress': "${address['detail']}, ${address['area']}",
        'date': widget.date,
        'time': widget.time,
        'hours': widget.hours,
        'method': method,
        'bank': bank,
        'preferred': preferred
      });
      if (mounted) Navigator.pop(context, r['id']);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
          scrollable: true,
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
                    Text('${address['detail']}, ${address['area']}'),
                    Text('Tổng thanh toán · ${money(widget.total)}'),
                    const Divider(),
                    Text(name ??
                        'Bất kỳ người giúp việc phù hợp nào cũng có thể nhận.'),
                    Wrap(children: [
                      OutlinedButton.icon(
                          onPressed: sending ? null : selectWorker,
                          icon: const Icon(Icons.map_outlined),
                          label: const Text('Chọn người trên bản đồ')),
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
                        'Nếu sau 1 giờ kể từ lúc đặt vẫn chưa có người nhận, đơn tự hủy.'),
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
                onPressed:
                    sending || method == 'bank' && bank == null ? null : book,
                child: const Text('Đặt dịch vụ'))
          ]);
}

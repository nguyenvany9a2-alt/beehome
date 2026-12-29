import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/workspace_cards.dart';
import 'api.dart';

String _displayDay(String day) => day.split('-').reversed.join('/');

class CouponManager extends StatefulWidget {
  const CouponManager({super.key, required this.request});
  final OperationRequest request;

  @override
  State<CouponManager> createState() => _CouponManagerState();
}

class _CouponManagerState extends State<CouponManager> {
  late Future<RecordData> coupons = widget.request('listCoupons');
  String? updating;

  void refresh() {
    setState(() {
      coupons = widget.request('listCoupons');
    });
  }

  Future<void> create() async {
    final code = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _NewCoupon(request: widget.request));
    if (!mounted || code == null) return;
    refresh();
    feedback(context, 'Đã tạo mã $code.');
  }

  Future<void> toggle(String code, bool active) async {
    if (updating != null) return;
    setState(() => updating = code);
    try {
      await widget.request('setCouponActive', {'code': code, 'active': active});
      if (mounted) refresh();
    } catch (e) {
      if (mounted) feedback(context, message(e));
    } finally {
      if (mounted) setState(() => updating = null);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHeading('Mã giảm giá',
            description: 'Tạo mã để khách nhập ở bước xác nhận đặt lịch.',
            action: FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: const Text('Tạo mã'))),
        const SizedBox(height: 18),
        SectionCard('Danh sách mã',
            icon: Icons.local_offer_outlined,
            note:
                'Mỗi buổi áp dụng một mã. Tạm dừng mã chỉ ảnh hưởng đến các đơn đặt sau đó.',
            child: FutureBuilder<RecordData>(
                future: coupons,
                builder: (context, snapshot) {
                  final loading =
                      snapshot.connectionState != ConnectionState.done;
                  final items = records(snapshot.data?['items']);
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (loading)
                          const LinearProgressIndicator()
                        else if (snapshot.hasError)
                          Text(message(snapshot.error!),
                              style: const TextStyle(color: danger))
                        else if (items.isEmpty)
                          const Text('Chưa có mã giảm giá.'),
                        for (final item in items) ...[
                          _coupon(item, loading),
                          const Divider(height: 24),
                        ],
                        Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                                onPressed: loading ? null : refresh,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Làm mới'))),
                      ]);
                })),
      ]);

  Widget _coupon(RecordData item, bool loading) {
    final code = item['code'] as String;
    final expired = item['expired'] == true;
    final active = item['active'] == true && !expired;
    final reduction =
        item['type'] == 'percent' ? '${item['value']}%' : money(item['value']);
    final minimum = item['minimum'] as num;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: SelectableText(code,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.bold, color: forest))),
        IconButton(
            tooltip: 'Sao chép mã',
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: code));
                if (mounted) feedback(context, 'Đã sao chép $code.');
              } catch (_) {
                if (mounted) {
                  feedback(context, 'Hãy chọn phần chữ của mã để sao chép.');
                }
              }
            },
            icon: const Icon(Icons.copy_outlined, size: 19)),
        Switch(
            value: active,
            onChanged: expired || loading || updating != null
                ? null
                : (v) => toggle(code, v)),
      ]),
      Text(
          'Giảm $reduction${minimum > 0 ? ' cho đơn từ ${money(minimum)}' : ' mỗi buổi'}',
          style: const TextStyle(fontWeight: FontWeight.w600)),
      Text(
          '${expired ? 'Đã hết hạn' : active ? 'Đang áp dụng' : 'Tạm dừng'} · Hạn ${_displayDay(item['until'])}',
          style: TextStyle(color: active ? forest : muted)),
      if (updating == code) const LinearProgressIndicator(),
    ]);
  }
}

class _NewCoupon extends StatefulWidget {
  const _NewCoupon({required this.request});
  final OperationRequest request;

  @override
  State<_NewCoupon> createState() => _NewCouponState();
}

class _NewCouponState extends State<_NewCoupon> {
  final code = TextEditingController();
  final value = TextEditingController();
  final minimum = TextEditingController();
  String type = 'percent';
  String? error;
  bool busy = false;
  DateTime get today {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    return DateTime(now.year, now.month, now.day);
  }

  late DateTime until = today.add(const Duration(days: 30));
  String get endDay => until.toIso8601String().substring(0, 10);

  @override
  void dispose() {
    code.dispose();
    value.dispose();
    minimum.dispose();
    super.dispose();
  }

  Future<void> chooseEnd() async {
    final start = today;
    final picked = await showDatePicker(
        context: context,
        initialDate: until.isBefore(start) ? start : until,
        firstDate: start,
        lastDate: DateTime(9999, 12, 31),
        helpText: 'Hạn sử dụng');
    if (mounted && picked != null) setState(() => until = picked);
  }

  Future<void> submit() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.request('createCoupon', {
        'code': code.text.trim().toUpperCase(),
        'type': type,
        'value': int.tryParse(value.text),
        'minimum': minimum.text.isEmpty ? 0 : int.parse(minimum.text),
        'until': endDay,
      });
      if (mounted) Navigator.pop(context, result['code'] as String);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Tạo mã giảm giá'),
          scrollable: true,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          content: SizedBox(
              width: 410,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                        controller: code,
                        enabled: !busy,
                        maxLength: 24,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                            labelText: 'Mã giảm giá', hintText: 'Ví dụ BEE15')),
                    Wrap(spacing: 8, children: [
                      for (final item in const {
                        'percent': 'Phần trăm',
                        'fixed': 'Số tiền'
                      }.entries)
                        ChoiceChip(
                            label: Text(item.value),
                            selected: type == item.key,
                            onSelected: busy
                                ? null
                                : (_) => setState(() {
                                      if (type != item.key) value.clear();
                                      type = item.key;
                                      error = null;
                                    })),
                    ]),
                    const SizedBox(height: 14),
                    TextField(
                        controller: value,
                        enabled: !busy,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        keyboardType: TextInputType.number,
                        maxLength: 10,
                        decoration: InputDecoration(
                            labelText: type == 'percent'
                                ? 'Mức giảm (%)'
                                : 'Số tiền giảm (đ)',
                            hintText:
                                type == 'percent' ? '1 đến 99' : 'Ví dụ 30000',
                            counterText: '')),
                    const SizedBox(height: 14),
                    TextField(
                        controller: minimum,
                        enabled: !busy,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Giá tối thiểu mỗi buổi (đ)',
                            hintText: '0',
                            counterText: '')),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: busy ? null : chooseEnd,
                        icon: const Icon(Icons.event_outlined),
                        label: Text('Đến hết ${_displayDay(endDay)}')),
                    const Text(
                        'Hạn tính theo ngày đặt lịch tại Việt Nam. Khách có thể dùng lại mã khi còn hiệu lực.',
                        style: TextStyle(color: muted, fontSize: 13)),
                    if (error != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(error!,
                              style: const TextStyle(color: danger))),
                    if (busy) const LinearProgressIndicator(),
                  ])),
          actions: [
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Hủy')),
            FilledButton(
                onPressed: busy ? null : submit, child: const Text('Tạo mã')),
          ]);
}

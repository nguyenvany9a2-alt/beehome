import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/common.dart';
import '../../widgets/workspace_cards.dart';
import 'api.dart';
import 'application.dart';
import 'operations_reports.dart';

class OperationsPanel extends StatefulWidget {
  const OperationsPanel(
      {super.key,
      required this.store,
      required this.view,
      this.worker,
      this.request = operations,
      this.onStaff,
      this.onOrders,
      this.onCases,
      this.onServices});
  final BeeStore store;
  final String view;
  final String? worker;
  final OperationRequest request;
  final VoidCallback? onStaff, onOrders, onCases, onServices;
  @override
  State<OperationsPanel> createState() => _OpsState();
}

class _OpsState extends State<OperationsPanel> {
  String period = '';
  late Future<RecordData> future = load();
  Future<RecordData> load() => switch (widget.view) {
        'staff' => widget.request('applicationList'),
        'myStats' => widget.request(
            'workerDetails', {if (widget.worker != null) 'uid': widget.worker}),
        _ => widget.request('stats', {'period': period}),
      };
  void refresh() => setState(() => future = load());

  Future<void> inspect(RecordData worker) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (c) => Scaffold(
            backgroundColor: const Color(0xFFF4F3EB),
            appBar: AppBar(
                title: Text('${worker['name'] ?? 'Hồ sơ'}'),
                backgroundColor: cream,
                foregroundColor: ink),
            body: SafeArea(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 20, 14, 36),
                    child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 920),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  WorkerApplication(
                                      store: widget.store,
                                      worker: worker['id'],
                                      request: widget.request),
                                  const SizedBox(height: 14),
                                  Material(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      child: ExpansionTile(
                                          title: const Text(
                                              'Thống kê và đánh giá trước khi xét thưởng'),
                                          childrenPadding:
                                              const EdgeInsets.all(12),
                                          children: [
                                            OperationsPanel(
                                                store: widget.store,
                                                view: 'myStats',
                                                worker: worker['id'],
                                                request: widget.request),
                                          ])),
                                ]))))))));
    if (mounted) refresh();
  }

  Future<void> chooseMonth() async {
    final current = DateTime.tryParse('$period-01') ?? DateTime.now();
    int year = current.year;
    final result = await showDialog<String>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    scrollable: true,
                    title: const Text('Chọn tháng thống kê'),
                    content: SizedBox(
                        width: 340,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                    tooltip: 'Năm trước',
                                    onPressed: year > 2020
                                        ? () => update(() => year--)
                                        : null,
                                    icon: const Icon(Icons.chevron_left)),
                                Text('$year',
                                    style: Theme.of(c).textTheme.titleLarge),
                                IconButton(
                                    tooltip: 'Năm sau',
                                    onPressed: year < 2100
                                        ? () => update(() => year++)
                                        : null,
                                    icon: const Icon(Icons.chevron_right)),
                              ]),
                          Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 6,
                              runSpacing: 3,
                              children: [
                                for (int m = 1; m <= 12; m++)
                                  TextButton(
                                      onPressed: () => Navigator.pop(c,
                                          '$year-${m.toString().padLeft(2, '0')}'),
                                      child: Text('Tháng $m')),
                              ])
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Đóng'))
                    ])));
    if (mounted && result != null) {
      setState(() {
        period = result;
        future = load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final staff = widget.view == 'staff', worker = widget.view == 'myStats';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeading(
          staff
              ? 'Duyệt hồ sơ người giúp việc'
              : worker
                  ? (widget.worker == null
                      ? 'Thống kê của tôi'
                      : 'Thống kê người giúp việc')
                  : 'Tổng quan vận hành',
          description: staff
              ? 'Xem minh chứng, phản hồi hồ sơ và trao đổi mức lương tháng.'
              : worker
                  ? 'Hoạt động, đánh giá và các khoản cần đối soát.'
                  : 'Theo dõi đơn dịch vụ, thanh toán và các việc đang chờ xử lý.',
          action: IconButton(
              tooltip: 'Làm mới',
              onPressed: refresh,
              icon: const Icon(Icons.refresh))),
      const SizedBox(height: 14),
      if (!staff && !worker) ...[
        Wrap(spacing: 8, runSpacing: 4, children: [
          ChoiceChip(
              selected: period.isEmpty,
              label: const Text('Toàn thời gian'),
              onSelected: (_) => setState(() {
                    period = '';
                    future = load();
                  })),
          ActionChip(
              avatar: const Icon(Icons.calendar_month_outlined, size: 18),
              label: Text(period.isEmpty
                  ? 'Chọn tháng'
                  : 'Tháng ${period.substring(5)}/${period.substring(0, 4)}'),
              onPressed: chooseMonth),
        ]),
        const SizedBox(height: 14),
      ],
      FutureBuilder<RecordData>(
          future: future,
          builder: (c, s) {
            if (s.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (s.hasError) {
              return EmptyView('Chưa tải được dữ liệu', message(s.error!),
                  action: TextButton(
                      onPressed: refresh, child: const Text('Thử lại')));
            }
            final d = s.data ?? {};
            if (staff) {
              return _ApplicationQueue(
                  items: records(d['items']), inspect: inspect);
            }
            if (worker) return WorkerReport(data: d);
            return AdminReport(
                data: d,
                onStaff: widget.onStaff,
                onOrders: widget.onOrders,
                onCases: widget.onCases,
                onServices: widget.onServices);
          }),
    ]);
  }
}

class _ApplicationQueue extends StatefulWidget {
  const _ApplicationQueue({required this.items, required this.inspect});
  final List<RecordData> items;
  final ValueChanged<RecordData> inspect;
  @override
  State<_ApplicationQueue> createState() => _ApplicationQueueState();
}

class _ApplicationQueueState extends State<_ApplicationQueue> {
  String query = '', filter = 'all';
  bool needsAction(RecordData r) =>
      ['submitted', 'countered'].contains(r['stage']);
  @override
  Widget build(BuildContext context) {
    final queue = widget.items.where(needsAction).length;
    final visible = widget.items
        .where((r) =>
            (filter == 'all' ||
                (filter == 'action' ? needsAction(r) : r['stage'] == filter)) &&
            folded('${r['name'] ?? ''}').contains(query))
        .toList()
      ..sort((a, b) {
        if (needsAction(a) != needsAction(b)) return needsAction(a) ? -1 : 1;
        return (b['updated'] as num? ?? 0).compareTo(a['updated'] as num? ?? 0);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
          decoration: const InputDecoration(
              labelText: 'Tìm tên người nộp hồ sơ',
              prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => query = folded(v.trim()))),
      const SizedBox(height: 10),
      Wrap(spacing: 7, runSpacing: 4, children: [
        for (final (key, label) in [
          ('all', 'Tất cả'),
          ('action', 'Cần xử lý ($queue)'),
          ('offered', 'Chờ phản hồi lương'),
          ('changes', 'Cần bổ sung'),
          ('approved', 'Đã chốt lương')
        ])
          ChoiceChip(
              selected: filter == key,
              label: Text(label),
              onSelected: (_) => setState(() => filter = key)),
      ]),
      const SizedBox(height: 14),
      if (visible.isEmpty)
        const EmptyView('Chưa có hồ sơ trong danh sách này',
            'Hồ sơ xuất hiện sau khi người giúp việc gửi quản lý. Bạn cũng có thể đổi bộ lọc.',
            icon: Icons.folder_open_outlined)
      else
        for (final p in visible)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: line)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                      onTap: () => widget.inspect(p),
                      child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            const Icon(Icons.folder_shared_outlined,
                                color: forest),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('${p['name'] ?? ''}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 5),
                                  Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Tag(
                                            stages[p['stage']] ??
                                                'Đang cập nhật',
                                            color: needsAction(p)
                                                ? const Color(0xFF865610)
                                                : forest),
                                        if ((p['updated'] as num? ?? 0) > 0)
                                          Text(dateLabel(p['updated']),
                                              style: const TextStyle(
                                                  fontSize: 13, color: muted)),
                                      ]),
                                ])),
                            const Icon(Icons.chevron_right, color: muted),
                          ]))))),
    ]);
  }
}

class ComposeNotice extends StatefulWidget {
  const ComposeNotice({super.key, required this.store});
  final BeeStore store;
  @override
  State<ComposeNotice> createState() => _ComposeState();
}

class _ComposeState extends State<ComposeNotice> {
  String group = 'all', title = '', body = '', nonce = requestId();
  String? uid, error;
  bool busy = false;
  int sent = 0;
  @override
  Widget build(BuildContext c) => ExpansionTile(
          title: const Text('Tạo thông báo'),
          leading: const Icon(Icons.campaign_outlined),
          children: [
            Column(
                key: ValueKey(sent),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                      initialValue: group,
                      items: [
                        for (final e in {
                          'all': 'Toàn hệ thống',
                          'worker': 'Tất cả người giúp việc',
                          'customer': 'Tất cả khách hàng',
                          'one': 'Một tài khoản'
                        }.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value))
                      ],
                      onChanged: busy
                          ? null
                          : (v) => setState(() => group = v ?? 'all')),
                  if (group == 'one')
                    DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: uid,
                        decoration:
                            const InputDecoration(labelText: 'Chọn người nhận'),
                        items: [
                          for (final u in widget.store
                              .rows('users')
                              .where((u) => u['status'] == 'active'))
                            DropdownMenuItem(
                                value: '${u['id']}',
                                child: Text('${u['name']} · ${u['email']}'))
                        ],
                        onChanged:
                            busy ? null : (v) => setState(() => uid = v)),
                  TextField(
                      maxLength: 100,
                      enabled: !busy,
                      decoration: const InputDecoration(labelText: 'Tiêu đề'),
                      onChanged: (v) => title = v),
                  TextField(
                      maxLines: 3,
                      maxLength: 1500,
                      enabled: !busy,
                      decoration: const InputDecoration(labelText: 'Nội dung'),
                      onChanged: (v) => body = v),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final yes = await showDialog<bool>(
                                  context: c,
                                  builder: (cx) => AlertDialog(
                                          title: const Text('Gửi thông báo?'),
                                          content: Text(title),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(cx, false),
                                                child: const Text('Quay lại')),
                                            FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(cx, true),
                                                child: const Text('Gửi'))
                                          ]));
                              if (yes != true || !mounted) return;
                              setState(() {
                                busy = true;
                                error = null;
                              });
                              try {
                                await operations('announce', {
                                  'audience': group,
                                  'uid': uid,
                                  'title': title,
                                  'body': body,
                                  'requestKey': nonce
                                });
                                if (mounted && c.mounted) {
                                  feedback(c, 'Đã tiếp nhận thông báo.');
                                  setState(() {
                                    title = '';
                                    body = '';
                                    nonce = requestId();
                                    sent++;
                                  });
                                }
                              } catch (e) {
                                if (mounted) setState(() => error = message(e));
                              } finally {
                                if (mounted) setState(() => busy = false);
                              }
                            },
                      child: const Text('Gửi thông báo'))
                ])
          ]);
}

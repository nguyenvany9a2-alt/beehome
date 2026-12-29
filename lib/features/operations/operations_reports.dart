import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/workspace_cards.dart';
import 'api.dart';
import 'report_charts.dart';
import 'order_progress.dart' show progressLabels;

class _ValueRow extends StatelessWidget {
  const _ValueRow(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(label),
            Text(value,
                style: const TextStyle(
                    color: forest, fontWeight: FontWeight.w700)),
          ]));
}

class _Ranking extends StatelessWidget {
  const _Ranking(this.counts);
  final Map counts;
  @override
  Widget build(BuildContext context) {
    final rows = counts.entries
        .where((e) => e.value is num && e.value > 0)
        .toList()
      ..sort((a, b) => (b.value as num).compareTo(a.value as num));
    if (rows.isEmpty) {
      return const Text('Chưa có đơn trong kỳ này.',
          style: TextStyle(color: muted));
    }
    final total = rows.fold<num>(0, (a, e) => a + (e.value as num));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in rows)
        Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Column(children: [
              Row(children: [
                Expanded(child: Text('${e.key}')),
                const SizedBox(width: 8),
                Text('${e.value}',
                    style: const TextStyle(fontWeight: FontWeight.bold))
              ]),
              const SizedBox(height: 5),
              LinearProgressIndicator(
                  value: (e.value as num) / total,
                  minHeight: 6,
                  backgroundColor: leaf,
                  color: forest,
                  borderRadius: BorderRadius.circular(4)),
            ])),
    ]);
  }
}

class WorkerReport extends StatelessWidget {
  const WorkerReport({super.key, required this.data});
  final RecordData data;
  @override
  Widget build(BuildContext context) {
    final d = data,
        count = d['ratingCount'] as num? ?? 0,
        history = records(d['history'])
          ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    final reviews = records(d['reviews'])
      ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AdaptiveTiles(minWidth: 190, children: [
        MetricCard(
            'Công việc đã nhận', '${d['jobs'] ?? 0}', Icons.work_outline),
        MetricCard(
            'Công việc hoàn thành', '${d['completed'] ?? 0}', Icons.task_alt,
            featured: true),
        MetricCard('Thời gian ghi nhận', workDuration(d['hours'] as num?),
            Icons.schedule),
        MetricCard(
            'Điểm từ khách hàng',
            count == 0
                ? 'Chưa có'
                : '${(d['rating'] as num).toStringAsFixed(1)}/5',
            Icons.star_outline),
      ]),
      if ((d['missingTimes'] as num? ?? 0) > 0)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                '${d['missingTimes']} đơn hoàn thành thiếu mốc bắt đầu hoặc kết thúc, nên chưa được cộng giờ.',
                style: const TextStyle(color: muted))),
      const SizedBox(height: 14),
      AdaptiveTiles(minWidth: 310, maxColumns: 2, children: [
        SectionCard('Lương và thưởng',
            icon: Icons.account_balance_wallet_outlined,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ValueRow('Lương tháng đã chốt',
                      d['salary'] is num ? money(d['salary']) : 'Chưa chốt'),
                  if (records(d['bonuses']).isEmpty)
                    const Text('Chưa có khoản thưởng được ghi nhận.',
                        style: TextStyle(color: muted)),
                  for (final b in records(d['bonuses']))
                    _ValueRow(
                        [
                          'Thưởng ${b['period']}',
                          if ('${b['note'] ?? ''}'.isNotEmpty) b['note']
                        ].join(' · '),
                        money(b['amount'] ?? 0)),
                ])),
        SectionCard('Tiền mặt thu hộ',
            icon: Icons.payments_outlined,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ValueRow('Còn phải nộp', money(d['cashOwed'] ?? 0)),
                  const Divider(),
                  _ValueRow('Đã báo nộp, chờ xác nhận',
                      money(d['cashSubmitted'] ?? 0)),
                ])),
      ]),
      const SizedBox(height: 14),
      SectionCard('Lịch sử công việc',
          icon: Icons.history,
          child: history.isEmpty
              ? const Text('Chưa có công việc đã nhận.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      for (final h in history)
                        _ValueRow(
                            '${h['name'] ?? ''}',
                            [
                              shortDay(h['date']),
                              progressLabels[h['status']] ??
                                  '${h['status'] ?? ''}'
                            ].where((s) => s.isNotEmpty).join(' · ')),
                    ])),
      const SizedBox(height: 14),
      SectionCard('Chi tiết đánh giá',
          icon: Icons.rate_review_outlined,
          note: count > 0 ? '$count lượt đánh giá' : null,
          child: reviews.isEmpty
              ? const Text('Chưa có nhận xét để hiển thị.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final r in reviews)
                    ReviewLine(
                        stars: r['stars'] as num? ?? 0,
                        date: '${r['date'] ?? ''}',
                        comment: '${r['comment'] ?? ''}'),
                ])),
    ]);
  }
}

class AdminReport extends StatelessWidget {
  const AdminReport(
      {super.key,
      required this.data,
      this.onStaff,
      this.onOrders,
      this.onCases,
      this.onServices});
  final RecordData data;
  final VoidCallback? onStaff, onOrders, onCases, onServices;
  @override
  Widget build(BuildContext context) {
    final d = data,
        status = (d['statuses'] as Map? ?? {}),
        n = status.values.whereType<num>().fold<num>(0, (a, b) => a + b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AdaptiveTiles(minWidth: 190, children: [
        MetricCard('Đơn trong kỳ', '$n', Icons.receipt_long_outlined,
            featured: true),
        MetricCard(
            'Đơn hoàn thành', '${status['completed'] ?? 0}', Icons.task_alt),
        MetricCard(
            'Tiền khách đã thanh toán',
            money((d['cash'] ?? 0) + (d['bank'] ?? 0)),
            Icons.payments_outlined),
        MetricCard('Thời gian làm trong kỳ', workDuration(d['hours'] as num?),
            Icons.schedule),
      ]),
      const SizedBox(height: 14),
      RevenueChart(values: Map<String, num>.from(d['revenue'] as Map? ?? {})),
      const SizedBox(height: 14),
      AdaptiveTiles(minWidth: 325, maxColumns: 2, children: [
        SectionCard('Trạng thái đơn trong kỳ',
            icon: Icons.donut_small, child: OrderBreakdown(counts: status)),
        SectionCard('Việc cần xử lý hiện tại',
            icon: Icons.inbox_outlined,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ValueRow('Hồ sơ chờ quản lý', '${d['pending'] ?? 0}'),
                  if (onStaff != null)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: onStaff,
                            child: const Text('Mở danh sách duyệt'))),
                  const Divider(),
                  _ValueRow(
                      'Đơn có phản ánh cần xử lý', '${d['openCases'] ?? 0}'),
                  if (onCases != null)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: onCases,
                            child: const Text('Xem phản ánh'))),
                  _ValueRow(
                      'Chờ khách nghiệm thu', '${d['awaitingChecks'] ?? 0}'),
                  _ValueRow('Yêu cầu làm lại', '${d['reworking'] ?? 0}'),
                  _ValueRow('Chuyển khoản chờ xác minh',
                      '${d['awaitingTransfer'] ?? 0}'),
                  if (onOrders != null)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: onOrders,
                            child: const Text('Mở quản lý đơn hàng'))),
                ])),
        SectionCard('Đối soát trong kỳ',
            icon: Icons.account_balance_outlined,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ValueRow('Tiền mặt khách đã trả', money(d['cash'] ?? 0)),
                  _ValueRow('Chuyển khoản đã xác nhận', money(d['bank'] ?? 0)),
                  const Divider(),
                  _ValueRow('Tiền mặt đã bàn giao', money(d['deposited'] ?? 0)),
                  _ValueRow(
                      'Tiền mặt chờ bàn giao', money(d['outstanding'] ?? 0)),
                  _ValueRow('Thưởng ghi nhận trong kỳ', money(d['bonus'] ?? 0)),
                ])),
        SectionCard('Lượt đặt theo dịch vụ',
            icon: Icons.bar_chart,
            child: _Ranking(d['services'] as Map? ?? {})),
        SectionCard('Nguồn lực hiện tại',
            icon: Icons.groups_outlined,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ValueRow('Khách hàng', '${d['customers'] ?? 0}'),
                  _ValueRow('Người giúp việc', '${d['workers'] ?? 0}'),
                  _ValueRow('Dịch vụ đang mở', '${d['activeServices'] ?? 0}'),
                  _ValueRow(
                      'Tổng lương tháng đã chốt', money(d['salary'] ?? 0)),
                  if (onServices != null)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: onServices,
                            child: const Text('Quản lý danh mục dịch vụ'))),
                ])),
        SectionCard('Đánh giá trong kỳ',
            icon: Icons.star_outline,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ((d['reviews'] ?? 0) == 0)
                const Text('Chưa có đánh giá trong kỳ này.')
              else ...[
                RatingStars(d['avg'] ?? 0),
                const SizedBox(height: 5),
                Text(
                    '${(d['avg'] as num).toStringAsFixed(1)}/5 · ${d['reviews']} lượt đánh giá'),
              ]
            ])),
      ]),
    ]);
  }
}

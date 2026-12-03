import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/common.dart';
import '../../widgets/workspace_cards.dart';

String reviewOrderLabel(RecordData order) {
  final id = '${order['id'] ?? ''}';
  return [
    if ('${order['date'] ?? ''}'.isNotEmpty) shortDay(order['date']),
    if (id.startsWith('BH')) id
  ].join(' · ');
}

class CustomerReviews extends StatefulWidget {
  const CustomerReviews(
      {super.key,
      required this.orders,
      required this.reviews,
      required this.write});
  final List<RecordData> orders;
  final Map<String, RecordData> reviews;
  final ValueChanged<RecordData> write;
  @override
  State<CustomerReviews> createState() => _CustomerReviewsState();
}

class _CustomerReviewsState extends State<CustomerReviews> {
  String filter = 'all';
  @override
  Widget build(BuildContext context) {
    final orders = [...widget.orders]..sort((a, b) {
        final doneA = widget.reviews.containsKey(a['id']),
            doneB = widget.reviews.containsKey(b['id']);
        if (doneA != doneB) return doneA ? 1 : -1;
        return '${b['date'] ?? ''} ${b['time'] ?? ''}'
            .compareTo('${a['date'] ?? ''} ${a['time'] ?? ''}');
      });
    final sent =
        orders.where((o) => widget.reviews.containsKey(o['id'])).length;
    final visible = orders.where((o) =>
        filter == 'all' ||
        (filter == 'sent') == widget.reviews.containsKey(o['id']));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const PageHeading('Đánh giá của tôi',
          description:
              'Xem lại trải nghiệm và gửi nhận xét cho những công việc đã hoàn thành.'),
      const SizedBox(height: 16),
      if (orders.isEmpty)
        const EmptyView('Chưa có đơn để đánh giá',
            'Bạn có thể đánh giá sau khi công việc hoàn thành.',
            icon: Icons.rate_review_outlined)
      else ...[
        Wrap(spacing: 8, runSpacing: 5, children: [
          for (final (key, label) in [
            ('all', 'Tất cả (${orders.length})'),
            ('pending', 'Chờ đánh giá (${orders.length - sent})'),
            ('sent', 'Đã gửi ($sent)')
          ])
            ChoiceChip(
                label: Text(label),
                selected: filter == key,
                onSelected: (_) => setState(() => filter = key)),
        ]),
        const SizedBox(height: 14),
        if (visible.isEmpty)
          EmptyView(
              filter == 'pending'
                  ? 'Bạn đã đánh giá hết các đơn'
                  : 'Chưa có đánh giá đã gửi',
              filter == 'pending'
                  ? 'Các nhận xét đã gửi nằm trong mục Đã gửi.'
                  : 'Các công việc đã hoàn thành nằm trong mục Chờ đánh giá.',
              icon: Icons.rate_review_outlined),
        if (visible.isNotEmpty)
          AdaptiveTiles(minWidth: 360, maxColumns: 2, children: [
            for (final o in visible)
              _ReviewCard(
                key: ValueKey(o['id']),
                order: o,
                review: widget.reviews[o['id']],
                write: () => widget.write(o),
              ),
          ]),
      ],
    ]);
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard(
      {super.key,
      required this.order,
      required this.review,
      required this.write});
  final RecordData order;
  final RecordData? review;
  final VoidCallback write;
  @override
  Widget build(BuildContext context) {
    final r = review,
        person = '${order['workerName'] ?? ''}'.trim(),
        meta = reviewOrderLabel(order);
    return SectionCard('${order['serviceName'] ?? 'Dịch vụ tại nhà'}',
        icon: Icons.home_repair_service_outlined,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (person.isNotEmpty)
                  Text(person,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                if (meta.isNotEmpty)
                  Text(meta,
                      style: const TextStyle(color: muted, fontSize: 13)),
              ]),
          const SizedBox(height: 9),
          const Divider(),
          const SizedBox(height: 6),
          if (r == null)
            FilledButton.tonalIcon(
                onPressed: write,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Chia sẻ đánh giá'))
          else
            ReviewLine(
                stars: r['stars'] as num? ?? 0,
                date: '${r['createdAt'] ?? ''}',
                comment: '${r['comment'] ?? ''}'),
        ]));
  }
}

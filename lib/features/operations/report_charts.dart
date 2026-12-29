import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../widgets/workspace_cards.dart';
import 'order_progress.dart' show progressLabels;

class RevenueChart extends StatefulWidget {
  const RevenueChart({super.key, required this.values});
  final Map<String, num> values;
  @override
  State<RevenueChart> createState() => _RevenueState();
}

class _RevenueState extends State<RevenueChart> {
  String? selection;
  @override
  Widget build(BuildContext context) {
    final dates = widget.values.keys.toList()..sort();
    final daily = dates.isNotEmpty && dates.first.length == 10;
    final key =
        widget.values.containsKey(selection) ? selection : dates.lastOrNull;
    final index = key == null ? 0 : dates.indexOf(key);
    final values = [for (final day in dates) widget.values[day]!.toDouble()];
    String label(String stamp) => stamp.split('-').reversed.join('/');
    return SectionCard(daily ? 'Doanh thu theo ngày' : 'Doanh thu theo tháng',
        icon: Icons.show_chart_rounded,
        note: dates.isEmpty
            ? null
            : 'Các kỳ có phát sinh thanh toán · Chạm vào điểm để xem số tiền.',
        child: key == null
            ? const Text('Chưa ghi nhận khoản thanh toán trong kỳ.')
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(money(widget.values[key]!),
                          style: Theme.of(context).textTheme.headlineSmall),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            tooltip: 'Mốc trước',
                            onPressed: index == 0
                                ? null
                                : () => setState(
                                    () => selection = dates[index - 1]),
                            icon: const Icon(Icons.chevron_left)),
                        Text(label(key)),
                        IconButton(
                            tooltip: 'Mốc sau',
                            onPressed: index == dates.length - 1
                                ? null
                                : () => setState(
                                    () => selection = dates[index + 1]),
                            icon: const Icon(Icons.chevron_right)),
                      ]),
                    ]),
                Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                    child: LayoutBuilder(builder: (context, b) {
                      void select(double x) {
                        final i = (x / b.maxWidth * (dates.length - 1))
                            .round()
                            .clamp(0, dates.length - 1);
                        setState(() => selection = dates[i]);
                      }

                      return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => select(d.localPosition.dx),
                          onHorizontalDragUpdate: (d) =>
                              select(d.localPosition.dx),
                          child: CustomPaint(
                              size: Size(b.maxWidth, 128),
                              painter: _Trend(values, index)));
                    })),
                Row(
                    mainAxisAlignment: dates.length == 1
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.spaceBetween,
                    children: [
                      Text(label(dates.first),
                          style: const TextStyle(fontSize: 12, color: muted)),
                      if (dates.length > 1)
                        Text(label(dates.last),
                            style: const TextStyle(fontSize: 12, color: muted)),
                    ])
              ]));
  }
}

class _Trend extends CustomPainter {
  _Trend(this.values, this.selected);
  final List<double> values;
  final int selected;
  @override
  void paint(Canvas canvas, Size size) {
    final max = math.max(1.0, values.reduce(math.max));
    final grid = Paint()..color = line;
    for (int i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = [
      for (int i = 0; i < values.length; i++)
        Offset(
            values.length == 1
                ? size.width / 2
                : size.width * i / (values.length - 1),
            size.height * (1 - values[i] / max))
    ];
    if (points.length > 1) {
      final fill = Path()
        ..addPolygon([
          ...points,
          Offset(size.width, size.height),
          Offset(0, size.height)
        ], true);
      canvas.drawPath(
          fill,
          Paint()
            ..shader = const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x664B9274), Color(0x0559A07E)])
                .createShader(Offset.zero & size));
      canvas.drawPath(
          Path()..addPolygon(points, false),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = forest
            ..strokeJoin = StrokeJoin.round);
    }
    for (final p in points) {
      canvas.drawCircle(p, 3, Paint()..color = forest);
    }
    canvas.drawCircle(points[selected], 7, Paint()..color = forest);
    canvas.drawCircle(points[selected], 4, Paint()..color = honey);
  }

  @override
  bool shouldRepaint(_Trend old) =>
      old.selected != selected || old.values != values;
}

const _colors = <String, Color>{
  'completed': forest,
  'pending': honey,
  'accepted': Color(0xff377bb5),
  'working': Color(0xff60a797),
  'checking': Color(0xffa48ccd),
  'rework': Color(0xffd77c44),
  'awaitingPayment': Color(0xffa77923),
  'cancelled': danger,
  'enroute': Color(0xff477680),
  'arrived': Color(0xff74745b),
};

class OrderBreakdown extends StatelessWidget {
  const OrderBreakdown({super.key, required this.counts});
  final Map counts;
  @override
  Widget build(BuildContext context) {
    final rows =
        counts.entries.where((e) => e.value is num && e.value > 0).toList();
    final total = rows.fold<num>(0, (n, e) => n + e.value);
    if (total == 0) return const Text('Chưa có đơn trong kỳ này.');
    return Column(children: [
      SizedBox.square(
          dimension: 132,
          child: CustomPaint(
              painter: _Ring(rows, total),
              child: Center(
                  child: Text('$total đơn',
                      style: Theme.of(context).textTheme.titleMedium)))),
      const SizedBox(height: 12),
      for (final e in rows)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(Icons.circle, size: 10, color: _colors[e.key] ?? muted),
              const SizedBox(width: 8),
              Expanded(child: Text(progressLabels[e.key] ?? '${e.key}')),
              Text('${e.value}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ]))
    ]);
  }
}

class _Ring extends CustomPainter {
  _Ring(this.rows, this.total);
  final List<MapEntry> rows;
  final num total;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 17;
    final rect = (Offset.zero & size).deflate(10);
    var start = -math.pi / 2;
    for (final row in rows) {
      final sweep = math.pi * 2 * (row.value as num) / total;
      canvas.drawArc(
          rect, start, sweep, false, pen..color = _colors[row.key] ?? muted);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.rows != rows;
}

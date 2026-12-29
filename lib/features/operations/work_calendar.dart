import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/common.dart';
import '../../widgets/workspace_cards.dart';
import 'api.dart';

int? _minutes(dynamic time) {
  final stamp = DateTime.tryParse('2000-01-01T${time}Z');
  return stamp == null ? null : stamp.hour * 60 + stamp.minute;
}

String _clock(int n) =>
    '${(n ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}';

List<String> availableWindows(
    RecordData form, DateTime day, List<RecordData> jobs) {
  final date = day.toIso8601String().substring(0, 10);
  if (!(form['days'] as List? ?? []).contains(day.weekday) ||
      (form['daysOff'] as List? ?? []).contains(date)) {
    return [];
  }
  final slots = <(int, int)>[];
  for (final job in jobs) {
    if (job['date'] != date ||
        ['cancelled', 'pending'].contains(job['status'])) {
      continue;
    }
    final start = _minutes(job['time']);
    final length = job['duration'];
    if (start == null || length is! num || length <= 0) return [];
    slots.add((start, start + (length * 60).round()));
  }
  slots.sort((a, b) => a.$1.compareTo(b.$1));
  final gaps = <String>[];
  for (final window in records(form['windows'])) {
    final start = _minutes(window['start']);
    final end = _minutes(window['end']);
    if (start == null || end == null) continue;
    int cursor = start;
    for (final (from, to) in slots) {
      if (from >= end) break;
      if (to <= cursor) continue;
      if (from > cursor) gaps.add('${_clock(cursor)} – ${_clock(from)}');
      cursor = to;
    }
    if (cursor < end) gaps.add('${_clock(cursor)} – ${_clock(end)}');
  }
  return gaps;
}

class WorkCalendar extends StatefulWidget {
  const WorkCalendar(
      {super.key,
      required this.jobs,
      required this.onOpen,
      this.today,
      this.request});
  final List<RecordData> jobs;
  final ValueChanged<String> onOpen;
  final DateTime? today;
  final OperationRequest? request;
  @override
  State<WorkCalendar> createState() => _CalendarState();
}

class _CalendarState extends State<WorkCalendar> {
  late final DateTime now =
      widget.today ?? DateTime.now().toUtc().add(const Duration(hours: 7));
  late final today = DateTime.utc(now.year, now.month, now.day);
  late DateTime selected = today;
  bool month = true;
  late final plan = widget.request?.call('application');
  String jobTime(RecordData job) {
    final start = _minutes(job['time']);
    final duration = job['duration'];
    if (start == null || duration is! num) return '${job['time'] ?? ''}';
    return '${_clock(start)} – ${_clock(start + (duration * 60).round())}';
  }

  String iso(DateTime day) => day.toIso8601String().substring(0, 10);
  void step(int direction) => setState(() {
        if (month) {
          final next = selected.month + direction;
          final end = DateTime.utc(selected.year, next + 1, 0);
          selected =
              DateTime.utc(selected.year, next, selected.day.clamp(1, end.day));
        } else {
          selected = selected.add(Duration(days: direction * 7));
        }
      });

  @override
  Widget build(BuildContext context) {
    final first =
        month ? DateTime.utc(selected.year, selected.month) : selected;
    final start = first.subtract(Duration(days: first.weekday - 1));
    final days = DateTime.utc(first.year, first.month + 1, 0).day;
    final slots = month ? ((first.weekday - 1 + days) / 7).ceil() * 7 : 7;
    final byDate = <String, List<RecordData>>{};
    for (final job in widget.jobs) {
      if (job['date'] is! String ||
          ['pending', 'cancelled'].contains(job['status'])) {
        continue;
      }
      (byDate[job['date']] ??= []).add(job);
    }
    final list = byDate[iso(selected)] ?? [];
    list.sort((a, b) => '${a['time']}'.compareTo('${b['time']}'));
    final hours =
        list.fold<num>(0, (n, job) => n + (job['duration'] as num? ?? 0));
    final period = month
        ? 'Tháng ${selected.month} / ${selected.year}'
        : '${start.day}/${start.month} – ${start.add(const Duration(days: 6)).day}/${start.add(const Duration(days: 6)).month}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeading('Lịch làm việc',
          description: 'Chọn ngày để xem các ca đã nhận theo giờ Việt Nam.',
          action: TextButton(
              onPressed: () => setState(() => selected = today),
              child: const Text('Hôm nay'))),
      const SizedBox(height: 14),
      SectionCard(period,
          icon: Icons.calendar_month_outlined,
          child: Column(children: [
            Row(children: [
              IconButton(
                  tooltip: 'Kỳ trước',
                  onPressed: () => step(-1),
                  icon: const Icon(Icons.chevron_left)),
              Expanded(
                  child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      children: [
                    for (final m in [false, true])
                      ChoiceChip(
                          showCheckmark: false,
                          selected: month == m,
                          label: Text(m ? 'Tháng' : 'Tuần'),
                          onSelected: (_) => setState(() => month = m)),
                  ])),
              IconButton(
                  tooltip: 'Kỳ sau',
                  onPressed: () => step(1),
                  icon: const Icon(Icons.chevron_right)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              for (final title in ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
                Expanded(
                    child: Center(
                        child: Text(title,
                            style:
                                const TextStyle(fontSize: 12, color: muted))))
            ]),
            for (int i = 0; i < slots; i += 7)
              Row(children: [
                for (int j = 0; j < 7; j++)
                  Expanded(
                      child: dayCell(start.add(Duration(days: i + j)), byDate))
              ]),
            const SizedBox(height: 8),
            const Text('Dấu chấm biểu thị ngày có ca làm.',
                style: TextStyle(color: muted, fontSize: 13)),
          ])),
      const SizedBox(height: 14),
      SectionCard('Ngày ${selected.day}/${selected.month}/${selected.year}',
          icon: Icons.schedule,
          note: '${list.length} ca · $hours giờ theo lịch',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (plan != null)
              FutureBuilder<RecordData>(
                  future: plan,
                  builder: (c, s) {
                    if (s.hasError) return Text(message(s.error!));
                    if (!s.hasData) return const LinearProgressIndicator();
                    if (s.data?['stage'] != 'approved') {
                      return const Text(
                          'Cần duyệt hồ sơ để mở lịch nhận việc.');
                    }
                    final slots = availableWindows(
                        Map<String, dynamic>.from(
                            s.data?['form'] as Map? ?? {}),
                        selected,
                        list);
                    return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Text(
                                  slots.isEmpty
                                      ? 'Không có khoảng trống trong ca đã đăng ký.'
                                      : 'Giờ trống trong ca',
                                  style: const TextStyle(color: muted)),
                              for (final slot in slots) Tag(slot, color: forest)
                            ]));
                  }),
            if (list.isEmpty)
              const Text('Bạn chưa nhận ca nào trong ngày này.'),
            for (final job in list)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text("${jobTime(job)} · ${job['serviceName']}"),
                  subtitle: Text(
                      "${job['duration']} giờ · ${job['area'] ?? ''} · ${statusLabel(job['status'])}"),
                  trailing: const Icon(Icons.arrow_forward_rounded),
                  onTap: () => widget.onOpen(job['id'])),
          ])),
    ]);
  }

  Widget dayCell(DateTime day, Map<String, List<RecordData>> byDate) {
    final count = byDate[iso(day)]?.length ?? 0;
    final active = day == selected;
    final color = active
        ? Colors.white
        : month && day.month != selected.month
            ? muted
            : forest;
    return Semantics(
        label: '${day.day}/${day.month}, $count ca',
        selected: active,
        child: InkWell(
            onTap: () => setState(() => selected = day),
            child: Container(
                margin: const EdgeInsets.all(2),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                    color: active
                        ? forest
                        : count > 0
                            ? leaf
                            : null,
                    borderRadius: BorderRadius.circular(12),
                    border: day == today ? Border.all(color: forest) : null),
                child: Column(children: [
                  Text('${day.day}',
                      style:
                          TextStyle(color: color, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  SizedBox(
                      height: 5,
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (int i = 0; i < count.clamp(0, 3); i++)
                              Container(
                                  width: 4,
                                  height: 4,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: active ? honey : forest)),
                          ]))
                ]))));
  }
}

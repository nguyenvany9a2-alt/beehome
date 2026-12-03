import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/common.dart';
import '../../widgets/workspace_cards.dart';
import '../account/preferences.dart';
import 'api.dart';

List<String> workerSkills(RecordData worker) => '${worker['skills'] ?? ''}'
    .split(RegExp('[,;]'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();

Future<void> showWorkerProfile(BuildContext context, RecordData worker,
        {OperationRequest request = operations}) =>
    showDialog<void>(
        context: context,
        builder: (_) => _PublicWorker(worker: worker, request: request));

class _PublicWorker extends StatefulWidget {
  const _PublicWorker({required this.worker, required this.request});
  final RecordData worker;
  final OperationRequest request;
  @override
  State<_PublicWorker> createState() => _PublicWorkerState();
}

class _PublicWorkerState extends State<_PublicWorker> {
  Future<RecordData> load() => widget.request(
      'workerDetails', {'uid': widget.worker['id'], 'publicOnly': true});
  late var details = load();
  @override
  Widget build(BuildContext context) {
    final w = widget.worker, skills = workerSkills(w);
    final area = '${w['area'] ?? ''}',
        bio = '${w['bio'] ?? ''}',
        experience = '${w['experience'] ?? ''}';
    return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 675),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  color: forest,
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 16),
                  child: Row(children: [
                    AccountAvatar(profile: w),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('${w['name'] ?? ''}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(color: Colors.white)),
                          if (area.isNotEmpty)
                            Text(area,
                                style:
                                    const TextStyle(color: Color(0xFFE1EDDF))),
                        ])),
                    IconButton(
                        tooltip: 'Đóng hồ sơ',
                        onPressed: () => Navigator.pop(context),
                        color: Colors.white,
                        icon: const Icon(Icons.close)),
                  ])),
              Flexible(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                                alignment: Alignment.centerLeft,
                                child: Tag(presenceNames[w['presence']] ??
                                    'Đang nghỉ')),
                            const SizedBox(height: 12),
                            if (skills.isNotEmpty ||
                                experience.isNotEmpty ||
                                bio.isNotEmpty) ...[
                              SectionCard('Kinh nghiệm và chuyên môn',
                                  icon: Icons.work_outline,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (experience.isNotEmpty)
                                          Text(experience,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600)),
                                        if (bio.isNotEmpty)
                                          Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 5),
                                              child: Text(bio)),
                                        if (skills.isNotEmpty)
                                          Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                for (final s in skills) Tag(s)
                                              ]),
                                      ])),
                              const SizedBox(height: 12),
                            ],
                            FutureBuilder<RecordData>(
                                future: details,
                                builder: (c, s) {
                                  if (s.hasError) {
                                    return EmptyView('Chưa tải được hoạt động',
                                        message(s.error!),
                                        action: TextButton(
                                            onPressed: () => setState(
                                                () => details = load()),
                                            child: const Text('Thử lại')));
                                  }
                                  if (!s.hasData) {
                                    return const LinearProgressIndicator();
                                  }
                                  final d = s.data!,
                                      reviews = records(d['reviews'])
                                        ..sort((a, b) => '${b['date']}'
                                            .compareTo('${a['date']}'));
                                  final count = d['ratingCount'] as num? ?? 0;
                                  final services = (d['services'] as Map? ?? {})
                                      .entries
                                      .toList()
                                    ..sort((a, b) => (b.value as num)
                                        .compareTo(a.value as num));
                                  return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        AdaptiveTiles(
                                            minWidth: 150,
                                            maxColumns: 3,
                                            children: [
                                              MetricCard(
                                                  'Việc đã nhận',
                                                  '${d['jobs'] ?? 0}',
                                                  Icons.work_outline),
                                              MetricCard(
                                                  'Việc hoàn thành',
                                                  '${d['completed'] ?? 0}',
                                                  Icons.task_alt),
                                              MetricCard(
                                                  'Thời gian ghi nhận',
                                                  workDuration(
                                                      d['hours'] as num?),
                                                  Icons.schedule),
                                            ]),
                                        if (services.isNotEmpty) ...[
                                          const SizedBox(height: 12),
                                          SectionCard('Công việc đã hoàn thành',
                                              icon: Icons.checklist,
                                              child: Column(children: [
                                                for (final e in services)
                                                  Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 4),
                                                      child: Row(children: [
                                                        Expanded(
                                                            child: Text(
                                                                '${e.key}')),
                                                        Text('${e.value} việc',
                                                            style: const TextStyle(
                                                                color: forest,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600)),
                                                      ]))
                                              ]))
                                        ],
                                        const SizedBox(height: 12),
                                        SectionCard('Đánh giá từ khách hàng',
                                            icon: Icons.star_outline,
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  if (count > 0)
                                                    Text(
                                                        '${(d['rating'] as num).toStringAsFixed(1)}/5 · $count lượt đánh giá',
                                                        style: Theme.of(c)
                                                            .textTheme
                                                            .titleMedium),
                                                  if (reviews.isEmpty)
                                                    Text(count > 0
                                                        ? 'Chưa có nhận xét được chia sẻ công khai.'
                                                        : 'Chưa có đánh giá.'),
                                                  for (final r in reviews)
                                                    ReviewLine(
                                                        stars: r['stars']
                                                                as num? ??
                                                            0,
                                                        date:
                                                            '${r['date'] ?? ''}',
                                                        comment:
                                                            '${r['comment'] ?? ''}'),
                                                ])),
                                      ]);
                                }),
                          ]))),
            ])));
  }
}

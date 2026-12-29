import 'package:flutter/material.dart';
import 'map_canvas.dart';
export 'map_canvas.dart' show LatLng;
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../account/preferences.dart';
import 'api.dart';
import '../../widgets/common.dart';
import '../../widgets/workspace_cards.dart';
import 'public_worker.dart';

LatLng? latLng(dynamic p) => p is Map && p['lat'] is num && p['lng'] is num
    ? LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble())
    : null;
RecordData coordinates(LatLng p) => {'lat': p.latitude, 'lng': p.longitude};
Future<LatLng?> choosePoint(BuildContext context, LatLng? initial) async {
  LatLng? result = initial;
  return showDialog<LatLng>(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
                  scrollable: true,
                  title: const Text('Ghim địa điểm'),
                  content: SizedBox(
                      width: 600,
                      child: Column(children: [
                        const Text(
                            'Di chuyển bản đồ và chạm vào vị trí cần lưu.'),
                        const SizedBox(height: 8),
                        BeeMap(
                            point: initial,
                            onTap: (p) => update(() => result = p),
                            markers: [
                              if (result != null)
                                BeePin(
                                    point: result!,
                                    width: 44,
                                    height: 44,
                                    child: const Icon(Icons.location_pin,
                                        color: Colors.red, size: 40))
                            ]),
                        if (result != null)
                          Text(
                              '${result!.latitude.toStringAsFixed(5)}, ${result!.longitude.toStringAsFixed(5)}')
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Hủy')),
                    FilledButton(
                        onPressed: result == null
                            ? null
                            : () => Navigator.pop(c, result),
                        child: const Text('Dùng vị trí này'))
                  ])));
}

class WorkerDirectory extends StatefulWidget {
  const WorkerDirectory(
      {super.key,
      this.criteria,
      this.select = false,
      this.showMap = false,
      this.request = operations});
  final RecordData? criteria;
  final bool select, showMap;
  final OperationRequest request;

  @override
  State<WorkerDirectory> createState() => _DirectoryState();
}

class _DirectoryState extends State<WorkerDirectory> {
  late var query = widget.request('directory', widget.criteria);
  String? selected;
  String search = '';

  void refresh() =>
      setState(() => query = widget.request('directory', widget.criteria));

  @override
  Widget build(BuildContext context) {
    final map = widget.showMap || widget.select;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeading(
          widget.select
              ? 'Chọn người giúp việc'
              : map
                  ? 'Bản đồ người giúp việc'
                  : 'Người giúp việc',
          description: map
              ? 'Các ghim thể hiện khu vực phục vụ. Khoảng cách được ước tính theo đường thẳng.'
              : 'Tìm theo khu vực hoặc chuyên môn. Chọn một người để xem kinh nghiệm và nhận xét từ khách hàng.',
          action: IconButton(
              tooltip: 'Làm mới danh sách',
              onPressed: refresh,
              icon: const Icon(Icons.refresh_rounded))),
      const SizedBox(height: 14),
      if (widget.select)
        const ExpansionTile(
          tilePadding: EdgeInsets.zero,
          leading: Icon(Icons.auto_awesome_outlined),
          title: Text('Cách chọn 3 gợi ý phù hợp'),
          children: [
            Text(
                'BeeHome kiểm tra chuyên môn, phạm vi và lịch trống của tất cả các buổi. Điểm gợi ý tính theo khoảng cách 30%, đánh giá 25%, chuyên môn 20%, tỷ lệ hoàn thành 15% và số đơn đã làm 10%.'),
            SizedBox(height: 12),
          ],
        ),
      if (!map) ...[
        TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Tìm tên, khu vực hoặc chuyên môn'),
            onChanged: (v) => setState(() => search = folded(v.trim()))),
        const SizedBox(height: 14),
      ],
      FutureBuilder<RecordData>(
          future: query,
          builder: (c, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (snap.hasError) {
              return EmptyView('Chưa tải được danh sách', message(snap.error!),
                  action: TextButton(
                      onPressed: refresh, child: const Text('Thử lại')));
            }
            final origin = latLng(widget.criteria?['point']);
            final list = records(snap.data?['items'])
                .where((w) =>
                    (!widget.select || w['presence'] == 'free') &&
                    (search.isEmpty ||
                        folded('${w['name']} ${w['area']} ${w['skills']}')
                            .contains(search)))
                .toList();
            double? km(RecordData w) {
              final point = latLng(w['point']);
              return origin == null || point == null
                  ? null
                  : distanceKm(origin, point);
            }

            list.sort((a, b) {
              if (widget.select && a['score'] != null && b['score'] != null) {
                final rank =
                    ((a['rank'] ?? 4) as int).compareTo(b['rank'] ?? 4);
                if (rank != 0) return rank;
                final score = (b['score'] as num).compareTo(a['score']);
                if (score != 0) return score;
              }
              if (origin != null) {
                final byDistance = (km(a) ?? double.infinity)
                    .compareTo(km(b) ?? double.infinity);
                if (byDistance != 0) return byDistance;
              }
              return folded('${a['name']}').compareTo(folded('${b['name']}'));
            });
            final ordered = [
              ...list.where((w) => w['id'] == selected),
              ...list.where((w) => w['id'] != selected)
            ];
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (map) ...[
                    BeeMap(
                        point: origin ??
                            list
                                .map((r) => latLng(r['point']))
                                .whereType<LatLng>()
                                .firstOrNull,
                        markers: [
                          if (origin != null)
                            BeePin(
                                point: origin,
                                child: const Icon(Icons.home,
                                    color: Colors.indigo)),
                          for (final r in list)
                            if (latLng(r['point']) case final p?)
                              BeePin(
                                  point: p,
                                  width: 46,
                                  height: 46,
                                  child: IconButton(
                                      tooltip: '${r['name']}',
                                      onPressed: () =>
                                          setState(() => selected = r['id']),
                                      icon: Icon(Icons.person_pin_circle,
                                          size: 36,
                                          color: r['id'] == selected
                                              ? const Color(0xffac680d)
                                              : r['presence'] == 'free'
                                                  ? forest
                                                  : muted)))
                        ]),
                    const SizedBox(height: 14),
                  ],
                  if (list.isEmpty)
                    EmptyView(
                        search.isEmpty
                            ? 'Chưa có người giúp việc phù hợp'
                            : 'Chưa tìm thấy hồ sơ',
                        search.isEmpty
                            ? (widget.select
                                ? 'Bạn có thể quay lại và đặt lịch để người phù hợp nhận đơn.'
                                : 'Danh sách sẽ cập nhật khi có hồ sơ được duyệt.')
                            : 'Thử tìm bằng tên khác hoặc chỉ nhập tên khu vực.',
                        icon: Icons.people_outline)
                  else
                    AdaptiveTiles(minWidth: 370, maxColumns: 2, children: [
                      for (final w in ordered)
                        _WorkerCard(
                            worker: w,
                            distance: km(w),
                            selected: map && selected == w['id'],
                            open: () => showWorkerProfile(c, w,
                                request: widget.request),
                            choose: widget.select
                                ? () => Navigator.pop(c, w)
                                : null),
                    ]),
                ]);
          }),
    ]);
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard(
      {required this.worker,
      required this.distance,
      required this.selected,
      required this.open,
      this.choose});
  final RecordData worker;
  final double? distance;
  final bool selected;
  final VoidCallback open;
  final VoidCallback? choose;
  @override
  Widget build(BuildContext context) {
    final area = '${worker['area'] ?? ''}'.trim();
    final skills = workerSkills(worker);
    return Material(
        color: selected ? leaf : const Color(0xFFFFFEFA),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: selected ? forest : line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: open,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        AccountAvatar(profile: worker),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text('${worker['name'] ?? ''}',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              const SizedBox(height: 4),
                              Text(
                                  [
                                    if (area.isNotEmpty) area,
                                    if (distance != null)
                                      '≈ ${distance!.toStringAsFixed(1)} km'
                                  ].join(' · '),
                                  style: const TextStyle(
                                      color: muted, fontSize: 14)),
                            ])),
                        const Icon(Icons.chevron_right_rounded, color: muted),
                      ]),
                      const SizedBox(height: 12),
                      if (worker['rank'] != null)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Tag(
                                'Gợi ý ${worker['rank']}  ·  ${worker['score']}/100',
                                color: forest)),
                      if ((worker['ratingCount'] ?? 0) > 0)
                        Text(
                            '★ ${(worker['rating'] as num).toStringAsFixed(1)}  ·  ${worker['ratingCount']} đánh giá',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      if (worker['score'] != null) ...[
                        Text(
                            '${worker['completed']} đơn hoàn thành · ${worker['sameService']} cùng dịch vụ'
                            "${worker['completion'] == null ? '' : ' · Tỷ lệ hoàn thành ${worker['completion']}%'}"),
                        const SizedBox(height: 8),
                      ],
                      Tag(presenceNames[worker['presence']] ?? 'Đang nghỉ',
                          color: worker['presence'] == 'free' ? forest : muted),
                      if (skills.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(skills.join(' · '),
                                maxLines: 2, overflow: TextOverflow.ellipsis)),
                      if (choose != null)
                        Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.tonal(
                                onPressed: choose, child: const Text('Chọn'))),
                    ]))));
  }
}

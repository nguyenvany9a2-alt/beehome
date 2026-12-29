import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'api.dart';

class WorkQuality extends StatelessWidget {
  const WorkQuality(
      {super.key,
      required this.order,
      required this.worker,
      required this.customer,
      required this.busy,
      required this.act,
      required this.request});
  final RecordData order;
  final bool worker, customer, busy;
  final Future<void> Function(String, [RecordData?]) act;
  final OperationRequest request;

  Future<void> before(BuildContext context, bool camera) async {
    try {
      final data = await photo(camera: camera);
      if (context.mounted && data != null) {
        await act('beforeProof', {'proof': data});
      }
    } catch (e) {
      if (context.mounted) feedback(context, message(e));
    }
  }

  Future<void> redo(BuildContext context, int index, String title) async {
    var note = '';
    final result = await showDialog<String>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
                  scrollable: true,
                  title: const Text('Yêu cầu làm lại'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(title),
                    const SizedBox(height: 12),
                    TextField(
                        maxLength: 300,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText: 'Vị trí và nội dung cần sửa'),
                        onChanged: (v) => set(() => note = v.trim())),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Quay lại')),
                    FilledButton(
                        onPressed: note.length < 3
                            ? null
                            : () => Navigator.pop(c, note),
                        child: const Text('Gửi yêu cầu')),
                  ],
                )));
    if (context.mounted && result != null) {
      await act('inspect', {
        'revision': order['qualityRevision'],
        'index': index,
        'note': result
      });
    }
  }

  Future<RecordData> proof(String side) =>
      request('proof', {'id': order['id'], 'side': side});

  Future<void> compare(BuildContext context) async {
    try {
      final photos = await Future.wait([proof('before'), proof('after')]);
      final bytes =
          photos.map((r) => base64Decode(r['data'] as String)).toList();
      if (!context.mounted) return;
      await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
                title: const Text('So sánh trước và sau'),
                scrollable: true,
                content: SizedBox(
                    width: 550,
                    child: PhotoComparison(
                        before: bytes.first, after: bytes.last)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Đóng'))
                ],
              ));
    } catch (e) {
      if (context.mounted) feedback(context, message(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = records(order['tasks']);
    final done = tasks.where((t) => t['done'] == true).length;
    final status = order['status'];
    final inspect = customer && status == 'checking';
    final canUpload =
        worker && ['arrived', 'working'].contains(status) && done == 0;
    final beforeSaved = order['hasBefore'] == true,
        afterSaved = order['hasProof'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (canUpload)
        Wrap(children: [
          TextButton.icon(
              onPressed: busy ? null : () => before(context, true),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Chụp ảnh trước khi làm')),
          TextButton(
              onPressed: busy ? null : () => before(context, false),
              child: Text(beforeSaved ? 'Đổi ảnh trước' : 'Tải ảnh trước')),
        ]),
      if (tasks.isNotEmpty && status != 'cancelled') ...[
        if (status == 'rework')
          Text('Cần làm lại · ${order['redoNote']}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          key: ValueKey('tasks-$status'),
          initiallyExpanded: ['working', 'checking', 'rework'].contains(status),
          title: Text(
              "${customer ? 'Nghiệm thu công việc' : 'Hạng mục công việc'}  ·  $done/${tasks.length}"),
          subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                  value: done / tasks.length,
                  color: forest,
                  backgroundColor: leaf)),
          children: [
            for (final (index, task) in tasks.indexed)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: task['done'] == true,
                title: Text('${task['title']}',
                    style: const TextStyle(color: ink)),
                subtitle: task['redo'] == true
                    ? Text(task['done'] == true ? 'Đã làm lại' : 'Chờ làm lại')
                    : null,
                secondary: inspect
                    ? TextButton(
                        onPressed: busy
                            ? null
                            : () => redo(context, index, task['title']),
                        child: const Text('Làm lại'))
                    : null,
                onChanged: worker &&
                        !busy &&
                        (status == 'working' ||
                            status == 'rework' && task['redo'] == true)
                    ? (v) => act('task', {
                          'index': index,
                          'done': v == true,
                          'revision': order['qualityRevision']
                        })
                    : null,
              )
          ],
        ),
      ],
      if (order['approvedAt'] != null)
        Text('Đã nghiệm thu · ${dateLabel(order['approvedAt'])}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
      if (beforeSaved || afterSaved)
        Wrap(spacing: 6, children: [
          if (beforeSaved)
            TextButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: const Text('Ảnh trước'),
                onPressed: () =>
                    showPrivatePhoto(context, () => proof('before'))),
          if (afterSaved)
            TextButton.icon(
                icon: const Icon(Icons.photo_outlined),
                label: const Text('Xem ảnh hoàn thành'),
                onPressed: () =>
                    showPrivatePhoto(context, () => proof('after'))),
          if (beforeSaved && afterSaved)
            FilledButton.tonalIcon(
                icon: const Icon(Icons.compare),
                label: const Text('So sánh ảnh'),
                onPressed: () => compare(context)),
        ]),
      if (inspect) ...[
        const Text(
            'Kiểm tra từng hạng mục. Chọn “Làm lại” nếu cần chỉnh sửa trước khi thanh toán.'),
        const SizedBox(height: 8),
        FilledButton.icon(
            onPressed: busy || done != tasks.length
                ? null
                : () => act('inspect',
                    {'revision': order['qualityRevision'], 'accept': true}),
            icon: const Icon(Icons.task_alt),
            label: const Text('Nghiệm thu và chuyển sang thanh toán')),
      ],
    ]);
  }
}

class PhotoComparison extends StatefulWidget {
  const PhotoComparison({super.key, required this.before, required this.after});
  final Uint8List before, after;
  @override
  State<PhotoComparison> createState() => _PhotoComparisonState();
}

class _PhotoComparisonState extends State<PhotoComparison> {
  double fraction = .5;
  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        AspectRatio(
            aspectRatio: 4 / 3,
            child: LayoutBuilder(builder: (c, b) {
              final width = b.maxWidth * fraction;
              return GestureDetector(
                  onHorizontalDragUpdate: (d) => setState(() => fraction =
                      (d.localPosition.dx / b.maxWidth).clamp(0.0, 1.0)),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(fit: StackFit.expand, children: [
                        Image.memory(widget.after, fit: BoxFit.cover),
                        Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: width,
                            child: ClipRect(
                                child: OverflowBox(
                                    alignment: Alignment.centerLeft,
                                    minWidth: b.maxWidth,
                                    maxWidth: b.maxWidth,
                                    child: Image.memory(widget.before,
                                        width: b.maxWidth,
                                        height: b.maxHeight,
                                        fit: BoxFit.cover)))),
                        Positioned(
                            top: 0,
                            bottom: 0,
                            left: width - 1,
                            width: 2,
                            child: const ColoredBox(color: Colors.white)),
                      ])));
            })),
        Row(children: [
          const Text('Sau'),
          Expanded(
              child: Slider(
                  value: fraction,
                  onChanged: (v) => setState(() => fraction = v),
                  semanticFormatterCallback: (v) =>
                      'Ảnh trước ${(v * 100).round()} phần trăm')),
          const Text('Trước'),
        ]),
      ]);
}

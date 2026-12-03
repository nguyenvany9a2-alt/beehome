import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import 'api.dart';
import 'maps.dart';
import '../../widgets/workspace_cards.dart';
import '../../widgets/common.dart';

String mondayMonth() => DateTime.now()
    .toUtc()
    .add(const Duration(hours: 7))
    .toIso8601String()
    .substring(0, 7);

class WorkerApplication extends StatefulWidget {
  const WorkerApplication(
      {super.key, required this.store, this.worker, this.request = operations});
  final BeeStore store;
  final String? worker;
  final OperationRequest request;
  @override
  State<WorkerApplication> createState() => _ApplicationState();
}

class _ApplicationState extends State<WorkerApplication> {
  RecordData form = {}, app = {};
  bool loading = true, busy = false;
  String? error, uploadingFile, fileWithError;
  final bonusRequests = <String, String>{};
  int revision = 0, birthVersion = 0;
  bool editingApproved = false;
  bool get admin => widget.worker != null && widget.store.admin;
  String get uid => widget.worker ?? widget.store.uid;
  String get stage => app['stage'] ?? 'draft';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final d = await widget.request('application', {'uid': uid});
      if (!mounted) return;
      setState(() {
        app = d;
        form = {
          'name': admin ? '' : widget.store.profile['name'] ?? '',
          'phone': admin ? '' : widget.store.profile['phone'] ?? '',
          'birth': '',
          'area': '',
          'address': '',
          'bio': '',
          'experience': '',
          'skills': <String>[],
          'allSkills': false,
          'days': <int>[],
          'daysOff': <String>[],
          'windows': [
            {'start': '08:00', 'end': '12:00'},
            {'start': '13:00', 'end': '17:00'}
          ],
          'agreed': false,
          'radius': 10,
          ...Map<String, dynamic>.from(d['form'] as Map? ?? {})
        };
        error = null;
        loading = false;
        revision++;
        editingApproved = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = message(e);
        });
      }
    }
  }

  Future<void> run(Future<void> Function() fn,
      {bool reload = true, String? file}) async {
    if (busy) return;
    setState(() {
      busy = true;
      uploadingFile = file;
      fileWithError = null;
      error = null;
    });
    try {
      await fn();
      if (reload && mounted) await load();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = message(e);
          fileWithError = file;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          uploadingFile = null;
          busy = false;
        });
      }
    }
  }

  Future<void> save(bool submit) => run(() async {
        await widget
            .request('saveApplication', {'form': form, 'submit': submit});
      });
  Future<void> evidence(String k) => run(() async {
        final data = await photo();
        if (data == null) return;
        await widget.request('uploadEvidence', {'kind': k, 'data': data});
        if (mounted) {
          setState(() => app['files'] =
              {...List<String>.from(app['files'] ?? []), k}.toList());
        }
      }, reload: false, file: k);
  Future<void> decision(String action) async {
    final values = action == 'agree'
        ? <String, String>{}
        : await termsDialog(context, action);
    if (values == null || !mounted) return;
    await run(() async {
      if (action == 'bonus') {
        final signature =
            '${values['period']}|${values['amount']}|${values['note']}';
        await widget.request('bonus', {
          'uid': uid,
          'period': values['period'],
          'note': values['note'],
          'amount': int.tryParse(values['amount'] ?? ''),
          'requestKey': bonusRequests.putIfAbsent(signature, requestId)
        });
        bonusRequests.remove(signature);
      } else {
        await widget.request('decide', {
          'uid': uid,
          'decision': action,
          'amount': int.tryParse(values['amount'] ?? ''),
          'note': values['note'] ?? '',
          'offerId': app['offer']?['id']
        });
      }
    });
  }

  Widget field(String id, String label, bool edit,
      {int lines = 1, bool numeric = false}) {
    final text = '${form[id] ?? ''}';
    if (!edit) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 12, color: muted)),
        const SizedBox(height: 4),
        SelectableText(
            text.isEmpty
                ? 'Chưa cung cấp'
                : id == 'birth'
                    ? shortDay(text)
                    : text,
            style: const TextStyle(
                color: ink, fontSize: 15, fontWeight: FontWeight.w600)),
      ]);
    }
    return TextFormField(
        key: id == 'birth' ? ValueKey(birthVersion) : ValueKey(id),
        initialValue: text,
        readOnly: busy,
        maxLines: lines,
        keyboardType: numeric
            ? TextInputType.number
            : id == 'phone'
                ? TextInputType.phone
                : null,
        decoration: InputDecoration(
            labelText: label,
            suffixIcon: id != 'birth'
                ? null
                : IconButton(
                    tooltip: 'Chọn ngày sinh',
                    icon: const Icon(Icons.calendar_month_outlined),
                    onPressed: busy
                        ? null
                        : () async {
                            final last = DateUtils.dateOnly(DateTime.now())
                                .subtract(const Duration(days: 1));
                            final first = DateTime(1900);
                            final old = DateTime.tryParse('${form[id] ?? ''}');
                            final date = await showDatePicker(
                                context: context,
                                firstDate: first,
                                lastDate: last,
                                initialDate: old != null &&
                                        !old.isBefore(first) &&
                                        !old.isAfter(last)
                                    ? old
                                    : DateTime(last.year - 25, 1, 1));
                            if (date != null && mounted) {
                              setState(() {
                                form[id] =
                                    date.toIso8601String().substring(0, 10);
                                birthVersion++;
                              });
                            }
                          })),
        onChanged: (v) => form[id] = numeric ? (int.tryParse(v) ?? 0) : v);
  }

  Future<void> editShift(int index, String key) async {
    final windows = records(form['windows']);
    final raw = windows[index][key] as String;
    final parts = raw.split(':');
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(
            hour: int.parse(parts.first), minute: int.parse(parts.last)));
    if (t != null && mounted) {
      setState(() {
        windows[index][key] =
            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
        form['windows'] = windows;
      });
    }
  }

  @override
  Widget build(BuildContext c) {
    if (loading) return const LinearProgressIndicator();
    if (app.isEmpty) {
      return Column(children: [
        Text(error ?? 'Đang tải hồ sơ'),
        TextButton(onPressed: load, child: const Text('Tải lại'))
      ]);
    }
    final formOpen = !admin &&
        (['draft', 'changes'].contains(stage) ||
            stage == 'approved' && editingApproved);
    final edit = formOpen && !busy;
    final docs = List<String>.from(app['files'] ?? []),
        days = List<int>.from(form['days']),
        skills = List<String>.from(form['skills']);
    final work = records(form['windows']),
        rest = List<String>.from(form['daysOff']);
    final p = latLng(form['point']);
    final services =
        widget.store.rows('services').where((s) => s['active'] == true);
    const requiredFiles = ['portrait', 'identity', 'health', 'resume'];
    final count = requiredFiles.where(docs.contains).length;
    final allServices = widget.store.rows('services');
    final assignedSkills = [
      for (final id in skills)
        allServices
                .where((s) => s['id'] == id)
                .firstOrNull?['name']
                ?.toString() ??
            'Dịch vụ đã ngừng hiển thị'
    ];
    final summary = switch (stage) {
      'draft' =>
        'Bổ sung thông tin, lịch làm và bốn minh chứng để gửi quản lý.',
      'changes' => 'Xem phản hồi của quản lý và gửi lại sau khi bổ sung.',
      'submitted' => 'Hồ sơ đã gửi và đang chờ quản lý xem xét.',
      'offered' =>
        'Quản lý đã gửi đề nghị lương. Người giúp việc có thể đồng ý hoặc đề xuất lại.',
      'countered' => 'Mức lương đang chờ quản lý phản hồi.',
      'approved' => app['salary'] is num
          ? 'Hai bên đã thống nhất mức lương tháng.'
          : 'Hồ sơ đã được duyệt. Mức lương tháng đang chờ cập nhật.',
      _ => '',
    };
    return Column(
        key: ValueKey(revision),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeading(admin ? 'Xét hồ sơ nghề nghiệp' : 'Hồ sơ nghề nghiệp',
              description: summary,
              action: Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tag(
                        stage == 'approved' && app['salary'] is! num
                            ? 'Đã duyệt hồ sơ'
                            : stages[stage] ?? stage,
                        color: stage == 'changes' ? danger : forest),
                    if (!formOpen)
                      IconButton(
                          tooltip: 'Tải lại trạng thái hồ sơ',
                          onPressed: busy ? null : load,
                          icon: const Icon(Icons.refresh)),
                  ])),
          if (stage == 'approved' && !admin && !editingApproved)
            Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    onPressed: () => setState(() => editingApproved = true),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Chỉnh sửa hồ sơ nghề nghiệp'))),
          if (app['reason']?.toString().isNotEmpty == true)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Phản hồi · ${app['reason']}',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
          if (error != null && fileWithError == null)
            Text(error!, style: const TextStyle(color: danger)),
          if (busy) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 14),
          SectionCard('Thông tin xác minh riêng tư',
              icon: Icons.badge_outlined,
              child: AdaptiveTiles(minWidth: 240, maxColumns: 2, children: [
                field('name', 'Họ và tên theo giấy tờ', formOpen),
                field('phone', 'Số điện thoại', formOpen),
                field(
                    'birth',
                    formOpen ? 'Ngày sinh (YYYY-MM-DD)' : 'Ngày sinh',
                    formOpen),
                field('address', 'Địa chỉ chi tiết', formOpen),
              ])),
          const SizedBox(height: 12),
          SectionCard('Khu vực nhận việc',
              icon: Icons.place_outlined,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AdaptiveTiles(minWidth: 250, maxColumns: 2, children: [
                      field('area', 'Khu vực phục vụ công khai', formOpen),
                      field('radius', 'Bán kính nhận việc (km)', formOpen,
                          numeric: true),
                    ]),
                    const SizedBox(height: 10),
                    if (!formOpen)
                      Text(p == null
                          ? 'Chưa ghim địa điểm'
                          : 'Vị trí đã ghim · ${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}')
                    else
                      OutlinedButton.icon(
                          icon: const Icon(Icons.location_on_outlined),
                          label: Text(p == null
                              ? 'Ghim địa điểm làm việc'
                              : 'Ghim đã lưu · ${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}'),
                          onPressed: !edit
                              ? null
                              : () async {
                                  final n = await choosePoint(c, p);
                                  if (n != null && mounted) {
                                    setState(
                                        () => form['point'] = coordinates(n));
                                  }
                                }),
                  ])),
          const SizedBox(height: 12),
          SectionCard('Kinh nghiệm và chuyên môn',
              icon: Icons.handyman_outlined,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AdaptiveTiles(minWidth: 250, maxColumns: 2, children: [
                      field('experience', 'Kinh nghiệm làm việc', formOpen,
                          lines: 2),
                      field('bio', 'Giới thiệu nghề nghiệp công khai', formOpen,
                          lines: 2),
                    ]),
                    const SizedBox(height: 10),
                    if (!formOpen)
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        if (form['allSkills'] == true)
                          const Tag('Tất cả dịch vụ')
                        else if (assignedSkills.isEmpty)
                          const Text('Chưa chọn chuyên môn')
                        else
                          for (final skill in assignedSkills) Tag(skill),
                      ])
                    else ...[
                      CheckboxListTile(
                          title: const Text('Có chuyên môn ở tất cả dịch vụ'),
                          value: form['allSkills'] == true,
                          onChanged: !edit
                              ? null
                              : (v) => setState(
                                  () => form['allSkills'] = v == true)),
                      if (form['allSkills'] != true)
                        Wrap(spacing: 6, children: [
                          for (final s in services)
                            FilterChip(
                                label: Text(s['name']),
                                selected: skills.contains(s['id']),
                                onSelected: !edit
                                    ? null
                                    : (sel) => setState(() {
                                          sel
                                              ? skills.add(s['id'])
                                              : skills.remove(s['id']);
                                          form['skills'] = skills;
                                        }))
                        ]),
                    ],
                  ])),
          const SizedBox(height: 12),
          SectionCard('Minh chứng hồ sơ',
              icon: Icons.folder_copy_outlined,
              note:
                  'Đã lưu $count/4 minh chứng bắt buộc. Mỗi mục nhận một ảnh JPG, PNG hoặc WebP, tối đa 8 MiB.',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final k in evidenceNames.keys) ...[
                      if (k != evidenceNames.keys.first) const Divider(),
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Wrap(
                              spacing: 10,
                              runSpacing: 5,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(evidenceNames[k]!,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      if (fileWithError == k && error != null)
                                        Text(error!,
                                            style:
                                                const TextStyle(color: danger))
                                      else
                                        Text(
                                            uploadingFile == k
                                                ? 'Đang tải ảnh…'
                                                : docs.contains(k)
                                                    ? 'Đã lưu'
                                                    : requiredFiles.contains(k)
                                                        ? 'Cần bổ sung'
                                                        : 'Tùy chọn',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: docs.contains(k)
                                                    ? forest
                                                    : muted)),
                                    ]),
                                Wrap(children: [
                                  if (docs.contains(k))
                                    IconButton(
                                        tooltip: 'Xem minh chứng',
                                        icon: const Icon(
                                            Icons.visibility_outlined),
                                        onPressed: () => showPrivatePhoto(
                                            c,
                                            () => widget.request('readEvidence',
                                                {'uid': uid, 'kind': k}))),
                                  if (formOpen && stage != 'approved')
                                    IconButton(
                                        tooltip: docs.contains(k)
                                            ? 'Thay ảnh'
                                            : 'Chọn ảnh',
                                        icon: const Icon(Icons.upload_outlined),
                                        onPressed:
                                            edit ? () => evidence(k) : null),
                                ]),
                              ])),
                    ],
                  ])),
          const SizedBox(height: 12),
          SectionCard('Lịch làm và ngày nghỉ',
              icon: Icons.event_available_outlined,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!formOpen) ...[
                      Text(days.isEmpty
                          ? 'Chưa chọn ngày làm'
                          : ([
                              for (int i = 1; i <= 7; i++)
                                if (days.contains(i))
                                  i == 7 ? 'Chủ nhật' : 'Thứ ${i + 1}'
                            ].join(' · '))),
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        for (final shift in work)
                          Tag('${shift['start']} – ${shift['end']}')
                      ]),
                      if (rest.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                                'Ngày nghỉ riêng · ${rest.map(shortDay).join(', ')}')),
                    ] else ...[
                      Wrap(spacing: 6, children: [
                        for (var d = 1; d <= 7; d++)
                          FilterChip(
                              label: Text(d == 7 ? 'Chủ nhật' : 'Thứ ${d + 1}'),
                              selected: days.contains(d),
                              onSelected: !edit
                                  ? null
                                  : (sel) => setState(() {
                                        sel ? days.add(d) : days.remove(d);
                                        form['days'] = days;
                                      }))
                      ]),
                      const Text(
                          'Mỗi ca là thời gian làm liên tục. Khoảng giữa hai ca là giờ nghỉ.'),
                      for (var i = 0; i < work.length; i++)
                        Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Ca ${i + 1}'),
                              TextButton(
                                  onPressed:
                                      edit ? () => editShift(i, 'start') : null,
                                  child: Text(work[i]['start'])),
                              const Text('–'),
                              TextButton(
                                  onPressed:
                                      edit ? () => editShift(i, 'end') : null,
                                  child: Text(work[i]['end'])),
                              if (edit)
                                IconButton(
                                    tooltip: 'Xóa ca',
                                    onPressed: () => setState(() {
                                          work.removeAt(i);
                                          form['windows'] = work;
                                        }),
                                    icon: const Icon(Icons.close))
                            ]),
                      if (edit && work.length < 4)
                        TextButton(
                            onPressed: () => setState(() => form['windows'] = [
                                  ...work,
                                  {'start': '18:00', 'end': '20:00'}
                                ]),
                            child: const Text('Thêm ca làm')),
                      Wrap(spacing: 6, children: [
                        for (final d in rest)
                          InputChip(
                              label: Text(d),
                              onDeleted: edit
                                  ? () => setState(() {
                                        rest.remove(d);
                                        form['daysOff'] = rest;
                                      })
                                  : null)
                      ]),
                      if (edit)
                        TextButton(
                            onPressed: () async {
                              final d = await showDatePicker(
                                  context: c,
                                  initialDate: DateTime.now(),
                                  firstDate: DateUtils.dateOnly(DateTime.now()),
                                  lastDate: DateTime.now()
                                      .add(const Duration(days: 730)));
                              if (d != null && mounted) {
                                setState(() => form['daysOff'] = {
                                      ...rest,
                                      d.toIso8601String().substring(0, 10)
                                    }.toList());
                              }
                            },
                            child: const Text('Thêm ngày nghỉ riêng')),
                    ],
                  ])),
          const SizedBox(height: 12),
          SectionCard('Xác nhận và thỏa thuận',
              icon: Icons.handshake_outlined,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!formOpen)
                      Text(form['agreed'] == true
                          ? 'Người giúp việc đã xác nhận thông tin hồ sơ và lịch làm.'
                          : 'Chưa xác nhận thông tin hồ sơ.')
                    else
                      CheckboxListTile(
                          value: form['agreed'] == true,
                          title: const Text(
                              'Tôi xác nhận hồ sơ, lịch làm và phạm vi nhận việc đã khai. Tôi đồng ý để quản lý xem minh chứng cho việc xét duyệt.'),
                          onChanged: !edit
                              ? null
                              : (v) =>
                                  setState(() => form['agreed'] = v == true)),
                    if (edit)
                      Wrap(spacing: 8, children: [
                        OutlinedButton(
                            onPressed: () => save(false),
                            child: Text(stage == 'approved'
                                ? 'Chỉnh sửa và chuyển về nháp'
                                : 'Lưu bản nháp')),
                        FilledButton(
                            onPressed: () => save(true),
                            child: const Text('Gửi quản lý duyệt'))
                      ]),
                    if (editingApproved && stage == 'approved' && !busy)
                      TextButton(
                          onPressed: load, child: const Text('Hủy chỉnh sửa')),
                    if (stage == 'approved' && !admin)
                      const Text(
                          'Nếu thay đổi hồ sơ và lưu, bạn cần được duyệt lại để nhận đơn mới.'),
                    if (admin && ['submitted', 'countered'].contains(stage))
                      Wrap(spacing: 8, children: [
                        FilledButton(
                            onPressed: busy ? null : () => decision('offer'),
                            child: const Text('Đề nghị lương tháng')),
                        OutlinedButton(
                            onPressed: busy ? null : () => decision('return'),
                            child: const Text('Trả hồ sơ để bổ sung'))
                      ]),
                    if (app['offer']?['amount'] is num) ...[
                      const Divider(),
                      Text(
                          'Lương đề nghị · ${money(app['offer']['amount'])}/tháng'),
                      Text(app['offer']['note'] ?? '')
                    ],
                    if (!admin && stage == 'offered')
                      Wrap(spacing: 8, children: [
                        FilledButton(
                            onPressed: busy ? null : () => decision('agree'),
                            child: const Text('Đồng ý mức lương')),
                        OutlinedButton(
                            onPressed: busy ? null : () => decision('counter'),
                            child: const Text('Đề nghị mức khác'))
                      ]),
                    if (stage == 'approved') ...[
                      Text(app['salary'] is num
                          ? 'Lương tháng đã chốt · ${money(app['salary'])}'
                          : 'Chưa có thông tin về mức lương tháng.'),
                      if (admin)
                        OutlinedButton(
                            onPressed: busy ? null : () => decision('bonus'),
                            child: const Text('Ghi thưởng theo tháng')),
                      if (!admin)
                        Wrap(spacing: 6, children: [
                          for (final k in ['free', 'busy', 'resting'])
                            ChoiceChip(
                                label: Text(presenceNames[k]!),
                                selected: widget.store.find(
                                        'worker_profiles', uid)?['presence'] ==
                                    k,
                                onSelected: busy
                                    ? null
                                    : (_) => run(() async {
                                          await widget.request(
                                              'presence', {'value': k});
                                        }))
                        ])
                    ],
                    if (records(app['history']).isNotEmpty)
                      ExpansionTile(
                          title: const Text('Lịch sử thương lượng'),
                          children: [
                            for (final h in records(app['history']))
                              ListTile(
                                  title: Text('${{
                                        'offer': 'Quản lý đề nghị',
                                        'counter':
                                            'Người giúp việc đề nghị lại',
                                        'return': 'Yêu cầu bổ sung',
                                        'agree': 'Đã đồng ý'
                                      }[h['action']] ?? ''} · ${h['amount'] == null ? '' : money(h['amount'])}'),
                                  subtitle: Text(
                                      '${dateLabel(h['at'])} · ${h['note'] ?? ''}'))
                          ]),
                  ])),
        ]);
  }
}

Future<Map<String, String>?> termsDialog(BuildContext c, String action) {
  final values = {'period': mondayMonth(), 'amount': '', 'note': ''};
  return showDialog<Map<String, String>>(
      context: c,
      builder: (cx) => AlertDialog(
              scrollable: true,
              title: Text({
                    'offer': 'Đề nghị lương tháng',
                    'return': 'Yêu cầu bổ sung hồ sơ',
                    'counter': 'Đề xuất lại mức lương',
                    'bonus': 'Ghi thưởng'
                  }[action] ??
                  'Thỏa thuận'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                if (action != 'return')
                  TextField(
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Số tiền (đồng)'),
                      onChanged: (v) => values['amount'] = v),
                if (action == 'bonus')
                  TextFormField(
                      initialValue: values['period'],
                      decoration: const InputDecoration(
                          labelText: 'Tháng thưởng (YYYY-MM)'),
                      onChanged: (v) => values['period'] = v),
                TextField(
                    decoration:
                        const InputDecoration(labelText: 'Lý do / điều khoản'),
                    maxLines: 2,
                    onChanged: (v) => values['note'] = v)
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(cx),
                    child: const Text('Hủy')),
                FilledButton(
                    onPressed: () => Navigator.pop(cx, values),
                    child: const Text('Xác nhận'))
              ]));
}

import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/bee_store.dart';
import '../../widgets/bee_footer.dart';
import '../../widgets/service_photo.dart';
import '../../widgets/scroll_reveal.dart';
import '../../widgets/workspace_cards.dart';
import '../advisor/advisor_page.dart';
import '../advisor/advisor_history.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.services,
    required this.onService,
    this.viewportHeight,
    this.onExplore,
    this.actionLabel,
    this.onAction,
    this.showAdvisor = true,
    this.loading = false,
    this.error,
    this.retry,
  });
  final List<RecordData> services;
  final ValueChanged<RecordData> onService;
  final double? viewportHeight;
  final VoidCallback? onExplore, onAction, retry;
  final String? actionLabel, error;
  final bool loading, showAdvisor;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final top = GlobalKey(), catalog = GlobalKey(), guide = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      debugPrint('[BeeHome] Đang hiển thị trang chủ có lối tắt trên ảnh bìa.');
    }
  }

  void jump(GlobalKey key) {
    final section = key.currentContext;
    if (section != null) {
      Scrollable.ensureVisible(section,
          duration: MediaQuery.disableAnimationsOf(context) ||
                  MediaQuery.accessibleNavigationOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic);
    }
  }

  late final history = AdvisorHistory.forUser(null);

  Future<void> openAdvisor() async {
    final id = await showAdvisorChat(context, history: history,
        services: () => mounted ? widget.services : const []);
    if (!mounted || id == null) return;
    for (final s in widget.services) {
      if (s['id'] == id && s['active'] == true) {
        widget.onService(s);
        return;
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dịch vụ này vừa ngừng nhận lịch.')));
  }

  @override
  Widget build(BuildContext context) {
    final all = [
      ...widget.services.where((s) => s['active'] == true)
    ]..sort((a, b) => folded('${a['name']}').compareTo(folded('${b['name']}')));
    final items = widget.onExplore == null ? all : all.take(6);
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth < 700;
      final side = compact ? 16.0 : 48.0;
      Widget section(Widget child, {Key? key}) => Padding(
            padding: EdgeInsets.fromLTRB(side, compact ? 24 : 48, side, 0),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1090),
                child: ScrollReveal(
                  key: key,
                  slide: false,
                  child: _GlassSection(compact: compact, child: child),
                ),
              ),
            ),
          );

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Intro(
          key: top,
          height: widget.viewportHeight ?? MediaQuery.sizeOf(context).height,
          narrow: box.maxWidth < 640,
          horizontalPadding:
              box.maxWidth < 640 ? 16 : (box.maxWidth < 950 ? 30 : 52),
          onExplore: widget.onExplore ?? () => jump(catalog),
          actionLabel: widget.actionLabel,
          onAction: widget.onAction,
          onAdvisor: widget.showAdvisor ? openAdvisor : null,
        ),
        section(
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PageHeading('Dịch vụ đang mở',
                  description:
                      'Xem giá và những hạng mục có trong từng dịch vụ.',
                  action: all.length > 6 && widget.onExplore != null
                      ? TextButton.icon(
                          onPressed: widget.onExplore,
                          icon: const Icon(Icons.arrow_forward, size: 17),
                          label: const Text('Xem tất cả'))
                      : null),
              const SizedBox(height: 18),
              if (widget.loading)
                const LinearProgressIndicator(
                    semanticsLabel: 'Đang tải dịch vụ')
              else if (widget.error != null) ...[
                Text('Chưa tải được danh mục',
                    style: Theme.of(context).textTheme.titleMedium),
                Text(widget.error!),
                if (widget.retry != null)
                  Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                          onPressed: widget.retry,
                          child: const Text('Thử lại'))),
              ] else if (all.isEmpty) ...[
                Text('Chưa có dịch vụ đang mở',
                    style: Theme.of(context).textTheme.titleMedium),
                const Text('Danh mục sẽ cập nhật khi BeeHome mở nhận lịch.'),
              ] else
                AdaptiveTiles(minWidth: 242, maxColumns: 3, gap: 12, children: [
                  for (final s in items)
                    _ServiceCard(service: s, open: () => widget.onService(s)),
                ]),
            ]),
            key: catalog),
        section(_Story(compact: compact)),
        section(
            const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading('Đặt lịch cùng BeeHome'),
                  SizedBox(height: 22),
                  AdaptiveTiles(
                      minWidth: 235,
                      maxColumns: 3,
                      gap: 20,
                      children: [
                        _Step(Icons.search, 'Chọn việc cần làm',
                            'Mở một dịch vụ để xem phần việc bao gồm, đơn vị tính và thời lượng.'),
                        _Step(
                            Icons.calendar_month_outlined,
                            'Chọn người và thời gian',
                            'Đặt một buổi hoặc lặp lịch theo tuần, tháng. Khi có ghim địa chỉ, bạn có thể xem gợi ý người phù hợp cho tất cả các buổi.'),
                        _Step(Icons.task_alt, 'Theo dõi đến khi hoàn tất',
                            'Trao đổi trong đơn, kiểm tra từng hạng mục và ảnh trước khi thanh toán. Bạn có thể đánh giá hoặc đặt lại sau buổi làm.'),
                      ]),
                ]),
            key: guide),
        section(const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeading('Trước buổi hẹn'),
              SizedBox(height: 12),
              _Question('Tôi có thể xem gì trước khi chọn người?',
                  'Mở mục Người giúp việc để xem chuyên môn, khu vực, công việc đã hoàn thành và nhận xét được chia sẻ công khai. Mục Bản đồ giúp bạn xem khu vực hoạt động.'),
              Divider(color: Color(0x50473F2D)),
              _Question('Chưa biết nên đặt dịch vụ nào?',
                  'Mở biểu tượng ong BeeHome và mô tả phần việc cần làm. Trợ lý giúp bạn tra cứu danh mục. Bạn có thể xem lại phạm vi và đơn giá rồi quyết định đặt lịch.'),
              Divider(color: Color(0x50473F2D)),
              _Question('Khi nào đơn chuyển sang đã thanh toán?',
                  'Với chuyển khoản, quản lý đối chiếu giao dịch. Với tiền mặt, người giúp việc xác nhận đã thu và thực hiện bàn giao theo quy trình của BeeHome.'),
            ])),
        SizedBox(height: compact ? 40 : 64),
        BeeFooter(
          home: () => jump(top),
          toTop: () => jump(top),
          services: () => jump(catalog),
          process: () => jump(guide),
        ),
      ]);
    });
  }
}

class _Intro extends StatelessWidget {
  const _Intro({
    super.key,
    required this.height,
    required this.narrow,
    required this.horizontalPadding,
    required this.onExplore,
    this.actionLabel,
    this.onAction,
    this.onAdvisor,
  });

  final double height, horizontalPadding;
  final bool narrow;
  final VoidCallback onExplore;
  final VoidCallback? onAction, onAdvisor;
  final String? actionLabel;

  // Only the glyphs cast a shadow, so the room stays visible between the lines.
  static const _letterShadows = [
    Shadow(color: Color(0xE62B211A), blurRadius: 2.4, offset: Offset(0, 1)),
    Shadow(color: Color(0xA62B211A), blurRadius: 7),
  ];

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    // Keep the original position of the copy while reserving the rest of the
    // first screen for the photograph. Large text may grow beyond either height.
    final introBand = narrow
        ? (screenHeight * .55).clamp(425.0, 500.0)
        : (screenHeight * .70).clamp(475.0, 680.0);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Align(
        alignment: Alignment.topCenter,
        child: Container(
          alignment: Alignment.center,
          constraints: BoxConstraints(minHeight: introBand.clamp(0.0, height)),
          padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding, vertical: narrow ? 42 : 58),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: narrow ? 440 : 540),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.hive_outlined,
                          color: honey, size: 19, shadows: _letterShadows),
                      SizedBox(width: 8),
                      Flexible(
                          child: Text('DỊCH VỤ GIÚP VIỆC TẠI NHÀ',
                              style: TextStyle(
                                  color: Color(0xFFFFE9AE),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.7,
                                  shadows: _letterShadows))),
                    ]),
                    const SizedBox(height: 15),
                    Semantics(
                        header: true,
                        child: Text.rich(
                            TextSpan(children: [
                              const TextSpan(text: 'Nhà gọn gàng,\n'),
                              TextSpan(
                                  text: 'ngày thảnh thơi.',
                                  style: TextStyle(
                                      color: const Color(0xFFFFD78B),
                                      fontSize: narrow ? 42 : 61)),
                            ]),
                            style: TextStyle(
                                fontFamily: 'Playfair Display',
                                fontWeight: FontWeight.w600,
                                fontSize: narrow ? 46 : 66,
                                height: 1.10,
                                letterSpacing: -1.7,
                                color: const Color(0xFFFFFBF0),
                                shadows: _letterShadows))),
                    const SizedBox(height: 18),
                    const Text(
                        'Từ căn bếp sau bữa tối đến buổi dọn nhà cuối tuần, BeeHome giúp bạn tìm đúng dịch vụ, xem giá và hẹn người đến làm.',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            height: 1.52,
                            shadows: _letterShadows)),
                    const SizedBox(height: 22),
                    Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton.icon(
                              onPressed: onExplore,
                              style: FilledButton.styleFrom(
                                  backgroundColor: honey, foregroundColor: ink),
                              icon: const Icon(Icons.arrow_forward_rounded,
                                  size: 18),
                              label: const Text('Khám phá dịch vụ')),
                          if (onAction != null && actionLabel != null)
                            OutlinedButton(
                                onPressed: onAction,
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(
                                        color: Colors.white70)),
                                child: Text(actionLabel!,
                                    style: const TextStyle(
                                        shadows: _letterShadows))),
                          if (onAdvisor != null)
                            TextButton(
                                onPressed: onAdvisor,
                                style: TextButton.styleFrom(
                                    foregroundColor: Colors.white),
                                child: const Text('Tư vấn cùng AI',
                                    style: TextStyle(shadows: _letterShadows))),
                        ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassSection extends StatelessWidget {
  const _GlassSection({required this.compact, required this.child});
  final bool compact;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(compact ? 16 : 20);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
        child: Material(
          color: MediaQuery.highContrastOf(context)
              ? const Color(0xE6FFF8E8)
              : const Color(0xACFFF8E8),
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: const BorderSide(color: Color(0xACFFF8EB)),
          ),
          child: SizedBox(
              width: double.infinity,
              child: Padding(
                  padding: EdgeInsets.all(compact ? 19 : 30), child: child)),
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.open});
  final RecordData service;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final s = service;
    return Material(
        color: const Color(0xC5FFFDF5),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0x687F785D))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: open,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 136, child: ServicePhoto(s)),
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Icon(serviceGlyph(s['icon']),
                                  color: forest, size: 19),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(
                                      '${s['category'] ?? 'Dịch vụ tại nhà'}',
                                      style: const TextStyle(
                                          color: ink, fontSize: 13))),
                              const Icon(Icons.north_east_rounded,
                                  size: 17, color: forest),
                            ]),
                            const SizedBox(height: 12),
                            Text('${s['name'] ?? ''}',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 4),
                            Text(
                                s['price'] is num
                                    ? '${money(s['price'])} / ${s['unit'] ?? 'gói'}'
                                    : 'Liên hệ BeeHome',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, color: ink)),
                          ]))
                ])));
  }
}

class _Story extends StatelessWidget {
  const _Story({required this.compact});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final title = Semantics(
        header: true,
        child: Text('Một người phù hợp\ncho từng nếp nhà.',
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontSize: compact ? 32 : 40)));
    const copy =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          'Mỗi ngôi nhà có một cách chăm riêng. Trên BeeHome, bạn có thể đọc kinh nghiệm, xem khu vực nhận việc và những đánh giá được chia sẻ trước khi hẹn gặp.'),
      SizedBox(height: 12),
      Text(
          'Người giúp việc gửi hồ sơ và lịch làm để quản lý xét duyệt. Giấy tờ xác minh được lưu riêng cho quá trình duyệt.'),
    ]);
    if (compact) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        title,
        const SizedBox(height: 16),
        copy,
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: 5, child: title),
      const SizedBox(width: 30),
      const Expanded(flex: 6, child: copy),
    ]);
  }
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.title, this.description);
  final IconData icon;
  final String title, description;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: forest),
        const SizedBox(height: 10),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(description),
      ]);
}

class _Question extends StatelessWidget {
  const _Question(this.title, this.answer);
  final String title, answer;
  @override
  Widget build(BuildContext context) => ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      childrenPadding: const EdgeInsets.only(bottom: 14),
      expandedAlignment: Alignment.centerLeft,
      children: [Text(answer)]);
}

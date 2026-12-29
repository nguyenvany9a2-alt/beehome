import '../widgets/advisor_bee.dart';
import 'operations/api.dart' as ops;
import 'operations/application.dart';
import 'operations/management.dart';
import 'operations/coupon_manager.dart';
import 'operations/maps.dart';
import 'reviews/customer_reviews.dart';
import '../widgets/bee_footer.dart';
import 'operations/order_progress.dart';
import 'operations/work_calendar.dart';
import 'package:flutter/material.dart';
import 'booking/order_buttons.dart';
import '../data/order_actions.dart';
import '../data/safe_writes.dart';
import '../widgets/bee_header.dart';
import '../widgets/service_photo.dart';
import 'home/home_page.dart';
import 'account/preferences.dart';
import 'booking/booking_flow.dart';
import 'services/service_catalog.dart';
import '../core/theme.dart';
import '../data/bee_store.dart';
import '../widgets/common.dart';
import '../widgets/bee_backdrop.dart';
import 'auth/logout_button.dart';

class BeeShell extends StatefulWidget {
  const BeeShell({
    super.key,
    required this.store,
    this.onBookingRequested,
    this.request = ops.operations,
  });
  final ops.OperationRequest request;
  final BeeStore store;
  final ValueChanged<Map<String, dynamic>>? onBookingRequested;
  @override
  State<BeeShell> createState() => _BeeShellState();
}

class _BeeShellState extends State<BeeShell> {
  final scaffoldKey = GlobalKey<ScaffoldState>();
  final pageScroll = ScrollController(keepScrollOffset: false);
  final searchController = TextEditingController();
  BeeStore get s => widget.store;
  String page = 'home', search = '', orderFilter = 'Tất cả';
  bool pinned = true, hovering = false;
  bool unread = false;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    s.addListener(changed);
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    pageScroll.dispose();
    s.removeListener(changed);
    searchController.dispose();
    super.dispose();
  }

  void go(String p) {
    if (!nav.any((n) => n.$1 == p)) return;
    scaffoldKey.currentState?.closeDrawer();
    if (pageScroll.hasClients) pageScroll.jumpTo(0);
    FocusManager.instance.primaryFocus?.unfocus();
    searchController.clear();
    setState(() {
      if (p == 'orders') orderFilter = 'Tất cả';
      page = p;
      hovering = false;
      search = '';
      error = null;
    });
  }

  void openOrder(String id) {
    go('orders');
    setState(() => search = searchController.text = id);
  }

  void scrollToTop() {
    if (!pageScroll.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context) || MediaQuery.accessibleNavigationOf(context)) {
      pageScroll.jumpTo(0);
    } else {
      pageScroll.animateTo(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOut);
    }
  }

  void toast(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> task(
    Future<void> Function() fn, {
    String success = 'Đã lưu thay đổi',
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
      toast(success);
    } catch (e) {
      if (mounted) {
        setState(() => error = beeError(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<(String, String, IconData)> get nav => [
        ('home', 'Trang chủ', Icons.home_outlined),
        ('map', 'Bản đồ người giúp việc', Icons.map_outlined),
        ...(s.admin
            ? [
                ('dashboard', 'Tổng quan', Icons.dashboard_outlined),
                (
                  'manage_services',
                  'Quản lý dịch vụ',
                  Icons.grid_view_outlined
                ),
                ('coupons', 'Mã giảm giá', Icons.local_offer_outlined),
                ('users', 'Người dùng', Icons.people_outline),
                (
                  'workers',
                  'Duyệt người giúp việc',
                  Icons.verified_user_outlined
                ),
                ('orders', 'Quản lý đơn hàng', Icons.receipt_long_outlined),
                ('services', 'Xem cửa hàng', Icons.storefront_outlined),
                ('notifications', 'Thông báo', Icons.notifications_outlined),
                ('profile', 'Hồ sơ cá nhân', Icons.person_outline),
              ]
            : s.role == 'worker'
                ? [
                    ('profile', 'Hồ sơ của tôi', Icons.person_outline),
                    ('orders', 'Công việc của tôi', Icons.work_outline),
                    ('calendar', 'Lịch làm việc', Icons.calendar_month_outlined),
                    ('myStats','Thống kê của tôi',Icons.insights_outlined),
                    (
                      'notifications',
                      'Thông báo',
                      Icons.notifications_outlined
                    ),
                  ]
                : [
                    ('services', 'Khám phá dịch vụ', Icons.grid_view_outlined),
                    ('orders', 'Đơn của tôi', Icons.receipt_long_outlined),
                    (
                      'addresses',
                      'Địa chỉ của tôi',
                      Icons.location_on_outlined
                    ),
                    ('workers', 'Người giúp việc', Icons.people_outline),
                    ('reviews', 'Đánh giá', Icons.star_outline),
                    (
                      'notifications',
                      'Thông báo',
                      Icons.notifications_outlined
                    ),
                    ('profile', 'Hồ sơ cá nhân', Icons.person_outline),
                  ])
      ];
  String get roleLabel => s.admin
      ? 'Quản trị viên'
      : s.role == 'worker'
          ? 'Người giúp việc'
          : 'Khách hàng';

  List<(String, String, IconData)> get mobileNav => s.admin
      ? [
          ('dashboard', 'Tổng quan', Icons.dashboard_outlined),
          ('orders', 'Đơn hàng', Icons.receipt_long_outlined),
          ('manage_services', 'Dịch vụ', Icons.grid_view_outlined),
          ('more', 'Thêm', Icons.menu)
        ]
      : s.role == 'worker'
          ? [
              ('profile', 'Hồ sơ', Icons.person_outline),
              ('orders', 'Công việc', Icons.work_outline),
              ('calendar', 'Lịch làm', Icons.calendar_month_outlined),
              ('more', 'Thêm', Icons.menu)
            ]
          : [
              ('services', 'Dịch vụ', Icons.grid_view_outlined),
              ('orders', 'Đơn đặt', Icons.receipt_long_outlined),
              ('profile', 'Hồ sơ', Icons.person_outline),
              ('more', 'Thêm', Icons.menu)
            ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final items = mobileNav;
    final index = items.indexWhere((n) => n.$1 == page);
    final notifications = s
        .rows('notifications')
        .where((n) => n['userId'] == s.uid && n['read'] != true)
        .length;
    final problem = error ?? s.syncError;
    final expanded = pinned || hovering;
    return Scaffold(
        key: scaffoldKey,
        drawer: wide ? null : Drawer(child: sidebar()),
        bottomNavigationBar: wide || page == 'home'
            ? null
            : NavigationBar(
                selectedIndex: index < 0 ? items.length - 1 : index,
                onDestinationSelected: (i) => items[i].$1 == 'more'
                    ? scaffoldKey.currentState?.openDrawer()
                    : go(items[i].$1),
                destinations: [
                    for (final n in items)
                      NavigationDestination(icon: Icon(n.$3), label: n.$2)
                  ]),
        body: AdvisorBee(userId: s.uid, services: () => s.rows('services'), onService: details, child: Column(children: [
          BeeHeader(
              home: () => go('home'),
              account: () => go('profile'),
              alerts: () => go('notifications'),
              map: () => go('map'),
              unread: notifications,
              menu: wide ? null : () => scaffoldKey.currentState?.openDrawer()),
          Expanded(
              child: Stack(children: [
            Positioned.fill(
                left: wide ? (pinned ? 236 : 52) : 0,
                child: Column(children: [
                  if (busy) const LinearProgressIndicator(minHeight: 2),
                  if (problem != null)
                    Material(
                        color: const Color(0xFFFBE8E3),
                        child: ListTile(
                            leading:
                                const Icon(Icons.info_outline, color: danger),
                            title: Text(problem),
                            trailing: TextButton(
                                onPressed: busy
                                    ? null
                                    : () => task(s.reload,
                                        success: 'Đã tải lại dữ liệu'),
                                child: const Text('Thử lại')))),
                  Expanded(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(
                    controller: pageScroll,
                    child: KeyedSubtree(
                      key: ValueKey(page),
                      child: page == 'home' ? homePage(box.maxHeight) : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(minHeight: box.maxHeight),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(wide ? 28 : 14, wide ? 24 : 14, wide ? 28 : 14, 28),
                              child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 1180),
                                child: page == 'services' ? content() : ReadingSurface(child: content()),
                              )),
                            ),
                          ),
                          BeeFooter(
                            home: () => go('home'),
                            toTop: scrollToTop,
                            services: nav.any((n) => n.$1 == 'services') ? () => go('services') : null,
                          ),
                        ],
                      ),
                    ),
                  ))),
                ])),
            if (wide)
              Positioned(
                  top: 0,
                  left: 0,
                  bottom: 0,
                  width: expanded ? 236 : 52,
                  child: MouseRegion(
                      onEnter: (_) {
                        if (!pinned) setState(() => hovering = true);
                      },
                      onExit: (_) {
                        if (hovering) setState(() => hovering = false);
                      },
                      child: Material(
                          color: const Color(0xF21A3C32),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(
                                    alignment: expanded
                                        ? Alignment.centerRight
                                        : Alignment.center,
                                    child: IconButton(
                                        tooltip: pinned
                                            ? 'Thu gọn thanh công cụ'
                                            : 'Ghim thanh công cụ',
                                        color: Colors.white,
                                        icon: Icon(pinned
                                            ? Icons.keyboard_double_arrow_left
                                            : Icons
                                                .keyboard_double_arrow_right),
                                        onPressed: () => setState(() {
                                              pinned = !pinned;
                                              hovering = false;
                                            }))),
                                if (expanded) Expanded(child: sidebar()),
                              ])))),
          ])),
        ])));
  }

  Widget sidebar() => ColoredBox(
      color: const Color(0xEE193D33),
      child: SafeArea(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 14, 10),
            child: Text(roleLabel,
                style: const TextStyle(
                    color: Color(0xFFD0DED3),
                    fontSize: 13,
                    fontWeight: FontWeight.w600))),
        Expanded(
            child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
              for (final n in nav)
                Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13)),
                        clipBehavior: Clip.antiAlias,
                        color: page == n.$1
                            ? const Color(0xFFE7EEDA)
                            : Colors.transparent,
                        child: ListTile(
                            selected: page == n.$1,
                            selectedColor: ink,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            textColor: Colors.white,
                            iconColor: Colors.white,
                            leading: Icon(n.$3, size: 21),
                            title: Text(n.$2,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w600)),
                            onTap: () => go(n.$1)))),
            ])),
        Divider(color: Colors.white.withValues(alpha: .2)),
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
            child: Row(children: [
              Expanded(
                  child: Text('${s.profile['name'] ?? 'Tài khoản'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w600))),
              if (s.live)
                const IconTheme(
                    data: IconThemeData(color: Colors.white),
                    child: LogoutButton()),
            ])),
      ])));

  Widget homePage(double viewportHeight) => HomePage(
        viewportHeight: viewportHeight,
        services: s.rows('services'),
        showAdvisor: false,
        onService: details,
        onExplore: s.role == 'worker' ? null : () => go('services'),
        actionLabel: s.admin
            ? 'Tổng quan vận hành'
            : s.role == 'worker'
                ? 'Công việc của tôi'
                : 'Đơn của tôi',
        onAction: () => go(s.admin ? 'dashboard' : 'orders'),
      );

  Widget content() => switch (page) {
        'map' => WorkerDirectory(showMap: true, request: widget.request),
        'myStats' => OperationsPanel(store: s, view: 'myStats', request: widget.request),
        'addresses' => addresses(),
        'profile' => profile(),
        'workers' => !s.live
            ? workers()
            : s.admin
                ? OperationsPanel(store: s, view: 'staff', request: widget.request)
                : WorkerDirectory(request: widget.request),
        'calendar' => WorkCalendar(
            jobs: s.rows('orders').where((o) => o['workerId'] == s.uid).toList(),
            request: s.live ? widget.request : null,
            onOpen: openOrder),
        'orders' => orders(),
        'reviews' => reviews(),
        'notifications' => notifications(),
        'dashboard' => dashboard(),
        'manage_services' => manageServices(),
        'coupons' when s.admin => CouponManager(request: widget.request),
        'users' => users(),
        _ => ServiceCatalog(
            records: s.rows('services'),
            onDetails: details,
            onManage: s.admin ? () => go('manage_services') : null),
      };
  Widget heading(String title, String subtitle, {Widget? action}) => Padding(
        padding: const EdgeInsets.only(bottom: 25),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 24,
          runSpacing: 14,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 7),
                Text(subtitle, style: const TextStyle(color: muted)),
              ],
            ),
            if (action != null) action,
          ],
        ),
      );
  Widget grid(List<Widget> children, {double width = 320}) => LayoutBuilder(
        builder: (c, b) {
          final cols = (b.maxWidth / (width + 18)).floor().clamp(1, 4);
          final w = (b.maxWidth - (cols - 1) * 18) / cols;
          return Wrap(
            spacing: 18,
            runSpacing: 18,
            children: children
                .map((e) => SizedBox(key: e.key, width: w, child: e))
                .toList(),
          );
        },
      );
  IconData serviceIcon(RecordData r) => r['icon'] == 'laundry'
      ? Icons.local_laundry_service_outlined
      : r['icon'] == 'sparkles'
          ? Icons.auto_awesome_outlined
          : Icons.cottage_outlined;
  Future<void> modal(String title, Widget body, {List<Widget>? actions}) =>
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(child: body),
          ),
          actions: actions ??
              [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Đóng'),
                ),
              ],
        ),
      );
  void details(RecordData r) {
    final includes = (r['includes'] is List ? r['includes'] as List : const [])
        .where((v) => '$v'.trim().isNotEmpty);
    final excludes = (r['excludes'] is List ? r['excludes'] as List : const [])
        .where((v) => '$v'.trim().isNotEmpty);
    final canBook = s.role == 'customer' &&
        r['active'] == true &&
        r['price'] is num &&
        r['duration'] is num;
    modal(
        '${r['name'] ?? 'Chi tiết dịch vụ'}',
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if ((r['description'] ?? '').toString().isNotEmpty)
            Text('${r['description']}'),
          const SizedBox(height: 14),
          if (r['price'] is num)
            InfoLine(Icons.payments_outlined, 'Đơn giá',
                '${money(r['price'])} / ${r['unit'] ?? ''}'),
          if (r['duration'] != null)
            InfoLine(
                Icons.schedule,
                r['unit'] == 'giờ' ? 'Thời lượng gợi ý' : 'Thời lượng',
                '${r['duration']} giờ'),
          for (final group in [
            ('Công việc bao gồm', includes, Icons.check_circle_outline),
            ('Không bao gồm', excludes, Icons.remove_circle_outline)
          ]) ...[
            if (group.$2.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(group.$1,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              for (final item in group.$2)
                Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(group.$3, size: 18, color: forest),
                          const SizedBox(width: 9),
                          Expanded(child: Text('$item'))
                        ]))
            ],
          ],
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng')),
          if (canBook)
            FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  booking(r);
                },
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Đặt lịch')),
        ]);
  }

  void rebook(RecordData order) {
    final id = order['serviceId'];
    final service = id is String && id.isNotEmpty
        ? s.find('services', id)
        : s.rows('services')
            .where((r) => r['active'] == true && r['name'] == order['serviceName'])
            .singleOrNull;
    if (service == null || service['active'] != true || service['price'] is! num) {
      toast('Dịch vụ này hiện đang tạm ngưng. Hãy chọn dịch vụ khác.');
      return;
    }
    booking(service, previous: order);
  }

  void booking(RecordData r, {RecordData? previous}) {
    final own = s.rows('addresses').where((a) => a['userId'] == s.uid).toList();
    if (own.isEmpty) {
      go('addresses');
      toast('Thêm địa chỉ trước khi chọn dịch vụ.');
      return;
    }
    String aid = (own.firstWhere(
      (a) => a['default'] == true,
      orElse: () => own.first,
    )['id']);
    int hours = (r['duration'] as num).toInt();
    final oldAddress = own.where((a) {
      if (previous?['addressId'] != null) return a['id'] == previous?['addressId'];
      final label = [a['detail'], a['area']].whereType<String>().where((v) => v.isNotEmpty).join(', ');
      return label == previous?['addressSnapshot'];
    }).singleOrNull;
    if (oldAddress != null) aid = oldAddress['id'];
    if (r['unit'] == 'giờ' && previous?['duration'] is num && hours <= 8) {
      hours = (previous!['duration'] as num).toInt().clamp(hours, 8);
    }
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: const Text('Địa chỉ và thời lượng'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r['name'], style: Theme.of(c).textTheme.titleLarge),
                if (previous != null) ...[
                  Text('Đặt lại đơn ${previous['id']} theo giá hiện tại. Chọn ngày và giờ mới ở bước tiếp theo.'),
                  if (oldAddress == null) const Text('Địa chỉ cũ không còn trong danh sách. Vui lòng kiểm tra địa chỉ mới.'),
                ],
                const SizedBox(height: 18),
                DropdownButtonFormField<String>(
                  initialValue: aid,
                  isExpanded: true,
                  items: own
                      .map(
                        (a) => DropdownMenuItem<String>(
                          value: a['id'],
                          child: Text(
                            '${a['label']} · ${a['detail']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => set(() => aid = v!),
                  decoration: const InputDecoration(labelText: 'Địa chỉ'),
                ),
                const SizedBox(height: 15),
                if (r['unit'] == 'giờ')
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      const Text('Thời lượng'),
                      IconButton(
                        onPressed: hours > (r['duration'] as num)
                            ? () => set(() => hours--)
                            : null,
                        icon: const Icon(Icons.remove),
                      ),
                      Text('$hours giờ'),
                      IconButton(
                        onPressed: hours < 8 ? () => set(() => hours++) : null,
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                const SizedBox(height: 18),
                Text(
                  'Ước tính: ${money((r['price'] as num) * (r['unit'] == 'giờ' ? hours : 1))}',
                  style: Theme.of(c).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Bước tiếp theo, chọn ngày và giờ làm việc.',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: () {
                final draft = {
                  'serviceId': r['id'],
                  'addressId': aid,
                  'duration': hours,
                };
                Navigator.pop(c);
                final proceed = widget.onBookingRequested;
                if (proceed == null) {
                  startBooking(s, draft);
                } else {
                  proceed(draft);
                }
              },
              child: const Text('Chọn ngày làm'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> confirm(String title, String text, VoidCallback yes) =>
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(c);
                yes();
              },
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      );
  void form(
    String title,
    Map<String, String> initial,
    Map<String, String> labels,
    Future<void> Function(Map<String, String>) save, {
    Set<String> optional = const {},
    Set<String> numbers = const {},
    Widget Function(BuildContext, StateSetter)? extra,
  }) {
    final key = GlobalKey<FormState>();
    final values = {...initial};
    bool saving = false;
    String? message;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) {
        return StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Form(
                  key: key,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            message!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                      ...labels.entries.map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: TextFormField(
                            initialValue: initial[e.key],
                            onChanged: (v) => values[e.key] = v.trim(),
                            maxLines: e.key == 'description' ||
                                    e.key == 'bio' ||
                                    e.key == 'includes' ||
                                    e.key == 'excludes'
                                ? 3
                                : 1,
                            keyboardType: numbers.contains(e.key)
                                ? TextInputType.number
                                : TextInputType.text,
                            decoration: InputDecoration(labelText: e.value),
                            validator: (v) {
                              v = v?.trim() ?? '';
                              if (v.isEmpty && !optional.contains(e.key)) {
                                return 'Vui lòng nhập ${e.value.toLowerCase()}';
                              }
                              final limit = switch (e.key) {
                                'label' => 80,
                                'contact' || 'area' => 120,
                                'detail' => 400,
                                'note' || 'reason' => 500,
                                'name' => 150,
                                _ => 1500
                              };
                              if (v.length > limit) {
                                return 'Tối đa $limit ký tự';
                              }
                              if (numbers.contains(e.key) &&
                                  (num.tryParse(v) == null ||
                                      num.parse(v) <= 0)) {
                                return 'Nhập số lớn hơn 0';
                              }
                              if (e.key == 'phone' &&
                                  !RegExp(r'^0\d{9}$').hasMatch(v)) {
                                return 'Số điện thoại gồm 10 số, bắt đầu bằng 0';
                              }
                              if ((e.key == 'imageUrl' ||
                                      e.key == 'avatarUrl') &&
                                  v.isNotEmpty &&
                                  !v.startsWith('https://')) {
                                return 'Dùng liên kết ảnh HTTPS';
                              }
                              return null;
                            },
                          ),
                        ),
                      ),
                      if(extra!=null) extra(c,set),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(c),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!key.currentState!.validate()) return;
                        set(() => saving = true);
                        try {
                          await save(
                            values,
                          );
                          if (c.mounted) {
                            Navigator.pop(c);
                            toast('Đã lưu thay đổi');
                          }
                        } catch (e) {
                          if (c.mounted) {
                            set(() {
                              message = beeError(e);
                              saving = false;
                            });
                          }
                        }
                      },
                child: Text(saving ? 'Đang lưu…' : 'Lưu thay đổi'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget addresses() {
    final list =
        s.rows('addresses').where((a) => a['userId'] == s.uid).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'Địa chỉ của tôi',
          'Chọn địa chỉ mặc định để đặt lịch nhanh hơn.',
          action: FilledButton.icon(
            onPressed: () => editAddress(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm địa chỉ'),
          ),
        ),
        if (list.isEmpty)
          const EmptyView(
            'Bạn chưa có địa chỉ',
            'Thêm địa chỉ đầu tiên để chuẩn bị đặt dịch vụ.',
          )
        else
          grid(
            list
                .map(
                  (a) => Panel(
                    key: ValueKey(a['id']),
                    reveal: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.home_outlined),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                a['label'],
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            if (a['default'] == true) const Tag('Mặc định'),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(a['detail']),
                        Text(a['area'], style: const TextStyle(color: muted)),
                        const SizedBox(height: 15),
                        Text(
                          '${a['contact']} · ${a['phone']}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        if ((a['note'] ?? '').isNotEmpty)
                          Text(
                            a['note'],
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        const SizedBox(height: 16),
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => editAddress(a),
                              child: const Text('Chỉnh sửa'),
                            ),
                            if (a['default'] != true)
                              TextButton(
                                onPressed: () => task(
                                  () => s.saveAddress({...a, 'default': true}),
                                ),
                                child: const Text('Đặt mặc định'),
                              ),
                            IconButton(
                              tooltip: 'Xóa địa chỉ',
                              onPressed: () => confirm(
                                'Xóa địa chỉ?',
                                'Địa chỉ trong các đơn đã đặt vẫn được giữ nguyên.',
                                () => task(() => s.deleteAddress(a['id'])),
                              ),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
            width: 420,
          ),
      ],
    );
  }

  void editAddress([RecordData? a]) {
    a ??= {
      'label': 'Nhà riêng',
      'contact': s.profile['name'],
      'phone': s.profile['phone'],
      'detail': '',
      'area': 'TP. Hồ Chí Minh',
      'note': '',
      'default': false,
    };
    final row = a;
    var pin=latLng(row['point']);
    var pickedAgain = false;
    form(
      'Địa chỉ của bạn',
      {
        for (final k in ['label', 'contact', 'phone', 'detail', 'area', 'note'])
          k: '${row[k] ?? ''}',
      },
      {
        'label': 'Tên gợi nhớ',
        'contact': 'Người liên hệ',
        'phone': 'Số điện thoại',
        'detail': 'Địa chỉ chi tiết',
        'area': 'Khu vực',
        'note': 'Hướng dẫn tìm nhà',
      },
      (v) async {
        final detail=v['detail']!.trim();
        final changedLocation = detail != row['detail'] || v['area']!.trim() != row['area'];
        final location = pickedAgain || !changedLocation ? pin : null;
        if(detail.length<5 && location==null) throw StateError('Nhập địa chỉ chi tiết hoặc chọn vị trí trên bản đồ.');
        final updated = {...row, ...v}..remove('point');
        await s.saveAddress({...updated, if(location!=null)'point':coordinates(location),
          'detail': detail.length>=5?detail:'Vị trí ghim ${location!.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}'});
      },
      extra:(c,set)=>OutlinedButton.icon(icon:const Icon(Icons.location_on_outlined),
        label:Text(pin==null?'Chọn trên bản đồ':'Đã ghim địa chỉ · chỉnh sửa'),onPressed:()async{
          final p=await choosePoint(c,pin);if(c.mounted && p!=null)set(() {pin=p; pickedAgain=true;});
        }),
      optional: {'note','detail'},
    );
  }

  Widget profile() {
    final p = s.profile;
    final w = s.find('worker_profiles', s.uid);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (s.role == 'worker' && s.live) ...[
          WorkerApplication(store: s, request: widget.request),
          const SizedBox(height: 24),
        ],
        heading(
          s.role == 'worker' && s.live ? 'Tài khoản cá nhân' : 'Hồ sơ của tôi',
          'Cập nhật thông tin liên hệ và ảnh đại diện.',
        ),
        grid([
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AccountAvatar(profile: p),
                const SizedBox(height: 18),
                Text(p['name'], style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(p['email'] ?? '', style: const TextStyle(color: muted)),
                Text(p['phone'] ?? ''),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => form(
                    'Chỉnh sửa hồ sơ',
                    {
                      for (final k in ['name', 'phone']) k: '${p[k] ?? ''}',
                    },
                    {
                      'name': 'Họ tên',
                      'phone': 'Số điện thoại',
                    },
                    (v) => s.save(
                      'users',
                      s.live ? {'id': s.uid, ...v} : {...p, ...v},
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Chỉnh sửa hồ sơ'),
                ),
              ],
            ),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tài khoản',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                ),
                const SizedBox(height: 15),
                Text(
                  'Vai trò · $roleLabel',
                ),
                const SizedBox(height: 18),
                if (s.role == 'customer')
                  OutlinedButton.icon(
                    onPressed: () => go('addresses'),
                    icon: const Icon(Icons.location_on_outlined),
                    label: const Text('Quản lý địa chỉ'),
                  ),
              ],
            ),
          ),
        ], width: 400),
        const SizedBox(height: 18),
        AccountPreferences(store: s),

        if (s.role == 'worker' && !s.live) ...[
          const SizedBox(height: 24),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Hồ sơ nghề nghiệp',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Tag(w?['approval'] == null || w?['approval'] == 'pending'
                        ? 'Chờ duyệt'
                        : statusLabel(w?['approval'])),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Kỹ năng: ${w?['skills'] ?? ''}'),
                Text('Khu vực: ${w?['area'] ?? ''}'),
                Text('Kinh nghiệm: ${w?['experience'] ?? ''}'),
                Text(w?['bio'] ?? ''),
                if (w?['approval'] == 'rejected')
                  Text(
                    'Lý do: ${w?['reason']}',
                    style: const TextStyle(color: Colors.red),
                  ),
                const SizedBox(height: 18),
                OutlinedButton(
                  onPressed: () => form(
                    'Cập nhật hồ sơ nghề nghiệp',
                    {
                      for (final k in ['skills', 'area', 'experience', 'bio'])
                        k: '${w?[k] ?? ''}',
                    },
                    {
                      'skills': 'Kỹ năng',
                      'area': 'Khu vực hoạt động',
                      'experience': 'Kinh nghiệm',
                      'bio': 'Giới thiệu',
                    },
                    (v) => s.save('worker_profiles', {
                      'id': s.uid,
                      ...v,
                      'name': p['name'],
                      'approval': 'pending',
                      'reason': '',
                    }),
                  ),
                  child: const Text('Chỉnh sửa và gửi duyệt'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget workers() {
    final list = s
        .rows('worker_profiles')
        .where(
          (w) =>
              (s.admin || w['approval'] == 'approved') &&
              folded('${w['name'] ?? ''}').contains(folded(search)),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          s.admin ? 'Duyệt người giúp việc' : 'Người giúp việc BeeHome',
          s.admin
              ? 'Kiểm tra hồ sơ trước khi cho phép nhận việc.'
              : 'Xem kỹ năng, khu vực hoạt động và đánh giá từ các đơn đã hoàn thành.',
        ),
        TextField(
          controller: searchController,
          onChanged: (v) => setState(() => search = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Tìm theo tên',
          ),
        ),
        const SizedBox(height: 20),
        if (list.isEmpty)
          const EmptyView('Chưa có hồ sơ phù hợp', 'Thử tìm kiếm với tên khác.')
        else
          grid(
            list
                .map(
                  (w) => Panel(
                    key: ValueKey(w['id']),
                    reveal: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: Color(0xFFEAF0E6),
                              child: Icon(Icons.person_outline, color: ink),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                w['name'],
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 15),
                        Tag(
                            w['approval'] == 'pending'
                                ? 'Chờ duyệt'
                                : statusLabel(w['approval']),
                            color: statusColor(w['approval'])),
                        const SizedBox(height: 12),
                        Text(
                          [
                            if ((w['experience'] ?? '').toString().isNotEmpty)
                              '${w['experience']} kinh nghiệm',
                            if ((w['area'] ?? '').toString().isNotEmpty)
                              '${w['area']}'
                          ].join(' · '),
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        if ((w['skills'] ?? '').toString().isNotEmpty)
                          Text('${w['skills']}'),
                        Text(
                          '${w['bio'] ?? ''}',
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          (w['reviewCount'] ?? 0) == 0
                              ? 'Chưa có đánh giá'
                              : '★ ${(w['rating'] as num).toStringAsFixed(1)} · ${w['reviewCount']} đánh giá',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (s.admin && w['approval'] == 'pending') ...[
                          const SizedBox(height: 15),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton(
                                onPressed: w['approval'] == 'approved'
                                    ? null
                                    : () => task(
                                          () => s.approve(w['id'], true, ''),
                                        ),
                                child: const Text('Duyệt'),
                              ),
                              OutlinedButton(
                                onPressed: () => form(
                                  'Từ chối hồ sơ',
                                  {'reason': ''},
                                  {'reason': 'Lý do từ chối'},
                                  (v) =>
                                      s.approve(w['id'], false, v['reason']!),
                                ),
                                child: const Text('Từ chối'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                )
                .toList(),
            width: 360,
          ),
      ],
    );
  }

  Widget orders() {
    final own = [
      ...s.rows('orders'),
      if(s.role=='worker') ...s.rows('invitations').where((o)=>s.find('orders',o['id'])==null && s.find('job_offers',o['id'])==null).map((o)=>{...o,'invited':true}),
      if (s.role == 'worker')
        ...s.rows('job_offers').where((o) => s.find('orders', o['id']) == null)
    ]
        .where((o) =>
            s.admin ||
            o[s.role == 'worker' ? 'workerId' : 'customerId'] == s.uid ||
            (s.role == 'worker' && o['status'] == 'pending'))
        .toList();
    final list = own
        .where((o) =>
            (orderFilter == 'Tất cả' || o['status'] == orderFilter ||
                orderFilter == 'cases' && (o['caseStates'] as Map? ?? {}).values.any((v) => v != 'resolved')) &&
            folded("${o['id']} ${o['serviceName']}")
                .contains(folded(search.trim())))
        .toList()
      ..sort((a, b) {
        if (s.role == 'worker') {
          final offeredA = a['status'] == 'pending',
              offeredB = b['status'] == 'pending';
          if (offeredA != offeredB) return offeredA ? -1 : 1;
          if (offeredA) {
            return "${a['date']} ${a['time']}"
                .compareTo("${b['date']} ${b['time']}");
          }
        }
        return "${b['createdAt'] ?? ''}".compareTo("${a['createdAt'] ?? ''}");
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      heading(
          s.admin
              ? 'Quản lý đơn hàng'
              : s.role == 'worker'
                  ? 'Công việc của tôi'
                  : 'Đơn dịch vụ của tôi',
          s.role == 'worker' &&
                  s.find('worker_profiles', s.uid)?['approval'] != 'approved'
              ? 'Hoàn tất hồ sơ nghề nghiệp và chờ quản trị viên duyệt để xem việc đang mở.'
              : 'Xem lịch làm việc và tiến độ của từng đơn.'),
      TextField(
          controller: searchController,
          onChanged: (v) => setState(() => search = v),
          decoration: const InputDecoration(
              hintText: 'Tìm mã đơn, dịch vụ', prefixIcon: Icon(Icons.search))),
      const SizedBox(height: 10),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final v in [
              'Tất cả',
              if (s.admin) 'cases',
              'pending',
              'accepted',
              'enroute',
              'arrived',
              'working',
              'checking',
              'rework',
              'awaitingPayment',
              'completed',
              'cancelled'
            ])
              Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                      showCheckmark: false,
                      selected: v == orderFilter,
                      onSelected: (_) => setState(() => orderFilter = v),
                      label: Text(v == 'Tất cả' ? v : statusLabel(v)))),
          ])),
      const SizedBox(height: 16),
      if (list.isEmpty)
        EmptyView(
            own.isEmpty ? 'Chưa có đơn dịch vụ' : 'Chưa tìm thấy đơn',
            own.isEmpty
                ? 'Lịch làm việc sẽ xuất hiện tại đây khi có đơn.'
                : 'Thử đổi trạng thái hoặc tìm theo mã đơn.',
            icon: Icons.event_note_outlined,
            action: own.isEmpty && s.role == 'customer'
                ? OutlinedButton(
                    onPressed: () => go('services'),
                    child: const Text('Xem dịch vụ'))
                : own.isNotEmpty
                    ? TextButton(
                        onPressed: () => setState(() {
                              searchController.clear();
                              search = '';
                              orderFilter = 'Tất cả';
                            }),
                        child: const Text('Hiện tất cả đơn'))
                    : null),
      for (final o in list)
        Padding(
            key: ValueKey(o['id']),
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
                reveal: true,
                padding: 18,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 12,
                          runSpacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('Đơn ${o['id']}',
                                style: const TextStyle(
                                    color: muted,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12)),
                            Tag(statusLabel(o['status']),
                                color: statusColor(o['status'])),
                          ]),
                      const SizedBox(height: 10),
                      if (o['series'] is Map)
                        Text("${o['series']['cadence'] == 'weekly' ? 'Hằng tuần' : 'Hằng tháng'} · Buổi ${o['series']['index']}/${o['series']['count']} · ${o['series']['id']}",
                            style: const TextStyle(color: muted)),
                      Row(children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(width: 66, height: 74, child: ServicePhoto(o))),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${o['serviceName'] ?? 'Dịch vụ'}',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 6),
                          Wrap(spacing: 18, runSpacing: 6, children: [
                        if (displaySchedule(o).isNotEmpty)
                          Text(displaySchedule(o),
                              style: const TextStyle(color: muted)),
                        if (o['total'] is num)
                          Text(money(o['total']),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          ]),
                        ])),
                      ]),
                      if (o['discount'] is num && (s.admin || o['customerId'] == s.uid))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text("Mã ${o['couponCode']} · Đã giảm ${money(o['discount'])}",
                              style: const TextStyle(color: forest, fontWeight: FontWeight.w600))),
                      const SizedBox(height: 14),
                      const Divider(),
                      const SizedBox(height: 8),
                      Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton.icon(
                                onPressed: () => orderDetail(o),
                                icon: const Icon(Icons.article_outlined,
                                    size: 17),
                                label: const Text('Chi tiết')),
                            if (o['customerId'] == s.uid && o['status'] == 'completed')
                              OutlinedButton.icon(
                                  onPressed: () => rebook(o),
                                  icon: const Icon(Icons.replay_rounded),
                                  label: const Text('Đặt lại dịch vụ')),
                            if(o['inAppVersion']!=2 && !(s.live && s.role=='worker' && o['status']=='pending')) OrderButtons(store: s, order: o),
                            if (s.live &&
                                s.admin &&
                                o['status'] == 'pending' &&
                                o['inAppVersion'] != 1 && o['inAppVersion'] != 2)
                              TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => task(
                                          () => s.publishOffer(o['id']),
                                          success:
                                              'Đơn đã mở cho người giúp việc'),
                                  child: const Text('Mở nhận việc cho đơn cũ')),
                            if (o['customerId'] == s.uid &&
                                o['status'] == 'completed' &&
                                s.find('reviews', o['id']) == null)
                              FilledButton(
                                  onPressed: () => reviewDialog(o),
                                  child: const Text('Đánh giá')),
                          ]),
                      if(o['inAppVersion']==2 || (s.live && s.role=='worker' && o['status']=='pending'))
                        OrderProgress(key:ValueKey('progress-${o['id']}'),store:s,order:o,request:widget.request),
                    ]))),
    ]);
  }

  void orderDetail(RecordData o) => modal(
      'Chi tiết đơn ${o['id']}',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${o['serviceName'] ?? 'Dịch vụ'}',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Align(
            alignment: Alignment.centerLeft,
            child:
                Tag(statusLabel(o['status']), color: statusColor(o['status']))),
        const SizedBox(height: 12),
        InfoLine(
            Icons.calendar_today_outlined, 'Lịch làm việc', displaySchedule(o)),
        if (o['duration'] != null)
          InfoLine(Icons.timer_outlined, 'Thời lượng', '${o['duration']} giờ'),
        InfoLine(Icons.person_outline, 'Người giúp việc',
            '${o['workerName'] ?? 'Chưa có người nhận'}'),
        if (o['area'] != null && o['addressSnapshot'] == null)
          InfoLine(Icons.map_outlined, 'Khu vực', o['area']),
        if ((o['contactPhone'] ?? '').toString().isNotEmpty)
          InfoLine(Icons.phone_outlined, 'Người liên hệ',
              "${o['contactName']} · ${o['contactPhone']}"),
        if ((o['entryNote'] ?? '').toString().isNotEmpty)
          InfoLine(
              Icons.directions_outlined, 'Hướng dẫn tìm nhà', o['entryNote']),
        if (o['addressSnapshot'] != null)
          InfoLine(Icons.location_on_outlined, 'Địa chỉ lúc đặt',
              '${o['addressSnapshot']}'),
        const Divider(),
        if (o['discount'] is num && o['subtotal'] is num &&
            (s.admin || o['customerId'] == s.uid)) ...[
          InfoLine(Icons.receipt_outlined, 'Trước khi giảm', money(o['subtotal'])),
          InfoLine(Icons.local_offer_outlined, 'Mã ${o['couponCode']}', '−${money(o['discount'])}'),
        ],
        if (o['total'] is num)
          InfoLine(Icons.payments_outlined, 'Giá đã chốt', money(o['total'])),
        if (s.find('payments', o['id']) case final payment?)
          InfoLine(Icons.request_quote_outlined, payment['method']=='bank'?'Phiếu thu chuyển khoản':'Phiếu thu tiền mặt',
              "${payment['orderId']} · ${money(payment['amount'])}"),
        if (o['paymentStatus'] != null)
          InfoLine(Icons.receipt_outlined, 'Thanh toán',
              statusLabel(o['paymentStatus'])),
      ]));

  String displaySchedule(RecordData order) {
    final raw = '${order['date'] ?? ''}';
    final date = DateTime.tryParse(raw);
    final label = date == null
        ? raw
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    final time = '${order['time'] ?? ''}'.trim();
    return [label, time].where((s) => s.isNotEmpty).join(' · ');
  }

  Widget reviews() {
    final orders = s.rows('orders').where((o) =>
        o['customerId'] == s.uid && o['status'] == 'completed').toList();
    return CustomerReviews(orders: orders, reviews: {
      for (final r in s.rows('reviews').where((r) => r['customerId'] == s.uid))
        (r['orderId'] ?? r['id']).toString(): r
    }, write: reviewDialog);
  }

  void reviewDialog(RecordData o) {
    int stars = 0;
    bool publish=false;
    String? err;
    bool sending = false;
    String comment = '';
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: Text('${o['workerName'] ?? ''}'.trim().isEmpty ? 'Đánh giá buổi làm' : 'Đánh giá ${o['workerName']}'),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text([o['serviceName'], if (reviewOrderLabel(o).isNotEmpty) reviewOrderLabel(o)].join(' · ')),
                const SizedBox(height: 18),
                Wrap(
                  children: List.generate(
                    5,
                    (i) => IconButton(
                      tooltip: '${i + 1} sao',
                      onPressed: sending ? null : () => set(() {stars = i + 1; err = null;}),
                      icon: Icon(
                        i < stars ? Icons.star : Icons.star_border,
                        color: const Color(0xFFAA7600),
                        size: 32,
                      ),
                    ),
                  ),
                ),
                Text(['Chọn số sao', 'Rất không hài lòng', 'Chưa hài lòng', 'Tạm ổn', 'Hài lòng', 'Rất hài lòng'][stars],
                    style: const TextStyle(color: forest, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                TextField(
                  enabled: !sending,
                  onChanged: (v) => comment = v,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Nhận xét (tùy chọn)',
                    hintText: 'Bạn hài lòng hoặc muốn cải thiện điều gì?',
                  ),
                ),
                if(s.live) CheckboxListTile(title:const Text('Chia sẻ sao và nhận xét ẩn danh trên hồ sơ người giúp việc'),value:publish,onChanged:sending?null:(v)=>set(()=>publish=v==true)),
                if (err != null)
                  Text(err!, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(c),
              child: const Text('Để sau'),
            ),
            FilledButton(
              onPressed: sending
                  ? null
                  : () async {
                      if (stars == 0) {
                        set(() => err = 'Vui lòng chọn số sao.');
                        return;
                      }
                      set(() => sending = true);
                      try {
                        if(s.live) {
                          await widget.request('review',{'id':o['id'],'stars':stars,'comment':comment,'publish':publish});
                        } else { await s.review(o['id'], stars, comment); }
                        if (c.mounted) {
                          Navigator.pop(c);
                          toast('Cảm ơn bạn đã chia sẻ trải nghiệm!');
                        }
                      } catch (e) {
                        if (c.mounted) {
                          set(() {
                            err = beeError(e);
                            sending = false;
                          });
                        }
                      }
                    },
              child: Text(sending ? 'Đang gửi…' : 'Gửi đánh giá'),
            ),
          ],
        ),
      ),
    );
  }

  Widget notifications() {
    final list = s
        .rows('notifications')
        .where(
          (n) => n['userId'] == s.uid && (!unread || n['read'] != true),
        )
        .toList()
      ..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'Thông báo',
          'Cập nhật về đơn dịch vụ và tài khoản của bạn.',
          action: TextButton.icon(
            onPressed: s
                    .rows('notifications')
                    .any((n) => n['userId'] == s.uid && n['read'] != true)
                ? () =>
                    task(() => s.markRead(), success: 'Đã đọc tất cả thông báo')
                : null,
            icon: const Icon(Icons.done_all),
            label: const Text('Đánh dấu tất cả đã đọc'),
          ),
        ),
        if(s.admin && s.live) ComposeNotice(store:s),
        Wrap(
          spacing: 10,
          children: [
            ChoiceChip(
              label: const Text('Tất cả'),
              selected: !unread,
              onSelected: (_) => setState(() => unread = false),
            ),
            ChoiceChip(
              label: const Text('Chưa đọc'),
              selected: unread,
              onSelected: (_) => setState(() => unread = true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (const String.fromEnvironment('FIREBASE_VAPID_KEY').isNotEmpty)
          OutlinedButton.icon(
            onPressed: () =>
                task(s.enablePush, success: 'Đã bật thông báo trình duyệt'),
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Bật thông báo trình duyệt'),
          ),
        const SizedBox(height: 20),
        if (list.isEmpty)
          const EmptyView(
            'Bạn đã cập nhật tất cả',
            'Thông báo mới sẽ xuất hiện tại đây.',
          )
        else
          ...list.map(
            (n) => Padding(
              key: ValueKey(n['id']),
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                reveal: true,
                padding: 8,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        n['read'] == true ? cream : const Color(0xFFFFE9A3),
                    child: const Icon(Icons.notifications_none, color: ink),
                  ),
                  title: Text(
                    n['title'],
                    style: TextStyle(
                      fontWeight:
                          n['read'] == true ? FontWeight.w400 : FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    '${n['body']}\n${n['createdAt'].toString().split('T').first}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await task(
                      () => s.markRead(n['id']),
                      success: 'Đã đọc thông báo',
                    );
                    final o = s.find('orders', n['orderId'] ?? '');
                    if (o != null && mounted) {
                      if (o['inAppVersion'] == 2) {
                        openOrder(o['id']);
                      } else {
                        orderDetail(o);
                      }
                    }
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget dashboard() {
    if (!s.admin) {
      return const EmptyView(
        'Không có quyền',
        'Trang này dành cho quản trị viên.',
      );
    }
    if (s.live) {
      return OperationsPanel(
        store: s, view: 'stats', request: widget.request,
        onStaff: () => go('workers'),
        onOrders: () => go('orders'),
        onCases: () {
          go('orders');
          setState(() => orderFilter = 'cases');
        },
        onServices: () => go('manage_services'),
      );
    }
    final all = s.rows('orders');
    final done = all.where((o) => o['status'] == 'completed');
    final total = done.fold<num>(0, (v, o) => v + (o['total'] as num));
    final pending = s
        .rows('worker_profiles')
        .where((w) => w['approval'] == 'pending')
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'Tổng quan vận hành',
          'Đơn dịch vụ, khách hàng và hồ sơ cần duyệt.',
          action: OutlinedButton.icon(
            onPressed: () => task(s.reload, success: 'Đã cập nhật dữ liệu'),
            icon: const Icon(Icons.refresh),
            label: const Text('Làm mới'),
          ),
        ),
        grid(
          [
            ('Tổng số đơn', '${all.length}', Icons.receipt_long_outlined),
            (
              'Giá trị đơn hoàn thành',
              money(total),
              Icons.payments_outlined,
            ),
            (
              'Khách hàng',
              '${s.rows('users').where((u) => u['role'] == 'customer').length}',
              Icons.people_outline,
            ),
            ('Hồ sơ chờ duyệt', '$pending', Icons.fact_check_outlined),
          ]
              .map(
                (x) => Panel(
                  key: ValueKey(x.$1),
                  reveal: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(x.$3, color: muted),
                      const SizedBox(height: 20),
                      Text(
                        x.$2,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      Text(
                        x.$1,
                        style: const TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
          width: 210,
        ),
        const SizedBox(height: 24),
        grid([
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trạng thái công việc',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 25),
                ...[
                  'pending',
                  'accepted',
                  'working',
                  'completed',
                  'cancelled',
                ].map((state) {
                  final count = all.where((o) => o['status'] == state).length;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(statusLabel(state)),
                            const Spacer(),
                            Text('$count'),
                          ],
                        ),
                        const SizedBox(height: 9),
                        LinearProgressIndicator(
                          value: all.isEmpty ? 0 : count / all.length,
                          minHeight: 9,
                          backgroundColor: cream,
                          color: state == 'completed' ? ink : honey,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cần bạn quan tâm',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 20),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text('$pending hồ sơ đang chờ duyệt'),
                  subtitle: const Text('Kiểm tra kỹ năng và khu vực hoạt động'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => go('workers'),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.storefront_outlined),
                  title: const Text('Danh mục dịch vụ'),
                  subtitle: const Text('Cập nhật giá và phạm vi công việc'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => go('manage_services'),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Thống kê toàn bộ dữ liệu hiện tải. Giá trị đơn hoàn thành không phải doanh thu hoa hồng của nền tảng.',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
          ),
        ], width: 420),
      ],
    );
  }

  Widget manageServices() {
    if (!s.admin) {
      return const EmptyView(
        'Không có quyền',
        'Chỉ quản trị viên được quản lý dịch vụ.',
      );
    }
    final list = s.rows('services');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'Quản lý dịch vụ',
          'Cập nhật giá, phạm vi công việc và trạng thái nhận lịch.',
          action: FilledButton.icon(
            onPressed: () => editService(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm dịch vụ'),
          ),
        ),
        if (list.isEmpty)
          const EmptyView('Danh mục đang trống',
              'Chọn Thêm dịch vụ để nhập thông tin và đơn giá.',
              icon: Icons.grid_view_outlined),
        ...list.map(
          (r) => Padding(
            key: ValueKey(r['id']),
            padding: const EdgeInsets.only(bottom: 14),
            child: Panel(
              reveal: true,
              padding: 18,
              child: Wrap(
                spacing: 22,
                runSpacing: 15,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(serviceIcon(r), size: 35),
                  SizedBox(
                    width: 250,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r['name'],
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${money(r['price'])}/${r['unit']}',
                          style: const TextStyle(color: muted),
                        ),
                      ],
                    ),
                  ),
                  Tag(r['active'] == true ? 'Đang cung cấp' : 'Tạm ngừng'),
                  OutlinedButton.icon(
                    onPressed: () => editService(r),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Chỉnh sửa'),
                  ),
                  TextButton(
                    onPressed: () => confirm(
                      r['active'] == true
                          ? 'Ngừng cung cấp dịch vụ?'
                          : 'Mở lại dịch vụ?',
                      'Giá và thông tin trong đơn đã đặt không bị thay đổi.',
                      () => task(
                        () => s.save('services', {
                          ...r,
                          'active': r['active'] != true,
                        }),
                      ),
                    ),
                    child: Text(r['active'] == true ? 'Tạm ngừng' : 'Mở lại'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void editService([RecordData? r]) {
    r ??= {
      'name': '',
      'category': 'Dọn dẹp',
      'price': '',
      'unit': 'giờ',
      'duration': 2,
      'description': '',
      'includes': <String>[],
      'excludes': <String>[],
      'imageUrl': '',
      'active': true,
      'icon': 'home',
      'tag': 'Dịch vụ mới',
    };
    final row = r;
    form(
      'Thông tin dịch vụ',
      {
        'name': '${row['name']}',
        'category': '${row['category']}',
        'price': '${row['price']}',
        'unit': '${row['unit']}',
        'duration': '${row['duration']}',
        'description': '${row['description']}',
        'includes': (row['includes'] as List).join('\n'),
        'excludes': (row['excludes'] as List).join('\n'),
        'imageUrl': '${row['imageUrl'] ?? ''}',
      },
      {
        'name': 'Tên dịch vụ',
        'category': 'Loại: Dọn dẹp hoặc Giặt ủi',
        'price': 'Đơn giá (đồng)',
        'unit': 'Đơn vị: giờ hoặc gói',
        'duration': 'Thời lượng tối thiểu (giờ)',
        'description': 'Mô tả',
        'includes': 'Bao gồm (mỗi dòng một mục)',
        'excludes': 'Không bao gồm (mỗi dòng một mục)',
        'imageUrl': 'Liên kết ảnh HTTPS',
      },
      (v) async {
        if (!['giờ', 'gói'].contains(v['unit'])) {
          throw StateError('Đơn vị chỉ nhận giờ hoặc gói.');
        }
        final h = int.tryParse(v['duration']!);
        if (h == null || h < 1 || h > 8) {
          throw StateError('Thời lượng phải là số nguyên từ 1 đến 8.');
        }
        await s.save('services', {
          ...row,
          ...v,
          'price': num.parse(v['price']!),
          'duration': h,
          'includes': v['includes']!
              .split('\n')
              .where((x) => x.trim().isNotEmpty)
              .toList(),
          'excludes': v['excludes']!
              .split('\n')
              .where((x) => x.trim().isNotEmpty)
              .toList(),
        });
      },
      optional: {'imageUrl', 'excludes'},
      numbers: {'price', 'duration'},
    );
  }

  Widget users() {
    if (!s.admin) {
      return const EmptyView(
        'Không có quyền',
        'Trang này dành cho quản trị viên.',
      );
    }
    final list = s
        .rows('users')
        .where(
          (u) => folded('${u['name']} ${u['email']}').contains(folded(search)),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading('Người dùng', 'Quản lý tài khoản và trạng thái hoạt động.'),
        TextField(
          controller: searchController,
          onChanged: (v) => setState(() => search = v),
          decoration: const InputDecoration(
            hintText: 'Tìm theo tên hoặc email',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 20),
        if (list.isEmpty)
          const EmptyView('Chưa tìm thấy người dùng',
              'Tài khoản phù hợp với từ khóa sẽ xuất hiện tại đây.',
              icon: Icons.people_outline),
        ...list.map(
          (u) => Padding(
            key: ValueKey(u['id']),
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              reveal: true,
              child: Wrap(
                spacing: 20,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 280,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u['name'],
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(u['email'], style: const TextStyle(color: muted)),
                      ],
                    ),
                  ),
                  Tag(
                    u['role'] == 'worker'
                        ? 'Người giúp việc'
                        : u['role'] == 'admin'
                            ? 'Quản trị viên'
                            : 'Khách hàng',
                  ),
                  Tag(statusLabel(u['status']),
                      color: statusColor(u['status'])),
                  TextButton(
                    onPressed: u['id'] == s.uid || u['role'] == 'admin'
                        ? null
                        : () => confirm(
                              u['status'] == 'blocked'
                                  ? 'Mở khóa tài khoản?'
                                  : 'Khóa tài khoản?',
                              'Thay đổi trạng thái quyền sử dụng tài khoản này.',
                              () => task(
                                () => s.setUserStatus(
                                  u['id'],
                                  u['status'] == 'blocked'
                                      ? 'active'
                                      : 'blocked',
                                ),
                              ),
                            ),
                    child: Text(
                      u['status'] == 'blocked' ? 'Mở khóa' : 'Khóa tài khoản',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

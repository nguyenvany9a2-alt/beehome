import '../../widgets/advisor_bee.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../data/bee_store.dart';
import '../../core/theme.dart';
import '../../widgets/bee_header.dart';
import 'home_page.dart';

class GuestHome extends StatefulWidget {
  const GuestHome({super.key, required this.login, this.catalog});
  final VoidCallback login;
  final Stream<List<RecordData>>? catalog;
  @override
  State<GuestHome> createState() => _GuestHomeState();
}

class _GuestHomeState extends State<GuestHome> {
  final scroll = ScrollController(keepScrollOffset: false);
  Stream<List<RecordData>> query() =>
      widget.catalog ??
      FirebaseFirestore.instance
          .collection('services')
          .where('active', isEqualTo: true)
          .snapshots()
          .map((snap) => [
                for (final d in snap.docs) {...d.data(), 'id': d.id}
              ]);
  late var stream = query();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void details(RecordData item) {
    showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
                scrollable: true,
                title: Text('${item['name']}'),
                content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item['price'] is num
                          ? '${money(item['price'])} / ${item['unit']}'
                          : 'Liên hệ BeeHome'),
                      const SizedBox(height: 12),
                      Text('${item['description'] ?? ''}'),
                      for (final line in (item['includes'] as List? ?? []))
                        Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Text('• $line')),
                    ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Đóng')),
                  FilledButton(
                      onPressed: () {
                        Navigator.pop(c);
                        widget.login();
                      },
                      child: const Text('Đăng nhập để đặt lịch'))
                ]));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<RecordData>>(
        stream: stream,
        builder: (c, snap) => Scaffold(
          body: AdvisorBee(
            services: () => snap.data ?? const [],
            onService: details,
            child: Column(children: [
              BeeHeader(
                signedIn: false,
                home: () {
                  if (scroll.hasClients) scroll.jumpTo(0);
                },
                account: widget.login,
                alerts: widget.login,
                map: widget.login,
              ),
              Expanded(
                  child: LayoutBuilder(
                      builder: (_, viewport) => SingleChildScrollView(
                            controller: scroll,
                            child: HomePage(
                              viewportHeight: viewport.maxHeight,
                              services: snap.data ?? const [],
                              onService: details,
                              onAction: widget.login,
                              actionLabel: 'Đăng nhập',
                              showAdvisor: false,
                              loading: !snap.hasData && !snap.hasError,
                              error: snap.hasError
                                  ? 'Kiểm tra kết nối để xem dịch vụ đang nhận lịch.'
                                  : null,
                              retry: () => setState(() => stream = query()),
                            ),
                          ))),
            ]),
          ),
        ),
      );
}

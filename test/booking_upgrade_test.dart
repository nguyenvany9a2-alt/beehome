import 'dart:convert';
import 'package:beehome/features/bee_shell.dart';
import 'fixtures/bee_fixture.dart';
import 'package:beehome/core/theme.dart';
import 'package:beehome/data/bee_store.dart';
import 'package:beehome/features/operations/checkout.dart';
import 'package:beehome/features/operations/coupon_manager.dart';
import 'package:beehome/features/operations/operations_reports.dart';
import 'package:beehome/features/operations/order_progress.dart';
import 'package:beehome/features/operations/order_support.dart';
import 'package:beehome/features/operations/work_calendar.dart';
import 'package:beehome/features/operations/work_quality.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const job = <String, dynamic>{
  'id': 'BH-20270101-00001',
  'serviceName': 'Vệ sinh bếp gia đình',
  'customerId': 'c',
  'workerId': 'w',
  'workerName': 'Thảo',
  'duration': 2,
  'date': '2027-01-05',
  'time': '08:00',
  'status': 'checking',
  'qualityRevision': 4,
  'timeline': {'checking': 1800000000000},
  'tasks': [
    {'title': 'Làm sạch chậu rửa', 'done': true}
  ],
};
const schedule = <String, dynamic>{
  'days': [2, 3],
  'daysOff': ['2027-01-06'],
  'windows': [
    {'start': '08:00', 'end': '12:00'},
    {'start': '13:00', 'end': '17:00'}
  ],
};

Future<void> mobile(WidgetTester t, Widget view) async {
  t.view.physicalSize = const Size(360, 780);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
      theme: beeTheme(),
      home: Scaffold(
          body: SingleChildScrollView(
              padding: const EdgeInsets.all(16), child: view))));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder.first);
  await t.pumpAndSettle();
  await t.tap(finder.first);
  await t.pumpAndSettle();
}

BeeStore user(String role) =>
    BeeStore.inMemory(role: role, uid: role == 'worker' ? 'w' : 'c', data: {
      'orders': [job]
    });

void main() {
  testWidgets('Đặt lại từ danh sách đơn, dùng giá mới và chọn lại ngày giờ',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1366, 850);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final s = FixtureStore();
    s.data['services'][0]['price'] = 95000;
    s.data['orders'][0]['duration'] = 3;
    s.data['orders'][0]['addressId'] = 'a1';
    RecordData? draft;
    await t.pumpWidget(MaterialApp(
        theme: beeTheme(),
        home: BeeShell(store: s, onBookingRequested: (v) => draft = v)));
    await t.pumpAndSettle();
    await tap(t, find.widgetWithText(ListTile, 'Đơn của tôi'));
    await tap(t, find.text('Đặt lại dịch vụ'));
    expect(find.textContaining('285.000đ'), findsOneWidget);
    await tap(t, find.text('Chọn ngày làm'));
    expect(draft, {'serviceId': 's1', 'addressId': 'a1', 'duration': 3});
  });

  test('Lặp theo ngày gốc và bỏ trống giờ nghỉ giữa hai ca', () {
    expect(visitDates('2028-01-31', 'monthly', 3),
        ['2028-01-31', '2028-02-29', '2028-03-31']);
    expect(visitDates('2026-12-27', 'weekly', 2), ['2026-12-27', '2027-01-03']);
    expect(
        availableWindows(schedule, DateTime.utc(2027, 1, 5), [
          job,
          {...job, 'time': '15:00'}
        ]),
        ['10:00 – 12:00', '13:00 – 15:00']);
    expect(availableWindows(schedule, DateTime.utc(2027, 1, 6), []), isEmpty);
  });
  testWidgets('Lịch và các khoảng trống cùng ngày, mở đúng đơn', (t) async {
    String? id;
    await mobile(
        t,
        WorkCalendar(
            jobs: const [job],
            today: DateTime.utc(2027, 1, 5),
            onOpen: (v) => id = v,
            request: (op, [v]) async =>
                {'stage': 'approved', 'form': schedule}));
    expect(find.text('10:00 – 12:00'), findsOneWidget);
    await tap(t, find.text('Tuần'));
    await tap(t, find.textContaining('Vệ sinh bếp'));
    expect(id, job['id']);
  });
  testWidgets('Khách kiểm tra ngày và tiền trước khi đặt nhiều buổi',
      (t) async {
    RecordData? submitted;
    await mobile(
        t,
        Builder(
            builder: (context) => TextButton(
                onPressed: () => showDialog<String>(
                    context: context,
                    builder: (c) => BookingOptions(
                        store: user('customer'),
                        service: const {
                          'id': 'bep',
                          'name': 'Vệ sinh bếp',
                          'includes': ['Lau bếp']
                        },
                        address: const {
                          'id': 'home',
                          'detail': 'Nhà 10',
                          'area': 'Thủ Đức'
                        },
                        date: '2027-01-31',
                        time: '08:00',
                        hours: 2,
                        total: 360000,
                        request: (op, [v]) async {
                          if (op == 'book') submitted = v;
                          return {'id': 'BH'};
                        })),
                child: const Text('Mở'))));
    await tap(t, find.text('Mở'));
    await tap(t, find.text('Hằng tháng'));
    await tap(t, find.text('3 buổi'));
    expect(find.textContaining('28/02/2027'), findsOneWidget);
    await tap(t, find.text('Đặt dịch vụ'));
    expect(submitted?['dates'], ['2027-01-31', '2027-02-28', '2027-03-31']);
    expect(submitted?['seriesTotal'], 1080000);
    expect(submitted?['scope'], ['Lau bếp']);
  });
  testWidgets(
      'Quản lý tạo mã giảm theo số tiền, lưu điều kiện và tạm dừng trên mobile',
      (t) async {
    RecordData? item;
    await mobile(t, CouponManager(request: (op, [v]) async {
      switch (op) {
        case 'createCoupon':
          item = {...v!, 'active': true};
          return {'code': v['code']};
        case 'setCouponActive':
          item!['active'] = v!['active'];
          return {};
        case 'listCoupons':
          return {
            'items': [if (item != null) item]
          };
        default:
          throw StateError(op);
      }
    }));
    await tap(t, find.text('Tạo mã'));
    await t.enterText(find.byType(TextField).at(0), 'bee30');
    await tap(t, find.text('Số tiền'));
    await t.enterText(find.byType(TextField).at(1), '30000');
    await t.enterText(find.byType(TextField).at(2), '100000');
    await tap(t, find.widgetWithText(FilledButton, 'Tạo mã').last);
    expect(item?['code'], 'BEE30');
    expect(item?['type'], 'fixed');
    expect(item?['value'], 30000);
    expect(item?['minimum'], 100000);
    expect(find.textContaining('Giảm 30.000đ'), findsOneWidget);
    await tap(t, find.byType(Switch));
    expect(item?['active'], false);
    expect(find.textContaining('Tạm dừng · Hạn'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Áp dụng và bỏ mã, chặn đặt nhầm giá, áp dụng cho từng buổi',
      (t) async {
    RecordData? submitted;
    await mobile(
        t,
        Builder(
            builder: (context) => TextButton(
                onPressed: () => showDialog<String>(
                    context: context,
                    builder: (_) => BookingOptions(
                        store: user('customer'),
                        service: const {'id': 's1', 'name': 'Dọn nhà'},
                        address: const {'id': 'a', 'detail': 'Số 22'},
                        date: '2027-01-05',
                        time: '09:00',
                        hours: 2,
                        total: 200000,
                        request: (op, [v]) async {
                          if (op == 'quoteCoupon') {
                            if (v?['code'] != 'BEE15') {
                              throw StateError('Mã đã hết hạn.');
                            }
                            return {
                              'couponCode': 'BEE15',
                              'discount': 30000,
                              'total': 170000
                            };
                          }
                          if (op == 'book') submitted = v;
                          return {'id': 'BH'};
                        })),
                child: const Text('Mở'))));
    await tap(t, find.text('Mở'));
    await t.enterText(find.byType(TextField), 'cu');
    await tap(t, find.text('Áp dụng'));
    expect(find.text('Mã đã hết hạn.'), findsOneWidget);
    expect(
        t
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Đặt dịch vụ'))
            .onPressed,
        isNull);
    await tap(t, find.text('Bỏ mã'));
    for (int i = 0; i < 2; i++) {
      await t.enterText(find.byType(TextField), 'bee15');
      await tap(t, find.text('Áp dụng'));
      expect(find.text('Tổng thanh toán · 170.000đ'), findsOneWidget);
      if (i == 0) {
        await tap(t, find.byTooltip('Bỏ mã giảm giá'));
        expect(find.text('Tổng thanh toán · 200.000đ'), findsOneWidget);
      }
    }
    await tap(t, find.text('Hằng tuần'));
    expect(find.text('Tổng thanh toán · 340.000đ'), findsOneWidget);
    await tap(t, find.text('Đặt dịch vụ'));
    expect(submitted?['seriesTotal'], 340000);
    expect(submitted?['payable'], 170000);
    expect(submitted?['discount'], 30000);
    expect(submitted?['couponCode'], 'BEE15');
    expect(t.takeException(), isNull);
  });

  testWidgets('Đồng hồ nhận việc và nút vuốt biến mất khi hết thời gian',
      (t) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    Widget progress(int end) => OrderProgress(store: user('worker'), order: {
          'id': 'test',
          'status': 'pending',
          'expiresAtMs': end,
          'invited': true,
        });
    await mobile(t, progress(now + 3599000));
    expect(find.textContaining('Còn 59:'), findsOneWidget);
    expect(find.text('Vuốt để nhận việc'), findsOneWidget);
    await mobile(t, progress(now - 1));
    expect(find.textContaining('Đã hết thời gian nhận việc'), findsOneWidget);
    expect(find.text('Vuốt để nhận việc'), findsNothing);
    expect(find.text('Từ chối lời mời'), findsNothing);
  });

  testWidgets('Nghiệm thu có thể trả về đúng một hạng mục với ghi chú',
      (t) async {
    RecordData? action;
    await mobile(
        t,
        OrderProgress(
            store: user('customer'),
            order: job,
            request: (op, [v]) async {
              action = v;
              return {};
            }));
    expect(find.text('Hủy đơn'), findsNothing);
    await tap(t, find.text('Làm lại'));
    await t.enterText(find.byType(TextField), 'Vệ sinh viền chậu');
    await t.pumpAndSettle();
    await tap(t, find.text('Gửi yêu cầu'));
    expect(action?['index'], 0);
    expect(action?['revision'], 4);
    expect(action?['action'], 'inspect');
    expect(action?['note'], 'Vệ sinh viền chậu');
    await tap(t, find.text('Nghiệm thu và chuyển sang thanh toán'));
    expect(action?['accept'], isTrue);
  });
  testWidgets('Chỉ mở bước hoàn tất khi đã làm đủ hạng mục', (t) async {
    RecordData? action;
    await mobile(
        t,
        OrderProgress(
            store: user('worker'),
            order: {
              ...job,
              'status': 'rework',
              'redoNote': 'Viền chậu',
              'tasks': [
                {'title': 'Chậu rửa', 'redo': true, 'done': false}
              ]
            },
            request: (op, [v]) async {
              action = v;
              return {};
            }));
    expect(find.byType(SlideAction), findsNothing);
    await tap(t, find.text('Chậu rửa'));
    expect(action?['action'], 'task');
    expect(action?['done'], isTrue);
    expect(action?['revision'], 4);
  });
  testWidgets('Tin gửi đúng đơn và hiển thị một lần sau cập nhật', (t) async {
    final rows = <RecordData>[];
    final s = user('customer');
    await mobile(
        t,
        OrderSupport(
            store: s,
            order: job,
            request: (op, [v]) async {
              expect(v?['id'], job['id']);
              if (op == 'messages') return {'items': rows};
              expect(op, 'sendMessage');
              final row = {
                'seq': 1,
                'text': v!['text'],
                'at': 1800000000000,
                'from': 'c'
              };
              rows.add(row);
              return row;
            }));
    await tap(t, find.text('Trò chuyện'));
    await t.enterText(find.byType(TextField), 'Hẹn gặp lúc 8 giờ');
    await tap(t, find.byTooltip('Gửi tin'));
    await tap(t, find.byTooltip('Tải tin mới'));
    expect(find.text('Hẹn gặp lúc 8 giờ'), findsOneWidget);
    expect(rows, hasLength(1));
  });
  testWidgets('Quản lý xem phản ánh và chốt hướng giải quyết', (t) async {
    RecordData? result;
    await mobile(
        t,
        OrderSupport(
            store: user('admin'),
            order: {
              ...job,
              'caseStates': {'worker': 'reviewing'}
            },
            request: (op, [v]) async {
              if (op == 'readReport') {
                return {
                  'topic': 'Giờ hẹn',
                  'status': 'reviewing',
                  'detail': 'Đổi ca'
                };
              }
              result = v;
              return {};
            }));
    await tap(t, find.textContaining('Người giúp việc · Đang xử lý'));
    await t.enterText(find.byType(TextField), 'Đã xác nhận với hai bên.');
    await t.pumpAndSettle();
    await tap(t, find.text('Hoàn tất xử lý'));
    expect(result?['source'], 'worker');
    expect(result?['status'], 'resolved');
  });
  testWidgets('Biểu đồ hiển thị số thật khi đổi mốc doanh thu', (t) async {
    await mobile(
        t,
        const AdminReport(data: {
          'statuses': {'completed': 2, 'checking': 1},
          'revenue': {'2026-12-01': 96000, '2026-12-15': 360000},
          'services': {'Dọn nhà': 2, 'Vệ sinh bếp': 1}
        }));
    expect(find.text('360.000đ'), findsOneWidget);
    await tap(t, find.byTooltip('Mốc trước'));
    expect(find.text('96.000đ'), findsOneWidget);
    expect(find.text('3 đơn'), findsOneWidget);
  });
  testWidgets('Kéo thanh so sánh hai ảnh ở màn hình hẹp', (t) async {
    final image = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
    await mobile(t, PhotoComparison(before: image, after: image));
    await t.drag(find.byType(Slider), const Offset(95, 0));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(find.byType(Slider)).value, greaterThan(.5));
    expect(t.takeException(), isNull);
  });
}

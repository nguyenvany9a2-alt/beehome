import 'package:beehome/core/locales.dart';
import 'package:beehome/core/theme.dart';
import 'package:beehome/data/bee_store.dart';
import 'package:beehome/features/home/home_page.dart';
import 'package:beehome/features/bee_shell.dart';
import 'package:beehome/features/operations/application.dart';
import 'package:beehome/features/operations/management.dart';
import 'package:beehome/features/operations/map_canvas.dart';
import 'package:beehome/features/operations/maps.dart';
import 'package:beehome/features/reviews/customer_reviews.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixtures/bee_fixture.dart';

Future<void> screen(WidgetTester t, Widget page,
    {Size size = const Size(390, 844), double scale = 1}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(MaterialApp(
      theme: beeTheme(),
      locale: beeLocale,
      localizationsDelegates: beeDelegates,
      supportedLocales: beeLocales,
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: Scaffold(
          body: SingleChildScrollView(
              child:
                  Padding(padding: const EdgeInsets.all(14), child: page)))));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder.first);
  await t.pumpAndSettle();
  await t.tap(finder.first);
  await t.pumpAndSettle();
}

const people = <RecordData>[
  {
    'id': 'w1',
    'name': 'Thu Hiền',
    'area': 'Thủ Đức',
    'skills': 'Vệ sinh bếp, Lau kính',
    'presence': 'free'
  },
  {
    'id': 'w2',
    'name': 'Thúy Hoa',
    'area': 'Bến Tre',
    'skills': 'Giặt ủi',
    'presence': 'busy'
  },
];
const dossier = <String, dynamic>{
  'stage': 'submitted',
  'form': {
    'name': 'Thu Hiền',
    'birth': '1995-01-01',
    'phone': '0900000000',
    'address': 'Địa chỉ riêng trong kiểm thử',
    'days': [1, 2],
    'skills': ['s1']
  },
  'files': ['portrait', 'identity', 'health', 'resume']
};
const photo =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

// Uses the same signed-in menu branches as Firestore mode with isolated records.
class SessionFixture extends FixtureStore {
  SessionFixture(String role)
      : super(
            user: role == 'customer' ? 'qa-customer' : 'w1', accountRole: role);
  @override
  bool get live => true;
}

void main() {
  testWidgets(
      'Menu thật điều hướng danh bạ, bản đồ, đánh giá và khu vực của từng vai trò',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1366, 850);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    RecordData? review;
    Future<RecordData> request(String action, [RecordData? data]) async {
      if (action == 'directory') return {'items': people};
      if (action == 'applicationList') return {'items': const []};
      if (action == 'application') return {...dossier, 'stage': 'approved'};
      if (action == 'review') review = data;
      return {};
    }

    Future<void> login(String role) async {
      await t.pumpWidget(MaterialApp(
          theme: beeTheme(),
          home: BeeShell(
              key: ValueKey(role),
              store: SessionFixture(role),
              request: request)));
      await t.pumpAndSettle();
    }

    Finder menu(String title) => find.widgetWithText(ListTile, title);
    await login('customer');
    expect(menu('Mã giảm giá'), findsNothing);
    await tap(t, menu('Người giúp việc'));
    expect(find.byType(BeeMap), findsNothing);
    await tap(t, find.text('Thu Hiền'));
    expect(find.byTooltip('Đóng hồ sơ'), findsOneWidget);
    await tap(t, find.byTooltip('Đóng hồ sơ'));
    await tap(t, menu('Bản đồ người giúp việc'));
    expect(find.byType(BeeMap), findsOneWidget);
    await tap(t, menu('Đánh giá'));
    await tap(t, find.text('Chia sẻ đánh giá'));
    await tap(t, find.text('Gửi đánh giá'));
    expect(find.text('Vui lòng chọn số sao.'), findsOneWidget);
    await tap(t, find.byTooltip('4 sao'));
    await tap(t, find.text('Gửi đánh giá'));
    expect(
        review, {'id': 'BH1001', 'stars': 4, 'comment': '', 'publish': false});
    await login('worker');
    await tap(t, menu('Hồ sơ của tôi'));
    expect(find.text('Hồ sơ nghề nghiệp'), findsOneWidget);
    await tap(t, menu('Thống kê của tôi'));
    expect(find.text('Lương và thưởng'), findsOneWidget);
    await login('admin');
    await tap(t, menu('Mã giảm giá'));
    expect(find.text('Danh sách mã'), findsOneWidget);
    await tap(t, menu('Tổng quan'));
    await tap(t, find.text('Mở danh sách duyệt'));
    expect(find.text('Duyệt hồ sơ người giúp việc'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Danh bạ lọc không dấu và mở đúng hồ sơ công khai trên điện thoại',
      (t) async {
    final details = <RecordData?>[];
    Future<RecordData> request(String action, [RecordData? data]) async {
      if (action == 'directory') return {'items': people};
      expect(action, 'workerDetails');
      details.add(data);
      return {
        'jobs': 4,
        'completed': 3,
        'hours': 1.75,
        'rating': 5,
        'ratingCount': 2,
        'reviews': [
          {'date': '2026-12-01', 'stars': 5, 'comment': 'Gọn gàng'}
        ]
      };
    }

    await screen(t, WorkerDirectory(request: request),
        size: const Size(320, 700), scale: 1.3);
    expect(find.byType(BeeMap), findsNothing);
    await t.enterText(find.byType(TextField), 'thu duc');
    await t.pumpAndSettle();
    expect(find.text('Thúy Hoa'), findsNothing);
    await tap(t, find.text('Thu Hiền'));
    expect(details, [
      {'uid': 'w1', 'publicOnly': true}
    ]);
    expect(find.text('1 giờ 45 phút'), findsOneWidget);
    await t.ensureVisible(find.text('Gọn gàng'));
    await t.pumpAndSettle();
    expect(find.text('01/12/2026'), findsOneWidget);
    await tap(t, find.byTooltip('Đóng hồ sơ'));
    await t.enterText(find.byType(TextField), 'giat ui');
    await t.pumpAndSettle();
    expect(find.text('Thúy Hoa'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Trang bản đồ có ghim; bộ chọn khi đặt lịch chỉ trả người trống',
      (t) async {
    Future<RecordData> request(String action, [RecordData? data]) async => {
          'items': [
            for (final p in people)
              {
                ...p,
                'point': {'lat': 10.84, 'lng': 106.79}
              },
          ]
        };
    await screen(t, WorkerDirectory(showMap: true, request: request));
    expect(find.byType(BeeMap), findsOneWidget);
    expect(find.byTooltip('Thúy Hoa'), findsOneWidget);
    RecordData? chosen;
    await screen(
        t,
        Builder(
            builder: (c) => TextButton(
                child: const Text('Chọn người'),
                onPressed: () async {
                  chosen = await Navigator.push<RecordData>(
                      c,
                      MaterialPageRoute(
                          builder: (_) => Scaffold(
                                  body: SingleChildScrollView(
                                      child: WorkerDirectory(
                                          select: true,
                                          request: request,
                                          criteria: const {
                                    'point': {'lat': 10.84, 'lng': 106.79}
                                  })))));
                })));
    await tap(t, find.text('Chọn người'));
    expect(find.byType(BeeMap), findsOneWidget);
    expect(find.text('Thúy Hoa'), findsNothing);
    await tap(t, find.widgetWithText(FilledButton, 'Chọn'));
    expect(chosen?['id'], 'w1');
    expect(t.takeException(), isNull);
  });
  testWidgets('Người giúp việc mở bản đồ chỉnh ghim và lưu vị trí', (t) async {
    LatLng? point;
    await screen(
        t,
        Builder(
            builder: (c) => TextButton(
                onPressed: () async {
                  point = await choosePoint(c, const LatLng(10.83, 106.78));
                },
                child: const Text('Mở vị trí'))));
    await tap(t, find.text('Mở vị trí'));
    expect(find.byType(BeeMap), findsOneWidget);
    await tap(t, find.text('Dùng vị trí này'));
    expect(point?.latitude, 10.83);
    expect(t.takeException(), isNull);
  });
  testWidgets('Lọc đánh giá, xem phản hồi và chọn đúng đơn chưa đánh giá',
      (t) async {
    String? target;
    await screen(
        t,
        CustomerReviews(orders: const [
          {
            'id': 'BH-1',
            'serviceName': 'Dọn nhà',
            'workerName': 'Thu Hiền',
            'date': '2026-12-01'
          },
          {
            'id': 'oldRandomId',
            'serviceName': 'Lau kính',
            'date': '2026-11-30'
          },
        ], reviews: const {
          'oldRandomId': {
            'comment': 'Rất sạch',
            'stars': 5,
            'createdAt': '2026-12-01'
          }
        }, write: (o) => target = o['id']));
    await tap(t, find.text('Chờ đánh giá (1)'));
    expect(find.text('Rất sạch'), findsNothing);
    await tap(t, find.text('Chia sẻ đánh giá'));
    expect(target, 'BH-1');
    await tap(t, find.text('Đã gửi (1)'));
    expect(find.text('Rất sạch'), findsOneWidget);
    expect(find.textContaining('oldRandomId'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Người giúp việc sửa bản đã duyệt, hủy sửa và xem giờ làm thực tế',
      (t) async {
    final store = FixtureStore(user: 'w1', accountRole: 'worker');
    Future<RecordData> request(String action, [RecordData? data]) async =>
        action == 'application'
            ? {...dossier, 'stage': 'approved', 'salary': 8000000}
            : {
                'jobs': 4,
                'completed': 3,
                'hours': 1.25,
                'missingTimes': 1,
                'ratingCount': 0,
                'salary': 8000000,
                'cashOwed': 120000
              };
    await screen(t, WorkerApplication(store: store, request: request));
    expect(find.byType(TextFormField), findsNothing);
    await tap(t, find.text('Chỉnh sửa hồ sơ nghề nghiệp'));
    expect(find.byType(TextFormField), findsWidgets);
    await tap(t, find.text('Hủy chỉnh sửa'));
    expect(find.byType(TextFormField), findsNothing);
    await screen(
        t, OperationsPanel(store: store, view: 'myStats', request: request),
        size: const Size(320, 700), scale: 1.3);
    expect(find.text('1 giờ 15 phút'), findsOneWidget);
    expect(find.textContaining('1 đơn hoàn thành thiếu'), findsOneWidget);
    expect(find.text('Lương và thưởng'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Quản lý lọc hồ sơ, mở giấy tờ và đề nghị lương từ màn xét duyệt',
      (t) async {
    final store = FixtureStore(user: 'a', accountRole: 'admin');
    final reads = <String>[];
    RecordData? offer;
    Future<RecordData> request(String action, [RecordData? data]) async {
      switch (action) {
        case 'applicationList':
          return {
            'items': [
              {'id': 'w1', 'name': 'Thu Hiền', 'stage': 'submitted'},
              {'id': 'w2', 'name': 'Thúy Hoa', 'stage': 'approved'}
            ]
          };
        case 'application':
          return dossier;
        case 'readEvidence':
          reads.add(data!['kind']);
          return {'data': photo};
        case 'decide':
          offer = data;
          return {};
        default:
          return {};
      }
    }

    await screen(
        t, OperationsPanel(store: store, view: 'staff', request: request),
        size: const Size(1050, 800));
    await tap(t, find.text('Cần xử lý (1)'));
    expect(find.text('Thúy Hoa'), findsNothing);
    await tap(t, find.text('Thu Hiền'));
    expect(find.text('Xét hồ sơ nghề nghiệp'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.textContaining('4/4 minh chứng'), findsOneWidget);
    await tap(t, find.byIcon(Icons.visibility_outlined));
    expect(reads, ['portrait']);
    await tap(t, find.text('Đóng'));
    await tap(t, find.text('Đề nghị lương tháng'));
    await t.enterText(find.byType(TextField).first, '8000000');
    await tap(t, find.text('Xác nhận'));
    expect(offer?['uid'], 'w1');
    expect(offer?['amount'], 8000000);
    expect(t.takeException(), isNull);
  });
  testWidgets('Tổng quan chuyển tháng và mở danh sách xét duyệt', (t) async {
    final periods = <String>[];
    var opened = false;
    Future<RecordData> request(String action, [RecordData? data]) async {
      periods.add(data!['period']);
      return {
        'statuses': {'completed': 3},
        'hours': 2.5,
        'pending': 1
      };
    }

    await screen(
        t,
        OperationsPanel(
            store: FixtureStore(accountRole: 'admin'),
            view: 'dashboard',
            request: request,
            onStaff: () => opened = true));
    await tap(t, find.text('Chọn tháng'));
    await tap(t, find.text('Tháng 5'));
    expect(periods.last, endsWith('-05'));
    await tap(t, find.text('Toàn thời gian'));
    expect(periods.last, '');
    await tap(t, find.text('Mở danh sách duyệt'));
    expect(opened, isTrue);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Footer dẫn tới hướng dẫn và trở về đầu trang; trang chủ chịu được chữ lớn',
      (t) async {
    await screen(t, HomePage(services: const [], onService: (_) {}),
        size: const Size(320, 720), scale: 1.3);
    await tap(t, find.text('Cách đặt lịch'));
    final scroll =
        t.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(scroll.pixels, greaterThan(200));
    await tap(t, find.text('Lên đầu trang'));
    expect(scroll.pixels, lessThan(25));
    expect(t.takeException(), isNull);
  });
}

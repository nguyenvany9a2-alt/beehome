import 'package:beehome/core/theme.dart';
import 'package:beehome/features/home/guest_home.dart';
import 'package:beehome/features/home/home_page.dart';
import 'package:beehome/features/services/service_catalog.dart';
import 'package:beehome/main.dart';
import 'package:beehome/widgets/bee_footer.dart';
import 'package:beehome/widgets/scroll_reveal.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/bee_fixture.dart';

final catalog = find.text('Dịch vụ đang mở');
final intro = find.text('DỊCH VỤ GIÚP VIỆC TẠI NHÀ');
final footer = find.byType(BeeFooter);

void viewport(WidgetTester t, Size size) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void expectIntroOnly(WidgetTester t) {
  final home = find.byType(HomePage);
  final position = Scrollable.of(t.element(home)).position;
  final fold = t.getTopLeft(home).dy + position.viewportDimension;
  expect(position.pixels, 0);
  expect(intro.hitTestable(), findsOneWidget);
  expect(t.getTopLeft(catalog).dy, greaterThanOrEqualTo(fold));
  expect(catalog.hitTestable(), findsNothing);
  expect(t.getTopLeft(footer).dy, greaterThan(fold));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Khách có thể khám phá hoặc đăng nhập ngay trên ảnh bìa',
      (t) async {
    viewport(t, const Size(390, 844));
    var logins = 0;
    await t.pumpWidget(MaterialApp(
        theme: beeTheme(),
        home: GuestHome(
            login: () => logins++,
            catalog: Stream.value(FixtureStore().rows('services')))));
    await t.pumpAndSettle();
    expectIntroOnly(t);
    final login = find.widgetWithText(OutlinedButton, 'Đăng nhập');
    final explore = find.widgetWithText(FilledButton, 'Khám phá dịch vụ');
    expect(login.hitTestable(), findsOneWidget);
    expect(explore.hitTestable(), findsOneWidget);
    await t.tap(login);
    expect(logins, 1);
    await t.tap(explore);
    await t.pumpAndSettle();
    expect(catalog.hitTestable(), findsOneWidget);
    expect(find.text('Dọn nhà theo giờ').hitTestable(), findsOneWidget);
    expect(find.text('Lên đầu trang').hitTestable(), findsNothing);
  });

  for (final (role, shortcut, destination) in [
    ('customer', 'Đơn của tôi', 'Đơn dịch vụ của tôi'),
    ('worker', 'Công việc của tôi', 'Công việc của tôi'),
    ('admin', 'Tổng quan vận hành', 'Tổng quan vận hành'),
  ]) {
    testWidgets('Hai lối tắt trên ảnh mở đúng màn hình của $role', (t) async {
      viewport(t, const Size(390, 844));
      await t.pumpWidget(BeeHomeApp(store: FixtureStore(accountRole: role)));
      await t.pumpAndSettle();
      expectIntroOnly(t);
      final explore = find.widgetWithText(FilledButton, 'Khám phá dịch vụ');
      final account = find.widgetWithText(OutlinedButton, shortcut);
      expect(explore.hitTestable(), findsOneWidget);
      expect(account.hitTestable(), findsOneWidget);
      await t.tap(explore);
      await t.pumpAndSettle();
      if (role == 'worker') {
        expect(catalog.hitTestable(), findsOneWidget);
      } else {
        expect(find.byType(ServiceCatalog), findsOneWidget);
      }
      await t.tap(find.byTooltip('Về trang chủ'));
      await t.pumpAndSettle();
      expectIntroOnly(t);
      await t.tap(account);
      await t.pumpAndSettle();
      expect(find.byType(HomePage), findsNothing);
      expect(find.text(destination).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Tiêu đề hai màu, phông và kiểu hai nút giống mẫu ở cả hai khổ',
      (t) async {
    viewport(t, const Size(1440, 900));
    await t.pumpWidget(BeeHomeApp(store: FixtureStore()));
    for (final width in [1440.0, 390.0]) {
      t.view.physicalSize = Size(width, 900);
      await t.pumpAndSettle();
      final title = t.widget<Text>(find.byWidgetPredicate((w) =>
          w is Text &&
          w.textSpan?.toPlainText() == 'Nhà gọn gàng,\nngày thảnh thơi.'));
      final secondLine =
          (title.textSpan as TextSpan).children!.last as TextSpan;
      expect(title.style?.fontFamily, 'Playfair Display');
      expect(title.style?.color, const Color(0xFFFFFBF0));
      expect(title.style?.fontWeight, FontWeight.w600);
      expect(title.style?.fontSize, width < 640 ? 46 : 66);
      expect(secondLine.style?.fontSize, width < 640 ? 42 : 61);
      expect(secondLine.style?.color, const Color(0xFFFFD78B));
      expect(
          find
              .descendant(
                  of: find.byType(HomePage),
                  matching: find.byIcon(Icons.hive_outlined))
              .hitTestable(),
          findsOneWidget);
      final main = t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Khám phá dịch vụ'));
      final secondary = t.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Đơn của tôi'));
      expect(main.style?.backgroundColor?.resolve({}), honey);
      expect(secondary.style?.side?.resolve({})?.color, Colors.white70);
      expect(find.byIcon(Icons.arrow_forward_rounded).hitTestable(),
          findsOneWidget);
    }
  });

  testWidgets('Xem tất cả mở danh mục đầy đủ khi có hơn sáu dịch vụ',
      (t) async {
    viewport(t, const Size(390, 844));
    final services = [
      for (int i = 1; i <= 7; i++)
        {
          'id': 's$i',
          'name': 'Dịch vụ $i',
          'active': true,
          'category': 'Dọn dẹp',
          'price': 100000
        }
    ];
    await t.pumpWidget(
        BeeHomeApp(store: FixtureStore(records: {'services': services})));
    await t.pumpAndSettle();
    expect(find.text('Dịch vụ 7'), findsNothing);
    final all = find.widgetWithText(TextButton, 'Xem tất cả');
    expect(all.hitTestable(), findsNothing);
    await t.dragFrom(const Offset(160, 760), const Offset(0, -420));
    await t.pumpAndSettle();
    expect(all.hitTestable(), findsOneWidget);
    await t.tap(all);
    await t.pumpAndSettle();
    expect(find.byType(ServiceCatalog), findsOneWidget);
    expect(find.text('Dịch vụ 7'), findsOneWidget);
  });

  testWidgets('Khách vuốt qua ảnh mới thấy dịch vụ và chỉ thấy footer ở cuối',
      (t) async {
    viewport(t, const Size(390, 844));
    await t.pumpWidget(MaterialApp(
        theme: beeTheme(),
        home: GuestHome(
          login: () {},
          catalog: Stream.value(FixtureStore().rows('services')),
        )));
    await t.pumpAndSettle();
    expectIntroOnly(t);
    final reveal =
        find.ancestor(of: catalog, matching: find.byType(ScrollReveal));
    final fade = find
        .descendant(of: reveal, matching: find.byType(FadeTransition))
        .first;
    expect(t.widget<FadeTransition>(fade).opacity.value, 0);
    await t.dragFrom(const Offset(170, 725), const Offset(0, -410));
    await t.pumpAndSettle();
    expect(t.widget<FadeTransition>(fade).opacity.value, 1);
    expect(catalog.hitTestable(), findsOneWidget);
    expect(find.text('Lên đầu trang').hitTestable(), findsNothing);

    final position = Scrollable.of(t.element(intro)).position;
    final startOfFooter = t.getTopLeft(footer).dy + position.pixels;
    final bottomOfViewport = t.getTopLeft(find.byType(HomePage)).dy +
        position.pixels +
        position.viewportDimension;
    position.jumpTo(startOfFooter - bottomOfViewport - 1);
    await t.pumpAndSettle();
    expect(t.getTopLeft(footer).dy, greaterThan(bottomOfViewport));
    await t.dragFrom(const Offset(170, 680), const Offset(0, -360));
    await t.pumpAndSettle();
    final back = find.text('Lên đầu trang');
    expect(back.hitTestable(), findsOneWidget);
    await t.tap(back);
    await t.pumpAndSettle();
    expectIntroOnly(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('Cuộn chuột và đổi kích thước cửa sổ giữ đúng vùng mở đầu',
      (t) async {
    viewport(t, const Size(1440, 920));
    await t.pumpWidget(BeeHomeApp(store: FixtureStore()));
    await t.pumpAndSettle();
    expectIntroOnly(t);
    t.view.physicalSize = const Size(1280, 1050);
    await t.pumpAndSettle();
    expectIntroOnly(t);
    await t.sendEventToBinding(const PointerScrollEvent(
        position: Offset(800, 430), scrollDelta: Offset(0, 700)));
    await t.pumpAndSettle();
    expect(catalog.hitTestable(), findsOneWidget);
    expect(find.text('Lên đầu trang').hitTestable(), findsNothing);
    await t.tap(find.byTooltip('Về trang chủ'));
    await t.pumpAndSettle();
    expectIntroOnly(t);

    await t.tap(find.widgetWithText(ListTile, 'Địa chỉ của tôi'));
    await t.pumpAndSettle();
    expect(find.text('Nhà riêng').hitTestable(), findsOneWidget);
    expect(t.getTopLeft(footer).dy, greaterThanOrEqualTo(1050));
    await t.sendEventToBinding(const PointerScrollEvent(
        position: Offset(800, 430), scrollDelta: Offset(0, 450)));
    await t.pumpAndSettle();
    expect(find.text('Lên đầu trang').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Chữ lớn và giảm chuyển động vẫn đọc và mở được mục bên dưới',
      (t) async {
    viewport(t, const Size(320, 620));
    await t.pumpWidget(MaterialApp(
        theme: beeTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
                disableAnimations: true),
            child: child!),
        home: GuestHome(login: () {}, catalog: Stream.value(const []))));
    await t.pumpAndSettle();
    expectIntroOnly(t);
    final empty = find.text('Chưa có dịch vụ đang mở');
    await t.ensureVisible(empty);
    await t.pumpAndSettle();
    expect(empty.hitTestable(), findsOneWidget);
    await t.ensureVisible(find.text('Tôi có thể xem gì trước khi chọn người?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tôi có thể xem gì trước khi chọn người?'));
    await t.pumpAndSettle();
    expect(find.textContaining('Mở mục Người giúp việc để xem chuyên môn'),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

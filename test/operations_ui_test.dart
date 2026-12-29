import 'dart:async';

import 'package:beehome/features/advisor/advisor.dart';
import 'package:beehome/features/advisor/advisor_history.dart';
import 'package:beehome/features/advisor/advisor_page.dart';
import 'package:beehome/features/operations/map_canvas.dart';
import 'package:beehome/features/operations/order_progress.dart';
import 'package:beehome/widgets/advisor_bee.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Ghim gần Thủ Đức giữ tọa độ khi đổi thu phóng', () {
    const origin = LatLng(10.8461, 106.7712);
    for (final zoom in [3, 12, 18]) {
      final p = mapLocation(mapPixel(origin, zoom), zoom);
      expect(p.latitude, closeTo(origin.latitude, 0.000001));
      expect(p.longitude, closeTo(origin.longitude, 0.000001));
    }
    expect(distanceKm(origin, origin), closeTo(0, 0.000001));
    expect(distanceKm(origin, const LatLng(10.8561, 106.7712)),
        closeTo(1.112, 0.002));
  });

  testWidgets('Vuốt dở hoặc hủy cử chỉ giữ nguyên bước', (tester) async {
    var confirmed = 0;
    final slide = find.byType(SlideAction);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: SizedBox(
                    width: 320,
                    child: SlideAction(
                        label: 'Xác nhận đến nơi',
                        onConfirm: () => confirmed++))))));
    final start = tester.getTopLeft(slide) + const Offset(22, 25);
    Future<void> swipe(double length, {bool cancel = false}) async {
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(22, 0));
      await gesture.moveBy(Offset(length, 0));
      if (cancel) {
        await gesture.cancel();
      } else {
        await gesture.up();
      }
      await tester.pump();
    }

    await swipe(90);
    await swipe(260, cancel: true);
    expect(confirmed, 0);
    await swipe(260);
    expect(confirmed, 1);
  });

  testWidgets('Ong trên mobile di chuyển trong khung và mở được trợ lý',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AdvisorBee(
                services: () => [],
                onService: (_) {},
                child: const SizedBox.expand()))));
    final bee = find.byTooltip('Trợ lý BeeHome · kéo để di chuyển');
    final before = tester.getCenter(bee);
    await tester.drag(bee, const Offset(-160, -190));
    await tester.pump();
    final moved = tester.getCenter(bee);
    expect(moved.dx, lessThan(before.dx));
    expect(moved.dy, lessThan(before.dy));
    expect(moved.dx, greaterThan(0));
    await tester.tap(bee);
    await tester.pumpAndSettle();
    expect(find.text('Trợ lý BeeHome'), findsOneWidget);
    final box = tester.getSize(find.byType(AdvisorPage));
    expect(box.height, lessThan(780));
    expect(box.width, lessThan(390));
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getBottomRight(find.byType(TextField)).dy, lessThan(430));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng trợ lý'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(bee), moved);
  });

  testWidgets(
      'Đóng khi chờ trả lời, mở lại đúng tài khoản, khôi phục và xóa lịch sử',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final reply = Completer<AdvisorReply>();
    const question = 'Mình nên chọn gói nào?';
    const answer = 'Bạn muốn dọn khu nào?';

    Future<void> open(AdvisorHistory history) async {
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => showAdvisorChat(context,
                          history: history,
                          services: () => [
                                {'id': 's1', 'name': 'Dọn nhà', 'active': true}
                              ],
                          ask: (_, __, ___) => reply.future),
                      child: const Text('Mở trợ lý'))))));
      await tester.tap(find.text('Mở trợ lý'));
      await tester.pumpAndSettle();
    }

    Future<void> close() async {
      await tester.tap(find.byTooltip('Đóng trợ lý'));
      await tester.pumpAndSettle();
    }

    final session = AdvisorHistory.forUser('a');
    await open(session);
    await tester.enterText(find.byType(TextField), question);
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pump();
    await close();
    await open(session);
    expect(find.text(question), findsOneWidget);
    reply.complete(const AdvisorReply(answer, ['s1']));
    await tester.pumpAndSettle();
    expect(find.text(answer), findsOneWidget);
    await close();

    for (final uid in ['b', null]) {
      await open(AdvisorHistory.forUser(uid));
      expect(find.text(answer), findsNothing);
      await close();
    }
    await open(AdvisorHistory.forUser('a'));
    expect(find.text(answer), findsOneWidget);
    expect(find.text('Xem dịch vụ'), findsOneWidget);
    await tester.tap(find.byTooltip('Xóa lịch sử'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    await close();
    await open(AdvisorHistory.forUser('a'));
    expect(find.text(answer), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

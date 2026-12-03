import 'package:beehome/features/operations/map_canvas.dart';
import 'package:beehome/features/operations/order_progress.dart';
import 'package:beehome/widgets/advisor_bee.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}

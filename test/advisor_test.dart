import 'dart:async';
import 'dart:convert';

import 'package:beehome/data/bee_store.dart';
import 'package:beehome/features/advisor/advisor.dart';
import 'package:beehome/features/advisor/advisor_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const kitchen = <String, dynamic>{
  'id': 's1',
  'active': true,
  'name': 'Vệ sinh bếp',
  'price': 165000,
  'unit': 'gói',
  'duration': 2,
  'includes': ['Lau mặt bếp'],
  'privateNote': 'nội bộ',
};

void main() {
  test('Chỉ gửi dữ liệu công khai của dịch vụ mở', () {
    final catalog = advisorCatalog([
      kitchen,
      {...kitchen, 'id': 's2', 'active': false}
    ]);
    expect(catalog, hasLength(1));
    expect(catalog.single['includes'], ['Lau mặt bếp']);
    expect(catalog.single.containsKey('privateNote'), isFalse);
    expect(catalog.single['price'], 165000);
  });

  test('Gợi ý dùng mã trong danh mục và câu hỏi làm rõ không tạo thẻ', () {
    final catalog = advisorCatalog([kitchen]);
    AdvisorReply parse(String kind, List<String> ids) => AdvisorReply.parse(
        jsonEncode(
            {'kind': kind, 'message': 'Đây là gợi ý.', 'serviceIds': ids}),
        catalog);
    expect(parse('recommend', ['s1', 's1']).serviceIds, ['s1']);
    expect(parse('recommend', ['s1', 'missing']).serviceIds, isEmpty);
    expect(parse('clarify', ['s1']).serviceIds, isEmpty);
    expect(parse('unavailable', []).serviceIds, isEmpty);
    expect(() => AdvisorReply.parse('{}', catalog), throwsFormatException);
  });

  test('Gửi sáu lượt gần nhất và câu hiện tại đúng thứ tự', () {
    final history = List.generate(
        8,
        (i) => AdvisorExchange(
            'câu $i', const AdvisorReply('Lời tư vấn', ['s1'])));
    final request = jsonDecode(
        advisorRequest(advisorCatalog([kitchen]), history, 'Bếp thôi'));
    expect(request['previous'], hasLength(6));
    expect(request['previous'].first['customer'], 'câu 2');
    expect(request['previous'].last['serviceIds'], ['s1']);
    expect(request['customer'], 'Bếp thôi');
  });

  testWidgets('Hỏi tiếp, xem giá thật và mở chi tiết đúng dịch vụ',
      (tester) async {
    String? picked;
    final questions = <String>[];
    final rows = <RecordData>[kitchen];
    Future<AdvisorReply> ask(List<RecordData> services,
        List<AdvisorExchange> previous, String q) async {
      questions.add(q);
      if (previous.isEmpty) return const AdvisorReply('Bạn muốn dọn khu nào?');
      expect(previous.single.question, 'Dọn nhà');
      expect(previous.single.reply.text, 'Bạn muốn dọn khu nào?');
      expect(services.single['id'], 's1');
      return const AdvisorReply('Gói này phù hợp với khu bếp của bạn.', ['s1']);
    }

    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      picked = await Navigator.of(ctx).push<String>(
                          MaterialPageRoute(
                              builder: (_) =>
                                  AdvisorPage(services: () => rows, ask: ask)));
                    },
                    child: const Text('Tư vấn cùng AI'))))));
    await tester.tap(find.text('Tư vấn cùng AI'));
    await tester.pumpAndSettle();
    Future<void> send(String q) async {
      await tester.enterText(find.byType(TextField), q);
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pumpAndSettle();
    }

    await send('Dọn nhà');
    expect(find.text('Bạn muốn dọn khu nào?'), findsOneWidget);
    await send('Chỉ khu bếp');
    expect(questions, ['Dọn nhà', 'Chỉ khu bếp']);
    expect(find.textContaining('165.000đ / gói'), findsOneWidget);
    expect(find.textContaining('Lau mặt bếp'), findsOneWidget);
    await tester.tap(find.text('Xem dịch vụ'));
    await tester.pumpAndSettle();
    expect(picked, 's1');
  });

  testWidgets('Mất kết nối vẫn giữ câu hỏi để gửi lại', (tester) async {
    final response = Completer<AdvisorReply>();
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: AdvisorPage(
            services: () => [kitchen],
            ask: (_, __, ___) {
              calls++;
              return calls == 1
                  ? response.future
                  : Future.value(const AdvisorReply('Đã nhận lại câu hỏi.'));
            })));
    await tester.enterText(find.byType(TextField), 'Dọn bếp');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    expect(calls, 1);
    response.completeError(StateError('mất kết nối'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Dọn bếp');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Đã nhận lại câu hỏi.'), findsOneWidget);
  });

  testWidgets('Danh mục trống không gọi Gemini', (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: AdvisorPage(
            services: () => [],
            ask: (_, __, ___) async {
              calls++;
              return const AdvisorReply('');
            })));
    await tester.enterText(find.byType(TextField), 'Dọn bếp');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa có dịch vụ đang mở'), findsOneWidget);
    expect(calls, 0);
  });
}

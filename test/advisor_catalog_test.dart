import 'package:beehome/data/bee_store.dart';
import 'package:beehome/features/advisor/advisor.dart';
import 'package:beehome/features/advisor/advisor_page.dart';
import 'package:beehome/features/advisor/advisor_quota.dart';
import 'package:beehome/features/advisor/catalog_answers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const kitchen = <String, dynamic>{
  'active': true,
  'id': 'kitchen',
  'name': 'Vệ sinh bếp gia đình',
  'price': 360000,
  'unit': 'gói',
  'duration': 2,
  'includes': [
    'Lau mặt bếp và tường chắn dầu',
    'Làm sạch chậu rửa',
    'Lau mặt ngoài tủ bếp'
  ],
  'excludes': ['Tháo máy hút mùi', 'Vệ sinh bên trong lò nướng'],
};
const lastService = [
  AdvisorExchange('Chỗ nấu ăn bám dầu',
      AdvisorReply('Mình gợi ý gói vệ sinh bếp.', ['kitchen']))
];
const followUp = 'Vậy gói này có vệ sinh bên trong lò nướng không?';

void main() {
  final rows = advisorCatalog([kitchen]);

  test('Trả lời từ đúng hạng mục và giữ ngữ cảnh cho câu tiếp theo', () {
    final no = catalogAnswer(rows, lastService, followUp)!;
    expect(no.text, startsWith('Không.'));
    expect(no.text, contains('Vệ sinh bên trong lò nướng'));
    expect(no.serviceIds, ['kitchen']);
    final yes = catalogAnswer(rows, [AdvisorExchange(followUp, no)],
        'Vay goi nay co ve sinh chau rua khong a?')!;
    expect(yes.text, startsWith('Có.'));
    expect(yes.text, contains('Làm sạch chậu rửa'));
  });

  test('Tôn trọng dữ liệu đổi, trống, mâu thuẫn và phân biệt trong với ngoài',
      () {
    expect(
        catalogAnswer(rows, lastService,
                'Gói này có vệ sinh bên ngoài lò nướng không?')!
            .text,
        contains('chưa thể xác nhận'));
    final unknown = advisorCatalog([
      {...kitchen, 'excludes': <String>[]}
    ]);
    expect(catalogAnswer(unknown, lastService, followUp)!.text,
        contains('chưa thể xác nhận'));
    final changed = advisorCatalog([
      {...kitchen, 'includes': 'Vệ sinh bên trong lò nướng', 'excludes': []}
    ]);
    expect(
        catalogAnswer(changed, lastService, followUp)!.text, startsWith('Có.'));
    final conflict = advisorCatalog([
      {...kitchen, 'includes': 'Vệ sinh bên trong lò nướng'}
    ]);
    expect(catalogAnswer(conflict, lastService, followUp)!.text,
        contains('cả hai mục'));
  });

  test('Tên dịch vụ, giá, đơn vị và thời lượng lấy theo bản ghi đang mở', () {
    final live = advisorCatalog([
      {...kitchen, 'price': 99000, 'unit': 'giờ', 'duration': 1.5}
    ]);
    expect(
        catalogAnswer(
                live, [], 'Giá của dịch vụ Vệ sinh bếp gia đình là bao nhiêu?')!
            .text,
        contains('99.000đ / giờ'));
    expect(catalogAnswer(live, lastService, 'Gói này mất bao lâu?')!.text,
        contains('1,5 giờ'));
    expect(
        catalogAnswer(
            advisorCatalog([
              {...kitchen, 'active': false}
            ]),
            lastService,
            followUp),
        isNull);
  });

  test('Không tự chọn gói khi thiếu ngữ cảnh, hỏi so sánh hay đặt lịch', () {
    const other = {'id': 'hourly', 'name': 'Dọn nhà theo giờ', 'active': true};
    final two = advisorCatalog([kitchen, other]);
    expect(catalogAnswer(two, [], followUp), isNull);
    expect(
        catalogAnswer(
            two,
            const [
              AdvisorExchange(
                  'So sánh', AdvisorReply('Hai gói', ['kitchen', 'hourly']))
            ],
            followUp),
        isNull);
    expect(
        catalogAnswer(two, lastService,
            'So sánh Vệ sinh bếp gia đình với Dọn nhà theo giờ'),
        isNull);
    expect(catalogAnswer(two, lastService, 'Gói này thứ sáu còn lịch không?'),
        isNull);
    expect(
        catalogAnswer(two, lastService, 'Nhà mới sửa xong, nên chọn gói nào?'),
        isNull);
  });

  test('Chỉ áp dụng thời gian chờ khi phản hồi có thời gian cụ thể', () {
    final now = DateTime.utc(2026, 11, 24, 7);
    expect(AdvisorQuota.fromMessage('RESOURCE_EXHAUSTED')!.retryAt, isNull);
    expect(
        AdvisorQuota.fromMessage('429: Please retry in 4.3s.', now: now)!
            .retryAt,
        now.add(const Duration(seconds: 5)));
    expect(
        AdvisorQuota.fromMessage('quota exceeded; {"retryDelay":"17s"}',
                now: now)!
            .retryAt,
        now.add(const Duration(seconds: 17)));
    expect(AdvisorQuota.fromMessage('Server Error [500]: high demand'), isNull);
  });

  testWidgets('Câu hỏi lò nướng sau gợi ý không tiêu thêm lượt Gemini',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: AdvisorPage(
      services: () => [kitchen],
      ask: (_, __, ___) async {
        if (++calls > 1) throw const AdvisorQuota();
        return lastService.single.reply;
      },
    )));
    await send(tester, 'Chỗ nấu ăn bám dầu');
    await send(tester, followUp);
    expect(calls, 1);
    expect(find.textContaining('nằm ngoài gói'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hết lượt vẫn chọn được gói, tra cứu và mở đúng chi tiết',
      (tester) async {
    var calls = 0;
    String? selected;
    final List<RecordData> live = [kitchen];
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                  body: TextButton(
                      child: const Text('Hỏi BeeHome'),
                      onPressed: () async {
                        selected = await Navigator.push<String>(
                            ctx,
                            MaterialPageRoute(
                                builder: (_) => AdvisorPage(
                                    services: () => live,
                                    ask: (_, __, ___) async {
                                      calls++;
                                      throw AdvisorQuota(
                                          retryAt: DateTime.now()
                                              .add(const Duration(minutes: 1)));
                                    })));
                      }),
                ))));
    await tester.tap(find.text('Hỏi BeeHome'));
    await tester.pumpAndSettle();
    await send(tester, 'Mình nên chọn gói nào?');
    await send(tester, 'Mình cần so sánh thêm');
    expect(calls, 1);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Mình cần so sánh thêm');
    await tester.tap(find.text('Chọn dịch vụ để tra cứu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vệ sinh bếp gia đình'));
    await tester.pumpAndSettle();
    await send(tester, followUp);
    expect(calls, 1);
    expect(find.textContaining('nằm ngoài gói'), findsOneWidget);
    await tester.tap(find.text('Xem dịch vụ').hitTestable().first);
    await tester.pumpAndSettle();
    expect(selected, 'kitchen');
  });
}

Future<void> send(WidgetTester tester, String message) async {
  await tester.enterText(find.byType(TextField), message);
  await tester.tap(find.byTooltip('Gửi tin nhắn'));
  await tester.pumpAndSettle();
}

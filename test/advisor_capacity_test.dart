import 'package:beehome/features/advisor/advisor.dart';
import 'package:beehome/features/advisor/advisor_gemini.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_test/flutter_test.dart';

const busy = 'Server Error [500]: {"error":{"code":500,'
    '"message":"This model is currently experiencing high demand. '
    'Spikes in demand are usually temporary. Please try again later.",'
    '"status":"INTERNAL"}}';

void main() {
  test('Một lần gọi khi mô hình chính trả lời thành công', () async {
    final calls = <String>[];
    final reply = await requestAdvisorText('Dọn bếp', (model, _) async {
      calls.add(model);
      return 'OK';
    }, primaryModel: 'gemini-4-hydrogen');
    expect(reply, 'OK');
    expect(calls, ['gemini-4-hydrogen']);
  });

  test('Lượt hỏi tiếp giữ nguyên danh mục và ngữ cảnh khi đổi mô hình',
      () async {
    final catalog = advisorCatalog([
      {
        'active': true,
        'id': 'bep',
        'name': 'Vệ sinh bếp',
        'excludes': ['Vệ sinh bên trong lò nướng']
      }
    ]);
    final prompt = advisorRequest(
        catalog,
        [
          const AdvisorExchange('Chỗ nấu ăn bị bám dầu',
              AdvisorReply('Mình gợi ý gói vệ sinh bếp.', ['bep']))
        ],
        'Vậy có vệ sinh bên trong lò nướng không?');
    final calls = <String>[];
    final raw = await requestAdvisorText(prompt, (model, body) async {
      calls.add(model);
      expect(body, prompt);
      if (calls.length == 1) throw FirebaseAIException(busy);
      return '{"kind":"chat","message":"Gói này loại trừ bên trong lò nướng.","serviceIds":[]}';
    }, primaryModel: 'gemini-4-hydrogen');
    expect(calls, ['gemini-4-hydrogen', 'gemini-3.8-flash']);
    expect(AdvisorReply.parse(raw, catalog).text, contains('loại trừ'));
  });

  test('Hai mô hình quá tải chỉ gửi hai lần rồi báo rõ cho khách', () async {
    final calls = <String>[];
    final reply = requestAdvisorText('Dọn bếp', (model, _) async {
      calls.add(model);
      throw FirebaseAIException('Server Error [503]: The model is overloaded.');
    }, primaryModel: 'gemini-4-hydrogen');
    await expectLater(
        reply,
        throwsA(isA<AdvisorIssue>()
            .having((e) => e.message, 'message', contains('quá tải'))));
    expect(calls, ['gemini-4-hydrogen', 'gemini-3.8-flash']);
  });

  test('Chọn Flash trực tiếp thì không gửi trùng tới cùng một mô hình',
      () async {
    var calls = 0;
    final reply = requestAdvisorText('Dọn bếp', (_, __) async {
      calls++;
      throw FirebaseAIException(busy);
    }, primaryModel: 'gemini-3.8-flash');
    await expectLater(reply, throwsA(isA<AdvisorIssue>()));
    expect(calls, 1);
  });

  test('Lỗi quyền, hạn mức và lỗi 500 không rõ nguyên nhân giữ nguyên',
      () async {
    for (final message in [
      '403 App Check token invalid',
      '429 RESOURCE_EXHAUSTED',
      'Server Error [500]: Internal error encountered.',
    ]) {
      final original = FirebaseAIException(message);
      var calls = 0;
      final answer = requestAdvisorText('Dọn bếp', (_, __) async {
        calls++;
        throw original;
      }, primaryModel: 'gemini-4-hydrogen');
      await expectLater(answer, throwsA(same(original)));
      expect(calls, 1);
    }
  });
}

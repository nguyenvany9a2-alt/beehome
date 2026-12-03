class AdvisorQuota implements Exception {
  const AdvisorQuota({this.retryAt});
  final DateTime? retryAt;

  static AdvisorQuota? fromMessage(String text, {DateTime? now}) {
    final quota = RegExp(
        r'\b429\b|resource[ _-]+exhausted|too many requests|\bquota\b|rate[ -]limit exceeded',
        caseSensitive: false);
    if (!quota.hasMatch(text)) return null;
    // Some SDK responses preserve a wait hint in the human-readable message.
    final hint = RegExp(
            r'(?:retry (?:in|after)\s+|"retryDelay"\s*:\s*")(\d{1,8}(?:\.\d+)?)\s*(?:s|seconds?)\b',
            caseSensitive: false)
        .firstMatch(text);
    if (hint == null) return const AdvisorQuota();
    final seconds = double.parse(hint[1]!).ceil();
    return AdvisorQuota(
        retryAt: (now ?? DateTime.now()).add(Duration(seconds: seconds)));
  }

  String get message {
    final at = retryAt?.toLocal();
    if (at == null) {
      return 'Gemini đang giới hạn lượt tư vấn. Bạn vẫn có thể tra cứu giá, thời lượng và phạm vi dịch vụ.';
    }
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
    return 'Gemini đề nghị thử lại từ $time ngày ${at.day}/${at.month}. '
        'Bạn vẫn có thể tra cứu danh mục ngay.';
  }
}

import 'package:flutter/material.dart';
import 'common.dart';

class BeeFooter extends StatelessWidget {
  const BeeFooter(
      {super.key,
      required this.home,
      required this.toTop,
      this.services,
      this.process});
  final VoidCallback home, toTop;
  final VoidCallback? services, process;
  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
        foregroundColor: const Color(0xFFF5EBDD),
        minimumSize: const Size(48, 44));
    return Material(
        color: const Color(0xCA242B23),
        child: SafeArea(
            top: false,
            child: Padding(
                padding: MediaQuery.sizeOf(context).width < 700
                    ? const EdgeInsets.fromLTRB(20, 20, 20, 68)
                    : const EdgeInsets.fromLTRB(22, 22, 72, 22),
                child: Align(
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1110),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  spacing: 22,
                                  runSpacing: 12,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          InkWell(
                                              onTap: home,
                                              child:
                                                  const BeeBrand(light: true)),
                                          const SizedBox(height: 6),
                                          const Text(
                                              'Nền tảng đặt dịch vụ giúp việc tại nhà',
                                              style: TextStyle(
                                                  color: Color(0xFFDFE9E1))),
                                        ]),
                                    Wrap(spacing: 2, runSpacing: 3, children: [
                                      if (services != null)
                                        TextButton(
                                            style: style,
                                            onPressed: services,
                                            child:
                                                const Text('Danh mục dịch vụ')),
                                      if (process != null)
                                        TextButton(
                                            style: style,
                                            onPressed: process,
                                            child: const Text('Cách đặt lịch')),
                                      TextButton.icon(
                                          style: style,
                                          onPressed: toTop,
                                          icon: const Icon(Icons.arrow_upward,
                                              size: 17),
                                          label: const Text('Lên đầu trang')),
                                    ]),
                                  ]),
                            ]))))));
  }
}

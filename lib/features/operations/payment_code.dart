import 'package:flutter/material.dart';

class PaymentCode extends StatelessWidget {
  const PaymentCode({super.key, required this.rows});
  final List<String> rows;
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Mã VietQR thanh toán đơn',
      image: true,
      child: CustomPaint(size: const Size.square(230), painter: _Code(rows)));
}

class _Code extends CustomPainter {
  _Code(this.rows);
  final List<String> rows;
  @override
  void paint(Canvas c, Size s) {
    final paint = Paint()
      ..isAntiAlias = false
      ..color = Colors.white;
    c.drawRect(Offset.zero & s, paint);
    final unit = s.shortestSide / (rows.length + 8);
    paint.color = Colors.black;
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        if (rows[y].codeUnitAt(x) == 49) {
          c.drawRect(
              Rect.fromLTRB(
                  ((x + 4) * unit).roundToDouble(),
                  ((y + 4) * unit).roundToDouble(),
                  ((x + 5) * unit).roundToDouble(),
                  ((y + 5) * unit).roundToDouble()),
              paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Code old) => rows != old.rows;
}

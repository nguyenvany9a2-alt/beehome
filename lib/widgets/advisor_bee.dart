import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../data/bee_store.dart';
import '../features/advisor/advisor_page.dart';
import '../features/advisor/advisor_history.dart';

class AdvisorBee extends StatefulWidget {
  const AdvisorBee(
      {super.key,
      this.userId,
      required this.child,
      required this.services,
      required this.onService});
  final Widget child;
  final String? userId;
  final List<RecordData> Function() services;
  final ValueChanged<RecordData> onService;
  @override
  State<AdvisorBee> createState() => _BeeState();
}

class _BeeState extends State<AdvisorBee> {
  Offset? point;
  bool open = false;
  late AdvisorHistory history = AdvisorHistory.forUser(widget.userId);

  @override
  void didUpdateWidget(AdvisorBee oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.userId != oldWidget.userId) {
      history = AdvisorHistory.forUser(widget.userId);
    }
  }

  Future<void> chat() async {
    if (open) return;
    open = true;
    try {
      final current = history;
      final id = await showAdvisorChat(context,
          history: current,
          services: () =>
              mounted && current == history ? widget.services() : []);
      if (!mounted || id == null || current != history) return;
      for (final s in widget.services()) {
        if (s['active'] == true && s['id'] == id) {
          widget.onService(s);
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dịch vụ vừa ngừng nhận lịch.')));
    } finally {
      open = false;
    }
  }

  @override
  Widget build(BuildContext c) => LayoutBuilder(builder: (c, b) {
        final maxX = (b.maxWidth - 58).clamp(0.0, double.infinity).toDouble(),
            maxY = (b.maxHeight - 60).clamp(0.0, double.infinity).toDouble();
        Offset bound(Offset p) => Offset(
            p.dx.clamp(0.0, maxX).toDouble(), p.dy.clamp(0.0, maxY).toDouble());
        final pos = bound(point ?? Offset(maxX - 12, maxY - 16));
        return Stack(children: [
          Positioned.fill(child: widget.child),
          Positioned(
              left: pos.dx,
              top: pos.dy,
              child: GestureDetector(
                  onPanUpdate: (d) =>
                      setState(() => point = bound(pos + d.delta)),
                  child: Material(
                      elevation: 5,
                      color: honey,
                      shape: const CircleBorder(),
                      child: IconButton(
                          tooltip: 'Trợ lý BeeHome · kéo để di chuyển',
                          onPressed: chat,
                          iconSize: 37,
                          icon: CustomPaint(
                              size: const Size(38, 38),
                              painter: _BeePainter())))))
        ]);
      });
}

class _BeePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 40, s.height / 40);
    final p = Paint()..isAntiAlias = true;
    p.color = const Color(0xFFEDFFF7);
    c.drawOval(const Rect.fromLTWH(11, 4, 12, 16), p);
    c.drawOval(const Rect.fromLTWH(20, 5, 11, 14), p);
    p.color = forest;
    c.drawOval(const Rect.fromLTWH(5, 15, 29, 20), p);
    p.color = const Color(0xFFFFC54B);
    c.drawOval(const Rect.fromLTWH(8, 17, 23, 16), p);
    c.save();
    c.clipPath(Path()..addOval(const Rect.fromLTWH(8, 17, 23, 16)));
    p.color = forest;
    c.drawRect(const Rect.fromLTWH(13, 15, 3, 20), p);
    c.drawRect(const Rect.fromLTWH(20, 15, 3, 20), p);
    c.restore();
    p.color = forest;
    c.drawCircle(const Offset(31, 22), 6, p);
    p.color = Colors.white;
    c.drawCircle(const Offset(33, 21), 1.3, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../account/pick_native.dart'
    if (dart.library.js_interop) '../account/pick_web.dart'
    show openMapAttribution;

class LatLng {
  const LatLng(this.latitude, this.longitude);
  final double latitude, longitude;
}

class BeePin {
  const BeePin(
      {required this.point,
      required this.child,
      this.width = 40,
      this.height = 40});
  final LatLng point;
  final Widget child;
  final double width, height;
}

Offset mapPixel(LatLng p, int z) {
  final n = 256.0 * (1 << z),
      phi = p.latitude.clamp(-85.0511, 85.0511) * math.pi / 180;
  return Offset((p.longitude + 180) / 360 * n,
      (1 - math.log(math.tan(phi) + 1 / math.cos(phi)) / math.pi) / 2 * n);
}

LatLng mapLocation(Offset xy, int z) {
  final n = 256.0 * (1 << z), v = math.pi * (1 - 2 * xy.dy.clamp(0.0, n) / n);
  return LatLng(math.atan((math.exp(v) - math.exp(-v)) / 2) * 180 / math.pi,
      ((xy.dx / n * 360) % 360) - 180);
}

double distanceKm(LatLng a, LatLng b) {
  const r = math.pi / 180;
  final h = math.pow(math.sin((b.latitude - a.latitude) * r / 2), 2) +
      math.cos(a.latitude * r) *
          math.cos(b.latitude * r) *
          math.pow(math.sin((b.longitude - a.longitude) * r / 2), 2);
  return 12742 * math.asin(math.sqrt(h.clamp(0, 1)));
}

class BeeMap extends StatefulWidget {
  const BeeMap({super.key, required this.markers, this.point, this.onTap});
  final List<BeePin> markers;
  final LatLng? point;
  final ValueChanged<LatLng>? onTap;
  @override
  State<BeeMap> createState() => _BeeMapState();
}

class _BeeMapState extends State<BeeMap> {
  late LatLng center = widget.point ?? const LatLng(10.80, 106.69);
  int zoom = 12, startZoom = 12;
  LatLng? anchor;
  @override
  Widget build(BuildContext c) => SizedBox(
      height: 330,
      child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: LayoutBuilder(builder: (c, b) {
            final half = Offset(b.maxWidth / 2, b.maxHeight / 2),
                origin = mapPixel(center, zoom) - half,
                levels = 1 << zoom;
            final left = (origin.dx / 256).floor(),
                top = (origin.dy / 256).floor();
            final right = ((origin.dx + b.maxWidth) / 256).floor(),
                bottom = ((origin.dy + b.maxHeight) / 256).floor();
            const template = String.fromEnvironment('BEE_MAP_TILES',
                defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
            String url(int x, int y) => template
                .replaceAll('{z}', '$zoom')
                .replaceAll('{x}', '${x % levels}')
                .replaceAll('{y}', '$y');
            return Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned.fill(
                  child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: widget.onTap == null
                          ? null
                          : (d) => widget.onTap!(
                              mapLocation(origin + d.localPosition, zoom)),
                      onScaleStart: (d) {
                        startZoom = zoom;
                        anchor = mapLocation(origin + d.localFocalPoint, zoom);
                      },
                      onScaleUpdate: (d) {
                        if (anchor == null) return;
                        final z =
                            (startZoom + (math.log(d.scale) / math.ln2).round())
                                .clamp(3, 18)
                                .toInt();
                        setState(() {
                          zoom = z;
                          center = mapLocation(
                              mapPixel(anchor!, z) - d.localFocalPoint + half,
                              z);
                        });
                      },
                      child: ColoredBox(
                          color: const Color(0xFFE7ECE0),
                          child: Stack(children: [
                            for (var x = left; x <= right; x++)
                              for (var y = top; y <= bottom; y++)
                                if (y >= 0 && y < levels)
                                  Positioned(
                                      left: x * 256.0 - origin.dx,
                                      top: y * 256.0 - origin.dy,
                                      width: 256,
                                      height: 256,
                                      child: Image.network(url(x, y),
                                          key: ValueKey(url(x, y)),
                                          excludeFromSemantics: true,
                                          headers: kIsWeb
                                              ? null
                                              : const {
                                                  'User-Agent':
                                                      'BeeHome/1.0 (+https://github.com/nguyenvany9a2-alt/beehome)'
                                                },
                                          fit: BoxFit.fill,
                                          errorBuilder: (c, e, s) =>
                                              const Center(
                                                  child: Text(
                                                      'Chưa tải được bản đồ',
                                                      style: TextStyle(
                                                          fontSize: 10)))))
                          ])))),
              for (final m in widget.markers)
                Positioned(
                    left: mapPixel(m.point, zoom).dx - origin.dx - m.width / 2,
                    top: mapPixel(m.point, zoom).dy - origin.dy - m.height / 2,
                    width: m.width,
                    height: m.height,
                    child: m.child),
              Positioned(
                  top: 6,
                  right: 6,
                  child: Material(
                      borderRadius: BorderRadius.circular(8),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            tooltip: 'Phóng to',
                            onPressed:
                                zoom < 18 ? () => setState(() => zoom++) : null,
                            icon: const Icon(Icons.add)),
                        IconButton(
                            tooltip: 'Thu nhỏ',
                            onPressed:
                                zoom > 3 ? () => setState(() => zoom--) : null,
                            icon: const Icon(Icons.remove))
                      ]))),
              Positioned(
                  bottom: 0,
                  right: 0,
                  child: Material(
                      color: Colors.white,
                      child: InkWell(
                          onTap: openMapAttribution,
                          child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Text('© OpenStreetMap contributors',
                                  style: TextStyle(fontSize: 11))))))
            ]);
          })));
}

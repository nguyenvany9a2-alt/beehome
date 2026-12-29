import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../data/bee_store.dart';

class ServicePhoto extends StatelessWidget {
  const ServicePhoto(this.service, {super.key});
  final RecordData service;

  String? get bundled {
    final name = folded('${service['name'] ?? service['serviceName'] ?? ''}');
    const subjects = {
      'bep': 'cook',
      'ban cong': 'balcony',
      'phong tam': 'bath',
      'kinh': 'glass',
      'giat': 'wash',
      'ui va gap': 'iron',
      'ui quan': 'iron',
      'don nha': 'sofa',
    };
    for (final entry in subjects.entries) {
      if (name.contains(entry.key)) {
        return 'assets/images/services/${entry.value}.webp';
      }
    }
    if (name.contains('can ho')) return 'assets/images/saigon-living-room.webp';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final url = '${service['imageUrl'] ?? ''}'.trim();
    final path = bundled;
    Widget icon() => ColoredBox(
        color: leaf,
        child: Center(
            child:
                Icon(serviceGlyph(service['icon']), size: 36, color: forest)));
    Widget local() => path == null
        ? icon()
        : Image.asset(path,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, e, t) => icon());
    return url.isEmpty
        ? local()
        : Image.network(url,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, e, t) => local());
  }
}

import 'package:flutter/material.dart';
import '../core/theme.dart';

class PageHeading extends StatelessWidget {
  const PageHeading(this.title, {super.key, this.description, this.action});
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final heading =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
          header: true,
          child:
              Text(title, style: Theme.of(context).textTheme.headlineMedium)),
      if (description != null) ...[
        const SizedBox(height: 5),
        Text(description!, style: const TextStyle(color: muted, height: 1.45)),
      ],
    ]);
    return LayoutBuilder(builder: (_, box) {
      if (action == null) return heading;
      if (box.maxWidth < 420) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          heading,
          const SizedBox(height: 8),
          action!,
        ]);
      }
      return Row(children: [
        Expanded(child: heading),
        const SizedBox(width: 16),
        action!
      ]);
    });
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard(this.title,
      {super.key, required this.icon, required this.child, this.note});
  final String title;
  final IconData icon;
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFCFFFEFA),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: line)),
      child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(icon, size: 21, color: forest),
                const SizedBox(width: 9),
                Expanded(
                    child: Semantics(
                        header: true,
                        child: Text(title,
                            style: Theme.of(context).textTheme.titleLarge))),
              ]),
              if (note != null) ...[
                const SizedBox(height: 6),
                Text(note!, style: const TextStyle(color: muted))
              ],
              const SizedBox(height: 15),
              child,
            ],
          )),
    );
  }
}

class AdaptiveTiles extends StatelessWidget {
  const AdaptiveTiles(
      {super.key,
      required this.children,
      this.minWidth = 225,
      this.maxColumns = 4,
      this.gap = 12});
  final List<Widget> children;
  final double minWidth, gap;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final scale =
            (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.8);
        final count = ((box.maxWidth + gap) / (minWidth * scale + gap))
            .floor()
            .clamp(1, maxColumns);
        final width = ((box.maxWidth - (count - 1) * gap) / count)
            .clamp(0.0, box.maxWidth);
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final child in children) SizedBox(width: width, child: child),
        ]);
      });
}

class MetricCard extends StatelessWidget {
  const MetricCard(this.label, this.value, this.icon,
      {super.key, this.featured = false});
  final String label, value;
  final IconData icon;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: featured ? forest : const Color(0xFFFFFEFA),
          border: Border.all(color: featured ? forest : line),
        ),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 21, color: featured ? honey : forest),
                const SizedBox(height: 12),
                Text(value,
                    style: TextStyle(
                        fontSize: 23,
                        height: 1.16,
                        fontWeight: FontWeight.w700,
                        color: featured ? Colors.white : ink)),
                const SizedBox(height: 5),
                Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        color: featured ? const Color(0xFFE4F0E3) : muted)),
              ],
            )));
  }
}

class RatingStars extends StatelessWidget {
  const RatingStars(this.rating, {super.key, this.size = 19});
  final num rating;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
      label: '${rating.toStringAsFixed(rating % 1 == 0 ? 0 : 1)} trên 5 sao',
      child: ExcludeSemantics(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (int i = 0; i < 5; i++)
          Icon(
              rating >= i + 1
                  ? Icons.star_rounded
                  : rating >= i + .5
                      ? Icons.star_half_rounded
                      : Icons.star_outline_rounded,
              color: const Color(0xFF966313),
              size: size),
      ])));
}

String workDuration(num? hours) {
  if (hours == null) return '—';
  if (hours == 0) return '0 giờ';
  final minutes = (hours * 60).round();
  if (minutes < 1) return 'Dưới 1 phút';
  if (minutes < 60) return '$minutes phút';
  final remainder = minutes % 60;
  return '${minutes ~/ 60} giờ${remainder == 0 ? '' : ' $remainder phút'}';
}

String shortDay(dynamic raw) {
  final t = raw?.toString() ?? '';
  final parsed = DateTime.tryParse(t);
  if (parsed == null) return t;
  final day = parsed.isUtc ? parsed.add(const Duration(hours: 7)) : parsed;
  return '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}';
}

class ReviewLine extends StatelessWidget {
  const ReviewLine(
      {super.key,
      required this.stars,
      required this.date,
      required this.comment});
  final num stars;
  final String date, comment;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
            spacing: 12,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RatingStars(stars),
              if (date.isNotEmpty)
                Text(shortDay(date),
                    style: const TextStyle(color: muted, fontSize: 13)),
            ]),
        if (comment.trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(comment)
        ],
      ]));
}

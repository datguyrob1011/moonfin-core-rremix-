import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../widgets/bounded_network_image.dart';

/// One of the hub's wrapping papers. Tiles cycle through them so a row of
/// shows reads as a pile of presents rather than one repeated tile.
class GiftWrapPaper {
  final Color stripe;
  final Color ground;
  final Color panel;
  final Color ribbon;
  final Color nameColor;

  const GiftWrapPaper({
    required this.stripe,
    required this.ground,
    required this.panel,
    required this.ribbon,
    required this.nameColor,
  });

  static const peppermint = GiftWrapPaper(
    stripe: Color(0xFFC62828),
    ground: Color(0xFFFFF8EC),
    // Deep red, not cream: Jellyfin logos are nearly all white.
    panel: Color(0xFF7A1418),
    ribbon: Color(0xFF2E7D32),
    nameColor: Color(0xFFFFF8EC),
  );

  static const papers = [
    // Peppermint: red candy stripes on cream around a deep red panel.
    peppermint,
    // Evergreen: green stripes with a gold bow.
    GiftWrapPaper(
      stripe: Color(0xFF1B5E20),
      ground: Color(0xFFE8F5E9),
      panel: Color(0xFF2E7D32),
      ribbon: Color(0xFFFFC107),
      nameColor: Color(0xFFFFF8E1),
    ),
    // Midnight: navy and silver with a red bow.
    GiftWrapPaper(
      stripe: Color(0xFF1A237E),
      ground: Color(0xFFE3E7F1),
      panel: Color(0xFF0D1440),
      ribbon: Color(0xFFD32F2F),
      nameColor: Color(0xFFE8EAF6),
    ),
  ];

  static GiftWrapPaper forIndex(int index) => papers[index % papers.length];
}

/// A show tile wrapped like a present: striped paper around a panel holding
/// the show's logo, with a bow in the corner. Falls back to the show's name
/// when it has no logo.
class GiftWrapFrame extends StatelessWidget {
  final GiftWrapPaper paper;
  final String? logoUrl;
  final String name;

  const GiftWrapFrame({
    super.key,
    required this.paper,
    required this.logoUrl,
    required this.name,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final border = math.min(w, h) * 0.11;
        final nameFallback = _NameFallback(name: name, color: paper.nameColor);
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _StripePainter(paper)),
            Padding(
              padding: EdgeInsets.all(border),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: paper.panel,
                  borderRadius: BorderRadius.circular(border * 0.5),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33000000), blurRadius: 6),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: border * 0.9,
                    vertical: border * 0.6,
                  ),
                  child: logoUrl == null
                      ? nameFallback
                      : BoundedNetworkImage(
                          imageUrl: logoUrl!,
                          fit: BoxFit.contain,
                          maxWidth: 600,
                          errorBuilder: (_, _, _) => nameFallback,
                        ),
                ),
              ),
            ),
            CustomPaint(painter: _BowPainter(paper.ribbon, border)),
          ],
        );
      },
    );
  }
}

class _NameFallback extends StatelessWidget {
  final String name;
  final Color color;

  const _NameFallback({required this.name, required this.color});

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        name,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: TextStyle(
          color: color,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    ),
  );
}

/// Diagonal candy stripes across the whole tile.
class _StripePainter extends CustomPainter {
  final GiftWrapPaper paper;

  _StripePainter(this.paper);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper.ground);
    final stripeWidth = math.max(6.0, size.shortestSide * 0.075);
    final paint = Paint()..color = paper.stripe;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (
      var x = -size.height;
      x < size.width + size.height;
      x += stripeWidth * 2
    ) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripeWidth, size.height)
        ..lineTo(x + stripeWidth + size.height, 0)
        ..lineTo(x + size.height, 0)
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StripePainter old) => old.paper != paper;
}

/// A ribbon bow tied over the top-left corner of the panel.
class _BowPainter extends CustomPainter {
  final Color color;
  final double border;

  _BowPainter(this.color, this.border);

  @override
  void paint(Canvas canvas, Size size) {
    final knot = Offset(border * 1.9, border * 1.45);
    final loop = border * 1.6;
    final fill = Paint()..color = color;
    final shade = Paint()..color = Color.lerp(color, Colors.black, 0.28)!;
    final shine = Paint()
      ..color = Colors.white.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.0, border * 0.12);

    // Two tails hanging down from the knot, notched at the ends.
    for (final dir in [-1.0, 1.0]) {
      final end = knot + Offset(dir * loop * 0.55, loop * 1.25);
      final tail = Path()
        ..moveTo(knot.dx - loop * 0.12, knot.dy)
        ..lineTo(knot.dx + loop * 0.12, knot.dy)
        ..lineTo(end.dx + loop * 0.2, end.dy)
        ..lineTo(end.dx, end.dy - loop * 0.14)
        ..lineTo(end.dx - loop * 0.2, end.dy)
        ..close();
      canvas.drawPath(tail, shade);
    }

    // A loop either side of the knot, tilted slightly up.
    for (final dir in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(knot.dx, knot.dy);
      canvas.rotate(dir < 0 ? math.pi + 0.35 : -0.35);
      final outer = Rect.fromLTWH(0, -loop * 0.42, loop, loop * 0.84);
      canvas.drawOval(outer, fill);
      canvas.drawOval(
        Rect.fromLTWH(loop * 0.25, -loop * 0.16, loop * 0.55, loop * 0.32),
        shade,
      );
      canvas.drawArc(outer.deflate(loop * 0.1), -1.9, 1.2, false, shine);
      canvas.restore();
    }

    final knotRect = Rect.fromCenter(
      center: knot,
      width: loop * 0.5,
      height: loop * 0.56,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(knotRect, Radius.circular(loop * 0.14)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        knotRect.deflate(loop * 0.07),
        Radius.circular(loop * 0.1),
      ),
      shade..color = Color.lerp(color, Colors.black, 0.12)!,
    );
  }

  @override
  bool shouldRepaint(_BowPainter old) =>
      old.color != color || old.border != border;
}

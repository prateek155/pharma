import 'package:flutter/material.dart';

/// Royal Sapphire & Indigo Blue palette matching the PharmaHub Owner Portal (`tw_theme.dart`).
class MarketingColors {
  MarketingColors._();

  static const brandGreen = Color(0xFF2563EB); // Primary Royal Sapphire Blue (indigo700)
  static const emerald = Color(0xFF4338CA);    // Indigo Accent
  static const teal = Color(0xFF172554);       // Deep Navy Blue (indigo950)
  static const ink = Color(0xFF0F172A);
  static const body = Color(0xFF475569);
  static const muted = Color(0xFF60708A);
  static const border = Color(0xFFDCE3EF);     // Cool blue-gray border matching Owner ERP
  static const softBg = Color(0xFFF4F6FB);     // Cool slate canvas matching Owner ERP
  static const greenSoft = Color(0xFFEFF6FF);  // Soft ice blue tint (indigo50)
  static const greenBorder = Color(0xFFBFDBFE);// Crisp sapphire border
  static const amberSoft = Color(0xFFFFFBEB);
  static const amberBorder = Color(0xFFFDE68A);
  static const amberText = Color(0xFF92400E);
  static const blue = Color(0xFF2563EB);
  static const indigo = Color(0xFF7C3AED);

  static const ctaGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF4338CA), Color(0xFF2563EB), Color(0xFF172554)],
  );

  static const headlineGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF4338CA), Color(0xFF2563EB), Color(0xFF7C3AED)],
  );
}

class GradientText extends StatelessWidget {
  const GradientText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign = TextAlign.left,
    this.gradient = MarketingColors.headlineGradient,
  });

  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) =>
          gradient.createShader(Offset.zero & bounds.size),
      child: Text(text, style: style, textAlign: textAlign),
    );
  }
}

class PrimaryGradientButton extends StatelessWidget {
  const PrimaryGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: MarketingColors.ctaGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x302563EB),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 17),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle architectural grid background matching the PharmaDost hero canvas.
class HeroGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x0D0F172A)
      ..strokeWidth = 1;
    const step = 42.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

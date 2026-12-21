// Shared building blocks: raised card, buttons, error box, empty state, rank badge,
// avatar, logo (the web frontend's Shell.tsx / Logs.tsx / Avatar.tsx look).
import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/theme.dart';

/// A raised surface: faint top-lit gradient, hairline border, soft shadow below.
class HCard extends StatelessWidget {
  const HCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.width});
  final Widget child;
  final EdgeInsets padding;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: C.w(0.08)),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.w(0.055), C.w(0.025)]),
          boxShadow: [BoxShadow(color: C.b(0.45), blurRadius: 28, offset: const Offset(0, 10), spreadRadius: -14)],
        ),
        child: child,
      );
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.size = 15});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w600));
}

/// Small grey explanatory text.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key, this.top = 4});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Text(text, style: TextStyle(fontSize: 12, height: 1.5, color: C.w(0.45))),
      );
}

/// The one primary action: emerald gradient, top highlight, soft glow.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed, this.icon, this.big = false, this.pill = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool big, pill;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _hover = false, _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onPressed != null;
    final r = BorderRadius.circular(widget.pill ? 999 : (widget.big ? 12 : 10));
    return MouseRegion(
      cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapDown: on ? (_) => setState(() => _down = true) : null,
        onTapUp: on ? (_) => setState(() => _down = false) : null,
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: widget.big ? const EdgeInsets.symmetric(horizontal: 24, vertical: 13) : const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: on
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: _hover ? const [Color(0xFF34D399), Color(0xFF10B981)] : const [Color(0xFF22C58B), Color(0xFF059669)])
                  : null,
              color: on ? null : C.w(0.1),
              border: Border(top: BorderSide(color: on ? C.w(0.35) : Colors.transparent)),
              boxShadow: on ? [BoxShadow(color: C.emerald.withValues(alpha: _hover ? 0.45 : 0.28), blurRadius: _hover ? 22 : 14, offset: const Offset(0, 4))] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: widget.big ? 19 : 16, color: on ? const Color(0xFF04120C) : C.w(0.4)), const SizedBox(width: 8)],
              Text(widget.label,
                  style: TextStyle(fontSize: widget.big ? 17 : 14, fontWeight: FontWeight.w700, color: on ? const Color(0xFF04120C) : C.w(0.4))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A quiet button: translucent white, brighter on hover.
class SoftButton extends StatelessWidget {
  const SoftButton({super.key, required this.label, this.onPressed, this.icon, this.big = false, this.danger = false, this.selected = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool big, danger, selected;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null;
    return Opacity(
      opacity: on ? 1 : 0.5,
      child: Material(
        color: selected ? C.emerald500.withValues(alpha: 0.2) : C.w(0.1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(big ? 12 : 8),
          side: BorderSide(color: selected ? C.emerald : (big ? C.w(0.15) : Colors.transparent)),
        ),
        child: InkWell(
          onTap: onPressed,
          hoverColor: danger ? const Color(0xB3BE123C) : C.w(0.1),
          borderRadius: BorderRadius.circular(big ? 12 : 8),
          child: Padding(
            padding: big ? const EdgeInsets.symmetric(horizontal: 24, vertical: 13) : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: big ? 18 : 15, color: C.w(0.85)), SizedBox(width: big ? 8 : 5)],
              Text(label, style: TextStyle(fontSize: big ? 17 : 13, fontWeight: big ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A text link ("全部牌谱 →").
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, child: Text(text, style: const TextStyle(fontSize: 13, color: C.emerald300))),
      );
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: const Color(0x80881337), borderRadius: BorderRadius.circular(8)),
        child: Text(message, style: const TextStyle(fontSize: 14, color: Color(0xFFFFE4E6))),
      );
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.height = 46, this.opacity = 1});
  final double height, opacity;
  @override
  Widget build(BuildContext context) {
    final path = App.resource('logo/hibari-small.svg');
    if (path == null) return SizedBox(height: height, width: height);
    return Opacity(opacity: opacity, child: SvgPicture.file(File(path), height: height));
  }
}

/// Nothing to show yet: the logo, what this place will hold, and where to go.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.text, this.action, this.onAction});
  final String title, text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => HCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Center(
          child: Column(children: [
            const Logo(height: 64, opacity: 0.6),
            const SizedBox(height: 12),
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.w(0.85))),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.6, color: C.w(0.5))),
            ),
            if (action != null) ...[const SizedBox(height: 16), PrimaryButton(label: action!, onPressed: onAction, pill: true)],
          ]),
        ),
      );
}

class RankBadge extends StatelessWidget {
  const RankBadge(this.rank, {super.key, this.size = 28});
  final int rank;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (rank) {
      1 => (C.amber, Colors.black),
      2 => (const Color(0xFFCBD5E1), Colors.black),
      3 => (const Color(0xCC9A3412), Colors.white),
      _ => (C.w(0.1), C.w(0.6)),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text('$rank', style: TextStyle(fontSize: size * 0.5, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// Square avatar: the image, or the initial on a gradient picked from the name.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.url, required this.name, required this.size, this.ring = false});
  final String? url;
  final String name;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(size * 0.18);
    Widget inner;
    if (url != null) {
      inner = Image.network(url!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => _initial());
    } else {
      inner = _initial();
    }
    return Container(
      decoration: ring ? BoxDecoration(borderRadius: r, border: Border.all(color: C.w(0.2), width: 2)) : null,
      child: ClipRRect(borderRadius: r, child: SizedBox(width: size, height: size, child: inner)),
    );
  }

  Widget _initial() {
    var h = 0;
    for (final c in (name.isEmpty ? '?' : name).runes) {
      h = (h * 31 + c) % 360;
    }
    final m = RegExp(r'-([A-Za-z0-9])$').firstMatch(name);
    final initial = m != null ? m.group(1)!.toUpperCase() : String.fromCharCode((name.isEmpty ? '?' : name).runes.first).toUpperCase();
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [HSLColor.fromAHSL(1, h.toDouble(), 0.55, 0.45).toColor(), HSLColor.fromAHSL(1, ((h + 40) % 360).toDouble(), 0.6, 0.25).toColor()],
        ),
      ),
      child: Text(initial, style: TextStyle(fontSize: size * 0.46, fontWeight: FontWeight.w900, color: C.w(0.9))),
    );
  }
}

String formatDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  String p(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}';
}

String pct(num? v) => v == null ? '—' : '${(v * 100).toStringAsFixed(1)}%';

/// A small tag ("东风", "代打").
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color, this.textColor});
  final String text;
  final Color? color, textColor;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color ?? C.w(0.07), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: TextStyle(fontSize: 12, color: textColor ?? C.w(0.75))),
      );
}

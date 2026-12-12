import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Multi-touch safe push button (uses raw pointer events).
class PadButton extends StatefulWidget {
  const PadButton({
    super.key,
    required this.width,
    required this.height,
    required this.color,
    required this.onChanged,
    this.label,
    this.icon,
    this.round = true,
    this.opacity = 1,
    this.haptic = true,
  });

  final double width;
  final double height;
  final Color color;
  final ValueChanged<bool> onChanged;
  final String? label;
  final IconData? icon;
  final bool round;
  final double opacity;
  final bool haptic;

  @override
  State<PadButton> createState() => _PadButtonState();
}

class _PadButtonState extends State<PadButton> {
  final Set<int> _ptrs = <int>{};
  bool get _down => _ptrs.isNotEmpty;

  void _onDown(PointerDownEvent e) {
    final was = _down;
    _ptrs.add(e.pointer);
    if (!was) {
      setState(() {});
      widget.onChanged(true);
      if (widget.haptic) HapticFeedback.lightImpact();
    }
  }

  void _onUp(PointerEvent e) {
    if (_ptrs.remove(e.pointer) && _ptrs.isEmpty) {
      setState(() {});
      widget.onChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final radius = widget.round ? widget.height / 2 : widget.height * 0.22;
    final fg = _down ? Colors.black : c;
    final fontSize = math.min(widget.width, widget.height) * 0.42;
    Widget content;
    if (widget.icon != null) {
      content = Icon(widget.icon, color: fg, size: widget.height * 0.55);
    } else {
      content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            widget.label ?? '',
            style: TextStyle(
              color: fg,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      );
    }
    return Opacity(
      opacity: widget.opacity,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onDown,
        onPointerUp: _onUp,
        onPointerCancel: _onUp,
        child: Container(
          width: widget.width,
          height: widget.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _down ? c : c.withOpacity(0.16),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: c, width: 2.5),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Analog stick. Reports x,y in -1..1 (y positive = down).
class PadStick extends StatefulWidget {
  const PadStick({
    super.key,
    required this.size,
    required this.accent,
    required this.onChanged,
    this.opacity = 1,
  });

  final double size;
  final Color accent;
  final double opacity;
  final void Function(double x, double y) onChanged;

  @override
  State<PadStick> createState() => _PadStickState();
}

class _PadStickState extends State<PadStick> {
  int? _ptr;
  Offset _v = Offset.zero;

  void _calc(Offset p) {
    final c = Offset(widget.size / 2, widget.size / 2);
    final r = widget.size * 0.34;
    var d = (p - c) / r;
    final m = d.distance;
    if (m > 1) d = d / m;
    setState(() => _v = d);
    widget.onChanged(d.dx, d.dy);
  }

  void _end(PointerEvent e) {
    if (e.pointer == _ptr) {
      _ptr = null;
      setState(() => _v = Offset.zero);
      widget.onChanged(0, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_ptr != null) return;
          _ptr = e.pointer;
          _calc(e.localPosition);
        },
        onPointerMove: (e) {
          if (e.pointer == _ptr) _calc(e.localPosition);
        },
        onPointerUp: _end,
        onPointerCancel: _end,
        child: CustomPaint(
          painter: _StickPainter(_v, widget.accent, widget.opacity),
        ),
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.v, this.accent, this.opacity);

  final Offset v;
  final Color accent;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
        c, r * 0.98, Paint()..color = const Color(0xFF141414).withOpacity(opacity));
    canvas.drawCircle(
        c,
        r * 0.98,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = accent.withOpacity(opacity));
    canvas.drawCircle(
        c,
        r * 0.62,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = accent.withOpacity(0.35 * opacity));
    final kc = c + v * (size.width * 0.34);
    final dark = Color.lerp(accent, Colors.black, 0.65)!;
    canvas.drawCircle(
        kc,
        r * 0.40,
        Paint()
          ..shader = RadialGradient(colors: [
            accent.withOpacity(opacity),
            dark.withOpacity(opacity),
          ]).createShader(Rect.fromCircle(center: kc, radius: r * 0.40)));
    canvas.drawCircle(
        kc,
        r * 0.40,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withOpacity(0.25 * opacity));
  }

  @override
  bool shouldRepaint(covariant _StickPainter o) =>
      o.v != v || o.accent != accent || o.opacity != opacity;
}

/// D-pad: a single touch area; supports diagonals.
class PadDpad extends StatefulWidget {
  const PadDpad({
    super.key,
    required this.size,
    required this.accent,
    required this.onChanged,
    this.opacity = 1,
    this.haptic = true,
  });

  final double size;
  final Color accent;
  final double opacity;
  final bool haptic;
  final void Function(bool up, bool down, bool left, bool right) onChanged;

  @override
  State<PadDpad> createState() => _PadDpadState();
}

class _PadDpadState extends State<PadDpad> {
  int? _ptr;
  bool _u = false, _d = false, _l = false, _r = false;

  void _calc(Offset p) {
    final c = widget.size / 2;
    final ax = (p.dx - c) / c;
    final ay = (p.dy - c) / c;
    final nu = ay < -0.30;
    final nd = ay > 0.30;
    final nl = ax < -0.30;
    final nr = ax > 0.30;
    if (nu != _u || nd != _d || nl != _l || nr != _r) {
      final wasNone = !(_u || _d || _l || _r);
      setState(() {
        _u = nu;
        _d = nd;
        _l = nl;
        _r = nr;
      });
      if (wasNone && widget.haptic && (nu || nd || nl || nr)) {
        HapticFeedback.lightImpact();
      }
      widget.onChanged(nu, nd, nl, nr);
    }
  }

  void _end(PointerEvent e) {
    if (e.pointer == _ptr) {
      _ptr = null;
      setState(() {
        _u = _d = _l = _r = false;
      });
      widget.onChanged(false, false, false, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_ptr != null) return;
          _ptr = e.pointer;
          _calc(e.localPosition);
        },
        onPointerMove: (e) {
          if (e.pointer == _ptr) _calc(e.localPosition);
        },
        onPointerUp: _end,
        onPointerCancel: _end,
        child: CustomPaint(
          painter: _DpadPainter(_u, _d, _l, _r, widget.accent, widget.opacity),
        ),
      ),
    );
  }
}

class _DpadPainter extends CustomPainter {
  _DpadPainter(this.u, this.d, this.l, this.r, this.accent, this.opacity);

  final bool u, d, l, r;
  final Color accent;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final t = s * 0.34;
    final arms = <Rect, bool>{
      Rect.fromLTWH((s - t) / 2, 0, t, s / 2 + 1): u,
      Rect.fromLTWH((s - t) / 2, s / 2 - 1, t, s / 2 + 1): d,
      Rect.fromLTWH(0, (s - t) / 2, s / 2 + 1, t): l,
      Rect.fromLTWH(s / 2 - 1, (s - t) / 2, s / 2 + 1, t): r,
    };
    const radius = Radius.circular(10);
    for (final e in arms.entries) {
      final rr = RRect.fromRectAndRadius(e.key, radius);
      canvas.drawRRect(
        rr,
        Paint()
          ..color = e.value
              ? accent.withOpacity(opacity)
              : const Color(0xFF1A1A1A).withOpacity(opacity),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: size.center(Offset.zero), width: t, height: t),
          const Radius.circular(8)),
      Paint()..color = const Color(0xFF1A1A1A).withOpacity(opacity),
    );
    // tiny arrows
    final ap = Paint()..color = Colors.white.withOpacity(0.35 * opacity);
    void tri(Offset c, double dx, double dy) {
      final p = Path();
      final a = s * 0.05;
      if (dx == 0) {
        p.moveTo(c.dx, c.dy + dy * a);
        p.lineTo(c.dx - a, c.dy - dy * a);
        p.lineTo(c.dx + a, c.dy - dy * a);
      } else {
        p.moveTo(c.dx + dx * a, c.dy);
        p.lineTo(c.dx - dx * a, c.dy - a);
        p.lineTo(c.dx - dx * a, c.dy + a);
      }
      p.close();
      canvas.drawPath(p, ap);
    }

    tri(Offset(s / 2, s * 0.14), 0, -1);
    tri(Offset(s / 2, s * 0.86), 0, 1);
    tri(Offset(s * 0.14, s / 2), -1, 0);
    tri(Offset(s * 0.86, s / 2), 1, 0);

    for (final e in arms.entries) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(e.key, radius),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = accent.withOpacity(opacity),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DpadPainter o) =>
      o.u != u ||
      o.d != d ||
      o.l != l ||
      o.r != r ||
      o.accent != accent ||
      o.opacity != opacity;
}

import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// What every preview window draws behind the thing it shows (a model, a
/// material, a sprite, a skeleton): a light black, with no tint. With one
/// backdrop, every preview window looks the same.
///
/// A 2-D preview, which Flutter paints, fills with [backdrop]. A 3-D view
/// turns its sky off and clears to [sceneClearLinear], the light that the
/// renderer's tonemap (exposure, ACES, sRGB) shows as [backdrop] on screen,
/// so the 2-D and 3-D previews match.
abstract final class PreviewLook {
  /// The backdrop as it shows on screen.
  static const Color backdrop = Color(0xFF1E1E1E);

  /// The grid's lines and the ground line, over [background]: light ones
  /// over a dark background, dark ones over a light.
  static Color ink(Color background) => background.computeLuminance() > 0.45
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);

  /// The linear RGB a 3-D scene drawn at [exposure] clears to for the
  /// backdrop to show as [backdrop] ([clearLinear] of it).
  static (double, double, double) sceneClearLinear({double exposure = 1}) =>
      clearLinear(backdrop, exposure: exposure);

  /// The linear RGB a 3-D scene drawn at [exposure] clears to for its
  /// background to show on screen as the sRGB [shown]: the renderer's
  /// tonemap undone. (A clear colour of [shown] made linear would show
  /// darker: ACES takes a dark grey down toward black.)
  static (double, double, double) clearLinear(
    Color shown, {
    double exposure = 1,
  }) {
    final e = exposure > 0 ? exposure : 1.0;
    return (
      _unToneMapped(shown.r) / e,
      _unToneMapped(shown.g) / e,
      _unToneMapped(shown.b) / e,
    );
  }

  /// The light ACES (Narkowicz's fit, as just_graphics_engine's tonemap
  /// draws it) takes to the sRGB channel [srgb]: the positive root of
  /// `y = x(2.51x + 0.03) / (x(2.43x + 0.59) + 0.14)` for x.
  static double _unToneMapped(double srgb) {
    final y = _linear(srgb).clamp(0.0, 1.0);
    final a = 2.43 * y - 2.51, b = 0.59 * y - 0.03, c = 0.14 * y;
    final d = b * b - 4 * a * c;
    return math.max(0.0, (-b - math.sqrt(math.max(0.0, d))) / (2 * a));
  }

  static double _linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
}

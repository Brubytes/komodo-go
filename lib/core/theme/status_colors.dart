import 'package:material_ui/material_ui.dart';

/// State colors, matching the Komodo web UI (`ui/src/lib/color.ts`).
///
/// The `state*` colors are the web's own values and are meant for icons,
/// charts and indicators. The `status*` colors are for text: the same hues,
/// darkened in light mode (and lightened in dark mode) so they stay readable.
extension StatusColors on ColorScheme {
  bool get _isDark => brightness == Brightness.dark;

  Color get stateGood => const Color(0xFF22C55E);
  Color get stateWarning => const Color(0xFFEAB308);
  Color get stateCritical => const Color(0xFFEF0044);
  Color get stateNeutral => const Color(0xFF3B82F6);
  Color get stateUnknown => const Color(0xFFA855F7);

  Color get statusSuccess =>
      _isDark ? const Color(0xFF34D46F) : const Color(0xFF136F36);

  Color get statusWarning =>
      _isDark ? const Color(0xFFEAB308) : const Color(0xFF855B00);

  Color get statusCritical =>
      _isDark ? const Color(0xFFFF5C86) : const Color(0xFFBA0035);

  Color get statusNeutral =>
      _isDark ? const Color(0xFF6BA4FF) : const Color(0xFF1D5FD1);

  Color get statusUnknown =>
      _isDark ? const Color(0xFFC792FF) : const Color(0xFF7E22CE);

  Color get statusSuccessContainer => stateContainer(stateGood);
  Color get statusWarningContainer => stateContainer(stateWarning);
  Color get statusCriticalContainer => stateContainer(stateCritical);

  /// Opaque tint of [state] for pills, banners and detail headers.
  Color stateContainer(Color state) => Color.alphaBlend(
    state.withValues(alpha: _isDark ? 0.17 : 0.13),
    surface,
  );
}

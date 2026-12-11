import 'package:material_ui/material_ui.dart';

/// Design-system tokens shared across the app.
///
/// Keep these as small, stable primitives (colors, radii, spacing) so widgets
/// don't hard-code styling decisions.
abstract final class AppTokens {
  AppTokens._();

  static const Color brandPrimary = Color(0xFF014226);

  /// Brighter green for readable labels and controls on dark surfaces.
  static const Color brandPrimaryDark = Color(0xFF63CDA2);
  static const Color brandSecondary = Color(0xFF4EB333);

  // Resource accent colors (used consistently across resources, lists, detail pages, and dashboard).
  static const Color resourceServers = Colors.blue;
  static const Color resourceSwarms = Colors.deepPurple;
  static const Color resourceDeployments = Colors.green;
  static const Color resourceStacks = Colors.purple;
  static const Color resourceRepos = Colors.orange;
  static const Color resourceSyncs = Colors.blueGrey;
  static const Color resourceBuilds = Colors.teal;
  static const Color resourceProcedures = Colors.indigo;
  static const Color resourceActions = Colors.cyan;
  static const Color resourceSchedules = Colors.deepOrange;

  static const String systemFontStack =
      '-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,Oxygen,Ubuntu,Cantarell,Fira Sans,Droid Sans,Helvetica Neue,sans-serif';

  static const double radiusMd = 12;
  static const double radiusLg = 24;
  static const EdgeInsets inputPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 16,
  );
}

/// Shared spacing scale. Prefer these over magic numbers in new widgets.
abstract final class AppSpacing {
  AppSpacing._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

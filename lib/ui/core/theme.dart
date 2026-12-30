import 'package:material_ui/material_ui.dart';

class RigPilotColors {
  static const Color background = Color(0xFF0B0D12);
  static const Color surface = Color(0xFF15171C);
  static const Color surfaceElevated = Color(0xFF1C1F26);
  static const Color border = Color(0x1AFFFFFF);
  static const Color borderStrong = Color(0x2EFFFFFF);
  static const Color accentBlue = Color(0xFF3B82F6);
  static const Color accentViolet = Color(0xFF8B5CF6);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentGreen = Color(0xFF10B981);
  static const Color accentRed = Color(0xFFEF4444);
  static const Color textPrimary = Color(0xFFF4F4F5);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF71717A);
  static const Color userBubble = Color(0xFF132548);
}

ThemeData buildRigPilotTheme() {
  const colorScheme = ColorScheme.dark(
    primary: RigPilotColors.accentBlue,
    secondary: RigPilotColors.accentViolet,
    surface: RigPilotColors.surface,
    onSurface: RigPilotColors.textPrimary,
    error: RigPilotColors.accentRed,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: RigPilotColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: RigPilotColors.background,
      foregroundColor: RigPilotColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: RigPilotColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: RigPilotColors.surfaceElevated,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: RigPilotColors.surfaceElevated,
      contentTextStyle: TextStyle(color: RigPilotColors.textPrimary),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

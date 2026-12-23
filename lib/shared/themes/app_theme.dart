import 'package:flutter/material.dart';

/// Semantic financial palette exposed via `Theme.of(context).extension`.
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.expense,
    required this.warning,
    required this.transfer,
    required this.heroStart,
    required this.heroEnd,
    required this.chartPalette,
  });

  final Color income;
  final Color expense;
  final Color warning;
  final Color transfer;
  final Color heroStart;
  final Color heroEnd;
  final List<Color> chartPalette;

  static const FinanceColors light = FinanceColors(
    income: Color(0xFF059669),
    expense: Color(0xFFE11D48),
    warning: Color(0xFFD97706),
    transfer: Color(0xFF2563EB),
    heroStart: Color(0xFF0F766E),
    heroEnd: Color(0xFF115E59),
    chartPalette: [
      Color(0xFF0D9488),
      Color(0xFF2563EB),
      Color(0xFFD97706),
      Color(0xFF7C3AED),
      Color(0xFFE11D48),
      Color(0xFF0891B2),
      Color(0xFF4F46E5),
      Color(0xFF65A30D),
    ],
  );

  static const FinanceColors dark = FinanceColors(
    income: Color(0xFF34D399),
    expense: Color(0xFFFB7185),
    warning: Color(0xFFFBBF24),
    transfer: Color(0xFF60A5FA),
    heroStart: Color(0xFF134E4A),
    heroEnd: Color(0xFF0D2624),
    chartPalette: [
      Color(0xFF2DD4BF),
      Color(0xFF60A5FA),
      Color(0xFFFBBF24),
      Color(0xFFA78BFA),
      Color(0xFFFB7185),
      Color(0xFF22D3EE),
      Color(0xFF818CF8),
      Color(0xFFA3E635),
    ],
  );

  @override
  FinanceColors copyWith({
    Color? income,
    Color? expense,
    Color? warning,
    Color? transfer,
    Color? heroStart,
    Color? heroEnd,
    List<Color>? chartPalette,
  }) {
    return FinanceColors(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      warning: warning ?? this.warning,
      transfer: transfer ?? this.transfer,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      chartPalette: chartPalette ?? this.chartPalette,
    );
  }

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    final paletteLength = chartPalette.length;
    final lerpedPalette = List<Color>.generate(paletteLength, (index) {
      final target = index < other.chartPalette.length
          ? other.chartPalette[index]
          : other.chartPalette.last;
      return Color.lerp(chartPalette[index], target, t) ?? chartPalette[index];
    });
    return FinanceColors(
      income: Color.lerp(income, other.income, t) ?? income,
      expense: Color.lerp(expense, other.expense, t) ?? expense,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      transfer: Color.lerp(transfer, other.transfer, t) ?? transfer,
      heroStart: Color.lerp(heroStart, other.heroStart, t) ?? heroStart,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t) ?? heroEnd,
      chartPalette: lerpedPalette,
    );
  }
}

class AppTheme {
  static const Color seedColor = Color(0xFF16877A);

  /// Enables tabular (fixed-width) numerals so currency values align cleanly.
  static const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

  static FinanceColors financeColors(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<FinanceColors>() ??
        (theme.brightness == Brightness.dark
            ? FinanceColors.dark
            : FinanceColors.light);
  }

  static ThemeData get lightTheme {
    final colors = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
    );
    const scaffoldBg = Color(0xFFF4F7F6);
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      extensions: const [FinanceColors.light],
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: colors.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.35)),
        ),
      ),
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 0.7,
        color: colors.outlineVariant.withValues(alpha: 0.38),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.45)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.65)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.primaryContainer,
        elevation: 0,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surfaceContainerLowest,
        indicatorColor: colors.primaryContainer,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }

  static ThemeData get darkTheme {
    final colors = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
    );
    const scaffoldBg = Color(0xFF0B100F);
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      extensions: const [FinanceColors.dark],
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: colors.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.25)),
        ),
      ),
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 0.7,
        color: colors.outlineVariant.withValues(alpha: 0.38),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.35)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.primaryContainer,
        elevation: 0,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surfaceContainerLow,
        indicatorColor: colors.primaryContainer,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }
}

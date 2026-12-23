// Puts the nexdesk look (theme.dart) on upstream's Material theme, so every
// window and dialog that is still built from upstream widgets matches the
// rest of the app. common.dart keeps its ThemeData literals untouched because
// the Flutter 3.44 patch script looks for them; this runs on top of them.

import 'package:flutter/material.dart';

import 'theme.dart';

/// Stand-ins for upstream's blue, readable both as a fill under white text
/// and as an icon colour on the page.
const Color kNxAccentLight = Color(0xFF18181B);
const Color kNxAccentDark = Color(0xFF71717A);

const double _kRadius = 8;

extension NxThemeData on ThemeData {
  ThemeData nxLook(NxColors c) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(_kRadius));
    TextStyle text(double size,
            {FontWeight weight = FontWeight.w400, Color? color}) =>
        TextStyle(
            fontFamily: kNxFont,
            fontFamilyFallback: kNxFontFallback,
            fontSize: size,
            fontWeight: weight,
            color: color);
    final label = text(13.5, weight: FontWeight.w500);
    OutlineInputBorder input(Color color, [double width = 1]) =>
        OutlineInputBorder(
            borderRadius: BorderRadius.circular(_kRadius),
            borderSide: BorderSide(color: color, width: width));
    MaterialStateProperty<Color?> onOff(Color? on, Color? off) =>
        MaterialStateProperty.resolveWith((s) {
          final color = s.contains(MaterialState.selected) ? on : off;
          return s.contains(MaterialState.disabled)
              ? color?.withOpacity(color.opacity * 0.4)
              : color;
        });
    final popup = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: c.border));

    return copyWith(
      primaryColor: c.primary,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.card,
      cardColor: c.card,
      dividerColor: c.border,
      hintColor: c.muted,
      hoverColor: c.soft,
      focusColor: c.soft,
      disabledColor: c.off,
      iconTheme: iconTheme.copyWith(color: c.fg),
      colorScheme: colorScheme.copyWith(
        primary: c.primary,
        onPrimary: c.primaryFg,
        secondary: c.primary,
        onSecondary: c.primaryFg,
        surface: c.card,
        onSurface: c.fg,
        surfaceContainerHighest: c.soft,
        outline: c.border,
        error: c.danger,
        // ignore: deprecated_member_use
        background: c.side,
      ),
      textTheme: textTheme.apply(
          fontFamily: kNxFont,
          fontFamilyFallback: kNxFontFallback,
          bodyColor: c.fg,
          displayColor: c.fg),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      dialogTheme: dialogTheme.copyWith(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        titleTextStyle: text(18, weight: FontWeight.w600, color: c.fg),
        contentTextStyle: text(14, color: c.fg),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: c.border)),
      ),
      tabBarTheme: tabBarTheme.copyWith(
          labelColor: c.fg,
          unselectedLabelColor: c.muted,
          indicatorColor: c.fg,
          labelStyle: label,
          unselectedLabelStyle: label),
      cardTheme: cardTheme.copyWith(
        color: c.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: c.border)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          elevation: const MaterialStatePropertyAll(0),
          shape: MaterialStatePropertyAll(shape),
          textStyle: MaterialStatePropertyAll(label),
          minimumSize: const MaterialStatePropertyAll(Size(0, 36)),
          padding: const MaterialStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14)),
          foregroundColor: MaterialStateProperty.resolveWith((s) =>
              s.contains(MaterialState.disabled)
                  ? c.primaryFg.withOpacity(0.7)
                  : c.primaryFg),
          backgroundColor: MaterialStateProperty.resolveWith(
              (s) => c.primary.withOpacity(s.contains(MaterialState.disabled)
                  ? 0.4
                  : s.contains(MaterialState.hovered)
                      ? 0.88
                      : 1)),
          overlayColor: const MaterialStatePropertyAll(Colors.transparent),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          elevation: const MaterialStatePropertyAll(0),
          shape: MaterialStatePropertyAll(shape),
          side: MaterialStatePropertyAll(BorderSide(color: c.border)),
          textStyle: MaterialStatePropertyAll(label),
          minimumSize: const MaterialStatePropertyAll(Size(0, 36)),
          padding: const MaterialStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14)),
          foregroundColor: MaterialStateProperty.resolveWith(
              (s) => s.contains(MaterialState.disabled) ? c.off : c.fg),
          backgroundColor: MaterialStateProperty.resolveWith(
              (s) => s.contains(MaterialState.hovered) ? c.soft : c.bg),
          overlayColor: const MaterialStatePropertyAll(Colors.transparent),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          shape: MaterialStatePropertyAll(shape),
          textStyle: MaterialStatePropertyAll(label),
          foregroundColor: MaterialStateProperty.resolveWith(
              (s) => s.contains(MaterialState.disabled) ? c.off : c.fg),
          overlayColor: MaterialStatePropertyAll(c.soft),
        ).merge(textButtonTheme.style),
      ),
      inputDecorationTheme: inputDecorationTheme.copyWith(
        filled: true,
        fillColor: c.bg,
        hoverColor: Colors.transparent,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        hintStyle: text(14, color: c.muted),
        labelStyle: text(14, color: c.muted),
        floatingLabelStyle: text(14, color: c.fg),
        helperStyle: text(12.5, color: c.muted),
        errorStyle: text(12.5, color: c.danger),
        border: input(c.border),
        enabledBorder: input(c.border),
        disabledBorder: input(c.border),
        focusedBorder: input(c.muted, 1.5),
        errorBorder: input(c.danger),
        focusedErrorBorder: input(c.danger, 1.5),
      ),
      textSelectionTheme: TextSelectionThemeData(
          cursorColor: c.fg,
          selectionColor:
              c.dark ? const Color(0xFF3F3F46) : const Color(0xFFD4D4D8),
          selectionHandleColor: c.fg),
      checkboxTheme: CheckboxThemeData(
        splashRadius: 0,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: MaterialStateBorderSide.resolveWith((s) => s
                .contains(MaterialState.selected)
            ? BorderSide.none
            : BorderSide(
                width: 1.2,
                color: s.contains(MaterialState.disabled) ? c.border : c.off)),
        fillColor: onOff(c.primary, Colors.transparent),
        checkColor: MaterialStatePropertyAll(c.primaryFg),
      ),
      radioTheme: radioTheme.copyWith(fillColor: onOff(c.primary, c.off)),
      switchTheme: switchTheme.copyWith(
        thumbColor: onOff(c.primaryFg, Colors.white),
        trackColor: onOff(c.primary, c.off),
        trackOutlineColor: const MaterialStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: sliderTheme.copyWith(
        trackHeight: 4,
        activeTrackColor: c.primary,
        inactiveTrackColor: c.border,
        thumbColor: c.primary,
        overlayColor: Colors.transparent,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
        valueIndicatorColor: c.primary,
        valueIndicatorTextStyle: text(12, color: c.primaryFg),
        thumbShape: const RoundSliderThumbShape(
            enabledThumbRadius: 7, elevation: 0, pressedElevation: 0),
      ),
      progressIndicatorTheme: progressIndicatorTheme.copyWith(
          color: c.primary, linearTrackColor: c.soft),
      tooltipTheme: tooltipTheme.copyWith(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: text(12, color: c.primaryFg),
        decoration: BoxDecoration(
            color: c.primary, borderRadius: BorderRadius.circular(6)),
      ),
      popupMenuTheme: popupMenuTheme.copyWith(
          color: c.card,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          shape: popup,
          textStyle: text(13.5, color: c.fg)),
      menuBarTheme: MenuBarThemeData(
          style: MenuStyle(backgroundColor: MaterialStatePropertyAll(c.card))),
      dropdownMenuTheme: DropdownMenuThemeData(textStyle: text(13.5)),
      listTileTheme: listTileTheme.copyWith(
          iconColor: c.muted,
          textColor: c.fg,
          shape: shape,
          horizontalTitleGap: 6),
      scrollbarTheme: scrollbarTheme.copyWith(
        radius: const Radius.circular(999),
        thumbColor: MaterialStateProperty.resolveWith((s) =>
            s.contains(MaterialState.dragged) ||
                    s.contains(MaterialState.hovered)
                ? c.muted
                : (c.dark ? const Color(0xFF3F3F46) : const Color(0xFFD4D4D8))),
      ),
    );
  }
}

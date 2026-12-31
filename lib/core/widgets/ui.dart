import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/dummy_data.dart' show livePhotos;
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/media.dart';

/// Press feedback: scale(.97), per README motion.
class Tap extends StatefulWidget {
  Tap({super.key, required this.child, this.onTap, this.scale = .97});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  void _set(bool v) {
    if (widget.onTap != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: 100),
        child: MouseRegion(
          cursor: widget.onTap != null
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          child: widget.child,
        ),
      ),
    );
  }
}

enum BtnVariant {
  primary,
  gold,
  light,
  secondary,
  secondaryDark,
  ghost,
  danger,
}

class DjButton extends StatefulWidget {
  DjButton(
    this.label, {
    super.key,
    this.onPressed,
    this.variant = BtnVariant.primary,
    this.icon,
    this.loading = false,
    this.height = 54,
    this.expand = true,
    this.leading,
  });
  final String label;
  final VoidCallback? onPressed;
  final BtnVariant variant;
  final IconData? icon;
  final Widget? leading;
  final bool loading, expand;
  final double height;

  @override
  State<DjButton> createState() => _DjButtonState();
}

/// iOS-style button: flat fill, continuous corners, dims + shrinks when pressed.
class _DjButtonState extends State<DjButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.variant;
    final enabled = widget.onPressed != null && !widget.loading;

    final (
      Color bg,
      Color fg,
      List<BoxShadow>? shadow,
      Color? border,
    ) = switch (v) {
      BtnVariant.primary => (
        DJ.accent,
        Colors.white,
        [
          BoxShadow(
            color: DJ.accent.withValues(alpha: .28),
            blurRadius: 16,
            offset: const Offset(0, 8),
            spreadRadius: -6,
          ),
        ],
        null,
      ),
      BtnVariant.gold => (
        DJ.gold,
        DJ.ink,
        [
          BoxShadow(
            color: DJ.gold.withValues(alpha: .35),
            blurRadius: 16,
            offset: const Offset(0, 8),
            spreadRadius: -6,
          ),
        ],
        null,
      ),
      BtnVariant.light => (Colors.white, DJ.brandNavy, null, null),
      BtnVariant.secondary => (DJ.accentSoft, DJ.accent, null, null),
      BtnVariant.secondaryDark => (
        Colors.white.withValues(alpha: .12),
        DJ.cream,
        null,
        Colors.white.withValues(alpha: .18),
      ),
      BtnVariant.ghost => (Colors.transparent, DJ.accent, null, null),
      BtnVariant.danger => (DJ.redSoft, DJ.red, null, null),
    };
    final small = widget.height < 46;
    final radius = BorderRadius.circular(small ? widget.height / 2 : 16);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onPressed!();
            }
          : null,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        child: AnimatedScale(
          scale: _down ? .97 : 1,
          duration: const Duration(milliseconds: 110),
          child: AnimatedOpacity(
            opacity: widget.onPressed == null ? .38 : (_down ? .78 : 1),
            duration: const Duration(milliseconds: 110),
            child: Container(
              height: widget.height,
              width: widget.expand ? double.infinity : null,
              padding: EdgeInsets.symmetric(horizontal: small ? 16 : 20),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: radius,
                border: border == null ? null : Border.all(color: border),
                boxShadow: enabled ? shadow : null,
              ),
              child: Row(
                mainAxisSize: widget.expand
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.loading)
                    Spinner(size: 20, color: fg)
                  else ...[
                    if (widget.leading != null) ...[
                      widget.leading!,
                      const SizedBox(width: 10),
                    ],
                    if (widget.icon != null) ...[
                      Icon(
                        widget.icon,
                        size: small ? 17 : 19,
                        color: fg,
                        weight: 600,
                        fill: 1,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: dj(
                          small ? 14.5 : 16.5,
                          weight: 650,
                          color: fg,
                          spacing: -.01,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round neumorphic icon button (raised; looks pressed-in while held).
class SoftIconButton extends StatefulWidget {
  const SoftIconButton(
    this.icon, {
    super.key,
    this.onTap,
    this.size = 46,
    this.color,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  @override
  State<SoftIconButton> createState() => _SoftIconButtonState();
}

class _SoftIconButtonState extends State<SoftIconButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: widget.size,
        height: widget.size,
        decoration: _down
            ? DJ.well(radius: widget.size / 2)
            : BoxDecoration(
                color: DJ.white,
                shape: BoxShape.circle,
                boxShadow: DJ.liftSm(),
              ),
        child: Icon(
          widget.icon,
          size: widget.size * .46,
          color: widget.color ?? DJ.navy,
          weight: 600,
        ),
      ),
    );
  }
}

class DjCard extends StatelessWidget {
  DjCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    Color? color,
    this.border,
    this.borderWidth = 1,
    this.margin,
    this.radius = DJ.rCard,
  }) : color = color ?? DJ.white;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color color;
  final Color? border;
  final double borderWidth, radius;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: border == Colors.transparent
            ? null
            : (border == null ? DJ.lift() : DJ.hairline(border, borderWidth)),
      ),
      child: child,
    );
    return onTap == null ? box : Tap(onTap: onTap, child: box);
  }
}

class DjChip extends StatelessWidget {
  DjChip(this.label, {super.key, this.active = false, this.onTap, this.icon});
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Duration(milliseconds: 150),
        height: 40,
        padding: EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? DJ.accent : DJ.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: DJ.accent.withValues(alpha: .3),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                    spreadRadius: -4,
                  ),
                ]
              : DJ.liftSm(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: active ? Colors.white : DJ.navy),
              SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: dj(
                  14,
                  weight: 600,
                  color: active ? Colors.white : DJ.navy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VerifiedPill extends StatelessWidget {
  VerifiedPill({super.key, this.label = 'Verified', this.dark = false});
  final String label;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      padding: EdgeInsets.fromLTRB(5, 0, 8, 0),
      decoration: BoxDecoration(
        color: dark ? DJ.gold.withValues(alpha: .18) : DJ.goldSoft,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Symbols.verified_rounded,
            size: 15,
            fill: 1,
            color: dark ? DJ.gold : Color(0xFFB07A12),
          ),
          SizedBox(width: 3),
          Text(
            label,
            style: dj(
              11.5,
              weight: 700,
              color: dark ? DJ.gold : DJ.goldInk,
              spacing: .02,
            ),
          ),
        ],
      ),
    );
  }
}

enum PillTone { teal, gold, red, navy, neutral }

class Pill extends StatelessWidget {
  Pill(this.label, {super.key, this.tone = PillTone.teal});
  final String label;
  final PillTone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PillTone.teal => (DJ.tealSoft, DJ.teal),
      PillTone.gold => (DJ.goldSoft, DJ.goldInk),
      PillTone.red => (DJ.redSoft, DJ.red),
      PillTone.navy => (DJ.navy, DJ.paper),
      PillTone.neutral => (DJ.sand, DJ.mute),
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: dj(11, weight: 750, color: fg, spacing: .03)),
    );
  }
}

/// Where a person's photo is cropped when it doesn't fit its frame: a little above the
/// middle, so the whole head shows (hair to chin), not the empty space above it.
/// Phone photos are tall; cropping from the top cut faces off at the eyes.
const faceCrop = Alignment(0, -.35);

/// Person avatar: photo from `assets/images/people/{id}.jpg`, else initials on tone.
class PersonAvatar extends StatelessWidget {
  PersonAvatar({
    super.key,
    required this.id,
    required this.initials,
    Color? tone,
    this.size = 48,
    this.ring = false,
    this.square = false,
    this.photoUrl,
  }) : tone = tone ?? DJ.teal;
  final String id, initials;
  final Color tone;
  final double size;
  final bool ring, square;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final radius = square ? size * .14 : size / 2;
    final fallback = Container(
      color: tone,
      alignment: Alignment.center,
      child: Text(
        initials,
        style: dj(size * .36, weight: 750, color: DJ.paper),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: ring
            ? [
                BoxShadow(color: DJ.paper, spreadRadius: 3),
                BoxShadow(color: DJ.gold, spreadRadius: 5),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: (photoUrl ?? livePhotos[id]) != null
            ? Image.network(
                (photoUrl ?? livePhotos[id])!,
                fit: BoxFit.cover,
                alignment: faceCrop,
                width: size,
                height: size,
                errorBuilder: (_, _, _) => fallback,
              )
            : SmartImage(
                Img.person(id),
                fallback: fallback,
                alignment: faceCrop,
              ),
      ),
    );
  }
}

class Stars extends StatelessWidget {
  Stars({super.key, required this.value, this.size = 16, this.onChanged});
  final num value;
  final double size;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: onChanged != null ? 3 : .5,
            ),
            child: Tap(
              onTap: onChanged == null ? null : () => onChanged!(i),
              scale: .85,
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: 180),
                transitionBuilder: (c, a) =>
                    ScaleTransition(scale: a, child: c),
                child: Icon(
                  Symbols.star_rounded,
                  key: ValueKey(i <= value.round()),
                  size: size,
                  fill: i <= value.round() ? 1 : 0,
                  weight: 600,
                  color: i <= value.round() ? DJ.gold : DJ.line,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SectionLabel extends StatelessWidget {
  SectionLabel(this.text, {super.key, this.trailing, this.top = 26});
  final String text;
  final Widget? trailing;
  final double top;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: dj(13, weight: 700, color: DJ.mute, spacing: .08),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class MoneyRow extends StatelessWidget {
  MoneyRow(
    this.label,
    this.value, {
    super.key,
    this.strong = false,
    this.muted = false,
  });
  final String label, value;
  final bool strong, muted;
  @override
  Widget build(BuildContext context) {
    final s = dj(
      strong ? 16 : 14.5,
      weight: strong ? 750 : 500,
      color: muted ? DJ.mute : DJ.navy,
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: s)),
          Text(
            value,
            style: s.copyWith(fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

class DashedDivider extends StatelessWidget {
  DashedDivider({
    super.key,
    this.margin = const EdgeInsets.symmetric(vertical: 6),
  });
  final EdgeInsets margin;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: LayoutBuilder(
        builder: (_, c) {
          final n = (c.maxWidth / 7).floor();
          return Row(
            children: List.generate(
              n,
              (i) => Expanded(
                child: Container(
                  height: 1,
                  color: i.isEven ? DJ.line : Colors.transparent,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class DjField extends StatelessWidget {
  DjField({
    super.key,
    this.label,
    this.helper,
    required this.child,
    this.bottom = 20,
  });
  final String? label, helper;
  final Widget child;
  final double bottom;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(label!, style: dj(14, weight: 700)),
            ),
          child,
          if (helper != null)
            Padding(
              padding: EdgeInsets.only(top: 7),
              child: Text(
                helper!,
                style: dj(12.5, color: DJ.mute, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

class DjInput extends StatelessWidget {
  DjInput({
    super.key,
    this.controller,
    this.focusNode,
    this.hint,
    this.onChanged,
    this.keyboardType,
    this.obscure = false,
    this.prefixIcon,
    this.suffix,
    this.maxLines = 1,
    this.minLines,
    this.mono = false,
    this.error,
    this.textInputAction,
    this.onSubmitted,
    this.autofillHints,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.radius = DJ.rInput,
  });
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint, error;
  final ValueChanged<String>? onChanged, onSubmitted;
  final TextInputType? keyboardType;
  final bool obscure, mono;
  final IconData? prefixIcon;
  final Widget? suffix;
  final int? maxLines, minLines;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final double radius;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1.5]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: c, width: w),
    );
    final style = mono ? djMono(15, color: DJ.navy) : dj(16, color: DJ.navy);
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: keyboardType,
      obscureText: obscure,
      maxLines: obscure ? 1 : maxLines,
      minLines: minLines,
      style: style,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: DJ.white,
        hintText: hint,
        hintStyle: dj(15, color: DJ.faint),
        errorText: error,
        errorStyle: dj(12.5, color: DJ.red, weight: 600),
        contentPadding: EdgeInsets.symmetric(
          horizontal: prefixIcon == null ? 14 : 0,
          vertical: 16,
        ),
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 21, color: DJ.mute),
        suffixIcon: suffix,
        enabledBorder: b(DJ.line),
        focusedBorder: b(DJ.navy, 2),
        errorBorder: b(DJ.red),
        focusedErrorBorder: b(DJ.red, 2),
      ),
    );
  }
}

class TopBar extends StatelessWidget {
  TopBar({
    super.key,
    this.title,
    this.sub,
    this.onBack,
    this.trailing,
    this.dark = false,
  });
  final String? title, sub;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final fg = dark ? DJ.paper : DJ.navy;
    return Padding(
      padding: EdgeInsets.fromLTRB(6, 4, 12, 8),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            if (onBack != null)
              IconBtn(Symbols.arrow_back_rounded, onTap: onBack, color: fg)
            else
              SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: dj(17, weight: 700, color: fg),
                    ),
                  if (sub != null)
                    Text(
                      sub!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: dj(
                        12.5,
                        color: dark ? DJ.paper.withValues(alpha: .7) : DJ.mute,
                      ),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  IconBtn(
    this.icon, {
    super.key,
    this.onTap,
    Color? color,
    this.bg,
    this.size = 44,
    this.iconSize = 22,
    this.fill = false,
    this.bordered = false,
  }) : color = color ?? DJ.navy;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;
  final Color? bg;
  final double size, iconSize;
  final bool fill, bordered;
  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      scale: .9,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          boxShadow: bordered ? DJ.hairline() : null,
        ),
        child: Icon(icon, color: color, size: iconSize, fill: fill ? 1 : 0),
      ),
    );
  }
}

class Spinner extends StatelessWidget {
  Spinner({super.key, this.size = 22, Color? color}) : color = color ?? DJ.navy;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CircularProgressIndicator(
      strokeWidth: 2.5,
      color: color,
      backgroundColor: color.withValues(alpha: .2),
      strokeCap: StrokeCap.round,
    ),
  );
}

/// 1.4s live pulse dot.
class PulseDot extends StatefulWidget {
  PulseDot({super.key, this.color = DJ.gold, this.size = 8});
  final Color color;
  final double size;
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 1400),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 2.4,
      height: widget.size * 2.4,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: widget.size * (1 + _c.value * 1.4),
              height: widget.size * (1 + _c.value * 1.4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: (1 - _c.value) * .5),
              ),
            ),
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Pop" scale .4→1 with overshoot, .6s.
class PopIn extends StatelessWidget {
  PopIn({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: .4, end: 1),
      duration: Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (_, v, c) => Transform.scale(
        scale: v,
        child: Opacity(opacity: ((v - .4) / .6).clamp(0, 1), child: c),
      ),
      child: child,
    );
  }
}

/// Fade + rise for list items arriving.
class Rise extends StatelessWidget {
  Rise({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 70),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: c),
      ),
      child: child,
    );
  }
}

class Shimmer extends StatefulWidget {
  Shimmer({super.key, this.height = 96, this.radius = 18});
  final double height, radius;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 1600),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Container(
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        gradient: LinearGradient(
          begin: Alignment(-1 + _c.value * 4 - 2, 0),
          end: Alignment(1 + _c.value * 4 - 2, 0),
          colors: [DJ.sand, DJ.isDark ? DJ.line : Color(0xFFF1ECE0), DJ.sand],
        ),
      ),
    ),
  );
}

/// Bottom sheet styled per spec (paper, 26px top radius, handle, navy scrim).
Future<T?> showDjSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scroll = false,
  bool dismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isDismissible: dismissible,
    enableDrag: dismissible,
    isScrollControlled: true,
    backgroundColor: DJ.paper,
    barrierColor: Color(0x730A2430),
    useSafeArea: true,
    constraints: BoxConstraints(maxWidth: 520),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(DJ.rSheet)),
    ),
    sheetAnimationStyle: AnimationStyle(
      duration: Duration(milliseconds: 320),
      curve: DJ.sheetCurve,
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: DJ.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

/// Sticky footer CTA area (padding 12/20, hairline top).
class FooterBar extends StatelessWidget {
  FooterBar({
    super.key,
    required this.child,
    Color? color,
    this.hairline = true,
  }) : color = color ?? DJ.paper;
  final Widget child;
  final Color color;
  final bool hairline;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        border: hairline ? Border(top: BorderSide(color: DJ.line)) : null,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      child: child,
    );
  }
}

class IconTile extends StatelessWidget {
  IconTile(
    this.icon, {
    super.key,
    Color? bg,
    Color? fg,
    this.size = 40,
    this.radius = 12,
    this.iconSize,
    this.fill = false,
  }) : bg = bg ?? DJ.tealSoft,
       fg = fg ?? DJ.teal;
  final IconData icon;
  final Color bg, fg;
  final double size, radius;
  final double? iconSize;
  final bool fill;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Icon(
      icon,
      color: fg,
      size: iconSize ?? size * .56,
      fill: fill ? 1 : 0,
    ),
  );
}

/// D-JOBS professional card (330×208) with animated holographic sheen.
class ProCard extends StatefulWidget {
  ProCard({
    super.key,
    required this.id,
    required this.name,
    required this.initials,
    required this.trade,
    required this.regId,
    required this.tone,
    this.photoUrl,
    this.onPhotoTap,
  });
  final String id, name, initials, trade, regId;
  final Color tone;

  /// The person's real photo (else a saved one for [id], else initials).
  final String? photoUrl;

  /// Tapping the photo, e.g. to see the whole picture.
  final VoidCallback? onPhotoTap;
  @override
  State<ProCard> createState() => _ProCardState();
}

class _ProCardState extends State<ProCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: 5),
  )..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const qr = [
      1,
      1,
      1,
      0,
      1,
      1,
      0,
      1,
      1,
      0,
      1,
      1,
      0,
      1,
      1,
      0,
      1,
      1,
      0,
      1,
      1,
      0,
      1,
      1,
      1,
    ];
    return AspectRatio(
      aspectRatio: 330 / 208,
      child: LayoutBuilder(
        builder: (context, c) {
          final s = c.maxWidth / 330;
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18 * s),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [DJ.brandNavy, Color(0xFF123E50), DJ.ink],
                stops: [0, .6, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0xB30A2430),
                  offset: Offset(0, 20),
                  blurRadius: 40,
                  spreadRadius: -18,
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(-2.5 + _c.value * 4, -1),
                          end: Alignment(-0.5 + _c.value * 4, 1),
                          colors: [
                            Colors.transparent,
                            DJ.gold.withValues(alpha: .22),
                            Colors.white.withValues(alpha: .14),
                            DJ.teal.withValues(alpha: .25),
                            Colors.transparent,
                          ],
                          stops: [.3, .45, .5, .56, .7],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -40 * s,
                  bottom: -50 * s,
                  child: DjMark(
                    size: 220 * s,
                    fg: Colors.white,
                    accent: Colors.white,
                    opacity: .08,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(18 * s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          DjMark(size: 24 * s, fg: DJ.cream),
                          SizedBox(width: 8 * s),
                          DjWordmark(size: 15 * s, fg: DJ.cream),
                          SizedBox(width: 8 * s),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                'VERIFIED PROFESSIONAL',
                                maxLines: 1,
                                style: dj(
                                  9 * s,
                                  weight: 700,
                                  color: DJ.gold,
                                  spacing: .18,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            width: 64 * s,
                            height: 78 * s,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8 * s),
                              border: Border.all(
                                color: DJ.cream.withValues(alpha: .25),
                                width: 2 * s,
                              ),
                            ),
                            child: Tap(
                              onTap: widget.onPhotoTap,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6 * s),
                                child: Builder(
                                  builder: (context) {
                                    final fallback = Container(
                                      color: widget.tone,
                                      alignment: Alignment.center,
                                      child: Text(
                                        widget.initials,
                                        style: dj(
                                          24 * s,
                                          weight: 800,
                                          color: DJ.cream,
                                        ),
                                      ),
                                    );
                                    final url =
                                        widget.photoUrl ?? livePhotos[widget.id];
                                    return url == null || url.isEmpty
                                        ? SmartImage(
                                            Img.person(widget.id),
                                            alignment: faceCrop,
                                            fallback: fallback,
                                          )
                                        : Image.network(
                                            url,
                                            fit: BoxFit.cover,
                                            alignment: faceCrop,
                                            width: double.infinity,
                                            height: double.infinity,
                                            errorBuilder: (_, _, _) => fallback,
                                          );
                                  },
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 14 * s),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: dj(
                                    17 * s,
                                    weight: 800,
                                    color: DJ.cream,
                                    spacing: -.01,
                                  ),
                                ),
                                SizedBox(height: 2 * s),
                                Text(
                                  '${widget.trade} · Greater Accra',
                                  style: dj(
                                    12 * s,
                                    color: DJ.cream.withValues(alpha: .75),
                                  ),
                                ),
                                SizedBox(height: 8 * s),
                                Text(
                                  widget.regId,
                                  style: djMono(
                                    11 * s,
                                    color: DJ.gold,
                                    spacing: .06,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 54 * s,
                            height: 54 * s,
                            padding: EdgeInsets.all(5 * s),
                            decoration: BoxDecoration(
                              color: DJ.cream,
                              borderRadius: BorderRadius.circular(6 * s),
                            ),
                            child: GridView.count(
                              crossAxisCount: 5,
                              mainAxisSpacing: 1.5 * s,
                              crossAxisSpacing: 1.5 * s,
                              physics: NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              children: [
                                for (final b in qr)
                                  Container(
                                    decoration: BoxDecoration(
                                      color: b == 1
                                          ? DJ.ink
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(1),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// IndexedStack (only the active tab is shown, state kept) that fades and
/// glides the newly selected tab in.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });
  final int index;
  final List<Widget> children;
  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1,
  );
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: DJ.sheetCurve,
  );
  double _dir = 1;

  @override
  void didUpdateWidget(FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _dir = widget.index > old.index ? 1 : -1;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: .1 + .9 * _a.value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(
            (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
                ? 0
                : 36 * _dir * (1 - _a.value),
            0,
          ),
          child: child,
        ),
      ),
      child: IndexedStack(index: widget.index, children: widget.children),
    );
  }
}

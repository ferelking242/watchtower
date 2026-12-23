import 'package:flutter/material.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// Slim floating action rail used by the manga reader on Android TV.
///
/// It sits in the left gutter instead of the phone bottom bar. The card only
/// covers the controls: the page keeps the rest of the width, and the page
/// number is shown by the regular Android page indicator once the chrome
/// auto-hides.
class ReaderTvActionRail extends StatelessWidget {
  /// Width reserved for the rail card.
  static double widthFor(double scale) => 74 * scale;

  static double buttonSizeFor(double scale) => 46 * scale;

  final bool visible;
  final double scale;

  /// Focus target used when the reader shows its UI. Settings is first so one
  /// D-pad press reaches the panel.
  final FocusNode? settingsFocusNode;

  final String pageLabel;
  final int totalPages;
  final String modeLabel;
  final bool hasPreviousChapter;
  final bool hasNextChapter;

  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;
  final VoidCallback onModePressed;
  final VoidCallback onSettingsPressed;
  final VoidCallback onHide;
  final VoidCallback? onInteraction;

  const ReaderTvActionRail({
    super.key,
    required this.visible,
    required this.scale,
    this.settingsFocusNode,
    required this.pageLabel,
    required this.totalPages,
    required this.modeLabel,
    required this.hasPreviousChapter,
    required this.hasNextChapter,
    required this.onPreviousChapter,
    required this.onNextChapter,
    required this.onModePressed,
    required this.onSettingsPressed,
    required this.onHide,
    this.onInteraction,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final size = buttonSizeFor(scale);
    final gap = 4 * scale;

    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 160),
      child: ExcludeFocus(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: widthFor(scale),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(18 * scale),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.10),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                right: false,
                child: NotificationListener<ScrollNotification>(
                  // Keep the rail's focus scrolling from reaching the reader:
                  // the outer listener would treat it as a page scroll and
                  // hide the chrome while the user is still choosing a button.
                  onNotification: (_) => true,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: 7 * scale,
                      vertical: 9 * scale,
                    ),
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _RailHeader(
                        pageLabel: pageLabel,
                        totalPages: totalPages,
                        modeLabel: modeLabel,
                        scale: scale,
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Icons.settings_rounded,
                        label: l10n.settings,
                        size: size,
                        scale: scale,
                        focusNode: settingsFocusNode,
                        onPressed: onSettingsPressed,
                        onInteraction: onInteraction,
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Icons.auto_stories_rounded,
                        label: modeLabel,
                        size: size,
                        scale: scale,
                        onPressed: onModePressed,
                        onInteraction: onInteraction,
                      ),
                      SizedBox(height: gap),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Icons.skip_previous_rounded,
                        label: l10n.media_previous_chapter,
                        size: size,
                        scale: scale,
                        onPressed: hasPreviousChapter
                            ? onPreviousChapter
                            : null,
                        onInteraction: onInteraction,
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Icons.skip_next_rounded,
                        label: l10n.next_chapter,
                        size: size,
                        scale: scale,
                        onPressed: hasNextChapter ? onNextChapter : null,
                        onInteraction: onInteraction,
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Icons.keyboard_arrow_down_rounded,
                        label: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        size: size,
                        scale: scale,
                        onPressed: onHide,
                        onInteraction: onInteraction,
                      ),
                    ],
                  ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailHeader extends StatelessWidget {
  const _RailHeader({
    required this.pageLabel,
    required this.totalPages,
    required this.modeLabel,
    required this.scale,
  });

  final String pageLabel;
  final int totalPages;
  final String modeLabel;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pageLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  height: 1.0,
                ),
              ),
              Text(
                '/ $totalPages',
                style: textTheme.labelSmall?.copyWith(
                  color: Colors.white54,
                  fontSize: 9,
                ),
              ),
              Text(
                modeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: Colors.white70,
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TvRailButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final double size;
  final double scale;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;
  final VoidCallback? onInteraction;

  const _TvRailButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.scale,
    this.focusNode,
    this.onPressed,
    this.onInteraction,
  });

  @override
  State<_TvRailButton> createState() => _TvRailButtonState();
}

class _TvRailButtonState extends State<_TvRailButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;
    final background = _focused
        ? colors.primary
        : Colors.white.withValues(alpha: 0.07);
    final foreground = _focused
        ? colors.onPrimary
        : enabled
        ? Colors.white
        : Colors.white38;

    return FocusableActionDetector(
      focusNode: widget.focusNode,
      onFocusChange: (value) {
        if (value) {
          widget.onInteraction?.call();
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: const Duration(milliseconds: 140),
          );
        }
      },
      onShowFocusHighlight: (value) {
        if (mounted && value != _focused) setState(() => _focused = value);
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onInteraction?.call();
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.label,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(12 * widget.scale),
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(12 * widget.scale),
            onTap: widget.onPressed,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    size: widget.size * 0.44,
                    color: foreground,
                  ),
                  SizedBox(height: 2 * widget.scale),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 3 * widget.scale,
                    ),
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

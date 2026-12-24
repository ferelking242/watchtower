import 'package:flutter/material.dart';

/// Height of the header row. Seanime's `TopNavbar` is `h-[5rem]` (80 px); the
/// rail's logo block is 14 + 40 + 10, so 64 keeps both on the same line and
/// gives a 540 dp television four more rows of content.
const double kSeanimeTopBarHeight = 64;

/// One link of the [SeanimeTopBar].
class SeanimeTopBarItem {
  const SeanimeTopBarItem({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool active;
}

/// Seanime's top navbar, rebuilt for Flutter.
///
/// Reference: `app/(main)/_features/layout/top-navbar.tsx`:
///
/// ```tsx
/// <div className="w-full h-[5rem] relative overflow-hidden flex items-center">
///   <div className="relative z-10 px-4 w-full flex flex-row md:items-center ...">
///     <div className="flex items-center w-full gap-3 z-[90]">
///       <AppSidebarTrigger /> <TopMenu /> … <div className="flex flex-1" />
///       <PluginSidebarTray /> <ChapterDownloadsButton />
///     </div>
///   </div>
///   <LayoutHeaderBackground />
/// </div>
/// ```
///
/// Three details matter and are easy to get wrong:
///
/// * the bar has no surface of its own — it is a sibling row above the page,
///   not an app bar raised over it, so the page background runs underneath;
/// * every control sits on that single row (`flex items-center gap-3`), with a
///   `flex-1` spacer pushing the actions to the far right;
/// * the only paint is [SeanimeHeaderFog], the "fog" behind the row.
class SeanimeTopBar extends StatelessWidget {
  const SeanimeTopBar({
    super.key,
    required this.leading,
    this.items = const [],
    this.actions = const [],
    this.height = kSeanimeTopBarHeight,
  });

  final Widget leading;
  final List<SeanimeTopBarItem> items;
  final List<Widget> actions;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ClipRect(
        child: Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(child: SeanimeHeaderFog()),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  leading,
                  for (final item in items)
                    _TopBarLink(item: item, height: height),
                  const Spacer(),
                  ...actions,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBarLink extends StatelessWidget {
  const _TopBarLink({required this.item, required this.height});

  final SeanimeTopBarItem item;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = item.active;
    return TextButton(
      onPressed: item.onTap,
      style: TextButton.styleFrom(
        foregroundColor: active
            ? theme.colorScheme.onSurface
            : theme.colorScheme.onSurface.withValues(alpha: .62),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: Size(0, height - 24),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: active ? FontWeight.w600 : FontWeight.w500,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
      ),
      child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

/// The fog behind [SeanimeTopBar], from `layout-header-background.tsx`:
///
/// ```tsx
/// <div className="bg-[#000] opacity-50 bg-contain bg-center bg-repeat
///                 z-[-2] w-full h-[20rem] absolute bottom-0" />
/// <div className="w-full absolute bottom-0 h-[8rem]
///                 bg-gradient-to-t from-[--background] to-transparent z-[-2]" />
/// ```
///
/// A black wash pinned to the bottom of the row, then the page background
/// fading back over it from below, which is what turns the band into a cloud
/// instead of a bar: dark at the top edge, invisible where it meets the page.
class SeanimeHeaderFog extends StatelessWidget {
  const SeanimeHeaderFog({super.key, this.tint});

  /// Colour of the fade. Defaults to the page background, as `--background`.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final background = tint ?? Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: .5)),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [background.withValues(alpha: 0), background],
                stops: const [0, 1],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

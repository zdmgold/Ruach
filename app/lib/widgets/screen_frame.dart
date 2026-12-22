import 'package:flutter/widgets.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/widgets/ad_slot.dart';
import 'package:ruach/widgets/nav_bar.dart';

/// The shape of a normal screen: the nav bar on top, a scrolling body, and an
/// optional banner slot pinned to the bottom. Race and result screens draw
/// their own layout and do not use it.
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({
    required this.navBar,
    required this.children,
    super.key,
    this.banner,
    this.bannerHeight = 0,
    this.footer,
  });

  final NavBar navBar;
  final List<Widget> children;

  /// The banner ad, or null for none. The slot collapses when it is null.
  final Widget? banner;
  final double bannerHeight;

  /// A widget pinned under the scrolling body (a main action that must stay in
  /// view), or null for none.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;
    final bool hasBanner = banner != null && bannerHeight > 0;
    return ColoredBox(
      color: theme.colors.bgPrimary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          navBar,
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: hasBanner ? 16 : (bottom == 0 ? 16 : bottom)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
          ?footer,
          // A pinned footer with no banner under it must also clear the system
          // navigation bar, or it sinks into it.
          if (footer != null && !hasBanner) SizedBox(height: bottom),
          AdSlot(height: bannerHeight, ad: banner),
          // Keep the banner clear of the system navigation bar.
          if (hasBanner) SizedBox(height: bottom),
        ],
      ),
    );
  }
}

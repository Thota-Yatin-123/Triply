import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// Floating bottom navigation for the signed-in shell.
///
/// Four tabs (Home, Groups, My Trips, Profile) surround the raised Scan action.
/// Indices: 0 = Home, 1 = Groups, 2 = My Trips, 3 = Profile.
///
/// Use it as `Scaffold.bottomNavigationBar`. It reserves its own height
/// (including the raised Scan button and the device's bottom safe area), so
/// page content ends above it and never needs extra bottom padding.
class TriplyBottomNav extends StatelessWidget {
  const TriplyBottomNav({
    required this.selectedIndex,
    required this.onSelected,
    required this.onScan,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onScan;

  static const double _barHeight = 68;
  static const double _barRadius = 20;
  static const double _scanSize = 58; // the coloured button
  static const double _scanRing = 5; // canvas-coloured cut-out around it
  static const double _scanOuter = _scanSize + _scanRing * 2;
  static const double _lift = 24; // how far the ring rises above the bar
  static const double _centerGap = _scanOuter + 8;

  @override
  Widget build(BuildContext context) {
    // Keep labels legible for large-text users without letting them
    // overflow the fixed-height bar.
    final textScaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.2);

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(
          TriplySpacing.md,
          0,
          TriplySpacing.md,
          TriplySpacing.sm,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: TriplySpacing.maxContentWidth,
            ),
            child: SizedBox(
              height: _lift + _barHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: _barHeight,
                    child: _buildBar(),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Center(child: _buildScan()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBar() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(_barRadius),
        border: Border.all(color: TriplyColors.divider),
        boxShadow: TriplyShadows.floating,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: TriplySpacing.xxs,
            vertical: 6,
          ),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _NavItem(
                        label: 'Home',
                        icon: Icons.home_outlined,
                        selectedIcon: Icons.home_rounded,
                        selected: selectedIndex == 0,
                        onTap: () => onSelected(0),
                      ),
                    ),
                    Expanded(
                      child: _NavItem(
                        label: 'Groups',
                        icon: Icons.groups_outlined,
                        selectedIcon: Icons.groups_rounded,
                        selected: selectedIndex == 1,
                        onTap: () => onSelected(1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _centerGap),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _NavItem(
                        label: 'My Trips',
                        icon: Icons.luggage_outlined,
                        selectedIcon: Icons.luggage_rounded,
                        selected: selectedIndex == 2,
                        onTap: () => onSelected(2),
                      ),
                    ),
                    Expanded(
                      child: _NavItem(
                        label: 'Profile',
                        icon: Icons.person_outline_rounded,
                        selectedIcon: Icons.person_rounded,
                        selected: selectedIndex == 3,
                        onTap: () => onSelected(3),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScan() {
    return Semantics(
      button: true,
      label: 'Scan or upload ticket',
      excludeSemantics: true,
      onTap: onScan,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: _scanOuter,
            height: _scanOuter,
            padding: const EdgeInsets.all(_scanRing),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: TriplyColors.canvas,
            ),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: TriplyColors.sky,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x4D34607F),
                    blurRadius: 14,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onScan,
                  child: const Center(
                    child: Icon(
                      Icons.qr_code_scanner_rounded,
                      size: 28,
                      color: TriplyColors.navy,
                    ),
                  ),
                ),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onScan,
            child: const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text(
                'Scan',
                style: TextStyle(
                  fontFamily: kTriplyFontFamily,
                  fontSize: 11.5,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: TriplyColors.navy,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? TriplyColors.navy : TriplyColors.inkFaint;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: TriplyMotion.of(context, TriplyMotion.quick),
              curve: TriplyMotion.curve,
              width: 52,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? TriplyColors.skyTint : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                selected ? selectedIcon : icon,
                size: 24,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            // Shrinks slightly instead of clipping on very narrow phones.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: kTriplyFontFamily,
                  fontSize: 11.5,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

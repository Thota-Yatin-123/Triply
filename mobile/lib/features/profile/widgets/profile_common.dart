import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';

/// White rounded card with Triply's soft shadow.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: TriplyRadii.cardRadius,
        boxShadow: TriplyShadows.card,
      ),
      child: Material(
        color: TriplyColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: TriplyRadii.cardRadius,
          side: const BorderSide(color: TriplyColors.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A card of rows separated by inset dividers.
class ProfileMenu extends StatelessWidget {
  const ProfileMenu({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ProfileCard(
      padding: const EdgeInsets.symmetric(vertical: TriplySpacing.xxs),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 68, endIndent: TriplySpacing.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Icon, title, optional real value. Dips slightly while pressed.
class ProfileMenuRow extends StatefulWidget {
  const ProfileMenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  State<ProfileMenuRow> createState() => _ProfileMenuRowState();
}

class _ProfileMenuRowState extends State<ProfileMenuRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final error = TriplyNoticePalette.error;
    final value = widget.value;

    return Semantics(
      button: widget.onTap != null,
      enabled: widget.onTap != null,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _pressed = v),
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1,
          duration: TriplyMotion.of(context, TriplyMotion.quick),
          curve: TriplyMotion.curve,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TriplySpacing.md,
              vertical: TriplySpacing.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: widget.danger
                        ? error.background
                        : TriplyColors.skyTint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    widget.icon,
                    size: TriplyIconSize.md,
                    color: widget.danger ? error.icon : TriplyColors.skyDeep,
                  ),
                ),
                const SizedBox(width: TriplySpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: widget.danger
                            ? TriplyType.label.copyWith(
                                color: TriplyColors.fieldError,
                              )
                            : TriplyType.label,
                      ),
                      if (value != null)
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TriplyType.caption,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: TriplySpacing.xs),
                widget.trailing ??
                    (widget.onTap == null
                        ? const SizedBox.shrink()
                        : const Icon(Icons.chevron_right_rounded)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with a title and close button. [form] sheets cannot be
/// dragged away, so their [PopScope] can protect a save in progress.
Future<T?> showProfileSheet<T>(
  BuildContext context, {
  required Widget child,
  bool form = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: !form,
    backgroundColor: TriplyColors.surface,
    constraints: const BoxConstraints(maxWidth: 480),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(TriplyRadii.card),
      ),
    ),
    builder: (_) => child,
  );
}

class ProfileSheetBody extends StatelessWidget {
  const ProfileSheetBody({
    super.key,
    required this.title,
    required this.children,
    this.canClose = true,
  });

  final String title;
  final List<Widget> children;
  final bool canClose;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: canClose,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              TriplySpacing.lg,
              TriplySpacing.md,
              TriplySpacing.lg,
              TriplySpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title, style: TriplyType.title),
                      ),
                    ),
                    IconButton(
                      onPressed: canClose
                          ? () => Navigator.of(context).pop()
                          : null,
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: TriplySpacing.sm),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft fade and slide between Profile pages.
Route<T> profileRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: TriplyMotion.standard,
    reverseTransitionDuration: TriplyMotion.quick,
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (context, animation, _, child) {
      if (TriplyMotion.reduced(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: TriplyMotion.curve,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// One gentle entrance for the main Profile cards.
class ProfileReveal extends StatelessWidget {
  const ProfileReveal({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: TriplyMotion.of(
        context,
        Duration(milliseconds: 260 + index * 60),
      ),
      curve: TriplyMotion.curve,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 10),
          child: child,
        ),
      ),
    );
  }
}

class ProfileSpinner extends StatelessWidget {
  const ProfileSpinner({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(
        strokeWidth: 2.4,
        color: TriplyColors.skyDeep,
      ),
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';

enum ProfileMessageKind { success, error, info }

class ProfileMessage {
  ProfileMessage.success(this.text) : kind = ProfileMessageKind.success;
  ProfileMessage.error(this.text) : kind = ProfileMessageKind.error;
  ProfileMessage.info(this.text) : kind = ProfileMessageKind.info;

  final ProfileMessageKind kind;
  final String text;
}

/// White rounded card with Triply's soft shadow. Uses a [Material] so
/// InkWell splashes inside it are visible.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: TriplyRadii.cardRadius,
        boxShadow: TriplyShadows.card,
      ),
      child: Material(
        color: color ?? TriplyColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: TriplyRadii.cardRadius,
          side: BorderSide(color: borderColor ?? TriplyColors.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class ProfileIconBadge extends StatelessWidget {
  const ProfileIconBadge({
    super.key,
    required this.icon,
    this.size = 36,
    this.background = TriplyColors.skyTint,
    this.foreground = TriplyColors.skyDeep,
  });

  final IconData icon;
  final double size;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.33),
      ),
      child: Icon(icon, size: TriplyIconSize.sm + 2, color: foreground),
    );
  }
}

class ProfileSectionTitle extends StatelessWidget {
  const ProfileSectionTitle({
    super.key,
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          ExcludeSemantics(child: ProfileIconBadge(icon: icon)),
          const SizedBox(width: TriplySpacing.sm),
          Flexible(
            child: Text(
              title,
              style: TriplyType.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// A single settings-style row. Tappable when [onTap] is set; tap targets are
/// at least 56dp tall.
class ProfileRow extends StatelessWidget {
  const ProfileRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.subtitleMaxLines = 2,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: TriplySizes.minTapTarget + 8,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            ExcludeSemantics(child: ProfileIconBadge(icon: icon, size: 40)),
            const SizedBox(width: TriplySpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: TriplyType.label),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: subtitleMaxLines,
                      overflow: TextOverflow.ellipsis,
                      style: TriplyType.caption,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: TriplySpacing.xs),
              trailing!,
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return MergeSemantics(child: content);

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: TriplyRadii.controlRadius,
        child: content,
      ),
    );
  }
}

/// Coloured message box using the shared notice palette.
class ProfileNoticeBox extends StatelessWidget {
  const ProfileNoticeBox({super.key, required this.message, this.onClose});

  final ProfileMessage message;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final palette = switch (message.kind) {
      ProfileMessageKind.success => TriplyNoticePalette.success,
      ProfileMessageKind.error => TriplyNoticePalette.error,
      ProfileMessageKind.info => TriplyNoticePalette.info,
    };
    final icon = switch (message.kind) {
      ProfileMessageKind.success => Icons.check_circle_rounded,
      ProfileMessageKind.error => Icons.error_rounded,
      ProfileMessageKind.info => Icons.info_rounded,
    };
    final showClose = onClose != null;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          12,
          showClose ? 2 : 10,
          showClose ? 2 : 12,
          showClose ? 2 : 10,
        ),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: TriplyRadii.controlRadius,
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: palette.iconBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 16, color: palette.icon),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message.text,
                style: TriplyType.bodySm.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (showClose)
              IconButton(
                onPressed: onClose,
                tooltip: 'Dismiss',
                icon: Icon(Icons.close_rounded, size: 18, color: palette.text),
              ),
          ],
        ),
      ),
    );
  }
}

/// Animated slot for inline success / error feedback. Success messages
/// dismiss themselves after a few seconds; errors stay until dismissed.
class ProfileNoticeSlot extends StatefulWidget {
  const ProfileNoticeSlot({super.key, required this.message, this.onDismissed});

  final ProfileMessage? message;
  final VoidCallback? onDismissed;

  @override
  State<ProfileNoticeSlot> createState() => _ProfileNoticeSlotState();
}

class _ProfileNoticeSlotState extends State<ProfileNoticeSlot> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(ProfileNoticeSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.message, widget.message)) _arm();
  }

  void _arm() {
    _timer?.cancel();
    final message = widget.message;
    if (message != null && message.kind == ProfileMessageKind.success) {
      _timer = Timer(const Duration(seconds: 5), () {
        if (mounted) widget.onDismissed?.call();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final duration = TriplyMotion.of(context, TriplyMotion.quick);

    return AnimatedSize(
      duration: duration,
      curve: TriplyMotion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        child: message == null
            ? const SizedBox(
                key: ValueKey<String>('empty'),
                width: double.infinity,
              )
            : Padding(
                key: ObjectKey(message),
                padding: const EdgeInsets.only(top: TriplySpacing.sm),
                child: ProfileNoticeBox(
                  message: message,
                  onClose: message.kind == ProfileMessageKind.success
                      ? null
                      : widget.onDismissed,
                ),
              ),
      ),
    );
  }
}

/// Gentle fade + rise used to stagger sections in. Collapses to nothing when
/// the OS asks for reduced motion.
class ProfileReveal extends StatelessWidget {
  const ProfileReveal({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = TriplyMotion.of(
      context,
      Duration(milliseconds: 280 + index * 70),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      curve: TriplyMotion.curve,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 14),
          child: child,
        ),
      ),
    );
  }
}

class ProfileSpinner extends StatelessWidget {
  const ProfileSpinner({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2.4, color: color),
    );
  }
}

/// Pulsing placeholder block for loading states.
class ProfileSkeleton extends StatefulWidget {
  const ProfileSkeleton({super.key, required this.height, this.radius = 16});

  final double height;
  final double radius;

  @override
  State<ProfileSkeleton> createState() => _ProfileSkeletonState();
}

class _ProfileSkeletonState extends State<ProfileSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TriplyMotion.reduced(context)) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Opacity(
          opacity: 0.45 + 0.4 * Curves.easeInOut.transform(_controller.value),
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: TriplyColors.skyTint,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
          ),
        ),
      ),
    );
  }
}

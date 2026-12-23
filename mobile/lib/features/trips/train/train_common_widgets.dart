import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';

/// The card every train section sits in: a small title row, an optional
/// trailing action (usually refresh) and the content.
class TrainSectionCard extends StatelessWidget {
  const TrainSectionCard({
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: TriplyIconSize.sm,
                    color: TriplyColors.skyDeep,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: TriplyType.label.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Fades between states (loading, error, content) and animates the height
/// change, so a section never jumps. Changing [stateKey] triggers the
/// transition; content updates under the same key swap in place.
class TrainContentSwitcher extends StatelessWidget {
  const TrainContentSwitcher({
    required this.stateKey,
    required this.child,
    super.key,
  });

  final String stateKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: TriplyMotion.of(context),
      curve: TriplyMotion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: TriplyMotion.of(context, TriplyMotion.quick),
        switchInCurve: TriplyMotion.curve,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          fit: StackFit.passthrough,
          children: [...previous, ?current],
        ),
        child: KeyedSubtree(
          key: ValueKey<String>(stateKey),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

/// Plain-language error or empty state with an optional retry button.
class TrainStateMessage extends StatelessWidget {
  const TrainStateMessage({
    required this.icon,
    required this.title,
    this.message,
    this.error = false,
    this.onRetry,
    this.retryLabel = 'Try again',
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;

  /// Red-tinted when true, calm and neutral otherwise.
  final bool error;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    const palette = TriplyNoticePalette.error;
    final background = error ? palette.background : TriplyColors.canvas;
    final border = error ? palette.border : TriplyColors.divider;
    final iconBackground = error
        ? palette.iconBackground
        : TriplyColors.skyTint;
    final iconColor = error ? palette.icon : TriplyColors.skyDeep;
    final titleColor = error ? palette.text : TriplyColors.ink;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBackground,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 19, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TriplyType.bodySm.copyWith(
                          color: titleColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (message != null && message!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          message!,
                          style: TriplyType.caption.copyWith(
                            color: error ? palette.text : TriplyColors.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(retryLabel),
            ),
          ],
        ],
      ),
    );
  }
}

/// A short inline notice, used when a refresh fails but older information
/// is still on screen.
class TrainInlineNotice extends StatelessWidget {
  const TrainInlineNotice({required this.message, this.onRetry, super.key});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    const palette = TriplyNoticePalette.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: palette.icon),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TriplyType.caption.copyWith(color: palette.text),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// Soft pulsing placeholder lines shown while a section loads. With "reduce
/// motion" on, it stays still.
class TrainSkeleton extends StatefulWidget {
  const TrainSkeleton({
    this.rows = const [0.5, 1.0, 0.75],
    this.rowHeight = 14,
    super.key,
  });

  /// Width of each line as a fraction of the available width.
  final List<double> rows;
  final double rowHeight;

  @override
  State<TrainSkeleton> createState() => _TrainSkeletonState();
}

class _TrainSkeletonState extends State<TrainSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final Animation<double> _opacity = Tween<double>(
    begin: 0.45,
    end: 1,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  bool? _reduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = TriplyMotion.reduced(context);
    if (reduced == _reduced) return;
    _reduced = reduced;
    if (reduced) {
      _controller
        ..stop()
        ..value = 0.7;
    } else {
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
      child: FadeTransition(
        opacity: _opacity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final fraction in widget.rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FractionallySizedBox(
                  widthFactor: fraction,
                  child: Container(
                    height: widget.rowHeight,
                    decoration: BoxDecoration(
                      color: TriplyColors.divider,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Refresh icon that turns into a small spinner while loading.
class TrainRefreshButton extends StatelessWidget {
  const TrainRefreshButton({
    required this.onPressed,
    required this.loading,
    required this.tooltip,
    super.key,
  });

  final VoidCallback onPressed;
  final bool loading;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: loading ? null : onPressed,
      icon: AnimatedSwitcher(
        duration: TriplyMotion.of(context, TriplyMotion.quick),
        child: loading
            ? const SizedBox(
                key: ValueKey('spinner'),
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: 'Refreshing',
                ),
              )
            : const Icon(
                Icons.refresh_rounded,
                key: ValueKey('refresh'),
                size: 20,
              ),
      ),
    );
  }
}

/// A small labelled value on a tinted tile. Several sit side by side inside
/// a card to form one compact group.
class TrainInfoTile extends StatelessWidget {
  const TrainInfoTile({
    required this.label,
    required this.value,
    this.caption,
    this.captionColor,
    this.emphasize = false,
    super.key,
  });

  final String label;
  final String value;
  final String? caption;
  final Color? captionColor;

  /// Larger value text, for the one thing on a card people look for first.
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TriplyColors.canvas,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TriplyType.caption.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: (emphasize ? TriplyType.title : TriplyType.bodySm).copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (caption != null && caption!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TriplyType.caption.copyWith(
                color: captionColor ?? TriplyColors.inkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small rounded label such as "Your boarding".
class TrainTag extends StatelessWidget {
  const TrainTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
      ),
      child: Text(
        text,
        style: TriplyType.caption.copyWith(
          color: TriplyColors.skyDeep,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

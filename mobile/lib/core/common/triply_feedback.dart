import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// Reusable, app-wide notifications ("toasts").
///
/// Setup (once, in `MaterialApp.builder`):
///
///     builder: (context, child) =>
///         TriplyFeedbackHost(child: child ?? const SizedBox.shrink()),
///
/// Usage anywhere below it:
///
///     TriplyFeedback.of(context).success('Saved', title: 'Trip updated');
///     context.feedback.error('Could not load trips.', title: 'Oops');
///
/// Guideline: *field* problems belong under the field (validators);
/// everything else the user should know about goes through a toast.
enum TriplyNoticeKind { success, error, warning, info }

extension _TriplyNoticeKindStyle on TriplyNoticeKind {
  TriplyNoticeColors get colors => switch (this) {
    TriplyNoticeKind.success => TriplyNoticePalette.success,
    TriplyNoticeKind.error => TriplyNoticePalette.error,
    TriplyNoticeKind.warning => TriplyNoticePalette.warning,
    TriplyNoticeKind.info => TriplyNoticePalette.info,
  };

  IconData get icon => switch (this) {
    TriplyNoticeKind.success => Icons.check_rounded,
    TriplyNoticeKind.error => Icons.error_outline_rounded,
    TriplyNoticeKind.warning => Icons.warning_amber_rounded,
    TriplyNoticeKind.info => Icons.info_outline_rounded,
  };

  String get semanticLabel => switch (this) {
    TriplyNoticeKind.success => 'Success',
    TriplyNoticeKind.error => 'Error',
    TriplyNoticeKind.warning => 'Warning',
    TriplyNoticeKind.info => 'Notice',
  };
}

/// One notification on screen.
@immutable
class TriplyNotice {
  const TriplyNotice({
    required this.id,
    required this.kind,
    required this.message,
    required this.duration,
    this.title,
  });

  final int id;
  final TriplyNoticeKind kind;
  final String message;
  final String? title;
  final Duration duration;
}

/// Holds the current notification and its auto-dismiss timer.
///
/// Only one notice is shown at a time; showing a new one replaces the old.
class TriplyFeedbackController extends ChangeNotifier {
  TriplyNotice? _current;
  Timer? _timer;
  int _nextId = 0;

  TriplyNotice? get current => _current;

  /// Time to read [chars] characters: 3.5 s plus 60 ms per character,
  /// kept between 4 s and 10 s.
  static Duration readingTime(int chars) {
    final ms = (3500 + chars * 60).clamp(4000, 10000);
    return Duration(milliseconds: ms);
  }

  void show(
    String message, {
    TriplyNoticeKind kind = TriplyNoticeKind.info,
    String? title,
    Duration? duration,
  }) {
    _timer?.cancel();
    final notice = TriplyNotice(
      id: _nextId++,
      kind: kind,
      message: message,
      title: title,
      duration: duration ?? readingTime(message.length + (title?.length ?? 0)),
    );
    _current = notice;
    notifyListeners();
    _timer = Timer(notice.duration, () => dismiss(id: notice.id));
  }

  void success(String message, {String? title, Duration? duration}) => show(
    message,
    kind: TriplyNoticeKind.success,
    title: title,
    duration: duration,
  );

  void error(String message, {String? title, Duration? duration}) => show(
    message,
    kind: TriplyNoticeKind.error,
    title: title,
    duration: duration,
  );

  void warning(String message, {String? title, Duration? duration}) => show(
    message,
    kind: TriplyNoticeKind.warning,
    title: title,
    duration: duration,
  );

  void info(String message, {String? title, Duration? duration}) => show(
    message,
    kind: TriplyNoticeKind.info,
    title: title,
    duration: duration,
  );

  /// Hides the current notice. If [id] is given, only hides that one (so a
  /// stale timer can never close a newer message).
  void dismiss({int? id}) {
    final current = _current;
    if (current == null) return;
    if (id != null && current.id != id) return;
    _timer?.cancel();
    _current = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class _FeedbackScope extends InheritedWidget {
  const _FeedbackScope({required this.controller, required super.child});

  final TriplyFeedbackController controller;

  @override
  bool updateShouldNotify(_FeedbackScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Lookup helpers for the controller provided by [TriplyFeedbackHost].
abstract final class TriplyFeedback {
  /// Grab the controller *before* any `await`; it stays valid after the
  /// calling widget is gone, so no `mounted` check is needed to show a toast.
  static TriplyFeedbackController of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_FeedbackScope>();
    assert(
      scope != null,
      'No TriplyFeedbackHost found. Wrap the app in MaterialApp.builder.',
    );
    return scope!.controller;
  }

  static TriplyFeedbackController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_FeedbackScope>()?.controller;
}

extension TriplyFeedbackContext on BuildContext {
  TriplyFeedbackController get feedback => TriplyFeedback.of(this);
}

/// Provides the controller and draws the toast above the whole app (above
/// the Navigator), so messages survive screen changes.
class TriplyFeedbackHost extends StatefulWidget {
  const TriplyFeedbackHost({required this.child, super.key});

  final Widget child;

  @override
  State<TriplyFeedbackHost> createState() => _TriplyFeedbackHostState();
}

class _TriplyFeedbackHostState extends State<TriplyFeedbackHost> {
  final _controller = TriplyFeedbackController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _FeedbackScope(
      controller: _controller,
      child: Stack(
        children: [
          Positioned.fill(child: widget.child),
          _ToastLayer(controller: _controller),
        ],
      ),
    );
  }
}

class _ToastLayer extends StatelessWidget {
  const _ToastLayer({required this.controller});

  final TriplyFeedbackController controller;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = TriplyMotion.reduced(context);
    final topInset = MediaQuery.paddingOf(context).top;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          TriplySpacing.md,
          topInset + TriplySpacing.xs,
          TriplySpacing.md,
          0,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final notice = controller.current;
                return AnimatedSwitcher(
                  duration: reduceMotion
                      ? const Duration(milliseconds: 120)
                      : TriplyMotion.standard,
                  reverseDuration: reduceMotion
                      ? const Duration(milliseconds: 100)
                      : TriplyMotion.quick,
                  switchInCurve: TriplyMotion.curve,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final faded = FadeTransition(
                      opacity: animation,
                      child: child,
                    );
                    if (reduceMotion) return faded;
                    return SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, -0.35),
                        end: Offset.zero,
                      ).animate(animation),
                      child: faded,
                    );
                  },
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, if (current != null) current],
                  ),
                  child: notice == null
                      ? const SizedBox.shrink(key: ValueKey<int>(-1))
                      : _Toast(
                          key: ValueKey<int>(notice.id),
                          notice: notice,
                          onDismiss: () => controller.dismiss(id: notice.id),
                        ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({required this.notice, required this.onDismiss, super.key});

  final TriplyNotice notice;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = notice.kind.colors;
    final title = notice.title;

    return Semantics(
      liveRegion: true,
      container: true,
      child: GestureDetector(
        // Swipe up to dismiss.
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -150) onDismiss();
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: TriplyRadii.controlRadius,
            border: Border.all(color: colors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A1F3347),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                TriplySpacing.sm,
                TriplySpacing.xs,
                TriplySpacing.xxs,
                TriplySpacing.xs,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.iconBackground,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      notice.kind.icon,
                      size: TriplyIconSize.md,
                      color: colors.icon,
                      semanticLabel: notice.kind.semanticLabel,
                    ),
                  ),
                  const SizedBox(width: TriplySpacing.sm),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: TriplySpacing.xxs,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (title != null)
                            Text(
                              title,
                              style: TriplyType.label.copyWith(
                                color: colors.text,
                              ),
                            ),
                          Text(
                            notice.message,
                            style: TriplyType.bodySm.copyWith(
                              color: colors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: onDismiss,
                    color: colors.text,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: TriplyIconSize.sm,
                      semanticLabel: 'Dismiss notification',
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

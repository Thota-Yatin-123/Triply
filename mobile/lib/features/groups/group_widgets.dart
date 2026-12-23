import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/triply_tokens.dart';

/// Shared building blocks for every Groups screen.
///
/// Everything here is presentation only. It uses Triply tokens for colour,
/// spacing, radii, shadows and type, so Groups stays consistent with the rest
/// of the app and nothing in this file touches business logic.

// ---------------------------------------------------------------------------
// Text and date helpers
// ---------------------------------------------------------------------------

/// Turns any thrown error into one short, readable sentence.
String groupErrorText(Object error) {
  if (error is PostgrestException) {
    final message = error.message.trim();
    if (message.isNotEmpty) return message;
  }
  var text = error.toString();
  for (final prefix in const ['Exception: ', 'Error: ']) {
    if (text.startsWith(prefix)) text = text.substring(prefix.length);
  }
  return text;
}

String groupInitial(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

String groupRoleLabel(String role) {
  if (role.isEmpty) return role;
  return role[0].toUpperCase() + role.substring(1);
}

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _longMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "14 Dec 2026" from a timestamp. Empty string when it cannot be parsed.
String formatGroupDate(Object? value) {
  final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (parsed == null) return '';
  return '${parsed.day} ${_shortMonths[parsed.month - 1]} ${parsed.year}';
}

/// "14 March 1990" from a calendar date (YYYY-MM-DD). No time-zone shifting,
/// because a birthday is a date, not a moment.
String formatCalendarDate(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  return '${parsed.day} ${_longMonths[parsed.month - 1]} ${parsed.year}';
}

/// Friendly countdown for an invitation expiry.
String groupExpiryLabel(Object? expiresAt) {
  final expires = DateTime.tryParse(expiresAt?.toString() ?? '');
  if (expires == null) return '';
  final remaining = expires.difference(DateTime.now());
  if (remaining.isNegative) return 'Expired';
  if (remaining.inDays >= 2) return 'Expires in ${remaining.inDays} days';
  if (remaining.inDays == 1) return 'Expires in 1 day';
  if (remaining.inHours >= 1) {
    return 'Expires in ${remaining.inHours} hr';
  }
  return 'Expires soon';
}

bool groupInvitationExpired(Object? expiresAt) {
  final expires = DateTime.tryParse(expiresAt?.toString() ?? '');
  return expires != null && expires.isBefore(DateTime.now());
}

/// Readable label for a finished invitation's status.
String groupInvitationStatusLabel(Object? status) {
  final value = status?.toString().trim().toLowerCase() ?? '';
  switch (value) {
    case '':
      return 'Closed';
    case 'accepted':
      return 'Accepted';
    case 'declined':
      return 'Declined';
    case 'revoked':
      return 'Revoked';
    case 'expired':
      return 'Expired';
    default:
      return value[0].toUpperCase() + value.substring(1);
  }
}

// ---------------------------------------------------------------------------
// Layout and feedback
// ---------------------------------------------------------------------------

/// Page padding that keeps content in a comfortable column on wide screens.
EdgeInsets groupPagePadding(
  BuildContext context, {
  double top = 8,
  double bottom = 32,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final side = math.max(
    TriplySpacing.pageGutter,
    (width - TriplySpacing.maxContentWidth) / 2,
  );
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}

/// A short, calm confirmation or error message.
void showGroupSnack(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  final palette = error ? TriplyNoticePalette.error : TriplyNoticePalette.info;
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: palette.background,
        shape: RoundedRectangleBorder(
          borderRadius: TriplyRadii.controlRadius,
          side: BorderSide(color: palette.border),
        ),
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              size: TriplyIconSize.md,
              color: palette.icon,
            ),
            const SizedBox(width: TriplySpacing.sm),
            Expanded(
              child: Text(
                message,
                style: TriplyType.bodySm.copyWith(color: palette.text),
              ),
            ),
          ],
        ),
      ),
    );
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

/// The one card surface used across Groups: white, hairline border, optional
/// soft shadow and optional tap feedback.
class GroupSurface extends StatelessWidget {
  const GroupSurface({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(TriplySpacing.md),
    this.raised = false,
    this.radius = 20,
    this.color = TriplyColors.surface,
    this.borderColor = TriplyColors.divider,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool raised;
  final double radius;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final content = Padding(padding: padding, child: child);
    final material = Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
    if (!raised) return material;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: TriplyShadows.card,
      ),
      child: material,
    );
  }
}

/// Rounded square holding an icon. Used for rows, sheets and banners.
class GroupIconTile extends StatelessWidget {
  const GroupIconTile({
    required this.icon,
    this.size = 44,
    this.background = TriplyColors.skyTint,
    this.foreground = TriplyColors.skyDeep,
    super.key,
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
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, size: size * 0.5, color: foreground),
    );
  }
}

/// Group avatar: the group's initial on a pastel tile.
class GroupAvatar extends StatelessWidget {
  const GroupAvatar({
    required this.name,
    required this.seed,
    this.size = 52,
    this.imagePath,
    super.key,
  });

  final String name;
  final String seed;
  final double size;
  final String? imagePath;

  static final _tints = <Color>[
    TriplyColors.skyTint,
    TriplyColors.peach,
    TriplyNoticePalette.success.iconBackground,
    TriplyNoticePalette.warning.iconBackground,
  ];

  @override
  Widget build(BuildContext context) {
    final tint = _tints[seed.hashCode.abs() % _tints.length];
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Text(
        groupInitial(name),
        style: TriplyType.title.copyWith(
          fontSize: size * 0.42,
          height: 1,
          color: TriplyColors.navy,
        ),
      ),
    );

    final path = imagePath;
    if (path == null || path.isEmpty) return fallback;

    return FutureBuilder<String>(
      future: Supabase.instance.client.storage
          .from('group-photos')
          .createSignedUrl(path, 3600),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.hasError) return fallback;
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.32),
          child: Image.network(
            snapshot.data!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          ),
        );
      },
    );
  }
}

/// Round member avatar: photo when there is one, initial otherwise.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    required this.name,
    this.avatarUrl,
    this.size = 44,
    super.key,
  });

  final String name;
  final String? avatarUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: TriplyColors.skyTint,
      foregroundImage: hasPhoto ? NetworkImage(url) : null,
      onForegroundImageError: hasPhoto ? (error, stackTrace) {} : null,
      child: Text(
        groupInitial(name),
        style: TriplyType.label.copyWith(
          fontSize: size * 0.38,
          color: TriplyColors.navy,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chips and banners
// ---------------------------------------------------------------------------

class GroupChip extends StatelessWidget {
  const GroupChip({
    required this.label,
    this.icon,
    this.background = TriplyColors.skyTint,
    this.foreground = TriplyColors.ink,
    this.border,
    super.key,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
        border: border == null ? null : Border.all(color: border!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TriplyType.caption.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Owner and admin get a badge. Regular members get none unless asked.
class RoleChip extends StatelessWidget {
  const RoleChip({required this.role, this.showMember = false, super.key});

  final String role;
  final bool showMember;

  @override
  Widget build(BuildContext context) {
    switch (role) {
      case 'owner':
        final p = TriplyNoticePalette.warning;
        return GroupChip(
          label: 'Owner',
          icon: Icons.workspace_premium_rounded,
          background: p.background,
          foreground: p.text,
          border: p.border,
        );
      case 'admin':
        final p = TriplyNoticePalette.info;
        return GroupChip(
          label: 'Admin',
          icon: Icons.admin_panel_settings_outlined,
          background: p.background,
          foreground: p.text,
          border: p.border,
        );
      default:
        if (!showMember) return const SizedBox.shrink();
        return const GroupChip(
          label: 'Member',
          icon: Icons.person_outline_rounded,
          background: TriplyColors.canvas,
          foreground: TriplyColors.inkMuted,
          border: TriplyColors.divider,
        );
    }
  }
}

/// A tinted inline message, used for privacy explanations and form errors.
class GroupBanner extends StatelessWidget {
  const GroupBanner({
    required this.icon,
    required this.message,
    this.palette = TriplyNoticePalette.info,
    super.key,
  });

  final IconData icon;
  final String message;
  final TriplyNoticeColors palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: TriplyRadii.controlRadius,
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: TriplyIconSize.md, color: palette.icon),
          const SizedBox(width: TriplySpacing.sm),
          Expanded(
            child: Text(
              message,
              style: TriplyType.bodySm.copyWith(color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section title with an optional trailing widget.
class GroupSectionHeader extends StatelessWidget {
  const GroupSectionHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TriplyType.title),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: TriplyType.caption),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Empty, error and loading states
// ---------------------------------------------------------------------------

class GroupStatePanel extends StatelessWidget {
  const GroupStatePanel({
    required this.icon,
    required this.title,
    required this.message,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.isError = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final palette = TriplyNoticePalette.error;
    return GroupSurface(
      radius: TriplyRadii.card,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GroupIconTile(
            icon: icon,
            size: 64,
            background: isError ? palette.iconBackground : TriplyColors.skyTint,
            foreground: isError ? palette.icon : TriplyColors.skyDeep,
          ),
          const SizedBox(height: TriplySpacing.md),
          Text(title, style: TriplyType.title, textAlign: TextAlign.center),
          const SizedBox(height: TriplySpacing.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
          ),
          if (primaryLabel != null) ...[
            const SizedBox(height: TriplySpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onPrimary,
                child: Text(primaryLabel!),
              ),
            ),
          ],
          if (secondaryLabel != null) ...[
            const SizedBox(height: TriplySpacing.xs),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onSecondary,
                child: Text(secondaryLabel!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Placeholder block shown while content loads. Pulses gently unless the
/// system asks for reduced motion.
class GroupSkeleton extends StatefulWidget {
  const GroupSkeleton({this.height = 76, this.radius = 20, super.key});

  final double height;
  final double radius;

  @override
  State<GroupSkeleton> createState() => _GroupSkeletonState();
}

class _GroupSkeletonState extends State<GroupSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = TriplyMotion.reduced(context);
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final opacity = reduced ? 0.85 : 0.55 + 0.45 * _controller.value;
          return Opacity(
            opacity: opacity,
            child: Container(
              height: widget.height,
              decoration: BoxDecoration(
                color: TriplyColors.surface,
                borderRadius: BorderRadius.circular(widget.radius),
                border: Border.all(color: TriplyColors.divider),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: TriplyColors.skyDisabled,
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 12,
                          width: 140,
                          decoration: BoxDecoration(
                            color: TriplyColors.skyDisabled,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 10,
                          width: 90,
                          decoration: BoxDecoration(
                            color: TriplyColors.divider,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A short stack of skeletons.
class GroupSkeletonList extends StatelessWidget {
  const GroupSkeletonList({this.count = 3, this.height = 76, super.key});

  final int count;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(height: TriplySpacing.sm),
          GroupSkeleton(height: height),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Sheets and dialogs
// ---------------------------------------------------------------------------

Future<T?> showGroupSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    elevation: 0,
    backgroundColor: TriplyColors.surface,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: builder,
  );
}

/// Confirmation dialog. Destructive confirmations use the error colour so the
/// consequence is obvious before the tap.
Future<bool> showGroupConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
  String cancelLabel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: TriplyColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Text(title, style: TriplyType.title),
      content: Text(
        message,
        style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: TriplyColors.fieldError,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

class GroupAction {
  const GroupAction({
    required this.value,
    required this.icon,
    required this.label,
    this.description,
    this.destructive = false,
  });

  final String value;
  final IconData icon;
  final String label;
  final String? description;
  final bool destructive;
}

/// Bottom sheet listing contextual actions. Returns the chosen action value.
Future<String?> showGroupActionSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<GroupAction> actions,
}) {
  return showGroupSheet<String>(
    context,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TriplyType.title),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle, style: TriplyType.caption),
          ],
          const SizedBox(height: TriplySpacing.sm),
          for (final action in actions)
            InkWell(
              borderRadius: TriplyRadii.controlRadius,
              onTap: () => Navigator.pop(sheetContext, action.value),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: TriplySizes.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      GroupIconTile(
                        icon: action.icon,
                        size: 40,
                        background: action.destructive
                            ? TriplyNoticePalette.error.iconBackground
                            : TriplyColors.skyTint,
                        foreground: action.destructive
                            ? TriplyNoticePalette.error.icon
                            : TriplyColors.skyDeep,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              action.label,
                              style: TriplyType.label.copyWith(
                                color: action.destructive
                                    ? TriplyColors.fieldError
                                    : TriplyColors.ink,
                              ),
                            ),
                            if (action.description != null)
                              Text(
                                action.description!,
                                style: TriplyType.caption,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Form sheet
// ---------------------------------------------------------------------------

class GroupFieldSpec {
  const GroupFieldSpec({
    required this.label,
    this.hint,
    this.initial = '',
    this.maxLength,
    this.maxLines = 1,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.required = false,
    this.requiredMessage = 'This field is required',
    this.validator,
    this.allowPaste = false,
  });

  final String label;
  final String? hint;
  final String initial;
  final int? maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final bool required;
  final String requiredMessage;

  /// Returns an error message, or null when the value is fine. Only called
  /// for non-empty values.
  final String? Function(String value)? validator;
  final bool allowPaste;
}

/// Opens a form in a bottom sheet. [onSubmit] receives the trimmed field
/// values. If it throws, the message is shown inline and the sheet stays open
/// so nothing the person typed is lost. Returns true once it succeeds.
Future<bool> showGroupFormSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? subtitle,
  required String submitLabel,
  required List<GroupFieldSpec> fields,
  required Future<void> Function(List<String> values) onSubmit,
}) async {
  final result = await showGroupSheet<bool>(
    context,
    builder: (_) => _GroupFormSheet(
      icon: icon,
      title: title,
      subtitle: subtitle,
      submitLabel: submitLabel,
      fields: fields,
      onSubmit: onSubmit,
    ),
  );
  return result == true;
}

class _GroupFormSheet extends StatefulWidget {
  const _GroupFormSheet({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.submitLabel,
    required this.fields,
    required this.onSubmit,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String submitLabel;
  final List<GroupFieldSpec> fields;
  final Future<void> Function(List<String> values) onSubmit;

  @override
  State<_GroupFormSheet> createState() => _GroupFormSheetState();
}

class _GroupFormSheetState extends State<_GroupFormSheet> {
  late final List<TextEditingController> _controllers = [
    for (final field in widget.fields)
      TextEditingController(text: field.initial),
  ];
  late List<String?> _errors = List<String?>.filled(widget.fields.length, null);
  bool _busy = false;
  String? _submitError;

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _paste(int index) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    setState(() {
      _controllers[index].text = text;
      _errors[index] = null;
    });
  }

  Future<void> _submit() async {
    final values = _controllers.map((c) => c.text.trim()).toList();
    final errors = <String?>[];
    var valid = true;
    for (var i = 0; i < widget.fields.length; i++) {
      final spec = widget.fields[i];
      String? error;
      if (spec.required && values[i].isEmpty) {
        error = spec.requiredMessage;
      } else if (values[i].isNotEmpty && spec.validator != null) {
        error = spec.validator!(values[i]);
      }
      if (error != null) valid = false;
      errors.add(error);
    }
    setState(() {
      _errors = errors;
      _submitError = null;
    });
    if (!valid) return;

    setState(() => _busy = true);
    try {
      await widget.onSubmit(values);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _submitError = groupErrorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !_busy,
      child: AnimatedPadding(
        duration: TriplyMotion.of(context, TriplyMotion.quick),
        curve: TriplyMotion.curve,
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GroupIconTile(icon: widget.icon),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: TriplyType.headline),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.subtitle!,
                            style: TriplyType.bodySm.copyWith(
                              color: TriplyColors.inkMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TriplySpacing.lg),
              for (var i = 0; i < widget.fields.length; i++) ...[
                if (i > 0) const SizedBox(height: TriplySpacing.md),
                _buildField(i),
              ],
              if (_submitError != null) ...[
                const SizedBox(height: TriplySpacing.md),
                GroupBanner(
                  icon: Icons.error_outline_rounded,
                  message: _submitError!,
                  palette: TriplyNoticePalette.error,
                ),
              ],
              const SizedBox(height: TriplySpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Text(widget.submitLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(int index) {
    final spec = widget.fields[index];
    return TextField(
      controller: _controllers[index],
      enabled: !_busy,
      autofocus: index == 0,
      maxLength: spec.maxLength,
      maxLines: spec.maxLines,
      minLines: spec.maxLines > 1 ? spec.maxLines : 1,
      keyboardType: spec.keyboardType,
      textCapitalization: spec.capitalization,
      textInputAction: spec.maxLines > 1
          ? TextInputAction.newline
          : TextInputAction.done,
      onChanged: (_) {
        if (_errors[index] != null) setState(() => _errors[index] = null);
      },
      onSubmitted: spec.maxLines > 1 || index != widget.fields.length - 1
          ? null
          : (_) => _submit(),
      decoration: InputDecoration(
        labelText: spec.label,
        hintText: spec.hint,
        errorText: _errors[index],
        counterText: '',
        suffixIcon: spec.allowPaste
            ? IconButton(
                tooltip: 'Paste',
                icon: const Icon(Icons.content_paste_rounded),
                onPressed: _busy ? null : () => _paste(index),
              )
            : null,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Invitation code sheet
// ---------------------------------------------------------------------------

Future<void> showInviteCodeSheet(
  BuildContext context, {
  required String email,
  required String code,
}) {
  return showGroupSheet<void>(
    context,
    builder: (_) => _InviteCodeSheet(email: email, code: code),
  );
}

class _InviteCodeSheet extends StatefulWidget {
  const _InviteCodeSheet({required this.email, required this.code});

  final String email;
  final String code;

  @override
  State<_InviteCodeSheet> createState() => _InviteCodeSheetState();
}

class _InviteCodeSheetState extends State<_InviteCodeSheet> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GroupIconTile(
                icon: Icons.mark_email_read_outlined,
                background: TriplyNoticePalette.success.iconBackground,
                foreground: TriplyNoticePalette.success.icon,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Invitation ready', style: TriplyType.headline),
                    const SizedBox(height: 4),
                    Text(
                      'Send this code to ${widget.email} yourself.',
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: TriplySpacing.lg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(TriplySpacing.md),
            decoration: BoxDecoration(
              color: TriplyColors.skyTint,
              borderRadius: TriplyRadii.controlRadius,
            ),
            child: SelectableText(
              widget.code,
              style: TriplyType.body.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: TriplyColors.navy,
              ),
            ),
          ),
          const SizedBox(height: TriplySpacing.sm),
          const GroupBanner(
            icon: Icons.info_outline_rounded,
            message:
                'This code is shown only once, so copy it now. They need to '
                'sign in with that email address and enter the code under '
                'Groups, then Join with code. It expires in 7 days.',
          ),
          const SizedBox(height: TriplySpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _copy,
              icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded),
              label: Text(_copied ? 'Copied' : 'Copy code'),
            ),
          ),
          const SizedBox(height: TriplySpacing.xs),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tabs, save bar and small helpers
// ---------------------------------------------------------------------------

/// Small progress indicator for buttons and rows.
class GroupInlineSpinner extends StatelessWidget {
  const GroupInlineSpinner({this.size = 18, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

class GroupTabItem {
  const GroupTabItem({
    required this.label,
    required this.icon,
    this.showDot = false,
  });

  final String label;
  final IconData icon;

  /// A small marker, for example for unsaved changes.
  final bool showDot;
}

/// The one segmented tab control used across Groups. [stacked] puts the icon
/// above the label so five tabs fit on a narrow phone without scrolling.
class GroupTabBar extends StatelessWidget {
  const GroupTabBar({
    required this.items,
    required this.index,
    required this.onChanged,
    this.stacked = false,
    super.key,
  });

  final List<GroupTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: TriplyRadii.controlRadius,
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: _GroupTabButton(
                item: items[i],
                selected: i == index,
                stacked: stacked,
                onTap: () => onChanged(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupTabButton extends StatelessWidget {
  const _GroupTabButton({
    required this.item,
    required this.selected,
    required this.stacked,
    required this.onTap,
  });

  final GroupTabItem item;
  final bool selected;
  final bool stacked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? TriplyColors.ink : TriplyColors.inkMuted;
    final radius = BorderRadius.circular(TriplyRadii.control - 4);
    final icon = Icon(
      item.icon,
      size: stacked ? 20 : TriplyIconSize.sm,
      color: color,
    );
    final label = Text(
      item.label,
      maxLines: 1,
      style: TriplyType.label.copyWith(
        color: color,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      ),
    );
    final dot = Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: TriplyColors.skyDeep,
        shape: BoxShape.circle,
      ),
    );

    final Widget content;
    if (stacked) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              icon,
              if (item.showDot) Positioned(right: -5, top: -2, child: dot),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: label),
        ],
      );
    } else {
      content = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(width: 6),
          Flexible(
            child: FittedBox(fit: BoxFit.scaleDown, child: label),
          ),
          if (item.showDot) ...[const SizedBox(width: 6), dot],
        ],
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: item.showDot ? '${item.label}, unsaved changes' : item.label,
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: AnimatedContainer(
            duration: TriplyMotion.of(context, TriplyMotion.quick),
            curve: TriplyMotion.curve,
            constraints: BoxConstraints(minHeight: stacked ? 58 : 44),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? TriplyColors.sky : Colors.transparent,
              borderRadius: radius,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Sticky Save / Discard bar for forms.
class GroupSaveBar extends StatelessWidget {
  const GroupSaveBar({
    required this.saving,
    required this.onSave,
    required this.onDiscard,
    super.key,
  });

  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: TriplyColors.surface,
        border: Border(top: BorderSide(color: TriplyColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: saving ? null : onDiscard,
                  child: const Text('Discard'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: saving ? null : onSave,
                  child: saving
                      ? const GroupInlineSpinner(size: 22)
                      : const Text('Save changes'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Understated single-line tabs: plain labels on a hairline, with a short
/// indicator under the selected one. Used for the group detail sections.
class GroupUnderlineTabs extends StatelessWidget {
  const GroupUnderlineTabs({
    required this.items,
    required this.index,
    required this.onChanged,
    super.key,
  });

  final List<GroupTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TriplyColors.divider)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: _UnderlineTab(
                item: items[i],
                selected: i == index,
                onTap: () => onChanged(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _UnderlineTab extends StatelessWidget {
  const _UnderlineTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final GroupTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? TriplyColors.navy : TriplyColors.inkFaint;

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: item.showDot ? '${item.label}, unsaved changes' : item.label,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: TriplySizes.minTapTarget,
          ),
          child: Center(
            child: AnimatedContainer(
              duration: TriplyMotion.of(context, TriplyMotion.quick),
              curve: TriplyMotion.curve,
              width: 52,
              height: 40,
              decoration: BoxDecoration(
                color: selected ? TriplyColors.skyTint : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    selected ? _selectedIcon : item.icon,
                    size: 24,
                    color: color,
                  ),
                  if (item.showDot)
                    Positioned(
                      right: 10,
                      top: 5,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: TriplyColors.skyDeep,
                          shape: BoxShape.circle,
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

  IconData get _selectedIcon {
    switch (item.label) {
      case 'Members':
        return Icons.people_alt_rounded;
      case 'Calendar':
        return Icons.calendar_month_rounded;
      case 'Trips':
        return Icons.flight_takeoff_rounded;
      case 'Albums':
        return Icons.photo_library_rounded;
      case 'Privacy':
        return Icons.shield_rounded;
      default:
        return item.icon;
    }
  }
}

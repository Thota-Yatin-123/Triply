import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import '../profile_identity.dart';
import '../travel_stats.dart';
import 'profile_common.dart';

/// Boarding pass: identity on top, travel stats on the stub.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.identity,
    required this.stats,
    required this.isLoadingTrips,
    required this.tripLoadError,
    required this.onRetryTrips,
    required this.isUpdatingPhoto,
    required this.onPhotoTap,
    required this.onEdit,
  });

  final ProfileIdentity identity;
  final TravelStats stats;
  final bool isLoadingTrips;
  final String? tripLoadError;
  final VoidCallback? onRetryTrips;
  final bool isUpdatingPhoto;
  final VoidCallback onPhotoTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return ProfileCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [TriplyColors.skyTint, TriplyColors.surface],
              ),
            ),
            child: CustomPaint(
              painter: const _FlightPathPainter(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 8, 12),
                child: Row(
                  children: [
                    _Avatar(
                      identity: identity,
                      isUpdating: isUpdatingPhoto,
                      onTap: onPhotoTap,
                    ),
                    const SizedBox(width: TriplySpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            identity.displayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TriplyType.headline.copyWith(fontSize: 24),
                          ),
                          if (identity.email.isNotEmpty)
                            Text(
                              identity.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TriplyType.bodySm.copyWith(
                                color: TriplyColors.inkMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onEdit,
                      tooltip: 'Edit personal details',
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(
            height: 18,
            width: double.infinity,
            child: CustomPaint(painter: _PerforationPainter()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 18),
            child: AnimatedSwitcher(
              duration: TriplyMotion.of(context, TriplyMotion.quick),
              child: _stub(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stub() {
    if (tripLoadError != null && !isLoadingTrips) {
      return Row(
        key: const ValueKey('error'),
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: TriplySpacing.xs),
              child: Text(tripLoadError!, style: TriplyType.caption),
            ),
          ),
          if (onRetryTrips != null)
            TextButton(onPressed: onRetryTrips, child: const Text('Retry')),
        ],
      );
    }

    return Row(
      key: ValueKey(isLoadingTrips ? 'loading' : 'data'),
      children: [
        _stat('Trips', stats.total),
        _stat('Flights', stats.flights),
        _stat('Trains', stats.trains),
        _stat('Buses', stats.buses),
      ],
    );
  }

  Widget _stat(String label, int value) {
    final style = TriplyType.title.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w700,
    );
    return Expanded(
      child: Semantics(
        label: isLoadingTrips ? 'Loading $label' : '$value $label',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(isLoadingTrips ? '–' : '$value', style: style),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TriplyType.caption),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.identity,
    required this.isUpdating,
    required this.onTap,
  });

  final ProfileIdentity identity;
  final bool isUpdating;
  final VoidCallback onTap;

  Widget _fallback() {
    return ColoredBox(
      color: TriplyColors.sky,
      child: Center(
        child: identity.initials.isEmpty
            ? const Icon(Icons.person_rounded, color: TriplyColors.ink)
            : Text(identity.initials, style: TriplyType.headline),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = identity.avatarUrl;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: InkWell(
        onTap: isUpdating ? null : onTap,
        customBorder: const CircleBorder(),
        child: Stack(
          children: [
            Container(
              width: 76,
              height: 76,
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                color: TriplyColors.surface,
                shape: BoxShape.circle,
                boxShadow: TriplyShadows.card,
              ),
              child: ClipOval(
                child: url == null
                    ? _fallback()
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _fallback(),
                        loadingBuilder: (_, child, progress) =>
                            progress == null ? child : _fallback(),
                      ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 26,
                height: 26,
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(
                  color: TriplyColors.skyDeep,
                  shape: BoxShape.circle,
                ),
                child: isUpdating
                    ? const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      )
                    : const Icon(
                        Icons.camera_alt_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dashed tear line with a notch cut into each edge.
class _PerforationPainter extends CustomPainter {
  const _PerforationPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final dash = Paint()
      ..color = TriplyColors.outline
      ..strokeWidth = 1.2;
    for (var x = 18.0; x < size.width - 18; x += 11) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), dash);
    }
    final fill = Paint()..color = TriplyColors.canvas;
    final edge = Paint()
      ..color = TriplyColors.divider
      ..style = PaintingStyle.stroke;
    for (final x in [0.0, size.width]) {
      canvas.drawCircle(Offset(x, y), 9, fill);
      canvas.drawCircle(Offset(x, y), 9, edge);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Faint dashed flight path behind the identity.
class _FlightPathPainter extends CustomPainter {
  const _FlightPathPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.35, size.height)
      ..quadraticBezierTo(size.width * 0.7, 0, size.width - 20, 14);
    final paint = Paint()
      ..color = TriplyColors.skyDeep.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 13) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

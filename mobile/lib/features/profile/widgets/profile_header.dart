import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import '../profile_identity.dart';

/// Avatar, name, email and sign-in provider, on a soft travel-themed card.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, required this.identity});

  final ProfileIdentity identity;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: TriplyRadii.cardRadius,
        boxShadow: TriplyShadows.card,
      ),
      child: ClipRRect(
        borderRadius: TriplyRadii.cardRadius,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [TriplyColors.skyTint, TriplyColors.surface],
            ),
          ),
          child: Stack(
            children: [
              const Positioned.fill(
                child: ExcludeSemantics(
                  child: CustomPaint(painter: _FlightPathPainter()),
                ),
              ),
              Positioned(
                top: 13,
                right: 23,
                child: ExcludeSemantics(
                  child: Transform.rotate(
                    angle: 0.785,
                    child: Icon(
                      Icons.flight_rounded,
                      size: 22,
                      color: TriplyColors.skyDeep.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
                child: Column(
                  children: [
                    Center(child: _Avatar(identity: identity)),
                    const SizedBox(height: TriplySpacing.md),
                    Text(
                      identity.displayName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TriplyType.headline.copyWith(fontSize: 24),
                    ),
                    if (identity.email.isNotEmpty) ...[
                      const SizedBox(height: TriplySpacing.xxs),
                      Text(
                        identity.email,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.bodySm.copyWith(
                          color: TriplyColors.inkMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: TriplySpacing.md),
                    _ProviderChip(identity: identity),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.identity});

  final ProfileIdentity identity;

  static const double _size = 96;

  Widget _fallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [TriplyColors.skyTint, TriplyColors.sky],
        ),
      ),
      alignment: Alignment.center,
      child: identity.initials.isEmpty
          ? const Icon(Icons.person_rounded, size: 44, color: TriplyColors.ink)
          : Text(
              identity.initials,
              style: TriplyType.display.copyWith(fontSize: 34, height: 1.1),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = identity.avatarUrl;

    return Semantics(
      image: true,
      label: 'Profile picture of ${identity.displayName}',
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: TriplyColors.surface,
          border: Border.all(color: TriplyColors.surface, width: 4),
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
    );
  }
}

class _ProviderChip extends StatelessWidget {
  const _ProviderChip({required this.identity});

  final ProfileIdentity identity;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: TriplyColors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(TriplyRadii.chip),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (identity.usesGoogle)
            Image.asset(
              'assets/branding/google_logo.png',
              width: 18,
              height: 18,
            )
          else
            const Icon(
              Icons.mail_outline_rounded,
              size: 16,
              color: TriplyColors.skyDeep,
            ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              identity.providerChipLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TriplyType.caption.copyWith(
                color: TriplyColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Faint dashed flight path behind the header content.
class _FlightPathPainter extends CustomPainter {
  const _FlightPathPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(-10, size.height * 0.62)
      ..quadraticBezierTo(
        size.width * 0.5,
        -size.height * 0.05,
        size.width - 34,
        24,
      );

    final paint = Paint()
      ..color = TriplyColors.skyDeep.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 13;
      }
    }

    canvas.drawCircle(
      Offset(size.width * 0.06, size.height * 0.6),
      3.5,
      Paint()..color = TriplyColors.skyDeep.withValues(alpha: 0.25),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

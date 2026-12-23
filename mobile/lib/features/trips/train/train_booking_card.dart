import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';
import 'train_common_widgets.dart';
import 'train_formatters.dart';
import 'train_pnr_summary.dart';

/// The passenger, their seat and their PNR in one place, with an on-demand
/// check of the reservation status.
class TrainBookingCard extends StatelessWidget {
  const TrainBookingCard({
    required this.passenger,
    required this.seat,
    required this.pnr,
    this.scannedStatus = '',
    required this.pnrData,
    required this.loading,
    required this.error,
    required this.onCheck,
    super.key,
  });

  final String passenger;
  final String seat;
  final String pnr;
  final String scannedStatus;

  /// Response of the PNR check, or `null` until one has been run.
  final Map<String, dynamic>? pnrData;
  final bool loading;
  final String? error;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final hasPnr = pnr.trim().isNotEmpty;

    return TrainSectionCard(
      title: 'Booking',
      icon: Icons.confirmation_number_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (passenger.isNotEmpty || seat.isNotEmpty) ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (passenger.isNotEmpty)
                    Expanded(
                      flex: 3,
                      child: TrainInfoTile(
                        label: 'Passenger',
                        value: passenger,
                      ),
                    ),
                  if (passenger.isNotEmpty && seat.isNotEmpty)
                    const SizedBox(width: 10),
                  if (seat.isNotEmpty)
                    Expanded(
                      flex: 2,
                      child: TrainInfoTile(label: 'Seat or berth', value: seat),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          TrainInfoTile(
            label: 'PNR',
            value: hasPnr ? formatPnr(pnr) : 'Not saved on this ticket',
          ),
          if (scannedStatus.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            TrainInfoTile(
              label: 'Status on scanned ticket',
              value: describeReservationStatus(scannedStatus).title,
            ),
          ],
          const SizedBox(height: 12),
          TrainContentSwitcher(stateKey: _stateKey, child: _result()),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: loading || !hasPnr ? null : onCheck,
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(
                pnrData == null ? 'Check booking status' : 'Refresh status',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Checking a PNR may add it to Loko’s background tracking service.',
            style: TriplyType.caption,
          ),
        ],
      ),
    );
  }

  String get _stateKey {
    if (loading) return 'loading';
    if (error != null) return 'error';
    if (pnrData != null) return 'result';
    return 'idle';
  }

  Widget _result() {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: TrainSkeleton(rows: [0.7, 1.0]),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TrainStateMessage(
          icon: Icons.error_outline_rounded,
          title: 'Could not check this booking',
          message: error,
          error: true,
          onRetry: onCheck,
        ),
      );
    }
    final data = pnrData;
    if (data != null) {
      final summary = summarisePnr(data);
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: summary.isEmpty
            ? const TrainStateMessage(
                icon: Icons.info_outline_rounded,
                title: 'Status received',
                message:
                    'We could not pick out a booking status from the '
                    'response. Try again in a moment.',
              )
            : _PnrResult(summary: summary),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        'Check your PNR for the latest reservation status.',
        style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
      ),
    );
  }
}

class _PnrResult extends StatelessWidget {
  const _PnrResult({required this.summary});

  final PnrSummary summary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final passenger in summary.passengers) ...[
          _StatusRow(passenger: passenger),
          const SizedBox(height: 8),
        ],
        if (summary.chartNote.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(summary.chartNote, style: TriplyType.caption),
          ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.passenger});

  final PnrPassengerSummary passenger;

  @override
  Widget build(BuildContext context) {
    final status = passenger.status;
    final (colors, icon) = switch (status.tone) {
      ReservationTone.confirmed => (
        TriplyNoticePalette.success,
        Icons.check_circle_rounded,
      ),
      ReservationTone.pending => (
        TriplyNoticePalette.warning,
        Icons.hourglass_bottom_rounded,
      ),
      ReservationTone.cancelled => (
        TriplyNoticePalette.error,
        Icons.cancel_rounded,
      ),
      ReservationTone.neutral => (TriplyNoticePalette.info, Icons.info_rounded),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.iconBackground,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: colors.icon),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  passenger.label,
                  style: TriplyType.caption.copyWith(
                    color: colors.text.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  status.title,
                  style: TriplyType.bodySm.copyWith(
                    color: colors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (status.seatNote.isNotEmpty)
                  Text(
                    status.seatNote,
                    style: TriplyType.caption.copyWith(color: colors.text),
                  ),
                if (passenger.bookedAs != null)
                  Text(
                    'Originally booked as ${passenger.bookedAs!.toLowerCase()}',
                    style: TriplyType.caption.copyWith(color: colors.text),
                  ),
                if (status.explanation.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    status.explanation,
                    style: TriplyType.caption.copyWith(color: colors.text),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

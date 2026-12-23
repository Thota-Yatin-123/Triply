import 'package:material_ui/material_ui.dart';

import '../../../core/theme/triply_tokens.dart';

/// Broad visual families. Carriages in the same family share a colour.
enum CoachGroup { engine, ac, sleeper, chair, general, pantry, service, other }

/// What a coach is, worked out from the code (S1, B2, A1...) and the
/// category the coach-position service sends.
///
/// Names follow the standard Indian Railways coach-letter convention. When a
/// code is not recognised the coach is simply called "Coach"; nothing is
/// guessed beyond that.
enum CoachKind {
  locomotive('Engine', CoachGroup.engine),
  firstAc('First AC', CoachGroup.ac),
  secondAc('Second AC', CoachGroup.ac),
  thirdAc('Third AC', CoachGroup.ac),
  thirdAcEconomy('Third AC Economy', CoachGroup.ac),
  acChair('AC chair car', CoachGroup.chair),
  executiveChair('Executive chair car', CoachGroup.chair),
  secondSitting('Second sitting', CoachGroup.chair),
  sleeper('Sleeper', CoachGroup.sleeper),
  general('General (unreserved)', CoachGroup.general),
  pantry('Pantry car', CoachGroup.pantry),
  luggage('Luggage or power car', CoachGroup.service),
  other('Coach', CoachGroup.other);

  const CoachKind(this.label, this.group);

  final String label;
  final CoachGroup group;

  bool get isEngine => this == CoachKind.locomotive;

  static CoachKind classify({required String code, String category = ''}) {
    final c = code.trim().toUpperCase();
    final cat = category.trim().toLowerCase();

    if (cat == 'loco' || c == 'ENG') return CoachKind.locomotive;
    if (cat == 'slrd' ||
        cat == 'eog' ||
        const {'LPR', 'SLR', 'SLRD', 'EOG'}.contains(c)) {
      return CoachKind.luggage;
    }
    if (c.startsWith('PC') || c == 'PANTRY') return CoachKind.pantry;
    if (c.startsWith('GEN') || c.startsWith('GS') || c.startsWith('UR')) {
      return CoachKind.general;
    }

    final letters = RegExp(r'^([A-Z]+)\d').firstMatch(c)?.group(1) ?? '';
    return switch (letters) {
      'H' => CoachKind.firstAc,
      'A' => CoachKind.secondAc,
      'B' => CoachKind.thirdAc,
      'M' => CoachKind.thirdAcEconomy,
      'C' => CoachKind.acChair,
      'E' => CoachKind.executiveChair,
      'D' => CoachKind.secondSitting,
      'S' => CoachKind.sleeper,
      _ => CoachKind.other,
    };
  }
}

/// Colours for one carriage.
@immutable
class CoachStyle {
  const CoachStyle({
    required this.body,
    required this.edge,
    required this.window,
    required this.text,
  });

  final Color body;
  final Color edge;
  final Color window;
  final Color text;
}

/// Train colours, built from the Triply palette so the formation looks like
/// part of the same product. The booked coach and the engine use the two
/// strongest colours so they are never confused with a normal carriage.
abstract final class TrainPalette {
  static const engine = CoachStyle(
    body: TriplyColors.navy,
    edge: Color(0xFF0F2536),
    window: TriplyColors.skyTint,
    text: Colors.white,
  );

  static const booked = CoachStyle(
    body: TriplyColors.skyDeep,
    edge: TriplyColors.navy,
    window: TriplyColors.skyTint,
    text: Colors.white,
  );

  static const _ac = CoachStyle(
    body: Color(0xFFD9E7F7),
    edge: Color(0xFF8DB0D6),
    window: Colors.white,
    text: TriplyColors.ink,
  );
  static const _sleeper = CoachStyle(
    body: TriplyColors.skyTint,
    edge: TriplyColors.sky,
    window: Colors.white,
    text: TriplyColors.ink,
  );
  static const _chair = CoachStyle(
    body: Color(0xFFE3F5EB),
    edge: Color(0xFFA9D8BF),
    window: Colors.white,
    text: TriplyColors.ink,
  );
  static const _general = CoachStyle(
    body: Color(0xFFFFF2D6),
    edge: Color(0xFFEBCF8A),
    window: Colors.white,
    text: TriplyColors.ink,
  );
  static const _pantry = CoachStyle(
    body: TriplyColors.peach,
    edge: Color(0xFFF0C3A6),
    window: Colors.white,
    text: TriplyColors.ink,
  );
  static const _service = CoachStyle(
    body: Color(0xFFE3EAF0),
    edge: TriplyColors.outline,
    window: Colors.white,
    text: TriplyColors.inkMuted,
  );
  static const _other = CoachStyle(
    body: TriplyColors.canvas,
    edge: TriplyColors.outline,
    window: Colors.white,
    text: TriplyColors.ink,
  );

  static CoachStyle forKind(CoachKind kind) => switch (kind.group) {
    CoachGroup.engine => engine,
    CoachGroup.ac => _ac,
    CoachGroup.sleeper => _sleeper,
    CoachGroup.chair => _chair,
    CoachGroup.general => _general,
    CoachGroup.pantry => _pantry,
    CoachGroup.service => _service,
    CoachGroup.other => _other,
  };
}

import 'train_coach_kind.dart';
import 'train_formatters.dart';

/// One unit in the train: an engine or a carriage.
class TrainUnit {
  const TrainUnit({required this.code, required this.kind});

  final String code;
  final CoachKind kind;

  bool get isEngine => kind.isEngine;
}

/// The formation exactly as the coach-position service reports it.
///
/// Units are kept in the order received. Nothing is added, removed or
/// reordered, so what the person sees is what the provider said.
class TrainFormation {
  const TrainFormation(this.units);

  /// Builds a formation from the `rake` list of the coach-position response.
  factory TrainFormation.fromRake(Object? rake) {
    if (rake is! List) return const TrainFormation([]);
    final units = <TrainUnit>[];
    for (final item in rake) {
      if (item is! Map) continue;
      final code = cleanText(item['code']).toUpperCase();
      final category = cleanText(item['category']);
      units.add(
        TrainUnit(
          code: code,
          kind: CoachKind.classify(code: code, category: category),
        ),
      );
    }
    return TrainFormation(units);
  }

  final List<TrainUnit> units;

  bool get isEmpty => units.isEmpty;

  /// Carriages only (engines are not counted).
  int get carriageCount => units.where((u) => !u.isEngine).length;

  int get engineCount => units.where((u) => u.isEngine).length;

  bool get engineAtFront => units.isNotEmpty && units.first.isEngine;

  bool get engineAtRear => units.length > 1 && units.last.isEngine;

  /// Which way the train is facing, judged only from where the engine sits.
  /// `null` when the response has no engine, or has one at each end.
  TrainFacing? get facing {
    if (engineAtFront && !engineAtRear) return TrainFacing.left;
    if (engineAtRear && !engineAtFront) return TrainFacing.right;
    return null;
  }

  /// 1-based position of the carriage at [index], counting carriages only.
  /// `null` for an engine.
  int? positionAt(int index) {
    if (index < 0 || index >= units.length || units[index].isEngine) {
      return null;
    }
    var position = 0;
    for (var i = 0; i <= index; i++) {
      if (!units[i].isEngine) position++;
    }
    return position;
  }

  /// Index of the carriage with [code] (for example "S5"), or -1.
  int indexOfCode(String code) {
    final wanted = code.trim().toUpperCase();
    if (wanted.isEmpty) return -1;
    return units.indexWhere((u) => !u.isEngine && u.code == wanted);
  }

  /// Distinct carriage kinds present, in order of first appearance.
  List<CoachKind> get kindsPresent {
    final seen = <CoachKind>[];
    for (final unit in units) {
      if (!unit.isEngine && !seen.contains(unit.kind)) seen.add(unit.kind);
    }
    return seen;
  }
}

/// Which end of the screen the engine's nose points to.
enum TrainFacing { left, right }

/// Pulls a coach such as "B2" out of whatever the ticket stored ("B2",
/// "B 2 / 34", "Coach B2").
String bookedCoachCode(String raw) {
  final text = raw.trim().toUpperCase();
  if (text.isEmpty) return '';
  final match = RegExp(r'[A-Z]{1,3}\s*\d{1,2}').firstMatch(text);
  return match?.group(0)?.replaceAll(' ', '') ?? text;
}

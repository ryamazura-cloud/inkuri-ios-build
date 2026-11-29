import 'domain.dart';
import 'course_levels.dart';

/// Keep question IDs and audio intact; order by original difficulty, then ID.
/// Sorting by ID makes stage assignment independent of JSON input order.
Map<String, List<Question>> categoryStages(
  List<Question> catalog,
  String category,
) {
  final questions = selectInterestQuestions(catalog, category);
  final foundations = questions.where((q) => q.foundationStage != null).toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  final ordered = questions.where((q) => q.foundationStage == null).toList()
    ..sort((a, b) {
      final difficulty = levels
          .indexOf(a.level)
          .compareTo(levels.indexOf(b.level));
      return difficulty == 0 ? a.id.compareTo(b.id) : difficulty;
    });
  final originalStageCount = adventureCourseLevels.length;
  final base = ordered.length ~/ originalStageCount;
  final remainder = ordered.length % originalStageCount;
  return {
    for (final stage in foundationCourseLevels)
      if (foundations.any((q) => q.foundationStage == stage.number))
        stage.key: List.unmodifiable(
          foundations.where((q) => q.foundationStage == stage.number),
        ),
    for (var i = 0; i < originalStageCount; i++)
      adventureCourseLevels[i].key: List.unmodifiable(
        ordered.sublist(
          i * base + (i < remainder ? i : remainder),
          i * base +
              (i < remainder ? i : remainder) +
              base +
              (i < remainder ? 1 : 0),
        ),
      ),
  };
}

Set<String> unlockedStageKeys(
  Map<String, List<Question>> groups,
  String category,
  LearningData progress,
) {
  final hasOriginalProgress = adventureCourseLevels.any(
    (stage) =>
        progress.challengePasses.containsKey('$category|${stage.key}') ||
        (groups[stage.key]?.any(
              (question) => progress.entries.containsKey(question.id),
            ) ??
            false),
  );
  final unlocked = <String>{};
  var canStart = true;
  for (final stage in courseLevels) {
    final questions = groups[stage.key];
    if (questions == null) continue;
    if (hasOriginalProgress &&
        stage.number <= adventureCourseLevels.first.number) {
      canStart = true;
    }
    if (canStart && questions.isNotEmpty) unlocked.add(stage.key);
    canStart =
        unlocked.contains(stage.key) &&
        progress.challengePasses.containsKey('$category|${stage.key}');
  }
  return unlocked;
}

List<Question> selectStageQuestions(
  List<Question> catalog,
  String category,
  String stage,
) => categoryStages(catalog, category)[stage] ?? const [];
Map<String, String> stageLabels(
  List<Question> catalog, {
  LearningData? progress,
}) {
  final categories = catalog.map(categoryForQuestion).toSet();
  final labels = <String, String>{};
  for (final category in categories) {
    final groups = categoryStages(catalog, category);
    final unlocked = progress == null
        ? groups.keys.toSet()
        : unlockedStageKeys(groups, category, progress);
    for (final entry in groups.entries) {
      final level = courseLevel(entry.key, category: category);
      final label = unlocked.contains(entry.key)
          ? level.label
          : 'レベル${level.number} $hiddenTitle';
      for (final question in entry.value) {
        labels[question.id] = label;
      }
    }
  }
  return labels;
}

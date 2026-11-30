import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phrase_flow/domain.dart';
import 'package:phrase_flow/grammar.dart';
import 'package:phrase_flow/main.dart';
import 'package:phrase_flow/growth_widgets.dart';
import 'package:phrase_flow/monetization.dart';
import 'package:phrase_flow/practice_allowance.dart';
import 'package:phrase_flow/quests.dart';
import 'widget_test.dart' show MemoryStore, q, tapText;

void main() {
  testWidgets('skill tree review uses a ticket and returns to the same level', (
    tester,
  ) async {
    final foundations = Question.decode(
      File('assets/foundations.json').readAsStringSync(),
    );
    final travel = foundations
        .where((question) => question.category == 'travel')
        .toList();
    final food = foundations.firstWhere(
      (question) => question.category == 'food',
    );
    final grammar = GrammarCatalog.decode(
      File('assets/grammar.json').readAsStringSync(),
    );
    final levelTwo = travel.firstWhere(
      (question) => question.foundationStage == 2,
    );
    final now = DateTime.now();
    final initial = LearningData()
        .withInterests(['travel', 'food'])
        .withReviewGoal(1)
        .rate(travel.first.id, false, now)
        .rate(levelTwo.id, false, now)
        .rate(food.id, false, now)
        .rate(grammar.questions.first.id, false, now);
    final store = MemoryStore()..raw = initial.encode();
    await tester.pumpWidget(
      PhraseFlowApp(
        store: store,
        monetization: Monetization(),
        loadCatalog: () async => [...travel, food],
        loadGrammar: () async => grammar,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('復習\n4問'), findsOneWidget);
    await tapText(tester, 'スキルツリーを見る');
    await tester.tap(find.byTooltip('レベル2 ？？？'));
    await tester.pumpAndSettle();
    final review = find.widgetWithText(FilledButton, 'このカテゴリーを復習');
    expect(
      find.descendant(of: review, matching: find.text('2問')),
      findsOneWidget,
    );
    await tapText(tester, 'このカテゴリーを復習');
    expect(
      tester
          .widget<TrainingPage>(find.byType(TrainingPage))
          .questions
          .map((q) => q.id)
          .toSet(),
      {travel.first.id, levelTwo.id},
    );
    for (var i = 0; i < 2; i++) {
      await tapText(tester, '答えを表示');
      await tapText(tester, 'できた');
    }
    await tapText(tester, 'スキルツリーに戻る');
    expect(find.byType(SkillTreePage), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '2')).selected,
      isTrue,
    );
    expect(
      find.descendant(of: review, matching: find.text('0問')),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(review).onPressed, isNull);
    await tapText(tester, '旅行/観光');
    await tapText(tester, 'グルメ/料理');
    expect(
      find.descendant(of: review, matching: find.text('1問')),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(review).onPressed, isNotNull);
    final saved = await store.load();
    expect(saved.allowance.usedSets, 1);
    expect(saved.entries[food.id]!.needsReview, isTrue);
    expect(saved.entries[grammar.questions.first.id]!.needsReview, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  for (final scenario in [
    (name: 'free first', used: 0, tickets: 2, unlimited: false, fail: false),
    (name: 'extra ticket', used: 3, tickets: 1, unlimited: false, fail: false),
    (name: 'exhausted', used: 3, tickets: 0, unlimited: false, fail: false),
    (name: 'unlimited', used: 3, tickets: 0, unlimited: true, fail: false),
    (name: 'save failure', used: 0, tickets: 1, unlimited: false, fail: true),
  ]) {
    testWidgets('review allowance: ${scenario.name}', (tester) async {
      final now = DateTime.now();
      final initial = LearningData()
          .rate(q.id, false, now)
          .withAllowance(
            PracticeAllowance(
              practiceDay:
                  '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
              usedSets: scenario.used,
              tickets: scenario.tickets,
            ),
          );
      final store = MemoryStore()..raw = initial.encode();
      await tester.pumpWidget(
        PhraseFlowApp(
          store: store,
          monetization: Monetization()..unlimited = scenario.unlimited,
          loadCatalog: () async => [q],
        ),
      );
      await tester.pumpAndSettle();
      store.fail = scenario.fail;
      await tapText(tester, '復習\n1問');
      final allowed =
          !scenario.fail &&
          (scenario.unlimited || scenario.used < 3 || scenario.tickets > 0);
      expect(
        find.byType(TrainingPage),
        allowed ? findsOneWidget : findsNothing,
      );
      if (allowed) {
        expect(find.text('0 / 5 回 できた'), findsOneWidget);
      }
      final saved = (await store.load()).allowance;
      expect(
        saved.usedSets,
        allowed && !scenario.unlimited && scenario.used < 3
            ? scenario.used + 1
            : scenario.used,
      );
      expect(
        saved.tickets,
        allowed && !scenario.unlimited && scenario.used == 3
            ? scenario.tickets - 1
            : scenario.tickets,
      );
      expect((await store.load()).entries[q.id]!.attempts, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('review displays saved progress and clears only at custom goal', (
    tester,
  ) async {
    final now = DateTime.now();
    final store = MemoryStore()
      ..raw = LearningData()
          .withReviewGoal(2)
          .rate(q.id, false, now)
          .rate(q.id, true, now)
          .encode();
    await tester.pumpWidget(
      PhraseFlowApp(
        store: store,
        monetization: Monetization(),
        loadCatalog: () async => [q],
      ),
    );
    await tester.pumpAndSettle();
    for (final success in [false, true]) {
      await tapText(tester, '復習\n1問');
      expect(find.text('1 / 2 回 できた'), findsOneWidget);
      expect(find.textContaining('TOPのiアイコン'), findsOneWidget);
      await tapText(tester, '答えを表示');
      await tapText(tester, success ? 'できた' : 'まだ難しい');
      final entry = (await store.load()).entries[q.id]!;
      expect(entry.reviewSuccesses, success ? 2 : 1);
      expect(entry.needsReview, !success);
      await tapText(tester, 'ホームに戻る');
    }
    expect(find.text('復習\n0問'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'ten-question quest grants EXP without tickets, preserving old claims',
    () {
      final now = DateTime(2026, 11, 18);
      var data = LearningData().withAllowance(
        const PracticeAllowance(tickets: 1),
      );
      for (var i = 0; i < 10; i++) {
        data = data.rate(q.id, false, now);
      }
      final quest = learningQuests(
        data,
        now,
        ticketsEnabled: true,
      ).singleWhere((q) => q.id == 'practice-ten');
      final saved = claimQuestReward(
        data,
        quest.key,
        now,
        ticketsEnabled: true,
      );
      expect(saved.earnedXp - data.earnedXp, 30);
      expect(saved.allowance.tickets, 1);
      final restored = LearningData.decode(saved.encode());
      expect(restored.questClaims, contains(quest.key));
      expect(restored.allowance.tickets, 1);
    },
  );
}

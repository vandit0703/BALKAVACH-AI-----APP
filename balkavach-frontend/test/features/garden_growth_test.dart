import 'dart:ui' as ui;

import 'package:balkavach_app/features/garden/presentation/garden_screen.dart';
import 'package:balkavach_app/features/progress/data/progress_repository.dart';
import 'package:balkavach_app/shared/models/app_assets.dart';
import 'package:balkavach_app/shared/widgets/illustration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

const _progressPath = '/api/v1/progress/children/${Fx.childId}';

Map<String, Object?> _garden(int stage, String key) => {
  'stage': stage,
  'stage_key': key,
  'xp_to_next_stage': null,
  'items': <Object?>[],
};

Garden _parsed(int stage, String key) => Garden.fromJson(_garden(stage, key));

Future<Harness> _child(Map<String, Object?> progress) async {
  final h = await Harness.create(
    session: Fx.childSession(),
    prefs: onboardedPrefs,
  );
  h.backend
    ..reply('GET', '/api/v1/auth/me', Fx.childSession().user.toJson())
    ..reply('GET', _progressPath, progress);
  return h;
}

/// The garden illustration(s) on screen: two only while one fades to another.
List<String> _shown(WidgetTester tester) => [
  for (final image in tester.widgetList<Illustration>(
    find.descendant(
      of: find.byKey(const Key('garden.growth')),
      matching: find.byType(Illustration),
    ),
  ))
    image.asset,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GardenGrowth', () {
    test('has five stages, in growing order, each with its own image', () {
      expect(GardenGrowth.values.map((g) => g.asset), [
        AppImages.gardenSeed,
        AppImages.gardenSprout,
        AppImages.gardenSapling,
        AppImages.gardenYoungTree,
        AppImages.gardenBlossom,
      ]);
      expect(GardenGrowth.values.map((g) => g.asset).toSet(), hasLength(5));
    });

    test('follows the garden size saved on the server', () {
      GardenGrowth of(int stage, String key) => GardenGrowth.of(
        garden: _parsed(stage, key),
        weekly: GardenStage.seed,
      );
      expect(of(1, 'seed'), GardenGrowth.seed);
      expect(of(2, 'sprout'), GardenGrowth.sprout);
      expect(of(3, 'sapling'), GardenGrowth.sapling);
      expect(of(4, 'young-tree'), GardenGrowth.youngTree);
      expect(of(5, 'blossom'), GardenGrowth.blossom);
      expect(of(6, 'orchard'), GardenGrowth.blossom);
    });

    test('an unknown stage name falls back to its number, kept in range', () {
      GardenGrowth of(int stage) => GardenGrowth.of(
        garden: _parsed(stage, 'new-name'),
        weekly: GardenStage.seed,
      );
      expect(of(0), GardenGrowth.seed);
      expect(of(3), GardenGrowth.sapling);
      expect(of(9), GardenGrowth.blossom);
    });

    test('without a saved garden the weekly stage decides', () {
      GardenGrowth of(GardenStage weekly) =>
          GardenGrowth.of(garden: null, weekly: weekly);
      expect(of(GardenStage.seed), GardenGrowth.seed);
      expect(of(GardenStage.sprout), GardenGrowth.sprout);
      expect(of(GardenStage.sapling), GardenGrowth.sapling);
      expect(of(GardenStage.bloomingTree), GardenGrowth.blossom);
    });

    testWidgets('every image is bundled and decodes', (tester) async {
      await tester.runAsync(() async {
        for (final growth in GardenGrowth.values) {
          final data = await rootBundle.load(growth.asset);
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(),
            targetWidth: 64,
          );
          expect((await codec.getNextFrame()).image.width, 64);
        }
      });
    });
  });

  group('Garden picture', () {
    testWidgets('an existing child sees the size they already reached, even '
        'in a week without missions', (tester) async {
      final h = await _child(Fx.progress(garden: _garden(4, 'young-tree')));
      await pumpScreen(tester, const GardenScreen(), overrides: h.overrides);

      expect(_shown(tester), [AppImages.gardenYoungTree]);
      expect(find.text('Stage: Little Seed'), findsOneWidget);
    });

    testWidgets('fades to the next picture when the garden grows', (
      tester,
    ) async {
      final h = await _child(Fx.progress(garden: _garden(1, 'seed')));
      await pumpScreen(tester, const GardenScreen(), overrides: h.overrides);
      expect(_shown(tester), [AppImages.gardenSeed]);

      h.backend.reply(
        'GET',
        _progressPath,
        Fx.progress(garden: _garden(2, 'sprout')),
      );
      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      var crossFaded = false;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        crossFaded |= _shown(tester).length == 2;
      }
      await refresh;
      await tester.pumpAndSettle();

      expect(crossFaded, isTrue);
      expect(_shown(tester), [AppImages.gardenSprout]);
    });

    testWidgets('a missing image shows the stage icon, not an error', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const Illustration(
          asset: 'assets/images/not-there.png',
          fallbackIcon: Icons.park_rounded,
        ),
        overrides: const [],
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.park_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final size in const [
      Size(320, 568),
      Size(393, 852),
      Size(1024, 768),
    ]) {
      testWidgets('keeps the 4:3 picture frame at $size', (tester) async {
        final h = await _child(Fx.progress(garden: _garden(5, 'blossom')));
        await pumpScreen(
          tester,
          const GardenScreen(),
          overrides: h.overrides,
          size: size,
        );
        final frame = tester.getSize(find.byKey(const Key('garden.growth')));
        expect(frame.width / frame.height, closeTo(4 / 3, 0.01));
        expect(frame.width, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      });
    }
  });
}

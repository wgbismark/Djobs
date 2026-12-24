import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/artisan/widgets/trade_skills_picker.dart';

ArtisanRegistrationOptions _options() => ArtisanRegistrationOptions.fromJson({
  'regions': [
    {'code': 'GA', 'name': 'Greater Accra'},
  ],
  'districts': [
    {'code': 'GA-ADE', 'name': 'Adenta', 'areas': null},
  ],
  'categories': [
    {'code': 'plumbing', 'name': 'Plumbing & water'},
  ],
  'skills': [],
  'trades': [
    {
      'code': 'plumbing',
      'name': 'Plumbing & water',
      'skills': [
        {'code': 'tank', 'name': 'Tank cleaning', 'popular': false, 'licensed': false, 'keywords': []},
        {'code': 'leak', 'name': 'Leak detection & repair', 'popular': true, 'licensed': false, 'keywords': ['plumber']},
      ],
    },
    {'code': 'fashion', 'name': 'Fashion & tailoring', 'skills': []},
  ],
  'terms_version': '1',
});

void main() {
  test('trades parse with popular skills first; older servers fall back', () {
    final o = _options();
    expect(o.hasTrades, isTrue);
    expect(o.trades.map((t) => t.code), ['plumbing', 'fashion']);
    expect(o.trade('plumbing')!.skills.first.code, 'leak');
    expect(o.trade('plumbing')!.skills.first.matches('plumber'), isTrue);

    final old = ArtisanRegistrationOptions.fromJson({
      'districts': [],
      'categories': [
        {'code': 'plumbing', 'name': 'Plumbing'},
      ],
      'skills': [
        {'code': 'leak', 'name': 'Leaks', 'category': 'plumbing'},
      ],
      'terms_version': '1',
    });
    expect(old.hasTrades, isFalse);
    expect(old.trade('plumbing')!.skills.single.code, 'leak');
    expect(tradeName('pest_control'), 'Pest control');
    expect(tradeName('brand_new_trade'), 'Brand new trade');
  });

  test('picks send the trades shape and the older flat shape', () {
    final p = TradePick('fashion', newSkills: ['Beading artist']);
    expect(p.toJson(), {
      'trade': 'fashion',
      'new_skills': ['Beading artist'],
    });
    final legacy = legacyWorkFields([TradePick('plumbing', skills: ['leak']), p]);
    expect(legacy['categories'], ['plumbing', 'fashion']);
    expect(legacy['skills'], ['leak']);
  });

  testWidgets('pick a trade, tick skills, Done shows the count', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final options = _options();
    var picks = <TradePick>[];
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: ListView(
              children: [
                TradeSkillsPicker(
                  options: options,
                  picks: picks,
                  onChanged: (next) => setState(() => picks = next),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plumbing & water').first);
    await tester.pumpAndSettle();
    expect(find.text('Pick at least one skill'), findsOneWidget);
    await tester.tap(find.text('Leak detection & repair'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tank cleaning'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done · 2 skills'));
    await tester.pumpAndSettle();
    expect(picks.single.skills, ['leak', 'tank']);
    expect(find.textContaining('Main service'), findsOneWidget);
    expect(find.text('Add another service'), findsOneWidget);
  });
}

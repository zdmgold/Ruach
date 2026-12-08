import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/widgets/vehicle_picker.dart';

import '../support/scope_host.dart';

void main() {
  const List<VehicleChoice> choices = <VehicleChoice>[
    VehicleChoice(
      id: 'a',
      label: 'Light Chariot',
      kind: VehicleKind.lightChariot,
      stats: <VehicleStat>[
        VehicleStat(label: 'Speed', pips: 2, spoken: 'Speed: 2 of 5'),
        VehicleStat(label: 'Handling', pips: 1, spoken: 'Handling: 1 of 5'),
        VehicleStat(label: 'Boost', pips: 4, spoken: 'Boost: 4 of 5'),
      ],
    ),
    VehicleChoice(id: 'b', label: 'Hatch', kind: VehicleKind.hatch),
  ];

  testWidgets('each vehicle is a card, and the chosen one shows its stats', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? picked;
    final TestScope s = TestScope();
    await tester.pumpWidget(
      s.app(
        VehiclePicker(choices: choices, selectedId: 'a', onSelected: (String id) => picked = id),
      ),
    );
    await tester.pump();

    expect(find.text('Light Chariot'), findsOneWidget);
    expect(find.text('Hatch'), findsOneWidget);
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Handling'), findsOneWidget);
    expect(find.text('Boost'), findsOneWidget);
    expect(find.bySemanticsLabel('Boost: 4 of 5'), findsOneWidget);

    await tester.tap(find.text('Hatch'));
    expect(picked, 'b');
  });

  test('a preview picture is named after the vehicle kind', () {
    expect(choices.first.preview, 'assets/previews/lightChariot.png');
    for (final VehicleKind k in VehicleKind.values) {
      expect(VehicleChoice(id: 'x', label: 'x', kind: k).preview, 'assets/previews/${k.name}.png');
    }
  });
}

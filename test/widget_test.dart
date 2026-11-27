import 'package:agrolink/shared/widgets/agro_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AgroButton responde al toque', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AgroButton(label: 'Entrar', onTap: () => taps++),
        ),
      ),
    );
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('tres botones con icono en una tarjeta angosta no se desbordan', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(34),
            child: Row(children: [
              Expanded(child: AgroButton(label: 'Chat', icon: Icons.chat_bubble_outline, height: 44, onTap: () {})),
              const SizedBox(width: 8),
              Expanded(child: AgroButton(label: 'Descartar', icon: Icons.close_rounded, height: 44, onTap: () {})),
              const SizedBox(width: 8),
              Expanded(child: AgroButton(label: 'Tomar medida', icon: Icons.gavel_rounded, height: 44, onTap: () {})),
            ]),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

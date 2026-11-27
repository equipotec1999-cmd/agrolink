import 'package:agrolink/features/chat/domain/chat.dart';
import 'package:agrolink/features/legal/presentation/markdown_view.dart';
import 'package:agrolink/features/operations/domain/operation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la ubicación compartida abre Google Maps en ese punto', () {
    const loc = ChatLocation(lat: 21.1555, lng: -88.1532, label: 'Rancho');
    expect(loc.mapsUri.toString(), 'https://www.google.com/maps/search/?api=1&query=21.1555,-88.1532');
    expect(loc.directionsUri.queryParameters['destination'], '21.1555,-88.1532');
    expect(loc.coords, '21.15550, -88.15320');
  });

  test('la decisión de una disputa se explica en palabras', () {
    final d = Dispute(
      id: '1',
      open: false,
      reasonLabel: 'El pedido no llegó',
      description: 'No llegó',
      openedByMe: true,
      canReply: false,
      createdAt: DateTime(2026),
      decision: 'favor_comprador',
    );
    expect(d.decisionLabel, contains('comprador'));
    expect(disputeReasons.keys, contains('pago_no_recibido'));
  });

  testWidgets('el lector de textos legales muestra títulos, listas y negritas', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MarkdownView('# Aviso\n\n## 1. Datos\n\n- **Cuenta:** nombre\n1. Primero\n\nUn párrafo\nque sigue.'),
        ),
      ),
    ));
    expect(find.text('Aviso'), findsOneWidget);
    expect(find.text('1. Datos'), findsOneWidget);
    expect(find.text('•'), findsOneWidget);
    expect(find.textContaining('Un párrafo que sigue.', findRichText: true), findsOneWidget);
  });
}

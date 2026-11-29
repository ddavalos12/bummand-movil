import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bumand_movil/modulos/pasajes/pantallas/declarar-recorrido-pantalla.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DeclararRecorridoPantalla Solo 2 Puntos GPS y Tramo Intermedio', () {
    testWidgets(
      'Elimina paradas GPS intermedias, ofrece campo opcional de tramo intermedio sin GPS y exige GPS en origen/destino',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        await probador.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: DeclararRecorridoPantalla(),
            ),
          ),
        );

        await probador.pumpAndSettle();

        // 1. Selector de Tipo de Actividad
        expect(find.text('Tipo de actividad'), findsOneWidget);
        expect(find.text('Prácticas'), findsOneWidget);
        expect(find.text('Acciones de Servicio'), findsOneWidget);

        // 2. No debe existir botón para agregar paradas GPS intermedias
        expect(find.text('Agregar parada intermedia'), findsNothing);
        expect(find.byTooltip('Paradas frecuentes'), findsNothing);

        // 3. Exactamente Punto 1 (Origen), Tramo intermedio opcional y Punto 2 (Destino)
        expect(find.text('Punto 1 · Punto Inicial (Origen)'), findsOneWidget);
        expect(find.text('Punto 2 · Punto Final (Destino)'), findsOneWidget);
        expect(
          find.text('Tramo intermedio (opcional — escribir sin GPS ni internet)'),
          findsOneWidget,
        );
        expect(find.text('2 puntos GPS'), findsOneWidget);

        // TextField índices: 0=Apoyo, 1=Punto 1, 2=Tramo intermedio, 3=Punto 2
        final campos = find.byType(TextField);
        expect(campos, findsNWidgets(4));

        await probador.enterText(campos.at(1), 'Terminal de Buses');
        await probador.enterText(campos.at(2), 'Ceja, Av. Juan Pablo II');
        await probador.enterText(campos.at(3), 'Terminal de Buses');
        await probador.pumpAndSettle();

        expect(find.text('2 puntos GPS + tramo'), findsOneWidget);

        // 4. Rechazar Origen == Destino al avanzar a Vuelta
        await probador.ensureVisible(find.text('Siguiente: Vuelta →'));
        await probador.tap(find.text('Siguiente: Vuelta →'));
        await probador.pumpAndSettle();

        expect(
          find.text('El punto de partida y llegada no pueden ser la misma ubicación'),
          findsOneWidget,
        );

        await probador.pump(const Duration(seconds: 5));
        await probador.pumpAndSettle();

        // 5. Cambiar Destino distinto, pero sin captura GPS -> debe exigir GPS en Punto Inicial antes de guardar
        await probador.enterText(find.byType(TextField).at(3), 'Oficina Central Diaconía');
        await probador.pumpAndSettle();

        await probador.ensureVisible(find.text('Guardar recorrido del día'));
        await probador.tap(find.text('Guardar recorrido del día'));
        await probador.pumpAndSettle();

        expect(
          find.text('Captura con GPS y confirma el Punto Inicial (Origen) de la ida'),
          findsOneWidget,
        );
      },
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bumand_movil/modulos/pasajes/pantallas/declarar-recorrido-pantalla.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DeclararRecorridoPantalla Flujo Simplificado y GPS en Llegada', () {
    testWidgets(
      'Permite escribir salida y tramo intermedio sin GPS obligatorio y exige GPS en llegada',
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

        expect(find.text('Tipo de actividad'), findsOneWidget);
        expect(find.text('Prácticas'), findsOneWidget);
        expect(find.text('Acciones de Servicio'), findsOneWidget);

        expect(find.text('Siguiente: Vuelta →'), findsNothing);
        expect(find.text('Agregar parada intermedia'), findsNothing);
        expect(find.text('TARIFA DEL TRAMO (La Paz y El Alto)'), findsNothing);
        expect(find.text('Agregar tramo de tarifa (transbordo)'), findsNothing);
        expect(find.text('Tarifa del tramo'), findsNWidgets(3));
        expect(find.text('Total automático del pasaje'), findsOneWidget);

        expect(
          find.text('1 · Salida / Origen (puedes escribirlo desde la oficina)'),
          findsOneWidget,
        );
        expect(
          find.text('2 · Tramo intermedio / Transbordo (opcional, sin GPS)'),
          findsOneWidget,
        );
        expect(
          find.text('3 · Llegada / Oficina (GPS requerido al llegar)'),
          findsOneWidget,
        );

        // TextField índices: 0=Salida, 1=Tramo intermedio, 2=Llegada, 3=Apoyo realizado
        final campos = find.byType(TextField);
        expect(campos, findsNWidgets(4));

        await probador.enterText(campos.at(0), 'Av. Juan Pablo II');
        await probador.enterText(campos.at(1), 'Ceja');
        await probador.enterText(campos.at(2), 'Av. Juan Pablo II');
        await probador.pumpAndSettle();

        await probador.ensureVisible(find.text('Guardar recorrido del día'));
        await probador.tap(find.text('Guardar recorrido del día'));
        await probador.pumpAndSettle();

        expect(
          find.text('El punto de salida y llegada no pueden ser la misma ubicación'),
          findsOneWidget,
        );

        await probador.pump(const Duration(seconds: 5));
        await probador.pumpAndSettle();

        await probador.enterText(find.byType(TextField).at(2), 'Oficina Central Diaconía');
        await probador.pumpAndSettle();

        await probador.ensureVisible(find.text('Guardar recorrido del día'));
        await probador.tap(find.text('Guardar recorrido del día'));
        await probador.pumpAndSettle();

        expect(
          find.text('Marca el GPS en el punto de llegada (oficina/destino)'),
          findsOneWidget,
        );

        await probador.pump(const Duration(seconds: 5));
        await probador.pumpAndSettle();

        // 6. Verificar alternancia opcional de "Otra ruta" y ausencia de selector manual "Solo ida"
        await probador.ensureVisible(find.text('Otra ruta'));
        await probador.tap(find.text('Otra ruta'));
        await probador.pumpAndSettle();
        expect(
          find.text('Detalle de Vuelta (opcional si regresaste por otra ruta)'),
          findsOneWidget,
        );

        await probador.ensureVisible(find.text('Misma ruta'));
        await probador.tap(find.text('Misma ruta'));
        await probador.pumpAndSettle();
        expect(
          find.text('Detalle de Vuelta (opcional si regresaste por otra ruta)'),
          findsNothing,
        );

        expect(find.text('Solo ida'), findsNothing);
      },
    );
  });
}

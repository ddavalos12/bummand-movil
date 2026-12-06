import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bumand_movil/widgets-comunes/barra-superior-bumand.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'token': 'token_prueba'});
  });

  group('BarraSuperiorBumand Pruebas de Widget', () {
    testWidgets(
      'Muestra solo el logo de BUMAND (sin Diaconía) y título completo en 360dp',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(360, 800);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        await probador.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                appBar: BarraSuperiorBumand(
                  titulo: 'Declarar pasajes',
                  subtitulo: 'Recorrido de hoy',
                ),
                body: SizedBox.shrink(),
              ),
            ),
          ),
        );

        await probador.pumpAndSettle();

        expect(find.text('Declarar pasajes'), findsOneWidget);
        expect(find.text('Recorrido de hoy'), findsOneWidget);

        final svgs = probador
            .widgetList<SvgPicture>(find.byType(SvgPicture))
            .toList();
        expect(svgs.length, equals(1));
        final loader = svgs.first.bytesLoader as SvgAssetLoader;
        expect(loader.assetName, equals('assets/logos/logo-bumand-dorado-blanco.svg'));

        expect(find.byTooltip('Versículo Diario'), findsOneWidget);
        expect(probador.takeException(), isNull);
      },
    );
  });
}

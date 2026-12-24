import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bumand_movil/modulos/asistencia/pantallas/historial-asistencia-pantalla.dart';
import 'package:bumand_movil/modulos/asistencia/proveedores/asistencia-proveedor.dart';
import 'package:bumand_movil/modulos/asistencia/repositorios/asistencia-repositorio.dart';
import 'package:bumand_movil/nucleo/utilidades/resultado.dart';

void main() {
  group('Pestaña Multas e Incidencias (datos reales del backend)', () {
    testWidgets(
      'Con 0 multas reales del backend (incluso con retrasos en prácticas de martes), muestra Bs. 0.00, 0 min y cero tarjetas de multa',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        // Registro de prácticas del martes 2026-12-22 con 9 min de retraso (NO genera multa).
        final asistencias_practicas_martes = [
          {
            'id': 308,
            'becario_id': 15,
            'tipo': 'practicas',
            'fecha': '2026-12-22',
            'hora_ingreso': '13:09:54',
            'hora_salida': '16:35:08',
            'hora_prevista': '13:00',
            'minutos_retraso': 9,
            'dentro_de_horario': false,
          },
        ];

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({'id': 15, 'rol': 'becario'}),
              ),
              extractos_mensuales_proveedor.overrideWith(
                (ref) async => <ExtractoMensualAsistencia>[],
              ),
              historial_asistencia_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(asistencias_practicas_martes),
              ),
              mis_multas_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
              ),
            ],
            child: const MaterialApp(
              home: HistorialAsistenciaPantalla(indice_inicial: 3),
            ),
          ),
        );

        await probador.pumpAndSettle();

        expect(find.text('Total Retención'), findsOneWidget);
        expect(find.text('Minutos Retraso'), findsOneWidget);
        expect(find.text('Bs. 0.00'), findsOneWidget);
        expect(find.text('0 min'), findsOneWidget);
        expect(find.text('Sin multas ni incidencias'), findsOneWidget);

        // Garantiza que NO inventó Bs. 10.00 ni 9 min ni --:-- desde las prácticas de martes
        expect(find.text('Bs. 10.00'), findsNothing);
        expect(find.textContaining('9 min'), findsNothing);
        expect(find.textContaining('2026-12-22'), findsNothing);
        expect(find.textContaining('--:--'), findsNothing);
        expect(find.textContaining('Llegada:'), findsNothing);
      },
    );

    testWidgets(
      'Con multa real de Escuela de Líderes del backend, muestra monto real, fecha real, hora_ingreso real y minutos reales',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        final multas_backend = [
          {
            'id': 3,
            'becario_id': 18,
            'asistencia_id': 142,
            'minutos_retraso': 15,
            'monto_bs': '20.00',
            'motivo':
                'Retraso de 15 min en Escuela de Líderes (de 11 a 30 minutos (Bs 20))',
            'fecha_aplicacion': '2026-11-27T18:45:12.000Z',
            'es_institucional': true,
            'deducido_en_planilla': true,
            'asistencia': {
              'id': 142,
              'tipo': 'escuela_lideres',
              'fecha': '2026-11-27',
              'hora_ingreso': '14:45:12',
              'hora_prevista': '14:30',
              'minutos_retraso': 15,
              'estado_aprobacion': 'pendiente',
            },
          },
        ];

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({'id': 18, 'rol': 'becario'}),
              ),
              extractos_mensuales_proveedor.overrideWith(
                (ref) async => <ExtractoMensualAsistencia>[],
              ),
              historial_asistencia_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
              ),
              mis_multas_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(multas_backend),
              ),
            ],
            child: const MaterialApp(
              home: HistorialAsistenciaPantalla(indice_inicial: 3),
            ),
          ),
        );

        await probador.pumpAndSettle();

        expect(find.text('Bs. 20.00'), findsNWidgets(2));
        expect(find.text('15 min'), findsOneWidget);
        expect(find.text('15 min de retraso'), findsOneWidget);
        expect(find.text('2026-11-27'), findsOneWidget);
        expect(
          find.text(
            'Retraso de 15 min en Escuela de Líderes (de 11 a 30 minutos (Bs 20))',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Llegada: 14:45:12 (Límite: 14:30)'),
          findsOneWidget,
        );
        expect(find.text('Deducido en planilla de pasajes'), findsOneWidget);
        expect(find.textContaining('--:--'), findsNothing);
      },
    );

    testWidgets(
      'Excluye multas exoneradas/anuladas del total rojo y las muestra en Bs. 0.00 como Exonerada / Justificada',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        final multas_mixtas = [
          {
            'id': 10,
            'becario_id': 14,
            'asistencia_id': 300,
            'minutos_retraso': 8,
            'monto_bs': '10.00',
            'motivo':
                'Retraso de 8 min en Escuela de Líderes (de 1 a 10 minutos (Bs 10))',
            'fecha_aplicacion': '2026-11-27T18:38:05.000Z',
            'es_institucional': true,
            'asistencia': {
              'id': 300,
              'tipo': 'escuela_lideres',
              'fecha': '2026-11-27',
              'hora_ingreso': '14:38:05',
              'hora_prevista': '14:30',
              'minutos_retraso': 8,
            },
          },
          {
            'id': 11,
            'becario_id': 14,
            'asistencia_id': 299,
            'minutos_retraso': 20,
            'monto_bs': '20.00',
            'estado': 'exonerada',
            'motivo': 'Anulada por Justificación Administrativa: Permiso médico',
            'fecha_aplicacion': '2026-11-20T18:50:00.000Z',
            'es_institucional': true,
            'registro_asistencia': {
              'id': 299,
              'tipo': 'escuela_lideres',
              'fecha': '2026-11-20',
              'hora_ingreso': '14:50:00',
              'hora_prevista': '14:30',
              'estado_aprobacion': 'aprobado_administracion',
            },
          },
        ];

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({'id': 14, 'rol': 'becario'}),
              ),
              extractos_mensuales_proveedor.overrideWith(
                (ref) async => <ExtractoMensualAsistencia>[],
              ),
              historial_asistencia_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
              ),
              mis_multas_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(multas_mixtas),
              ),
            ],
            child: const MaterialApp(
              home: HistorialAsistenciaPantalla(indice_inicial: 3),
            ),
          ),
        );

        await probador.pumpAndSettle();

        // El encabezado rojo solo suma la multa vigente (Bs. 10.00 y 8 min), no la exonerada
        expect(find.text('Bs. 10.00'), findsNWidgets(2));
        expect(find.text('8 min'), findsOneWidget);
        expect(find.text('Pendiente'), findsOneWidget);

        // La multa exonerada se muestra con Bs. 0.00 y etiqueta Exonerada / Justificada
        expect(find.text('Bs. 0.00'), findsOneWidget);
        expect(find.text('Exonerada / Justificada'), findsOneWidget);
        expect(
          find.text('Llegada: 14:50:00 (Límite: 14:30)'),
          findsOneWidget,
        );
        expect(find.textContaining('--:--'), findsNothing);
      },
    );

    testWidgets(
      'Botón de recargar en la barra superior refresca mis_multas_proveedor',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        int llamadas_multas = 0;

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({'id': 15, 'rol': 'becario'}),
              ),
              extractos_mensuales_proveedor.overrideWith(
                (ref) async => <ExtractoMensualAsistencia>[],
              ),
              historial_asistencia_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
              ),
              mis_multas_proveedor.overrideWith((ref) async {
                llamadas_multas++;
                return Resultado.exitoso(<Map<String, dynamic>>[]);
              }),
            ],
            child: const MaterialApp(
              home: HistorialAsistenciaPantalla(indice_inicial: 3),
            ),
          ),
        );

        await probador.pumpAndSettle();
        expect(llamadas_multas, equals(1));

        await probador.tap(find.byTooltip('Actualizar'));
        await probador.pumpAndSettle();
        expect(llamadas_multas, equals(2));
      },
    );
  });
}

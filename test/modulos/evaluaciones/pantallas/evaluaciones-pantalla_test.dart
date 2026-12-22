import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bumand_movil/nucleo/utilidades/resultado.dart';
import 'package:bumand_movil/modulos/evaluaciones/modelos/evaluacion-modelo.dart';
import 'package:bumand_movil/modulos/evaluaciones/proveedores/evaluaciones-proveedor.dart';
import 'package:bumand_movil/modulos/evaluaciones/pantallas/evaluaciones-pantalla.dart';

void main() {
  group('EvaluacionesPantalla Pruebas de Widget', () {
    testWidgets('Renderiza evaluación de desempeño y módulos formativos sin notas ponderadas', (
      WidgetTester probador,
    ) async {
      probador.view.physicalSize = const Size(1080, 2400);
      probador.view.devicePixelRatio = 1.0;
      addTearDown(probador.view.resetPhysicalSize);
      addTearDown(probador.view.resetDevicePixelRatio);

      const modelo_prueba = EvaluacionConsolidadaModelo(
        becario_id: 1,
        periodo_id: 1,
        periodo_nombre: 'Semestre II - 2026',
        total_porcentual: 0.0,
        total_vigesimal: 0.0,
        modulos_evaluados: 0,
        total_modulos: 5,
        desglose_modulos: [
          DetalleModuloEvaluacion(
            modulo_id: 1,
            nombre: 'Liderazgo en la Iglesia',
            evaluador_rol: 'Iglesia',
            peso_porcentaje: 20,
            puntaje: 0,
            contribucion_ponderada: 0,
            estado: 'pendiente',
          ),
          DetalleModuloEvaluacion(
            modulo_id: 2,
            nombre: 'Autoevaluación Académica',
            evaluador_rol: 'Becario',
            peso_porcentaje: 20,
            puntaje: 0,
            contribucion_ponderada: 0,
            estado: 'pendiente',
          ),
          DetalleModuloEvaluacion(
            modulo_id: 3,
            nombre: 'Evaluación del Mentor',
            evaluador_rol: 'Mentor',
            peso_porcentaje: 20,
            puntaje: 0,
            contribucion_ponderada: 0,
            estado: 'pendiente',
          ),
          DetalleModuloEvaluacion(
            modulo_id: 4,
            nombre: 'Evaluación Escuela de Líderes',
            evaluador_rol: 'Tutor',
            peso_porcentaje: 20,
            puntaje: 0,
            contribucion_ponderada: 0,
            estado: 'pendiente',
          ),
          DetalleModuloEvaluacion(
            modulo_id: 5,
            nombre: 'Evaluación Socioeconómica',
            evaluador_rol: 'Trabajador Social',
            peso_porcentaje: 20,
            puntaje: 0,
            contribucion_ponderada: 0,
            estado: 'pendiente',
          ),
        ],
      );

      await probador.pumpWidget(
        ProviderScope(
          overrides: [
            evaluacion_consolidada_proveedor.overrideWith(
              (ref) async => Resultado.exitoso(modelo_prueba),
            ),
          ],
          child: const MaterialApp(
            home: EvaluacionesPantalla(),
          ),
        ),
      );

      await probador.pumpAndSettle();

      expect(find.text('Evaluación de Desempeño'), findsOneWidget);
      expect(find.text('5 módulos · 1 vez por semestre'), findsOneWidget);
      expect(find.text('Semestre II - 2026'), findsOneWidget);
      expect(find.text('Módulos Formativos Semestrales'), findsOneWidget);

      expect(find.text('Liderazgo en la Iglesia'), findsOneWidget);
      expect(find.text('Autoevaluación Académica'), findsOneWidget);
      expect(find.text('Evaluación del Mentor'), findsOneWidget);
      expect(find.text('Evaluación Escuela de Líderes'), findsOneWidget);
      expect(find.text('Evaluación Socioeconómica'), findsOneWidget);

      // Sin nota global ponderada, porcentajes ni puntos
      expect(find.text('Nota Global Ponderada'), findsNothing);
      expect(find.text('Calificación Global'), findsNothing);
      expect(find.textContaining('pts'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('Muestra badges reales (Aprobado, En revisión, Observado, Pendiente) desde JSON detalles', (
      WidgetTester probador,
    ) async {
      probador.view.physicalSize = const Size(1080, 2400);
      probador.view.devicePixelRatio = 1.0;
      addTearDown(probador.view.resetPhysicalSize);
      addTearDown(probador.view.resetDevicePixelRatio);

      final modelo_desde_detalles = EvaluacionConsolidadaModelo.desdeJson({
        'becario_id': 2,
        'periodo_id': 2,
        'periodo_nombre': 'Semestre II - 2026',
        'calificacion_total_100': 45.0,
        'calificacion_vigesimal': 9.0,
        'detalles': [
          {
            'modulo_id': 1,
            'nombre': 'Liderazgo en la Iglesia',
            'evaluador_rol': 'Pastor',
            'peso_porcentaje': 25,
            'puntaje': 90,
            'contribucion_ponderada': 22.5,
            'estado': 'completado',
          },
          {
            'modulo_id': 2,
            'nombre': 'Autoevaluación Académica',
            'evaluador_rol': 'Becario',
            'peso_porcentaje': 20,
            'puntaje': 0,
            'contribucion_ponderada': 0,
            'estado': 'en_revision_administracion',
            'archivo_record_academico': 'https://pub-r2.dev/academicos/record.pdf',
          },
          {
            'modulo_id': 3,
            'nombre': 'Evaluación del Mentor',
            'evaluador_rol': 'Mentor',
            'peso_porcentaje': 25,
            'puntaje': 0,
            'contribucion_ponderada': 0,
            'estado': 'observado',
          },
          {
            'modulo_id': 4,
            'nombre': 'Evaluación Escuela de Líderes',
            'evaluador_rol': 'Facilitador',
            'peso_porcentaje': 15,
            'puntaje': 0,
            'contribucion_ponderada': 0,
            'estado': 'pendiente',
          },
          {
            'modulo_id': 5,
            'nombre': 'Evaluación Socioeconómica',
            'evaluador_rol': 'Trabajador Social',
            'peso_porcentaje': 15,
            'puntaje': 0,
            'contribucion_ponderada': 0,
            'estado': 'pendiente',
          },
        ],
      });

      await probador.pumpWidget(
        ProviderScope(
          overrides: [
            evaluacion_consolidada_proveedor.overrideWith(
              (ref) async => Resultado.exitoso(modelo_desde_detalles),
            ),
          ],
          child: const MaterialApp(
            home: EvaluacionesPantalla(),
          ),
        ),
      );

      await probador.pumpAndSettle();

      expect(find.text('Aprobado'), findsOneWidget);
      expect(find.text('En revisión'), findsOneWidget);
      expect(find.text('Observado'), findsOneWidget);
      expect(find.text('Pendiente'), findsNWidgets(2));
    });
  });
}

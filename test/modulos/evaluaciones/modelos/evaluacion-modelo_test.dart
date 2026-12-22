import 'package:bumand_movil/modulos/evaluaciones/modelos/evaluacion-modelo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EvaluacionConsolidadaModelo.desdeJson', () {
    test('parsea contrato backend con detalles, calificacion_total_100 y calificacion_vigesimal', () {
      final json_backend = <String, dynamic>{
        'becario_id': 2,
        'periodo_id': 2,
        'periodo_nombre': 'Semestre II - 2026',
        'calificacion_total_100': 78.5,
        'calificacion_vigesimal': 15.7,
        'modulos_evaluados': 2,
        'total_modulos': 5,
        'detalles': [
          {
            'modulo_id': 1,
            'nombre': 'Liderazgo en la Iglesia (Formulario F-03)',
            'evaluador_rol': 'Pastor de la Congregación',
            'peso_porcentaje': 25,
            'puntaje': 90,
            'contribucion_ponderada': 22.5,
            'estado': 'completado',
            'observaciones': 'Aprobado por administración.',
          },
          {
            'modulo_id': 2,
            'nombre': 'Autoevaluación Académica',
            'evaluador_rol': 'Estudiante Becario',
            'peso_porcentaje': 20,
            'puntaje': 82,
            'contribucion_ponderada': 16.4,
            'estado': 'en_revision_administracion',
            'archivo_record_academico':
                'https://pub-r2.dev/academicos/record-2026.pdf',
            'archivo_historial_academico': null,
            'documentos': {
              'record_academico': {
                'url': 'https://pub-r2.dev/academicos/record-2026.pdf',
                'nombre': 'Record_2026.pdf',
                'tamano': '145.2 KB',
              },
            },
          },
        ],
      };

      final modelo = EvaluacionConsolidadaModelo.desdeJson(json_backend);

      expect(modelo.becario_id, 2);
      expect(modelo.periodo_id, 2);
      expect(modelo.periodo_nombre, 'Semestre II - 2026');
      expect(modelo.total_porcentual, 78.5);
      expect(modelo.total_vigesimal, 15.7);
      expect(modelo.modulos_evaluados, 2);
      expect(modelo.desglose_modulos.length, 2);
      expect(modelo.desglose_modulos[0].estado, 'completado');
      expect(
        modelo.desglose_modulos[1].estado,
        'en_revision_administracion',
      );
      expect(
        modelo.desglose_modulos[1].archivo_record_academico,
        'https://pub-r2.dev/academicos/record-2026.pdf',
      );
      expect(
        (modelo.desglose_modulos[1].documentos?['record_academico']
            as Map)['nombre'],
        'Record_2026.pdf',
      );
    });

    test('parsea contrato con desglose_modulos, total_porcentual y total_vigesimal', () {
      final json_movil = <String, dynamic>{
        'becario_id': 7,
        'periodo_id': 3,
        'periodo_nombre': 'Semestre I - 2027',
        'total_porcentual': 92.0,
        'total_vigesimal': 18.4,
        'desglose_modulos': [
          {
            'modulo_id': 1,
            'nombre': 'Liderazgo',
            'evaluador_rol': 'Pastor',
            'peso_porcentaje': 25,
            'puntaje': 92,
            'contribucion_ponderada': 23,
            'estado': 'completada',
          },
          {
            'modulo_id': 2,
            'nombre': 'Académica',
            'evaluador_rol': 'Becario',
            'peso_porcentaje': 20,
            'puntaje': 0,
            'contribucion_ponderada': 0,
            'estado': 'pendiente',
          },
        ],
      };

      final modelo = EvaluacionConsolidadaModelo.desdeJson(json_movil);

      expect(modelo.becario_id, 7);
      expect(modelo.periodo_id, 3);
      expect(modelo.periodo_nombre, 'Semestre I - 2027');
      expect(modelo.total_porcentual, 92.0);
      expect(modelo.total_vigesimal, 18.4);
      expect(modelo.modulos_evaluados, 1);
      expect(modelo.desglose_modulos.length, 2);
      expect(modelo.desglose_modulos[0].estado, 'completada');
      expect(modelo.desglose_modulos[1].estado, 'pendiente');
    });
  });
}

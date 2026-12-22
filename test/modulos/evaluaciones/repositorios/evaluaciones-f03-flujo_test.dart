import 'dart:convert';

import 'package:bumand_movil/modulos/evaluaciones/repositorios/evaluaciones-repositorio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'token': 'token_prueba',
      'usuario_id': 7,
    });
  });

  group('Flujo F-03: Exportación PDF sin 503 y documento firmado', () {
    test('exportarPdfF03 envía respuestas por POST /api/pdf/evaluacion-f03 y devuelve bytes %PDF-', () async {
      String? metodo_llamado;
      String? ruta_llamada;
      Map<String, dynamic>? cuerpo_enviado;

      final cliente_mock = MockClient((solicitud) async {
        metodo_llamado = solicitud.method;
        ruta_llamada = solicitud.url.path;
        cuerpo_enviado = jsonDecode(solicitud.body) as Map<String, dynamic>;
        return http.Response.bytes(
          utf8.encode('%PDF-1.7\nContenido F-03 firmado'),
          200,
          headers: {'content-type': 'application/pdf'},
        );
      });

      final repo = EvaluacionesRepositorio(cliente: cliente_mock);
      final resultado = await repo.exportarPdfF03(
        becario_id: 7,
        cuerpo: {
          'becario_id': 7,
          'becario_nombre': 'Aydee Ruth Ali Condori',
          'pastor_nombre': 'Pr. Juan Carlos Quispe',
          'iglesia_nombre': 'Iglesia Cristiana Central',
          'campos_formulario': {
            'frecuencia_asistencia': 'Es miembro en plena comunión',
            'opinion_general': 'Excelente testimonio cristiano',
          },
        },
      );

      expect(resultado.exito, isTrue);
      expect(metodo_llamado, 'POST');
      expect(ruta_llamada, '/api/pdf/evaluacion-f03');
      expect(cuerpo_enviado?['pastor_nombre'], 'Pr. Juan Carlos Quispe');
      expect(String.fromCharCodes(resultado.datos!.take(5)), '%PDF-');
    });

    test('obtenerFormularioF03Becario recupera respuestas y metadatos de documento firmado y sellado', () async {
      final cliente_mock = MockClient((solicitud) async {
        expect(solicitud.url.path, '/api/evaluaciones/f03/becario/7');
        return http.Response(
          jsonEncode({
            'evaluacion_id': 42,
            'becario_id': 7,
            'estado': 'en_revision_administracion',
            'pastor_nombre': 'Pr. Juan Carlos Quispe',
            'iglesia_nombre': 'Iglesia Central',
            'archivo_pdf': '/uploads/f03/f03-firmado-7.pdf',
            'documento_firmado': {
              'url': '/uploads/f03/f03-firmado-7.pdf',
              'nombre': 'F03_Firmado_Sellado.pdf',
              'mime_type': 'application/pdf',
            },
            'campos_formulario': {
              'frecuencia_asistencia': 'Es miembro en plena comunión',
            },
          }),
          200,
        );
      });

      final repo = EvaluacionesRepositorio(cliente: cliente_mock);
      final resultado = await repo.obtenerFormularioF03Becario(becario_id: 7);

      expect(resultado.exito, isTrue);
      expect(resultado.datos?['archivo_pdf'], '/uploads/f03/f03-firmado-7.pdf');
      expect(
        (resultado.datos?['documento_firmado'] as Map)['nombre'],
        'F03_Firmado_Sellado.pdf',
      );
    });

    test('enviarPromedioAcademico registra promedio en POST /api/evaluaciones/receptor/academica', () async {
      String? metodo_llamado;
      String? ruta_llamada;
      Map<String, dynamic>? cuerpo_enviado;

      final cliente_mock = MockClient((solicitud) async {
        metodo_llamado = solicitud.method;
        ruta_llamada = solicitud.url.path;
        cuerpo_enviado = jsonDecode(solicitud.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 99,
            'estado': 'en_revision_administracion',
            'promedio_academico': 84.5,
          }),
          201,
        );
      });

      final repo = EvaluacionesRepositorio(cliente: cliente_mock);
      final resultado = await repo.enviarPromedioAcademico(
        becario_id: 7,
        periodo_id: 2,
        promedio_academico: 84.5,
        archivo_record_academico: 'https://pub-r2.dev/academicos/record.pdf',
        archivo_historial_academico: 'https://pub-r2.dev/academicos/historial.pdf',
      );

      expect(resultado.exito, isTrue);
      expect(metodo_llamado, 'POST');
      expect(ruta_llamada, '/api/evaluaciones/receptor/academica');
      expect(cuerpo_enviado?['becario_id'], 7);
      expect(cuerpo_enviado?['periodo_id'], 2);
      expect(cuerpo_enviado?['promedio_academico'], 84.5);
      expect(
        cuerpo_enviado?['archivo_record_academico'],
        'https://pub-r2.dev/academicos/record.pdf',
      );
      expect(
        cuerpo_enviado?['archivo_historial_academico'],
        'https://pub-r2.dev/academicos/historial.pdf',
      );
    });
  });
}

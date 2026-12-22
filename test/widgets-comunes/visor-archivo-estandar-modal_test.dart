import 'dart:async';
import 'dart:convert';

import 'package:bumand_movil/nucleo/constantes/api-constantes.dart';
import 'package:bumand_movil/widgets-comunes/cargando-skeleton.dart';
import 'package:bumand_movil/widgets-comunes/visor-archivo-estandar-modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final List<int> _PNG_1X1_VALIDO = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

final List<int> _PDF_MINIMO_VALIDO = utf8.encode(
  '%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n',
);

void main() {
  group('VisorArchivoEstandarModal · Utilidades puras', () {
    test('detecta correctamente tipo imagen, pdf y otro', () {
      expect(
        VisorArchivoEstandarModal.detectarTipoArchivo(
          url: 'https://cdn.r2.dev/fotos/comprobante.png',
        ),
        TipoArchivoVisor.imagen,
      );
      expect(
        VisorArchivoEstandarModal.detectarTipoArchivo(
          url: 'https://cdn.r2.dev/docs/record.pdf?token=123',
        ),
        TipoArchivoVisor.pdf,
      );
      expect(
        VisorArchivoEstandarModal.detectarTipoArchivo(
          url: 'https://cdn.r2.dev/archivo/sin-extension',
          tipo_contenido: 'image/webp',
        ),
        TipoArchivoVisor.imagen,
      );
      expect(
        VisorArchivoEstandarModal.detectarTipoArchivo(
          url: 'https://cdn.r2.dev/archivo/sin-extension',
          bytes: _PDF_MINIMO_VALIDO,
        ),
        TipoArchivoVisor.pdf,
      );
      expect(
        VisorArchivoEstandarModal.detectarTipoArchivo(
          url: 'https://cdn.r2.dev/archivo/informe.docx',
          tipo_contenido:
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
        TipoArchivoVisor.otro,
      );
    });

    test('aplica Authorization solo cuando la URL apunta a ApiConstantes.RUTA_BASE', () {
      final url_interna = '${ApiConstantes.RUTA_BASE}/api/archivos/record.pdf';
      const url_publica_r2 = 'https://pub-12345.r2.dev/academico/record.pdf';

      expect(
        VisorArchivoEstandarModal.requiereAutorizacion(url_interna),
        isTrue,
      );
      expect(
        VisorArchivoEstandarModal.requiereAutorizacion(url_publica_r2),
        isFalse,
      );
    });

    test('detecta errores 404, ERR-9002 y PDF inválido sin exponer texto técnico', () {
      final err_404 = VisorArchivoEstandarModal.detectarErrorRespuesta(
        codigo_estado: 404,
        bytes: const [],
        tipo_esperado: TipoArchivoVisor.pdf,
      );
      expect(err_404, isNotNull);
      expect(err_404!, contains('no se encuentra disponible'));

      final bytes_err_9002 = utf8.encode(
        jsonEncode({
          'codigo': 'ERR-9002',
          'mensaje': 'Archivo no localizado en bucket',
        }),
      );
      final err_9002 = VisorArchivoEstandarModal.detectarErrorRespuesta(
        codigo_estado: 200,
        bytes: bytes_err_9002,
        tipo_contenido: 'application/json',
        tipo_esperado: TipoArchivoVisor.pdf,
      );
      expect(err_9002, isNotNull);
      expect(err_9002!, isNot(contains('ERR-9002')));

      final err_pdf_corrupto = VisorArchivoEstandarModal.detectarErrorRespuesta(
        codigo_estado: 200,
        bytes: utf8.encode('esto no es un pdf'),
        tipo_contenido: 'application/pdf',
        tipo_esperado: TipoArchivoVisor.pdf,
      );
      expect(err_pdf_corrupto, isNotNull);
      expect(err_pdf_corrupto!, contains('PDF válido'));
    });
  });

  group('VisorArchivoEstandarModal · Renderizado de widget', () {
    testWidgets('muestra skeleton animado mientras carga el documento', (tester) async {
      final completador = Completer<http.Response>();
      final cliente = MockClient((_) => completador.future);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VisorArchivoEstandarModal(
              url: 'https://pub-bumand.r2.dev/record.pdf',
              nombre_archivo: 'record_2026.pdf',
              titulo: 'Récord Académico',
              cliente_http: cliente,
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.byType(CargandoSkeleton), findsWidgets);
      expect(find.text('Cargando y verificando documento...'), findsOneWidget);

      completador.complete(
        http.Response.bytes(
          _PDF_MINIMO_VALIDO,
          200,
          headers: {'content-type': 'application/pdf'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('PDF verificado ✓'), findsOneWidget);
      expect(find.text('Guardar copia en dispositivo'), findsOneWidget);
    });

    testWidgets('renderiza imagen con InteractiveViewer y respeta cabeceras públicas vs API', (tester) async {
      http.Request? peticion_capturada;
      final cliente = MockClient((peticion) async {
        peticion_capturada = peticion;
        return http.Response.bytes(
          _PNG_1X1_VALIDO,
          200,
          headers: {'content-type': 'image/png'},
        );
      });

      String? archivo_guardado;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VisorArchivoEstandarModal(
              url: 'https://pub-bumand.r2.dev/evidencias/comprobante.png',
              nombre_archivo: 'comprobante.png',
              titulo: 'Comprobante',
              cliente_http: cliente,
              obtener_token: () async => 'token-secreto',
              guardar_archivo: (bytes, nombre) async {
                archivo_guardado = nombre;
                return '/Download/$nombre';
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(peticion_capturada?.headers.containsKey('Authorization'), isFalse);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Guardar copia'), findsOneWidget);

      await tester.tap(find.text('Guardar copia'));
      await tester.pumpAndSettle();
      expect(archivo_guardado, 'comprobante.png');
      expect(find.textContaining('Copia guardada en:'), findsOneWidget);
    });

    testWidgets('envía Authorization Bearer cuando la URL apunta a ApiConstantes.RUTA_BASE', (tester) async {
      http.Request? peticion_capturada;
      final cliente = MockClient((peticion) async {
        peticion_capturada = peticion;
        return http.Response.bytes(
          _PDF_MINIMO_VALIDO,
          200,
          headers: {'content-type': 'application/pdf'},
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VisorArchivoEstandarModal(
              url: '/api/evaluaciones/academica/archivo/10',
              nombre_archivo: 'historial.pdf',
              cliente_http: cliente,
              obtener_token: () async => 'jwt-valido-123',
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(
        peticion_capturada?.headers['Authorization'],
        'Bearer jwt-valido-123',
      );
      expect(find.text('PDF verificado ✓'), findsOneWidget);
    });

    testWidgets('muestra tarjeta de error elegante para ERR-9002/404 y permite reintentar', (tester) async {
      int intentos = 0;
      final cliente = MockClient((_) async {
        intentos++;
        if (intentos == 1) {
          return http.Response(
            jsonEncode({
              'codigo': 'ERR-9002',
              'mensaje': 'Archivo no encontrado',
            }),
            404,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response.bytes(
          _PDF_MINIMO_VALIDO,
          200,
          headers: {'content-type': 'application/pdf'},
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VisorArchivoEstandarModal(
              url: 'https://pub-bumand.r2.dev/f03_firmado.pdf',
              nombre_archivo: 'f03_firmado.pdf',
              titulo: 'Formulario F-03 Firmado',
              cliente_http: cliente,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('No se pudo visualizar el archivo'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.textContaining('ERR-9002'), findsNothing);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(intentos, 2);
      expect(find.text('PDF verificado ✓'), findsOneWidget);
    });
  });
}

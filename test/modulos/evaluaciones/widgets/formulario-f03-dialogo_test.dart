import 'dart:convert';

import 'package:bumand_movil/modulos/autenticacion/modelos/usuario-modelo.dart';
import 'package:bumand_movil/modulos/autenticacion/proveedores/autenticacion-proveedor.dart';
import 'package:bumand_movil/modulos/evaluaciones/modelos/evaluacion-modelo.dart';
import 'package:bumand_movil/modulos/evaluaciones/proveedores/evaluaciones-proveedor.dart';
import 'package:bumand_movil/modulos/evaluaciones/widgets/avisos-modal-evaluacion.dart';
import 'package:bumand_movil/modulos/evaluaciones/widgets/formulario_f03_dialogo.dart';
import 'package:bumand_movil/nucleo/utilidades/descargador_archivo.dart';
import 'package:bumand_movil/nucleo/utilidades/resultado.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AutenticacionF03Mock extends AutenticacionNotificador {
  final UsuarioModelo _usuario;

  _AutenticacionF03Mock(this._usuario);

  @override
  AutenticacionEstado build() => AutenticacionEstado(usuario: _usuario);
}

void main() {
  const usuario_becario = UsuarioModelo(
    id: 33,
    becario_id: 2,
    nombre: 'Daniel Davalos Quiñonez',
    correo: 'daniel@bumand.bo',
    rol: 'becario',
    ci: '9107373',
    token: 'token_prueba',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'token': 'token_prueba',
      'usuario_id': 33,
      'usuario_ci': '9107373',
    });
  });

  Widget construirApp({
    required http.Client cliente_mock,
    Future<ResultadoDescargaArchivo> Function(
      List<int> bytes,
      String nombre_archivo, {
      String? mime_type,
    })? guardar_mock,
    Future<bool> Function(String uri, String mime_type)? abrir_mock,
    Future<bool> Function(String uri, String nombre_archivo, String mime_type)?
        compartir_mock,
  }) {
    return ProviderScope(
      overrides: [
        autenticacion_proveedor.overrideWith(
          () => _AutenticacionF03Mock(usuario_becario),
        ),
        evaluacion_consolidada_proveedor.overrideWith(
          (ref) async => Resultado.exitoso(
            EvaluacionConsolidadaModelo.modeloVacio(
              becario_id: 2,
              periodo_id: 2,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: FormularioF03Dialogo(
            nombre_becario: 'Daniel Davalos Quiñonez',
            becario_id: 2,
            cliente_http: cliente_mock,
            guardar_archivo_descarga: guardar_mock,
            abrir_archivo_descarga: abrir_mock,
            compartir_archivo_descarga: compartir_mock,
          ),
        ),
      ),
    );
  }

  group('FormularioF03Dialogo — Auto-guardado, descarga real y aviso único', () {
    testWidgets(
      'Exportar PDF auto-guarda el F-03 en backend, guarda en Descargas/BUMAND, intenta abrir y muestra una sola tarjeta con Abrir PDF y Compartir',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final peticiones_post = <String>[];
        Map<String, dynamic>? cuerpo_guardado;
        String? uri_abierta_auto;
        String? uri_compartida;

        final cliente_mock = MockClient((solicitud) async {
          if (solicitud.method == 'GET' && solicitud.url.path == '/iglesias') {
            return http.Response(jsonEncode([]), 200);
          }
          if (solicitud.method == 'GET' &&
              solicitud.url.path == '/api/evaluaciones/f03/becario/2') {
            return http.Response(jsonEncode({'message': 'No encontrado'}), 404);
          }
          if (solicitud.method == 'POST' &&
              solicitud.url.path == '/api/evaluaciones/f03/becario/2') {
            peticiones_post.add(solicitud.url.path);
            cuerpo_guardado =
                jsonDecode(solicitud.body) as Map<String, dynamic>;
            return http.Response(jsonEncode({'id': 15, 'estado': 'en_revision_administracion'}), 201);
          }
          if (solicitud.method == 'POST' &&
              solicitud.url.path == '/api/pdf/evaluacion-f03') {
            peticiones_post.add(solicitud.url.path);
            return http.Response.bytes(
              utf8.encode('%PDF-1.7\nF03 oficial'),
              200,
              headers: {'content-type': 'application/pdf'},
            );
          }
          return http.Response('{}', 404);
        });

        await tester.pumpWidget(
          construirApp(
            cliente_mock: cliente_mock,
            guardar_mock: (bytes, nombre, {mime_type}) async =>
                ResultadoDescargaArchivo(
              exito: true,
              uri: 'content://media/external_primary/downloads/901',
              ruta_visible: 'Descargas/BUMAND/$nombre',
              nombre_archivo: nombre,
              mime_type: mime_type ?? 'application/pdf',
            ),
            abrir_mock: (uri, mime_type) async {
              uri_abierta_auto = uri;
              return true;
            },
            compartir_mock: (uri, nombre, mime_type) async {
              uri_compartida = uri;
              return true;
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Nombre completo').first,
          'Pr. Samuel Mamani',
        );
        await tester.pump();

        final boton_exportar = find.text('Exportar copia en PDF');
        await tester.scrollUntilVisible(
          boton_exportar,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(boton_exportar);
        await tester.pumpAndSettle();

        expect(
          peticiones_post,
          ['/api/evaluaciones/f03/becario/2', '/api/pdf/evaluacion-f03'],
        );
        expect(cuerpo_guardado?['pastor_nombre'], 'Pr. Samuel Mamani');
        expect(cuerpo_guardado?['declara_conforme'], isFalse);
        expect(cuerpo_guardado?['declara_aceptada'], isFalse);
        expect(
          uri_abierta_auto,
          'content://media/external_primary/downloads/901',
        );

        expect(find.byType(BannerAvisoModal), findsNothing);
        expect(
          find.text('Respuestas guardadas y PDF descargado'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Descargas/BUMAND/Formulario_F03_'),
          findsOneWidget,
        );
        expect(find.text('Abrir PDF'), findsOneWidget);
        expect(find.text('Compartir'), findsOneWidget);

        await tester.tap(find.text('Compartir'));
        await tester.pumpAndSettle();
        expect(
          uri_compartida,
          'content://media/external_primary/downloads/901',
        );
      },
    );

    testWidgets(
      'Si el auto-guardado falla, igual exporta el PDF e informa claramente que falta sincronizar',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final cliente_mock = MockClient((solicitud) async {
          if (solicitud.method == 'GET' && solicitud.url.path == '/iglesias') {
            return http.Response(jsonEncode([]), 200);
          }
          if (solicitud.method == 'GET' &&
              solicitud.url.path == '/api/evaluaciones/f03/becario/2') {
            return http.Response(jsonEncode({'message': 'No encontrado'}), 404);
          }
          if (solicitud.method == 'POST' &&
              solicitud.url.path == '/api/evaluaciones/f03/becario/2') {
            return http.Response(
              jsonEncode({'message': 'Base de datos temporalmente no disponible'}),
              503,
            );
          }
          if (solicitud.method == 'POST' &&
              solicitud.url.path == '/api/pdf/evaluacion-f03') {
            return http.Response.bytes(
              utf8.encode('%PDF-1.7\nF03 copia'),
              200,
              headers: {'content-type': 'application/pdf'},
            );
          }
          return http.Response('{}', 404);
        });

        await tester.pumpWidget(
          construirApp(
            cliente_mock: cliente_mock,
            guardar_mock: (bytes, nombre, {mime_type}) async =>
                ResultadoDescargaArchivo(
              exito: true,
              uri: 'content://media/external_primary/downloads/902',
              ruta_visible: 'Descargas/BUMAND/$nombre',
              nombre_archivo: nombre,
              mime_type: mime_type ?? 'application/pdf',
            ),
            abrir_mock: (uri, mime_type) async => false,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Nombre completo').first,
          'Pr. Samuel Mamani',
        );
        await tester.pump();

        final boton_exportar = find.text('Exportar copia en PDF');
        await tester.scrollUntilVisible(
          boton_exportar,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(boton_exportar);
        await tester.pumpAndSettle();

        expect(
          find.text('PDF guardado · Falta sincronizar con el servidor'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Base de datos temporalmente no disponible'),
          findsOneWidget,
        );
        expect(find.text('Abrir PDF'), findsOneWidget);
        expect(find.text('Compartir'), findsOneWidget);
        expect(find.byType(BannerAvisoModal), findsNothing);
      },
    );

    testWidgets(
      'Error de validación renderiza un único BannerAvisoModal sin duplicados',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final cliente_mock = MockClient((solicitud) async {
          if (solicitud.method == 'GET' && solicitud.url.path == '/iglesias') {
            return http.Response(jsonEncode([]), 200);
          }
          return http.Response('{}', 404);
        });

        await tester.pumpWidget(construirApp(cliente_mock: cliente_mock));
        await tester.pumpAndSettle();

        final boton_enviar = find.text('Enviar Formulario a Recepción');
        await tester.scrollUntilVisible(
          boton_enviar,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(boton_enviar);
        await tester.pumpAndSettle();

        expect(find.byType(BannerAvisoModal), findsOneWidget);
        expect(
          find.text('Completa el nombre y correo del pastor antes de enviar.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Enviar Formulario a Recepción envía POST /api/evaluaciones/f03/becario/2 con las claves exactas y cierra el modal',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String? ruta_post;
        Map<String, dynamic>? cuerpo_enviado;

        final cliente_mock = MockClient((solicitud) async {
          if (solicitud.method == 'GET' && solicitud.url.path == '/iglesias') {
            return http.Response(jsonEncode([]), 200);
          }
          if (solicitud.method == 'GET' &&
              solicitud.url.path == '/api/evaluaciones/f03/becario/2') {
            return http.Response(jsonEncode({'message': 'No encontrado'}), 404);
          }
          if (solicitud.method == 'POST' &&
              solicitud.url.path == '/api/evaluaciones/f03/becario/2') {
            ruta_post = solicitud.url.path;
            cuerpo_enviado = jsonDecode(solicitud.body) as Map<String, dynamic>;
            return http.Response(jsonEncode({'id': 20, 'estado': 'en_revision_administracion'}), 201);
          }
          return http.Response('{}', 404);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              autenticacion_proveedor.overrideWith(
                () => _AutenticacionF03Mock(usuario_becario),
              ),
              evaluacion_consolidada_proveedor.overrideWith(
                (ref) async => Resultado.exitoso(
                  EvaluacionConsolidadaModelo.modeloVacio(
                    becario_id: 2,
                    periodo_id: 2,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => FormularioF03Dialogo(
                          nombre_becario: 'Daniel Davalos Quiñonez',
                          becario_id: 2,
                          cliente_http: cliente_mock,
                        ),
                      );
                    },
                    child: const Text('Abrir F03'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir F03'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Nombre completo').first,
          'Pr. Samuel Mamani',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'pastor@correo.com'),
          'pastor@iglesia.bo',
        );
        await tester.pump();

        final casilla_veridico = find.byType(CheckboxListTile);
        await tester.scrollUntilVisible(
          casilla_veridico,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(casilla_veridico);
        await tester.pump();

        final boton_enviar = find.text('Enviar Formulario a Recepción');
        await tester.scrollUntilVisible(
          boton_enviar,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(boton_enviar);
        await tester.pumpAndSettle();

        expect(ruta_post, '/api/evaluaciones/f03/becario/2');
        expect(cuerpo_enviado?['pastor_nombre'], 'Pr. Samuel Mamani');
        expect(cuerpo_enviado?['pastor_correo'], 'pastor@iglesia.bo');
        expect(cuerpo_enviado?['declara_conforme'], isTrue);
        expect(cuerpo_enviado?['declara_aceptada'], isTrue);
        expect(find.byType(FormularioF03Dialogo), findsNothing);

        await tester.pump(const Duration(seconds: 4));
      },
    );
  });
}

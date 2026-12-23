import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bumand_movil/nucleo/utilidades/resultado.dart';
import 'package:bumand_movil/modulos/asistencia/pantallas/asistencia-pantalla.dart';
import 'package:bumand_movil/modulos/asistencia/proveedores/asistencia-proveedor.dart';
import 'package:bumand_movil/modulos/asistencia/repositorios/asistencia-repositorio.dart';
import 'package:bumand_movil/modulos/eventos/modelos/evento.dart';
import 'package:bumand_movil/modulos/eventos/servicios/eventos-servicio.dart';

Position _crearPosicionPrueba(double lat, double lng, {double accuracy = 10.0}) {
  return Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime.now(),
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

class _RepositorioAsistenciaFalso extends AsistenciaRepositorio {
  Position posicion_actual;
  final StreamController<Position> controlador_flujo =
      StreamController<Position>.broadcast();
  int lecturas_gps = 0;
  Position? ultima_posicion_enviada;
  int? ultimo_lugar_ingreso_id;
  String? ultimo_bloque_ingreso;
  int? ultimo_lugar_salida_id;
  String? ultimo_bloque_salida;
  List<Map<String, dynamic>> sedes_disponibles;
  Map<String, dynamic>? perfil_servidor;

  _RepositorioAsistenciaFalso(
    this.posicion_actual, {
    this.sedes_disponibles = const [],
    this.perfil_servidor,
  });

  @override
  Future<Resultado<Map<String, dynamic>>> obtenerPerfil() async {
    if (perfil_servidor != null) {
      return Resultado.exitoso(perfil_servidor!);
    }
    return Resultado.fallido('offline');
  }

  @override
  Future<Resultado<List<Map<String, dynamic>>>> obtenerLugaresPractica() async {
    return Resultado.exitoso(
      sedes_disponibles
          .map((s) => AsistenciaRepositorio.normalizarLugarPractica(s))
          .toList(),
    );
  }

  @override
  Future<Position> obtenerPosicionActual({
    Duration limite_tiempo = const Duration(seconds: 8),
  }) async {
    lecturas_gps++;
    return posicion_actual;
  }

  @override
  Future<Stream<Position>?> iniciarFlujoPosicion() async {
    return controlador_flujo.stream;
  }

  @override
  Future<Resultado<List<Map<String, dynamic>>>> obtenerHistorial({
    bool es_mentor = false,
    bool es_admin = false,
    int? usuario_id,
  }) async {
    return Resultado.exitoso(<Map<String, dynamic>>[]);
  }

  @override
  Future<Resultado<String>> registrarIngreso(
    String tipo,
    Position posicion, {
    int? evento_id,
    int? lugar_practica_id,
    String? bloque,
  }) async {
    ultima_posicion_enviada = posicion;
    ultimo_lugar_ingreso_id = lugar_practica_id;
    ultimo_bloque_ingreso = bloque;
    return Resultado.exitoso('Ingreso registrado');
  }

  @override
  Future<Resultado<String>> registrarSalida(
    String tipo,
    Position posicion, {
    int? evento_id,
    int? lugar_practica_id,
    String? bloque,
  }) async {
    ultima_posicion_enviada = posicion;
    ultimo_lugar_salida_id = lugar_practica_id;
    ultimo_bloque_salida = bloque;
    return Resultado.exitoso('Salida registrada');
  }

  void cerrar() {
    controlador_flujo.close();
  }
}

class _EventosServicioFalso extends EventosServicio {
  final List<Evento> lista;
  _EventosServicioFalso(this.lista);

  @override
  Future<Resultado<List<Evento>>> obtenerEventos() async {
    return Resultado.exitoso(lista);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AsistenciaPantalla Pruebas de Widget', () {
    testWidgets('Renderiza radar geocerca y componentes de asistencia', (
      WidgetTester probador,
    ) async {
      probador.view.physicalSize = const Size(1080, 2400);
      probador.view.devicePixelRatio = 1.0;
      addTearDown(() {
        probador.view.resetPhysicalSize();
        probador.view.resetDevicePixelRatio();
      });

      await probador.pumpWidget(
        ProviderScope(
          overrides: [
            perfil_proveedor.overrideWith((ref) async => Resultado.exitoso({
                  'nombre': 'Valeria Ramos',
                  'lugarPractica': {
                    'nombre': 'Oficina Central Diaconía',
                    'latitud': -16.5000,
                    'longitud': -68.1500,
                    'radio_tolerancia_m': 100,
                  },
                })),
            historial_asistencia_proveedor.overrideWith(
              (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
            ),
          ],
          child: const MaterialApp(
            home: AsistenciaPantalla(),
          ),
        ),
      );

      await probador.pump();

      expect(find.text('Registro de asistencia'), findsOneWidget);
      expect(find.text('Verificación por geolocalización'), findsOneWidget);
      expect(find.text('Oficina Central Diaconía'), findsOneWidget);

      expect(find.byIcon(Icons.refresh_rounded), findsNothing);

      expect(find.text('Marcar ingreso'), findsOneWidget);
      expect(find.text('Marcar salida'), findsOneWidget);

      expect(find.textContaining('«Todo lo puedo en Cristo que me fortalece»'), findsNothing);
      expect(find.textContaining('Filipenses 4:13'), findsNothing);
    });

    testWidgets('Verifica que modo supervisor no aparece en móvil y renderiza los 3 pilares', (
      WidgetTester probador,
    ) async {
      probador.view.physicalSize = const Size(1080, 2400);
      probador.view.devicePixelRatio = 1.0;
      addTearDown(() {
        probador.view.resetPhysicalSize();
        probador.view.resetDevicePixelRatio();
      });

      await probador.pumpWidget(
        ProviderScope(
          overrides: [
            perfil_proveedor.overrideWith((ref) async => Resultado.exitoso({
                  'nombre': 'Valeria Ramos',
                  'lugarPractica': {
                    'nombre': 'Oficina Central Diaconía',
                    'latitud': -16.5000,
                    'longitud': -68.1500,
                    'radio_tolerancia_m': 100,
                  },
                })),
            historial_asistencia_proveedor.overrideWith(
              (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
            ),
          ],
          child: const MaterialApp(
            home: AsistenciaPantalla(),
          ),
        ),
      );

      await probador.pump();

      expect(find.byIcon(Icons.checklist_rtl_rounded), findsNothing);
      expect(find.text('Llamada de Lista Rápida'), findsNothing);
      expect(find.text('Confirmar sala'), findsNothing);

      expect(find.text('Prácticas'), findsOneWidget);
      expect(find.text('Escuela de Líderes'), findsOneWidget);
      expect(find.text('Servicio'), findsOneWidget);
    });

    testWidgets('Boton de incidencia despliega directamente formulario de solicitud con subida de archivo', (
      WidgetTester probador,
    ) async {
      probador.view.physicalSize = const Size(1080, 2400);
      probador.view.devicePixelRatio = 1.0;
      addTearDown(() {
        probador.view.resetPhysicalSize();
        probador.view.resetDevicePixelRatio();
      });

      await probador.pumpWidget(
        ProviderScope(
          overrides: [
            perfil_proveedor.overrideWith((ref) async => Resultado.exitoso({
                  'nombre': 'Valeria Ramos',
                  'lugarPractica': {
                    'nombre': 'Oficina Central Diaconía',
                    'latitud': -16.5000,
                    'longitud': -68.1500,
                    'radio_tolerancia_m': 100,
                  },
                })),
            historial_asistencia_proveedor.overrideWith(
              (ref) async => Resultado.exitoso(<Map<String, dynamic>>[]),
            ),
          ],
          child: const MaterialApp(
            home: AsistenciaPantalla(),
          ),
        ),
      );

      await probador.pump();

      final boton_incidencia = find.text('¿Incidencia o retraso? Solicitar Permiso / Justificación');
      expect(boton_incidencia, findsOneWidget);

      await probador.tap(boton_incidencia);
      await probador.pump(const Duration(milliseconds: 600));

      expect(find.text('Registrar Permiso / Justificación'), findsOneWidget);
      expect(find.text('Adjuntar receta o certificado médico'), findsOneWidget);
      expect(find.text('Radicar Permiso / Justificación'), findsOneWidget);
    });
  });

  group('AsistenciaPantalla Detección GPS Automática y Pestañas (Req 8C)', () {
    testWidgets(
      'Stream GPS actualiza geocerca con radio efectivo, ciclo resumed reescanea y Marcar ingreso refresca si estaba fuera de rango',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        // Arranca fuera de rango (~1.1 km al sur), radio 60 -> base 80 + accuracy 50 = 130 m
        final repo_falso = _RepositorioAsistenciaFalso(
          _crearPosicionPrueba(-16.5100, -68.1500, accuracy: 50.0),
        );
        addTearDown(repo_falso.cerrar);

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              asistencia_repositorio_proveedor.overrideWithValue(repo_falso),
              eventos_servicio_proveedor.overrideWithValue(
                _EventosServicioFalso(const []),
              ),
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({
                  'nombre': 'Valeria Ramos',
                  'lugarPractica': {
                    'id': 1,
                    'nombre': 'Oficina Central Diaconía',
                    'latitud': -16.5000,
                    'longitud': -68.1500,
                    'radio_tolerancia_m': 60,
                  },
                }),
              ),
            ],
            child: const MaterialApp(
              home: AsistenciaPantalla(),
            ),
          ),
        );

        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));

        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(find.textContaining('Fuera de rango ('), findsOneWidget);
        expect(find.textContaining('/ 130 m)'), findsOneWidget);
        final lecturas_iniciales = repo_falso.lecturas_gps;

        // 1. El stream GPS emite coordenadas dentro de rango -> actualiza UI automáticamente
        repo_falso.controlador_flujo.add(
          _crearPosicionPrueba(-16.5001, -68.1500, accuracy: 50.0),
        );
        await probador.pump();
        expect(find.textContaining('En rango ('), findsOneWidget);
        expect(find.textContaining('/ 130 m)'), findsOneWidget);

        // 2. Ciclo AppLifecycleState.resumed reescanea automáticamente
        probador.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(repo_falso.lecturas_gps, greaterThan(lecturas_iniciales));

        // 3. Si el stream marca fuera de rango y el usuario toca Marcar ingreso,
        // obtiene lectura fresca antes de validar/enviar al backend
        repo_falso.controlador_flujo.add(
          _crearPosicionPrueba(-16.5200, -68.1500, accuracy: 50.0),
        );
        await probador.pump();
        expect(find.textContaining('Fuera de rango ('), findsOneWidget);

        final posicion_fresca = _crearPosicionPrueba(-16.5000, -68.1500, accuracy: 10.0);
        repo_falso.posicion_actual = posicion_fresca;
        final lecturas_antes_marcar = repo_falso.lecturas_gps;

        await probador.tap(find.text('Marcar ingreso'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));

        expect(repo_falso.lecturas_gps, greaterThan(lecturas_antes_marcar));
        expect(repo_falso.ultima_posicion_enviada?.latitude, closeTo(-16.5000, 0.0001));
      },
    );

    testWidgets(
      'Al volver de Servicio a Prácticas no queda pegado el evento de Servicio',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        final repo_falso = _RepositorioAsistenciaFalso(
          _crearPosicionPrueba(-16.5000, -68.1500),
        );
        addTearDown(repo_falso.cerrar);

        const evento_servicio = Evento(
          id: 77,
          titulo: 'Brigada Solidaria El Alto',
          descripcion: 'Servicio comunitario',
          tipo_evento: 'servicio_diaconal',
          fecha: '2026-11-29',
          hora_inicio: '08:00',
          hora_fin: '12:00',
          latitud: -16.5100,
          longitud: -68.1600,
          radio_tolerancia_m: 150,
          direccion_referencia: 'Plaza Libertad',
          estado: 'en_curso',
        );

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              asistencia_repositorio_proveedor.overrideWithValue(repo_falso),
              eventos_servicio_proveedor.overrideWithValue(
                _EventosServicioFalso(const [evento_servicio]),
              ),
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({
                  'nombre': 'Valeria Ramos',
                  'lugarPractica': {
                    'id': 1,
                    'nombre': 'Oficina Central Diaconía',
                    'latitud': -16.5000,
                    'longitud': -68.1500,
                    'radio_tolerancia_m': 80,
                  },
                }),
              ),
            ],
            child: const MaterialApp(
              home: AsistenciaPantalla(),
            ),
          ),
        );

        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(find.text('Oficina Central Diaconía'), findsOneWidget);

        await probador.tap(find.text('Servicio'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(find.text('Brigada Solidaria El Alto'), findsOneWidget);

        await probador.tap(find.text('Prácticas'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(find.text('Oficina Central Diaconía'), findsOneWidget);
        expect(find.text('Brigada Solidaria El Alto'), findsNothing);
      },
    );
  });

  group('AsistenciaPantalla Cambio de Sede, Persistencia Diaria y Sincronización', () {
    testWidgets(
      'Selector ordena agencias por cercanía, busca, persiste sede del día y envía lugar_practica_id + bloque en Ingreso y Salida',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        final sedes = [
          {
            'id': 1,
            'nombre': 'Oficina Central Diaconía',
            'direccion': 'Av. 6 de Marzo',
            'latitud': -16.5200,
            'longitud': -68.1700,
            'radio_tolerancia_m': 50,
            'bloques': ['Bloque Central'],
          },
          {
            'id': 2,
            'nombre': 'Agencias Rotativas',
            'direccion': 'Sucursales La Paz y El Alto',
            'latitud': -16.5000,
            'longitud': -68.1700,
            'radio_tolerancia_m': 150,
            'bloques': '["Agencia Rotativa"]',
          },
          {
            'id': 13,
            'nombre': 'AGENCIA OBRAJES',
            'direccion': 'Av. Hernando Siles Calle 14',
            'latitud': -16.5310,
            'longitud': -68.1100,
            'radio_tolerancia_m': 60,
            'bloques': ['Bloque Obrajes'],
          },
        ];

        // GPS justo en Obrajes (id=13)
        final repo_falso = _RepositorioAsistenciaFalso(
          _crearPosicionPrueba(-16.5311, -68.1100, accuracy: 20.0),
          sedes_disponibles: sedes,
          perfil_servidor: {
            'nombre': 'Gustavo Ariel Condori',
            'lugarPractica': sedes.first,
          },
        );
        addTearDown(repo_falso.cerrar);

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              asistencia_repositorio_proveedor.overrideWithValue(repo_falso),
              eventos_servicio_proveedor.overrideWithValue(
                _EventosServicioFalso(const []),
              ),
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({
                  'nombre': 'Gustavo Ariel Condori',
                  'lugarPractica': sedes.first,
                }),
              ),
            ],
            child: const MaterialApp(
              home: AsistenciaPantalla(),
            ),
          ),
        );

        await probador.pump();
        await probador.pump(const Duration(milliseconds: 100));

        // Abre selector de agencias
        await probador.tap(find.text('Cambiar'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 400));

        expect(find.text('Cambiar de sede'), findsOneWidget);
        // Bloque serializado de id=2 normalizado sin corchetes ni comillas
        expect(find.text('Agencia Rotativa'), findsOneWidget);
        // Agencia Obrajes está en rango y aparece destacada con badge En rango
        expect(find.textContaining('En rango ·'), findsOneWidget);

        // Verifica ordenamiento por cercanía: AGENCIA OBRAJES aparece antes que Oficina Central Diaconía
        final sheet = find.byType(BottomSheet);
        final y_obrajes = probador
            .getTopLeft(
              find.descendant(of: sheet, matching: find.text('AGENCIA OBRAJES')),
            )
            .dy;
        final y_central = probador
            .getTopLeft(
              find.descendant(
                of: sheet,
                matching: find.text('Oficina Central Diaconía'),
              ),
            )
            .dy;
        expect(y_obrajes, lessThan(y_central));

        // Filtrar con buscador dentro del modal
        await probador.enterText(find.byType(TextField), 'Obrajes');
        await probador.pump();
        expect(
          find.descendant(of: sheet, matching: find.text('AGENCIA OBRAJES')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('Oficina Central Diaconía'),
          ),
          findsNothing,
        );

        // Seleccionar AGENCIA OBRAJES
        await probador.tap(
          find.descendant(of: sheet, matching: find.text('AGENCIA OBRAJES')),
        );
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 400));

        // Verifica persistencia en SharedPreferences para hoy (zona Bolivia)
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt('asistencia_sede_temporal_id'), equals(13));
        expect(
          prefs.getString('asistencia_sede_temporal_fecha'),
          equals(AsistenciaRepositorio.obtenerFechaHoyBoliviaIso()),
        );

        // Verifica que radar ahora muestra AGENCIA OBRAJES y En rango
        expect(find.text('AGENCIA OBRAJES'), findsOneWidget);
        expect(find.textContaining('En rango ('), findsOneWidget);

        // Marca ingreso y salida y verifica envío explícito de lugar_practica_id=13 y bloque='Bloque Obrajes'
        await probador.tap(find.text('Marcar ingreso'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(repo_falso.ultimo_lugar_ingreso_id, equals(13));
        expect(repo_falso.ultimo_bloque_ingreso, equals('Bloque Obrajes'));

        await probador.tap(find.text('Marcar salida'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(repo_falso.ultimo_lugar_salida_id, equals(13));
        expect(repo_falso.ultimo_bloque_salida, equals('Bloque Obrajes'));

        // Reabre selector y usa "Volver a mi sede asignada"
        await probador.tap(find.text('Cambiar'));
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 400));
        final boton_volver = find.textContaining('Volver a mi sede asignada');
        expect(boton_volver, findsOneWidget);
        await probador.tap(boton_volver);
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 400));

        expect(prefs.getInt('asistencia_sede_temporal_id'), isNull);
        expect(find.text('Oficina Central Diaconía'), findsOneWidget);
      },
    );

    testWidgets(
      'Si la sede temporal guardada es de ayer, revierte automáticamente a la sede oficial actualizada del backend',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({
          'asistencia_sede_temporal_id': 13,
          'asistencia_sede_temporal_fecha': '2020-01-01',
        });

        final sede_nueva_admin = {
          'id': 10,
          'nombre': 'AGENCIA VILLA BOLIVAR',
          'direccion': 'Av. Franco Valle',
          'latitud': -16.5100,
          'longitud': -68.1600,
          'radio_tolerancia_m': 60,
          'bloques': ['Villa Bolivar'],
        };

        final repo_falso = _RepositorioAsistenciaFalso(
          _crearPosicionPrueba(-16.5100, -68.1600, accuracy: 15.0),
          sedes_disponibles: [
            sede_nueva_admin,
            {
              'id': 13,
              'nombre': 'AGENCIA OBRAJES',
              'direccion': 'Calle 14',
              'latitud': -16.5310,
              'longitud': -68.1100,
              'radio_tolerancia_m': 60,
            },
          ],
          // El backend ya refleja el cambio de sede hecho por el admin desde la web
          perfil_servidor: {
            'nombre': 'José Marcos Suñagua',
            'lugarPractica': sede_nueva_admin,
          },
        );
        addTearDown(repo_falso.cerrar);

        await probador.pumpWidget(
          ProviderScope(
            overrides: [
              asistencia_repositorio_proveedor.overrideWithValue(repo_falso),
              eventos_servicio_proveedor.overrideWithValue(
                _EventosServicioFalso(const []),
              ),
              // Caché vieja del proveedor tenía Oficina Central (#1)
              perfil_proveedor.overrideWith(
                (ref) async => Resultado.exitoso({
                  'nombre': 'José Marcos Suñagua',
                  'lugarPractica': {
                    'id': 1,
                    'nombre': 'Oficina Central Diaconía',
                    'latitud': -16.5000,
                    'longitud': -68.1500,
                    'radio_tolerancia_m': 50,
                  },
                }),
              ),
            ],
            child: const MaterialApp(
              home: AsistenciaPantalla(),
            ),
          ),
        );

        await probador.pump();
        await probador.pump(const Duration(milliseconds: 100));

        // Sede vencida de ayer fue limpiada y se refleja la nueva sede asignada por el admin sin cerrar sesión
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt('asistencia_sede_temporal_id'), isNull);
        expect(find.text('AGENCIA VILLA BOLIVAR'), findsOneWidget);
      },
    );
  });
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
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

  _RepositorioAsistenciaFalso(this.posicion_actual);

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
  }) async {
    ultima_posicion_enviada = posicion;
    return Resultado.exitoso('Ingreso registrado');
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

      // Verificación de Cita Bíblica (removida)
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

      // No debe existir el modo supervisor ni llamada de lista rápida en móvil
      expect(find.byIcon(Icons.checklist_rtl_rounded), findsNothing);
      expect(find.text('Llamada de Lista Rápida'), findsNothing);
      expect(find.text('Confirmar sala'), findsNothing);

      // Debe mostrar los tres pilares institucionales como pestañas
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

      // Debe existir el botón directo y el acceso al historial
      final boton_incidencia = find.text('¿Incidencia o retraso? Solicitar Permiso / Justificación');
      expect(boton_incidencia, findsOneWidget);
      expect(find.text('Ver historial de permisos solicitados'), findsOneWidget);

      // Tocar el botón debe desplegar directamente el formulario
      await probador.tap(boton_incidencia);
      await probador.pump(const Duration(milliseconds: 600));

      // Debe desplegar el modal de solicitud con prueba justificable
      expect(find.text('Permisos y Justificaciones'), findsOneWidget);
      expect(find.text('Prueba Justificable (Obligatoria)'), findsOneWidget);
      expect(find.text('Enviar Permiso / Justificación'), findsOneWidget);
    });
  });

  group('AsistenciaPantalla Detección GPS Automática y Pestañas (Req 8C)', () {
    testWidgets(
      'Stream GPS actualiza geocerca sin botón manual, ciclo resumed reescanea y Marcar ingreso refresca si estaba fuera de rango',
      (WidgetTester probador) async {
        probador.view.physicalSize = const Size(1080, 2400);
        probador.view.devicePixelRatio = 1.0;
        addTearDown(() {
          probador.view.resetPhysicalSize();
          probador.view.resetDevicePixelRatio();
        });

        // Arranca fuera de rango (~1.1 km al sur)
        final repo_falso = _RepositorioAsistenciaFalso(
          _crearPosicionPrueba(-16.5100, -68.1500),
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
                    'radio_tolerancia_m': 150,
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

        // Sin botón manual de refresco
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(find.textContaining('Fuera del radio permitido'), findsOneWidget);
        final lecturas_iniciales = repo_falso.lecturas_gps;

        // 1. El stream GPS emite coordenadas dentro de rango -> actualiza UI automáticamente
        repo_falso.controlador_flujo.add(
          _crearPosicionPrueba(-16.5001, -68.1500),
        );
        await probador.pump();
        expect(find.textContaining('Dentro del radio permitido'), findsOneWidget);

        // 2. Ciclo AppLifecycleState.resumed reescanea automáticamente
        probador.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await probador.pump();
        await probador.pump(const Duration(milliseconds: 50));
        expect(repo_falso.lecturas_gps, greaterThan(lecturas_iniciales));

        // 3. Si el stream marca fuera de rango y el usuario toca Marcar ingreso,
        // obtiene lectura fresca antes de validar/enviar al backend
        repo_falso.controlador_flujo.add(
          _crearPosicionPrueba(-16.5200, -68.1500),
        );
        await probador.pump();
        expect(find.textContaining('Fuera del radio permitido'), findsOneWidget);

        // Ahora el GPS real responde dentro de la geocerca al pedir lectura fresca
        final posicion_fresca = _crearPosicionPrueba(-16.5000, -68.1500);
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
                    'radio_tolerancia_m': 150,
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
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bumand_movil/nucleo/utilidades/resultado.dart';
import 'package:bumand_movil/modulos/asistencia/proveedores/asistencia-proveedor.dart';
import 'package:bumand_movil/modulos/asistencia/repositorios/asistencia-repositorio.dart';
import 'package:bumand_movil/modulos/autenticacion/modelos/usuario-modelo.dart';
import 'package:bumand_movil/modulos/autenticacion/proveedores/autenticacion-proveedor.dart';
import 'package:bumand_movil/modulos/autenticacion/repositorios/autenticacion-repositorio.dart';
import 'package:bumand_movil/modulos/eventos/modelos/evento.dart';
import 'package:bumand_movil/modulos/eventos/servicios/eventos-servicio.dart';
import 'package:bumand_movil/modulos/notificaciones/modelos/recordatorio-programado-modelo.dart';
import 'package:bumand_movil/modulos/notificaciones/proveedores/recordatorios-proveedor.dart';
import 'package:bumand_movil/modulos/notificaciones/servicios/recordatorios-locales-servicio.dart';
import 'package:bumand_movil/modulos/pasajes/modelos/solicitud-pasaje-modelo.dart';
import 'package:bumand_movil/modulos/pasajes/proveedores/pasajes-proveedor.dart';
import 'package:bumand_movil/modulos/pasajes/repositorios/pasajes-repositorio.dart';

class _AdaptadorControlado implements AdaptadorNotificacionesLocales {
  final Map<int, RecordatorioProgramadoModelo> activas = {};
  bool permisos_solicitados = false;
  int llamadas_inicializar = 0;

  @override
  Future<void> inicializar({bool solicitar_permisos = false}) async {
    llamadas_inicializar++;
    if (solicitar_permisos) {
      permisos_solicitados = true;
    }
  }

  @override
  Future<void> programar(RecordatorioProgramadoModelo recordatorio) async {
    activas[recordatorio.id] = recordatorio;
  }

  @override
  Future<void> cancelar(int id) async {
    activas.remove(id);
  }

  @override
  Future<List<int>> obtenerIdsPendientes() async => activas.keys.toList();
}

class _AsistenciaRepoControlado extends AsistenciaRepositorio {
  Completer<Resultado<Map<String, dynamic>>>? compuerta_perfil;
  List<Map<String, dynamic>> historial_simulado = const [];
  int llamadas_historial = 0;

  @override
  Future<Resultado<Map<String, dynamic>>> obtenerPerfil() async {
    if (compuerta_perfil != null && !compuerta_perfil!.isCompleted) {
      return compuerta_perfil!.future;
    }
    return Resultado.exitoso({
      'horario_semanal': {
        'lunes': '08:00 - 12:00',
        'martes': '08:00 - 12:00',
        'miercoles': '08:00 - 12:00',
        'jueves': '08:00 - 12:00',
        'viernes': '08:00 - 12:00',
      },
      'modalidad_pasajes': 'ida_y_vuelta',
    });
  }

  @override
  Future<Resultado<List<Map<String, dynamic>>>> obtenerHistorial({
    bool es_mentor = false,
    bool es_admin = false,
    int? usuario_id,
  }) async {
    llamadas_historial++;
    return Resultado.exitoso(historial_simulado);
  }
}

class _PasajesRepoControlado extends PasajesRepositorio {
  @override
  Future<ResultadoPasaje<List<SolicitudPasajeModelo>>> listarSolicitudesPorRol({
    required String rol,
    int? usuario_id,
  }) async {
    return ResultadoPasaje.exitoso(const []);
  }
}

class _EventosServicioControlado extends EventosServicio {
  @override
  Future<Resultado<List<Evento>>> obtenerEventos() async {
    return Resultado.exitoso(const []);
  }
}

class _AuthRepoControlado extends AutenticacionRepositorio {
  UsuarioModelo? sesion_persistida;

  @override
  Future<UsuarioModelo?> obtenerSesionActual() async => sesion_persistida;

  @override
  Future<void> actualizarHorarioSesion({
    Map<String, String>? horario_semanal,
    List<HorarioApoyoSesion>? horarios_apoyo,
    String? modalidad_pasajes,
    Map<String, dynamic>? configuracion_pasajes_actividades,
  }) async {}

  @override
  Future<void> cerrarSesion() async {
    sesion_persistida = null;
  }
}

void main() {
  group('SincronizadorRecordatoriosNotificador Concurrencia y Permisos', () {
    const becario = UsuarioModelo(
      id: 40,
      becario_id: 21,
      nombre: 'Becario Pruebas',
      correo: 'becario@bumand.bo',
      rol: 'becario',
      token: 'tok-prueba',
      horario_semanal: {
        'lunes': '08:00 - 12:00',
        'martes': '08:00 - 12:00',
        'miercoles': '08:00 - 12:00',
        'jueves': '08:00 - 12:00',
        'viernes': '08:00 - 12:00',
      },
    );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('cierre de sesión en vuelo aborta sincronización pendiente sin programar alertas', () async {
      final adaptador = _AdaptadorControlado();
      final servicio = RecordatoriosLocalesServicio(adaptador: adaptador);
      final compuerta = Completer<Resultado<Map<String, dynamic>>>();
      final repo_asistencia = _AsistenciaRepoControlado()
        ..compuerta_perfil = compuerta;
      final repo_auth = _AuthRepoControlado()..sesion_persistida = becario;

      final contenedor = ProviderContainer(
        overrides: [
          recordatorios_locales_servicio_proveedor.overrideWithValue(servicio),
          asistencia_repositorio_proveedor.overrideWithValue(repo_asistencia),
          pasajes_repositorio_proveedor
              .overrideWithValue(_PasajesRepoControlado()),
          eventos_servicio_proveedor
              .overrideWithValue(_EventosServicioControlado()),
          autenticacion_repositorio_proveedor.overrideWithValue(repo_auth),
        ],
      );
      addTearDown(contenedor.dispose);

      contenedor.read(autenticacion_proveedor.notifier).state =
          const AutenticacionEstado(usuario: becario);

      final futuro_sync = contenedor
          .read(sincronizador_recordatorios_proveedor.notifier)
          .sincronizar();

      await Future<void>.delayed(const Duration(milliseconds: 10));

      await contenedor
          .read(sincronizador_recordatorios_proveedor.notifier)
          .cancelarAlCerrarSesion();

      compuerta.complete(
        Resultado.exitoso({
          'horario_semanal': {'lunes': '08:00 - 12:00'},
          'modalidad_pasajes': 'ida_y_vuelta',
        }),
      );

      final resultado = await futuro_sync;

      expect(resultado, isEmpty);
      expect(adaptador.activas, isEmpty);
      expect(contenedor.read(sincronizador_recordatorios_proveedor), isEmpty);
    });

    test('encola una segunda sincronización concurrente para no descartar cambios de asistencia/pasajes', () async {
      final adaptador = _AdaptadorControlado();
      final servicio = RecordatoriosLocalesServicio(adaptador: adaptador);
      final compuerta = Completer<Resultado<Map<String, dynamic>>>();
      final repo_asistencia = _AsistenciaRepoControlado()
        ..compuerta_perfil = compuerta;
      final repo_auth = _AuthRepoControlado()..sesion_persistida = becario;

      final contenedor = ProviderContainer(
        overrides: [
          recordatorios_locales_servicio_proveedor.overrideWithValue(servicio),
          asistencia_repositorio_proveedor.overrideWithValue(repo_asistencia),
          pasajes_repositorio_proveedor
              .overrideWithValue(_PasajesRepoControlado()),
          eventos_servicio_proveedor
              .overrideWithValue(_EventosServicioControlado()),
          autenticacion_repositorio_proveedor.overrideWithValue(repo_auth),
        ],
      );
      addTearDown(contenedor.dispose);

      contenedor.read(autenticacion_proveedor.notifier).state =
          const AutenticacionEstado(usuario: becario);

      final sync_uno = contenedor
          .read(sincronizador_recordatorios_proveedor.notifier)
          .sincronizar();

      await Future<void>.delayed(const Duration(milliseconds: 10));

      // Segunda llamada mientras la primera está en vuelo
      await contenedor
          .read(sincronizador_recordatorios_proveedor.notifier)
          .sincronizar(solicitar_permisos: true);

      compuerta.complete(
        Resultado.exitoso({
          'horario_semanal': {'lunes': '08:00 - 12:00'},
          'modalidad_pasajes': 'ida_y_vuelta',
        }),
      );

      await sync_uno;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(repo_asistencia.llamadas_historial, greaterThanOrEqualTo(2));
      expect(adaptador.permisos_solicitados, isTrue);
      expect(adaptador.activas, isNotEmpty);
    });

    test('verificarSesionExistente solicita permisos de notificaciones para becarios restaurados', () async {
      final adaptador = _AdaptadorControlado();
      final servicio = RecordatoriosLocalesServicio(adaptador: adaptador);
      final repo_asistencia = _AsistenciaRepoControlado();
      final repo_auth = _AuthRepoControlado()..sesion_persistida = becario;

      final contenedor = ProviderContainer(
        overrides: [
          recordatorios_locales_servicio_proveedor.overrideWithValue(servicio),
          asistencia_repositorio_proveedor.overrideWithValue(repo_asistencia),
          pasajes_repositorio_proveedor
              .overrideWithValue(_PasajesRepoControlado()),
          eventos_servicio_proveedor
              .overrideWithValue(_EventosServicioControlado()),
          autenticacion_repositorio_proveedor.overrideWithValue(repo_auth),
        ],
      );
      addTearDown(contenedor.dispose);

      await contenedor
          .read(autenticacion_proveedor.notifier)
          .verificarSesionExistente();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(adaptador.permisos_solicitados, isTrue);
      expect(adaptador.activas, isNotEmpty);
    });
  });
}

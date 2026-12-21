import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../asistencia/proveedores/asistencia-proveedor.dart';
import '../../autenticacion/modelos/usuario-modelo.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../../eventos/modelos/evento.dart';
import '../../eventos/servicios/eventos-servicio.dart';
import '../../pasajes/modelos/solicitud-pasaje-modelo.dart';
import '../../pasajes/proveedores/pasajes-proveedor.dart';
import '../modelos/recordatorio-programado-modelo.dart';
import '../servicios/calculador-recordatorios-servicio.dart';
import '../servicios/recordatorios-locales-servicio.dart';

final recordatorios_locales_servicio_proveedor =
    Provider<RecordatoriosLocalesServicio>((ref) {
  return RecordatoriosLocalesServicio();
});

class SincronizadorRecordatoriosNotificador
    extends Notifier<List<RecordatorioProgramadoModelo>> {
  bool _sincronizando = false;
  bool _dispuesto = false;
  int _generacion = 0;
  bool _resincronizacion_pendiente = false;
  bool _solicitar_permisos_pendiente = false;
  bool _consultar_servidor_pendiente = false;

  RecordatoriosLocalesServicio get _servicio =>
      ref.read(recordatorios_locales_servicio_proveedor);

  @override
  List<RecordatorioProgramadoModelo> build() {
    _dispuesto = false;
    ref.onDispose(() {
      _dispuesto = true;
      _generacion++;
      _resincronizacion_pendiente = false;
    });
    return const [];
  }

  Future<List<RecordatorioProgramadoModelo>> sincronizar({
    bool solicitar_permisos = false,
    bool consultar_servidor = true,
  }) async {
    if (_dispuesto) return const [];
    if (_sincronizando) {
      _resincronizacion_pendiente = true;
      _solicitar_permisos_pendiente =
          _solicitar_permisos_pendiente || solicitar_permisos;
      _consultar_servidor_pendiente =
          _consultar_servidor_pendiente || consultar_servidor;
      return state;
    }

    _sincronizando = true;
    final generacion_actual = _generacion;

    try {
      final repo_auth = ref.read(autenticacion_repositorio_proveedor);
      final servicio = _servicio;
      UsuarioModelo? usuario = ref.read(autenticacion_proveedor).usuario;
      if (usuario == null) {
        try {
          usuario = await repo_auth.obtenerSesionActual();
        } catch (_) {
          usuario = null;
        }
      }
      if (_dispuesto || _generacion != generacion_actual) return const [];

      if (usuario == null || usuario.rol.toLowerCase().trim() != 'becario') {
        await servicio.cancelarTodos();
        if (!_dispuesto && _generacion == generacion_actual) {
          state = const [];
        }
        return const [];
      }

      List<Map<String, dynamic>> historial_asistencias = const [];
      List<SolicitudPasajeModelo> solicitudes_pasajes = const [];
      List<Evento> eventos_proximos = const [];

      if (consultar_servidor) {
        final resultados = await Future.wait([
          _obtenerPerfilSeguro(),
          _obtenerHistorialAsistenciaSeguro(usuario),
          _obtenerSolicitudesPasajesSeguro(usuario),
          _obtenerEventosSeguro(),
        ]);
        if (_dispuesto || _generacion != generacion_actual) return const [];

        final perfil = resultados[0] as Map<String, dynamic>?;
        historial_asistencias = resultados[1] as List<Map<String, dynamic>>;
        solicitudes_pasajes = resultados[2] as List<SolicitudPasajeModelo>;
        eventos_proximos = resultados[3] as List<Evento>;

        if (perfil != null) {
          usuario = await _enriquecerSesionConPerfil(usuario, perfil);
          if (_dispuesto || _generacion != generacion_actual) return const [];
        }
      }

      final estado_registros =
          CalculadorRecordatoriosServicio.extraerEstadoRegistrosDesdeListas(
        historial_asistencias: historial_asistencias,
        solicitudes_pasajes: solicitudes_pasajes,
        eventos: eventos_proximos,
      );

      final programados = await servicio.reprogramarDesdeSesion(
        usuario: usuario,
        eventos_proximos: eventos_proximos,
        estado_registros: estado_registros,
        solicitar_permisos: solicitar_permisos,
      );

      if (_dispuesto || _generacion != generacion_actual) {
        await servicio.cancelarTodos();
        return const [];
      }

      state = programados;
      return programados;
    } catch (_) {
      return _dispuesto ? const [] : state;
    } finally {
      _sincronizando = false;
      if (_resincronizacion_pendiente &&
          !_dispuesto &&
          _generacion == generacion_actual) {
        final pedir_permisos = _solicitar_permisos_pendiente;
        final consultar = _consultar_servidor_pendiente;
        _resincronizacion_pendiente = false;
        _solicitar_permisos_pendiente = false;
        _consultar_servidor_pendiente = false;
        unawaited(
          sincronizar(
            solicitar_permisos: pedir_permisos,
            consultar_servidor: consultar,
          ),
        );
      }
    }
  }

  Future<void> cancelarAlCerrarSesion() async {
    _generacion++;
    _resincronizacion_pendiente = false;
    _solicitar_permisos_pendiente = false;
    _consultar_servidor_pendiente = false;
    try {
      final servicio = _servicio;
      await servicio.cancelarTodos();
    } catch (_) {}
    if (!_dispuesto) state = const [];
  }

  Future<Map<String, dynamic>?> _obtenerPerfilSeguro() async {
    try {
      final res = await ref
          .read(asistencia_repositorio_proveedor)
          .obtenerPerfil();
      if (res.exito && res.datos != null) {
        return res.datos;
      }
    } catch (_) {}
    return null;
  }

  Future<List<Map<String, dynamic>>> _obtenerHistorialAsistenciaSeguro(
    UsuarioModelo usuario,
  ) async {
    try {
      final res = await ref
          .read(asistencia_repositorio_proveedor)
          .obtenerHistorial(usuario_id: usuario.id);
      if (res.exito && res.datos != null) {
        return res.datos!;
      }
    } catch (_) {}
    return const [];
  }

  Future<List<SolicitudPasajeModelo>> _obtenerSolicitudesPasajesSeguro(
    UsuarioModelo usuario,
  ) async {
    try {
      final res = await ref
          .read(pasajes_repositorio_proveedor)
          .listarSolicitudesPorRol(rol: usuario.rol, usuario_id: usuario.id);
      if (res.exito && res.datos != null) {
        return res.datos!;
      }
    } catch (_) {}
    return const [];
  }

  Future<List<Evento>> _obtenerEventosSeguro() async {
    try {
      final res = await ref
          .read(eventos_servicio_proveedor)
          .obtenerEventos();
      if (res.exito && res.datos != null) {
        return res.datos!;
      }
    } catch (_) {}
    return const [];
  }

  Future<UsuarioModelo> _enriquecerSesionConPerfil(
    UsuarioModelo usuario,
    Map<String, dynamic> perfil,
  ) async {
    Map<String, String>? horario_semanal = usuario.horario_semanal;
    final horario_crudo = perfil['horario_semanal'];
    if (horario_crudo is Map) {
      final mapa_limpio = <String, String>{};
      horario_crudo.forEach((clave, valor) {
        final texto = valor?.toString().trim() ?? '';
        if (texto.isNotEmpty) {
          mapa_limpio[clave.toString().trim()] = texto;
        }
      });
      horario_semanal = mapa_limpio;
    }

    List<HorarioApoyoSesion> horarios_apoyo = usuario.horarios_apoyo;
    final horarios_apoyo_crudo = perfil['horarios_apoyo'];
    if (horarios_apoyo_crudo is List) {
      horarios_apoyo = horarios_apoyo_crudo
          .whereType<Map>()
          .map(
            (e) => HorarioApoyoSesion.desdeJson(Map<String, dynamic>.from(e)),
          )
          .where(
            (h) => h.dia_semana >= 0 && h.dia_semana <= 6 && h.hora_inicio.isNotEmpty,
          )
          .toList();
    }

    final modalidad_pasajes =
        perfil['modalidad_pasajes']?.toString().trim() ??
            usuario.modalidad_pasajes;

    await ref.read(autenticacion_repositorio_proveedor).actualizarHorarioSesion(
      horario_semanal: horario_semanal,
      horarios_apoyo: horarios_apoyo,
      modalidad_pasajes: modalidad_pasajes,
    );

    return usuario.copiarCon(
      horario_semanal: horario_semanal,
      horarios_apoyo: horarios_apoyo,
      modalidad_pasajes: modalidad_pasajes,
    );
  }
}

final sincronizador_recordatorios_proveedor = NotifierProvider<
    SincronizadorRecordatoriosNotificador,
    List<RecordatorioProgramadoModelo>>(
  SincronizadorRecordatoriosNotificador.new,
);

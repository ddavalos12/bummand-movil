import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../nucleo/servicios/cola-offline-servicio.dart';
import '../../../nucleo/utilidades/filtro-mentor.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../../notificaciones/proveedores/recordatorios-proveedor.dart';
import '../modelos/orden-confirmacion-modelo.dart';
import '../modelos/registro-auditoria-asistencia-modelo.dart';
import '../repositorios/asistencia-repositorio.dart';

final asistencia_repositorio_proveedor = Provider(
  (ref) {
    final cola = ref.watch(cola_offline_servicio_proveedor);
    return AsistenciaRepositorio(cola_offline: cola);
  },
);

final asistenciaRepositorioProveedor = asistencia_repositorio_proveedor;

final perfil_proveedor = FutureProvider((ref) {
  ref.watch(autenticacion_proveedor);
  final repo = ref.read(asistencia_repositorio_proveedor);
  return repo.obtenerPerfil();
});

final perfilProveedor = perfil_proveedor;

final historial_asistencia_proveedor = FutureProvider((ref) {
  final repo = ref.read(asistencia_repositorio_proveedor);
  final usuario = ref.watch(autenticacion_proveedor).usuario;
  return repo.obtenerHistorial(
    es_mentor: esRolMentor(usuario?.rol) && !esRolAdmin(usuario?.rol),
    es_admin: esRolAdmin(usuario?.rol),
    usuario_id: usuario?.id,
  );
});

final historialAsistenciaProveedor = historial_asistencia_proveedor;

final mis_multas_proveedor = FutureProvider((ref) {
  final repo = ref.read(asistencia_repositorio_proveedor);
  final usuario = ref.watch(autenticacion_proveedor).usuario;
  return repo.obtenerMisMultas(
    es_mentor: esRolMentor(usuario?.rol) && !esRolAdmin(usuario?.rol),
    es_admin: esRolAdmin(usuario?.rol),
    usuario_id: usuario?.id,
  );
});

final misMultasProveedor = mis_multas_proveedor;

final extractos_mensuales_proveedor =
    FutureProvider<List<ExtractoMensualAsistencia>>((ref) async {
  final repo = ref.read(asistencia_repositorio_proveedor);
  final resultado = await repo.obtenerExtractosMensuales();
  if (resultado.exito && resultado.datos != null) {
    return resultado.datos!;
  }
  throw Exception(resultado.error ?? 'No se pudieron cargar los extractos mensuales');
});

final extractosMensualesProveedor = extractos_mensuales_proveedor;

final extracto_mensual_proveedor =
    FutureProvider.family<ExtractoMensualAsistencia, String>((ref, mes) async {
  final repo = ref.read(asistencia_repositorio_proveedor);
  final resultado = await repo.obtenerExtractoMensual(mes: mes);
  if (resultado.exito && resultado.datos != null) {
    return resultado.datos!;
  }
  throw Exception(resultado.error ?? 'No se pudo cargar el extracto mensual');
});

final extractoMensualProveedor = extracto_mensual_proveedor;

class AsistenciaNotificador extends AsyncNotifier<void> {
  AsistenciaRepositorio get _repo => ref.read(asistencia_repositorio_proveedor);

  @override
  FutureOr<void> build() {}

  String? _resolverBloque(
    Map<String, dynamic>? lugar,
    String? bloque_explicito,
  ) {
    if (bloque_explicito != null && bloque_explicito.trim().isNotEmpty) {
      return bloque_explicito.trim();
    }
    final bloque_directo = lugar?['bloque']?.toString().trim();
    if (bloque_directo != null && bloque_directo.isNotEmpty) {
      return bloque_directo;
    }
    final bloques = AsistenciaRepositorio.normalizarBloquesSede(
      lugar?['bloques'],
    );
    return bloques.isNotEmpty ? bloques.first : null;
  }

  Future<String?> registrarIngreso(
    String tipo, {
    Position? posicion,
    Map<String, dynamic>? lugar,
    int? evento_id,
    int? lugar_practica_id,
    String? bloque,
  }) async {
    state = const AsyncLoading();
    try {
      final pos = posicion ?? await _repo.obtenerPosicionActual();
      if (pos.isMocked) {
        state = const AsyncError("Ubicación simulada", StackTrace.empty);
        return "Ubicación simulada detectada. Desactiva aplicaciones de GPS falso para marcar.";
      }
      final id_lugar = lugar_practica_id ??
          (lugar?["id"] is int
              ? lugar!["id"] as int
              : int.tryParse((lugar?["id"] ?? lugar?["lugar_practica_id"] ?? '').toString()));
      final bloque_efectivo = _resolverBloque(lugar, bloque);
      final res = await _repo.registrarIngreso(
        tipo,
        pos,
        evento_id: evento_id,
        lugar_practica_id: id_lugar,
        bloque: bloque_efectivo,
      );
      if (res.exito || res.error_bumand?.fueEncolado == true) {
        ref.invalidate(historial_asistencia_proveedor);
        ref.invalidate(mis_multas_proveedor);
        ref.invalidate(extractos_mensuales_proveedor);
        ref.invalidate(extracto_mensual_proveedor);
        ref.invalidate(cola_offline_conteo_proveedor);
        unawaited(
          ref
              .read(sincronizador_recordatorios_proveedor.notifier)
              .sincronizar(),
        );
        state = const AsyncData(null);
        return null;
      }
      state = AsyncError(res.error ?? "Error", StackTrace.current);
      return res.error;
    } catch (e) {
      state = AsyncError(e, StackTrace.current);
      return e.toString();
    }
  }

  Future<String?> registrarSalida(
    String tipo, {
    Position? posicion,
    Map<String, dynamic>? lugar,
    int? evento_id,
    int? lugar_practica_id,
    String? bloque,
  }) async {
    state = const AsyncLoading();
    try {
      final pos = posicion ?? await _repo.obtenerPosicionActual();
      if (pos.isMocked) {
        state = const AsyncError("Ubicación simulada", StackTrace.empty);
        return "Ubicación simulada detectada. Desactiva aplicaciones de GPS falso para marcar.";
      }
      final id_lugar = lugar_practica_id ??
          (lugar?["id"] is int
              ? lugar!["id"] as int
              : int.tryParse((lugar?["id"] ?? lugar?["lugar_practica_id"] ?? '').toString()));
      final bloque_efectivo = _resolverBloque(lugar, bloque);
      final res = await _repo.registrarSalida(
        tipo,
        pos,
        evento_id: evento_id,
        lugar_practica_id: id_lugar,
        bloque: bloque_efectivo,
      );
      if (res.exito || res.error_bumand?.fueEncolado == true) {
        ref.invalidate(historial_asistencia_proveedor);
        ref.invalidate(mis_multas_proveedor);
        ref.invalidate(extractos_mensuales_proveedor);
        ref.invalidate(extracto_mensual_proveedor);
        ref.invalidate(cola_offline_conteo_proveedor);
        unawaited(
          ref
              .read(sincronizador_recordatorios_proveedor.notifier)
              .sincronizar(),
        );
        state = const AsyncData(null);
        return null;
      }
      state = AsyncError(res.error ?? "Error", StackTrace.current);
      return res.error;
    } catch (e) {
      state = AsyncError(e, StackTrace.current);
      return e.toString();
    }
  }

  Future<String?> actualizarPerfil(Map<String, dynamic> datos) async {
    state = const AsyncLoading();
    try {
      final res = await _repo.actualizarPerfil(datos);
      if (res.exito) {
        ref.invalidate(perfil_proveedor);
        state = const AsyncData(null);
        return null;
      }
      state = AsyncError(res.error ?? "Error", StackTrace.current);
      return res.error;
    } catch (e) {
      state = AsyncError(e, StackTrace.current);
      return e.toString();
    }
  }

  Future<String?> confirmarDatosPasajes(String periodo) async {
    state = const AsyncLoading();
    try {
      final res = await _repo.confirmarDatosPasajes(periodo);
      if (res.exito) {
        state = const AsyncData(null);
        return null;
      }
      state = AsyncError(res.error ?? "Error", StackTrace.current);
      return res.error;
    } catch (e) {
      state = AsyncError(e, StackTrace.current);
      return e.toString();
    }
  }
}

final asistencia_notificador_proveedor =
    AsyncNotifierProvider<AsistenciaNotificador, void>(
      () => AsistenciaNotificador(),
    );

final asistenciaNotificadorProveedor = asistencia_notificador_proveedor;
/// Registros de auditoría institucional de asistencia (paridad con
/// `AuditoriaAsistencia` de Web). Soporta aprobación por Administración,
/// revisión de Supervisor y refresco tras justificar.
class AuditoriaAsistenciaNotificador
    extends AsyncNotifier<List<RegistroAuditoriaAsistencia>> {
  static const int _LIMITE_PAGINA = 50;

  AsistenciaRepositorio get _repo => ref.read(asistencia_repositorio_proveedor);

  int _total_registros = 0;
  bool _tiene_mas = false;
  bool _cargando_mas = false;
  String? _fecha_inicio;
  String? _fecha_fin;

  int get total_registros => _total_registros;
  bool get tiene_mas => _tiene_mas;
  bool get cargando_mas => _cargando_mas;
  String? get fecha_inicio => _fecha_inicio;
  String? get fecha_fin => _fecha_fin;

  @override
  Future<List<RegistroAuditoriaAsistencia>> build() async {
    final usuario = ref.watch(autenticacion_proveedor).usuario;
    final es_mentor = esRolMentor(usuario?.rol) && !esRolAdmin(usuario?.rol);
    final resultado = await _repo.obtenerRegistrosAuditoriaPaginados(
      pagina: 1,
      limite: _LIMITE_PAGINA,
      desplazamiento: 0,
      fecha_inicio: _fecha_inicio,
      fecha_fin: _fecha_fin,
      es_mentor: es_mentor,
      usuario_id: usuario?.id,
    );
    if (resultado.exito && resultado.datos != null) {
      final datos = resultado.datos!;
      _total_registros = datos.total;
      _tiene_mas = datos.tiene_mas;
      _cargando_mas = false;
      return datos.registros;
    }
    throw Exception(resultado.error ?? 'No se pudieron cargar los registros de auditoría');
  }

  Future<void> recargar() async {
    state = await AsyncValue.guard(() => build());
  }

  Future<void> aplicarRangoFechas({
    String? fecha_inicio,
    String? fecha_fin,
  }) async {
    _fecha_inicio = fecha_inicio;
    _fecha_fin = fecha_fin;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build());
  }

  Future<void> cargarMas() async {
    final actual = state.value;
    if (actual == null || _cargando_mas || !_tiene_mas) return;

    _cargando_mas = true;
    state = AsyncData([...actual]);

    try {
      final usuario = ref.read(autenticacion_proveedor).usuario;
      final es_mentor = esRolMentor(usuario?.rol) && !esRolAdmin(usuario?.rol);
      final resultado = await _repo.obtenerRegistrosAuditoriaPaginados(
        desplazamiento: actual.length,
        limite: _LIMITE_PAGINA,
        fecha_inicio: _fecha_inicio,
        fecha_fin: _fecha_fin,
        es_mentor: es_mentor,
        usuario_id: usuario?.id,
      );
      if (resultado.exito && resultado.datos != null) {
        final datos = resultado.datos!;
        final ids_existentes = actual.map((r) => r.id).toSet();
        final nuevos = datos.registros
            .where((r) => !ids_existentes.contains(r.id))
            .toList();
        final combinados = [...actual, ...nuevos];
        _total_registros = datos.total;
        _tiene_mas = datos.tiene_mas &&
            datos.registros.isNotEmpty &&
            combinados.length < datos.total;
        _cargando_mas = false;
        state = AsyncData(combinados);
        return;
      }
      _cargando_mas = false;
      state = AsyncData([...actual]);
    } catch (_) {
      _cargando_mas = false;
      state = AsyncData([...actual]);
    }
  }

  /// Actualiza tras radicar una justificación para el registro indicado.
  Future<void> actualizarTrasJustificar() async {
    await recargar();
  }

  void _reemplazar(
    int id,
    RegistroAuditoriaAsistencia Function(RegistroAuditoriaAsistencia) cambio,
  ) {
    final actual = state.value;
    if (actual == null) return;
    state = AsyncData([
      for (final r in actual) r.id == id ? cambio(r) : r,
    ]);
  }

  /// Aprueba por Administración: elimina la multa (0 Bs) y deja el registro
  /// convalidado. Devuelve `null` si tuvo éxito o el mensaje de error.
  Future<String?> aprobarAdministracion(
    RegistroAuditoriaAsistencia registro, {
    String? observacion,
    String? nombre_administrador,
  }) async {
    final texto_observacion =
        observacion ?? 'Convalidado y aprobado por Administración';
    final res = await _repo.aprobarAdministracion(
      registro.id,
      observacion: texto_observacion,
    );
    if (!res.exito) {
      return res.error ?? 'No se pudo aprobar por Administración';
    }
    _reemplazar(
      registro.id,
      (r) => r.copiarCon(
        estado: RegistroAuditoriaAsistencia.ESTADO_CONVALIDADO,
        estado_aprobacion:
            RegistroAuditoriaAsistencia.ESTADO_APROBADO_ADMINISTRACION,
        monto_multa_bs: 0,
        convalidado_por: nombre_administrador ?? 'Administración Central',
        observacion_admin: texto_observacion,
      ),
    );
    ref.invalidate(mis_multas_proveedor);
    return null;
  }

  /// Marca el registro como revisado por Supervisor (paso previo a Administración).
  Future<String?> revisarSupervisor(
    RegistroAuditoriaAsistencia registro, {
    String? observacion,
  }) async {
    final res = await _repo.revisarSupervisor(
      registro.id,
      estado: RegistroAuditoriaAsistencia.ESTADO_REVISADO_SUPERVISOR,
      observacion: observacion,
    );
    if (!res.exito) {
      return res.error ?? 'No se pudo registrar la revisión del Mentor';
    }
    _reemplazar(
      registro.id,
      (r) => r.copiarCon(
        estado: RegistroAuditoriaAsistencia.ESTADO_REVISADO_SUPERVISOR,
        estado_aprobacion:
            RegistroAuditoriaAsistencia.ESTADO_REVISADO_SUPERVISOR,
      ),
    );
    return null;
  }
}

final auditoria_asistencia_proveedor = AsyncNotifierProvider<
    AuditoriaAsistenciaNotificador, List<RegistroAuditoriaAsistencia>>(
  () => AuditoriaAsistenciaNotificador(),
);

final auditoriaAsistenciaProveedor = auditoria_asistencia_proveedor;

class OrdenConfirmacionNotificador extends Notifier<OrdenConfirmacionModelo> {
  static String _periodoActualTexto() {
    const meses = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    final ahora = DateTime.now();
    return '${meses[ahora.month - 1]} ${ahora.year}';
  }

  @override
  OrdenConfirmacionModelo build() {
    return OrdenConfirmacionModelo(
      activa: false,
      confirmada_este_mes: false,
      periodo: _periodoActualTexto(),
      mensaje_admin:
          'Administración central requiere la confirmación mensual de tus datos de contacto.',
    );
  }

  void marcarConfirmado() {
    state = state.copiarCon(confirmada_este_mes: true);
  }

  void desactivarOrden() {
    state = state.copiarCon(activa: false);
  }

  void activarOrden(String periodo, String mensaje) {
    state = OrdenConfirmacionModelo(
      activa: true,
      confirmada_este_mes: false,
      periodo: periodo,
      mensaje_admin: mensaje,
    );
  }
}

final orden_confirmacion_proveedor =
    NotifierProvider<OrdenConfirmacionNotificador, OrdenConfirmacionModelo>(
  () => OrdenConfirmacionNotificador(),
);

final ordenConfirmacionProveedor = orden_confirmacion_proveedor;

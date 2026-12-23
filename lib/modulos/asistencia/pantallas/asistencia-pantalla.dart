import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/tema/colores.dart';
import '../../../nucleo/utilidades/formato-horas.dart';
import '../../../widgets-comunes/barra-superior-bumand.dart';
import '../../animaciones/animaciones.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../modelos/tipo-asistencia.dart';
import '../proveedores/asistencia-proveedor.dart';
import '../repositorios/asistencia-repositorio.dart';
import '../widgets/radar_geocerca_widget.dart';
import '../../eventos/modelos/evento.dart';
import '../../eventos/servicios/eventos-servicio.dart';
import '../../justificaciones/pantallas/solicitar-justificacion-dialogo.dart';
import '../../justificaciones/servicios/justificaciones-servicio.dart';

class AsistenciaPantalla extends ConsumerStatefulWidget {
  const AsistenciaPantalla({super.key});

  @override
  ConsumerState<AsistenciaPantalla> createState() => _AsistenciaPantallaState();
}

class _AsistenciaPantallaState extends ConsumerState<AsistenciaPantalla>
    with WidgetsBindingObserver {
  static const _FONDO = BumandColores.fondo;
  static const Duration _MAX_ANTIGUEDAD_GPS = Duration(seconds: 8);
  static const String _CLAVE_SEDE_TEMPORAL_ID = 'asistencia_sede_temporal_id';
  static const String _CLAVE_SEDE_TEMPORAL_FECHA =
      'asistencia_sede_temporal_fecha';
  static const String _CLAVE_SEDE_TEMPORAL_USUARIO_ID =
      'asistencia_sede_temporal_usuario_id';

  String _tipo = TipoAsistencia.practicas.valor;
  Map<String, dynamic>? _lugar_practicas_seleccionado;
  Map<String, dynamic>? _lugar_servicio_seleccionado;
  Map<String, dynamic>? _lugar_perfil_sincronizado;
  String? _nombre_becario_sincronizado;
  int? _sede_temporal_id_pendiente;
  bool _mostrar_celebracion = false;

  Position? _posicion_actual;
  DateTime? _ultima_captura_gps_en;
  StreamSubscription<Position>? _suscripcion_gps;
  bool _escaneando_gps = false;
  bool _marcando_asistencia = false;
  bool _dentro_de_geocerca = false;
  double? _distancia_actual_m;
  double _radio_tolerancia_m = AsistenciaRepositorio.RADIO_MINIMO_OPERATIVO_M;
  double _radio_efectivo_m = AsistenciaRepositorio.RADIO_MINIMO_OPERATIVO_M;
  String? _mensaje_error_gps;
  bool _evaluado_con_perfil = false;

  String? _banner_alerta_puntualidad;
  bool _es_retraso = false;
  String? _hora_marcada_ingreso;
  String? _hora_marcada_salida;

  List<Evento> _eventos_servicio = [];
  Evento? _evento_servicio_activo;

  List<Map<String, dynamic>> _sedes_diaconia = [];
  String? _error_lugares;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inicializarPantalla();
    });
  }

  Future<void> _inicializarPantalla() async {
    await _cargarSedeTemporalDiaria();
    if (!mounted) return;
    unawaited(_refrescarPerfilSilencioso());
    unawaited(_cargarLugaresPractica());
    unawaited(_escanearUbicacion());
    unawaited(_iniciarStreamGps());
    unawaited(_cargarEventosServicio());
    unawaited(_cargarMarcacionesHoy());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _suscripcion_gps?.cancel();
    _suscripcion_gps = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_verificarVigenciaSedeTemporal());
      unawaited(_refrescarPerfilSilencioso());
      unawaited(_cargarLugaresPractica());
      _escanearUbicacion();
      if (_suscripcion_gps == null) {
        _iniciarStreamGps();
      }
    }
  }

  int? _extraerIdLugar(Map<String, dynamic>? lugar) {
    if (lugar == null) return null;
    final raw = lugar['id'] ?? lugar['lugar_practica_id'];
    return raw is int ? raw : int.tryParse('${raw ?? ''}');
  }

  Map<String, dynamic>? _extraerLugarPerfil(Map<String, dynamic>? datos) {
    if (datos == null) return null;
    final raw = datos['lugarPractica'] ?? datos['lugar_practica'];
    if (raw is Map) {
      return AsistenciaRepositorio.normalizarLugarPractica(
        Map<String, dynamic>.from(raw),
      );
    }
    return null;
  }

  Map<String, dynamic>? _obtenerLugarPerfilOficial([
    Map<String, dynamic>? lugar_perfil_override,
  ]) {
    if (_lugar_perfil_sincronizado != null) {
      return _lugar_perfil_sincronizado;
    }
    if (lugar_perfil_override != null) {
      return AsistenciaRepositorio.normalizarLugarPractica(
        lugar_perfil_override,
      );
    }
    final datos_perfil = ref.read(perfil_proveedor).asData?.value.datos;
    return _extraerLugarPerfil(datos_perfil);
  }

  bool _usaSedeTemporal(Map<String, dynamic>? lugar_oficial) {
    if (_tipo != TipoAsistencia.practicas.valor ||
        _lugar_practicas_seleccionado == null) {
      return false;
    }
    final id_seleccionado = _extraerIdLugar(_lugar_practicas_seleccionado);
    final id_oficial = _extraerIdLugar(lugar_oficial);
    if (id_seleccionado != null && id_oficial != null) {
      return id_seleccionado != id_oficial;
    }
    final nom_sel =
        (_lugar_practicas_seleccionado?['nombre'] ?? '').toString().trim();
    final nom_ofi = (lugar_oficial?['nombre'] ?? '').toString().trim();
    return nom_sel.isNotEmpty && nom_sel != nom_ofi;
  }

  Future<void> _cargarSedeTemporalDiaria() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fecha_guardada = prefs.getString(_CLAVE_SEDE_TEMPORAL_FECHA);
      final id_guardado = prefs.getInt(_CLAVE_SEDE_TEMPORAL_ID);
      final usuario_guardado = prefs.getInt(_CLAVE_SEDE_TEMPORAL_USUARIO_ID);
      final hoy_bolivia = AsistenciaRepositorio.obtenerFechaHoyBoliviaIso();

      if (fecha_guardada == null ||
          id_guardado == null ||
          fecha_guardada != hoy_bolivia) {
        if (fecha_guardada != null || id_guardado != null) {
          await _limpiarSedeTemporalDiaria();
        }
        if (mounted) {
          setState(() {
            _sede_temporal_id_pendiente = null;
            _lugar_practicas_seleccionado = null;
          });
        }
        return;
      }

      final usuario_actual_id = ref.read(autenticacion_proveedor).usuario?.id;
      if (usuario_guardado != null &&
          usuario_actual_id != null &&
          usuario_guardado != usuario_actual_id) {
        return;
      }

      _sede_temporal_id_pendiente = id_guardado;
      _aplicarSedeTemporalSiDisponible();
    } catch (_) {}
  }

  Future<void> _verificarVigenciaSedeTemporal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fecha_guardada = prefs.getString(_CLAVE_SEDE_TEMPORAL_FECHA);
      final hoy_bolivia = AsistenciaRepositorio.obtenerFechaHoyBoliviaIso();
      if (fecha_guardada != null && fecha_guardada != hoy_bolivia) {
        await _limpiarSedeTemporalDiaria();
        if (!mounted) return;
        setState(() {
          _sede_temporal_id_pendiente = null;
          _lugar_practicas_seleccionado = null;
        });
        final lugar_activo = _resolverLugarActivo();
        if (_posicion_actual != null && lugar_activo != null) {
          _evaluarGeocerca(_posicion_actual!, lugar_activo);
        }
      }
    } catch (_) {}
  }

  void _aplicarSedeTemporalSiDisponible() {
    final id_objetivo = _sede_temporal_id_pendiente;
    if (id_objetivo == null || _sedes_diaconia.isEmpty || !mounted) return;
    Map<String, dynamic>? encontrada;
    for (final sede in _sedes_diaconia) {
      if (_extraerIdLugar(sede) == id_objetivo) {
        encontrada = sede;
        break;
      }
    }
    if (encontrada == null) return;
    setState(() {
      _lugar_practicas_seleccionado = encontrada;
    });
    if (_posicion_actual != null && _tipo == TipoAsistencia.practicas.valor) {
      _evaluarGeocerca(_posicion_actual!, encontrada);
    }
  }

  Future<void> _guardarSedeTemporalDiaria(Map<String, dynamic> sede) async {
    final id_sede = _extraerIdLugar(sede);
    final id_oficial = _extraerIdLugar(_obtenerLugarPerfilOficial());
    if (id_sede == null) return;

    if (id_oficial != null && id_sede == id_oficial) {
      await _limpiarSedeTemporalDiaria();
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final hoy_bolivia = AsistenciaRepositorio.obtenerFechaHoyBoliviaIso();
      final usuario_id = ref.read(autenticacion_proveedor).usuario?.id;
      await prefs.setInt(_CLAVE_SEDE_TEMPORAL_ID, id_sede);
      await prefs.setString(_CLAVE_SEDE_TEMPORAL_FECHA, hoy_bolivia);
      if (usuario_id != null) {
        await prefs.setInt(_CLAVE_SEDE_TEMPORAL_USUARIO_ID, usuario_id);
      }
      _sede_temporal_id_pendiente = id_sede;
    } catch (_) {}
  }

  Future<void> _limpiarSedeTemporalDiaria() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_CLAVE_SEDE_TEMPORAL_ID);
      await prefs.remove(_CLAVE_SEDE_TEMPORAL_FECHA);
      await prefs.remove(_CLAVE_SEDE_TEMPORAL_USUARIO_ID);
    } catch (_) {}
  }

  Future<void> _refrescarPerfilSilencioso() async {
    try {
      final res = await ref.read(asistencia_repositorio_proveedor).obtenerPerfil();
      if (!mounted || !res.exito || res.datos == null) return;

      final lugar_actualizado = _extraerLugarPerfil(res.datos);
      final nombre_actualizado = res.datos!['nombre']?.toString();
      final id_anterior = _extraerIdLugar(_obtenerLugarPerfilOficial());
      final id_nuevo = _extraerIdLugar(lugar_actualizado);

      setState(() {
        if (lugar_actualizado != null) {
          _lugar_perfil_sincronizado = lugar_actualizado;
        }
        if (nombre_actualizado != null && nombre_actualizado.trim().isNotEmpty) {
          _nombre_becario_sincronizado = nombre_actualizado;
        }
      });

      if (lugar_actualizado != null &&
          id_nuevo != null &&
          id_nuevo != id_anterior) {
        ref.invalidate(perfil_proveedor);
      }

      if (_lugar_practicas_seleccionado == null &&
          _tipo == TipoAsistencia.practicas.valor &&
          lugar_actualizado != null &&
          _posicion_actual != null) {
        _evaluarGeocerca(_posicion_actual!, lugar_actualizado);
      }
    } catch (_) {}
  }

  Future<void> _iniciarStreamGps() async {
    if (!mounted || _suscripcion_gps != null) return;
    try {
      final repo = ref.read(asistencia_repositorio_proveedor);
      final flujo = await repo.iniciarFlujoPosicion();
      if (!mounted || flujo == null || _suscripcion_gps != null) return;
      _suscripcion_gps = flujo.listen(
        (posicion) {
          if (!mounted) return;
          _ultima_captura_gps_en = DateTime.now();
          final lugar_activo = _resolverLugarActivo();
          if (lugar_activo != null) {
            _evaluarGeocerca(posicion, lugar_activo);
          } else {
            setState(() {
              _posicion_actual = posicion;
              _escaneando_gps = false;
              _mensaje_error_gps = null;
            });
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  Map<String, dynamic> _mapaDesdeEvento(Evento ev) {
    return {
      "nombre": ev.titulo,
      "direccion": "${ev.direccion_referencia} (${ev.hora_inicio}–${ev.hora_fin})",
      "latitud": ev.latitud,
      "longitud": ev.longitud,
      "radio_tolerancia_m": ev.radio_tolerancia_m,
      "evento_id": ev.id,
    };
  }

  Map<String, dynamic>? _resolverLugarActivo([
    Map<String, dynamic>? lugar_perfil_override,
  ]) {
    final lugar_perfil = _obtenerLugarPerfilOficial(lugar_perfil_override);
    final sede_servidor =
        _sedes_diaconia.isNotEmpty ? _sedes_diaconia.first : null;

    if (_tipo == TipoAsistencia.accionesServicio.valor) {
      if (_lugar_servicio_seleccionado != null) {
        return _lugar_servicio_seleccionado;
      }
      if (_evento_servicio_activo != null) {
        return _mapaDesdeEvento(_evento_servicio_activo!);
      }
      return sede_servidor;
    }

    if (_tipo == TipoAsistencia.escuelaLideres.valor) {
      for (final s in _sedes_diaconia) {
        final nom = (s['nombre'] ?? '').toString().toLowerCase();
        if (nom.contains('escuela') ||
            nom.contains('lider') ||
            nom.contains('ceja')) {
          return s;
        }
      }
      return lugar_perfil ?? sede_servidor;
    }

    return _lugar_practicas_seleccionado ?? lugar_perfil ?? sede_servidor;
  }

  Future<void> _cargarMarcacionesHoy() async {
    try {
      final usuario = ref.read(autenticacion_proveedor).usuario;
      final res = await ref.read(asistencia_repositorio_proveedor).obtenerHistorial(
            usuario_id: usuario?.id,
          );
      if (!mounted || !res.exito || res.datos == null) return;
      final ahora = DateTime.now();
      final hoy_iso =
          '${ahora.year}-${ahora.month.toString().padLeft(2, '0')}-${ahora.day.toString().padLeft(2, '0')}';

      String? ingreso_hoy;
      String? salida_hoy;
      for (final mapa in res.datos!) {
        final fecha_raw = (mapa['fecha'] ?? '').toString().split('T').first;
        if (fecha_raw != hoy_iso) continue;
        final tipo_reg = (mapa['tipo'] ?? '').toString().toLowerCase();
        if (tipo_reg.isNotEmpty && tipo_reg != _tipo) continue;
        final ing = mapa['hora_ingreso']?.toString();
        final sal = mapa['hora_salida']?.toString();
        if (ing != null && ing.trim().isNotEmpty) {
          ingreso_hoy = normalizarHoraConSegundos(ing);
        }
        if (sal != null && sal.trim().isNotEmpty) {
          salida_hoy = normalizarHoraConSegundos(sal);
        }
        break;
      }

      if (mounted && (ingreso_hoy != null || salida_hoy != null)) {
        setState(() {
          if (ingreso_hoy != null) _hora_marcada_ingreso = ingreso_hoy;
          _hora_marcada_salida = salida_hoy;
        });
      }
    } catch (_) {}
  }

  Future<void> _cargarLugaresPractica() async {
    try {
      final res =
          await ref.read(asistencia_repositorio_proveedor).obtenerLugaresPractica();
      if (!mounted) return;
      if (res.exito && res.datos != null && res.datos!.isNotEmpty) {
        final sedes = res.datos!;
        setState(() {
          _sedes_diaconia = sedes;
          _error_lugares = null;
        });
        _aplicarSedeTemporalSiDisponible();
        final lugar_activo = _resolverLugarActivo();
        if (_posicion_actual != null && lugar_activo != null) {
          _evaluarGeocerca(_posicion_actual!, lugar_activo);
        }
      } else if (!res.exito) {
        setState(() => _error_lugares = 'No se pudieron cargar las sedes');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error_lugares = 'Sin conexión para cargar sedes');
      }
    }
  }

  void _mensaje(String texto, {bool es_error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: es_error
            ? Colors.red.shade700
            : BumandColores.TURQUESA_DIACONIA,
      ),
    );
  }

  Future<void> _cargarEventosServicio() async {
    try {
      final res = await ref.read(eventos_servicio_proveedor).obtenerEventos();
      if (!mounted) return;
      if (res.exito && res.datos != null && res.datos!.isNotEmpty) {
        final eventos = res.datos!;
        final hoy_str = DateTime.now().toIso8601String().split('T')[0];
        Evento seleccionado;
        try {
          seleccionado = eventos.firstWhere((e) => e.fecha == hoy_str);
        } catch (_) {
          try {
            seleccionado = eventos.firstWhere(
              (e) => e.estado == 'en_curso' || e.estado == 'programado',
            );
          } catch (_) {
            seleccionado = eventos.first;
          }
        }

        setState(() {
          _eventos_servicio = eventos;
          _evento_servicio_activo = seleccionado;
        });

        if (_tipo == TipoAsistencia.accionesServicio.valor) {
          _aplicarEventoServicio(seleccionado);
        }
      }
    } catch (_) {}
  }

  void _aplicarEventoServicio(Evento ev) {
    final mapa_evento = _mapaDesdeEvento(ev);
    setState(() {
      _evento_servicio_activo = ev;
      _lugar_servicio_seleccionado = mapa_evento;
    });
    if (_posicion_actual != null) {
      _evaluarGeocerca(_posicion_actual!, mapa_evento);
    }
    _escanearUbicacion(lugar_param: mapa_evento);
  }

  Future<void> _escanearUbicacion({Map<String, dynamic>? lugar_param}) async {
    if (!mounted) return;
    setState(() {
      _escaneando_gps = true;
      _mensaje_error_gps = null;
    });

    try {
      final repo = ref.read(asistencia_repositorio_proveedor);
      final posicion = await repo.obtenerPosicionActual(
        limite_tiempo: const Duration(seconds: 8),
      );
      if (!mounted) return;
      _ultima_captura_gps_en = DateTime.now();

      if (_suscripcion_gps == null) {
        _iniciarStreamGps();
      }

      final perfil = ref.read(perfil_proveedor).asData?.value.datos;
      final lugar_perfil = perfil?["lugarPractica"];
      if (lugar_perfil != null &&
          lugar_param == null &&
          _lugar_practicas_seleccionado == null &&
          _tipo == TipoAsistencia.practicas.valor) {
        _evaluado_con_perfil = true;
      }
      final lugar = lugar_param ?? _resolverLugarActivo();
      if (lugar == null) {
        setState(() {
          _escaneando_gps = false;
          _posicion_actual = posicion;
          _dentro_de_geocerca = false;
          _distancia_actual_m = null;
          _mensaje_error_gps = _error_lugares ?? 'Esperando sede desde el servidor...';
        });
        return;
      }
      _evaluarGeocerca(posicion, lugar);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _escaneando_gps = false;
        _dentro_de_geocerca = false;
        _distancia_actual_m = null;
        _mensaje_error_gps = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _evaluarGeocerca(Position posicion, Map<String, dynamic>? lugar) {
    final repo = ref.read(asistencia_repositorio_proveedor);
    final radio_crudo = double.tryParse(
          (lugar?["radio_tolerancia_m"] ??
                  lugar?["radioToleranciaM"] ??
                  lugar?["radio_metros"] ??
                  AsistenciaRepositorio.RADIO_MINIMO_OPERATIVO_M)
              .toString(),
        ) ??
        AsistenciaRepositorio.RADIO_MINIMO_OPERATIVO_M;
    final es_rotativo = _tipo == TipoAsistencia.practicas.valor &&
        AsistenciaRepositorio.esSedeRotativa(lugar);

    final latitud = double.tryParse(
          lugar?["latitud"]?.toString() ?? "-16.500054",
        ) ??
        -16.500054;
    final longitud = double.tryParse(
          lugar?["longitud"]?.toString() ?? "-68.173455",
        ) ??
        -68.173455;
    final radio_base = AsistenciaRepositorio.calcularRadioBase(radio_crudo);
    final radio_efectivo = AsistenciaRepositorio.calcularRadioEfectivo(
      radio_tolerancia_m: radio_crudo,
      precision_gps: posicion.accuracy,
    );

    final distancia = es_rotativo
        ? 0.0
        : repo.calcularDistancia(
            posicion: posicion,
            latitud_destino: latitud,
            longitud_destino: longitud,
          );
    final dentro = es_rotativo
        ? !posicion.isMocked
        : repo.validarGeocerca(
            posicion: posicion,
            latitud_destino: latitud,
            longitud_destino: longitud,
            radio_tolerancia_m: radio_crudo,
          );

    if (dentro && !_dentro_de_geocerca) {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _posicion_actual = posicion;
      _escaneando_gps = false;
      _distancia_actual_m = distancia;
      _radio_tolerancia_m = radio_base;
      _radio_efectivo_m = radio_efectivo;
      _dentro_de_geocerca = dentro;
      _mensaje_error_gps = null;
    });
  }

  int _calcularMultaViernes(int minutos_retraso) {
    if (minutos_retraso <= 0) return 0;
    if (minutos_retraso <= 10) return 10;
    if (minutos_retraso <= 30) return 20;
    if (minutos_retraso <= 60) return 30;
    return 50;
  }

  void _calcularPuntualidad(DateTime ahora, String tipo_activo) {
    final es_escuela_lideres_viernes = ahora.weekday == DateTime.friday &&
        tipo_activo == TipoAsistencia.escuelaLideres.valor;
    final hora_texto =
        '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}:${ahora.second.toString().padLeft(2, '0')}';
    _hora_marcada_ingreso = hora_texto;

    if (es_escuela_lideres_viernes) {
      final limite_viernes = DateTime(
        ahora.year,
        ahora.month,
        ahora.day,
        14,
        30,
      );
      if (ahora.isAfter(limite_viernes)) {
        final retraso_min = ahora.difference(limite_viernes).inMinutes;
        final multa = _calcularMultaViernes(retraso_min);
        setState(() {
          _es_retraso = true;
          _banner_alerta_puntualidad =
              '⚠️ Retraso en Escuela de Líderes (Viernes) - Multa calculada: Bs $multa.00\nMarcación GPS registrada correctamente.';
        });
      } else {
        setState(() {
          _es_retraso = false;
          _banner_alerta_puntualidad =
              '✓ Ingreso puntual a las $_hora_marcada_ingreso.\nMarcación GPS registrada correctamente.';
        });
      }
      return;
    }

    int hora_limite = 8;
    int minuto_limite = 0;
    String hora_etiqueta = '08:00';

    if (tipo_activo == TipoAsistencia.practicas.valor) {
      setState(() {
        _es_retraso = false;
        _banner_alerta_puntualidad =
            '✅ Ingreso de prácticas registrado a las $_hora_marcada_ingreso (Meta flexible: 09:00:00/semana · 36:00:00/mes)';
      });
      return;
    } else if (tipo_activo == TipoAsistencia.accionesServicio.valor) {
      hora_limite = 9;
      minuto_limite = 0;
      hora_etiqueta = '09:00';
    } else {
      hora_limite = 14;
      minuto_limite = 30;
      hora_etiqueta = '14:30';
    }

    final limite = DateTime(
      ahora.year,
      ahora.month,
      ahora.day,
      hora_limite,
      minuto_limite,
    );

    if (ahora.isAfter(limite)) {
      final retraso_min = ahora.difference(limite).inMinutes;
      setState(() {
        _es_retraso = true;
        _banner_alerta_puntualidad =
            '⚠️ Ingreso registrado a las $_hora_marcada_ingreso con retraso de $retraso_min min (hora prevista $hora_etiqueta)';
      });
    } else {
      setState(() {
        _es_retraso = false;
        _banner_alerta_puntualidad =
            '✓ Ingreso puntual a las $_hora_marcada_ingreso — dentro del horario ($hora_etiqueta)';
      });
    }
  }

  Future<void> _marcar({
    required bool ingreso,
    required Map<String, dynamic>? lugar,
  }) async {
    HapticFeedback.mediumImpact();
    if (_marcando_asistencia) return;
    setState(() => _marcando_asistencia = true);

    try {
      var lugar_efectivo = lugar ?? _resolverLugarActivo();
      final ahora_gps = DateTime.now();
      final gps_obsoleto = _posicion_actual == null ||
          _ultima_captura_gps_en == null ||
          ahora_gps.difference(_ultima_captura_gps_en!) > _MAX_ANTIGUEDAD_GPS ||
          !_dentro_de_geocerca;

      if (gps_obsoleto) {
        setState(() {
          _escaneando_gps = true;
          _mensaje_error_gps = null;
        });
        try {
          final repo = ref.read(asistencia_repositorio_proveedor);
          final posicion_fresca = await repo.obtenerPosicionActual(
            limite_tiempo: const Duration(seconds: 8),
          );
          if (!mounted) return;
          _ultima_captura_gps_en = DateTime.now();
          lugar_efectivo = lugar ?? _resolverLugarActivo();
          if (lugar_efectivo != null) {
            _evaluarGeocerca(posicion_fresca, lugar_efectivo);
          } else {
            setState(() {
              _posicion_actual = posicion_fresca;
              _escaneando_gps = false;
            });
          }
          if (_suscripcion_gps == null) {
            _iniciarStreamGps();
          }
        } catch (e) {
          if (!mounted) return;
          final msg_error = e.toString().replaceFirst('Exception: ', '');
          setState(() {
            _escaneando_gps = false;
            _mensaje_error_gps = msg_error;
          });
          if (_posicion_actual == null) {
            _mensaje(
              msg_error.isNotEmpty
                  ? msg_error
                  : "Esperando señal GPS para registrar la marcación",
              es_error: true,
            );
            return;
          }
        }
      }

      if (_posicion_actual == null) {
        _mensaje("Esperando señal GPS para registrar la marcación", es_error: true);
        return;
      }
      if (!_dentro_de_geocerca) {
        _mensaje(
          "Señal GPS a ${_distancia_actual_m?.round() ?? 0} m del punto (deriva interior). Registrando con coordenadas GPS...",
        );
      }

      final ahora = DateTime.now();
      final es_escuela_lideres_viernes = ahora.weekday == DateTime.friday &&
          _tipo == TipoAsistencia.escuelaLideres.valor;

      if (ingreso) {
        _calcularPuntualidad(ahora, _tipo);
      }

      final int? evento_id = _tipo == TipoAsistencia.accionesServicio.valor
          ? (_lugar_servicio_seleccionado?['evento_id'] as int? ??
              _evento_servicio_activo?.id)
          : null;

      // Si es Acción de Servicio vinculada a un evento activo del backend
      if (_tipo == TipoAsistencia.accionesServicio.valor &&
          evento_id != null &&
          ingreso &&
          _posicion_actual != null) {
        try {
          await ref.read(eventos_servicio_proveedor).marcarAsistencia(
                evento_id: evento_id,
                latitud: _posicion_actual!.latitude,
                longitud: _posicion_actual!.longitude,
                observaciones: 'Asistencia registrada desde módulo móvil BUMAND',
              );
        } catch (_) {}
      }

      lugar_efectivo ??= _resolverLugarActivo();
      final int? lugar_practica_id = _extraerIdLugar(lugar_efectivo);
      final bloques_lugar = AsistenciaRepositorio.normalizarBloquesSede(
        lugar_efectivo?['bloques'],
      );
      final bloque_directo = lugar_efectivo?['bloque']?.toString().trim();
      final String? bloque_efectivo =
          (bloque_directo != null && bloque_directo.isNotEmpty)
              ? bloque_directo
              : (bloques_lugar.isNotEmpty ? bloques_lugar.first : null);

      final notificador = ref.read(asistencia_notificador_proveedor.notifier);
      final error = ingreso
          ? await notificador.registrarIngreso(
              _tipo,
              posicion: _posicion_actual,
              lugar: lugar_efectivo,
              evento_id: evento_id,
              lugar_practica_id: lugar_practica_id,
              bloque: bloque_efectivo,
            )
          : await notificador.registrarSalida(
              _tipo,
              posicion: _posicion_actual,
              lugar: lugar_efectivo,
              evento_id: evento_id,
              lugar_practica_id: lugar_practica_id,
              bloque: bloque_efectivo,
            );

      if (!mounted) return;
      if (error == null) {
        final hora_str =
            '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}:${ahora.second.toString().padLeft(2, '0')}';
        setState(() {
          _mostrar_celebracion = true;
          if (!ingreso) {
            _hora_marcada_salida = hora_str;
          }
        });
        if (es_escuela_lideres_viernes) {
          _mensaje(
            ingreso
                ? "✓ Ingreso registrado correctamente"
                : "✓ Salida registrada correctamente",
          );
        } else {
          _mensaje(ingreso ? "Ingreso registrado" : "Salida registrada");
        }
        _escanearUbicacion(lugar_param: lugar_efectivo);
        _cargarMarcacionesHoy();
      } else {
        _mensaje(error, es_error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _marcando_asistencia = false);
      }
    }
  }

  void _mostrarDialogoSeleccionarAgencia() {
    final lugar_oficial = _obtenerLugarPerfilOficial();
    final lugar_actual = _resolverLugarActivo(lugar_oficial);
    final repo = ref.read(asistencia_repositorio_proveedor);
    final es_temporal = _usaSedeTemporal(lugar_oficial);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return _SelectorAgenciaSheet(
          sedes: _sedes_diaconia,
          posicion_actual: _posicion_actual,
          lugar_actual: lugar_actual,
          lugar_asignado: lugar_oficial,
          usa_sede_temporal: es_temporal,
          repositorio: repo,
          alSeleccionar: (ag) async {
            Navigator.pop(ctx);
            final normalizada = AsistenciaRepositorio.normalizarLugarPractica(ag);
            await _guardarSedeTemporalDiaria(normalizada);
            if (!mounted) return;
            final id_sel = _extraerIdLugar(normalizada);
            final id_ofi = _extraerIdLugar(lugar_oficial);
            setState(() {
              if (id_sel != null && id_ofi != null && id_sel == id_ofi) {
                _lugar_practicas_seleccionado = null;
                _sede_temporal_id_pendiente = null;
              } else {
                _lugar_practicas_seleccionado = normalizada;
                _sede_temporal_id_pendiente = id_sel;
              }
            });
            if (_posicion_actual != null) {
              _evaluarGeocerca(_posicion_actual!, normalizada);
            }
            _escanearUbicacion(lugar_param: normalizada);
          },
          alVolverAsignada: () async {
            Navigator.pop(ctx);
            await _limpiarSedeTemporalDiaria();
            if (!mounted) return;
            setState(() {
              _lugar_practicas_seleccionado = null;
              _sede_temporal_id_pendiente = null;
            });
            final sede_oficial_actual = _obtenerLugarPerfilOficial();
            if (_posicion_actual != null && sede_oficial_actual != null) {
              _evaluarGeocerca(_posicion_actual!, sede_oficial_actual);
            }
            _escanearUbicacion(lugar_param: sede_oficial_actual);
          },
        );
      },
    );
  }

  void _mostrarDialogoSeleccionarLugarServicio() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.75,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.place_rounded,
                      color: BumandColores.AZUL_DIACONIA,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Lugar de Acción de Servicio (Viernes)",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            "Sincroniza tu radar con el evento o sede alternativa",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(height: 18),

                // 1. Eventos programados de servicio para el viernes
                const Text(
                  "ACCIONES DE SERVICIO PROGRAMADAS",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.AZUL_DIACONIA,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                if (_eventos_servicio.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      "No hay eventos programados en agenda.",
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  )
                else
                  ..._eventos_servicio.map((ev) {
                    final es_activo = _evento_servicio_activo?.id == ev.id;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: es_activo
                            ? BumandColores.AZUL_DIACONIA.withValues(alpha: 0.05)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: es_activo
                              ? BumandColores.AZUL_DIACONIA
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.event_available_rounded,
                            color: es_activo
                                ? BumandColores.AZUL_DIACONIA
                                : const Color(0xFF64748B),
                          ),
                          title: Text(
                            ev.titulo,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  es_activo ? FontWeight.bold : FontWeight.w600,
                              color: es_activo
                                  ? BumandColores.AZUL_DIACONIA
                                  : BumandColores.NEGRO,
                            ),
                          ),
                          subtitle: Text(
                            "${ev.direccion_referencia} • ${ev.fecha} (${ev.hora_inicio}–${ev.hora_fin})",
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: es_activo
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: BumandColores.AZUL_DIACONIA,
                                  size: 20,
                                )
                              : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            _aplicarEventoServicio(ev);
                          },
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: 12),

                // 2. Catálogo de sedes e iglesias alternativas (Reubicación)
                const Text(
                  "SEDES DIACONALES E IGLESIAS ALTERNATIVAS (CAMBIO DE LUGAR)",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFD97706),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                ..._sedes_diaconia.map((ag) {
                  final es_seleccionado = _lugar_servicio_seleccionado != null &&
                      _lugar_servicio_seleccionado!["nombre"] == ag["nombre"];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: es_seleccionado
                          ? const Color(0xFFFEF3C7).withValues(alpha: 0.4)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: es_seleccionado
                            ? const Color(0xFFD97706)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.apartment_rounded,
                          color: es_seleccionado
                              ? const Color(0xFFD97706)
                              : const Color(0xFF64748B),
                        ),
                        title: Text(
                          ag["nombre"].toString(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: es_seleccionado
                                ? FontWeight.bold
                                : FontWeight.w600,
                            color: es_seleccionado
                                ? const Color(0xFF92400E)
                                : BumandColores.NEGRO,
                          ),
                        ),
                        subtitle: Text(
                          ag["direccion"].toString(),
                          style: const TextStyle(fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: es_seleccionado
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFFD97706),
                                size: 20,
                              )
                            : null,
                        onTap: () {
                          Navigator.pop(ctx);
                          final mapa_reubicado = {
                            ...ag,
                            if (_evento_servicio_activo != null)
                              'evento_id': _evento_servicio_activo!.id,
                          };
                          setState(() {
                            _lugar_servicio_seleccionado = mapa_reubicado;
                          });
                          if (_posicion_actual != null) {
                            _evaluarGeocerca(_posicion_actual!, mapa_reubicado);
                          }
                          _escanearUbicacion(lugar_param: mapa_reubicado);
                        },
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(perfil_proveedor, (anterior, siguiente) {
      final lugar_perfil = _extraerLugarPerfil(siguiente.asData?.value.datos);
      if (lugar_perfil != null &&
          _lugar_practicas_seleccionado == null &&
          _tipo == TipoAsistencia.practicas.valor) {
        _evaluado_con_perfil = true;
        if (_posicion_actual != null) {
          _evaluarGeocerca(_posicion_actual!, lugar_perfil);
        } else if (!_escaneando_gps) {
          _escanearUbicacion(lugar_param: lugar_perfil);
        }
      }
    });

    final perfil_async = ref.watch(perfil_proveedor);
    final estado_accion = ref.watch(asistencia_notificador_proveedor);

    final lugar_perfil_actual = _obtenerLugarPerfilOficial(
      _extraerLugarPerfil(perfil_async.asData?.value.datos),
    );
    if (!_evaluado_con_perfil &&
        lugar_perfil_actual != null &&
        _lugar_practicas_seleccionado == null &&
        _tipo == TipoAsistencia.practicas.valor) {
      _evaluado_con_perfil = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_posicion_actual != null) {
          _evaluarGeocerca(_posicion_actual!, lugar_perfil_actual);
        } else if (!_escaneando_gps) {
          _escanearUbicacion(lugar_param: lugar_perfil_actual);
        }
      });
    }

    final lugar = _resolverLugarActivo(lugar_perfil_actual);
    final es_sede_temporal = _usaSedeTemporal(lugar_perfil_actual);

    String nombre_lugar = _tipo == TipoAsistencia.escuelaLideres.valor
        ? "Escuela de Líderes Diaconales"
        : (lugar?["nombre"]?.toString() ??
            (_error_lugares != null ? "Error al cargar sede" : "Cargando sede..."));
    String desc_lugar = lugar?["direccion"]?.toString() ?? "Sede configurada en base de datos";

    if (_tipo == TipoAsistencia.accionesServicio.valor) {
      if (_lugar_servicio_seleccionado != null) {
        nombre_lugar = _lugar_servicio_seleccionado!["nombre"]?.toString() ??
            "Acción de Servicio Diaconal";
        desc_lugar = _lugar_servicio_seleccionado!["direccion"]?.toString() ??
            "Punto de asistencia";
      } else if (_evento_servicio_activo != null) {
        nombre_lugar = _evento_servicio_activo!.titulo;
        desc_lugar = _evento_servicio_activo!.direccion_referencia;
      } else {
        nombre_lugar = "Acción de Servicio Diaconal";
        desc_lugar = "Punto y horario configurados en agenda institucional";
      }
    }

    final nombre_becario = _nombre_becario_sincronizado ??
        perfil_async.asData?.value.datos?["nombre"] ??
        ref.read(autenticacion_proveedor).usuario?.nombre ??
        "Becario";

    final ahora = DateTime.now();
    final es_escuela_lideres_viernes = ahora.weekday == DateTime.friday &&
        _tipo == TipoAsistencia.escuelaLideres.valor;
    final limite_viernes =
        DateTime(ahora.year, ahora.month, ahora.day, 14, 30);
    final minutos_retraso_actual =
        (es_escuela_lideres_viernes && ahora.isAfter(limite_viernes))
            ? ahora.difference(limite_viernes).inMinutes
            : 0;

    final justificaciones_async = ref.watch(mis_justificaciones_proveedor);
    final hoy_str =
        "${ahora.year.toString().padLeft(4, '0')}-${ahora.month.toString().padLeft(2, '0')}-${ahora.day.toString().padLeft(2, '0')}";
    final tiene_permiso_viernes_aprobado =
        justificaciones_async.asData?.value.datos?.any((j) {
          final fecha_j = j['fecha_incidencia']?.toString().split('T')[0];
          final tipo_j = j['tipo_incidencia']?.toString() ?? '';
          final estado_j = j['estado']?.toString() ?? '';
          final es_tipo_viernes = tipo_j == 'escuela_lideres' ||
              tipo_j == 'asistencia_evento' ||
              ahora.weekday == DateTime.friday;
          final aprobado = estado_j == 'aprobado_administracion' ||
              estado_j == 'aprobada';
          return (fecha_j == hoy_str || es_tipo_viernes) && aprobado;
        }) ??
        false;

    final multa_estimada_real = tiene_permiso_viernes_aprobado
        ? 0
        : _calcularMultaViernes(minutos_retraso_actual);

    final puede_marcar = !estado_accion.isLoading && !_marcando_asistencia;

    return Scaffold(
      backgroundColor: _FONDO,
      appBar: const BarraSuperiorBumand(
        titulo: "Registro de asistencia",
        subtitulo: "Verificación por geolocalización",
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: () async {
              await _verificarVigenciaSedeTemporal();
              await _refrescarPerfilSilencioso();
              await _cargarLugaresPractica();
              await _cargarEventosServicio();
              await _escanearUbicacion();
            },
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                // 1. Selector Segmentado Horizontal de 3 Pilares (Fiel a 16.jpeg)
                _construirTabsSuperiores(),
                const SizedBox(height: 12),

                // Selector dinámico de eventos si está en Acción de Servicio y hay varios
                if (_tipo == TipoAsistencia.accionesServicio.valor &&
                    _eventos_servicio.length > 1) ...[
                  _construirSelectorEventosServicio(),
                  const SizedBox(height: 10),
                ],

                // 2. Tarjeta azul oscura del Radar con indicador de precisión GPS y reloj digital
                RadarGeocercaWidget(
                  escaneando: _escaneando_gps,
                  dentro_geocerca: _dentro_de_geocerca,
                  posicion: _posicion_actual,
                  distancia_m: _distancia_actual_m,
                  radio_m: _radio_tolerancia_m,
                  radio_efectivo_m: _radio_efectivo_m,
                  error_gps: _mensaje_error_gps,
                  hora_ingreso: _hora_marcada_ingreso,
                  hora_salida: _hora_marcada_salida,
                  nombre_lugar: nombre_lugar,
                  direccion_lugar: desc_lugar,
                  nombre_becario: nombre_becario,
                  es_sede_temporal: es_sede_temporal,
                  alSeleccionarLugar: _tipo == TipoAsistencia.practicas.valor
                      ? _mostrarDialogoSeleccionarAgencia
                      : (_tipo == TipoAsistencia.accionesServicio.valor
                          ? _mostrarDialogoSeleccionarLugarServicio
                          : null),
                ),
                if (_mensaje_error_gps != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.gps_off_rounded,
                          color: Color(0xFFDC2626),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _mensaje_error_gps!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF991B1B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            await _refrescarPerfilSilencioso();
                            await _cargarLugaresPractica();
                            await _escanearUbicacion();
                          },
                          icon: const Icon(
                            Icons.my_location_rounded,
                            size: 15,
                            color: BumandColores.azulMarinoProfundo,
                          ),
                          label: const Text(
                            "Reintentar",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: BumandColores.azulMarinoProfundo,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // 3. Botones de acción principales: Marcar ingreso (Azul) y Marcar salida (Borde Azul)
                _construirBotonesMarcacion(
                  puede_marcar: puede_marcar,
                  is_loading: estado_accion.isLoading || _marcando_asistencia,
                  lugar: lugar,
                ),
                if (!_dentro_de_geocerca && _posicion_actual != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF59E0B)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: Color(0xFFB45309),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "Distancia GPS actual: ${_distancia_actual_m?.round() ?? 0} m (fuera de radio efectivo ${_radio_efectivo_m.round()} m). Puedes registrar tu marcación con coordenadas GPS.",
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF92400E),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // 5. Advertencia de multas oficiales para Escuela de Líderes (Viernes pasadas 14:30 si NO tiene permiso)
                if (es_escuela_lideres_viernes &&
                    minutos_retraso_actual > 0 &&
                    !tiene_permiso_viernes_aprobado) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFF87171)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xFFDC2626),
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Retraso en Escuela de Líderes (Viernes) - Multa: Bs $multa_estimada_real.00",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: Color(0xFF991B1B),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "Hora de entrada: 14:30 • Retraso: $minutos_retraso_actual min.\nTabla oficial: 1–10 min = Bs 10 · 11–30 min = Bs 20 · 31–60 min = Bs 30 · >60 min = Bs 50",
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFFB91C1C),
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // 6. Banner interactivo de confirmación de puntualidad
                if (_banner_alerta_puntualidad != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _es_retraso
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _es_retraso
                            ? BumandColores.amarilloRadiante
                            : const Color(0xFF10B981),
                      ),
                    ),
                    child: Text(
                      _banner_alerta_puntualidad!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _es_retraso
                            ? const Color(0xFF92400E)
                            : const Color(0xFF065F46),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // 7. Acceso directo a Permisos y Justificaciones
                OutlinedButton.icon(
                  onPressed: () async {
                    final tipo_inicial = _tipo.contains('lider')
                        ? 'escuela_lideres'
                        : (_tipo.contains('servicio')
                            ? 'asistencia_evento'
                            : 'asistencia_practicas');
                    final enviado = await SolicitarJustificacionDialogo.mostrar(
                      context,
                      tipo_incidencia: tipo_inicial,
                    );
                    if (enviado == true && context.mounted) {
                      ref.invalidate(historial_asistencia_proveedor);
                      ref.invalidate(mis_justificaciones_proveedor);
                    }
                  },
                  icon: const Icon(
                    Icons.assignment_late_outlined,
                    size: 18,
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                  label: const Text(
                    "¿Incidencia o retraso? Solicitar Permiso / Justificación",
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: BumandColores.AZUL_DIACONIA,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: BumandColores.grisClaro),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          RafagaCelebracion(
            activo: _mostrar_celebracion,
            alTerminar: () => setState(() => _mostrar_celebracion = false),
          ),
        ],
      ),
    );
  }

  Widget _construirTabsSuperiores() {
    final opciones = [
      (TipoAsistencia.practicas.valor, "Prácticas"),
      (TipoAsistencia.escuelaLideres.valor, "Escuela de Líderes"),
      (TipoAsistencia.accionesServicio.valor, "Servicio"),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: opciones.map((opcion) {
          final seleccionado = _tipo == opcion.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _tipo = opcion.$1;
                  _banner_alerta_puntualidad = null;
                  _hora_marcada_ingreso = null;
                  _hora_marcada_salida = null;
                });
                _cargarMarcacionesHoy();
                if (opcion.$1 == TipoAsistencia.accionesServicio.valor) {
                  if (_eventos_servicio.isEmpty) {
                    _cargarEventosServicio();
                  } else if (_evento_servicio_activo != null) {
                    _aplicarEventoServicio(_evento_servicio_activo!);
                  } else {
                    final lugar_activo = _resolverLugarActivo();
                    if (_posicion_actual != null && lugar_activo != null) {
                      _evaluarGeocerca(_posicion_actual!, lugar_activo);
                    }
                    _escanearUbicacion(lugar_param: lugar_activo);
                  }
                } else {
                  final lugar_activo = _resolverLugarActivo();
                  if (_posicion_actual != null && lugar_activo != null) {
                    _evaluarGeocerca(_posicion_actual!, lugar_activo);
                  }
                  _escanearUbicacion(lugar_param: lugar_activo);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: seleccionado
                      ? BumandColores.azulMarinoProfundo
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  opcion.$2,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: seleccionado
                        ? Colors.white
                        : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _construirSelectorEventosServicio() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BumandColores.grisClaro),
      ),
      child: Row(
        children: [
          const Icon(Icons.event_available, color: BumandColores.azulMarinoProfundo, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _evento_servicio_activo?.id,
                isDense: true,
                isExpanded: true,
                items: _eventos_servicio.map((e) {
                  return DropdownMenuItem<int>(
                    value: e.id,
                    child: Text(
                      "${e.titulo} (${e.fecha})",
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (id) {
                  if (id != null) {
                    final ev = _eventos_servicio.firstWhere((e) => e.id == id);
                    _aplicarEventoServicio(ev);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirBotonesMarcacion({
    required bool puede_marcar,
    required bool is_loading,
    required Map<String, dynamic>? lugar,
  }) {
    return Column(
      children: [
        // Botón Marcar ingreso (Azul Primario)
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed: puede_marcar
                ? () => _marcar(ingreso: true, lugar: lugar)
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: BumandColores.azulMarinoProfundo,
              foregroundColor: Colors.white,
              elevation: 0,
              disabledBackgroundColor:
                  BumandColores.azulMarinoProfundo.withValues(alpha: 0.5),
              disabledForegroundColor: Colors.white70,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: is_loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.login_rounded, size: 20),
            label: const Text(
              "Marcar ingreso",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Botón Marcar salida (Blanco con Borde Azul)
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: puede_marcar
                ? () => _marcar(ingreso: false, lugar: lugar)
                : null,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: BumandColores.azulMarinoProfundo,
              side: const BorderSide(color: BumandColores.azulMarinoProfundo, width: 1.5),
              elevation: 0,
              disabledForegroundColor: Colors.grey.shade400,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.logout_rounded, size: 20),
            label: const Text(
              "Marcar salida",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AgenciaEvaluada {
  final Map<String, dynamic> sede;
  final double? distancia_m;
  final bool en_rango;
  final bool es_rotativa;
  final List<String> bloques;

  const _AgenciaEvaluada({
    required this.sede,
    required this.distancia_m,
    required this.en_rango,
    required this.es_rotativa,
    required this.bloques,
  });
}

class _SelectorAgenciaSheet extends StatefulWidget {
  final List<Map<String, dynamic>> sedes;
  final Position? posicion_actual;
  final Map<String, dynamic>? lugar_actual;
  final Map<String, dynamic>? lugar_asignado;
  final bool usa_sede_temporal;
  final AsistenciaRepositorio repositorio;
  final Future<void> Function(Map<String, dynamic> sede) alSeleccionar;
  final Future<void> Function() alVolverAsignada;

  const _SelectorAgenciaSheet({
    required this.sedes,
    required this.posicion_actual,
    required this.lugar_actual,
    required this.lugar_asignado,
    required this.usa_sede_temporal,
    required this.repositorio,
    required this.alSeleccionar,
    required this.alVolverAsignada,
  });

  @override
  State<_SelectorAgenciaSheet> createState() => _SelectorAgenciaSheetState();
}

class _SelectorAgenciaSheetState extends State<_SelectorAgenciaSheet> {
  final TextEditingController _controlador_busqueda = TextEditingController();
  String _consulta = '';

  @override
  void dispose() {
    _controlador_busqueda.dispose();
    super.dispose();
  }

  int? _idDe(Map<String, dynamic>? mapa) {
    if (mapa == null) return null;
    final raw = mapa['id'] ?? mapa['lugar_practica_id'];
    return raw is int ? raw : int.tryParse('${raw ?? ''}');
  }

  String _formatearDistancia(double metros) {
    if (metros < 1000) {
      return '${metros.round()} m';
    }
    return '${(metros / 1000).toStringAsFixed(1)} km';
  }

  List<_AgenciaEvaluada> _construirListaFiltrada() {
    final pos = widget.posicion_actual;
    final consulta_norm = _consulta.trim().toLowerCase();

    final evaluadas = <_AgenciaEvaluada>[];
    for (final sede_raw in widget.sedes) {
      final sede = AsistenciaRepositorio.normalizarLugarPractica(sede_raw);
      final bloques = AsistenciaRepositorio.normalizarBloquesSede(
        sede['bloques'],
      );
      if (consulta_norm.isNotEmpty) {
        final nombre = (sede['nombre'] ?? '').toString().toLowerCase();
        final direccion = (sede['direccion'] ?? '').toString().toLowerCase();
        final bloques_txt = bloques.join(' ').toLowerCase();
        if (!nombre.contains(consulta_norm) &&
            !direccion.contains(consulta_norm) &&
            !bloques_txt.contains(consulta_norm)) {
          continue;
        }
      }

      final es_rotativa = AsistenciaRepositorio.esSedeRotativa(sede);
      double? distancia_m;
      bool en_rango = false;
      if (pos != null) {
        if (es_rotativa) {
          en_rango = !pos.isMocked;
        } else {
          final lat = double.tryParse('${sede['latitud'] ?? ''}') ?? -16.500054;
          final lng = double.tryParse('${sede['longitud'] ?? ''}') ?? -68.173455;
          final radio = double.tryParse('${sede['radio_tolerancia_m'] ?? ''}') ??
              AsistenciaRepositorio.RADIO_MINIMO_OPERATIVO_M;
          distancia_m = widget.repositorio.calcularDistancia(
            posicion: pos,
            latitud_destino: lat,
            longitud_destino: lng,
          );
          en_rango = widget.repositorio.validarGeocerca(
            posicion: pos,
            latitud_destino: lat,
            longitud_destino: lng,
            radio_tolerancia_m: radio,
          );
        }
      }

      evaluadas.add(
        _AgenciaEvaluada(
          sede: sede,
          distancia_m: distancia_m,
          en_rango: en_rango,
          es_rotativa: es_rotativa,
          bloques: bloques,
        ),
      );
    }

    if (pos != null) {
      evaluadas.sort((a, b) {
        final da = a.distancia_m;
        final db = b.distancia_m;
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
    }

    return evaluadas;
  }

  @override
  Widget build(BuildContext context) {
    final filtradas = _construirListaFiltrada();
    final id_actual = _idDe(widget.lugar_actual);
    final id_asignado = _idDe(widget.lugar_asignado);
    final nombre_asignado =
        widget.lugar_asignado?['nombre']?.toString().trim();
    final altura_maxima = MediaQuery.of(context).size.height * 0.72;
    final padding_teclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: padding_teclado),
      child: SizedBox(
        height: altura_maxima,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: BumandColores.azulMarinoProfundo
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.swap_horiz_rounded,
                      color: BumandColores.azulMarinoProfundo,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Cambiar de sede",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: BumandColores.negro,
                          ),
                        ),
                        Text(
                          widget.posicion_actual != null
                              ? "Ordenadas por cercanía GPS · ${widget.sedes.length} sedes"
                              : "${widget.sedes.length} sedes institucionales disponibles",
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            if (widget.usa_sede_temporal && widget.lugar_asignado != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: ActionChip(
                  avatar: const Icon(
                    Icons.home_work_rounded,
                    size: 16,
                    color: BumandColores.azulMarinoProfundo,
                  ),
                  label: Text(
                    nombre_asignado != null && nombre_asignado.isNotEmpty
                        ? "Volver a mi sede asignada ($nombre_asignado)"
                        : "Volver a mi sede asignada",
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: BumandColores.azulMarinoProfundo,
                    ),
                  ),
                  backgroundColor:
                      BumandColores.azulMarinoProfundo.withValues(alpha: 0.08),
                  side: BorderSide(
                    color: BumandColores.azulMarinoProfundo
                        .withValues(alpha: 0.35),
                  ),
                  shape: const StadiumBorder(),
                  onPressed: widget.alVolverAsignada,
                ),
              ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _controlador_busqueda,
                onChanged: (valor) => setState(() => _consulta = valor),
                decoration: InputDecoration(
                  hintText: "Buscar agencia por nombre o dirección...",
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: Color(0xFF64748B),
                  ),
                  suffixIcon: _consulta.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _controlador_busqueda.clear();
                            setState(() => _consulta = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: BumandColores.fondo,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: BumandColores.grisClaro),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: BumandColores.grisClaro),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: BumandColores.azulMarinoProfundo,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),

            const Divider(height: 1),

            Expanded(
              child: filtradas.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _consulta.trim().isNotEmpty
                              ? 'No se encontraron agencias para "$_consulta".'
                              : 'No hay sedes disponibles en este momento.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      itemCount: filtradas.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final item = filtradas[i];
                        final ag = item.sede;
                        final id_ag = _idDe(ag);
                        final es_actual = (id_actual != null && id_ag != null)
                            ? id_actual == id_ag
                            : (widget.lugar_actual?['nombre'] == ag['nombre']);
                        final es_asignada =
                            id_asignado != null && id_ag == id_asignado;
                        final direccion = (ag['direccion'] ?? '').toString();
                        final bloques_texto = item.bloques.join(' · ');

                        final color_borde = es_actual
                            ? BumandColores.azulMarinoProfundo
                            : (item.en_rango && !item.es_rotativa
                                ? const Color(0xFF10B981)
                                : const Color(0xFFE2E8F0));
                        final color_fondo = es_actual
                            ? BumandColores.azulMarinoProfundo
                                .withValues(alpha: 0.06)
                            : (item.en_rango && !item.es_rotativa
                                ? const Color(0xFFECFDF5)
                                : Colors.white);

                        return Container(
                          decoration: BoxDecoration(
                            color: color_fondo,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: color_borde,
                              width: es_actual ? 1.5 : 1.0,
                            ),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => widget.alSeleccionar(ag),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      item.es_rotativa
                                          ? Icons.sync_alt_rounded
                                          : Icons.apartment_rounded,
                                      color: es_actual
                                          ? BumandColores.azulMarinoProfundo
                                          : (item.en_rango && !item.es_rotativa
                                              ? const Color(0xFF059669)
                                              : const Color(0xFF64748B)),
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  ag['nombre'].toString(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: es_actual ||
                                                            item.en_rango
                                                        ? FontWeight.bold
                                                        : FontWeight.w600,
                                                    color: es_actual
                                                        ? BumandColores
                                                            .azulMarinoProfundo
                                                        : BumandColores.negro,
                                                  ),
                                                ),
                                              ),
                                              if (es_asignada) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: BumandColores
                                                        .azulMarinoProfundo
                                                        .withValues(
                                                            alpha: 0.12),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                  ),
                                                  child: const Text(
                                                    "Asignada",
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: BumandColores
                                                          .azulMarinoProfundo,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (direccion.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 2),
                                              child: Text(
                                                direccion,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Color(0xFF64748B),
                                                ),
                                              ),
                                            ),
                                          if (bloques_texto.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 2),
                                              child: Text(
                                                bloques_texto,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  color: Color(0xFF475569),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (item.distancia_m != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: item.en_rango
                                                  ? const Color(0xFF10B981)
                                                  : const Color(0xFFF1F5F9),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              item.en_rango
                                                  ? "En rango · ${_formatearDistancia(item.distancia_m!)}"
                                                  : _formatearDistancia(
                                                      item.distancia_m!,
                                                    ),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: item.en_rango
                                                    ? Colors.white
                                                    : const Color(0xFF475569),
                                              ),
                                            ),
                                          )
                                        else if (item.es_rotativa)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: BumandColores.azulCieloSuave
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: const Text(
                                              "Rotativa",
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color:
                                                    BumandColores.azulPetroleo,
                                              ),
                                            ),
                                          ),
                                        if (es_actual)
                                          const Padding(
                                            padding: EdgeInsets.only(top: 4),
                                            child: Icon(
                                              Icons.check_circle_rounded,
                                              color: BumandColores
                                                  .azulMarinoProfundo,
                                              size: 18,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

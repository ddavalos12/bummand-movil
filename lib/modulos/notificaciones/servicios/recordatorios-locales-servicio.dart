import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_datos;
import 'package:timezone/timezone.dart' as tz;

import '../../autenticacion/modelos/usuario-modelo.dart';
import '../../eventos/modelos/evento.dart';
import '../modelos/recordatorio-programado-modelo.dart';
import 'calculador-recordatorios-servicio.dart';

abstract class AdaptadorNotificacionesLocales {
  Future<void> inicializar({bool solicitar_permisos = false});

  Future<void> programar(RecordatorioProgramadoModelo recordatorio);

  Future<void> cancelar(int id);

  Future<List<int>> obtenerIdsPendientes();
}

class AdaptadorFlutterLocalNotifications
    implements AdaptadorNotificacionesLocales {
  static const String CANAL_ASISTENCIA_ID = 'bumand_recordatorios_asistencia';
  static const String CANAL_ASISTENCIA_NOMBRE = 'Recordatorios de Asistencia';
  static const String CANAL_ASISTENCIA_DESCRIPCION =
      'Avisos automáticos 30, 20 y 10 minutos antes del inicio de tus jornadas y eventos.';

  static const String CANAL_PASAJES_ID = 'bumand_recordatorios_pasajes';
  static const String CANAL_PASAJES_NOMBRE = 'Recordatorios de Pasajes';
  static const String CANAL_PASAJES_DESCRIPCION =
      'Avisos automáticos 30, 20 y 10 minutos antes del cierre de jornada para registrar tus pasajes.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _inicializado = false;
  bool _zonas_inicializadas = false;
  bool _permisos_solicitados = false;
  bool _puede_alarmas_exactas = false;

  AdaptadorFlutterLocalNotifications({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  void _asegurarZonasHorarias() {
    if (_zonas_inicializadas) return;
    tz_datos.initializeTimeZones();
    tz.setLocalLocation(
      tz.getLocation(CalculadorRecordatoriosServicio.ZONA_HORARIA_BOLIVIA),
    );
    _zonas_inicializadas = true;
  }

  @override
  Future<void> inicializar({bool solicitar_permisos = false}) async {
    _asegurarZonasHorarias();
    if (kIsWeb) return;

    try {
      if (!_inicializado) {
        const configuracion_android =
            AndroidInitializationSettings('@mipmap/ic_launcher');
        final configuracion_ios = DarwinInitializationSettings(
          requestAlertPermission: solicitar_permisos,
          requestBadgePermission: solicitar_permisos,
          requestSoundPermission: solicitar_permisos,
        );
        final configuracion = InitializationSettings(
          android: configuracion_android,
          iOS: configuracion_ios,
        );
        await _plugin.initialize(settings: configuracion);

        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (android != null) {
          await android.createNotificationChannel(
            const AndroidNotificationChannel(
              CANAL_ASISTENCIA_ID,
              CANAL_ASISTENCIA_NOMBRE,
              description: CANAL_ASISTENCIA_DESCRIPCION,
              importance: Importance.high,
            ),
          );
          await android.createNotificationChannel(
            const AndroidNotificationChannel(
              CANAL_PASAJES_ID,
              CANAL_PASAJES_NOMBRE,
              description: CANAL_PASAJES_DESCRIPCION,
              importance: Importance.high,
            ),
          );
        }
        _inicializado = true;
      }

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        if (solicitar_permisos && !_permisos_solicitados) {
          _permisos_solicitados = true;
          await android.requestNotificationsPermission();
        }
        _puede_alarmas_exactas =
            (await android.canScheduleExactNotifications()) ?? false;
      }

      if (solicitar_permisos && !_permisos_solicitados) {
        _permisos_solicitados = true;
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await ios?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } on MissingPluginException {
      // Entorno de pruebas o plataforma sin implementación nativa activa.
    } on PlatformException {
      // Continuar sin interrumpir el flujo principal de la sesión.
    } catch (_) {}
  }

  @override
  Future<void> programar(RecordatorioProgramadoModelo recordatorio) async {
    if (kIsWeb) return;
    await inicializar();

    final es_asistencia =
        recordatorio.tipo == TipoRecordatorioProgramado.asistencia;
    final ubicacion_bolivia =
        tz.getLocation(CalculadorRecordatoriosServicio.ZONA_HORARIA_BOLIVIA);
    final fecha_programada = tz.TZDateTime.from(
      recordatorio.momento_disparo_utc,
      ubicacion_bolivia,
    );

    final detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        es_asistencia ? CANAL_ASISTENCIA_ID : CANAL_PASAJES_ID,
        es_asistencia ? CANAL_ASISTENCIA_NOMBRE : CANAL_PASAJES_NOMBRE,
        channelDescription: es_asistencia
            ? CANAL_ASISTENCIA_DESCRIPCION
            : CANAL_PASAJES_DESCRIPCION,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    final modo_preferido = _puede_alarmas_exactas
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final carga_util = jsonEncode({
      'tipo': recordatorio.tipo.name,
      'fecha_iso': recordatorio.fecha_iso,
      'minutos_antes': recordatorio.minutos_antes,
      if (recordatorio.evento_id != null) 'evento_id': recordatorio.evento_id,
    });

    try {
      await _plugin.zonedSchedule(
        id: recordatorio.id,
        title: recordatorio.titulo,
        body: recordatorio.mensaje,
        scheduledDate: fecha_programada,
        notificationDetails: detalles,
        androidScheduleMode: modo_preferido,
        payload: carga_util,
      );
    } on PlatformException {
      if (modo_preferido == AndroidScheduleMode.exactAllowWhileIdle) {
        _puede_alarmas_exactas = false;
        try {
          await _plugin.zonedSchedule(
            id: recordatorio.id,
            title: recordatorio.titulo,
            body: recordatorio.mensaje,
            scheduledDate: fecha_programada,
            notificationDetails: detalles,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: carga_util,
          );
        } catch (_) {}
      }
    } on MissingPluginException {
      // Sin canal nativo en entorno de pruebas.
    } catch (_) {}
  }

  @override
  Future<void> cancelar(int id) async {
    if (kIsWeb) return;
    try {
      await _plugin.cancel(id: id);
    } on MissingPluginException {
      // Sin canal nativo en entorno de pruebas.
    } catch (_) {}
  }

  @override
  Future<List<int>> obtenerIdsPendientes() async {
    if (kIsWeb) return const [];
    try {
      final pendientes = await _plugin.pendingNotificationRequests();
      return pendientes.map((item) => item.id).toList();
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
  }
}

class RecordatoriosLocalesServicio {
  static const String _CLAVE_IDS_PROGRAMADOS = 'recordatorios_locales_ids_v1';
  static const String _CLAVE_RESUMEN_PROGRAMADOS =
      'recordatorios_locales_resumen_v1';

  final AdaptadorNotificacionesLocales _adaptador;

  RecordatoriosLocalesServicio({
    AdaptadorNotificacionesLocales? adaptador,
  }) : _adaptador = adaptador ?? AdaptadorFlutterLocalNotifications();

  Future<void> inicializar({bool solicitar_permisos = false}) {
    return _adaptador.inicializar(solicitar_permisos: solicitar_permisos);
  }

  Future<List<RecordatorioProgramadoModelo>> reprogramarDesdeSesion({
    required UsuarioModelo? usuario,
    List<Evento> eventos_proximos = const [],
    EstadoRegistrosDia estado_registros = const EstadoRegistrosDia(),
    DateTime? ahora_referencia,
    bool solicitar_permisos = false,
    int dias_horizonte =
        CalculadorRecordatoriosServicio.DIAS_HORIZONTE_POR_DEFECTO,
  }) async {
    await _adaptador.inicializar(solicitar_permisos: solicitar_permisos);
    await _cancelarIdsPropiosPrevios();

    if (usuario == null || usuario.rol.toLowerCase().trim() != 'becario') {
      await _limpiarPersistencia();
      return const [];
    }

    final recordatorios = CalculadorRecordatoriosServicio.calcularRecordatorios(
      usuario: usuario,
      ahora_referencia: ahora_referencia ?? DateTime.now(),
      eventos_proximos: eventos_proximos,
      estado_registros: estado_registros,
      dias_horizonte: dias_horizonte,
    );

    final ids_programados = <int>[];
    for (final recordatorio in recordatorios) {
      await _adaptador.programar(recordatorio);
      ids_programados.add(recordatorio.id);
    }

    await _guardarPersistencia(ids_programados, recordatorios);
    return recordatorios;
  }

  Future<void> cancelarTodos() async {
    await _cancelarIdsPropiosPrevios();
    await _limpiarPersistencia();
  }

  Future<List<RecordatorioProgramadoModelo>> obtenerResumenProgramados({
    DateTime? ahora_referencia,
  }) async {
    final preferencias = await SharedPreferences.getInstance();
    final crudo = preferencias.getString(_CLAVE_RESUMEN_PROGRAMADOS);
    if (crudo == null || crudo.isEmpty) return const [];

    try {
      final lista = jsonDecode(crudo);
      if (lista is! List) return const [];
      final ahora_utc = (ahora_referencia ?? DateTime.now()).toUtc();
      return lista
          .whereType<Map>()
          .map(
            (e) => RecordatorioProgramadoModelo.desdeJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .where((r) => r.momento_disparo_utc.isAfter(ahora_utc))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _cancelarIdsPropiosPrevios() async {
    final ids_a_cancelar = <int>{};
    try {
      final preferencias = await SharedPreferences.getInstance();
      final guardados =
          preferencias.getStringList(_CLAVE_IDS_PROGRAMADOS) ?? const [];
      for (final texto in guardados) {
        final id = int.tryParse(texto);
        if (id != null &&
            CalculadorRecordatoriosServicio.esIdRecordatorioPropio(id)) {
          ids_a_cancelar.add(id);
        }
      }
    } catch (_) {}

    final pendientes = await _adaptador.obtenerIdsPendientes();
    for (final id in pendientes) {
      if (CalculadorRecordatoriosServicio.esIdRecordatorioPropio(id)) {
        ids_a_cancelar.add(id);
      }
    }

    for (final id in ids_a_cancelar) {
      await _adaptador.cancelar(id);
    }
  }

  Future<void> _guardarPersistencia(
    List<int> ids,
    List<RecordatorioProgramadoModelo> recordatorios,
  ) async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.setStringList(
        _CLAVE_IDS_PROGRAMADOS,
        ids.map((id) => id.toString()).toList(),
      );
      await preferencias.setString(
        _CLAVE_RESUMEN_PROGRAMADOS,
        jsonEncode(recordatorios.map((r) => r.aJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _limpiarPersistencia() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.remove(_CLAVE_IDS_PROGRAMADOS);
      await preferencias.remove(_CLAVE_RESUMEN_PROGRAMADOS);
    } catch (_) {}
  }
}

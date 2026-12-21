import '../../autenticacion/modelos/usuario-modelo.dart';
import '../../eventos/modelos/evento.dart';
import '../../pasajes/modelos/solicitud-pasaje-modelo.dart';
import '../modelos/recordatorio-programado-modelo.dart';

class _BloqueJornada {
  final OrigenJornadaRecordatorio origen;
  final String etiqueta;
  final int minutos_inicio;
  final int minutos_fin;
  final int? evento_id;

  const _BloqueJornada({
    required this.origen,
    required this.etiqueta,
    required this.minutos_inicio,
    required this.minutos_fin,
    this.evento_id,
  });
}

class CalculadorRecordatoriosServicio {
  static const String ZONA_HORARIA_BOLIVIA = 'America/La_Paz';
  static const int DESFASE_UTC_BOLIVIA_HORAS = -4;
  static const List<int> ANTICIPACIONES_MINUTOS = [30, 20, 10];
  static const int DIAS_HORIZONTE_POR_DEFECTO = 10;
  static const int MAXIMO_NOTIFICACIONES_PROGRAMADAS = 60;
  static const int ID_MINIMO_RECORDATORIO = 700000000;
  static const int ID_MAXIMO_RECORDATORIO = 799999999;

  static const int _MINUTOS_INICIO_ESCUELA_LIDERES = 14 * 60 + 30;
  static const int _MINUTOS_FIN_ESCUELA_LIDERES = 16 * 60 + 30;
  static const int _MINUTOS_INICIO_RESPALDO = 8 * 60 + 30;
  static const int _MINUTOS_FIN_RESPALDO = 12 * 60 + 30;
  static const int _DURACION_DEFECTO_PRACTICA_MIN = 240;

  static const Map<int, List<String>> _CLAVES_DIAS_SEMANA = {
    0: ['dom', 'domingo'],
    1: ['lun', 'lunes'],
    2: ['mar', 'martes'],
    3: ['mie', 'mié', 'miercoles', 'miércoles'],
    4: ['jue', 'jueves'],
    5: ['vie', 'viernes'],
    6: ['sab', 'sáb', 'sabado', 'sábado'],
  };

  static bool esIdRecordatorioPropio(int id) {
    return id >= ID_MINIMO_RECORDATORIO && id <= ID_MAXIMO_RECORDATORIO;
  }

  /// Convierte un instante a calendario de pared en America/La_Paz (UTC-4 fijo sin DST).
  static DateTime convertirACalendarioBolivia(DateTime instante) {
    return instante.toUtc().add(const Duration(hours: DESFASE_UTC_BOLIVIA_HORAS));
  }

  /// Convierte componentes de calendario en America/La_Paz a instante UTC exacto.
  static DateTime construirInstanteUtcDesdeBolivia({
    required int anio,
    required int mes,
    required int dia,
    required int hora,
    required int minuto,
  }) {
    return DateTime.utc(anio, mes, dia, hora, minuto)
        .subtract(const Duration(hours: DESFASE_UTC_BOLIVIA_HORAS));
  }

  static String formatearFechaIso(int anio, int mes, int dia) {
    final anio_str = anio.toString().padLeft(4, '0');
    final mes_str = mes.toString().padLeft(2, '0');
    final dia_str = dia.toString().padLeft(2, '0');
    return '$anio_str-$mes_str-$dia_str';
  }

  static String formatearHoraMinutos(int minutos_totales) {
    final normalizado = minutos_totales.clamp(0, 23 * 60 + 59);
    final hora = (normalizado ~/ 60).toString().padLeft(2, '0');
    final minuto = (normalizado % 60).toString().padLeft(2, '0');
    return '$hora:$minuto';
  }

  static int? parsearMinutosDesdeHora(String? texto) {
    if (texto == null) return null;
    final coincidencia = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?')
        .firstMatch(texto.trim());
    if (coincidencia == null) return null;
    final hora = int.tryParse(coincidencia.group(1) ?? '');
    final minuto = int.tryParse(coincidencia.group(2) ?? '');
    if (hora == null || minuto == null || hora < 0 || hora > 23 || minuto < 0 || minuto > 59) {
      return null;
    }
    return hora * 60 + minuto;
  }

  static ({int inicio, int fin})? parsearRangoHorario(String? rango) {
    if (rango == null) return null;
    final limpio = rango.trim();
    if (limpio.isEmpty || limpio == '-' || limpio == '—') return null;

    final coincidencias = RegExp(r'(\d{1,2}:\d{2})').allMatches(limpio).toList();
    if (coincidencias.isEmpty) return null;

    final inicio = parsearMinutosDesdeHora(coincidencias.first.group(1));
    if (inicio == null) return null;

    int fin;
    if (coincidencias.length >= 2) {
      final fin_parseado = parsearMinutosDesdeHora(coincidencias[1].group(1));
      fin = (fin_parseado != null && fin_parseado > inicio)
          ? fin_parseado
          : (inicio + _DURACION_DEFECTO_PRACTICA_MIN).clamp(0, 23 * 60 + 30);
    } else {
      fin = (inicio + _DURACION_DEFECTO_PRACTICA_MIN).clamp(0, 23 * 60 + 30);
    }

    return (inicio: inicio, fin: fin);
  }

  static int construirIdDeterminista({
    required int anio,
    required int mes,
    required int dia,
    required TipoRecordatorioProgramado tipo,
    required OrigenJornadaRecordatorio origen,
    required int minutos_antes,
    int indice_bloque = 0,
  }) {
    final codigo_fecha = (anio % 10) * 10000 + mes * 100 + dia;
    final codigo_categoria = tipo == TipoRecordatorioProgramado.pasajes
        ? 4
        : switch (origen) {
            OrigenJornadaRecordatorio.practicas ||
            OrigenJornadaRecordatorio.respaldo_institucional =>
              1,
            OrigenJornadaRecordatorio.escuela_lideres => 2,
            OrigenJornadaRecordatorio.evento => 3,
          };
    final codigo_anticipacion = switch (minutos_antes) {
      30 => 3,
      20 => 2,
      10 => 1,
      _ => 0,
    };
    final bloque_seguro = indice_bloque.clamp(0, 9);
    return ID_MINIMO_RECORDATORIO +
        codigo_fecha * 1000 +
        codigo_categoria * 100 +
        bloque_seguro * 10 +
        codigo_anticipacion;
  }

  static List<RecordatorioProgramadoModelo> calcularRecordatorios({
    required UsuarioModelo usuario,
    required DateTime ahora_referencia,
    List<Evento> eventos_proximos = const [],
    EstadoRegistrosDia estado_registros = const EstadoRegistrosDia(),
    int dias_horizonte = DIAS_HORIZONTE_POR_DEFECTO,
    int maximo_notificaciones = MAXIMO_NOTIFICACIONES_PROGRAMADAS,
  }) {
    if (usuario.rol.toLowerCase().trim() != 'becario') {
      return const [];
    }

    final ahora_utc = ahora_referencia.toUtc();
    final calendario_hoy = convertirACalendarioBolivia(ahora_utc);
    final fecha_base_bolivia = DateTime.utc(
      calendario_hoy.year,
      calendario_hoy.month,
      calendario_hoy.day,
    );

    final horarios_apoyo_activos = usuario.horarios_apoyo
        .where((h) => h.activo && h.dia_semana >= 0 && h.dia_semana <= 6)
        .toList();
    final tiene_horario_explicito = horarios_apoyo_activos.isNotEmpty ||
        _tieneHorarioSemanalValido(usuario.horario_semanal);

    final eventos_activos_por_fecha = <String, List<Evento>>{};
    for (final evento in eventos_proximos) {
      final estado = evento.estado.toLowerCase().trim();
      if (estado != 'programado' && estado != 'en_curso') continue;
      final fecha_limpia = evento.fecha.trim().split('T').first;
      if (fecha_limpia.length != 10) continue;
      eventos_activos_por_fecha.putIfAbsent(fecha_limpia, () => []).add(evento);
    }

    final texto_modalidad = _textoModalidadPasajes(usuario.modalidad_pasajes);
    final resultado = <RecordatorioProgramadoModelo>[];
    final ids_usados = <int>{};

    for (int desfase_dia = 0; desfase_dia <= dias_horizonte; desfase_dia++) {
      final fecha_dia = fecha_base_bolivia.add(Duration(days: desfase_dia));
      final anio = fecha_dia.year;
      final mes = fecha_dia.month;
      final dia = fecha_dia.day;
      final fecha_iso = formatearFechaIso(anio, mes, dia);
      // DateTime.weekday: 1=Lun..7=Dom -> convertimos a 0=Dom..6=Sáb del backend
      final dia_semana = fecha_dia.weekday % 7;

      final bloques_dia = <_BloqueJornada>[];

      if (tiene_horario_explicito) {
        final bloques_apoyo = _obtenerBloquesApoyoParaDia(
          horarios_apoyo_activos,
          dia_semana,
        );
        if (bloques_apoyo.isNotEmpty) {
          bloques_dia.addAll(bloques_apoyo);
        } else {
          final bloque_semanal = _obtenerBloqueSemanalParaDia(
            usuario.horario_semanal,
            dia_semana,
          );
          if (bloque_semanal != null) {
            bloques_dia.add(bloque_semanal);
          }
        }
      } else if (dia_semana >= 1 && dia_semana <= 5) {
        bloques_dia.add(
          const _BloqueJornada(
            origen: OrigenJornadaRecordatorio.respaldo_institucional,
            etiqueta: 'jornada de prácticas',
            minutos_inicio: _MINUTOS_INICIO_RESPALDO,
            minutos_fin: _MINUTOS_FIN_RESPALDO,
          ),
        );
      }

      final eventos_del_dia = eventos_activos_por_fecha[fecha_iso] ?? const [];
      bool existe_evento_escuela = false;
      for (final evento in eventos_del_dia) {
        final tipo_ev = evento.tipo_evento.toLowerCase();
        if (tipo_ev.contains('escuela_lideres') ||
            evento.titulo.toLowerCase().contains('escuela de líderes')) {
          existe_evento_escuela = true;
        }
        final inicio_ev = parsearMinutosDesdeHora(evento.hora_inicio);
        if (inicio_ev == null) continue;
        final fin_evento_crudo = parsearMinutosDesdeHora(evento.hora_fin);
        final fin_ev = (fin_evento_crudo != null && fin_evento_crudo > inicio_ev)
            ? fin_evento_crudo
            : (inicio_ev + 120).clamp(0, 23 * 60 + 30);

        bloques_dia.add(
          _BloqueJornada(
            origen: OrigenJornadaRecordatorio.evento,
            etiqueta: evento.titulo.trim().isNotEmpty
                ? evento.titulo.trim()
                : 'evento institucional',
            minutos_inicio: inicio_ev,
            minutos_fin: fin_ev,
            evento_id: evento.id,
          ),
        );
      }

      if (dia_semana == 5 && !existe_evento_escuela) {
        bloques_dia.add(
          const _BloqueJornada(
            origen: OrigenJornadaRecordatorio.escuela_lideres,
            etiqueta: 'Escuela de Líderes',
            minutos_inicio: _MINUTOS_INICIO_ESCUELA_LIDERES,
            minutos_fin: _MINUTOS_FIN_ESCUELA_LIDERES,
          ),
        );
      }

      if (bloques_dia.isEmpty) continue;

      int indice_practica = 0;
      int indice_evento = 0;
      int ultimo_minuto_cierre = -1;

      for (final bloque in bloques_dia) {
        if (bloque.minutos_fin > ultimo_minuto_cierre) {
          ultimo_minuto_cierre = bloque.minutos_fin;
        }

        final asistencia_completada = estado_registros.tieneAsistenciaRegistrada(
          fecha_iso: fecha_iso,
          origen: bloque.origen,
          evento_id: bloque.evento_id,
        );

        final indice_bloque = switch (bloque.origen) {
          OrigenJornadaRecordatorio.practicas ||
          OrigenJornadaRecordatorio.respaldo_institucional =>
            indice_practica++,
          OrigenJornadaRecordatorio.evento => indice_evento++,
          OrigenJornadaRecordatorio.escuela_lideres => 0,
        };

        if (asistencia_completada) continue;

        final instante_inicio_utc = construirInstanteUtcDesdeBolivia(
          anio: anio,
          mes: mes,
          dia: dia,
          hora: bloque.minutos_inicio ~/ 60,
          minuto: bloque.minutos_inicio % 60,
        );
        final hora_objetivo = formatearHoraMinutos(bloque.minutos_inicio);

        for (final minutos_antes in ANTICIPACIONES_MINUTOS) {
          final momento_disparo = instante_inicio_utc.subtract(
            Duration(minutes: minutos_antes),
          );
          if (!momento_disparo.isAfter(ahora_utc)) continue;

          final id = construirIdDeterminista(
            anio: anio,
            mes: mes,
            dia: dia,
            tipo: TipoRecordatorioProgramado.asistencia,
            origen: bloque.origen,
            minutos_antes: minutos_antes,
            indice_bloque: indice_bloque,
          );
          if (!ids_usados.add(id)) continue;

          resultado.add(
            RecordatorioProgramadoModelo(
              id: id,
              tipo: TipoRecordatorioProgramado.asistencia,
              origen: bloque.origen,
              fecha_iso: fecha_iso,
              hora_objetivo: hora_objetivo,
              minutos_antes: minutos_antes,
              momento_disparo_utc: momento_disparo,
              titulo: 'Recordatorio de asistencia ($minutos_antes min)',
              mensaje:
                  'En $minutos_antes minutos inicia tu ${bloque.etiqueta} ($hora_objetivo). No olvides registrar tu asistencia en BUMAND.',
              etiqueta_jornada: bloque.etiqueta,
              clave_deduplicacion:
                  'asistencia_${bloque.origen.name}_${fecha_iso}_${indice_bloque}_$minutos_antes',
              evento_id: bloque.evento_id,
            ),
          );
        }
      }

      if (ultimo_minuto_cierre > 0 &&
          !estado_registros.tienePasajesRegistrados(fecha_iso)) {
        final instante_cierre_utc = construirInstanteUtcDesdeBolivia(
          anio: anio,
          mes: mes,
          dia: dia,
          hora: ultimo_minuto_cierre ~/ 60,
          minuto: ultimo_minuto_cierre % 60,
        );
        final hora_cierre = formatearHoraMinutos(ultimo_minuto_cierre);

        for (final minutos_antes in ANTICIPACIONES_MINUTOS) {
          final momento_disparo = instante_cierre_utc.subtract(
            Duration(minutes: minutos_antes),
          );
          if (!momento_disparo.isAfter(ahora_utc)) continue;

          final id = construirIdDeterminista(
            anio: anio,
            mes: mes,
            dia: dia,
            tipo: TipoRecordatorioProgramado.pasajes,
            origen: bloques_dia.first.origen,
            minutos_antes: minutos_antes,
          );
          if (!ids_usados.add(id)) continue;

          resultado.add(
            RecordatorioProgramadoModelo(
              id: id,
              tipo: TipoRecordatorioProgramado.pasajes,
              origen: bloques_dia.first.origen,
              fecha_iso: fecha_iso,
              hora_objetivo: hora_cierre,
              minutos_antes: minutos_antes,
              momento_disparo_utc: momento_disparo,
              titulo: 'Recordatorio de pasajes ($minutos_antes min)',
              mensaje:
                  'Faltan $minutos_antes minutos para el cierre de tu jornada ($hora_cierre). No olvides registrar tus pasajes de $texto_modalidad en BUMAND.',
              etiqueta_jornada: 'Cierre de jornada',
              clave_deduplicacion: 'pasajes_${fecha_iso}_$minutos_antes',
            ),
          );
        }
      }
    }

    resultado.sort(
      (a, b) => a.momento_disparo_utc.compareTo(b.momento_disparo_utc),
    );

    if (resultado.length > maximo_notificaciones) {
      return resultado.sublist(0, maximo_notificaciones);
    }
    return resultado;
  }

  static EstadoRegistrosDia extraerEstadoRegistrosDesdeListas({
    List<Map<String, dynamic>> historial_asistencias = const [],
    List<SolicitudPasajeModelo> solicitudes_pasajes = const [],
    List<Evento> eventos = const [],
  }) {
    final fechas_practicas = <String>{};
    final fechas_escuela = <String>{};
    final eventos_asistidos = <int>{};
    final fechas_pasajes = <String>{};

    for (final registro in historial_asistencias) {
      final fecha_cruda =
          (registro['fecha'] ?? registro['created_at'] ?? '').toString().trim();
      final fecha_iso = _extraerFechaIso(fecha_cruda);
      if (fecha_iso == null) continue;

      final tipo_crudo = (registro['tipo'] ?? registro['tipo_asistencia'] ?? 'practicas')
          .toString()
          .toLowerCase()
          .trim();

      if (tipo_crudo.contains('escuela')) {
        fechas_escuela.add(fecha_iso);
      } else {
        fechas_practicas.add(fecha_iso);
      }
    }

    for (final evento in eventos) {
      if (evento.mi_asistencia != null) {
        eventos_asistidos.add(evento.id);
      }
    }

    for (final solicitud in solicitudes_pasajes) {
      for (final recorrido in solicitud.recorridos) {
        final fecha_iso = formatearFechaIso(
          recorrido.fecha.year,
          recorrido.fecha.month,
          recorrido.fecha.day,
        );
        fechas_pasajes.add(fecha_iso);
      }
    }

    return EstadoRegistrosDia(
      fechas_asistencia_practicas: fechas_practicas,
      fechas_asistencia_escuela_lideres: fechas_escuela,
      eventos_asistidos_ids: eventos_asistidos,
      fechas_pasajes_registrados: fechas_pasajes,
    );
  }

  static bool _tieneHorarioSemanalValido(Map<String, String>? horario_semanal) {
    if (horario_semanal == null || horario_semanal.isEmpty) return false;
    for (final valor in horario_semanal.values) {
      if (parsearRangoHorario(valor) != null) return true;
    }
    return false;
  }

  static List<_BloqueJornada> _obtenerBloquesApoyoParaDia(
    List<HorarioApoyoSesion> horarios_apoyo,
    int dia_semana,
  ) {
    final bloques = <_BloqueJornada>[];
    for (final horario in horarios_apoyo) {
      if (horario.dia_semana != dia_semana) continue;
      final inicio = parsearMinutosDesdeHora(horario.hora_inicio);
      if (inicio == null) continue;
      final fin_crudo = parsearMinutosDesdeHora(horario.hora_fin);
      final fin = (fin_crudo != null && fin_crudo > inicio)
          ? fin_crudo
          : (inicio + _DURACION_DEFECTO_PRACTICA_MIN).clamp(0, 23 * 60 + 30);
      final turno_texto = (horario.turno ?? '').trim();
      final etiqueta = turno_texto.isNotEmpty
          ? 'jornada de prácticas ($turno_texto)'
          : 'jornada de prácticas';
      bloques.add(
        _BloqueJornada(
          origen: OrigenJornadaRecordatorio.practicas,
          etiqueta: etiqueta,
          minutos_inicio: inicio,
          minutos_fin: fin,
        ),
      );
    }
    return bloques;
  }

  static _BloqueJornada? _obtenerBloqueSemanalParaDia(
    Map<String, String>? horario_semanal,
    int dia_semana,
  ) {
    if (horario_semanal == null || horario_semanal.isEmpty) return null;
    final claves_validas = _CLAVES_DIAS_SEMANA[dia_semana] ?? const [];
    for (final entrada in horario_semanal.entries) {
      final clave_norm = entrada.key.trim().toLowerCase();
      if (!claves_validas.contains(clave_norm)) continue;
      final rango = parsearRangoHorario(entrada.value);
      if (rango == null) continue;
      return _BloqueJornada(
        origen: OrigenJornadaRecordatorio.practicas,
        etiqueta: 'jornada de prácticas',
        minutos_inicio: rango.inicio,
        minutos_fin: rango.fin,
      );
    }
    return null;
  }

  static String? _extraerFechaIso(String valor) {
    final coincidencia = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(valor);
    return coincidencia?.group(1);
  }

  static String _textoModalidadPasajes(String modalidad) {
    final limpia = modalidad.toLowerCase().trim();
    if (limpia == 'solo_ida') {
      return 'solo ida';
    }
    return 'ida y vuelta';
  }
}

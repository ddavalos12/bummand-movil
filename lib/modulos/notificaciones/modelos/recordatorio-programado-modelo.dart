enum TipoRecordatorioProgramado {
  asistencia,
  pasajes,
}

enum OrigenJornadaRecordatorio {
  practicas,
  escuela_lideres,
  evento,
  respaldo_institucional,
}

class RecordatorioProgramadoModelo {
  final int id;
  final TipoRecordatorioProgramado tipo;
  final OrigenJornadaRecordatorio origen;
  final String fecha_iso;
  final String hora_objetivo;
  final int minutos_antes;
  final DateTime momento_disparo_utc;
  final String titulo;
  final String mensaje;
  final String etiqueta_jornada;
  final String clave_deduplicacion;
  final int? evento_id;

  const RecordatorioProgramadoModelo({
    required this.id,
    required this.tipo,
    required this.origen,
    required this.fecha_iso,
    required this.hora_objetivo,
    required this.minutos_antes,
    required this.momento_disparo_utc,
    required this.titulo,
    required this.mensaje,
    required this.etiqueta_jornada,
    required this.clave_deduplicacion,
    this.evento_id,
  });

  factory RecordatorioProgramadoModelo.desdeJson(Map<String, dynamic> json) {
    final tipo_texto = (json['tipo'] ?? 'asistencia').toString();
    final origen_texto = (json['origen'] ?? 'practicas').toString();
    return RecordatorioProgramadoModelo(
      id: (json['id'] as num).toInt(),
      tipo: tipo_texto == 'pasajes'
          ? TipoRecordatorioProgramado.pasajes
          : TipoRecordatorioProgramado.asistencia,
      origen: OrigenJornadaRecordatorio.values.firstWhere(
        (valor) => valor.name == origen_texto,
        orElse: () => OrigenJornadaRecordatorio.practicas,
      ),
      fecha_iso: (json['fecha_iso'] ?? '').toString(),
      hora_objetivo: (json['hora_objetivo'] ?? '').toString(),
      minutos_antes: (json['minutos_antes'] as num).toInt(),
      momento_disparo_utc: DateTime.parse(
        json['momento_disparo_utc'].toString(),
      ).toUtc(),
      titulo: (json['titulo'] ?? '').toString(),
      mensaje: (json['mensaje'] ?? '').toString(),
      etiqueta_jornada: (json['etiqueta_jornada'] ?? '').toString(),
      clave_deduplicacion: (json['clave_deduplicacion'] ?? '').toString(),
      evento_id: (json['evento_id'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> aJson() {
    return {
      'id': id,
      'tipo': tipo.name,
      'origen': origen.name,
      'fecha_iso': fecha_iso,
      'hora_objetivo': hora_objetivo,
      'minutos_antes': minutos_antes,
      'momento_disparo_utc': momento_disparo_utc.toUtc().toIso8601String(),
      'titulo': titulo,
      'mensaje': mensaje,
      'etiqueta_jornada': etiqueta_jornada,
      'clave_deduplicacion': clave_deduplicacion,
      if (evento_id != null) 'evento_id': evento_id,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecordatorioProgramadoModelo &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          tipo == other.tipo &&
          origen == other.origen &&
          fecha_iso == other.fecha_iso &&
          hora_objetivo == other.hora_objetivo &&
          minutos_antes == other.minutos_antes &&
          momento_disparo_utc == other.momento_disparo_utc &&
          clave_deduplicacion == other.clave_deduplicacion &&
          evento_id == other.evento_id;

  @override
  int get hashCode => Object.hash(
    id,
    tipo,
    origen,
    fecha_iso,
    hora_objetivo,
    minutos_antes,
    momento_disparo_utc,
    clave_deduplicacion,
    evento_id,
  );
}

class EstadoRegistrosDia {
  final Set<String> fechas_asistencia_practicas;
  final Set<String> fechas_asistencia_escuela_lideres;
  final Set<int> eventos_asistidos_ids;
  final Set<String> fechas_pasajes_registrados;

  const EstadoRegistrosDia({
    this.fechas_asistencia_practicas = const {},
    this.fechas_asistencia_escuela_lideres = const {},
    this.eventos_asistidos_ids = const {},
    this.fechas_pasajes_registrados = const {},
  });

  bool tieneAsistenciaRegistrada({
    required String fecha_iso,
    required OrigenJornadaRecordatorio origen,
    int? evento_id,
  }) {
    if (origen == OrigenJornadaRecordatorio.evento) {
      return evento_id != null && eventos_asistidos_ids.contains(evento_id);
    }
    if (origen == OrigenJornadaRecordatorio.escuela_lideres) {
      return fechas_asistencia_escuela_lideres.contains(fecha_iso);
    }
    return fechas_asistencia_practicas.contains(fecha_iso);
  }

  bool tienePasajesRegistrados(String fecha_iso) {
    return fechas_pasajes_registrados.contains(fecha_iso);
  }
}

class DetalleModuloEvaluacion {
  final int modulo_id;
  final String nombre;
  final String evaluador_rol;
  final double peso_porcentaje;
  final double puntaje; // 0 - 100
  final double contribucion_ponderada;
  final String estado; // "pendiente", "en_revision_administracion", "completado", "observado"
  final String? observaciones;
  final double? promedio_academico;
  final String? archivo_record_academico;
  final String? archivo_historial_academico;
  final Map<String, dynamic>? documentos;

  const DetalleModuloEvaluacion({
    required this.modulo_id,
    required this.nombre,
    required this.evaluador_rol,
    required this.peso_porcentaje,
    required this.puntaje,
    required this.contribucion_ponderada,
    required this.estado,
    this.observaciones,
    this.promedio_academico,
    this.archivo_record_academico,
    this.archivo_historial_academico,
    this.documentos,
  });

  factory DetalleModuloEvaluacion.desdeJson(Map<String, dynamic> json) {
    final docs_raw = json["documentos"];
    final prom_raw = json["promedio_academico"] ??
        (docs_raw is Map ? docs_raw["promedio_academico"] : null);
    return DetalleModuloEvaluacion(
      modulo_id: json["modulo_id"] is int
          ? json["modulo_id"]
          : int.tryParse(json["modulo_id"]?.toString() ?? "0") ?? 0,
      nombre: json["nombre"]?.toString() ?? "Módulo formativo",
      evaluador_rol: json["evaluador_rol"]?.toString() ?? "Evaluador",
      peso_porcentaje:
          double.tryParse(json["peso_porcentaje"]?.toString() ?? "0") ?? 0.0,
      puntaje: double.tryParse(json["puntaje"]?.toString() ?? "0") ?? 0.0,
      contribucion_ponderada: double.tryParse(
            json["contribucion_ponderada"]?.toString() ?? "0",
          ) ??
          0.0,
      estado: json["estado"]?.toString() ?? "pendiente",
      observaciones: json["observaciones"]?.toString(),
      promedio_academico:
          prom_raw != null ? double.tryParse(prom_raw.toString()) : null,
      archivo_record_academico: json["archivo_record_academico"]?.toString(),
      archivo_historial_academico:
          json["archivo_historial_academico"]?.toString(),
      documentos: docs_raw is Map
          ? Map<String, dynamic>.from(docs_raw)
          : null,
    );
  }

  Map<String, dynamic> aJson() => {
    "modulo_id": modulo_id,
    "nombre": nombre,
    "evaluador_rol": evaluador_rol,
    "peso_porcentaje": peso_porcentaje,
    "puntaje": puntaje,
    "contribucion_ponderada": contribucion_ponderada,
    "estado": estado,
    "observaciones": observaciones,
    if (promedio_academico != null) "promedio_academico": promedio_academico,
    if (archivo_record_academico != null)
      "archivo_record_academico": archivo_record_academico,
    if (archivo_historial_academico != null)
      "archivo_historial_academico": archivo_historial_academico,
    if (documentos != null) "documentos": documentos,
  };
}

class EvaluacionConsolidadaModelo {
  final int becario_id;
  final int periodo_id;
  final String periodo_nombre;
  final double total_porcentual; // 0 - 100 pts
  final double total_vigesimal; // 0 - 20 pts
  final int modulos_evaluados;
  final int total_modulos;
  final List<DetalleModuloEvaluacion> desglose_modulos;

  const EvaluacionConsolidadaModelo({
    required this.becario_id,
    required this.periodo_id,
    this.periodo_nombre = "Gestión Semestral Activa",
    required this.total_porcentual,
    required this.total_vigesimal,
    required this.modulos_evaluados,
    this.total_modulos = 5,
    required this.desglose_modulos,
  });

  factory EvaluacionConsolidadaModelo.desdeJson(Map<String, dynamic> json) {
    final modulos_json =
        (json["desglose_modulos"] as List?) ??
        (json["detalles"] as List?) ??
        [];
    final modulos = modulos_json
        .whereType<Map>()
        .map(
          (m) => DetalleModuloEvaluacion.desdeJson(
            Map<String, dynamic>.from(m),
          ),
        )
        .toList();

    final total_porcentual_raw =
        json["total_porcentual"] ?? json["calificacion_total_100"];
    final total_vigesimal_raw =
        json["total_vigesimal"] ?? json["calificacion_vigesimal"];

    return EvaluacionConsolidadaModelo(
      becario_id: json["becario_id"] is int
          ? json["becario_id"]
          : int.tryParse(json["becario_id"]?.toString() ?? "0") ?? 0,
      periodo_id: json["periodo_id"] is int
          ? json["periodo_id"]
          : int.tryParse(json["periodo_id"]?.toString() ?? "0") ?? 0,
      periodo_nombre:
          (json["periodo_nombre"]?.toString().trim().isNotEmpty == true)
              ? json["periodo_nombre"].toString().trim()
              : "Periodo Activo",
      total_porcentual:
          double.tryParse(total_porcentual_raw?.toString() ?? "0") ?? 0.0,
      total_vigesimal:
          double.tryParse(total_vigesimal_raw?.toString() ?? "0") ?? 0.0,
      modulos_evaluados: json["modulos_evaluados"] is int
          ? json["modulos_evaluados"]
          : modulos.where((m) {
              final e = m.estado.toLowerCase();
              return e == "completada" ||
                  e == "completado" ||
                  e == "aprobado" ||
                  e == "aprobada";
            }).length,
      total_modulos: json["total_modulos"] is int
          ? json["total_modulos"]
          : (modulos.isNotEmpty ? modulos.length : 5),
      desglose_modulos: modulos,
    );
  }

  static EvaluacionConsolidadaModelo modeloVacio({
    int becario_id = 0,
    int periodo_id = 0,
    String periodo_nombre = "Periodo Activo",
  }) {
    return EvaluacionConsolidadaModelo(
      becario_id: becario_id,
      periodo_id: periodo_id,
      periodo_nombre: periodo_nombre,
      total_porcentual: 0.0,
      total_vigesimal: 0.0,
      modulos_evaluados: 0,
      total_modulos: 5,
      desglose_modulos: const [
        DetalleModuloEvaluacion(
          modulo_id: 1,
          nombre: "Liderazgo en la Iglesia (Formulario F-03)",
          evaluador_rol: "Pastor de la Congregación",
          peso_porcentaje: 25,
          puntaje: 0.0,
          contribucion_ponderada: 0.0,
          estado: "pendiente",
          observaciones: "Evaluación pastoral pendiente de recepción.",
        ),
        DetalleModuloEvaluacion(
          modulo_id: 2,
          nombre: "Autoevaluación Académica",
          evaluador_rol: "Estudiante Becario",
          peso_porcentaje: 20,
          puntaje: 0.0,
          contribucion_ponderada: 0.0,
          estado: "pendiente",
          observaciones: "Autoevaluación del estudiante pendiente.",
        ),
        DetalleModuloEvaluacion(
          modulo_id: 3,
          nombre: "Evaluación del Mentor / Prácticas",
          evaluador_rol: "Mentor Diaconía",
          peso_porcentaje: 25,
          puntaje: 0.0,
          contribucion_ponderada: 0.0,
          estado: "pendiente",
          observaciones: "Evaluación del mentor de agencia pendiente.",
        ),
        DetalleModuloEvaluacion(
          modulo_id: 4,
          nombre: "Evaluación Escuela de Líderes",
          evaluador_rol: "Facilitador Pastoral",
          peso_porcentaje: 15,
          puntaje: 0.0,
          contribucion_ponderada: 0.0,
          estado: "pendiente",
          observaciones: "Calificación de Escuela de Líderes pendiente.",
        ),
        DetalleModuloEvaluacion(
          modulo_id: 5,
          nombre: "Evaluación Socioeconómica",
          evaluador_rol: "Trabajador Social",
          peso_porcentaje: 15,
          puntaje: 0.0,
          contribucion_ponderada: 0.0,
          estado: "pendiente",
          observaciones: "Evaluación socioeconómica pendiente de revisión.",
        ),
      ],
    );
  }
}

class BecarioAsignadoModulo3Modelo {
  final int becario_id;
  final String nombre;
  final String carrera;
  final String universidad;
  final String agencia;
  final String estado_evaluacion; // "pendiente", "completada"
  final double? puntaje_actual;
  final Map<String, dynamic>? evaluacion_previa;
  final int? supervisor_id;

  const BecarioAsignadoModulo3Modelo({
    required this.becario_id,
    required this.nombre,
    required this.carrera,
    this.universidad = "",
    required this.agencia,
    required this.estado_evaluacion,
    this.puntaje_actual,
    this.evaluacion_previa,
    this.supervisor_id,
  });

  factory BecarioAsignadoModulo3Modelo.desdeJson(Map<String, dynamic> json) {
    final becario_map = json['becario'] is Map ? json['becario'] as Map : null;
    final sup_raw = json['supervisor_id'] ??
        json['supervisorId'] ??
        json['mentor_id'] ??
        json['mentorId'] ??
        becario_map?['supervisor_id'] ??
        becario_map?['mentor_id'];
    return BecarioAsignadoModulo3Modelo(
      becario_id: json['becario_id'] is int
          ? json['becario_id']
          : int.tryParse(json['becario_id']?.toString() ?? '0') ?? 0,
      nombre: json['nombre']?.toString() ?? '',
      carrera: json['carrera']?.toString() ?? '',
      universidad: json['universidad']?.toString() ?? '',
      agencia: json['agencia']?.toString() ?? '',
      estado_evaluacion: json['estado_evaluacion']?.toString() ?? 'pendiente',
      puntaje_actual: json['puntaje_actual'] != null
          ? double.tryParse(json['puntaje_actual'].toString())
          : null,
      evaluacion_previa: json['evaluacion_previa'] is Map<String, dynamic>
          ? json['evaluacion_previa'] as Map<String, dynamic>
          : null,
      supervisor_id: sup_raw is int
          ? sup_raw
          : int.tryParse(sup_raw?.toString() ?? ''),
    );
  }

  Map<String, dynamic> aJson() => {
    'becario_id': becario_id,
    'nombre': nombre,
    'carrera': carrera,
    'universidad': universidad,
    'agencia': agencia,
    'estado_evaluacion': estado_evaluacion,
    'puntaje_actual': puntaje_actual,
    'evaluacion_previa': evaluacion_previa,
    if (supervisor_id != null) 'supervisor_id': supervisor_id,
  };
}

class ArchivoEvidenciaLideresModelo {
  final String id;
  final String url;
  final String nombre;
  final String? tamano;
  final String? fecha_subida;

  const ArchivoEvidenciaLideresModelo({
    required this.id,
    required this.url,
    required this.nombre,
    this.tamano,
    this.fecha_subida,
  });

  factory ArchivoEvidenciaLideresModelo.desdeJson(
    Map<String, dynamic> json, {
    int indice_respaldo = 0,
  }) {
    final url_val = (json['url'] ?? json['archivo_url'] ?? '').toString().trim();
    final id_raw = json['id']?.toString().trim();
    final nombre_raw = (json['nombre'] ?? json['nombre_archivo'])?.toString().trim();
    final tamano_raw = (json['tamano'] ?? json['tamano_archivo'])?.toString().trim();
    final fecha_raw = (json['fecha_subida'] ?? json['fecha_entrega'])?.toString().trim();
    return ArchivoEvidenciaLideresModelo(
      id: (id_raw != null && id_raw.isNotEmpty)
          ? id_raw
          : 'ev-$indice_respaldo-${url_val.hashCode}',
      url: url_val,
      nombre: (nombre_raw != null && nombre_raw.isNotEmpty)
          ? nombre_raw
          : 'Evidencia.pdf',
      tamano: (tamano_raw != null && tamano_raw.isNotEmpty) ? tamano_raw : null,
      fecha_subida:
          (fecha_raw != null && fecha_raw.isNotEmpty) ? fecha_raw : null,
    );
  }

  Map<String, dynamic> aJson() => {
    'id': id,
    'url': url,
    'nombre': nombre,
    if (tamano != null) 'tamano': tamano,
    if (fecha_subida != null) 'fecha_subida': fecha_subida,
  };
}

class TareaEscuelaLideresModelo {
  final int numero;
  final int? entrega_id;
  final String tema;
  final String descripcion;
  final double ponderacion;
  final String estado; // "pendiente", "entregado", "revisado", "observado"
  final String? evidencia_nombre;
  final String? archivo_evidencia_url;
  final List<ArchivoEvidenciaLideresModelo> archivos_evidencia;
  final String? fecha_limite;
  final String? fecha_entrega;
  final double? puntaje_obtenido; // 0 - 100 pts
  final String? retroalimentacion;
  final List<Map<String, String>> lecturas_pdf;
  final List<Map<String, String>> enlaces_lectura;

  const TareaEscuelaLideresModelo({
    required this.numero,
    this.entrega_id,
    required this.tema,
    required this.descripcion,
    required this.ponderacion,
    required this.estado,
    this.evidencia_nombre,
    this.archivo_evidencia_url,
    this.archivos_evidencia = const [],
    this.fecha_limite,
    this.fecha_entrega,
    this.puntaje_obtenido,
    this.retroalimentacion,
    this.lecturas_pdf = const [],
    this.enlaces_lectura = const [],
  });

  factory TareaEscuelaLideresModelo.desdeJson(Map<String, dynamic> json) {
    final num_raw = json['numero'] ?? json['tarea_numero'] ?? 1;
    final num_parsed = num_raw is int
        ? num_raw
        : int.tryParse(num_raw.toString()) ?? 1;
    final tema_val =
        (json['tema'] ?? json['titulo_tarea'] ?? json['titulo'])?.toString();
    final desc_val =
        (json['descripcion'] ?? json['instrucciones'])?.toString();
    final pond_raw = json['ponderacion'] ??
        json['ponderacion_maxima'] ??
        0;
    final entrega_id_raw = json['entrega_id'] ?? json['id'];

    final List<Map<String, String>> pdfs = [];
    final pdfs_raw = json['lecturas_pdf'];
    if (pdfs_raw is List) {
      for (final item in pdfs_raw) {
        if (item is Map) {
          final url = (item['url'] ?? item['archivo_url'] ?? item['ruta'] ?? '')
              .toString()
              .trim();
          if (url.isNotEmpty) {
            pdfs.add({
              'nombre': (item['nombre'] ?? item['titulo'] ?? 'Material PDF')
                  .toString(),
              'url': url,
            });
          }
        } else if (item is String && item.trim().isNotEmpty) {
          final url = item.trim();
          pdfs.add({
            'nombre': url.split('/').last,
            'url': url,
          });
        }
      }
    }
    final pdf_individual = json['lectura_pdf_url']?.toString().trim() ?? '';
    if (pdf_individual.isNotEmpty &&
        !pdfs.any((p) => p['url'] == pdf_individual)) {
      pdfs.add({
        'nombre': (json['lectura_pdf_nombre'] ?? 'Lectura PDF').toString(),
        'url': pdf_individual,
      });
    }

    final List<Map<String, String>> enlaces = [];
    final enlaces_raw = json['enlaces_lectura'];
    if (enlaces_raw is List) {
      for (final item in enlaces_raw) {
        if (item is Map) {
          final url = (item['url'] ?? item['enlace'] ?? '').toString().trim();
          if (url.isNotEmpty) {
            enlaces.add({
              'titulo': (item['titulo'] ?? item['nombre'] ?? url).toString(),
              'url': url,
            });
          }
        } else if (item is String && item.trim().isNotEmpty) {
          final url = item.trim();
          enlaces.add({
            'titulo': url,
            'url': url,
          });
        }
      }
    }
    final enlace_individual = json['enlace_lectura']?.toString().trim() ?? '';
    if (enlace_individual.isNotEmpty &&
        !enlaces.any((e) => e['url'] == enlace_individual)) {
      enlaces.add({
        'titulo': 'Enlace de lectura',
        'url': enlace_individual,
      });
    }

    final List<ArchivoEvidenciaLideresModelo> lista_evidencias = [];
    final urls_vistas = <String>{};
    final evidencias_raw = json['archivos_evidencia'];
    if (evidencias_raw is List) {
      for (var i = 0; i < evidencias_raw.length; i++) {
        final item = evidencias_raw[i];
        if (item is Map) {
          final parsed = ArchivoEvidenciaLideresModelo.desdeJson(
            Map<String, dynamic>.from(item),
            indice_respaldo: i,
          );
          if (parsed.url.isNotEmpty && !urls_vistas.contains(parsed.url)) {
            urls_vistas.add(parsed.url);
            lista_evidencias.add(parsed);
          }
        }
      }
    }
    final url_legacy =
        (json['archivo_evidencia_url'] ?? json['archivo_url'])?.toString().trim();
    if (lista_evidencias.isEmpty && url_legacy != null && url_legacy.isNotEmpty) {
      lista_evidencias.add(
        ArchivoEvidenciaLideresModelo(
          id: 'legacy-${entrega_id_raw ?? num_parsed}',
          url: url_legacy,
          nombre:
              (json['evidencia_nombre'] ?? json['nombre_archivo'] ?? json['archivo_nombre'])
                  ?.toString()
                  .trim()
                  .isNotEmpty == true
                  ? (json['evidencia_nombre'] ?? json['nombre_archivo'] ?? json['archivo_nombre'])
                      .toString()
                      .trim()
                  : 'Evidencia.pdf',
          tamano: (json['tamano_archivo'] ?? json['archivo_tamano'])?.toString(),
          fecha_subida: json['fecha_entrega']?.toString(),
        ),
      );
    }

    final primero = lista_evidencias.isNotEmpty ? lista_evidencias.first : null;

    return TareaEscuelaLideresModelo(
      numero: num_parsed,
      entrega_id: entrega_id_raw is int
          ? entrega_id_raw
          : int.tryParse(entrega_id_raw?.toString() ?? ''),
      tema: (tema_val != null && tema_val.trim().isNotEmpty)
          ? tema_val
          : 'Tarea sin título',
      descripcion: (desc_val != null && desc_val.trim().isNotEmpty)
          ? desc_val
          : '',
      ponderacion: double.tryParse(pond_raw.toString()) ?? 0.0,
      estado: json['estado']?.toString() ?? 'pendiente',
      evidencia_nombre: primero?.nombre ??
          (json['evidencia_nombre'] ?? json['nombre_archivo'])?.toString(),
      archivo_evidencia_url: primero?.url ?? json['archivo_evidencia_url']?.toString(),
      archivos_evidencia: lista_evidencias,
      fecha_limite: json['fecha_limite']?.toString(),
      fecha_entrega: json['fecha_entrega']?.toString(),
      puntaje_obtenido: (json['calificacion_100'] ?? json['puntaje_obtenido']) != null
          ? double.tryParse((json['calificacion_100'] ?? json['puntaje_obtenido']).toString())
          : null,
      retroalimentacion:
          (json['retroalimentacion'] ?? json['comentario_revisor'])?.toString(),
      lecturas_pdf: pdfs,
      enlaces_lectura: enlaces,
    );
  }

  Map<String, dynamic> aJson() => {
    'numero': numero,
    if (entrega_id != null) 'entrega_id': entrega_id,
    'tema': tema,
    'descripcion': descripcion,
    'ponderacion': ponderacion,
    'estado': estado,
    'evidencia_nombre': evidencia_nombre,
    if (archivo_evidencia_url != null)
      'archivo_evidencia_url': archivo_evidencia_url,
    'archivos_evidencia': archivos_evidencia.map((a) => a.aJson()).toList(),
    if (fecha_limite != null) 'fecha_limite': fecha_limite,
    'fecha_entrega': fecha_entrega,
    'puntaje_obtenido': puntaje_obtenido,
    'retroalimentacion': retroalimentacion,
    'lecturas_pdf': lecturas_pdf,
    'enlaces_lectura': enlaces_lectura,
  };

  TareaEscuelaLideresModelo copiarCon({
    int? numero,
    int? entrega_id,
    String? tema,
    String? descripcion,
    double? ponderacion,
    String? estado,
    String? evidencia_nombre,
    String? archivo_evidencia_url,
    List<ArchivoEvidenciaLideresModelo>? archivos_evidencia,
    String? fecha_limite,
    String? fecha_entrega,
    double? puntaje_obtenido,
    String? retroalimentacion,
    List<Map<String, String>>? lecturas_pdf,
    List<Map<String, String>>? enlaces_lectura,
  }) {
    return TareaEscuelaLideresModelo(
      numero: numero ?? this.numero,
      entrega_id: entrega_id ?? this.entrega_id,
      tema: tema ?? this.tema,
      descripcion: descripcion ?? this.descripcion,
      ponderacion: ponderacion ?? this.ponderacion,
      estado: estado ?? this.estado,
      evidencia_nombre: evidencia_nombre ?? this.evidencia_nombre,
      archivo_evidencia_url:
          archivo_evidencia_url ?? this.archivo_evidencia_url,
      archivos_evidencia: archivos_evidencia ?? this.archivos_evidencia,
      fecha_limite: fecha_limite ?? this.fecha_limite,
      fecha_entrega: fecha_entrega ?? this.fecha_entrega,
      puntaje_obtenido: puntaje_obtenido ?? this.puntaje_obtenido,
      retroalimentacion: retroalimentacion ?? this.retroalimentacion,
      lecturas_pdf: lecturas_pdf ?? this.lecturas_pdf,
      enlaces_lectura: enlaces_lectura ?? this.enlaces_lectura,
    );
  }
}


import 'dart:convert';

class HorarioApoyoSesion {
  final int? id;
  final int dia_semana;
  final String hora_inicio;
  final String hora_fin;
  final String? turno;
  final bool activo;

  const HorarioApoyoSesion({
    this.id,
    required this.dia_semana,
    required this.hora_inicio,
    required this.hora_fin,
    this.turno,
    this.activo = true,
  });

  factory HorarioApoyoSesion.desdeJson(Map<String, dynamic> json) {
    final dia_crudo = json['dia_semana'] ?? json['diaSemana'];
    final dia_valor = dia_crudo is int
        ? dia_crudo
        : int.tryParse(dia_crudo?.toString() ?? '') ?? -1;
    final id_crudo = json['id'];
    return HorarioApoyoSesion(
      id: id_crudo is int ? id_crudo : int.tryParse(id_crudo?.toString() ?? ''),
      dia_semana: dia_valor,
      hora_inicio: (json['hora_inicio'] ?? json['horaInicio'] ?? '').toString().trim(),
      hora_fin: (json['hora_fin'] ?? json['horaFin'] ?? '').toString().trim(),
      turno: json['turno']?.toString(),
      activo: json['activo'] == null ? true : json['activo'] == true,
    );
  }

  Map<String, dynamic> aJson() {
    return {
      if (id != null) 'id': id,
      'dia_semana': dia_semana,
      'hora_inicio': hora_inicio,
      'hora_fin': hora_fin,
      if (turno != null) 'turno': turno,
      'activo': activo,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HorarioApoyoSesion &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          dia_semana == other.dia_semana &&
          hora_inicio == other.hora_inicio &&
          hora_fin == other.hora_fin &&
          turno == other.turno &&
          activo == other.activo;

  @override
  int get hashCode =>
      Object.hash(id, dia_semana, hora_inicio, hora_fin, turno, activo);
}

class UsuarioModelo {
  final int id;
  final int? becario_id;
  final String nombre;
  final String correo;
  final String rol;
  final String token;
  final String? correo_alternativo;
  final List<String> correos_adicionales;
  final String modalidad_pasajes;
  final Map<String, dynamic>? configuracion_pasajes_actividades;
  final Map<String, String>? horario_semanal;
  final List<HorarioApoyoSesion> horarios_apoyo;
  final String? telefono;
  final String? direccion;
  final String? carrera;
  final String? semestre;
  final String? ci;
  final String? universidad;
  final String estado;

  const UsuarioModelo({
    required this.id,
    this.becario_id,
    required this.nombre,
    required this.correo,
    required this.rol,
    required this.token,
    this.correo_alternativo,
    this.correos_adicionales = const [],
    this.modalidad_pasajes = 'ida_y_vuelta',
    this.configuracion_pasajes_actividades,
    this.horario_semanal,
    this.horarios_apoyo = const [],
    this.telefono,
    this.direccion,
    this.carrera,
    this.semestre,
    this.ci,
    this.universidad,
    this.estado = 'activo',
  });

  factory UsuarioModelo.desdeJson(Map<String, dynamic> json) {
    final mapa_usuario = json['usuario'] as Map<String, dynamic>? ??
        json['user'] as Map<String, dynamic>?;
    final token_valor = (json['token'] ?? json['access_token'] ?? '') as String;

    Map<String, dynamic>? carga_jwt;
    if (token_valor.isNotEmpty) {
      carga_jwt = _decodificarJwt(token_valor);
    }

    final id_valor = mapa_usuario?['id'] as int? ??
        json['id'] as int? ??
        carga_jwt?['sub'] as int? ??
        0;

    final becario_mapa = mapa_usuario?['becario'] ?? json['becario'];
    final dynamic becario_id_raw = mapa_usuario?['becario_id'] ??
        json['becario_id'] ??
        carga_jwt?['becario_id'] ??
        (becario_mapa is Map ? becario_mapa['id'] : null);
    final int? becario_id_valor = becario_id_raw is int
        ? becario_id_raw
        : int.tryParse(becario_id_raw?.toString() ?? '');

    final correo_valor = mapa_usuario?['correo'] as String? ??
        json['correo'] as String? ??
        carga_jwt?['correo'] as String? ??
        '';

    final nombre_valor = mapa_usuario?['nombre'] as String? ??
        json['nombre'] as String? ??
        (correo_valor.isNotEmpty ? correo_valor.split('@').first : '');

    final rol_valor = mapa_usuario?['rol'] as String? ??
        json['rol'] as String? ??
        carga_jwt?['rol'] as String? ??
        'becario';

    final correo_alternativo_valor =
        mapa_usuario?['correo_alternativo'] as String? ??
            mapa_usuario?['correoAlternativo'] as String? ??
            json['correo_alternativo'] as String? ??
            json['correoAlternativo'] as String? ??
            carga_jwt?['correo_alternativo'] as String?;

    final lista_correos_raw = mapa_usuario?['correos_adicionales'] ??
        mapa_usuario?['correosAdicionales'] ??
        json['correos_adicionales'] ??
        json['correosAdicionales'] ??
        carga_jwt?['correos_adicionales'];
    final List<String> correos_adicionales_valor = lista_correos_raw is List
        ? lista_correos_raw
            .map((e) => e is Map ? (e['correo']?.toString() ?? '') : e.toString())
            .where((c) => c.isNotEmpty)
            .toList()
        : const [];

    final modalidad_pasajes_valor = (mapa_usuario?['modalidad_pasajes'] ??
            json['modalidad_pasajes'] ??
            (becario_mapa is Map ? becario_mapa['modalidad_pasajes'] : null) ??
            carga_jwt?['modalidad_pasajes'] ??
            'ida_y_vuelta')
        .toString();

    final config_pasajes_cruda = mapa_usuario?['configuracion_pasajes_actividades'] ??
        json['configuracion_pasajes_actividades'] ??
        (becario_mapa is Map ? becario_mapa['configuracion_pasajes_actividades'] : null);
    final config_pasajes_valor = config_pasajes_cruda is Map
        ? Map<String, dynamic>.from(config_pasajes_cruda)
        : null;

    final horario_semanal_crudo = mapa_usuario?['horario_semanal'] ??
        json['horario_semanal'] ??
        (becario_mapa is Map ? becario_mapa['horario_semanal'] : null);
    Map<String, String>? horario_semanal_valor;
    if (horario_semanal_crudo is Map) {
      final mapa_limpio = <String, String>{};
      horario_semanal_crudo.forEach((clave, valor) {
        final texto = valor?.toString().trim() ?? '';
        if (texto.isNotEmpty) {
          mapa_limpio[clave.toString().trim()] = texto;
        }
      });
      if (mapa_limpio.isNotEmpty) {
        horario_semanal_valor = mapa_limpio;
      }
    }

    final horarios_apoyo_crudos = mapa_usuario?['horarios_apoyo'] ??
        json['horarios_apoyo'] ??
        (becario_mapa is Map ? becario_mapa['horarios_apoyo'] : null);
    final List<HorarioApoyoSesion> horarios_apoyo_valor = horarios_apoyo_crudos is List
        ? horarios_apoyo_crudos
            .whereType<Map>()
            .map((e) => HorarioApoyoSesion.desdeJson(Map<String, dynamic>.from(e)))
            .where((h) => h.dia_semana >= 0 && h.dia_semana <= 6 && h.hora_inicio.isNotEmpty)
            .toList()
        : const [];

    final telefono_valor = mapa_usuario?['telefono'] as String? ??
        mapa_usuario?['celular'] as String? ??
        json['telefono'] as String? ??
        json['celular'] as String?;

    final direccion_valor = mapa_usuario?['direccion'] as String? ??
        json['direccion'] as String?;

    final carrera_valor = mapa_usuario?['carrera'] as String? ??
        json['carrera'] as String?;

    final semestre_valor = mapa_usuario?['semestre'] as String? ??
        json['semestre'] as String?;

    final ci_valor = mapa_usuario?['ci'] as String? ??
        json['ci'] as String?;

    final universidad_valor = mapa_usuario?['universidad'] as String? ??
        json['universidad'] as String?;

    final estado_valor = (mapa_usuario?['estado'] ?? json['estado'] ?? 'activo').toString();

    return UsuarioModelo(
      id: id_valor,
      becario_id: becario_id_valor,
      nombre: nombre_valor,
      correo: correo_valor,
      rol: rol_valor,
      token: token_valor,
      correo_alternativo: correo_alternativo_valor,
      correos_adicionales: correos_adicionales_valor,
      modalidad_pasajes: modalidad_pasajes_valor,
      configuracion_pasajes_actividades: config_pasajes_valor,
      horario_semanal: horario_semanal_valor,
      horarios_apoyo: horarios_apoyo_valor,
      telefono: telefono_valor,
      direccion: direccion_valor,
      carrera: carrera_valor,
      semestre: semestre_valor,
      ci: ci_valor,
      universidad: universidad_valor,
      estado: estado_valor,
    );
  }

  static Map<String, dynamic>? _decodificarJwt(String token) {
    try {
      final partes = token.split('.');
      if (partes.length != 3) return null;
      final normalizado = base64Url.normalize(partes[1]);
      final decodificado = utf8.decode(base64Url.decode(normalizado));
      return jsonDecode(decodificado) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> aJson() {
    return {
      'id': id,
      'becario_id': becario_id,
      'nombre': nombre,
      'correo': correo,
      'rol': rol,
      'token': token,
      'correo_alternativo': correo_alternativo,
      'correos_adicionales': correos_adicionales,
      'modalidad_pasajes': modalidad_pasajes,
      'configuracion_pasajes_actividades': configuracion_pasajes_actividades,
      'horario_semanal': horario_semanal,
      'horarios_apoyo': horarios_apoyo.map((h) => h.aJson()).toList(),
      'telefono': telefono,
      'direccion': direccion,
      'carrera': carrera,
      'semestre': semestre,
      'ci': ci,
      'universidad': universidad,
      'estado': estado,
    };
  }

  UsuarioModelo copiarCon({
    int? id,
    int? becario_id,
    String? nombre,
    String? correo,
    String? rol,
    String? token,
    String? correo_alternativo,
    List<String>? correos_adicionales,
    String? modalidad_pasajes,
    Map<String, dynamic>? configuracion_pasajes_actividades,
    Map<String, String>? horario_semanal,
    List<HorarioApoyoSesion>? horarios_apoyo,
    String? telefono,
    String? direccion,
    String? carrera,
    String? semestre,
    String? ci,
    String? universidad,
    String? estado,
  }) {
    return UsuarioModelo(
      id: id ?? this.id,
      becario_id: becario_id ?? this.becario_id,
      nombre: nombre ?? this.nombre,
      correo: correo ?? this.correo,
      rol: rol ?? this.rol,
      token: token ?? this.token,
      correo_alternativo: correo_alternativo ?? this.correo_alternativo,
      correos_adicionales: correos_adicionales ?? this.correos_adicionales,
      modalidad_pasajes: modalidad_pasajes ?? this.modalidad_pasajes,
      configuracion_pasajes_actividades: configuracion_pasajes_actividades ?? this.configuracion_pasajes_actividades,
      horario_semanal: horario_semanal ?? this.horario_semanal,
      horarios_apoyo: horarios_apoyo ?? this.horarios_apoyo,
      telefono: telefono ?? this.telefono,
      direccion: direccion ?? this.direccion,
      carrera: carrera ?? this.carrera,
      semestre: semestre ?? this.semestre,
      ci: ci ?? this.ci,
      universidad: universidad ?? this.universidad,
      estado: estado ?? this.estado,
    );
  }

  static bool _listasIguales(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UsuarioModelo &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          becario_id == other.becario_id &&
          nombre == other.nombre &&
          correo == other.correo &&
          rol == other.rol &&
          token == other.token &&
          correo_alternativo == other.correo_alternativo &&
          _listasIguales(correos_adicionales, other.correos_adicionales);

  @override
  int get hashCode =>
      id.hashCode ^
      becario_id.hashCode ^
      nombre.hashCode ^
      correo.hashCode ^
      rol.hashCode ^
      token.hashCode ^
      correo_alternativo.hashCode ^
      Object.hashAll(correos_adicionales);
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/constantes/api-constantes.dart';
import '../../../nucleo/errores/error-bumand.dart';
import '../../../nucleo/utilidades/filtro-mentor.dart';
import '../../../nucleo/utilidades/resultado.dart';
import '../modelos/evaluacion-modelo.dart';
import '../modelos/pregunta-bienestar-modelo.dart';

class EvaluacionesRepositorio {
  final http.Client? cliente;

  EvaluacionesRepositorio({this.cliente});

  http.Client _obtenerCliente() => cliente ?? http.Client();

  Future<String?> _obtenerToken() async {
    final preferencias = await SharedPreferences.getInstance();
    return preferencias.getString('token');
  }

  Future<int> _resolverBecarioId([int? becario_id]) async {
    if (becario_id != null && becario_id > 0) return becario_id;
    final preferencias = await SharedPreferences.getInstance();
    final id_guardado = preferencias.getInt('usuario_id');
    if (id_guardado != null && id_guardado > 0) {
      return id_guardado;
    }
    throw Exception('Sesión de usuario no encontrada.');
  }

  Future<Map<String, String>> _cabeceras() async {
    final token = await _obtenerToken();
    return {
      "Content-Type": "application/json",
      if (token != null) "Authorization": "Bearer $token",
    };
  }

  Future<Resultado<EvaluacionConsolidadaModelo>> obtenerEvaluacionConsolidada({
    required int becario_id,
    int periodo_id = 0,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/becario/$becario_id/periodo/$periodo_id/calificacion-total';

      final respuesta = await cliente_http.get(
        Uri.parse(ruta),
        headers: cabeceras,
      );

      if (respuesta.statusCode == 200) {
        final mapa = jsonDecode(respuesta.body) as Map<String, dynamic>;
        return Resultado.exitoso(EvaluacionConsolidadaModelo.desdeJson(mapa));
      }

      if (respuesta.statusCode == 404) {
        return Resultado.exitoso(
          EvaluacionConsolidadaModelo.modeloVacio(
            becario_id: becario_id,
            periodo_id: periodo_id,
          ),
        );
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/api/evaluaciones/becario/$becario_id/periodo/$periodo_id/calificacion-total',
          metodo: 'GET',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<List<PreguntaBienestarModelo>>> obtenerCuestionarioBienestar() async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/api/evaluaciones/cuestionario-bienestar';

      final respuesta = await cliente_http
          .get(Uri.parse(ruta), headers: cabeceras)
          .timeout(const Duration(seconds: 12));

      if (respuesta.statusCode == 200) {
        final cuerpo = jsonDecode(respuesta.body);
        if (cuerpo is List) {
          final preguntas = cuerpo
              .map((p) => PreguntaBienestarModelo.desdeJson(p as Map<String, dynamic>))
              .toList();
          return Resultado.exitoso(preguntas);
        }
      }

      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/evaluaciones/cuestionario-bienestar',
          metodo: 'GET',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<void>> enviarEvaluacionSocioeconomica({
    required int becario_id,
    required int periodo_id,
    required Map<String, dynamic> respuestas,
    String? observaciones,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/api/evaluaciones/receptor/socioeconomica';

      final cuerpo = {
        'becario_id': id_real,
        'periodo_id': periodo_id,
        'respuestas': respuestas,
        if (observaciones != null && observaciones.isNotEmpty)
          'observaciones': observaciones,
      };

      final respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 20));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        return Resultado.exitoso(null);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('Error de conexión al enviar evaluación socioeconómica: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> obtenerMiQrModulo3() async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/api/evaluaciones/modulo-3/mi-qr';
      final respuesta = await cliente_http
          .get(Uri.parse(ruta), headers: cabeceras)
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode == 200) {
        final datos = jsonDecode(respuesta.body) as Map<String, dynamic>;
        return Resultado.exitoso(datos);
      }
      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('No se pudo obtener el código QR del expediente: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> solicitarCodigoTutor({
    int becario_id = 1,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/evaluaciones/tutor/solicitar-codigo';

      final respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode({'becario_id': becario_id}),
          )
          .timeout(const Duration(seconds: 4));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final datos = jsonDecode(respuesta.body) as Map<String, dynamic>;
        return Resultado.exitoso({
          'enviado': datos['enviado'] ?? true,
          'codigo': datos['codigo']?.toString(),
          'supervisor_nombre': (datos['supervisor_nombre'] ?? '').toString(),
          'supervisor_correo': (datos['supervisor_correo'] ?? '').toString(),
          'expira_en_minutos': datos['expira_en_minutos'] ?? 10,
          'mensaje': datos['mensaje'] ??
              'Se envió una notificación con el código de verificación a su supervisor.',
        });
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/evaluaciones/modulo-3/solicitar-codigo',
          metodo: 'POST',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> verificarCodigoTutor({
    int becario_id = 1,
    String? codigo,
    String? correo,
    String? contrasena,
  }) async {
    final cliente_http = _obtenerCliente();
    String? codigo_normalizado;
    if (codigo != null && codigo.trim().isNotEmpty) {
      final solo_digitos = codigo.replaceAll(RegExp(r'\D'), '');
      codigo_normalizado = solo_digitos.length > 6
          ? solo_digitos.substring(0, 6)
          : (solo_digitos.isNotEmpty ? solo_digitos : codigo.trim());
    }

    try {
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/evaluaciones/tutor/verificar-codigo';

      final cuerpo = <String, dynamic>{
        'becario_id': becario_id,
        if (codigo_normalizado != null && codigo_normalizado.isNotEmpty)
          'codigo': codigo_normalizado,
        if (correo != null && correo.trim().isNotEmpty) 'correo': correo.trim(),
        if (contrasena != null && contrasena.isNotEmpty)
          'contrasena': contrasena,
      };

      final respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final datos = jsonDecode(respuesta.body) as Map<String, dynamic>;
        return Resultado.exitoso(datos);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('No se pudo verificar con el servidor: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<List<BecarioAsignadoModulo3Modelo>>> obtenerBecariosAsignadosModulo3({
    int? usuario_id,
    bool es_mentor = false,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/evaluaciones/modulo-3/becarios-asignados';

      final respuesta = await cliente_http
          .get(Uri.parse(ruta), headers: cabeceras)
          .timeout(const Duration(seconds: 4));

      if (respuesta.statusCode == 200) {
        final cuerpo = jsonDecode(respuesta.body);
        if (cuerpo is List) {
          var lista = cuerpo
              .whereType<Map>()
              .map((b) => BecarioAsignadoModulo3Modelo.desdeJson(
                    Map<String, dynamic>.from(b),
                  ))
              .toList();
          if (es_mentor && usuario_id != null && lista.isNotEmpty) {
            final tiene_supervisor_id = lista.any((b) => b.supervisor_id != null);
            if (tiene_supervisor_id) {
              lista = lista
                  .where((b) => b.supervisor_id == usuario_id)
                  .toList();
            } else {
              final ids_asignados = await FiltroMentor.obtenerIdsBecariosAsignados(
                cliente: cliente,
                mentor_id: usuario_id,
              );
              if (ids_asignados != null) {
                lista = lista
                    .where((b) => ids_asignados.contains(b.becario_id))
                    .toList();
              }
            }
          }
          return Resultado.exitoso(lista);
        }
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/api/evaluaciones/modulo-3/becarios-asignados',
          metodo: 'GET',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<void>> enviarEvaluacionMentorQr({
    required int becario_id,
    required int periodo_id,
    required String supervisor_nombre,
    required Map<String, dynamic> respuestas,
    Map<String, dynamic>? calificaciones_1_18,
    String? pregunta_19_apoyo,
    String? pregunta_20_destacado,
    String? pregunta_21_sugerencias,
    String? observaciones,
    String modalidad_llenado = 'celular_estudiante',
    String? codigo_verificacion,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/receptor/mentor-qr';

      final cuerpo = <String, dynamic>{
        'becario_id': becario_id,
        'periodo_id': periodo_id,
        'supervisor_nombre': supervisor_nombre,
        'modalidad_llenado': modalidad_llenado,
        'respuestas': respuestas,
      };
      if (codigo_verificacion != null && codigo_verificacion.isNotEmpty) {
        cuerpo['codigo_verificacion'] = codigo_verificacion;
      }
      if (calificaciones_1_18 != null) {
        cuerpo['calificaciones_1_18'] = calificaciones_1_18;
      }
      if (pregunta_19_apoyo != null) {
        cuerpo['pregunta_19_apoyo'] = pregunta_19_apoyo;
      }
      if (pregunta_20_destacado != null) {
        cuerpo['pregunta_20_destacado'] = pregunta_20_destacado;
      }
      if (pregunta_21_sugerencias != null) {
        cuerpo['pregunta_21_sugerencias'] = pregunta_21_sugerencias;
      }
      if (observaciones != null && observaciones.isNotEmpty) {
        cuerpo['observaciones'] = observaciones;
      }

      final respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 20));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        return Resultado.exitoso(null);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/evaluaciones/receptor/mentor-qr',
          metodo: 'POST',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>?>> subirDocumentoAcademico({
    required int periodo_id,
    required String tipo_documento,
    required List<int> bytes,
    required String nombre_archivo,
  }) async {
    try {
      final token = await _obtenerToken();
      final ruta = '${ApiConstantes.RUTA_BASE}/api/evaluaciones/academica/subir-documento';

      final peticion = http.MultipartRequest('POST', Uri.parse(ruta));
      if (token != null) {
        peticion.headers['Authorization'] = 'Bearer $token';
      }
      peticion.fields['periodo_id'] = periodo_id.toString();
      peticion.fields['tipo_documento'] = tipo_documento;

      peticion.files.add(
        http.MultipartFile.fromBytes(
          'archivo',
          bytes,
          filename: nombre_archivo,
        ),
      );

      final respuesta_stream = await peticion.send().timeout(const Duration(seconds: 8));
      final respuesta = await http.Response.fromStream(respuesta_stream);

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        try {
          final decodificado = jsonDecode(respuesta.body);
          if (decodificado is Map) {
            return Resultado.exitoso(Map<String, dynamic>.from(decodificado));
          }
        } catch (_) {}
        return Resultado.exitoso(null);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('Error de conexión al subir el documento: $e');
    }
  }

  Future<Resultado<Map<String, dynamic>?>> enviarPromedioAcademico({
    int? becario_id,
    required int periodo_id,
    required double promedio_academico,
    String? archivo_record_academico,
    String? archivo_historial_academico,
    String? observaciones,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/api/evaluaciones/receptor/academica';

      final cuerpo = <String, dynamic>{
        'becario_id': id_real,
        'periodo_id': periodo_id,
        'promedio_academico': promedio_academico,
        if (archivo_record_academico != null &&
            archivo_record_academico.trim().isNotEmpty)
          'archivo_record_academico': archivo_record_academico.trim(),
        if (archivo_historial_academico != null &&
            archivo_historial_academico.trim().isNotEmpty)
          'archivo_historial_academico': archivo_historial_academico.trim(),
        if (observaciones != null && observaciones.trim().isNotEmpty)
          'observaciones': observaciones.trim(),
      };

      final respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 12));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        try {
          final decodificado = jsonDecode(respuesta.body);
          if (decodificado is Map) {
            return Resultado.exitoso(Map<String, dynamic>.from(decodificado));
          }
        } catch (_) {}
        return Resultado.exitoso(null);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido(
        'Error de conexión al registrar el promedio académico: $e',
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<List<TareaEscuelaLideresModelo>>> obtenerTareasEscuelaLideres({
    int? becario_id,
    int? periodo_id,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();
      final sufijo_periodo = periodo_id != null ? '&periodo_id=$periodo_id' : '';
      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tareas?becario_id=$id_real$sufijo_periodo';

      final respuesta = await cliente_http
          .get(Uri.parse(ruta), headers: cabeceras)
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode == 200) {
        final cuerpo = jsonDecode(respuesta.body);
        final List<dynamic>? lista_raw = cuerpo is List
            ? cuerpo
            : (cuerpo is Map && cuerpo['tareas'] is List
                ? cuerpo['tareas'] as List<dynamic>
                : null);
        if (lista_raw != null) {
          final tareas = lista_raw
              .map((t) => TareaEscuelaLideresModelo.desdeJson(
                    Map<String, dynamic>.from(t as Map),
                  ))
              .toList();
          return Resultado.exitoso(tareas);
        }
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/api/evaluaciones/escuela-lideres/tareas',
          metodo: 'GET',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> subirEvidenciaTareaLideres({
    required int tarea_numero,
    int? becario_id,
    required List<int> bytes,
    required String nombre_archivo,
  }) async {
    try {
      final token = await _obtenerToken();
      final id_real = await _resolverBecarioId(becario_id);
      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tareas/subir-evidencia';

      final peticion = http.MultipartRequest('POST', Uri.parse(ruta));
      if (token != null) {
        peticion.headers['Authorization'] = 'Bearer $token';
      }
      peticion.fields['becario_id'] = id_real.toString();
      peticion.fields['tarea_numero'] = tarea_numero.toString();

      peticion.files.add(
        http.MultipartFile.fromBytes(
          'archivo',
          bytes,
          filename: nombre_archivo,
        ),
      );

      final respuesta_stream = await peticion.send().timeout(const Duration(seconds: 90));
      final respuesta = await http.Response.fromStream(respuesta_stream);

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final mapa = jsonDecode(respuesta.body) as Map<String, dynamic>;
        return Resultado.exitoso(mapa);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('Error de conexión al subir evidencia: $e');
    }
  }

  /// Sube un archivo de evidencia directamente a la tarea (acumulando múltiples archivos)
  /// usando subida fragmentada automática cuando supera 3 MB para evitar límites de Vercel.
  Future<Resultado<Map<String, dynamic>>> subirArchivoEvidenciaTareaLideres({
    required int tarea_numero,
    int? becario_id,
    int? periodo_id,
    required List<int> bytes,
    required String nombre_archivo,
    String? comentario_becario,
    void Function(int porcentaje)? al_progresar,
  }) async {
    const int umbral_fragmentacion = 3 * 1024 * 1024; // 3 MB
    const int tamano_fragmento = 2621440; // 2.5 MB
    final cliente_http = _obtenerCliente();

    try {
      final token = await _obtenerToken();
      final id_real = await _resolverBecarioId(becario_id);

      if (bytes.length <= umbral_fragmentacion) {
        al_progresar?.call(25);
        final ruta =
            '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tarea/$tarea_numero/evidencia';
        final peticion = http.MultipartRequest('POST', Uri.parse(ruta));
        if (token != null) {
          peticion.headers['Authorization'] = 'Bearer $token';
        }
        peticion.fields['becario_id'] = id_real.toString();
        if (periodo_id != null && periodo_id > 0) {
          peticion.fields['periodo_id'] = periodo_id.toString();
        }
        if (comentario_becario != null && comentario_becario.trim().isNotEmpty) {
          peticion.fields['comentario_becario'] = comentario_becario.trim();
        }
        peticion.files.add(
          http.MultipartFile.fromBytes(
            'archivo',
            bytes,
            filename: nombre_archivo,
          ),
        );

        final stream = await peticion.send().timeout(const Duration(seconds: 90));
        final respuesta = await http.Response.fromStream(stream);
        if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
          al_progresar?.call(100);
          final mapa = jsonDecode(respuesta.body) as Map<String, dynamic>;
          return Resultado.exitoso(mapa);
        }
        return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
      }

      // Archivo grande (> 3 MB): enviar por fragmentos <= 2.5 MB
      final total_fragmentos = (bytes.length / tamano_fragmento).ceil();
      final upload_id =
          'apk_t${tarea_numero}_b${id_real}_${DateTime.now().millisecondsSinceEpoch}';

      for (var indice = 0; indice < total_fragmentos; indice++) {
        final inicio = indice * tamano_fragmento;
        final fin = (inicio + tamano_fragmento) < bytes.length
            ? (inicio + tamano_fragmento)
            : bytes.length;
        final bloque = bytes.sublist(inicio, fin);

        final ruta_frag =
            '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tarea/$tarea_numero/evidencia/fragmento';
        final peticion_frag = http.MultipartRequest('POST', Uri.parse(ruta_frag));
        if (token != null) {
          peticion_frag.headers['Authorization'] = 'Bearer $token';
        }
        peticion_frag.fields['upload_id'] = upload_id;
        peticion_frag.fields['indice'] = indice.toString();
        peticion_frag.fields['total_fragmentos'] = total_fragmentos.toString();
        peticion_frag.files.add(
          http.MultipartFile.fromBytes(
            'archivo',
            bloque,
            filename: '$nombre_archivo.part$indice',
          ),
        );

        final stream_frag =
            await peticion_frag.send().timeout(const Duration(seconds: 60));
        final resp_frag = await http.Response.fromStream(stream_frag);
        if (resp_frag.statusCode != 200 && resp_frag.statusCode != 201) {
          return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(resp_frag));
        }

        final pct = (((indice + 1) / total_fragmentos) * 90).round().clamp(10, 90);
        al_progresar?.call(pct);
      }

      final cabeceras = await _cabeceras();
      final ruta_completar =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tarea/$tarea_numero/evidencia/completar';
      final resp_completar = await cliente_http
          .post(
            Uri.parse(ruta_completar),
            headers: cabeceras,
            body: jsonEncode({
              'upload_id': upload_id,
              'total_fragmentos': total_fragmentos,
              'nombre_archivo': nombre_archivo,
              'becario_id': id_real,
              if (periodo_id != null && periodo_id > 0) 'periodo_id': periodo_id,
              if (comentario_becario != null && comentario_becario.trim().isNotEmpty)
                'comentario_becario': comentario_becario.trim(),
            }),
          )
          .timeout(const Duration(seconds: 90));

      if (resp_completar.statusCode == 200 || resp_completar.statusCode == 201) {
        al_progresar?.call(100);
        final mapa = jsonDecode(resp_completar.body) as Map<String, dynamic>;
        return Resultado.exitoso(mapa);
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(resp_completar));
    } catch (e) {
      return Resultado.fallido('Error de conexión al subir "$nombre_archivo": $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> eliminarArchivoEvidenciaTareaLideres({
    required int tarea_numero,
    int? becario_id,
    String? archivo_id,
    String? url,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();
      final params = <String, String>{};
      if (archivo_id != null && archivo_id.trim().isNotEmpty) {
        params['archivo_id'] = archivo_id.trim();
      }
      if (url != null && url.trim().isNotEmpty) {
        params['url'] = url.trim();
      }
      final uri = Uri.parse(
        '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tarea/$tarea_numero/becario/$id_real/archivo',
      ).replace(queryParameters: params);

      final respuesta = await cliente_http
          .delete(uri, headers: cabeceras)
          .timeout(const Duration(seconds: 30));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final datos = jsonDecode(respuesta.body);
        if (datos is Map<String, dynamic>) {
          return Resultado.exitoso(datos);
        }
        return Resultado.exitoso({'eliminado': true});
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (e) {
      return Resultado.fallido('No se pudo eliminar el archivo: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<void>> entregarTareaLideres({
    required int tarea_numero,
    int? becario_id,
    int? periodo_id,
    required String archivo_nombre,
    String? archivo_evidencia_url,
    String? tamano_archivo,
    String? respuesta_texto,
    String? enlace_externo,
    String? comentario,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();
      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tareas/entregar';

      if (archivo_evidencia_url == null || archivo_evidencia_url.trim().isEmpty) {
        return Resultado.fallido('Debes subir primero el archivo de evidencia al servidor.');
      }
      final url_evidencia = archivo_evidencia_url.trim();

      final cuerpo = <String, dynamic>{
        'becario_id': id_real,
        'periodo_id': ?periodo_id,
        'tarea_numero': tarea_numero,
        'respuesta_texto': respuesta_texto ?? comentario ?? '',
        'enlace_externo': enlace_externo ?? '',
        'archivo_evidencia_url': url_evidencia,
        'nombre_archivo': archivo_nombre,
        if (tamano_archivo != null && tamano_archivo.isNotEmpty)
          'tamano_archivo': tamano_archivo,
        if (comentario != null && comentario.isNotEmpty)
          'comentario_becario': comentario,
      };

      var respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 20));

      if (respuesta.statusCode == 400) {
        final cuerpo_estricto = <String, dynamic>{
          'becario_id': id_real,
          'periodo_id': ?periodo_id,
          'tarea_numero': tarea_numero,
          'archivo_evidencia_url': url_evidencia,
          'nombre_archivo': archivo_nombre,
          if (tamano_archivo != null && tamano_archivo.isNotEmpty)
            'tamano_archivo': tamano_archivo,
          if ((comentario ?? respuesta_texto ?? '').isNotEmpty)
            'comentario_becario': comentario ?? respuesta_texto,
        };
        respuesta = await cliente_http
            .post(
              Uri.parse(ruta),
              headers: cabeceras,
              body: jsonEncode(cuerpo_estricto),
            )
            .timeout(const Duration(seconds: 20));
      }

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        return Resultado.exitoso(null);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('Error de conexión al entregar tarea: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<void>> revisarTareaLideres({
    required int tarea_numero,
    int? entrega_id,
    int? becario_id,
    required double puntaje,
    required String retroalimentacion,
    String estado = 'revisado',
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();

      if (entrega_id != null && entrega_id > 0) {
        final ruta_patch =
            '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/entregas/$entrega_id/revisar';
        final respuesta_patch = await cliente_http
            .patch(
              Uri.parse(ruta_patch),
              headers: cabeceras,
              body: jsonEncode({
                'estado': estado,
                'puntaje_obtenido': puntaje,
                'comentario_revisor': retroalimentacion,
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (respuesta_patch.statusCode == 200 || respuesta_patch.statusCode == 201) {
          return Resultado.exitoso(null);
        }
      }

      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/escuela-lideres/tarea/$tarea_numero/revisar';

      final cuerpo = {
        'becario_id': id_real,
        'tarea_numero': tarea_numero,
        'estado': estado,
        'puntaje': puntaje,
        'puntaje_obtenido': puntaje,
        'retroalimentacion': retroalimentacion,
        'comentario_revisor': retroalimentacion,
      };

      final respuesta = await cliente_http
          .post(
            Uri.parse(ruta),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 20));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        return Resultado.exitoso(null);
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('Error de conexión al revisar tarea: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> obtenerFormularioF03Becario({
    int? becario_id,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final id_real = await _resolverBecarioId(becario_id);
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/api/evaluaciones/f03/becario/$id_real';

      final respuesta = await cliente_http
          .get(Uri.parse(ruta), headers: cabeceras)
          .timeout(const Duration(seconds: 10));

      if (respuesta.statusCode == 200) {
        final datos = jsonDecode(respuesta.body);
        if (datos is Map<String, dynamic>) {
          return Resultado.exitoso(datos);
        }
        if (datos is Map) {
          return Resultado.exitoso(Map<String, dynamic>.from(datos));
        }
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/api/evaluaciones/f03/becario',
          metodo: 'GET',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<List<int>>> exportarPdfF03({
    required Map<String, dynamic> cuerpo,
    int? becario_id,
  }) async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta_post = '${ApiConstantes.RUTA_BASE}/api/pdf/evaluacion-f03';

      var respuesta = await cliente_http
          .post(
            Uri.parse(ruta_post),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 30));

      if (respuesta.statusCode == 404) {
        final id_real = await _resolverBecarioId(becario_id);
        final ruta_get = '${ApiConstantes.RUTA_BASE}/api/pdf/evaluacion/$id_real';
        respuesta = await cliente_http
            .get(Uri.parse(ruta_get), headers: cabeceras)
            .timeout(const Duration(seconds: 30));
      }

      if (respuesta.statusCode == 200 && respuesta.bodyBytes.length >= 5) {
        final cabecera = String.fromCharCodes(respuesta.bodyBytes.take(5));
        if (cabecera == '%PDF-') {
          return Resultado.exitoso(respuesta.bodyBytes);
        }
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido('No se pudo generar el PDF del Formulario F-03: $e');
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }

  Future<Resultado<Map<String, dynamic>>> subirDocumentoFirmadoF03({
    int? becario_id,
    int? periodo_id,
    required List<int> bytes,
    required String nombre_archivo,
  }) async {
    try {
      final token = await _obtenerToken();
      final ruta =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/f03/subir-documento-firmado';

      final peticion = http.MultipartRequest('POST', Uri.parse(ruta));
      if (token != null) {
        peticion.headers['Authorization'] = 'Bearer $token';
      }
      if (becario_id != null && becario_id > 0) {
        peticion.fields['becario_id'] = becario_id.toString();
      }
      if (periodo_id != null && periodo_id > 0) {
        peticion.fields['periodo_id'] = periodo_id.toString();
      }

      peticion.files.add(
        http.MultipartFile.fromBytes(
          'archivo',
          bytes,
          filename: nombre_archivo,
        ),
      );

      final respuesta_stream = await peticion.send().timeout(const Duration(seconds: 25));
      final respuesta = await http.Response.fromStream(respuesta_stream);

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final datos = jsonDecode(respuesta.body);
        if (datos is Map) {
          return Resultado.exitoso(Map<String, dynamic>.from(datos));
        }
        return Resultado.exitoso({'exito': true});
      }

      final error = ErrorBumand.desdeRespuesta(respuesta);
      return Resultado.desdeErrorBumand(error);
    } catch (e) {
      return Resultado.fallido(
        'Error de conexión al subir el formulario F-03 firmado: $e',
      );
    }
  }

  Future<Resultado<List<Map<String, dynamic>>>> obtenerIglesias() async {
    final cliente_http = _obtenerCliente();
    try {
      final cabeceras = await _cabeceras();
      final ruta = '${ApiConstantes.RUTA_BASE}/iglesias';

      final respuesta = await cliente_http
          .get(Uri.parse(ruta), headers: cabeceras)
          .timeout(const Duration(seconds: 4));

      if (respuesta.statusCode == 200) {
        final lista = jsonDecode(respuesta.body);
        if (lista is List) {
          final resultado = lista
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList();
          return Resultado.exitoso(resultado);
        }
      }
      return Resultado.desdeErrorBumand(ErrorBumand.desdeRespuesta(respuesta));
    } catch (_) {
      return Resultado.desdeErrorBumand(
        ErrorBumand.conexionOffline(
          ruta: '/iglesias',
          metodo: 'GET',
        ),
      );
    } finally {
      if (cliente == null) cliente_http.close();
    }
  }
}


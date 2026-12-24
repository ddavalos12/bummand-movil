import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';

import '../../../nucleo/constantes/api-constantes.dart';
import '../../../nucleo/tema/colores.dart';
import '../../../nucleo/utilidades/descargador_archivo.dart';
import '../../../widgets-comunes/visor-archivo-estandar-modal.dart';
import '../proveedores/evaluaciones-proveedor.dart';
import '../repositorios/evaluaciones-repositorio.dart';
import 'avisos-modal-evaluacion.dart';
import 'botones-accion-evaluacion.dart';

class _ResultadoGuardadoF03 {
  final bool exito;
  final bool ya_estaba_registrado;
  final String? mensaje_error;

  const _ResultadoGuardadoF03({
    required this.exito,
    this.ya_estaba_registrado = false,
    this.mensaje_error,
  });
}

class FormularioF03Dialogo extends ConsumerStatefulWidget {
  final String nombre_becario;
  final int? becario_id;
  final http.Client? cliente_http;
  final Future<ResultadoDescargaArchivo> Function(
    List<int> bytes,
    String nombre_archivo, {
    String? mime_type,
  })? guardar_archivo_descarga;
  final Future<bool> Function(String uri, String mime_type)?
      abrir_archivo_descarga;
  final Future<bool> Function(
    String uri,
    String nombre_archivo,
    String mime_type,
  )? compartir_archivo_descarga;

  const FormularioF03Dialogo({
    super.key,
    this.nombre_becario = "Becario",
    this.becario_id,
    this.cliente_http,
    this.guardar_archivo_descarga,
    this.abrir_archivo_descarga,
    this.compartir_archivo_descarga,
  });

  static void mostrar(
    BuildContext context, {
    String nombre_becario = "Becario",
    int? becario_id,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormularioF03Dialogo(
        nombre_becario: nombre_becario,
        becario_id: becario_id,
      ),
    );
  }

  @override
  ConsumerState<FormularioF03Dialogo> createState() => _FormularioF03DialogoState();
}

class _FormularioF03DialogoState extends ConsumerState<FormularioF03Dialogo> {
  static const Duration _TIMEOUT_SERVIDOR_F03 = Duration(seconds: 30);

  final _clave_form = GlobalKey<FormState>();

  final _pastor_nombre_ctrl = TextEditingController();
  final _pastor_correo_ctrl = TextEditingController();
  final _pastor_celular_ctrl = TextEditingController();
  final _iglesia_nombre_ctrl = TextEditingController();
  final _iglesia_dir_ctrl = TextEditingController();
  final _lider_nombre_ctrl = TextEditingController();
  final _lider_cargo_ctrl = TextEditingController();
  late final TextEditingController _becario_nombre_ctrl;
  final _cargo_2025_ctrl = TextEditingController();
  final _conviccion_ctrl = TextEditingController();
  final _ejemplo_ctrl = TextEditingController();
  final _capacitaciones_ctrl = TextEditingController();
  final _testimonio_ctrl = TextEditingController();
  final _relacion_ctrl = TextEditingController();
  final _nuevos_lideres_ctrl = TextEditingController();
  final _fortalezas_ctrl = TextEditingController();
  final _debilidades_ctrl = TextEditingController();
  final _opinion_ctrl = TextEditingController();
  final _declara_nombre_ctrl = TextEditingController();
  final _declara_ci_ctrl = TextEditingController();

  String _frecuencia = "Es miembro en plena comunión";
  String _compromiso = "Sí";
  String _cargo_iglesia = "Sí";
  String _cumplimiento = "Muy bien";
  bool _declara_veridico = false;
  String? _mensaje_error;
  String? _mensaje_exito;
  ResultadoDescargaArchivo? _pdf_descargado;
  String? _aviso_sincronizacion_pdf;
  String? _aviso_incompleto_pdf;
  String? _aviso_accion_pdf;
  bool _enviando = false;
  bool _exportando_pdf = false;
  bool _subiendo_firmado = false;
  bool _enviado_exitosamente = false;
  String? _estado_f03_remoto;
  String? _observacion_f03_remota;
  Map<String, dynamic>? _documento_firmado;

  List<Map<String, dynamic>> _iglesias = [];
  bool _cargando_iglesias = false;

  @override
  void initState() {
    super.initState();
    final usuario = ref.read(autenticacion_proveedor).usuario;
    final nombre_inicial =
        (widget.nombre_becario.isNotEmpty && widget.nombre_becario != "Becario")
            ? widget.nombre_becario
            : (usuario?.nombre.isNotEmpty == true ? usuario!.nombre : "Becario");
    _becario_nombre_ctrl = TextEditingController(text: nombre_inicial);
    _cargarIglesias();
    _cargarEstadoYDocumentoF03();
  }

  Future<void> _cargarEstadoYDocumentoF03() async {
    final usuario = ref.read(autenticacion_proveedor).usuario;
    final id_consulta = widget.becario_id ?? usuario?.becario_id ?? usuario?.id;
    final repo = EvaluacionesRepositorio(cliente: widget.cliente_http);
    final res = await repo.obtenerFormularioF03Becario(becario_id: id_consulta);
    if (!mounted || !res.exito || res.datos == null) return;

    final datos = res.datos!;
    final campos = datos['campos_formulario'] is Map
        ? Map<String, dynamic>.from(datos['campos_formulario'] as Map)
        : <String, dynamic>{};
    final iglesia_catalogo = datos['iglesia'] is Map
        ? Map<String, dynamic>.from(datos['iglesia'] as Map)
        : <String, dynamic>{};

    String? resolverDatoConPrioridad({
      required String clave_campos,
      String? clave_datos,
      String? clave_iglesia,
    }) {
      final valor_campos = campos[clave_campos]?.toString().trim();
      if (valor_campos != null && valor_campos.isNotEmpty) {
        return valor_campos;
      }
      final valor_datos = datos[clave_datos ?? clave_campos]?.toString().trim();
      if (valor_datos != null && valor_datos.isNotEmpty) {
        return valor_datos;
      }
      if (clave_iglesia != null) {
        final valor_iglesia = iglesia_catalogo[clave_iglesia]?.toString().trim();
        if (valor_iglesia != null && valor_iglesia.isNotEmpty) {
          return valor_iglesia;
        }
      }
      return null;
    }

    setState(() {
      if (datos['estado'] != null && datos['estado'].toString().trim().isNotEmpty) {
        _estado_f03_remoto = datos['estado'].toString().trim().toLowerCase();
      }
      final obs_raw = datos['observaciones'] ??
          (datos['evaluacion'] is Map
              ? (datos['evaluacion'] as Map)['observaciones']
              : null);
      if (obs_raw != null && obs_raw.toString().trim().isNotEmpty) {
        _observacion_f03_remota = obs_raw.toString().trim();
      }
      if (datos['documento_firmado'] is Map) {
        _documento_firmado =
            Map<String, dynamic>.from(datos['documento_firmado'] as Map);
      } else if (datos['archivo_pdf'] != null &&
          datos['archivo_pdf'].toString().trim().isNotEmpty) {
        final url = datos['archivo_pdf'].toString().trim();
        _documento_firmado = {
          'url': url,
          'nombre': url.split('/').last,
        };
      }

      final pastor_nombre = resolverDatoConPrioridad(
        clave_campos: 'pastor_nombre',
        clave_iglesia: 'pastor',
      );
      if (pastor_nombre != null && _pastor_nombre_ctrl.text.isEmpty) {
        _pastor_nombre_ctrl.text = pastor_nombre;
      }
      final pastor_correo = resolverDatoConPrioridad(
        clave_campos: 'pastor_correo',
        clave_iglesia: 'pastor_correo',
      );
      if (pastor_correo != null && _pastor_correo_ctrl.text.isEmpty) {
        _pastor_correo_ctrl.text = pastor_correo;
      }
      final pastor_celular = resolverDatoConPrioridad(
        clave_campos: 'pastor_celular',
        clave_iglesia: 'telefono',
      );
      if (pastor_celular != null && _pastor_celular_ctrl.text.isEmpty) {
        _pastor_celular_ctrl.text = pastor_celular;
      }
      final iglesia_nombre = resolverDatoConPrioridad(
        clave_campos: 'iglesia_nombre',
        clave_iglesia: 'nombre',
      );
      if (iglesia_nombre != null && _iglesia_nombre_ctrl.text.isEmpty) {
        _iglesia_nombre_ctrl.text = iglesia_nombre;
      }
      final iglesia_direccion = resolverDatoConPrioridad(
        clave_campos: 'iglesia_direccion',
        clave_iglesia: 'direccion',
      );
      if (iglesia_direccion != null && _iglesia_dir_ctrl.text.isEmpty) {
        _iglesia_dir_ctrl.text = iglesia_direccion;
      }

      if (campos['lider_nombre'] != null && _lider_nombre_ctrl.text.isEmpty) {
        _lider_nombre_ctrl.text = campos['lider_nombre'].toString();
      }
      if (campos['lider_cargo'] != null && _lider_cargo_ctrl.text.isEmpty) {
        _lider_cargo_ctrl.text = campos['lider_cargo'].toString();
      }
      final frec = campos['frecuencia_asistencia'] ?? campos['frecuencia'];
      if (frec != null && frec.toString().isNotEmpty) {
        _frecuencia = frec.toString();
      }
      final comp = campos['demuestra_compromiso'] ?? campos['compromiso'];
      if (comp != null && comp.toString().isNotEmpty) {
        _compromiso = comp.toString();
      }
      final ocupa = campos['ocupa_cargo'] ?? campos['cargo_iglesia'];
      if (ocupa != null && ocupa.toString().isNotEmpty) {
        _cargo_iglesia = ocupa.toString();
      }
      final cargo_det = campos['cargo_2025'] ?? campos['cargo_actual'];
      if (cargo_det != null && _cargo_2025_ctrl.text.isEmpty) {
        _cargo_2025_ctrl.text = cargo_det.toString();
      }
      final cump = campos['cumplimiento_cargos'] ?? campos['cumplimiento'];
      if (cump != null && cump.toString().isNotEmpty) {
        _cumplimiento = cump.toString();
      }
      if (campos['conviccion_llamado'] != null && _conviccion_ctrl.text.isEmpty) {
        _conviccion_ctrl.text = campos['conviccion_llamado'].toString();
      }
      if (campos['ejemplo_congregacion'] != null && _ejemplo_ctrl.text.isEmpty) {
        _ejemplo_ctrl.text = campos['ejemplo_congregacion'].toString();
      }
      if (campos['compromiso_capacitaciones'] != null &&
          _capacitaciones_ctrl.text.isEmpty) {
        _capacitaciones_ctrl.text = campos['compromiso_capacitaciones'].toString();
      }
      if (campos['testimonio_cristiano'] != null && _testimonio_ctrl.text.isEmpty) {
        _testimonio_ctrl.text = campos['testimonio_cristiano'].toString();
      }
      if (campos['relacion_miembros'] != null && _relacion_ctrl.text.isEmpty) {
        _relacion_ctrl.text = campos['relacion_miembros'].toString();
      }
      if (campos['desarrollo_nuevos_lideres'] != null &&
          _nuevos_lideres_ctrl.text.isEmpty) {
        _nuevos_lideres_ctrl.text = campos['desarrollo_nuevos_lideres'].toString();
      }
      if (campos['fortalezas'] != null && _fortalezas_ctrl.text.isEmpty) {
        _fortalezas_ctrl.text = campos['fortalezas'].toString();
      }
      if (campos['debilidades'] != null && _debilidades_ctrl.text.isEmpty) {
        _debilidades_ctrl.text = campos['debilidades'].toString();
      }
      if (campos['opinion_general'] != null && _opinion_ctrl.text.isEmpty) {
        _opinion_ctrl.text = campos['opinion_general'].toString();
      }
      if (campos['declara_nombre'] != null && _declara_nombre_ctrl.text.isEmpty) {
        _declara_nombre_ctrl.text = campos['declara_nombre'].toString();
      }
      final ci_dec = campos['declara_ci'] ?? campos['declaracion_ci'];
      if (ci_dec != null && _declara_ci_ctrl.text.isEmpty) {
        _declara_ci_ctrl.text = ci_dec.toString();
      }
      if (campos['declara_conforme'] == true || campos['declara_aceptada'] == true) {
        _declara_veridico = true;
      }
    });
  }

  Future<void> _cargarIglesias() async {
    setState(() => _cargando_iglesias = true);
    final repo = EvaluacionesRepositorio(cliente: widget.cliente_http);
    final res = await repo.obtenerIglesias();
    if (!mounted) return;
    setState(() {
      _cargando_iglesias = false;
      if (res.exito && res.datos != null) {
        _iglesias = res.datos!;
      } else {
        _iglesias = [];
      }
    });
  }

  void _seleccionarIglesia(Map<String, dynamic> igl) {
    setState(() {
      _iglesia_nombre_ctrl.text = igl['nombre']?.toString() ?? "";
      if (igl['direccion'] != null && igl['direccion'].toString().isNotEmpty) {
        _iglesia_dir_ctrl.text = igl['direccion'].toString();
      }
      if (igl['pastor'] != null && _pastor_nombre_ctrl.text.trim().isEmpty) {
        _pastor_nombre_ctrl.text = igl['pastor'].toString();
      }
      if (igl['telefono'] != null && _pastor_celular_ctrl.text.trim().isEmpty) {
        _pastor_celular_ctrl.text = igl['telefono'].toString();
      }
      if (igl['pastor_correo'] != null && _pastor_correo_ctrl.text.trim().isEmpty) {
        _pastor_correo_ctrl.text = igl['pastor_correo'].toString();
      }
    });
  }

  @override
  void dispose() {
    _pastor_nombre_ctrl.dispose();
    _pastor_correo_ctrl.dispose();
    _pastor_celular_ctrl.dispose();
    _iglesia_nombre_ctrl.dispose();
    _iglesia_dir_ctrl.dispose();
    _lider_nombre_ctrl.dispose();
    _lider_cargo_ctrl.dispose();
    _becario_nombre_ctrl.dispose();
    _cargo_2025_ctrl.dispose();
    _conviccion_ctrl.dispose();
    _ejemplo_ctrl.dispose();
    _capacitaciones_ctrl.dispose();
    _testimonio_ctrl.dispose();
    _relacion_ctrl.dispose();
    _nuevos_lideres_ctrl.dispose();
    _fortalezas_ctrl.dispose();
    _debilidades_ctrl.dispose();
    _opinion_ctrl.dispose();
    _declara_nombre_ctrl.dispose();
    _declara_ci_ctrl.dispose();
    super.dispose();
  }

  String _obtenerEstadoEfectivoF03() {
    String estado_servidor = 'pendiente';
    final datos_consolidados =
        ref.read(evaluacion_consolidada_proveedor).asData?.value.datos;
    if (datos_consolidados != null) {
      for (final mod in datos_consolidados.desglose_modulos) {
        if (mod.modulo_id == 1) {
          if (mod.estado.trim().isNotEmpty) {
            estado_servidor = mod.estado.trim().toLowerCase();
          }
          break;
        }
      }
    }
    return (_estado_f03_remoto ?? estado_servidor).trim().toLowerCase();
  }

  bool _esEstadoConvalidadoOCompletado([String? estado]) {
    final estado_efectivo = (estado ?? _obtenerEstadoEfectivoF03())
        .trim()
        .toLowerCase();
    return estado_efectivo == 'completado' ||
        estado_efectivo == 'completada' ||
        estado_efectivo == 'aprobado' ||
        estado_efectivo == 'aprobada' ||
        estado_efectivo == 'convalidado' ||
        estado_efectivo == 'convalidada';
  }

  Future<_ResultadoGuardadoF03> _guardarFormularioEnServidor({
    bool silencioso = false,
    bool como_borrador = false,
  }) async {
    if (_esEstadoConvalidadoOCompletado()) {
      return const _ResultadoGuardadoF03(
        exito: true,
        ya_estaba_registrado: true,
      );
    }

    final auth = ref.read(autenticacion_proveedor);
    final usuario = auth.usuario;
    final preferencias = await SharedPreferences.getInstance();
    final id_becario_nullable =
        widget.becario_id ??
        usuario?.becario_id ??
        usuario?.id ??
        preferencias.getInt('usuario_id');
    if (id_becario_nullable == null || id_becario_nullable <= 0) {
      return const _ResultadoGuardadoF03(
        exito: false,
        mensaje_error: "Sesión no válida para guardar el formulario.",
      );
    }

    final int id_becario_real = id_becario_nullable;
    final String nombre_becario_real = _becario_nombre_ctrl.text.trim().isNotEmpty
        ? _becario_nombre_ctrl.text.trim()
        : (usuario?.nombre.isNotEmpty == true
              ? usuario!.nombre
              : widget.nombre_becario);
    final String? ci_becario_real =
        usuario?.ci ?? preferencias.getString('usuario_ci');

    final estado_envio = como_borrador ? "borrador" : "en_revision";
    final cuerpo = _construirCuerpoFormulario(
      id_becario_real: id_becario_real,
      nombre_becario_real: nombre_becario_real,
      ci_becario_real: ci_becario_real,
      estado: estado_envio,
    );

    final cliente = widget.cliente_http ?? http.Client();
    final debe_cerrar_cliente = widget.cliente_http == null;

    try {
      final token = preferencias.getString('token');
      final cabeceras = {
        "Content-Type": "application/json",
        if (token != null) "Authorization": "Bearer $token",
      };

      final url_primaria =
          '${ApiConstantes.RUTA_BASE}/api/evaluaciones/f03/becario/$id_becario_real';
      var respuesta = await cliente
          .post(
            Uri.parse(url_primaria),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(_TIMEOUT_SERVIDOR_F03);

      if (respuesta.statusCode == 404) {
        final url_secundaria =
            '${ApiConstantes.RUTA_BASE}/api/evaluaciones/receptor/f03';
        respuesta = await cliente
            .post(
              Uri.parse(url_secundaria),
              headers: cabeceras,
              body: jsonEncode(cuerpo),
            )
            .timeout(_TIMEOUT_SERVIDOR_F03);
      }

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        if (mounted) {
          if (como_borrador) {
            setState(() {
              if (_estado_f03_remoto == null ||
                  _estado_f03_remoto == 'pendiente') {
                _estado_f03_remoto = 'borrador';
              }
            });
          } else {
            setState(() {
              _enviado_exitosamente = true;
              _estado_f03_remoto = 'en_revision_administracion';
            });
          }
          ref.invalidate(evaluacion_consolidada_proveedor);
        }
        return const _ResultadoGuardadoF03(exito: true);
      }

      String mensaje_servidor = "No se pudo registrar el Formulario F-03.";
      try {
        final error_json = jsonDecode(respuesta.body);
        if (error_json is Map && error_json['message'] != null) {
          mensaje_servidor = error_json['message'].toString();
        }
      } catch (_) {}

      return _ResultadoGuardadoF03(
        exito: false,
        mensaje_error:
            "Error del servidor (${respuesta.statusCode}): $mensaje_servidor",
      );
    } on TimeoutException {
      return const _ResultadoGuardadoF03(
        exito: false,
        mensaje_error:
            "El servidor tardó demasiado en responder. Verifica tu conexión e intenta nuevamente.",
      );
    } catch (_) {
      return const _ResultadoGuardadoF03(
        exito: false,
        mensaje_error: "Error de red al conectar con el servidor.",
      );
    } finally {
      if (debe_cerrar_cliente) {
        cliente.close();
      }
    }
  }

  Future<void> _enviarRecepcion() async {
    if (_pastor_nombre_ctrl.text.trim().isEmpty ||
        _pastor_correo_ctrl.text.trim().isEmpty) {
      setState(() {
        _mensaje_error =
            "Completa el nombre y correo del pastor antes de enviar.";
        _mensaje_exito = null;
        _pdf_descargado = null;
        _aviso_sincronizacion_pdf = null;
        _aviso_incompleto_pdf = null;
        _aviso_accion_pdf = null;
      });
      return;
    }

    if (!_declara_veridico) {
      setState(() {
        _mensaje_error =
            "Debes marcar la casilla de declaración jurada de veracidad.";
        _mensaje_exito = null;
        _pdf_descargado = null;
        _aviso_sincronizacion_pdf = null;
        _aviso_incompleto_pdf = null;
        _aviso_accion_pdf = null;
      });
      return;
    }

    setState(() {
      _mensaje_error = null;
      _mensaje_exito = null;
      _pdf_descargado = null;
      _aviso_sincronizacion_pdf = null;
      _aviso_incompleto_pdf = null;
      _aviso_accion_pdf = null;
      _enviando = true;
    });

    final resultado = await _guardarFormularioEnServidor(
      silencioso: false,
      como_borrador: false,
    );
    if (!mounted) return;

    if (!resultado.exito) {
      setState(() {
        _enviando = false;
        _mensaje_error =
            resultado.mensaje_error ?? "No se pudo enviar el Formulario F-03.";
        _mensaje_exito = null;
      });
      return;
    }

    setState(() {
      _enviando = false;
      _enviado_exitosamente = true;
    });
    Navigator.of(context).pop();

    mostrarAvisoSobreModal(
      context,
      mensaje:
          "✓ Formulario F-03 del Pastor recibido exitosamente por el sistema.",
      duracion: const Duration(seconds: 3),
    );
  }

  Map<String, dynamic> _construirCuerpoFormulario({
    required int id_becario_real,
    required String nombre_becario_real,
    String? ci_becario_real,
    String estado = "en_revision",
  }) {
    final pastor_nombre = _pastor_nombre_ctrl.text.trim();
    final pastor_correo = _pastor_correo_ctrl.text.trim();
    final pastor_celular = _pastor_celular_ctrl.text.trim();
    final iglesia_nombre = _iglesia_nombre_ctrl.text.trim();
    final iglesia_direccion = _iglesia_dir_ctrl.text.trim();
    final declara_nombre = _declara_nombre_ctrl.text.trim().isNotEmpty
        ? _declara_nombre_ctrl.text.trim()
        : pastor_nombre;

    return {
      "becario_id": id_becario_real,
      "becario_nombre": nombre_becario_real,
      if (ci_becario_real != null && ci_becario_real.isNotEmpty)
        "becario_ci": ci_becario_real,
      "pastor_nombre": pastor_nombre,
      "pastor_correo": pastor_correo,
      "pastor_celular": pastor_celular,
      "iglesia_nombre": iglesia_nombre,
      "iglesia_direccion": iglesia_direccion,
      "lider_nombre": _lider_nombre_ctrl.text.trim(),
      "lider_cargo": _lider_cargo_ctrl.text.trim(),
      "declara_nombre": declara_nombre,
      "declara_ci": _declara_ci_ctrl.text.trim(),
      "declara_conforme": _declara_veridico,
      "declara_aceptada": _declara_veridico,
      "estado": estado,
      "convalidado": false,
      "campos_formulario": {
        "periodo": "Periodo Activo",
        "pastor_nombre": pastor_nombre,
        "pastor_correo": pastor_correo,
        "pastor_celular": pastor_celular,
        "iglesia_nombre": iglesia_nombre,
        "iglesia_direccion": iglesia_direccion,
        "frecuencia": _frecuencia,
        "compromiso": _compromiso,
        "cargo_iglesia": _cargo_iglesia,
        "cumplimiento": _cumplimiento,
        "opinion_general": _opinion_ctrl.text.trim(),
        "declaracion_ci": _declara_ci_ctrl.text.trim(),
        "fecha_recepcion": DateTime.now().toIso8601String(),
        "lider_nombre": _lider_nombre_ctrl.text.trim(),
        "lider_cargo": _lider_cargo_ctrl.text.trim(),
        "frecuencia_asistencia": _frecuencia,
        "demuestra_compromiso": _compromiso,
        "ocupa_cargo": _cargo_iglesia,
        "cargo_2025": _cargo_2025_ctrl.text.trim(),
        "cumplimiento_cargos": _cumplimiento,
        "conviccion_llamado": _conviccion_ctrl.text.trim(),
        "ejemplo_congregacion": _ejemplo_ctrl.text.trim(),
        "compromiso_capacitaciones": _capacitaciones_ctrl.text.trim(),
        "testimonio_cristiano": _testimonio_ctrl.text.trim(),
        "relacion_miembros": _relacion_ctrl.text.trim(),
        "desarrollo_nuevos_lideres": _nuevos_lideres_ctrl.text.trim(),
        "fortalezas": _fortalezas_ctrl.text.trim(),
        "debilidades": _debilidades_ctrl.text.trim(),
        "declara_nombre": declara_nombre,
        "declara_ci": _declara_ci_ctrl.text.trim(),
        "declara_conforme": _declara_veridico,
        "declara_aceptada": _declara_veridico,
      },
      "observaciones": _opinion_ctrl.text.trim(),
    };
  }

  Future<void> _abrirPdfDescargado() async {
    final pdf = _pdf_descargado;
    if (pdf == null || pdf.uri == null || pdf.uri!.isEmpty) return;
    final funcion_abrir =
        widget.abrir_archivo_descarga ?? abrirArchivoDescargado;
    final abierto = await funcion_abrir(pdf.uri!, pdf.mime_type);
    if (!mounted) return;
    setState(() {
      _aviso_accion_pdf = abierto
          ? null
          : "No se encontró una aplicación para abrir PDF. Usa 'Compartir' o ábrelo desde ${pdf.ruta_visible ?? 'Descargas/BUMAND'}.";
    });
  }

  Future<void> _compartirPdfDescargado() async {
    final pdf = _pdf_descargado;
    if (pdf == null || pdf.uri == null || pdf.uri!.isEmpty) return;
    final funcion_compartir =
        widget.compartir_archivo_descarga ?? compartirArchivoDescargado;
    final compartido = await funcion_compartir(
      pdf.uri!,
      pdf.nombre_archivo,
      pdf.mime_type,
    );
    if (!mounted) return;
    setState(() {
      _aviso_accion_pdf = compartido
          ? null
          : "No se pudo abrir el menú de compartir. El archivo sigue disponible en ${pdf.ruta_visible ?? 'Descargas/BUMAND'}.";
    });
  }

  Future<void> _exportarPdf() async {
    final falta_pastor = _pastor_nombre_ctrl.text.trim().isEmpty;
    final faltan_preguntas_abiertas = [
      _conviccion_ctrl.text.trim(),
      _ejemplo_ctrl.text.trim(),
      _capacitaciones_ctrl.text.trim(),
      _testimonio_ctrl.text.trim(),
      _relacion_ctrl.text.trim(),
      _nuevos_lideres_ctrl.text.trim(),
      _fortalezas_ctrl.text.trim(),
      _debilidades_ctrl.text.trim(),
      _opinion_ctrl.text.trim(),
    ].any((texto) => texto.isEmpty);

    String? aviso_incompleto;
    if (falta_pastor && faltan_preguntas_abiertas) {
      aviso_incompleto =
          "Se guardó como borrador con campos vacíos (nombre del pastor y preguntas abiertas). Completa los datos antes de pulsar 'Enviar Formulario a Recepción'.";
    } else if (falta_pastor) {
      aviso_incompleto =
          "Se guardó como borrador sin nombre del pastor. Complétalo antes de pulsar 'Enviar Formulario a Recepción'.";
    } else if (faltan_preguntas_abiertas) {
      aviso_incompleto =
          "Se guardó como borrador con preguntas abiertas sin completar. Recuerda llenarlas y pulsar 'Enviar Formulario a Recepción' cuando esté listo.";
    }

    setState(() {
      _mensaje_error = null;
      _mensaje_exito = null;
      _pdf_descargado = null;
      _aviso_sincronizacion_pdf = null;
      _aviso_incompleto_pdf = null;
      _aviso_accion_pdf = null;
      _exportando_pdf = true;
    });

    try {
      final res_guardado = await _guardarFormularioEnServidor(
        silencioso: true,
        como_borrador: true,
      );
      final String? motivo_sin_sincronizar = res_guardado.exito
          ? null
          : (res_guardado.mensaje_error ??
                "No se pudieron guardar las respuestas en el servidor.");

      final auth = ref.read(autenticacion_proveedor);
      final usuario = auth.usuario;
      final preferencias = await SharedPreferences.getInstance();
      final id_becario =
          widget.becario_id ??
          usuario?.becario_id ??
          usuario?.id ??
          preferencias.getInt('usuario_id');
      if (id_becario == null || id_becario <= 0) {
        throw Exception("Sesión no válida para exportar el PDF.");
      }

      final nombre_becario_real = _becario_nombre_ctrl.text.trim().isNotEmpty
          ? _becario_nombre_ctrl.text.trim()
          : (usuario?.nombre.isNotEmpty == true
                ? usuario!.nombre
                : widget.nombre_becario);
      final ci_becario_real =
          usuario?.ci ?? preferencias.getString('usuario_ci');

      final cuerpo = _construirCuerpoFormulario(
        id_becario_real: id_becario,
        nombre_becario_real: nombre_becario_real,
        ci_becario_real: ci_becario_real,
        estado: "borrador",
      );

      final repo = EvaluacionesRepositorio(cliente: widget.cliente_http);
      final resultado = await repo.exportarPdfF03(
        cuerpo: cuerpo,
        becario_id: id_becario,
      );

      if (!resultado.exito || resultado.datos == null || resultado.datos!.isEmpty) {
        throw Exception(
          resultado.error ?? "No se pudo generar el documento PDF.",
        );
      }

      final nombre_limpio = nombre_becario_real.replaceAll(RegExp(r'\s+'), '_');
      final nombre_archivo = "Formulario_F03_$nombre_limpio.pdf";
      final funcion_guardar =
          widget.guardar_archivo_descarga ?? guardarArchivoEnDescargas;
      final res_descarga = await funcion_guardar(
        resultado.datos!,
        nombre_archivo,
        mime_type: 'application/pdf',
      );

      if (!mounted) return;

      if (!res_descarga.exito ||
          res_descarga.uri == null ||
          res_descarga.uri!.isEmpty) {
        setState(() {
          _exportando_pdf = false;
          _mensaje_error =
              res_descarga.error ??
              "No se pudo guardar el archivo PDF en Descargas/BUMAND.";
          _mensaje_exito = null;
        });
        return;
      }

      final funcion_abrir =
          widget.abrir_archivo_descarga ?? abrirArchivoDescargado;
      await funcion_abrir(res_descarga.uri!, res_descarga.mime_type);

      if (!mounted) return;
      setState(() {
        _exportando_pdf = false;
        _mensaje_error = null;
        _mensaje_exito = null;
        _pdf_descargado = res_descarga;
        _aviso_sincronizacion_pdf = motivo_sin_sincronizar;
        _aviso_incompleto_pdf = aviso_incompleto;
        _aviso_accion_pdf = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _exportando_pdf = false;
        _mensaje_error = "Error al generar PDF: $e";
        _mensaje_exito = null;
        _pdf_descargado = null;
        _aviso_sincronizacion_pdf = null;
        _aviso_incompleto_pdf = null;
      });
    }
  }

  Future<void> _subirDocumentoFirmado() async {
    setState(() {
      _mensaje_error = null;
      _mensaje_exito = null;
      _pdf_descargado = null;
      _aviso_sincronizacion_pdf = null;
      _aviso_incompleto_pdf = null;
      _aviso_accion_pdf = null;
      _subiendo_firmado = true;
    });

    try {
      final seleccion = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );

      if (seleccion.isEmpty) {
        if (mounted) setState(() => _subiendo_firmado = false);
        return;
      }

      final archivo_elegido = seleccion.first;
      final bytes = await archivo_elegido.readAsBytes();
      if (bytes.isEmpty) {
        throw Exception("No se pudo leer el archivo seleccionado.");
      }

      final auth = ref.read(autenticacion_proveedor);
      final usuario = auth.usuario;
      final id_becario = widget.becario_id ?? usuario?.becario_id ?? usuario?.id;

      final repo = EvaluacionesRepositorio(cliente: widget.cliente_http);
      final resultado = await repo.subirDocumentoFirmadoF03(
        becario_id: id_becario,
        bytes: bytes,
        nombre_archivo: archivo_elegido.name,
      );

      if (!mounted) return;

      if (!resultado.exito) {
        setState(() {
          _subiendo_firmado = false;
          _mensaje_error =
              resultado.error ?? "No se pudo subir el formulario firmado.";
          _mensaje_exito = null;
        });
        return;
      }

      final datos_resp = resultado.datos ?? <String, dynamic>{};
      final doc_meta = datos_resp['documento_firmado'] is Map
          ? Map<String, dynamic>.from(datos_resp['documento_firmado'] as Map)
          : {
              'url': datos_resp['archivo_pdf']?.toString() ?? '',
              'nombre': archivo_elegido.name,
            };

      setState(() {
        _subiendo_firmado = false;
        _documento_firmado = doc_meta;
        _mensaje_error = null;
        _mensaje_exito =
            "Formulario F-03 firmado y sellado (${archivo_elegido.name}) subido correctamente.";
      });
      ref.invalidate(evaluacion_consolidada_proveedor);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subiendo_firmado = false;
        _mensaje_error = "Error al subir el documento firmado: $e";
        _mensaje_exito = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final evaluacion_async = ref.watch(evaluacion_consolidada_proveedor);
    String estado_servidor = 'pendiente';
    String? observacion_servidor;
    final datos_consolidados = evaluacion_async.asData?.value.datos;
    if (datos_consolidados != null) {
      for (final mod in datos_consolidados.desglose_modulos) {
        if (mod.modulo_id == 1) {
          if (mod.estado.trim().isNotEmpty) {
            estado_servidor = mod.estado.trim().toLowerCase();
          }
          if (mod.observaciones != null && mod.observaciones!.trim().isNotEmpty) {
            observacion_servidor = mod.observaciones!.trim();
          }
          break;
        }
      }
    }
    final estado_efectivo = _estado_f03_remoto ?? estado_servidor;
    final es_observado = estado_efectivo.contains('observ');
    final observacion_efectiva =
        (_observacion_f03_remota != null && _observacion_f03_remota!.isNotEmpty)
            ? _observacion_f03_remota!
            : (observacion_servidor ?? '');
    final ya_enviado =
        _enviado_exitosamente ||
        (!es_observado &&
            estado_efectivo != 'pendiente' &&
            estado_efectivo != 'borrador');
    final esta_convalidado = _esEstadoConvalidadoOCompletado(estado_efectivo);

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        bottom: true,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.90,
          child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        "Módulo 01 · F-03 Receptor",
                        style: TextStyle(
                          color: BumandColores.AZUL_DIACONIA,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    "Formulario de Evaluación del Becario",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: BumandColores.NEGRO,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    "Programa de Becas · Escuela de Líderes BUMAN-D — a llenar por el Pastor",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_mensaje_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: BannerAvisoModal(
                mensaje: _mensaje_error!,
                es_error: true,
                al_cerrar: () => setState(() => _mensaje_error = null),
              ),
            )
          else if (_pdf_descargado != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: _construirTarjetaPdfDescargado(_pdf_descargado!),
            )
          else if (_mensaje_exito != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: BannerAvisoModal(
                mensaje: _mensaje_exito!,
                es_error: false,
                al_cerrar: () => setState(() => _mensaje_exito = null),
              ),
            ),
          if (es_observado && !_enviado_exitosamente)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFD97706),
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Formulario F-03 observado por Administración",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF92400E),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            observacion_efectiva.isNotEmpty
                                ? observacion_efectiva
                                : "Administración solicitó corregir los datos o volver a subir el documento F-03 firmado y sellado.",
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFB45309),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Form(
              key: _clave_form,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  24 +
                      MediaQuery.of(context).viewPadding.bottom +
                      MediaQuery.of(context).viewInsets.bottom,
                ),
                children: [
                  _construirTituloSeccion("I. Datos del pastor y de la iglesia local"),
                  _construirCampoTexto("Nombre del pastor", _pastor_nombre_ctrl, "Nombre completo"),
                  _construirCampoTexto("Correo del pastor", _pastor_correo_ctrl, "pastor@correo.com", teclado: TextInputType.emailAddress),
                  _construirCampoTexto("N.º celular del pastor", _pastor_celular_ctrl, "Ej. 71234567", teclado: TextInputType.phone),
                  _construirCampoIglesiaConCatalogo(),
                  _construirCampoTexto("Dirección de la iglesia", _iglesia_dir_ctrl, "Zona, calle, ciudad"),
                  _construirCampoTexto("Nombre de un líder de la congregación", _lider_nombre_ctrl, "Nombre del líder"),
                  _construirCampoTexto("Cargo del líder", _lider_cargo_ctrl, "Cargo o ministerio"),

                  const SizedBox(height: 20),

                  _construirTituloSeccion("II. Referencias acerca del becario universitario"),
                  _construirCampoTexto("1. Nombre del becario", _becario_nombre_ctrl, "Nombre del becario"),

                  const SizedBox(height: 10),
                  const Text(
                    "2. ¿Con qué frecuencia el becario asiste a la iglesia?",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  _construirRadioFrecuencia("Es miembro en plena comunión"),
                  _construirRadioFrecuencia("Asiste sólo domingos"),
                  _construirRadioFrecuencia("Viene como visita"),
                  _construirRadioFrecuencia("No asiste"),

                  const SizedBox(height: 10),
                  const Text(
                    "3. ¿Demuestra compromiso con el Señor y la Iglesia?",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  Row(
                    children: [
                      _construirRadioCompromiso("Sí"),
                      _construirRadioCompromiso("No"),
                    ],
                  ),

                  const SizedBox(height: 10),
                  const Text(
                    "4. ¿Ocupa actualmente algún cargo en la iglesia?",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  Row(
                    children: [
                      _construirRadioCargo("Sí"),
                      _construirRadioCargo("No"),
                    ],
                  ),
                  if (_cargo_iglesia == "Sí")
                    _construirCampoTexto("Cargo 2025/2026", _cargo_2025_ctrl, "Cargo que ocupa"),

                  const SizedBox(height: 10),
                  const Text(
                    "5. ¿Hasta el momento cómo ha cumplido con sus cargos?",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  _construirRadioCumplimiento("Muy bien"),
                  _construirRadioCumplimiento("Bien"),
                  _construirRadioCumplimiento("Necesita Apoyo"),
                  _construirRadioCumplimiento("No cumple"),

                  const SizedBox(height: 12),
                  _construirCampoArea("6. ¿Demuestra convicción al llamado de Dios? Favor de explicar", _conviccion_ctrl),
                  _construirCampoArea("7. ¿En qué áreas demuestra ejemplo en la congregación?", _ejemplo_ctrl),
                  _construirCampoArea("8. ¿Demuestra compromiso con las capacitaciones?", _capacitaciones_ctrl),
                  _construirCampoArea("9. ¿Cómo es su testimonio como cristiano?", _testimonio_ctrl),
                  _construirCampoArea("10. ¿Cómo se relaciona con los demás miembros?", _relacion_ctrl),
                  _construirCampoArea("11. ¿Se encuentra desarrollando a nuevos líderes?", _nuevos_lideres_ctrl),
                  _construirCampoArea("12. Fortalezas del becario", _fortalezas_ctrl),
                  _construirCampoArea("Debilidades del becario", _debilidades_ctrl),
                  _construirCampoArea("13. ¿Cuál es su opinión general del becario?", _opinion_ctrl),

                  const SizedBox(height: 20),

                  _construirTituloSeccion("III. Declaración jurada"),
                  _construirCampoTexto("Nombre del pastor (declaración)", _declara_nombre_ctrl, "Nombre completo"),
                  _construirCampoTexto("C.I. del pastor", _declara_ci_ctrl, "Número de documento de identidad"),

                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _declara_veridico,
                    onChanged: ya_enviado
                        ? null
                        : (v) => setState(() => _declara_veridico = v ?? false),
                    title: const Text(
                      "Como pastor de la congregación del/la becario, declaro que todos los datos proporcionados son verídicos.",
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF475569),
                        height: 1.35,
                      ),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),

                  if (ya_enviado) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF86EFAC)),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: Color(0xFF047857),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Formulario F-03 ya enviado. No es posible reenviarlo; puedes exportar una copia en PDF.",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF065F46),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  _construirTituloSeccion(
                    "IV. Formulario firmado y sellado por la Iglesia",
                  ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: BumandColores.fondo,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: BumandColores.azulCieloSuave.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "1. Llena el formulario y exporta la copia en PDF.\n2. Imprímelo para que tu pastor lo firme y selle en la iglesia.\n3. Sube aquí el documento firmado y sellado (PDF, JPG o PNG).",
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF475569),
                            height: 1.4,
                          ),
                        ),
                        if (_documento_firmado != null &&
                            (_documento_firmado!['url']?.toString().isNotEmpty == true ||
                                _documento_firmado!['nombre']?.toString().isNotEmpty == true)) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF86EFAC)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Color(0xFF047857),
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        "Documento firmado y sellado adjunto",
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF065F46),
                                        ),
                                      ),
                                      Text(
                                        _documento_firmado!['nombre']?.toString() ??
                                            "Formulario_F03_Firmado.pdf",
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF047857),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (_documento_firmado!['url']?.toString().trim().isNotEmpty == true)
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      VisorArchivoEstandarModal.mostrar(
                                        context,
                                        url: _documento_firmado!['url'].toString(),
                                        nombre_archivo:
                                            _documento_firmado!['nombre']?.toString() ??
                                                'Formulario_F03_Firmado.pdf',
                                        titulo: 'Formulario F-03 Firmado',
                                        subtitulo: 'Documento firmado y sellado',
                                      );
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF047857),
                                      backgroundColor: BumandColores.blancoPuro,
                                      side: const BorderSide(color: Color(0xFF047857)),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.visibility_outlined,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'Visualizar',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (!esta_convalidado) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: (_subiendo_firmado || _enviando)
                                  ? null
                                  : _subirDocumentoFirmado,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: BumandColores.azulMarinoProfundo,
                                side: const BorderSide(
                                  color: BumandColores.azulMarinoProfundo,
                                  width: 1.2,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                minimumSize: const Size(double.infinity, 46),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: _subiendo_firmado
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.upload_file_rounded, size: 18),
                              label: Text(
                                _subiendo_firmado
                                    ? "Subiendo documento firmado..."
                                    : (_documento_firmado != null
                                          ? "Reemplazar formulario firmado y sellado"
                                          : "Subir formulario firmado y sellado (PDF / foto)"),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  BotonesAccionEvaluacion(
                    expandir: true,
                    mostrar_revisar: false,
                    estado: ya_enviado
                        ? EstadoAccionEvaluacion.completado
                        : EstadoAccionEvaluacion.pendiente,
                    texto_pendiente: _enviando
                        ? "Registrando recepción..."
                        : (es_observado
                              ? "Reenviar Formulario F-03 Corregido"
                              : "Enviar Formulario a Recepción"),
                    icono_pendiente: Icons.send_rounded,
                    al_ejecutar_pendiente: ya_enviado ? null : _enviarRecepcion,
                    texto_completado: "Enviado",
                    al_hacer_clic_completado: null,
                    cargando: _enviando,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: (_enviando || _exportando_pdf) ? null : _exportarPdf,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        minimumSize: const Size(double.infinity, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: _exportando_pdf
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.picture_as_pdf, size: 18),
                      label: Text(
                        _exportando_pdf
                            ? "Generando PDF F-03..."
                            : "Exportar copia en PDF",
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }

  Widget _construirTarjetaPdfDescargado(ResultadoDescargaArchivo pdf) {
    final falta_sincronizar = _aviso_sincronizacion_pdf != null &&
        _aviso_sincronizacion_pdf!.trim().isNotEmpty;
    final ruta_texto =
        pdf.ruta_visible ?? 'Descargas/BUMAND/${pdf.nombre_archivo}';
    final color_fondo = falta_sincronizar
        ? const Color(0xFFFFFBEB)
        : const Color(0xFFECFDF5);
    final color_borde = falta_sincronizar
        ? const Color(0xFFF59E0B)
        : const Color(0xFF86EFAC);
    final color_titulo = falta_sincronizar
        ? const Color(0xFF92400E)
        : const Color(0xFF065F46);
    final color_detalle = falta_sincronizar
        ? const Color(0xFFB45309)
        : const Color(0xFF047857);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color_fondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color_borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                falta_sincronizar
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline_rounded,
                size: 20,
                color: color_titulo,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      falta_sincronizar
                          ? "PDF guardado · Falta sincronizar con el servidor"
                          : "Respuestas guardadas y PDF descargado",
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: color_titulo,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Ubicación: $ruta_texto",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: color_detalle,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      falta_sincronizar
                          ? "${_aviso_sincronizacion_pdf!} Pulsa 'Enviar Formulario a Recepción' cuando tengas conexión."
                          : "Imprímelo para firma y sello de tu iglesia y luego súbelo en la Sección IV.",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: color_detalle,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => setState(() {
                  _pdf_descargado = null;
                  _aviso_sincronizacion_pdf = null;
                  _aviso_incompleto_pdf = null;
                  _aviso_accion_pdf = null;
                }),
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: color_titulo,
                ),
              ),
            ],
          ),
          if (_aviso_incompleto_pdf != null) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: Color(0xFFB45309),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _aviso_incompleto_pdf!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_aviso_accion_pdf != null) ...[
            const SizedBox(height: 6),
            Text(
              _aviso_accion_pdf!,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB45309),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _abrirPdfDescargado,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BumandColores.azulMarinoProfundo,
                    foregroundColor: BumandColores.blancoPuro,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 38),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text(
                    "Abrir PDF",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _compartirPdfDescargado,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: BumandColores.azulMarinoProfundo,
                    backgroundColor: BumandColores.blancoPuro,
                    side: const BorderSide(
                      color: BumandColores.azulMarinoProfundo,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 38),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: const Text(
                    "Compartir",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirTituloSeccion(String titulo) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Text(
        titulo,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: BumandColores.AZUL_DIACONIA,
        ),
      ),
    );
  }

  Widget _construirCampoIglesiaConCatalogo() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Nombre de la iglesia",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              if (_cargando_iglesias)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    "Catálogo: ${_iglesias.length} iglesias",
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: BumandColores.AZUL_DIACONIA,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _iglesia_nombre_ctrl,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: "Selecciona del catálogo o escribe el nombre",
              hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              suffixIcon: PopupMenuButton<Map<String, dynamic>>(
                icon: const Icon(
                  Icons.arrow_drop_down_circle_outlined,
                  size: 20,
                  color: BumandColores.AZUL_DIACONIA,
                ),
                tooltip: "Seleccionar del catálogo de 17 iglesias",
                onSelected: _seleccionarIglesia,
                itemBuilder: (context) {
                  return _iglesias.map((igl) {
                    final nombre = igl['nombre']?.toString() ?? "";
                    final pastor = igl['pastor']?.toString() ?? "";
                    return PopupMenuItem<Map<String, dynamic>>(
                      value: igl,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            nombre,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (pastor.isNotEmpty)
                            Text(
                              "Pastor: $pastor",
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                        ],
                      ),
                    );
                  }).toList();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCampoTexto(
    String etiqueta,
    TextEditingController controlador,
    String marcador, {
    TextInputType teclado = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controlador,
            keyboardType: teclado,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: marcador,
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCampoArea(String etiqueta, TextEditingController controlador) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controlador,
            maxLines: 2,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.all(10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirRadioFrecuencia(String valor) {
    final seleccionada = _frecuencia == valor;
    return InkWell(
      onTap: () => setState(() => _frecuencia = valor),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              seleccionada
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
              color: seleccionada ? BumandColores.AZUL_DIACONIA : Colors.grey,
            ),
            const SizedBox(width: 8),
            Text(valor, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _construirRadioCompromiso(String valor) {
    final seleccionado = _compromiso == valor;
    return InkWell(
      onTap: () => setState(() => _compromiso = valor),
      child: Padding(
        padding: const EdgeInsets.only(right: 16, top: 4, bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              seleccionado
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
              color: seleccionado ? BumandColores.AZUL_DIACONIA : Colors.grey,
            ),
            const SizedBox(width: 6),
            Text(valor, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _construirRadioCargo(String valor) {
    final seleccionado = _cargo_iglesia == valor;
    return InkWell(
      onTap: () => setState(() => _cargo_iglesia = valor),
      child: Padding(
        padding: const EdgeInsets.only(right: 16, top: 4, bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              seleccionado
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
              color: seleccionado ? BumandColores.AZUL_DIACONIA : Colors.grey,
            ),
            const SizedBox(width: 6),
            Text(valor, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _construirRadioCumplimiento(String valor) {
    final seleccionado = _cumplimiento == valor;
    return InkWell(
      onTap: () => setState(() => _cumplimiento = valor),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              seleccionado
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
              color: seleccionado ? BumandColores.AZUL_DIACONIA : Colors.grey,
            ),
            const SizedBox(width: 8),
            Text(valor, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/constantes/api-constantes.dart';
import '../../../nucleo/tema/colores.dart';
import '../../../nucleo/utilidades/descargador_archivo.dart';
import '../../../widgets-comunes/visor-archivo-estandar-modal.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../../notificaciones/proveedores/notificaciones-proveedor.dart';
import '../modelos/evaluacion-modelo.dart';
import '../modelos/pregunta-bienestar-modelo.dart';
import '../proveedores/evaluaciones-proveedor.dart';
import '../repositorios/evaluaciones-repositorio.dart';
import 'avisos-modal-evaluacion.dart';
import 'botones-accion-evaluacion.dart';
import 'formulario_f03_dialogo.dart';

Future<int> _obtenerBecarioIdAutenticado(BuildContext context) async {
  try {
    final contenedor = ProviderScope.containerOf(context, listen: false);
    final id_usuario = contenedor.read(autenticacion_proveedor).usuario?.id;
    if (id_usuario != null && id_usuario > 0) {
      return id_usuario;
    }
  } catch (_) {}
  try {
    final prefs = await SharedPreferences.getInstance();
    final id_prefs = prefs.getInt('usuario_id');
    if (id_prefs != null && id_prefs > 0) {
      return id_prefs;
    }
  } catch (_) {}
  throw Exception('Sesión de usuario no encontrada.');
}

class DetalleEvaluacionModal extends StatelessWidget {
  final String numero_modulo;
  final String titulo;
  final String evaluador;
  final double puntaje;
  final double puntaje_maximo;
  final String estado;
  final String? archivo_nombre;
  final String? fecha_archivo;
  final String? comentario;
  final bool es_becario;

  const DetalleEvaluacionModal({
    super.key,
    required this.numero_modulo,
    required this.titulo,
    required this.evaluador,
    this.puntaje = 0.0,
    this.puntaje_maximo = 20.0,
    required this.estado,
    this.archivo_nombre,
    this.fecha_archivo,
    this.comentario,
    this.es_becario = true,
  });

  static void mostrar(
    BuildContext context, {
    required String numero_modulo,
    required String titulo,
    required String evaluador,
    double puntaje = 0.0,
    double puntaje_maximo = 20.0,
    required String estado,
    String? archivo_nombre,
    String? fecha_archivo,
    String? comentario,
    bool es_becario = true,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DetalleEvaluacionModal(
        numero_modulo: numero_modulo,
        titulo: titulo,
        evaluador: evaluador,
        puntaje: puntaje,
        puntaje_maximo: puntaje_maximo,
        estado: estado,
        archivo_nombre: archivo_nombre,
        fecha_archivo: fecha_archivo,
        comentario: comentario,
        es_becario: es_becario,
      ),
    );
  }

  Color _obtenerColorEstado(String estado_texto) {
    switch (estado_texto.toLowerCase()) {
      case "completada":
      case "completado":
      case "recibido":
      case "documentos recibidos":
      case "aprobado":
        return BumandColores.azulMarinoProfundo;
      case "pendiente":
      case "en revisión":
        return const Color(0xFFF59E0B);
      case "incompleto":
      case "observada":
      case "observado":
        return const Color(0xFFEF4444);
      default:
        return Colors.blueGrey;
    }
  }

  static Future<void> mostrarReceptorAcademico(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReceptorAcademicoModal(),
    );
  }

  static Future<void> mostrarReceptorMentor(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReceptorMentorModal(),
    );
  }

  static Future<void> mostrarReceptorLideresClassroom(
    BuildContext context, {
    bool es_becario = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReceptorLideresClassroomModal(es_becario: es_becario),
    );
  }

  static Future<void> mostrarReceptorSocioeconomico(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReceptorSocioeconomicoModal(),
    );
  }

  static Future<void> mostrarFormularioMentor(
    BuildContext context, {
    required int becario_id,
    String becario_nombre = "",
    String supervisor_nombre_inicial = "",
    String modalidad_llenado = "perfil_supervisor",
    String? codigo_verificacion,
    Map<String, dynamic>? evaluacion_previa,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FormularioSupervisorEvaluador(
        becario_id: becario_id,
        becario_nombre: becario_nombre,
        supervisor_nombre_inicial: supervisor_nombre_inicial,
        modalidad_llenado: modalidad_llenado,
        codigo_verificacion: codigo_verificacion,
        evaluacion_previa: evaluacion_previa,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color_estado = _obtenerColorEstado(estado);
    final es_f03 = titulo.toLowerCase().contains("f-03") ||
        titulo.toLowerCase().contains("pastor") ||
        numero_modulo == "01" ||
        numero_modulo == "1";
    final es_academica = numero_modulo == "02" ||
        numero_modulo == "2" ||
        titulo.toLowerCase().contains("académ") ||
        titulo.toLowerCase().contains("academ");
    final es_mentor = numero_modulo == "03" ||
        numero_modulo == "3" ||
        titulo.toLowerCase().contains("mentor") ||
        titulo.toLowerCase().contains("supervisor");
    final es_socioeconomica = numero_modulo == "05" ||
        numero_modulo == "5" ||
        titulo.toLowerCase().contains("socio");
    final es_lideres = numero_modulo == "04" ||
        numero_modulo == "4" ||
        titulo.toLowerCase().contains("líder") ||
        titulo.toLowerCase().contains("lider");

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "Módulo $numero_modulo",
                  style: const TextStyle(
                    color: BumandColores.AZUL_DIACONIA,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          Text(
            titulo,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: BumandColores.NEGRO,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            evaluador,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color_estado.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    estado.toLowerCase().contains("complet") ||
                            estado.toLowerCase().contains("recib")
                        ? Icons.check_circle_outline
                        : Icons.hourglass_top_outlined,
                    color: color_estado,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Estado de recepción:",
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        estado.toUpperCase(),
                        style: TextStyle(
                          color: color_estado,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: const Text(
                    "Gestión actual",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (archivo_nombre != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.description,
                      color: BumandColores.AZUL_DIACONIA,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          archivo_nombre!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (fecha_archivo != null)
                          Text(
                            fecha_archivo!,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.download, size: 18, color: Colors.grey),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (comentario != null && comentario!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Observaciones institucionales:",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "\"$comentario\"",
                    style: TextStyle(
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                      color: Colors.grey.shade800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (es_f03) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  FormularioF03Dialogo.mostrar(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: BumandColores.amarilloRadiante,
                  foregroundColor: BumandColores.azulMarinoSecundario,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.church_outlined),
                label: const Text(
                  "Abrir Formulario F-03 del Pastor",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (es_academica) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  DetalleEvaluacionModal.mostrarReceptorAcademico(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: BumandColores.AZUL_DIACONIA,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.upload_file),
                label: const Text(
                  "Subir Récord e Historial Académico",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (es_mentor) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  DetalleEvaluacionModal.mostrarReceptorMentor(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: BumandColores.AZUL_DIACONIA,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2),
                label: const Text(
                  "Mostrar mi Código QR al Mentor",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (es_lideres) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  DetalleEvaluacionModal.mostrarReceptorLideresClassroom(
                    context,
                    es_becario: es_becario,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.school_outlined),
                label: const Text(
                  "Abrir Tareas Escuela de Líderes (Classroom)",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (es_socioeconomica) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  DetalleEvaluacionModal.mostrarReceptorSocioeconomico(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: BumandColores.amarilloRadiante,
                  foregroundColor: BumandColores.azulMarinoSecundario,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.assignment_outlined),
                label: const Text(
                  "Llenar Formulario Socioeconómico",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: const Text("Cerrar"),
          ),
        ],
      ),
    );
  }
}

class CodigoQrWidget extends StatelessWidget {
  final double tamano;
  final String codigo;

  const CodigoQrWidget({
    super.key,
    this.tamano = 190,
    required this.codigo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tamano,
      height: tamano,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: QrImageView(
          data: codigo,
          version: QrVersions.auto,
          size: tamano - 24,
          backgroundColor: Colors.white,
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: Color(0xFF0F172A),
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
    );
  }
}

class _ReceptorAcademicoModal extends StatefulWidget {
  const _ReceptorAcademicoModal();

  @override
  State<_ReceptorAcademicoModal> createState() =>
      _ReceptorAcademicoModalState();
}

class _ReceptorAcademicoModalState extends State<_ReceptorAcademicoModal> {
  final _repositorio = EvaluacionesRepositorio();
  final _promedio_ctrl = TextEditingController();

  ProviderContainer? _obtenerContenedorRiverpod(BuildContext context) {
    try {
      return ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  int _periodo_seleccionado_id = 0;
  String _periodo_nombre_activo = "Periodo Activo";
  String? _mensaje_error;
  String? _mensaje_exito;
  double? _promedio_registrado_servidor;
  String? _observacion_servidor;
  bool _promedio_inicializado = false;
  bool _enviando_promedio = false;

  final Map<int, Map<String, dynamic>> _docs_por_periodo = {};

  bool _subiendo_record = false;
  bool _subiendo_historial = false;

  Map<String, dynamic> get _docActual =>
      _docs_por_periodo[_periodo_seleccionado_id] ??= {
        "record_nombre": null,
        "record_tamano": null,
        "record_url": null,
        "record_estado": "Pendiente de subida",
        "historial_nombre": null,
        "historial_tamano": null,
        "historial_url": null,
        "historial_estado": "Pendiente de subida",
      };

  @override
  void dispose() {
    _promedio_ctrl.dispose();
    super.dispose();
  }

  int _resolverPeriodoIdEfectivo(EvaluacionConsolidadaModelo? datos) {
    if (_periodo_seleccionado_id > 0) return _periodo_seleccionado_id;
    final id_modelo = datos?.periodo_id ?? 0;
    return id_modelo > 0 ? id_modelo : 0;
  }

  String _extraerNombreArchivoDesdeUrl(String url_o_nombre) {
    final limpio = url_o_nombre.trim().split('?').first.split('#').first;
    final partes = limpio.split('/');
    return partes.isNotEmpty && partes.last.trim().isNotEmpty
        ? partes.last.trim()
        : limpio;
  }

  void _sincronizarEstadoDesdeConsolidado(
    EvaluacionConsolidadaModelo? datos,
  ) {
    if (datos == null) return;
    if (datos.periodo_id > 0 && _periodo_seleccionado_id == 0) {
      _periodo_seleccionado_id = datos.periodo_id;
    }
    if (datos.periodo_nombre.trim().isNotEmpty) {
      _periodo_nombre_activo = datos.periodo_nombre.trim();
    }

    DetalleModuloEvaluacion? mod_academico;
    for (final mod in datos.desglose_modulos) {
      if (mod.modulo_id == 2) {
        mod_academico = mod;
        break;
      }
    }
    if (mod_academico == null) return;

    final doc = _docActual;
    final docs_map = mod_academico.documentos;
    final estado_mod = mod_academico.estado.trim().toLowerCase();
    final es_aprobado =
        estado_mod.contains('aprob') ||
        estado_mod.contains('complet') ||
        estado_mod.contains('convalid');

    final prom_remoto = mod_academico.promedio_academico ??
        (mod_academico.puntaje > 0 ? mod_academico.puntaje : null);
    if (prom_remoto != null && prom_remoto > 0) {
      _promedio_registrado_servidor = prom_remoto;
      if (!_promedio_inicializado && _promedio_ctrl.text.trim().isEmpty) {
        _promedio_ctrl.text = prom_remoto.toStringAsFixed(2);
        _promedio_inicializado = true;
      }
    }
    final obs_remota = mod_academico.observaciones?.trim();
    if (obs_remota != null && obs_remota.isNotEmpty) {
      _observacion_servidor = obs_remota;
    }

    final rec_meta = docs_map?['record_academico'] is Map
        ? Map<String, dynamic>.from(docs_map!['record_academico'] as Map)
        : null;
    final rec_url = mod_academico.archivo_record_academico ??
        rec_meta?['url']?.toString();
    if (rec_url != null && rec_url.trim().isNotEmpty) {
      doc['record_url'] = rec_url.trim();
      if (doc['record_nombre'] == null) {
        doc['record_nombre'] =
            rec_meta?['nombre']?.toString().trim().isNotEmpty == true
                ? rec_meta!['nombre'].toString().trim()
                : _extraerNombreArchivoDesdeUrl(rec_url);
        doc['record_tamano'] = rec_meta?['tamano']?.toString();
        doc['record_estado'] = es_aprobado ? "Aprobado ✓" : "Subido ✓";
        doc['record_remoto'] = true;
      }
    }

    final his_meta = docs_map?['historial_academico'] is Map
        ? Map<String, dynamic>.from(docs_map!['historial_academico'] as Map)
        : null;
    final his_url = mod_academico.archivo_historial_academico ??
        his_meta?['url']?.toString();
    if (his_url != null && his_url.trim().isNotEmpty) {
      doc['historial_url'] = his_url.trim();
      if (doc['historial_nombre'] == null) {
        doc['historial_nombre'] =
            his_meta?['nombre']?.toString().trim().isNotEmpty == true
                ? his_meta!['nombre'].toString().trim()
                : _extraerNombreArchivoDesdeUrl(his_url);
        doc['historial_tamano'] = his_meta?['tamano']?.toString();
        doc['historial_estado'] = es_aprobado ? "Aprobado ✓" : "Subido ✓";
        doc['historial_remoto'] = true;
      }
    }
  }

  Future<void> _subirDocumento({required bool es_record}) async {
    try {
      final resultado = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      );

      if (resultado.isNotEmpty) {
        final archivo = resultado.first;
        final bytes = await archivo.readAsBytes();
        if (!mounted) return;
        final tamano_bytes = archivo.lengthSync() ?? bytes.length;
        final tamano = tamano_bytes > 1024 * 1024
            ? "${(tamano_bytes / (1024 * 1024)).toStringAsFixed(1)} MB"
            : "${(tamano_bytes / 1024).toStringAsFixed(1)} KB";

        final datos_actuales = _obtenerContenedorRiverpod(context)
            ?.read(evaluacion_consolidada_proveedor)
            .asData
            ?.value
            .datos;
        final periodo_id_envio = _resolverPeriodoIdEfectivo(datos_actuales);

        setState(() {
          _mensaje_error = null;
          _mensaje_exito = null;
          if (es_record) {
            _subiendo_record = true;
          } else {
            _subiendo_historial = true;
          }
        });

        final res = await _repositorio.subirDocumentoAcademico(
          periodo_id: periodo_id_envio,
          tipo_documento: es_record ? 'record_academico' : 'historial_academico',
          bytes: bytes,
          nombre_archivo: archivo.name,
        );

        if (!mounted) return;
        final datos_subida = res.datos;
        final clave_archivo = es_record
            ? 'archivo_record_academico'
            : 'archivo_historial_academico';
        final url_subida = (datos_subida?['url'] ??
                datos_subida?['archivo_url'] ??
                datos_subida?[clave_archivo])
            ?.toString()
            .trim();
        setState(() {
          if (es_record) {
            _subiendo_record = false;
            if (res.exito) {
              _docActual["record_nombre"] = archivo.name;
              _docActual["record_tamano"] = tamano;
              if (url_subida != null && url_subida.isNotEmpty) {
                _docActual["record_url"] = url_subida;
              }
              _docActual["record_estado"] = "Subido ✓";
              _docActual["record_remoto"] = true;
            }
          } else {
            _subiendo_historial = false;
            if (res.exito) {
              _docActual["historial_nombre"] = archivo.name;
              _docActual["historial_tamano"] = tamano;
              if (url_subida != null && url_subida.isNotEmpty) {
                _docActual["historial_url"] = url_subida;
              }
              _docActual["historial_estado"] = "Subido ✓";
              _docActual["historial_remoto"] = true;
            }
          }
        });

        if (!res.exito) {
          final msg_error =
              res.error ?? "No se pudo subir el documento al servidor.";
          setState(() {
            _mensaje_error = msg_error;
            _mensaje_exito = null;
          });
          mostrarAvisoSobreModal(
            context,
            mensaje: msg_error,
            es_error: true,
          );
          return;
        }

        final msg_exito = es_record
            ? "Récord Académico (${archivo.name}) subido correctamente para revisión por Administración."
            : "Historial Académico (${archivo.name}) subido correctamente para revisión por Administración.";
        setState(() {
          _mensaje_error = null;
          _mensaje_exito = msg_exito;
        });

        _obtenerContenedorRiverpod(context)?.invalidate(
          evaluacion_consolidada_proveedor,
        );

        mostrarAvisoSobreModal(
          context,
          mensaje: "✓ $msg_exito",
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg_error = "Error al cargar documento: $e";
      setState(() {
        _subiendo_record = false;
        _subiendo_historial = false;
        _mensaje_error = msg_error;
        _mensaje_exito = null;
      });
      mostrarAvisoSobreModal(
        context,
        mensaje: msg_error,
        es_error: true,
      );
    }
  }

  void _eliminarDocumento({required bool es_record}) {
    setState(() {
      if (es_record) {
        _docActual["record_nombre"] = null;
        _docActual["record_tamano"] = null;
        _docActual["record_url"] = null;
        _docActual["record_estado"] = "Pendiente de subida";
        _docActual["record_remoto"] = false;
      } else {
        _docActual["historial_nombre"] = null;
        _docActual["historial_tamano"] = null;
        _docActual["historial_url"] = null;
        _docActual["historial_estado"] = "Pendiente de subida";
        _docActual["historial_remoto"] = false;
      }
    });
  }

  String _extraerEstadoServidor(
    EvaluacionConsolidadaModelo? datos_consolidados,
  ) {
    if (datos_consolidados != null) {
      for (final mod in datos_consolidados.desglose_modulos) {
        if (mod.modulo_id == 2 && mod.estado.trim().isNotEmpty) {
          return mod.estado.trim().toLowerCase();
        }
      }
    }
    return 'pendiente';
  }

  @override
  Widget build(BuildContext context) {
    if (_obtenerContenedorRiverpod(context) != null) {
      return Consumer(
        builder: (context, ref, _) {
          final evaluacion_async = ref.watch(evaluacion_consolidada_proveedor);
          final datos = evaluacion_async.asData?.value.datos;
          _sincronizarEstadoDesdeConsolidado(datos);
          final estado_servidor = _extraerEstadoServidor(datos);
          return _construirModalContenido(context, estado_servidor, datos);
        },
      );
    }
    return _construirModalContenido(context, 'pendiente', null);
  }

  Future<void> _confirmarYEnviarPromedio({
    required int periodo_id_activo,
    required bool es_observado_servidor,
    required bool alguno_enviado,
  }) async {
    if (!alguno_enviado) {
      const msg = "Debes subir primero tu Récord o Historial Académico.";
      setState(() {
        _mensaje_error = msg;
        _mensaje_exito = null;
      });
      mostrarAvisoSobreModal(context, mensaje: msg, es_error: true);
      return;
    }

    final texto_promedio = _promedio_ctrl.text.trim().replaceAll(',', '.');
    final promedio_ingresado = double.tryParse(texto_promedio);
    if (promedio_ingresado == null ||
        promedio_ingresado <= 0 ||
        promedio_ingresado > 100) {
      const msg =
          "Ingresa un Promedio Semestral Autodeclarado válido entre 1 y 100.";
      setState(() {
        _mensaje_error = msg;
        _mensaje_exito = null;
      });
      mostrarAvisoSobreModal(context, mensaje: msg, es_error: true);
      return;
    }

    setState(() {
      _enviando_promedio = true;
      _mensaje_error = null;
      _mensaje_exito = null;
    });

    final contenedor = _obtenerContenedorRiverpod(context);
    final usuario = contenedor?.read(autenticacion_proveedor).usuario;
    final becario_id = usuario?.becario_id ?? usuario?.id;

    final resultado = await _repositorio.enviarPromedioAcademico(
      becario_id: becario_id,
      periodo_id: periodo_id_activo,
      promedio_academico: promedio_ingresado,
      archivo_record_academico: _docActual["record_url"]?.toString(),
      archivo_historial_academico: _docActual["historial_url"]?.toString(),
    );

    if (!mounted) return;

    if (!resultado.exito) {
      final msg_error =
          resultado.error ?? "No se pudo registrar tu promedio académico.";
      setState(() {
        _enviando_promedio = false;
        _mensaje_error = msg_error;
        _mensaje_exito = null;
      });
      mostrarAvisoSobreModal(context, mensaje: msg_error, es_error: true);
      return;
    }

    setState(() {
      _enviando_promedio = false;
      _promedio_registrado_servidor = promedio_ingresado;
    });

    contenedor?.invalidate(evaluacion_consolidada_proveedor);
    Navigator.of(context).pop();
    mostrarAvisoSobreModal(
      context,
      mensaje: es_observado_servidor
          ? "✓ Corrección y promedio (${promedio_ingresado.toStringAsFixed(2)} pts) reenviados a Administración."
          : "✓ Promedio semestral (${promedio_ingresado.toStringAsFixed(2)} pts) y documentación enviados a Administración.",
      duracion: const Duration(seconds: 3),
    );
  }

  Widget _construirModalContenido(
    BuildContext context,
    String estado_servidor,
    EvaluacionConsolidadaModelo? datos_consolidados,
  ) {
    final periodo_id_activo = _resolverPeriodoIdEfectivo(datos_consolidados);
    final periodo_nombre =
        (datos_consolidados?.periodo_nombre.trim().isNotEmpty == true)
            ? datos_consolidados!.periodo_nombre.trim()
            : _periodo_nombre_activo;
    final es_finalizado_servidor =
        estado_servidor == 'completado' ||
        estado_servidor == 'completada' ||
        estado_servidor == 'aprobado' ||
        estado_servidor == 'aprobada' ||
        estado_servidor == 'pre_evaluado';
    final es_observado_servidor = estado_servidor.contains('observ');
    final tiene_record_remoto = _docActual['record_remoto'] == true;
    final tiene_historial_remoto = _docActual['historial_remoto'] == true;
    final ambos_cargados_servidor =
        tiene_record_remoto && tiene_historial_remoto;
    final promedio_registrado = _promedio_registrado_servidor ?? 0.0;
    final falta_promedio = !es_finalizado_servidor && promedio_registrado <= 0;
    final ya_enviado_completo =
        es_finalizado_servidor ||
        (!es_observado_servidor &&
            !falta_promedio &&
            estado_servidor != 'pendiente' &&
            estado_servidor != 'borrador' &&
            ambos_cargados_servidor);
    final puede_editar_promedio =
        !es_finalizado_servidor &&
        (es_observado_servidor || falta_promedio || !ya_enviado_completo);
    final puede_subir_record =
        !es_finalizado_servidor &&
        (es_observado_servidor || !tiene_record_remoto);
    final puede_subir_historial =
        !es_finalizado_servidor &&
        (es_observado_servidor || !tiene_historial_remoto);

    return SafeArea(
      top: true,
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            math.max(
                  MediaQuery.of(context).viewInsets.bottom,
                  MediaQuery.of(context).viewPadding.bottom,
                ) +
                24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    "Módulo 02 · Receptor Académico",
                    style: TextStyle(
                      color: BumandColores.AZUL_DIACONIA,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Text(
              "Subida de Documentos Académicos",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: BumandColores.NEGRO,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Adjunta tu Récord e Historial Académico por semestre. Ambos documentos son revisados y validados de forma directa por Administración.",
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
            if (_mensaje_error != null) ...[
              const SizedBox(height: 10),
              BannerAvisoModal(
                mensaje: _mensaje_error!,
                es_error: true,
                al_cerrar: () => setState(() => _mensaje_error = null),
              ),
            ],
            if (_mensaje_exito != null) ...[
              const SizedBox(height: 10),
              BannerAvisoModal(
                mensaje: _mensaje_exito!,
                es_error: false,
                al_cerrar: () => setState(() => _mensaje_exito = null),
              ),
            ],
            if (es_observado_servidor) ...[
              const SizedBox(height: 10),
              Container(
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
                            "Evaluación observada por Administración",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF92400E),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            (_observacion_servidor != null &&
                                    _observacion_servidor!.isNotEmpty)
                                ? _observacion_servidor!
                                : "Administración solicitó corregir tus documentos académicos o tu promedio semestral. Puedes volver a subirlos y reenviar.",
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
            ],
            const SizedBox(height: 12),

            // Badge de Revisión Directa por Administración
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFF1D4ED8),
                    size: 24,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Revisión Directa por Administración",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E40AF),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          "Los documentos se derivan directamente a Administración Académica sin convalidación previa del supervisor de prácticas.",
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF3B82F6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Semestre activo resuelto desde el servidor
            const Text(
              "Semestre Académico Vigente:",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: ChoiceChip(
                selected: true,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      periodo_nombre,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        "Activo",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                selectedColor: BumandColores.AZUL_DIACONIA,
                backgroundColor: const Color(0xFFF1F5F9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                ),
                onSelected: (_) {
                  if (periodo_id_activo > 0) {
                    setState(() {
                      _periodo_seleccionado_id = periodo_id_activo;
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: 16),

            // Tarjeta 1: Subir Récord Académico
            _construirTarjetaDocumento(
              titulo: "1. Récord Académico",
              subtitulo: "Calificaciones oficiales del $periodo_nombre",
              nombre_archivo: _docActual["record_nombre"] as String?,
              tamano_archivo: _docActual["record_tamano"] as String?,
              estado: _docActual["record_estado"] as String,
              icono: Icons.description_outlined,
              color_icono: const Color(0xFF2563EB),
              cargando: _subiendo_record,
              habilitado: puede_subir_record,
              alSubir: () => _subirDocumento(es_record: true),
              alEliminar: () => _eliminarDocumento(es_record: true),
              alVisualizar: (_docActual["record_url"]?.toString().trim().isNotEmpty == true)
                  ? () => VisorArchivoEstandarModal.mostrar(
                        context,
                        url: _docActual["record_url"].toString(),
                        nombre_archivo: _docActual["record_nombre"] as String?,
                        titulo: "Récord Académico",
                        subtitulo: periodo_nombre,
                      )
                  : null,
              texto_boton: _docActual["record_nombre"] == null
                  ? "Subir Récord Académico"
                  : (puede_subir_record ? "Cambiar Récord" : "Récord Subido ✓"),
            ),
            const SizedBox(height: 12),

            // Tarjeta 2: Subir Historial Académico
            _construirTarjetaDocumento(
              titulo: "2. Historial Académico",
              subtitulo: "Malla curricular y materias aprobadas a la fecha",
              nombre_archivo: _docActual["historial_nombre"] as String?,
              tamano_archivo: _docActual["historial_tamano"] as String?,
              estado: _docActual["historial_estado"] as String,
              icono: Icons.history_edu_outlined,
              color_icono: const Color(0xFF0D9488),
              cargando: _subiendo_historial,
              habilitado: puede_subir_historial,
              alSubir: () => _subirDocumento(es_record: false),
              alEliminar: () => _eliminarDocumento(es_record: false),
              alVisualizar: (_docActual["historial_url"]?.toString().trim().isNotEmpty == true)
                  ? () => VisorArchivoEstandarModal.mostrar(
                        context,
                        url: _docActual["historial_url"].toString(),
                        nombre_archivo: _docActual["historial_nombre"] as String?,
                        titulo: "Historial Académico",
                        subtitulo: periodo_nombre,
                      )
                  : null,
              texto_boton: _docActual["historial_nombre"] == null
                  ? "Subir Historial Académico"
                  : (puede_subir_historial ? "Cambiar Historial" : "Historial Subido ✓"),
            ),
            const SizedBox(height: 16),

            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Promedio Semestral Autodeclarado",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _promedio_ctrl,
                  enabled: puede_editar_promedio && !_enviando_promedio,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: "Ej. 82.50",
                    suffixText: "pts",
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (falta_promedio && ambos_cargados_servidor && !es_observado_servidor) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.edit_note_rounded,
                      size: 20,
                      color: Color(0xFFD97706),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Documentos cargados. Falta declarar tu Promedio Semestral Autodeclarado para completar el envío a Administración.",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (ya_enviado_completo) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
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
                        "Documentación académica completa enviada para este periodo. En espera de validación por Administración.",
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

            Builder(
              builder: (context) {
                final estado_rec = (_docActual["record_estado"] ?? "").toLowerCase();
                final estado_his = (_docActual["historial_estado"] ?? "").toLowerCase();
                final ambos_aprobados =
                    estado_rec.contains("aprob") && estado_his.contains("aprob");
                final alguno_enviado =
                    ya_enviado_completo ||
                    estado_rec.contains("subid") ||
                    estado_his.contains("subid") ||
                    estado_rec.contains("enviad") ||
                    estado_his.contains("enviad") ||
                    estado_rec.contains("aprob") ||
                    estado_his.contains("aprob");

                final texto_accion_pendiente = _enviando_promedio
                    ? "Enviando promedio..."
                    : (es_observado_servidor
                          ? "Reenviar Promedio y Documentos"
                          : "Enviar Promedio y Confirmar");

                return BotonesAccionEvaluacion(
                  expandir: true,
                  mostrar_revisar: false,
                  cargando: _enviando_promedio,
                  estado: (ambos_aprobados || ya_enviado_completo)
                      ? EstadoAccionEvaluacion.completado
                      : EstadoAccionEvaluacion.pendiente,
                  texto_pendiente: texto_accion_pendiente,
                  icono_pendiente: Icons.check_circle_outline,
                  al_ejecutar_pendiente: (ya_enviado_completo || _enviando_promedio)
                      ? null
                      : () => _confirmarYEnviarPromedio(
                            periodo_id_activo: periodo_id_activo,
                            es_observado_servidor: es_observado_servidor,
                            alguno_enviado: alguno_enviado,
                          ),
                  texto_completado: ambos_aprobados ? "Aprobado" : "Enviado",
                  al_hacer_clic_completado: null,
                );
              },
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }

  Widget _construirTarjetaDocumento({
    required String titulo,
    required String subtitulo,
    required String? nombre_archivo,
    required String? tamano_archivo,
    required String estado,
    required IconData icono,
    required Color color_icono,
    required bool cargando,
    bool habilitado = true,
    required VoidCallback alSubir,
    required VoidCallback alEliminar,
    VoidCallback? alVisualizar,
    required String texto_boton,
  }) {
    final estado_lower = estado.toLowerCase();
    final es_aprobado = estado_lower.contains("aprobado");
    final es_subido = estado_lower.contains("subido");
    final es_enviado = estado_lower.contains("enviado");

    Color color_badge_fondo = const Color(0xFFFEF3C7);
    Color color_badge_borde = const Color(0xFFFDE68A);
    Color color_badge_texto = const Color(0xFFB45309);
    IconData icono_badge = Icons.hourglass_empty;

    if (es_aprobado || es_subido) {
      color_badge_fondo = const Color(0xFFDCFCE7);
      color_badge_borde = const Color(0xFF86EFAC);
      color_badge_texto = const Color(0xFF15803D);
      icono_badge = es_aprobado ? Icons.verified_rounded : Icons.check_circle_rounded;
    } else if (es_enviado) {
      color_badge_fondo = const Color(0xFFEFF6FF);
      color_badge_borde = const Color(0xFFBFDBFE);
      color_badge_texto = const Color(0xFF1D4ED8);
      icono_badge = Icons.schedule_send_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: nombre_archivo != null
              ? BumandColores.AZUL_DIACONIA
              : const Color(0xFFCBD5E1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color_icono.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icono, color: color_icono, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      subtitulo,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color_badge_fondo,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color_badge_borde),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icono_badge, size: 12, color: color_badge_texto),
                    const SizedBox(width: 4),
                    Text(
                      estado,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: color_badge_texto,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (nombre_archivo != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.attach_file,
                    size: 16,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "$nombre_archivo ${tamano_archivo != null ? '($tamano_archivo)' : ''}",
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (habilitado)
                    IconButton(
                      icon: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                      visualDensity: VisualDensity.compact,
                      onPressed: alEliminar,
                      tooltip: "Quitar archivo",
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (cargando || !habilitado) ? null : alSubir,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: nombre_archivo == null
                        ? BumandColores.AZUL_DIACONIA
                        : const Color(0xFFF1F5F9),
                    foregroundColor: nombre_archivo == null
                        ? Colors.white
                        : BumandColores.azulMarinoSecundario,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: nombre_archivo == null
                            ? Colors.transparent
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                  icon: cargando
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(
                          nombre_archivo == null
                              ? Icons.cloud_upload_outlined
                              : Icons.replay_outlined,
                          size: 16,
                        ),
                  label: Text(
                    cargando ? "Subiendo..." : texto_boton,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (alVisualizar != null) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: alVisualizar,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: BumandColores.azulMarinoProfundo,
                    backgroundColor: BumandColores.blancoPuro,
                    side: const BorderSide(
                      color: BumandColores.azulMarinoProfundo,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text(
                    "Visualizar",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ReceptorMentorModal extends StatefulWidget {
  const _ReceptorMentorModal();

  @override
  State<_ReceptorMentorModal> createState() => _ReceptorMentorModalState();
}

class _ReceptorMentorModalState extends State<_ReceptorMentorModal> {
  final _repositorio = EvaluacionesRepositorio();
  String _qr_url = "";
  String _becario_nombre = "Becario";
  String _supervisor_nombre = "Mentor asignado";
  String _estado_evaluacion = "pendiente";
  bool _evaluado = false;
  bool _cargando_qr = true;
  String? _error_qr;

  @override
  void initState() {
    super.initState();
    _cargarMiQr();
  }

  Future<void> _cargarMiQr() async {
    setState(() {
      _cargando_qr = true;
      _error_qr = null;
    });
    final resultado = await _repositorio.obtenerMiQrModulo3();
    if (!mounted) return;
    setState(() {
      _cargando_qr = false;
      if (resultado.exito && resultado.datos != null) {
        final d = resultado.datos!;
        _qr_url = (d['qr_url'] ?? '').toString();
        _becario_nombre = (d['nombre'] ?? 'Becario').toString();
        _supervisor_nombre = (d['supervisor_nombre'] ?? 'Mentor asignado').toString();
        _evaluado = d['evaluado'] == true;
        _estado_evaluacion = (d['estado'] ?? (_evaluado ? 'evaluado' : 'pendiente')).toString();
      } else {
        _error_qr = resultado.error ?? "No se pudo obtener tu código QR identificador.";
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final es_aprobado = _estado_evaluacion.toLowerCase().contains("aprob");
    final etiqueta_estado = es_aprobado
        ? "Aprobado por Administración"
        : (_evaluado ? "Evaluado por tu Mentor" : "Pendiente de evaluación");

    return SafeArea(
      top: true,
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: SingleChildScrollView(
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              math.max(
                    MediaQuery.of(context).viewInsets.bottom,
                    MediaQuery.of(context).viewPadding.bottom,
                  ) +
                  24,
            ),
            child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  "Módulo 03 · Código QR Identificador",
                  style: TextStyle(
                    color: BumandColores.AZUL_DIACONIA,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const Text(
            "Evaluación del Mentor",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: BumandColores.NEGRO,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Muestra este código QR a tu Mentor/Tutor para que lo escanee desde su propio dispositivo e inicie sesión con su cuenta de Mentor para evaluarte.",
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.grey.shade700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _becario_nombre,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Mentor asignado: $_supervisor_nombre",
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _evaluado
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _evaluado
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                    ),
                  ),
                  child: Text(
                    etiqueta_estado,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: _evaluado
                          ? const Color(0xFF065F46)
                          : const Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: _cargando_qr
                ? const SizedBox(
                    height: 210,
                    child: Center(
                      child: CircularProgressIndicator(
                        color: BumandColores.AZUL_DIACONIA,
                      ),
                    ),
                  )
                : (_error_qr != null || _qr_url.isEmpty)
                ? Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _error_qr ?? "No se pudo generar el QR.",
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _cargarMiQr,
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text("Reintentar"),
                        ),
                      ],
                    ),
                  )
                : CodigoQrWidget(tamano: 210, codigo: _qr_url),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_outline, size: 18, color: BumandColores.AZUL_DIACONIA),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Por confidencialidad institucional, las preguntas y respuestas de esta evaluación son visibles únicamente para tu Mentor/Tutor desde su propia sesión.",
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF1E3A8A),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text("Cerrar"),
          ),
        ],
      ),
    ),
        ),
      ),
    );
  }
}

class _FormularioSupervisorEvaluador extends StatefulWidget {
  final int becario_id;
  final String becario_nombre;
  final String supervisor_nombre_inicial;
  final String modalidad_llenado;
  final String? codigo_verificacion;
  final Map<String, dynamic>? evaluacion_previa;

  const _FormularioSupervisorEvaluador({
    this.becario_id = 1,
    this.becario_nombre = "Becario",
    this.supervisor_nombre_inicial = "Mentor",
    this.modalidad_llenado = "perfil_supervisor",
    this.codigo_verificacion,
    this.evaluacion_previa,
  });

  @override
  State<_FormularioSupervisorEvaluador> createState() =>
      _FormularioSupervisorEvaluadorState();
}

class _FormularioSupervisorEvaluadorState
    extends State<_FormularioSupervisorEvaluador> {
  final _repositorio = EvaluacionesRepositorio();

  // Sección I: Datos Generales
  late final TextEditingController _mentor_ctrl;
  late final TextEditingController _becario_ctrl;
  late final TextEditingController _agencia_ctrl;
  final _semestre_ctrl = TextEditingController(text: "Periodo Activo");
  final _fecha_ctrl = TextEditingController(
    text: "${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}",
  );

  // Sección II: Preguntas 1 al 18 (Escala 1 al 10)
  static const List<Map<String, String>> PREGUNTAS_MENTOR_1_18 = [
    {
      "num": "1",
      "titulo": "Plazos establecidos",
      "desc": "Cumplimiento oportuno de plazos establecidos en sus asignaciones.",
    },
    {
      "num": "2",
      "titulo": "Calidad general del trabajo",
      "desc": "Calidad, orden, rigor y precisión del trabajo realizado.",
    },
    {
      "num": "3",
      "titulo": "Atención al detalle",
      "desc": "Cuidado en los detalles y minimización de errores en entregables.",
    },
    {
      "num": "4",
      "titulo": "Trabajo bajo presión",
      "desc": "Capacidad de adaptación y serenidad ante alta demanda o plazos ajustados.",
    },
    {
      "num": "5",
      "titulo": "Conocimientos técnicos",
      "desc": "Aplicación de conocimientos teóricos y técnicos propios de su carrera.",
    },
    {
      "num": "6",
      "titulo": "Iniciativa para resolver problemas",
      "desc": "Proactividad para resolver dificultades y proponer mejoras en procesos.",
    },
    {
      "num": "7",
      "titulo": "Comunicación clara y empática",
      "desc": "Habilidad de comunicar dudas, avances e ideas con respeto y asertividad.",
    },
    {
      "num": "8",
      "titulo": "Contribución en equipo",
      "desc": "Disposición para aportar positivamente en las actividades grupales.",
    },
    {
      "num": "9",
      "titulo": "Actitud hacia su responsable directo",
      "desc": "Respeto, receptividad y cumplimiento de directrices del tutor.",
    },
    {
      "num": "10",
      "titulo": "Respeto hacia colaboradores / cliente interno",
      "desc": "Trato cordial, inclusivo y colaborativo con compañeros de trabajo.",
    },
    {
      "num": "11",
      "titulo": "Respeto hacia proveedores / cliente externo",
      "desc": "Cortesía, puntualidad y profesionalismo en la atención a terceros.",
    },
    {
      "num": "12",
      "titulo": "Aceptación de retroalimentación constructiva",
      "desc": "Recepción positiva de correcciones y voluntad de aprendizaje continuo.",
    },
    {
      "num": "13",
      "titulo": "Actitud para colaborar",
      "desc": "Voluntad para asistir y apoyar en tareas imprevistas del área.",
    },
    {
      "num": "14",
      "titulo": "Adaptación a cambios inesperados",
      "desc": "Flexibilidad ante imprevistos, reasignación de prioridades o metodologías.",
    },
    {
      "num": "15",
      "titulo": "Asistencia regular al menos 9 horas semanales",
      "desc": "Cumplimiento cabal de la carga horaria comprometida en prácticas.",
    },
    {
      "num": "16",
      "titulo": "Puntualidad y consistencia",
      "desc": "Llegada a tiempo y compromiso constante durante la jornada laboral.",
    },
    {
      "num": "17",
      "titulo": "Comprensión de misión/visión/valores Diaconía IFD",
      "desc": "Identificación y vivencia de la identidad institucional y principios éticos.",
    },
    {
      "num": "18",
      "titulo": "Compromiso con misión y objetivos del área",
      "desc": "Alineación y sentido de pertenencia con las metas del equipo de trabajo.",
    },
  ];

  late final Map<int, int> _calificaciones_1_18;

  // Sección III: Preguntas Abiertas 19 al 21 (cualitativas, sin puntaje manual)
  final _pregunta_19_ctrl = TextEditingController();
  final _pregunta_20_ctrl = TextEditingController();
  final _pregunta_21_ctrl = TextEditingController();
  final _observaciones_ctrl = TextEditingController();

  bool _enviando = false;
  bool _mostrar_faltantes = false;

  @override
  void initState() {
    super.initState();
    _mentor_ctrl = TextEditingController(text: widget.supervisor_nombre_inicial);
    _becario_ctrl = TextEditingController(text: widget.becario_nombre);
    _agencia_ctrl = TextEditingController(
      text: widget.evaluacion_previa?['agencia']?.toString() ?? "",
    );

    final prev_calif = widget.evaluacion_previa?['calificaciones_1_18'];
    _calificaciones_1_18 = {};
    for (int i = 1; i <= 18; i++) {
      int valor = 0;
      if (prev_calif is Map) {
        final v = prev_calif[i] ?? prev_calif[i.toString()] ?? prev_calif['pregunta_$i'];
        if (v != null) valor = int.tryParse(v.toString()) ?? 0;
      } else if (prev_calif is List && prev_calif.length >= i) {
        final v = prev_calif[i - 1];
        if (v != null) valor = int.tryParse(v.toString()) ?? 0;
      }
      if (valor >= 1 && valor <= 10) {
        _calificaciones_1_18[i] = valor;
      }
    }

    if (widget.evaluacion_previa != null) {
      _pregunta_19_ctrl.text = widget.evaluacion_previa!['pregunta_19_apoyo']?.toString() ??
          widget.evaluacion_previa!['pregunta_19']?['texto']?.toString() ??
          '';
      _pregunta_20_ctrl.text = widget.evaluacion_previa!['pregunta_20_destacado']?.toString() ??
          widget.evaluacion_previa!['pregunta_20']?['texto']?.toString() ??
          '';
      _pregunta_21_ctrl.text = widget.evaluacion_previa!['pregunta_21_sugerencias']?.toString() ??
          widget.evaluacion_previa!['pregunta_21']?['texto']?.toString() ??
          '';
      _observaciones_ctrl.text = widget.evaluacion_previa!['observaciones']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _mentor_ctrl.dispose();
    _becario_ctrl.dispose();
    _agencia_ctrl.dispose();
    _semestre_ctrl.dispose();
    _fecha_ctrl.dispose();
    _pregunta_19_ctrl.dispose();
    _pregunta_20_ctrl.dispose();
    _pregunta_21_ctrl.dispose();
    _observaciones_ctrl.dispose();
    super.dispose();
  }

  double _calcularPromedio1_18() {
    if (_calificaciones_1_18.isEmpty) return 0.0;
    final suma = _calificaciones_1_18.values.fold(0, (acc, n) => acc + n);
    return suma / _calificaciones_1_18.length;
  }

  Future<void> _enviarEvaluacionMentor() async {
    final faltantes = <int>[
      for (int i = 1; i <= 18; i++)
        if (_calificaciones_1_18[i] == null) i,
    ];
    if (faltantes.isNotEmpty) {
      setState(() => _mostrar_faltantes = true);
      final resumen = faltantes.take(5).map((n) => '#$n').join(', ');
      mostrarAvisoSobreModal(
        context,
        mensaje:
            "Faltan ${faltantes.length} pregunta(s) por calificar ($resumen${faltantes.length > 5 ? '...' : ''}). Seleccione una opción del 1 al 10 en todas.",
        es_error: true,
        duracion: const Duration(seconds: 4),
      );
      return;
    }

    setState(() => _enviando = true);

    final calificaciones_map = <String, dynamic>{
      for (final entry in _calificaciones_1_18.entries)
        "pregunta_${entry.key}": entry.value,
    };

    final respuestas_completas = <String, dynamic>{
      "mentor": _mentor_ctrl.text.trim(),
      "becario": _becario_ctrl.text.trim(),
      "agencia": _agencia_ctrl.text.trim(),
      "semestre": _semestre_ctrl.text.trim(),
      "fecha": _fecha_ctrl.text.trim(),
      "modalidad_llenado": widget.modalidad_llenado,
      if (widget.codigo_verificacion != null)
        "codigo_verificacion": widget.codigo_verificacion,
      "calificaciones_1_18": calificaciones_map,
      "promedio_1_18": _calcularPromedio1_18(),
      "pregunta_19": {
        "texto": _pregunta_19_ctrl.text.trim(),
      },
      "pregunta_20": {
        "texto": _pregunta_20_ctrl.text.trim(),
      },
      "pregunta_21": {
        "texto": _pregunta_21_ctrl.text.trim(),
      },
    };

    int periodo_id_mentor = 0;
    try {
      final contenedor = ProviderScope.containerOf(context, listen: false);
      periodo_id_mentor = contenedor
              .read(evaluacion_consolidada_proveedor)
              .asData
              ?.value
              .datos
              ?.periodo_id ??
          0;
    } catch (_) {}

    final resultado = await _repositorio.enviarEvaluacionMentorQr(
      becario_id: widget.becario_id,
      periodo_id: periodo_id_mentor,
      supervisor_nombre: _mentor_ctrl.text.trim(),
      modalidad_llenado: widget.modalidad_llenado,
      codigo_verificacion: widget.codigo_verificacion,
      respuestas: respuestas_completas,
      calificaciones_1_18: calificaciones_map,
      pregunta_19_apoyo: _pregunta_19_ctrl.text.trim(),
      pregunta_20_destacado: _pregunta_20_destacado(),
      pregunta_21_sugerencias: _pregunta_21_ctrl.text.trim(),
      observaciones: _observaciones_ctrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _enviando = false);

    if (resultado.exito) {
      Navigator.of(context).pop();
      mostrarAvisoSobreModal(
        context,
        mensaje: "✓ Evaluación del Mentor registrada exitosamente en BUMAND.",
        duracion: const Duration(seconds: 4),
      );
    } else {
      mostrarAvisoSobreModal(
        context,
        mensaje: resultado.error ?? "No se pudo registrar la evaluación.",
        es_error: true,
      );
    }
  }

  String _pregunta_20_destacado() => _pregunta_20_ctrl.text.trim();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  "Módulo 03 · Formulario Mentor F-03",
                  style: TextStyle(
                    color: BumandColores.AZUL_DIACONIA,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              "Evaluación del Becario por el Mentor",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: BumandColores.NEGRO,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              "Formulario oficial de prácticas preprofesionales (18 preguntas escala 1-10 + 3 preguntas abiertas).",
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          const Divider(height: 20),
          Expanded(
            child: ListView(
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: widget.modalidad_llenado == 'perfil_supervisor'
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: widget.modalidad_llenado == 'perfil_supervisor'
                          ? const Color(0xFF86EFAC)
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        widget.modalidad_llenado == 'perfil_supervisor'
                            ? Icons.verified_user_rounded
                            : Icons.phonelink_lock_rounded,
                        color: widget.modalidad_llenado == 'perfil_supervisor'
                            ? const Color(0xFF047857)
                            : const Color(0xFFB45309),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.modalidad_llenado == 'perfil_supervisor'
                              ? "Perfil Móvil del Mentor · Código OTP Validado${widget.evaluacion_previa != null ? ' (Modo Edición)' : ''}"
                              : "Celular del Estudiante · Código OTP Validado",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: widget.modalidad_llenado == 'perfil_supervisor'
                                ? const Color(0xFF047857)
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // SECCIÓN I: Datos Generales
                _construirCabeceraSeccion(
                  "Sección I — Datos Generales",
                  Icons.badge_outlined,
                ),
                const SizedBox(height: 8),
                _construirCampo("Nombre del Mentor Evaluador(a)", _mentor_ctrl),
                const SizedBox(height: 10),
                _construirCampo("Nombre del Becario", _becario_ctrl),
                const SizedBox(height: 10),
                _construirCampo("Unidad o Agencia de Prácticas", _agencia_ctrl),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _construirCampo("Semestre / Gestión", _semestre_ctrl)),
                    const SizedBox(width: 10),
                    Expanded(child: _construirCampo("Fecha", _fecha_ctrl)),
                  ],
                ),
                const SizedBox(height: 20),

                // SECCIÓN II: Preguntas 1 al 18
                _construirCabeceraSeccion(
                  "Sección II — Preguntas 1 al 18 (${_calificaciones_1_18.length}/18)",
                  Icons.star_rate_outlined,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 10),
                  child: Text(
                    "Seleccione una puntuación del 1 (más bajo) al 10 (excelente) en cada criterio. Todas son obligatorias.",
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                  ),
                ),
                ...PREGUNTAS_MENTOR_1_18.map((item) {
                  final numero = int.parse(item["num"]!);
                  final int? valor_actual = _calificaciones_1_18[numero];
                  final sin_responder = valor_actual == null;
                  final marcar_error = _mostrar_faltantes && sin_responder;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: marcar_error
                          ? const Color(0xFFFFF1F2)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: marcar_error
                            ? const Color(0xFFF43F5E)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: "${item["num"]}. ",
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: BumandColores.AZUL_DIACONIA,
                                          ),
                                        ),
                                        TextSpan(
                                          text: item["titulo"]!,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: BumandColores.NEGRO,
                                          ),
                                        ),
                                        const TextSpan(
                                          text: " *",
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: Color(0xFFDC2626),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item["desc"]!,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!sin_responder)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: BumandColores.AZUL_DIACONIA.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  "$valor_actual/10",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11.5,
                                    color: BumandColores.AZUL_DIACONIA,
                                  ),
                                ),
                              )
                            else if (marcar_error)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEE2E2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFFCA5A5),
                                  ),
                                ),
                                child: const Text(
                                  "Pendiente",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10.5,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Barra horizontal contigua de 1 a 10 sin selección predeterminada
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFF94A3B8),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              children: List.generate(10, (idx) {
                                final nota = idx + 1;
                                final seleccionada = valor_actual == nota;
                                return Expanded(
                                  child: InkWell(
                                    onTap: () {
                                      setState(() {
                                        _calificaciones_1_18[numero] = nota;
                                      });
                                    },
                                    child: Container(
                                      height: 36,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: seleccionada
                                            ? BumandColores.AZUL_DIACONIA
                                            : Colors.white,
                                        border: idx > 0
                                            ? const Border(
                                                left: BorderSide(
                                                  color: Color(0xFF94A3B8),
                                                  width: 0.8,
                                                ),
                                              )
                                            : null,
                                      ),
                                      child: Text(
                                        "$nota",
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: seleccionada
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                          color: seleccionada
                                              ? Colors.white
                                              : const Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Más bajo",
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            Text(
                              "Excelente",
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 16),

                // SECCIÓN III: Preguntas Abiertas 19 al 21
                _construirCabeceraSeccion(
                  "Sección III — Preguntas Abiertas (19 al 21)",
                  Icons.edit_note_outlined,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 10),
                  child: Text(
                    "Preguntas cualitativas de retroalimentación y sugerencias.",
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                  ),
                ),

                // Pregunta 19
                _construirPreguntaAbierta(
                  "19",
                  "¿Cómo describiría el apoyo que ha recibido del becario durante este semestre?",
                  _pregunta_19_ctrl,
                ),
                const SizedBox(height: 12),

                // Pregunta 20
                _construirPreguntaAbierta(
                  "20",
                  "¿Hubo alguna tarea o proyecto en particular en el que el becario haya destacado positivamente?",
                  _pregunta_20_ctrl,
                ),
                const SizedBox(height: 12),

                // Pregunta 21
                _construirPreguntaAbierta(
                  "21",
                  "¿Qué sugerencias tiene respecto al programa BUMAND?",
                  _pregunta_21_ctrl,
                ),
                const SizedBox(height: 12),

                // Resumen del cálculo oficial sobre 20 pts
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Calificación Definitiva Mentor",
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF065F46),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _calificaciones_1_18.isEmpty
                                  ? "0/18 preguntas respondidas"
                                  : "${_calificaciones_1_18.length}/18 respondidas · Promedio ${_calcularPromedio1_18().toStringAsFixed(2)}/10",
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF047857),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _calificaciones_1_18.isEmpty
                            ? "— / 20 pts"
                            : "${(_calcularPromedio1_18() * 2).clamp(0, 20).toStringAsFixed(1)} / 20 pts",
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: BumandColores.AZUL_DIACONIA,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Observaciones
                const Text(
                  "Observaciones adicionales del tutor",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _observaciones_ctrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: "Observaciones finales de desempeño institucional...",
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Botón Enviar
                Builder(
                  builder: (context) {
                    final estado_previo =
                        widget.evaluacion_previa?['estado']?.toString().toLowerCase() ??
                        '';
                    final es_aprobado = estado_previo.contains('aprob');
                    final es_evaluado = widget.evaluacion_previa != null;

                    return BotonesAccionEvaluacion(
                      expandir: true,
                      mostrar_revisar: false,
                      estado: (es_aprobado || es_evaluado)
                          ? EstadoAccionEvaluacion.completado
                          : EstadoAccionEvaluacion.pendiente,
                      texto_pendiente:
                          _enviando ? "Guardando..." : "Enviar Evaluación",
                      icono_pendiente: Icons.check_circle_outline,
                      al_ejecutar_pendiente: _enviarEvaluacionMentor,
                      texto_completado: es_aprobado
                          ? "Aprobado"
                          : (_enviando ? "Actualizando..." : "Evaluado (Actualizar)"),
                      al_hacer_clic_completado:
                          es_aprobado ? null : _enviarEvaluacionMentor,
                      cargando: _enviando,
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCabeceraSeccion(String titulo, IconData icono) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(icono, size: 16, color: BumandColores.AZUL_DIACONIA),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              titulo,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: BumandColores.AZUL_DIACONIA,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCampo(String etiqueta, TextEditingController ctrl) {
    return Column(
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
          controller: ctrl,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirPreguntaAbierta(
    String numero,
    String titulo,
    TextEditingController ctrl,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BumandColores.AZUL_DIACONIA,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  numero,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: BumandColores.NEGRO,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: "Escriba la respuesta del mentor...",
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceptorLideresClassroomModal extends ConsumerStatefulWidget {
  final bool es_becario;

  const _ReceptorLideresClassroomModal({
    this.es_becario = true,
  });

  @override
  ConsumerState<_ReceptorLideresClassroomModal> createState() =>
      _ReceptorLideresClassroomModalState();
}

class _ReceptorLideresClassroomModalState
    extends ConsumerState<_ReceptorLideresClassroomModal> {
  final _repositorio = EvaluacionesRepositorio();

  List<TareaEscuelaLideresModelo> _tareas = const [];
  String _filtro = "Todas";
  bool _cargando_tareas = true;

  final Map<int, List<Map<String, dynamic>>> _evidencias_seleccionadas = {};
  final Map<int, bool> _entregando_por_tarea = {};
  final Map<int, String> _progreso_subida_por_tarea = {};
  String? _eliminando_archivo_id;

  static const List<String> _meses_cortos_es = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sept',
    'oct',
    'nov',
    'dic',
  ];

  String _formatearFechaHoraBolivia(String? valor) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) return '';

    final solo_fecha = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(texto);
    if (solo_fecha != null) {
      final anio = int.tryParse(solo_fecha.group(1) ?? '') ?? 0;
      final mes = (int.tryParse(solo_fecha.group(2) ?? '') ?? 1) - 1;
      final dia = int.tryParse(solo_fecha.group(3) ?? '') ?? 1;
      if (mes >= 0 && mes < 12) {
        return '$dia ${_meses_cortos_es[mes]} $anio';
      }
      return texto;
    }

    final local_sin_tz = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::\d{2})?$',
    ).firstMatch(texto);
    if (local_sin_tz != null) {
      final anio = int.tryParse(local_sin_tz.group(1) ?? '') ?? 0;
      final mes = (int.tryParse(local_sin_tz.group(2) ?? '') ?? 1) - 1;
      final dia = int.tryParse(local_sin_tz.group(3) ?? '') ?? 1;
      final hh = local_sin_tz.group(4) ?? '00';
      final mm = local_sin_tz.group(5) ?? '00';
      if (mes >= 0 && mes < 12) {
        return '$dia ${_meses_cortos_es[mes]} $anio, $hh:$mm';
      }
      return texto;
    }

    final fecha_parseada = DateTime.tryParse(texto);
    if (fecha_parseada == null) return texto;
    final bolivia = fecha_parseada.toUtc().subtract(const Duration(hours: 4));
    final mes_txt = _meses_cortos_es[bolivia.month - 1];
    final hh = bolivia.hour.toString().padLeft(2, '0');
    final mm = bolivia.minute.toString().padLeft(2, '0');
    return '${bolivia.day} $mes_txt ${bolivia.year}, $hh:$mm';
  }

  bool _esArchivoImagen(String nombre) {
    final lower = nombre.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  @override
  void initState() {
    super.initState();
    _cargarTareas();
  }

  Future<void> _cargarTareas() async {
    if (mounted && !_cargando_tareas) {
      setState(() => _cargando_tareas = true);
    }
    try {
      final becario_id = await _obtenerBecarioIdAutenticado(context);
      final resultado = await _repositorio.obtenerTareasEscuelaLideres(
        becario_id: becario_id,
      );
      if (!mounted) return;
      setState(() {
        if (resultado.exito && resultado.datos != null) {
          _tareas = resultado.datos!;
        }
        _cargando_tareas = false;
      });
      ref.invalidate(notificaciones_conteo_proveedor);
      ref.invalidate(notificaciones_notificador_proveedor);
    } catch (_) {
      if (!mounted) return;
      setState(() => _cargando_tareas = false);
    }
  }

  Future<void> _seleccionarEvidencia(int numero_tarea) async {
    try {
      final resultado = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'docx'],
      );

      if (resultado.isNotEmpty) {
        const int max_bytes = 25 * 1024 * 1024;
        final nuevos = <Map<String, dynamic>>[];
        int omitidos = 0;

        for (final archivo in resultado) {
          final bytes = await archivo.readAsBytes();
          final tamano_bytes = bytes.length;
          if (tamano_bytes <= 0) continue;
          if (tamano_bytes > max_bytes) {
            omitidos++;
            continue;
          }
          final tamano = tamano_bytes >= 1024 * 1024
              ? "${(tamano_bytes / (1024 * 1024)).toStringAsFixed(1)} MB"
              : "${math.max(1, (tamano_bytes / 1024).round())} KB";
          nuevos.add({
            'id_local': '${DateTime.now().microsecondsSinceEpoch}_${nuevos.length}',
            'nombre': archivo.name,
            'tamano': tamano,
            'bytes': bytes,
          });
        }

        if (!mounted) return;
        if (omitidos > 0) {
          mostrarAvisoSobreModal(
            context,
            mensaje: "$omitidos archivo(s) superan 25 MB y fueron omitidos.",
            es_error: true,
          );
        }

        if (nuevos.isNotEmpty) {
          setState(() {
            final existentes = List<Map<String, dynamic>>.from(
              _evidencias_seleccionadas[numero_tarea] ?? const [],
            );
            for (final item in nuevos) {
              final ya_esta = existentes.any(
                (e) =>
                    e['nombre'] == item['nombre'] &&
                    (e['bytes'] as List<int>).length ==
                        (item['bytes'] as List<int>).length,
              );
              if (!ya_esta) {
                existentes.add(item);
              }
            }
            _evidencias_seleccionadas[numero_tarea] = existentes;
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      mostrarAvisoSobreModal(
        context,
        mensaje: "Error al seleccionar evidencia(s): $e",
        es_error: true,
      );
    }
  }

  Future<void> _entregarTarea(int numero_tarea) async {
    final evidencias = List<Map<String, dynamic>>.from(
      _evidencias_seleccionadas[numero_tarea] ?? const [],
    );
    if (evidencias.isEmpty) {
      mostrarAvisoSobreModal(
        context,
        mensaje: "Por favor adjunta uno o varios archivos de evidencia antes de enviar.",
        es_error: true,
      );
      return;
    }

    setState(() {
      _entregando_por_tarea[numero_tarea] = true;
      _progreso_subida_por_tarea[numero_tarea] = 'Subiendo 1/${evidencias.length}...';
    });

    final becario_id = await _obtenerBecarioIdAutenticado(context);
    int subidos_ok = 0;
    final errores = <String>[];
    final fallidos_restantes = <Map<String, dynamic>>[];
    Map<String, dynamic>? ultima_respuesta;

    for (var i = 0; i < evidencias.length; i++) {
      final ev = evidencias[i];
      final nombre_archivo = ev['nombre'] as String;
      final bytes = ev['bytes'] as List<int>;

      if (mounted) {
        setState(() {
          _progreso_subida_por_tarea[numero_tarea] =
              'Subiendo ${i + 1}/${evidencias.length}...';
        });
      }

      final res_subida = await _repositorio.subirArchivoEvidenciaTareaLideres(
        tarea_numero: numero_tarea,
        becario_id: becario_id,
        bytes: bytes,
        nombre_archivo: nombre_archivo,
        al_progresar: (pct) {
          if (!mounted) return;
          setState(() {
            _progreso_subida_por_tarea[numero_tarea] =
                'Subiendo ${i + 1}/${evidencias.length} ($pct%)';
          });
        },
      );

      if (res_subida.exito && res_subida.datos != null) {
        subidos_ok++;
        ultima_respuesta = res_subida.datos;
      } else {
        errores.add('$nombre_archivo: ${res_subida.error ?? "Error al subir"}');
        fallidos_restantes.add(ev);
      }
    }

    if (!mounted) return;

    List<ArchivoEvidenciaLideresModelo>? lista_actualizada;
    if (ultima_respuesta != null) {
      final crudos = ultima_respuesta['archivos_evidencia'] ??
          (ultima_respuesta['entrega'] is Map
              ? (ultima_respuesta['entrega'] as Map)['archivos_evidencia']
              : null);
      if (crudos is List) {
        lista_actualizada = crudos
            .whereType<Map>()
            .toList()
            .asMap()
            .entries
            .map(
              (entry) => ArchivoEvidenciaLideresModelo.desdeJson(
                Map<String, dynamic>.from(entry.value),
                indice_respaldo: entry.key,
              ),
            )
            .where((a) => a.url.isNotEmpty)
            .toList();
      }
    }

    setState(() {
      _entregando_por_tarea[numero_tarea] = false;
      _progreso_subida_por_tarea.remove(numero_tarea);
      if (fallidos_restantes.isEmpty) {
        _evidencias_seleccionadas.remove(numero_tarea);
      } else {
        _evidencias_seleccionadas[numero_tarea] = fallidos_restantes;
      }

      if (subidos_ok > 0) {
        final index = _tareas.indexWhere((t) => t.numero == numero_tarea);
        if (index != -1) {
          final archivos_final = lista_actualizada ?? _tareas[index].archivos_evidencia;
          final primero = archivos_final.isNotEmpty ? archivos_final.first : null;
          _tareas[index] = _tareas[index].copiarCon(
            estado: 'entregado',
            evidencia_nombre: primero?.nombre ?? _tareas[index].evidencia_nombre,
            archivo_evidencia_url: primero?.url ?? _tareas[index].archivo_evidencia_url,
            archivos_evidencia: archivos_final,
            fecha_entrega: DateTime.now().toUtc().toIso8601String(),
          );
        }
      }
    });

    if (subidos_ok > 0) {
      await _cargarTareas();
    }

    if (!mounted) return;
    if (errores.isEmpty) {
      mostrarAvisoSobreModal(
        context,
        mensaje: subidos_ok == 1
            ? "✓ Documento subido en Tarea $numero_tarea."
            : "✓ $subidos_ok documentos subidos en Tarea $numero_tarea.",
        duracion: const Duration(seconds: 3),
      );
    } else if (subidos_ok > 0) {
      mostrarAvisoSobreModal(
        context,
        mensaje:
            "Se subieron $subidos_ok de ${evidencias.length} archivos. Con error: ${errores.first}",
        es_error: true,
        duracion: const Duration(seconds: 4),
      );
    } else {
      mostrarAvisoSobreModal(
        context,
        mensaje: errores.first,
        es_error: true,
        duracion: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _eliminarArchivoSubido(
    TareaEscuelaLideresModelo tarea,
    ArchivoEvidenciaLideresModelo archivo,
  ) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Eliminar documento',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          '¿Deseas eliminar "${archivo.nombre}" de la Tarea #${tarea.numero}? Esta acción borrará el archivo del servidor.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;
    setState(() => _eliminando_archivo_id = archivo.id);

    final becario_id = await _obtenerBecarioIdAutenticado(context);
    final res = await _repositorio.eliminarArchivoEvidenciaTareaLideres(
      tarea_numero: tarea.numero,
      becario_id: becario_id,
      archivo_id: archivo.id,
      url: archivo.url,
    );

    if (!mounted) return;
    setState(() => _eliminando_archivo_id = null);

    if (!res.exito) {
      mostrarAvisoSobreModal(
        context,
        mensaje: res.error ?? 'No se pudo eliminar el documento.',
        es_error: true,
      );
      return;
    }

    await _cargarTareas();
    if (!mounted) return;
    mostrarAvisoSobreModal(
      context,
      mensaje: 'Documento "${archivo.nombre}" eliminado correctamente.',
      duracion: const Duration(seconds: 3),
    );
  }

  void _abrirDialogoCalificar(TareaEscuelaLideresModelo tarea) {
    final puntaje_ctrl = TextEditingController();
    final retro_ctrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.rate_review_outlined, color: BumandColores.AZUL_DIACONIA),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                "Calificar Tarea ${tarea.numero}",
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tarea.tema,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Puntaje (0 - 100):",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: puntaje_ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: "Ej. 95",
                suffixText: "pts",
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Retroalimentación formativa:",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: retro_ctrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: "Observaciones teológicas y pastorales...",
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("Cancelar"),
          ),
          OutlinedButton(
            onPressed: () async {
              final retro = retro_ctrl.text.trim().isEmpty
                  ? "Entrega observada. Por favor corrige y vuelve a subir tu tarea."
                  : retro_ctrl.text.trim();
              Navigator.of(ctx).pop();

              final becario_id = await _obtenerBecarioIdAutenticado(context);
              final res_rev = await _repositorio.revisarTareaLideres(
                tarea_numero: tarea.numero,
                entrega_id: tarea.entrega_id,
                becario_id: becario_id,
                puntaje: 0,
                retroalimentacion: retro,
                estado: 'observado',
              );

              if (!mounted) return;
              if (!res_rev.exito) {
                mostrarAvisoSobreModal(
                  context,
                  mensaje: res_rev.error ?? "Error al observar la tarea.",
                  es_error: true,
                );
                return;
              }
              setState(() {
                final idx = _tareas.indexWhere((t) => t.numero == tarea.numero);
                if (idx != -1) {
                  _tareas[idx] = _tareas[idx].copiarCon(
                    estado: 'observado',
                    puntaje_obtenido: 0,
                    retroalimentacion: retro,
                  );
                }
              });

              mostrarAvisoSobreModal(
                context,
                mensaje: "Tarea ${tarea.numero} marcada como OBSERVADA / RECHAZADA.",
                es_error: true,
              );
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFEF4444)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Rechazar / Observar"),
          ),
          ElevatedButton(
            onPressed: () async {
              final puntaje = double.tryParse(puntaje_ctrl.text.trim());
              if (puntaje == null || puntaje < 0 || puntaje > 100) {
                mostrarAvisoSobreModal(
                  context,
                  mensaje: "Ingresa un puntaje válido entre 0 y 100.",
                  es_error: true,
                );
                return;
              }
              final retro = retro_ctrl.text.trim();
              Navigator.of(ctx).pop();

              final becario_id = await _obtenerBecarioIdAutenticado(context);
              final res_rev = await _repositorio.revisarTareaLideres(
                tarea_numero: tarea.numero,
                entrega_id: tarea.entrega_id,
                becario_id: becario_id,
                puntaje: puntaje,
                retroalimentacion: retro,
                estado: 'revisado',
              );

              if (!mounted) return;
              if (!res_rev.exito) {
                mostrarAvisoSobreModal(
                  context,
                  mensaje: res_rev.error ?? "Error al guardar la revisión.",
                  es_error: true,
                );
                return;
              }
              setState(() {
                final idx = _tareas.indexWhere((t) => t.numero == tarea.numero);
                if (idx != -1) {
                  _tareas[idx] = _tareas[idx].copiarCon(
                    estado: 'revisado',
                    puntaje_obtenido: puntaje,
                    retroalimentacion: retro,
                  );
                }
              });

              mostrarAvisoSobreModal(
                context,
                mensaje: "✓ Tarea ${tarea.numero} aprobada y sellada como REVISADA.",
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: BumandColores.AZUL_DIACONIA,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Aprobar Revisión"),
          ),
        ],
      ),
    );
  }

  String _resolverUrlRecurso(String url_cruda) {
    final limpia = url_cruda.trim();
    if (limpia.startsWith('http://') || limpia.startsWith('https://')) {
      return limpia;
    }
    if (limpia.startsWith('/')) {
      return '${ApiConstantes.RUTA_BASE}$limpia';
    }
    return '${ApiConstantes.RUTA_BASE}/$limpia';
  }

  void _abrirModalRecursoLectura({
    required String titulo,
    required String url_cruda,
    required bool es_pdf,
  }) {
    if (es_pdf) {
      final nombre_descarga = titulo.toLowerCase().endsWith('.pdf')
          ? titulo
          : '$titulo.pdf';
      VisorArchivoEstandarModal.mostrar(
        context,
        url: url_cruda,
        nombre_archivo: nombre_descarga,
        titulo: 'Material PDF de Lectura',
        subtitulo: titulo,
      );
      return;
    }

    final url_completa = _resolverUrlRecurso(url_cruda);
    String? estado_descarga;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx_st, setStateModal) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(
                Icons.link_rounded,
                color: BumandColores.AZUL_DIACONIA,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Enlace de Lectura",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: SelectableText(
                    url_completa,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: BumandColores.azulMarinoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (estado_descarga != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Text(
                      estado_descarga!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF15803D),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text("Cerrar"),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: url_completa));
                        if (!ctx.mounted) return;
                        setStateModal(() {
                          estado_descarga = "✓ URL copiada al portapapeles.";
                        });
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text("Copiar URL"),
                    ),
                    ElevatedButton.icon(
                      onPressed: () async {
                        final abierto = await abrirUrlEnNavegador(url_completa);
                        if (!abierto) {
                          await Clipboard.setData(ClipboardData(text: url_completa));
                        }
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                        if (!mounted) return;
                        mostrarAvisoSobreModal(
                          context,
                          mensaje: abierto
                              ? "Abriendo enlace de lectura en el navegador"
                              : "Enlace copiado al portapapeles para abrir en el navegador",
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: BumandColores.AZUL_DIACONIA,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(
                        Icons.open_in_browser_rounded,
                        size: 16,
                      ),
                      label: const Text("Abrir enlace"),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool esEstadoObservado(TareaEscuelaLideresModelo t) {
      final est = t.estado.toLowerCase();
      return est.contains("observ") || est.contains("rechaz");
    }

    bool esEstadoRevisado(TareaEscuelaLideresModelo t) {
      final est = t.estado.toLowerCase();
      return !esEstadoObservado(t) &&
          (est.contains("revisad") || est.contains("aprob"));
    }

    final tareas_filtradas = _tareas.where((t) {
      if (_filtro == "Pendientes") {
        return t.estado.toLowerCase().contains("pendiente");
      }
      if (_filtro == "Entregadas") {
        return t.estado.toLowerCase().contains("entregad");
      }
      if (_filtro == "Observadas") return esEstadoObservado(t);
      if (_filtro == "Revisadas") return esEstadoRevisado(t);
      return true;
    }).toList();

    final cantidad_revisadas = _tareas.where(esEstadoRevisado).length;
    final cantidad_observadas = _tareas.where(esEstadoObservado).length;
    final cantidad_entregadas =
        _tareas.where((t) => t.estado.toLowerCase().contains("entregad")).length;
    final cantidad_pendientes =
        _tareas.where((t) => t.estado.toLowerCase().contains("pendiente")).length;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    "Módulo 04 · Escuela de Líderes CETI",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFF6366F1),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: "Actualizar tareas y lecturas",
                    icon: _cargando_tareas
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF6366F1),
                            ),
                          )
                        : const Icon(
                            Icons.refresh_rounded,
                            size: 20,
                            color: Color(0xFF6366F1),
                          ),
                    onPressed: _cargando_tareas ? null : _cargarTareas,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ],
          ),
          const Text(
            "Aula Virtual · Escuela de Líderes",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: BumandColores.NEGRO,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            "Tareas registradas en base de datos · Escuela de Líderes",
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),

          // Resumen de progreso de las 12 tareas
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF6366F1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        "Progreso de Tareas Semestrales",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "$cantidad_revisadas de ${_tareas.length} revisadas",
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: _tareas.isEmpty ? 0 : cantidad_revisadas / _tareas.length,
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF4ADE80)),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      "• $cantidad_revisadas Revisadas",
                      style: const TextStyle(
                        color: Color(0xFF86EFAC),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "• $cantidad_entregadas Entregadas",
                      style: const TextStyle(
                        color: Color(0xFF93C5FD),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "• $cantidad_pendientes Pendientes",
                      style: const TextStyle(
                        color: Color(0xFFFDE68A),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (cantidad_observadas > 0)
                      Text(
                        "• $cantidad_observadas Observadas",
                        style: const TextStyle(
                          color: Color(0xFFFCA5A5),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (cantidad_observadas > 0) ...[
            Material(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _filtro = "Observadas"),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: Color(0xFFDC2626),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Notificación: Tienes $cantidad_observadas tarea(s) rechazada(s) / observada(s) por tu Mentor. Revisa el motivo y vuelve a entregar.",
                          style: const TextStyle(
                            color: Color(0xFF991B1B),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFFDC2626),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],

          if (cantidad_revisadas > 0) ...[
            Material(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _filtro = "Revisadas"),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: Color(0xFF16A34A),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Notificación: Tienes $cantidad_revisadas tarea(s) aprobada(s) por tu Mentor.",
                          style: const TextStyle(
                            color: Color(0xFF166534),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF16A34A),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Chips de filtro
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _construirChipFiltro("Todas", _tareas.length),
                const SizedBox(width: 6),
                _construirChipFiltro("Pendientes", cantidad_pendientes),
                const SizedBox(width: 6),
                _construirChipFiltro("Entregadas", cantidad_entregadas),
                const SizedBox(width: 6),
                if (cantidad_observadas > 0) ...[
                  _construirChipFiltro("Observadas", cantidad_observadas),
                  const SizedBox(width: 6),
                ],
                _construirChipFiltro("Revisadas", cantidad_revisadas),
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (_cargando_tareas) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(
                minHeight: 3,
                color: Color(0xFF6366F1),
                backgroundColor: Color(0xFFE0E7FF),
              ),
            ),
            const SizedBox(height: 8),
          ],

          Expanded(
            child: (!_cargando_tareas && tareas_filtradas.isEmpty)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.assignment_outlined,
                            size: 46,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            "No hay tareas registradas",
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Actualmente no existen tareas asignadas en la base de datos.",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: tareas_filtradas.length,
                    itemBuilder: (context, index) {
                      final tarea = tareas_filtradas[index];
                      return _construirTarjetaTarea(tarea);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _construirChipFiltro(String etiqueta, int cantidad) {
    final es_activo = _filtro == etiqueta;
    return ChoiceChip(
      selected: es_activo,
      label: Text(
        "$etiqueta ($cantidad)",
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: es_activo ? FontWeight.bold : FontWeight.w500,
          color: es_activo ? Colors.white : const Color(0xFF334155),
        ),
      ),
      selectedColor: const Color(0xFF6366F1),
      backgroundColor: const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: es_activo ? const Color(0xFF6366F1) : const Color(0xFFCBD5E1),
        ),
      ),
      onSelected: (val) {
        if (val) {
          setState(() => _filtro = etiqueta);
        }
      },
    );
  }

  Widget _construirListaEvidenciasSubidas(
    TareaEscuelaLideresModelo tarea, {
    required bool permitir_eliminar,
  }) {
    final archivos = tarea.archivos_evidencia.isNotEmpty
        ? tarea.archivos_evidencia
        : (tarea.archivo_evidencia_url?.trim().isNotEmpty == true
            ? [
                ArchivoEvidenciaLideresModelo(
                  id: 'legacy-${tarea.entrega_id ?? tarea.numero}',
                  url: tarea.archivo_evidencia_url!.trim(),
                  nombre: tarea.evidencia_nombre ?? 'Evidencia.pdf',
                  fecha_subida: tarea.fecha_entrega,
                ),
              ]
            : const <ArchivoEvidenciaLideresModelo>[]);

    if (archivos.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.folder_copy_outlined,
                size: 15,
                color: Color(0xFF1D4ED8),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  archivos.length == 1
                      ? "1 documento subido"
                      : "${archivos.length} documentos subidos",
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var idx = 0; idx < archivos.length; idx++) ...[
            if (idx > 0) const SizedBox(height: 6),
            Builder(
              builder: (_) {
                final arch = archivos[idx];
                final fecha_txt = _formatearFechaHoraBolivia(
                  arch.fecha_subida ?? tarea.fecha_entrega,
                );
                final subtitulo_partes = <String>[
                  if (arch.tamano != null && arch.tamano!.trim().isNotEmpty)
                    arch.tamano!.trim(),
                  if (fecha_txt.isNotEmpty) fecha_txt,
                ];
                final es_imagen = _esArchivoImagen(arch.nombre);
                final borrando_este = _eliminando_archivo_id == arch.id;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        es_imagen
                            ? Icons.image_outlined
                            : Icons.picture_as_pdf_rounded,
                        size: 18,
                        color: es_imagen
                            ? BumandColores.AZUL_DIACONIA
                            : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              arch.nombre,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (subtitulo_partes.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 11,
                                    color: Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      subtitulo_partes.join(' · '),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFF475569),
                                        fontWeight: FontWeight.w500,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        onPressed: () => VisorArchivoEstandarModal.mostrar(
                          context,
                          url: arch.url,
                          nombre_archivo: arch.nombre,
                          titulo: 'Evidencia · Tarea ${tarea.numero}',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: BumandColores.azulMarinoProfundo,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 14),
                        label: const Text(
                          'Ver',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (permitir_eliminar)
                        IconButton(
                          onPressed: borrando_este
                              ? null
                              : () => _eliminarArchivoSubido(tarea, arch),
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Eliminar documento',
                          icon: borrando_este
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                  color: Color(0xFFDC2626),
                                ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirControlesEntregaBecario(
    TareaEscuelaLideresModelo tarea,
    List<Map<String, dynamic>> evidencias_temp,
    bool esta_entregando, {
    String texto_boton_enviar = "Entregar",
    bool ya_tiene_entregas = false,
  }) {
    final progreso_txt = _progreso_subida_por_tarea[tarea.numero];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (evidencias_temp.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF93C5FD)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  evidencias_temp.length == 1
                      ? "1 archivo listo para subir:"
                      : "${evidencias_temp.length} archivos listos para subir:",
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.azulMarinoSecundario,
                  ),
                ),
                const SizedBox(height: 4),
                for (var idx = 0; idx < evidencias_temp.length; idx++)
                  Padding(
                    padding: EdgeInsets.only(top: idx == 0 ? 0 : 4),
                    child: Row(
                      children: [
                        Icon(
                          _esArchivoImagen(evidencias_temp[idx]['nombre'].toString())
                              ? Icons.image_outlined
                              : Icons.picture_as_pdf_rounded,
                          size: 15,
                          color: BumandColores.AZUL_DIACONIA,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            "${evidencias_temp[idx]['nombre']} (${evidencias_temp[idx]['tamano']})",
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            size: 15,
                            color: Color(0xFF94A3B8),
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: esta_entregando
                              ? null
                              : () {
                                  setState(() {
                                    final copia = List<Map<String, dynamic>>.from(
                                      _evidencias_seleccionadas[tarea.numero] ?? const [],
                                    );
                                    if (idx < copia.length) copia.removeAt(idx);
                                    if (copia.isEmpty) {
                                      _evidencias_seleccionadas.remove(tarea.numero);
                                    } else {
                                      _evidencias_seleccionadas[tarea.numero] = copia;
                                    }
                                  });
                                },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: esta_entregando
                  ? null
                  : () => _seleccionarEvidencia(tarea.numero),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: const BorderSide(
                  color: BumandColores.azulCieloSuave,
                  width: 1.2,
                ),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(
                Icons.upload_file_rounded,
                size: 15,
                color: BumandColores.azulCieloSuave,
              ),
              label: Text(
                evidencias_temp.isEmpty
                    ? (ya_tiene_entregas ? "Añadir archivos" : "Adjuntar archivos")
                    : "+ Añadir más",
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: BumandColores.azulMarinoSecundario,
                ),
              ),
            ),
            if (!ya_tiene_entregas || evidencias_temp.isNotEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                child: BotonesAccionEvaluacion(
                  expandir: true,
                  mostrar_revisar: false,
                  estado: EstadoAccionEvaluacion.pendiente,
                  texto_pendiente: esta_entregando
                      ? (progreso_txt ?? "Enviando...")
                      : (evidencias_temp.length > 1
                          ? "$texto_boton_enviar (${evidencias_temp.length})"
                          : texto_boton_enviar),
                  icono_pendiente: Icons.send_rounded,
                  al_ejecutar_pendiente: () => _entregarTarea(tarea.numero),
                  cargando: esta_entregando,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _construirSeccionLecturas(TareaEscuelaLideresModelo tarea) {
    final lecturas_validas = tarea.lecturas_pdf
        .where((pdf) => (pdf['url'] ?? '').trim().isNotEmpty)
        .toList();
    final enlaces_validos = tarea.enlaces_lectura
        .where((enlace) => (enlace['url'] ?? '').trim().isNotEmpty)
        .toList();

    if (lecturas_validas.isEmpty && enlaces_validos.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.menu_book_rounded,
                size: 15,
                color: BumandColores.azulMarinoSecundario,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  "Material de Lectura y Enlaces",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.azulMarinoSecundario,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final pdf in lecturas_validas)
                ElevatedButton.icon(
                  onPressed: () => _abrirModalRecursoLectura(
                    titulo: (pdf['nombre'] ?? '').trim().isNotEmpty
                        ? pdf['nombre']!.trim()
                        : 'Lectura PDF',
                    url_cruda: pdf['url'] ?? '',
                    es_pdf: true,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFFB91C1C),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                  label: Text(
                    "PDF: ${(pdf['nombre'] ?? '').trim().isNotEmpty ? pdf['nombre']!.trim() : 'Material'}",
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              for (final enlace in enlaces_validos)
                ElevatedButton.icon(
                  onPressed: () => _abrirModalRecursoLectura(
                    titulo: (enlace['titulo'] ?? '').trim().isNotEmpty
                        ? enlace['titulo']!.trim()
                        : 'Enlace de lectura',
                    url_cruda: enlace['url'] ?? '',
                    es_pdf: false,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: BumandColores.AZUL_DIACONIA,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    side: const BorderSide(color: Color(0xFF7DD3FC)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.link_rounded, size: 16),
                  label: Text(
                    "Enlace: ${(enlace['titulo'] ?? '').trim().isNotEmpty ? enlace['titulo']!.trim() : (enlace['url'] ?? 'Recurso')}",
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaTarea(TareaEscuelaLideresModelo tarea) {
    final estado_lower = tarea.estado.toLowerCase();
    final es_observado =
        estado_lower.contains("observ") || estado_lower.contains("rechaz");
    final es_revisado = !es_observado &&
        (estado_lower.contains("revisad") || estado_lower.contains("aprob"));
    final es_entregado =
        !es_observado && !es_revisado && estado_lower.contains("entregad");

    final evidencias_temp =
        _evidencias_seleccionadas[tarea.numero] ?? const <Map<String, dynamic>>[];
    final esta_entregando = _entregando_por_tarea[tarea.numero] == true;
    final vencimiento_txt = _formatearFechaHoraBolivia(tarea.fecha_limite);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: es_observado
              ? const Color(0xFFEF4444)
              : (es_revisado
                  ? const Color(0xFF86EFAC)
                  : (es_entregado
                      ? const Color(0xFF93C5FD)
                      : const Color(0xFFE2E8F0))),
          width: (es_revisado || es_observado) ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: es_observado
                      ? const Color(0xFFDC2626)
                      : (es_revisado
                          ? const Color(0xFF15803D)
                          : (es_entregado
                              ? const Color(0xFF2563EB)
                              : const Color(0xFF64748B))),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  tarea.numero.toString().padLeft(2, '0'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tarea.tema,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vencimiento_txt.isNotEmpty
                          ? "Ponderación: ${tarea.ponderacion}% · Vence: $vencimiento_txt"
                          : "Ponderación individual: ${tarea.ponderacion}%",
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (es_observado)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline, size: 12, color: Color(0xFFDC2626)),
                      SizedBox(width: 3),
                      Text(
                        "Observada",
                        style: TextStyle(
                          color: Color(0xFFDC2626),
                          fontWeight: FontWeight.bold,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                )
              else if (es_revisado)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check, size: 12, color: Color(0xFF15803D)),
                      SizedBox(width: 3),
                      Text(
                        "Aprobada",
                        style: TextStyle(
                          color: Color(0xFF15803D),
                          fontWeight: FontWeight.bold,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                )
              else if (es_entregado)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Text(
                    "Entregado",
                    style: TextStyle(
                      color: Color(0xFF1D4ED8),
                      fontWeight: FontWeight.bold,
                      fontSize: 10.5,
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Text(
                    "Pendiente",
                    style: TextStyle(
                      color: Color(0xFFB45309),
                      fontWeight: FontWeight.bold,
                      fontSize: 10.5,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tarea.descripcion,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.3),
          ),
          const SizedBox(height: 10),

          if (tarea.lecturas_pdf.isNotEmpty || tarea.enlaces_lectura.isNotEmpty)
            _construirSeccionLecturas(tarea),

          if (es_observado) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEF4444), width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.cancel_rounded, color: Color(0xFFDC2626), size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "Tarea Rechazada / Observada por el Mentor",
                          style: TextStyle(
                            color: Color(0xFFDC2626),
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (tarea.retroalimentacion != null &&
                      tarea.retroalimentacion!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      "Motivo: ${tarea.retroalimentacion}",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF991B1B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (tarea.archivos_evidencia.isNotEmpty ||
                tarea.archivo_evidencia_url?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 8),
              _construirListaEvidenciasSubidas(
                tarea,
                permitir_eliminar: widget.es_becario,
              ),
            ],
            const SizedBox(height: 10),
            if (widget.es_becario)
              _construirControlesEntregaBecario(
                tarea,
                evidencias_temp,
                esta_entregando,
                texto_boton_enviar: "Volver a entregar",
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: BotonesAccionEvaluacion(
                  estado: EstadoAccionEvaluacion.pendiente,
                  texto_revisar: "Revisar",
                  al_revisar: () => _abrirDialogoCalificar(tarea),
                  texto_pendiente: "Recalificar",
                  al_ejecutar_pendiente: () => _abrirDialogoCalificar(tarea),
                ),
              ),
          ] else if (es_revisado) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_rounded, color: Color(0xFF15803D), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tarea.puntaje_obtenido != null
                          ? "Tarea Aprobada · ${tarea.puntaje_obtenido!.toStringAsFixed(0)}/100 pts"
                          : "Tarea Aprobada",
                      style: const TextStyle(
                        color: Color(0xFF15803D),
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  if (tarea.fecha_entrega != null)
                    Text(
                      _formatearFechaHoraBolivia(tarea.fecha_entrega),
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF166534)),
                    ),
                ],
              ),
            ),
            if (tarea.retroalimentacion != null &&
                tarea.retroalimentacion!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.feedback_outlined, size: 15, color: Color(0xFF6366F1)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Comentario del Mentor: ${tarea.retroalimentacion}",
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (tarea.archivos_evidencia.isNotEmpty ||
                tarea.archivo_evidencia_url?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 8),
              _construirListaEvidenciasSubidas(
                tarea,
                permitir_eliminar: false,
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: BotonesAccionEvaluacion(
                estado: EstadoAccionEvaluacion.completado,
                mostrar_revisar: !widget.es_becario,
                texto_revisar: "Revisar",
                al_revisar: widget.es_becario
                    ? null
                    : () => _abrirDialogoCalificar(tarea),
                texto_completado: "Aprobada",
                al_hacer_clic_completado: widget.es_becario
                    ? null
                    : () => _abrirDialogoCalificar(tarea),
              ),
            ),
          ] else if (es_entregado) ...[
            _construirListaEvidenciasSubidas(
              tarea,
              permitir_eliminar: widget.es_becario,
            ),
            const SizedBox(height: 8),
            if (widget.es_becario) ...[
              _construirControlesEntregaBecario(
                tarea,
                evidencias_temp,
                esta_entregando,
                texto_boton_enviar: "Subir",
                ya_tiene_entregas: true,
              ),
              const SizedBox(height: 6),
              const Align(
                alignment: Alignment.centerRight,
                child: BotonesAccionEvaluacion(
                  estado: EstadoAccionEvaluacion.completado,
                  mostrar_revisar: false,
                  texto_completado: "Entregado",
                ),
              ),
            ] else ...[
              Align(
                alignment: Alignment.centerRight,
                child: BotonesAccionEvaluacion(
                  estado: EstadoAccionEvaluacion.pendiente,
                  mostrar_revisar: true,
                  texto_revisar: "Revisar",
                  al_revisar: () => _abrirDialogoCalificar(tarea),
                  texto_pendiente: "Calificar",
                  al_ejecutar_pendiente: () => _abrirDialogoCalificar(tarea),
                  texto_completado: "Entregado",
                ),
              ),
            ],
          ] else ...[
            if (widget.es_becario)
              _construirControlesEntregaBecario(
                tarea,
                evidencias_temp,
                esta_entregando,
              )
            else ...[
              Align(
                alignment: Alignment.centerRight,
                child: BotonesAccionEvaluacion(
                  estado: EstadoAccionEvaluacion.pendiente,
                  texto_revisar: "Revisar",
                  al_revisar: () => _abrirDialogoCalificar(tarea),
                  texto_pendiente: "Calificar",
                  al_ejecutar_pendiente: () => _abrirDialogoCalificar(tarea),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReceptorSocioeconomicoModal extends StatefulWidget {
  const _ReceptorSocioeconomicoModal();

  @override
  State<_ReceptorSocioeconomicoModal> createState() =>
      _ReceptorSocioeconomicoModalState();
}

class _ReceptorSocioeconomicoModalState
    extends State<_ReceptorSocioeconomicoModal> {
  final _repositorio = EvaluacionesRepositorio();

  List<PreguntaBienestarModelo> _preguntas = const [];
  bool _cargando_preguntas = true;
  String? _error_preguntas;
  final Map<int, String> _respuestas = {};
  bool _enviando = false;
  bool _enviado_exitosamente = false;

  @override
  void initState() {
    super.initState();
    _cargarPreguntasActualizadas();
  }

  Future<void> _cargarPreguntasActualizadas() async {
    setState(() {
      _cargando_preguntas = true;
      _error_preguntas = null;
    });
    try {
      final resultado = await _repositorio.obtenerCuestionarioBienestar();
      if (!mounted) return;
      setState(() {
        _cargando_preguntas = false;
        if (resultado.exito && resultado.datos != null && resultado.datos!.isNotEmpty) {
          _preguntas = resultado.datos!;
        } else {
          _error_preguntas = resultado.error ?? 'No se pudo cargar el cuestionario.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _cargando_preguntas = false;
          _error_preguntas = 'Error al cargar cuestionario: $e';
        });
      }
    }
  }

  Future<void> _enviarCuestionarioBienestar() async {
    if (_respuestas.length < _preguntas.length) {
      final faltantes = _preguntas.length - _respuestas.length;
      mostrarAvisoSobreModal(
        context,
        mensaje: "Aún te faltan $faltantes preguntas por responder.",
        es_advertencia: true,
      );
      return;
    }

    setState(() => _enviando = true);

    int periodo_id_socio = 0;
    try {
      final contenedor = ProviderScope.containerOf(context, listen: false);
      periodo_id_socio = contenedor
              .read(evaluacion_consolidada_proveedor)
              .asData
              ?.value
              .datos
              ?.periodo_id ??
          0;
    } catch (_) {}

    final becario_id = await _obtenerBecarioIdAutenticado(context);

    final respuestas_dto = <String, dynamic>{
      for (final entry in _respuestas.entries)
        "pregunta_${entry.key}": entry.value,
    };

    final resultado = await _repositorio.enviarEvaluacionSocioeconomica(
      becario_id: becario_id,
      periodo_id: periodo_id_socio,
      respuestas: respuestas_dto,
    );

    if (!mounted) return;
    setState(() => _enviando = false);

    if (resultado.exito) {
      setState(() => _enviado_exitosamente = true);
      Navigator.of(context).pop();
      mostrarAvisoSobreModal(
        context,
        mensaje: "✓ Cuestionario de Bienestar Universitario enviado exitosamente.",
        duracion: const Duration(seconds: 3),
      );
    } else {
      mostrarAvisoSobreModal(
        context,
        mensaje: resultado.error ?? "Error al enviar cuestionario.",
        es_error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final respondidas_conteo = _respuestas.length;
    final total_preguntas = _preguntas.length;
    final porcentaje_progreso = total_preguntas > 0 ? (respondidas_conteo / total_preguntas) : 0.0;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  "Módulo 05 · Bienestar Universitario",
                  style: TextStyle(
                    color: BumandColores.AZUL_DIACONIA,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              "Cuestionario de Bienestar Universitario",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: BumandColores.NEGRO,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              "Cuestionario oficial de bienestar personal, social y universitario.",
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(height: 12),

          // Barra de progreso interactiva (REGLA: NO mostrar notas ni porcentajes al becario)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Respondidas: $respondidas_conteo de $total_preguntas",
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: BumandColores.AZUL_DIACONIA,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: porcentaje_progreso,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation<Color>(BumandColores.AZUL_DIACONIA),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Listado de las preguntas del servidor
          Expanded(
            child: _cargando_preguntas
                ? const Center(child: CircularProgressIndicator())
                : _preguntas.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off_rounded, size: 40, color: Color(0xFF94A3B8)),
                            const SizedBox(height: 10),
                            Text(
                              _error_preguntas ?? 'No hay preguntas configuradas.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Color(0xFF475569), fontSize: 13),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _cargarPreguntasActualizadas,
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
              itemCount: _preguntas.length,
              itemBuilder: (context, index) {
                final preg = _preguntas[index];
                final respuesta_seleccionada = _respuestas[preg.numero_orden];

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: respuesta_seleccionada != null
                          ? BumandColores.AZUL_DIACONIA.withValues(alpha: 0.5)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: respuesta_seleccionada != null
                                  ? BumandColores.azulMarinoProfundo
                                  : BumandColores.AZUL_DIACONIA,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "${preg.numero_orden}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        preg.titulo,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: BumandColores.NEGRO,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        preg.categoria,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Color(0xFF64748B),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  preg.enunciado,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Column(
                        children: preg.opciones.map((op) {
                          final es_seleccionada = respuesta_seleccionada == op.inciso;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _respuestas[preg.numero_orden] = op.inciso;
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: es_seleccionada
                                      ? BumandColores.AZUL_DIACONIA.withValues(alpha: 0.08)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: es_seleccionada
                                        ? BumandColores.AZUL_DIACONIA
                                        : const Color(0xFFE2E8F0),
                                    width: es_seleccionada ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 22,
                                      height: 22,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: es_seleccionada
                                            ? BumandColores.AZUL_DIACONIA
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: es_seleccionada
                                              ? BumandColores.AZUL_DIACONIA
                                              : const Color(0xFFCBD5E1),
                                        ),
                                      ),
                                      child: Text(
                                        op.inciso,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: es_seleccionada ? Colors.white : const Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        op.texto,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: es_seleccionada ? FontWeight.w600 : FontWeight.normal,
                                          color: es_seleccionada
                                              ? BumandColores.AZUL_DIACONIA
                                              : const Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          // Botón Enviar Ficha Socioeconómica
          BotonesAccionEvaluacion(
            expandir: true,
            mostrar_revisar: false,
            estado: _enviado_exitosamente
                ? EstadoAccionEvaluacion.completado
                : EstadoAccionEvaluacion.pendiente,
            texto_pendiente: _enviando
                ? "Enviando..."
                : "Enviar Cuestionario ($respondidas_conteo/$total_preguntas)",
            icono_pendiente: Icons.send_rounded,
            al_ejecutar_pendiente: _enviarCuestionarioBienestar,
            texto_completado: "Enviado",
            al_hacer_clic_completado: _enviarCuestionarioBienestar,
            cargando: _enviando,
          ),
        ],
      ),
    );
  }
}


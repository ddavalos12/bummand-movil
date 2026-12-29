import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/tema/colores.dart';
import '../../../widgets-comunes/barra-superior-bumand.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../modelos/pregunta-bienestar-modelo.dart';
import '../proveedores/evaluaciones-proveedor.dart';
import '../repositorios/evaluaciones-repositorio.dart';
import '../widgets/botones-accion-evaluacion.dart';

class EvaluacionSocioeconomicaPantalla extends ConsumerStatefulWidget {
  const EvaluacionSocioeconomicaPantalla({super.key});

  @override
  ConsumerState<EvaluacionSocioeconomicaPantalla> createState() =>
      _EvaluacionSocioeconomicaPantallaState();
}

class _EvaluacionSocioeconomicaPantallaState
    extends ConsumerState<EvaluacionSocioeconomicaPantalla> {
  static const Color _AZUL_PROFUNDO = BumandColores.azulMarinoProfundo;
  static const Color _TURQUESA_INSTITUCIONAL = BumandColores.azulCieloSuave;
  static const Color _FONDO_PANTALLA = BumandColores.fondo;
  static const Color _BORDE_SUAVE = BumandColores.grisClaro;

  static const String _FILTRO_TODAS = "Todas";
  static const List<String> _CATEGORIAS_FILTRO = [
    _FILTRO_TODAS,
    "Hogar y Economía",
    "Salud y Servicios",
    "Convivencia",
    "Universidad y Futuro",
  ];

  final EvaluacionesRepositorio _repositorio = EvaluacionesRepositorio();
  final TextEditingController _observaciones_ctrl = TextEditingController();

  List<PreguntaBienestarModelo> _preguntas = const [];
  final Map<int, String> _respuestas = {};
  String _categoria_seleccionada = _FILTRO_TODAS;
  bool _cargando_preguntas = true;
  String? _error_preguntas;
  bool _enviando = false;
  bool _enviado_exitosamente = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.invalidate(evaluacion_consolidada_proveedor);
      }
    });
    _sincronizarCatalogoPreguntas();
  }

  @override
  void dispose() {
    _observaciones_ctrl.dispose();
    super.dispose();
  }

  bool _tieneCambiosSinGuardar() {
    return _respuestas.isNotEmpty && !_enviado_exitosamente;
  }

  Future<void> _sincronizarCatalogoPreguntas() async {
    setState(() {
      _cargando_preguntas = true;
      _error_preguntas = null;
    });
    try {
      final resultado = await _repositorio.obtenerCuestionarioBienestar();
      if (!mounted) return;
      if (resultado.exito &&
          resultado.datos != null &&
          resultado.datos!.isNotEmpty) {
        setState(() {
          _preguntas = resultado.datos!;
          _cargando_preguntas = false;
        });
      } else {
        setState(() {
          _cargando_preguntas = false;
          _error_preguntas =
              resultado.error ?? 'No se pudo cargar el cuestionario desde el servidor.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando_preguntas = false;
        _error_preguntas = 'Error al cargar cuestionario: $e';
      });
    }
  }

  bool _perteneceACategoriaFiltro(
    PreguntaBienestarModelo pregunta,
    String filtro,
  ) {
    if (filtro == _FILTRO_TODAS) return true;

    final cat = pregunta.categoria.toLowerCase();
    final orden = pregunta.numero_orden;

    switch (filtro) {
      case "Hogar y Economía":
        return cat.contains("econom") ||
            cat.contains("hogar") ||
            cat.contains("ingreso") ||
            cat.contains("legal") ||
            cat.contains("identidad") ||
            const [1, 2, 3, 4, 5, 16].contains(orden);
      case "Salud y Servicios":
        return cat.contains("salud") ||
            cat.contains("vivienda") ||
            cat.contains("servicio") ||
            cat.contains("transporte") ||
            const [6, 7, 8, 9, 10, 11, 12, 13, 14].contains(orden);
      case "Convivencia":
        return cat.contains("convivencia") ||
            cat.contains("seguridad") ||
            cat.contains("entorno") ||
            cat.contains("educación") ||
            cat.contains("desarrollo") ||
            const [15, 17, 18, 19, 20].contains(orden);
      case "Universidad y Futuro":
        return cat.contains("universitario") ||
            cat.contains("estudio") ||
            cat.contains("proyecto") ||
            cat.contains("futuro") ||
            orden >= 21;
      default:
        return true;
    }
  }

  List<PreguntaBienestarModelo> _obtenerPreguntasFiltradas() {
    return _preguntas
        .where((p) => _perteneceACategoriaFiltro(p, _categoria_seleccionada))
        .toList();
  }

  void _limpiarRespuestas() {
    setState(() {
      _respuestas.clear();
      _observaciones_ctrl.clear();
    });
  }

  Future<bool> _confirmarSalidaSinGuardar() async {
    if (!_tieneCambiosSinGuardar()) return true;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                "Respuestas sin enviar",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          "Tienes ${_respuestas.length} de ${_preguntas.length} preguntas respondidas sin enviar. ¿Deseas salir sin guardar tu Evaluación Socioeconómica?",
          style: const TextStyle(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text("Continuar respondiendo"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            child: const Text("Salir sin guardar"),
          ),
        ],
      ),
    );

    return confirmar ?? false;
  }

  bool _esModuloSocioeconomicoEnviado() {
    final datos = ref.read(evaluacion_consolidada_proveedor).asData?.value.datos;
    if (datos == null) return false;
    for (final mod in datos.desglose_modulos) {
      if (mod.modulo_id == 5 && mod.estado.trim().isNotEmpty) {
        final estado = mod.estado.trim().toLowerCase();
        return estado != 'pendiente' && estado != 'borrador';
      }
    }
    return false;
  }

  Future<void> _enviarEvaluacionSocioeconomica() async {
    if (_enviado_exitosamente || _esModuloSocioeconomicoEnviado()) return;
    if (_respuestas.length < _preguntas.length) {
      final faltantes = _preguntas.length - _respuestas.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Por favor responde todas las preguntas. Faltan $faltantes de ${_preguntas.length}.",
          ),
          backgroundColor: BumandColores.amarilloRadiante,
        ),
      );
      return;
    }

    setState(() => _enviando = true);

    final estado_auth = ref.read(autenticacion_proveedor);
    final prefs = await SharedPreferences.getInstance();
    final becario_id = estado_auth.usuario?.id ?? prefs.getInt('usuario_id');
    if (becario_id == null || becario_id <= 0) {
      if (mounted) {
        setState(() => _enviando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Sesión de usuario inválida. Inicia sesión nuevamente."),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
      return;
    }

    final periodo_id_activo =
        ref.read(evaluacion_consolidada_proveedor).asData?.value.datos?.periodo_id ?? 0;

    final respuestas_dto = <String, dynamic>{
      for (final entry in _respuestas.entries)
        "pregunta_${entry.key}": entry.value,
    };

    final resultado = await _repositorio.enviarEvaluacionSocioeconomica(
      becario_id: becario_id,
      periodo_id: periodo_id_activo > 0 ? periodo_id_activo : 0,
      respuestas: respuestas_dto,
      observaciones: _observaciones_ctrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _enviando = false);

    if (resultado.exito) {
      setState(() => _enviado_exitosamente = true);
      ref.invalidate(evaluacion_consolidada_proveedor);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "✓ Evaluación Socioeconómica (${_respuestas.length}/${_preguntas.length}) enviada exitosamente a Bienestar Universitario.",
          ),
          backgroundColor: BumandColores.azulMarinoProfundo,
          duration: const Duration(seconds: 3),
        ),
      );

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resultado.error ?? "No se pudo enviar la evaluación socioeconómica.",
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final evaluacion_async = ref.watch(evaluacion_consolidada_proveedor);
    bool enviado_servidor = false;
    final datos_consolidados = evaluacion_async.asData?.value.datos;
    if (datos_consolidados != null) {
      for (final mod in datos_consolidados.desglose_modulos) {
        if (mod.modulo_id == 5 && mod.estado.trim().isNotEmpty) {
          final estado = mod.estado.trim().toLowerCase();
          enviado_servidor = estado != 'pendiente' && estado != 'borrador';
          break;
        }
      }
    }
    final ya_enviado = _enviado_exitosamente || enviado_servidor;

    final respondidas_conteo = _respuestas.length;
    final total_preguntas = _preguntas.length;
    final valor_progreso =
        total_preguntas > 0 ? (respondidas_conteo / total_preguntas) : 0.0;
    final preguntas_filtradas = _obtenerPreguntasFiltradas();

    return PopScope(
      canPop: ya_enviado || !_tieneCambiosSinGuardar(),
      onPopInvokedWithResult: (did_pop, _) async {
        if (did_pop) return;
        final salir = await _confirmarSalidaSinGuardar();
        if (salir && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _FONDO_PANTALLA,
        appBar: BarraSuperiorBumand(
          titulo: "Evaluación Socioeconómica",
          subtitulo: _preguntas.isEmpty
              ? "Cuestionario de Bienestar Universitario"
              : "Cuestionario de Bienestar · ${_preguntas.length} preguntas",
        ),
        body: _cargando_preguntas
            ? const Center(child: CircularProgressIndicator())
            : (_error_preguntas != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cloud_off_rounded, size: 48, color: Colors.redAccent),
                          const SizedBox(height: 12),
                          Text(_error_preguntas!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _sincronizarCatalogoPreguntas,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: [
                            if (ya_enviado) ...[
                              Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFF86EFAC),
                                  ),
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
                                        "Evaluación Socioeconómica ya enviada. No es posible reenviar.",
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
                            _construirPanelProgresoYFiltros(
                              respondidas_conteo: respondidas_conteo,
                              total_preguntas: total_preguntas,
                              valor_progreso: valor_progreso,
                            ),
                            const SizedBox(height: 12),
                            ...preguntas_filtradas.map(_construirTarjetaPregunta),
                            const SizedBox(height: 6),
                            _construirSeccionObservaciones(),
                          ],
                        ),
                      ),
                      _construirBarraInferiorEnvio(
                        respondidas_conteo: respondidas_conteo,
                        total_preguntas: total_preguntas,
                        ya_enviado: ya_enviado,
                      ),
                    ],
                  )),
      ),
    );
  }

  Widget _construirPanelProgresoYFiltros({
    required int respondidas_conteo,
    required int total_preguntas,
    required double valor_progreso,
  }) {
    final completado = respondidas_conteo == total_preguntas && total_preguntas > 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _BORDE_SUAVE),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      completado
                          ? Icons.check_circle_rounded
                          : Icons.pending_actions_rounded,
                      size: 18,
                      color: completado
                          ? BumandColores.azulMarinoProfundo
                          : _AZUL_PROFUNDO,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Respondidas: $respondidas_conteo de $total_preguntas preguntas",
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: _AZUL_PROFUNDO,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (respondidas_conteo > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: _limpiarRespuestas,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.restart_alt_rounded,
                                  size: 13,
                                  color: Color(0xFF475569),
                                ),
                                SizedBox(width: 3),
                                Text(
                                  "Reiniciar",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: valor_progreso,
              minHeight: 8,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                completado ? BumandColores.azulMarinoProfundo : _TURQUESA_INSTITUCIONAL,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _CATEGORIAS_FILTRO.map((categoria) {
                final seleccionada = _categoria_seleccionada == categoria;
                final etiqueta_chip = categoria == _FILTRO_TODAS
                    ? "Todas ($total_preguntas)"
                    : categoria;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(etiqueta_chip),
                    selected: seleccionada,
                    onSelected: (_) {
                      setState(() {
                        _categoria_seleccionada = categoria;
                      });
                    },
                    selectedColor: _AZUL_PROFUNDO,
                    backgroundColor: const Color(0xFFF8FAFC),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          seleccionada ? FontWeight.bold : FontWeight.w500,
                      color: seleccionada
                          ? Colors.white
                          : const Color(0xFF334155),
                    ),
                    side: BorderSide(
                      color: seleccionada ? _AZUL_PROFUNDO : _BORDE_SUAVE,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaPregunta(PreguntaBienestarModelo pregunta) {
    final respuesta_seleccionada = _respuestas[pregunta.numero_orden];
    final esta_respondida = respuesta_seleccionada != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: esta_respondida
              ? _TURQUESA_INSTITUCIONAL.withValues(alpha: 0.65)
              : _BORDE_SUAVE,
          width: esta_respondida ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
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
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: esta_respondida
                      ? BumandColores.azulMarinoProfundo
                      : _AZUL_PROFUNDO,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "${pregunta.numero_orden}",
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pregunta.titulo,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: BumandColores.NEGRO,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            pregunta.categoria,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pregunta.enunciado,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF334155),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Column(
            children: pregunta.opciones.map((opcion) {
              final es_seleccionada = respuesta_seleccionada == opcion.inciso;
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() {
                      _respuestas[pregunta.numero_orden] = opcion.inciso;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: es_seleccionada
                          ? _AZUL_PROFUNDO.withValues(alpha: 0.08)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: es_seleccionada
                            ? _AZUL_PROFUNDO
                            : const Color(0xFFE2E8F0),
                        width: es_seleccionada ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 26,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: es_seleccionada
                                ? _AZUL_PROFUNDO
                                : Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: es_seleccionada
                                  ? _AZUL_PROFUNDO
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Text(
                            "${opcion.inciso})",
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: es_seleccionada
                                  ? Colors.white
                                  : const Color(0xFF334155),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            opcion.texto,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: es_seleccionada
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: es_seleccionada
                                  ? _AZUL_PROFUNDO
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        if (es_seleccionada)
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: _AZUL_PROFUNDO,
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
  }

  Widget _construirSeccionObservaciones() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _BORDE_SUAVE),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.notes_rounded,
                size: 18,
                color: _AZUL_PROFUNDO,
              ),
              SizedBox(width: 6),
              Text(
                "Observaciones adicionales para Trabajo Social (opcional)",
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: _AZUL_PROFUNDO,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _observaciones_ctrl,
            maxLines: 3,
            decoration: InputDecoration(
              hintText:
                  "Si deseas ampliar información sobre tu situación familiar, médica o académica, escríbelo aquí...",
              hintStyle: const TextStyle(fontSize: 12),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _BORDE_SUAVE),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _BORDE_SUAVE),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirBarraInferiorEnvio({
    required int respondidas_conteo,
    required int total_preguntas,
    required bool ya_enviado,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: _BORDE_SUAVE)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: BotonesAccionEvaluacion(
          expandir: true,
          mostrar_revisar: false,
          estado: ya_enviado
              ? EstadoAccionEvaluacion.completado
              : EstadoAccionEvaluacion.pendiente,
          texto_pendiente: _enviando
              ? "Enviando cuestionario..."
              : "Enviar Evaluación ($respondidas_conteo/$total_preguntas)",
          icono_pendiente: Icons.send_rounded,
          al_ejecutar_pendiente:
              ya_enviado ? null : _enviarEvaluacionSocioeconomica,
          texto_completado: "Enviado",
          al_hacer_clic_completado: null,
          cargando: _enviando,
        ),
      ),
    );
  }
}

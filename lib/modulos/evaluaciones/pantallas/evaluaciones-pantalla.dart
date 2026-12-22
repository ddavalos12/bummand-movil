import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/tema/colores.dart';
import '../../../nucleo/utilidades/filtro-mentor.dart';
import '../../../widgets-comunes/barra-superior-bumand.dart';
import '../../../widgets-comunes/cargando-skeleton.dart';
import '../../../widgets-comunes/error-widget-personalizado.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../../notificaciones/proveedores/notificaciones-proveedor.dart';
import '../modelos/evaluacion-modelo.dart';
import '../proveedores/evaluaciones-proveedor.dart';
import '../widgets/botones-accion-evaluacion.dart';
import '../widgets/detalle_evaluacion_modal.dart';
import '../widgets/formulario_f03_dialogo.dart';
import 'evaluacion-socioeconomica-pantalla.dart';

class EvaluacionesPantalla extends ConsumerStatefulWidget {
  const EvaluacionesPantalla({super.key});

  @override
  ConsumerState<EvaluacionesPantalla> createState() =>
      _EvaluacionesPantallaState();
}

class _EvaluacionesPantallaState extends ConsumerState<EvaluacionesPantalla> {
  static const _FONDO = BumandColores.fondo;
  static const _BORDE = BumandColores.grisClaro;

  int _pestana_supervisor = 0; // 0: Becarios Asignados, 1: Mis Módulos

  @override
  void initState() {
    super.initState();
    Future.microtask(_refrescarNotificaciones);
  }

  void _refrescarNotificaciones() {
    if (!mounted) return;
    ref.invalidate(notificaciones_conteo_proveedor);
    ref.invalidate(notificaciones_notificador_proveedor);
  }

  Color _obtenerColorModulo(int numero) {
    switch (numero) {
      case 1:
        return const Color(0xFF2563EB);
      case 2:
        return const Color(0xFF0D9488);
      case 3:
        return const Color(0xFFEA580C);
      case 4:
        return const Color(0xFF6366F1);
      case 5:
        return const Color(0xFF059669);
      default:
        return BumandColores.AZUL_DIACONIA;
    }
  }

  void _abrirEvaluacionSocioeconomica(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const EvaluacionSocioeconomicaPantalla(),
      ),
    );
  }

  void _abrirModuloReceptor(BuildContext context, int numero) {
    final auth = ref.read(autenticacion_proveedor);
    final rol_usuario = auth.usuario?.rol;
    final es_supervisor_o_admin = esRolMentorOAdmin(rol_usuario);

    switch (numero) {
      case 1:
        FormularioF03Dialogo.mostrar(
          context,
          nombre_becario: auth.usuario?.nombre.isNotEmpty == true
              ? auth.usuario!.nombre
              : "Becario",
          becario_id: auth.usuario?.becario_id ?? auth.usuario?.id,
        );
        break;
      case 2:
        _refrescarNotificaciones();
        DetalleEvaluacionModal.mostrarReceptorAcademico(
          context,
        ).then((_) => _refrescarNotificaciones());
        break;
      case 3:
        _refrescarNotificaciones();
        DetalleEvaluacionModal.mostrarReceptorMentor(
          context,
        ).then((_) => _refrescarNotificaciones());
        break;
      case 4:
        _refrescarNotificaciones();
        DetalleEvaluacionModal.mostrarReceptorLideresClassroom(
          context,
          es_becario: !es_supervisor_o_admin,
        ).then((_) => _refrescarNotificaciones());
        break;
      case 5:
        _abrirEvaluacionSocioeconomica(context);
        break;
    }
  }

  void _iniciarEvaluacionSupervisor(
    BuildContext context,
    BecarioAsignadoModulo3Modelo becario,
  ) {
    final auth = ref.read(autenticacion_proveedor);
    if (!esRolMentorOAdmin(auth.usuario?.rol)) return;

    DetalleEvaluacionModal.mostrarFormularioMentor(
      context,
      becario_id: becario.becario_id,
      becario_nombre: becario.nombre,
      supervisor_nombre_inicial: auth.usuario?.nombre ?? "Mentor",
      modalidad_llenado: "perfil_supervisor",
      evaluacion_previa: becario.evaluacion_previa,
    ).then((_) {
      if (mounted) {
        ref.invalidate(becarios_asignados_modulo3_proveedor);
        ref.invalidate(evaluacion_consolidada_proveedor);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(autenticacion_proveedor);
    final rol_usuario = auth.usuario?.rol;
    final es_supervisor_o_admin = esRolMentorOAdmin(rol_usuario);

    final subtitulo_app_bar = es_supervisor_o_admin && _pestana_supervisor == 0
        ? "Supervisión Módulo 3 · Prácticas y Mentoría"
        : "5 módulos · 1 vez por semestre";

    return Scaffold(
      backgroundColor: _FONDO,
      appBar: BarraSuperiorBumand(
        titulo: "Evaluación de Desempeño",
        subtitulo: subtitulo_app_bar,
        acciones_adicionales: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: "Actualizar",
            onPressed: () {
              ref.invalidate(evaluacion_consolidada_proveedor);
              ref.invalidate(becarios_asignados_modulo3_proveedor);
              _refrescarNotificaciones();
            },
          ),
        ],
      ),
      body: es_supervisor_o_admin
          ? _construirContenidoSupervisor(context)
          : _construirContenidoEstudiante(context),
    );
  }

  Widget _construirContenidoSupervisor(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  selected: _pestana_supervisor == 0,
                  label: const Text(
                    "Mis Becarios Asignados (Módulo 3)",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  selectedColor: BumandColores.AZUL_DIACONIA,
                  backgroundColor: const Color(0xFFF1F5F9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  onSelected: (val) {
                    if (val) setState(() => _pestana_supervisor = 0);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  selected: _pestana_supervisor == 1,
                  label: const Text(
                    "Módulos Formativos",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  selectedColor: BumandColores.AZUL_DIACONIA,
                  backgroundColor: const Color(0xFFF1F5F9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  onSelected: (val) {
                    if (val) setState(() => _pestana_supervisor = 1);
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _pestana_supervisor == 0
              ? _construirVistaListaSupervisor(context)
              : _construirContenidoEstudiante(context),
        ),
      ],
    );
  }

  Widget _construirVistaListaSupervisor(BuildContext context) {
    final becarios_async = ref.watch(becarios_asignados_modulo3_proveedor);
    final auth = ref.watch(autenticacion_proveedor);
    final es_mentor = esRolMentor(auth.usuario?.rol) && !esRolAdmin(auth.usuario?.rol);
    final mentor_id = auth.usuario?.id;

    return RefreshIndicator(
      color: BumandColores.NARANJA_OSCURO,
      backgroundColor: BumandColores.AZUL_DIACONIA,
      onRefresh: () async => ref.invalidate(becarios_asignados_modulo3_proveedor),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _BORDE),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.supervised_user_circle_rounded,
                    color: BumandColores.AZUL_DIACONIA,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Mis Becarios Asignados (Módulo 3)",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: BumandColores.NEGRO,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        "Evaluación del Mentor / Prácticas preprofesionales en agencia",
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (es_mentor) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBAE6FD)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.filter_alt_outlined, size: 15, color: Color(0xFF0369A1)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "Mostrando solo tus becarios designados",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0369A1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          const Text(
            "Becarios asignados para evaluación y seguimiento:",
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: BumandColores.AZUL_DIACONIA,
            ),
          ),
          const SizedBox(height: 8),
          becarios_async.when(
            data: (resultado) {
              if (!resultado.exito || resultado.datos == null) {
                return ErrorWidgetPersonalizado(
                  mensaje: resultado.error ?? "Error al cargar becarios asignados",
                  alReintentar: () =>
                      ref.invalidate(becarios_asignados_modulo3_proveedor),
                );
              }
              var lista = resultado.datos!;
              if (es_mentor &&
                  mentor_id != null &&
                  lista.any((b) => b.supervisor_id != null)) {
                lista = lista
                    .where((b) => b.supervisor_id == mentor_id)
                    .toList();
              }
              if (lista.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text(
                      "No tienes becarios asignados en este periodo.",
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  ),
                );
              }
              return Column(
                children: lista
                    .map((becario) => _construirTarjetaBecarioSupervisor(context, becario))
                    .toList(),
              );
            },
            loading: () => CargandoSkeleton.lista(cantidad: 3, alto_item: 120),
            error: (err, _) => ErrorWidgetPersonalizado(
              mensaje: "Error al cargar becarios asignados",
              detalles: [err.toString()],
              alReintentar: () =>
                  ref.invalidate(becarios_asignados_modulo3_proveedor),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _construirTarjetaBecarioSupervisor(
    BuildContext context,
    BecarioAsignadoModulo3Modelo becario,
  ) {
    final estado_lower = becario.estado_evaluacion.toLowerCase();
    final es_aprobado = estado_lower.contains("aprob");
    final es_completada =
        es_aprobado ||
        estado_lower.contains("complet") ||
        estado_lower.contains("evaluad");
    final es_observado = estado_lower.contains("observ");

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: es_completada ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.12),
                child: Text(
                  becario.nombre.isNotEmpty ? becario.nombre[0].toUpperCase() : 'B',
                  style: const TextStyle(
                    color: BumandColores.AZUL_DIACONIA,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      becario.nombre,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: BumandColores.NEGRO,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "${becario.carrera} · ${becario.agencia}",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: es_completada
                      ? const Color(0xFFDCFCE7)
                      : es_observado
                      ? const Color(0xFFFFF1F2)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: es_completada
                        ? const Color(0xFF86EFAC)
                        : es_observado
                        ? const Color(0xFFFDA4AF)
                        : const Color(0xFFFDE68A),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      es_completada
                          ? Icons.check_circle
                          : es_observado
                          ? Icons.warning_amber_rounded
                          : Icons.hourglass_top,
                      size: 12,
                      color: es_completada
                          ? const Color(0xFF15803D)
                          : es_observado
                          ? const Color(0xFFE11D48)
                          : const Color(0xFFB45309),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      es_aprobado
                          ? (becario.puntaje_actual != null
                              ? "Aprobado (${becario.puntaje_actual!.toStringAsFixed(0)})"
                              : "Aprobado")
                          : es_completada
                          ? (becario.puntaje_actual != null
                              ? "Evaluado (${becario.puntaje_actual!.toStringAsFixed(0)})"
                              : "Evaluado")
                          : es_observado
                          ? "Observado"
                          : "Pendiente",
                      style: TextStyle(
                        color: es_completada
                            ? const Color(0xFF15803D)
                            : es_observado
                            ? const Color(0xFF9F1239)
                            : const Color(0xFFB45309),
                        fontWeight: FontWeight.bold,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  es_aprobado
                      ? "Evaluación convalidada en sistema"
                      : es_completada
                      ? "Evaluación disponible para edición"
                      : "Evaluación pendiente de completar",
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade500,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BotonesAccionEvaluacion(
                estado: es_completada
                    ? EstadoAccionEvaluacion.completado
                    : es_observado
                    ? EstadoAccionEvaluacion.observado
                    : EstadoAccionEvaluacion.pendiente,
                texto_revisar: "Revisar",
                al_revisar: () => _iniciarEvaluacionSupervisor(context, becario),
                texto_pendiente: "Evaluar",
                icono_pendiente: Icons.person_outline,
                al_ejecutar_pendiente: () =>
                    _iniciarEvaluacionSupervisor(context, becario),
                texto_completado: es_aprobado ? "Aprobado" : "Evaluado",
                al_hacer_clic_completado: () =>
                    _iniciarEvaluacionSupervisor(context, becario),
                al_hacer_clic_observado: () =>
                    _iniciarEvaluacionSupervisor(context, becario),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirContenidoEstudiante(BuildContext context) {
    final evaluacion_async = ref.watch(evaluacion_consolidada_proveedor);

    final modulos_receptores = [
      {
        "numero": 1,
        "titulo": "Liderazgo en la Iglesia",
        "subtitulo": "Formación y servicio comunitario · Formulario F-03",
        "estado": "Pendiente",
        "accion": "Ver formulario",
      },
      {
        "numero": 2,
        "titulo": "Autoevaluación Académica",
        "subtitulo": "Récord Académico + Historial Académico",
        "estado": "Pendiente",
        "accion": "Subir documentos",
      },
      {
        "numero": 3,
        "titulo": "Evaluación del Mentor",
        "subtitulo": "Pasantías en agencias · Acceso exclusivo por QR",
        "estado": "Pendiente",
        "accion": "Acceso QR",
      },
      {
        "numero": 4,
        "titulo": "Evaluación Escuela de Líderes",
        "subtitulo": "Asistencia y participación en talleres de viernes",
        "estado": "Pendiente",
        "accion": "Ver detalle",
      },
      {
        "numero": 5,
        "titulo": "Evaluación Socioeconómica",
        "subtitulo": "Cuestionario de Bienestar Universitario · 26 preguntas",
        "estado": "26 Preguntas",
        "accion": "Abrir cuestionario",
      },
    ];

    return RefreshIndicator(
      color: BumandColores.NARANJA_OSCURO,
      backgroundColor: BumandColores.AZUL_DIACONIA,
      onRefresh: () async {
        ref.invalidate(evaluacion_consolidada_proveedor);
        _refrescarNotificaciones();
      },
      child: evaluacion_async.when(
        data: (resultado) {
          if (!resultado.exito || resultado.datos == null) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                ErrorWidgetPersonalizado(
                  mensaje: resultado.error ?? "No se pudo cargar tu evaluación",
                  alReintentar: () =>
                      ref.invalidate(evaluacion_consolidada_proveedor),
                ),
              ],
            );
          }
          final periodo_nombre = resultado.datos!.periodo_nombre;
          final desglose = resultado.datos!.desglose_modulos;
          String estadoModuloReal(int numero, String respaldo) {
            for (final mod in desglose) {
              if (mod.modulo_id == numero && mod.estado.trim().isNotEmpty) {
                final e = mod.estado.trim().toLowerCase();
                if (e.contains("aprob") ||
                    e.contains("convalid") ||
                    e.contains("complet")) {
                  return "Aprobado";
                }
                if (e.contains("revis") || e.contains("pre_evaluado")) {
                  return "En revisión";
                }
                if (e.contains("enviad") ||
                    e.contains("recib") ||
                    e.contains("evaluad")) {
                  return "Enviado";
                }
                if (e.contains("observ")) return "Observado";
                return "Pendiente";
              }
            }
            return respaldo;
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _BORDE),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.calendar_month_outlined,
                            size: 18,
                            color: BumandColores.AZUL_DIACONIA,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              periodo_nombre,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: BumandColores.NEGRO,
                              ),
                            ),
                            const Text(
                              "Periodo activo de recepción",
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF86EFAC)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check, size: 14, color: Color(0xFF15803D)),
                          SizedBox(width: 4),
                          Text(
                            "Habilitado",
                            style: TextStyle(
                              color: Color(0xFF15803D),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  "Módulos Formativos Semestrales",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final item in modulos_receptores)
                _construirTarjetaModulo(
                  context: context,
                  numero: item["numero"] as int,
                  titulo: item["titulo"] as String,
                  subtitulo: item["subtitulo"] as String,
                  estado: estadoModuloReal(
                    item["numero"] as int,
                    item["estado"] as String,
                  ),
                  accion: item["accion"] as String,
                ),
              const SizedBox(height: 16),
            ],
          );
        },
        loading: () => CargandoSkeleton.lista(cantidad: 5, alto_item: 100),
        error: (error, _) => ErrorWidgetPersonalizado(
          mensaje: "Error al cargar evaluaciones",
          detalles: [error.toString()],
          alReintentar: () => ref.invalidate(evaluacion_consolidada_proveedor),
        ),
      ),
    );
  }

  Widget _construirTarjetaModulo({
    required BuildContext context,
    required int numero,
    required String titulo,
    required String subtitulo,
    required String estado,
    required String accion,
  }) {
    final color_icono = _obtenerColorModulo(numero);
    final estado_lower = estado.toLowerCase();
    final es_aprobado =
        estado_lower.contains("complet") ||
        estado_lower.contains("aprob") ||
        estado_lower.contains("convalid");
    final es_en_revision =
        estado_lower.contains("revis") ||
        estado_lower.contains("enviad") ||
        estado_lower.contains("recib");
    final es_completado = es_aprobado || es_en_revision;
    final es_observado = estado_lower.contains("observ");
    final bloquear_reapertura = es_completado && numero == 5;
    final texto_accion = es_completado
        ? (numero == 1
              ? "Enviado · Ver / PDF"
              : (numero == 2
                    ? (es_aprobado ? "Aprobado · Ver" : "Ver / Subir documentos")
                    : (bloquear_reapertura ? "Enviado ✓" : accion)))
        : accion;

    final Color color_borde_tarjeta = es_aprobado
        ? const Color(0xFF86EFAC)
        : es_en_revision
            ? const Color(0xFF93C5FD)
            : _BORDE;
    final Color color_badge_fondo = es_aprobado
        ? const Color(0xFFECFDF5)
        : es_en_revision
            ? const Color(0xFFEFF6FF)
            : es_observado
                ? const Color(0xFFFFF1F2)
                : const Color(0xFFFEF3C7);
    final Color color_badge_borde = es_aprobado
        ? const Color(0xFF86EFAC)
        : es_en_revision
            ? const Color(0xFFBFDBFE)
            : es_observado
                ? const Color(0xFFFDA4AF)
                : const Color(0xFFFDE68A);
    final Color color_badge_texto = es_aprobado
        ? const Color(0xFF047857)
        : es_en_revision
            ? const Color(0xFF1D4ED8)
            : es_observado
                ? const Color(0xFF9F1239)
                : const Color(0xFFB45309);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color_borde_tarjeta,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: bloquear_reapertura
              ? () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        "Este módulo ya fue enviado y no permite reenvíos.",
                      ),
                      backgroundColor: BumandColores.AZUL_DIACONIA,
                    ),
                  );
                }
              : () => _abrirModuloReceptor(context, numero),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: color_icono,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: color_icono.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        "$numero",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titulo,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                              color: BumandColores.NEGRO,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitulo,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color_badge_fondo,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: color_badge_borde,
                        ),
                      ),
                      child: Text(
                        estado,
                        style: TextStyle(
                          color: color_badge_texto,
                          fontWeight: FontWeight.bold,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Módulo receptor 0$numero",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          texto_accion,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: bloquear_reapertura
                                ? const Color(0xFF047857)
                                : color_icono,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          bloquear_reapertura
                              ? Icons.lock_outline
                              : Icons.chevron_right,
                          size: 16,
                          color: bloquear_reapertura
                              ? const Color(0xFF047857)
                              : color_icono,
                        ),
                      ],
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
}

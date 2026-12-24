import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/tema/colores.dart';
import '../../../nucleo/utilidades/filtro-mentor.dart';
import '../../../nucleo/utilidades/formato-horas.dart';
import '../../../nucleo/utilidades/periodo-bancario.dart';
import '../../../widgets-comunes/barra-superior-bumand.dart';
import '../../../widgets-comunes/cargando-skeleton.dart';
import '../../../widgets-comunes/error-widget-personalizado.dart';
import '../../../widgets-comunes/visor-archivo-estandar-modal.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../../justificaciones/pantallas/solicitar-justificacion-dialogo.dart';
import '../../justificaciones/servicios/justificaciones-servicio.dart';
import '../../pasajes/pantallas/detalle-historial-pasaje-pantalla.dart';
import '../../pasajes/proveedores/pasajes-proveedor.dart';
import '../../pasajes/utilidades/formato-pasajes.dart';
import '../proveedores/asistencia-proveedor.dart';
import '../widgets/auditoria-asistencia-vista.dart';
import '../widgets/detalle_asistencia_modal.dart';
import '../repositorios/asistencia-repositorio.dart';
import 'detalle-extracto-asistencia-pantalla.dart';

class OpcionMesHistorial {
  final String clave;
  final String etiqueta;

  const OpcionMesHistorial({
    required this.clave,
    required this.etiqueta,
  });
}

class HistorialAsistenciaPantalla extends ConsumerStatefulWidget {
  final int indice_inicial;
  const HistorialAsistenciaPantalla({super.key, this.indice_inicial = 0});

  /// Genera las opciones disponibles del filtro de meses usando el corte
  /// bancario oficial del día 25 (ciclo 25..24, hora Bolivia UTC-4), desde el
  /// periodo actual (e incluyendo el entrante en día 24 de cierre) hacia atrás
  /// hasta Marzo 2026 sin colisiones entre años.
  static List<OpcionMesHistorial> obtenerMesesDisponibles([
    DateTime? referencia,
  ]) {
    final periodos = PeriodoBancario.generarPeriodosDisponibles(
      referencia: referencia,
    );
    return [
      const OpcionMesHistorial(clave: 'todos', etiqueta: 'Todos los meses'),
      for (final p in periodos)
        OpcionMesHistorial(clave: p.codigo_iso, etiqueta: p.etiqueta),
    ];
  }

  @override
  ConsumerState<HistorialAsistenciaPantalla> createState() =>
      _HistorialAsistenciaPantallaState();
}

class _HistorialAsistenciaPantallaState
    extends ConsumerState<HistorialAsistenciaPantalla>
    with SingleTickerProviderStateMixin {
  static const _FONDO = BumandColores.fondo;
  static const _BORDE = BumandColores.grisClaro;

  late final TabController _controlador_tabs;
  final TextEditingController _controlador_busqueda_asistencia =
      TextEditingController();
  String _mes_seleccionado_asistencia = "todos";
  String _filtro_actividad_inline = "todos";
  bool _ver_auditoria_institucional = true;

  RolAuditoria get _rol_actual {
    final estado_auth = ref.read(autenticacion_proveedor);
    final datos_perfil = ref.read(perfil_proveedor).asData?.value.datos;
    return resolverRolAuditoria(
      (estado_auth.usuario?.rol ?? datos_perfil?['rol'] ?? 'becario').toString(),
    );
  }

  @override
  void initState() {
    super.initState();
    _controlador_tabs = TabController(length: 4, vsync: this, initialIndex: widget.indice_inicial.clamp(0, 3));
  }

  @override
  void dispose() {
    _controlador_busqueda_asistencia.dispose();
    _controlador_tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(autenticacion_proveedor);
    ref.watch(perfil_proveedor);
    final es_personal_institucional = _rol_actual != RolAuditoria.becario;
    return Scaffold(
      backgroundColor: _FONDO,
      appBar: BarraSuperiorBumand(
        titulo: es_personal_institucional ? "Auditoría de asistencias" : "Mi historial",
        subtitulo: "Marcaciones, evaluaciones, pasajes y multas",
        acciones_adicionales: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: "Actualizar",
            onPressed: () {
              ref.invalidate(historial_asistencia_proveedor);
              ref.invalidate(mis_multas_proveedor);
              ref.invalidate(extractos_mensuales_proveedor);
              ref.invalidate(auditoria_asistencia_proveedor);
              ref.invalidate(solicitudes_pasajes_proveedor);
              ref.invalidate(mis_justificaciones_proveedor);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            child: TabBar(
              controller: _controlador_tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: BumandColores.AZUL_DIACONIA,
              unselectedLabelColor: const Color(0xFF64748B),
              indicatorColor: BumandColores.AZUL_DIACONIA,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
              tabs: [
                Tab(
                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                  text: es_personal_institucional ? "Auditoría" : "Asistencias",
                ),
                const Tab(
                  icon: Icon(Icons.assignment_late_outlined, size: 20),
                  text: "Permisos",
                ),
                const Tab(
                  icon: Icon(Icons.directions_bus_rounded, size: 20),
                  text: "Pasajes",
                ),
                const Tab(
                  icon: Icon(Icons.receipt_long_rounded, size: 20),
                  text: "Multas e Incidencias",
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _BORDE),
          Expanded(
            child: TabBarView(
              controller: _controlador_tabs,
              children: [
                _construirPestanaAsistencias(),
                _construirPestanaPermisos(),
                _construirPestanaPasajes(),
                _construirPestanaMultas(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static List<OpcionMesHistorial> _obtenerMesesDisponibles([
    DateTime? referencia,
  ]) =>
      HistorialAsistenciaPantalla.obtenerMesesDisponibles(referencia);

  /// Pestaña de asistencias: el becario ve sus extractos; Administrador y
  /// Supervisor ven además la auditoría institucional (paridad con Web).
  Widget _construirPestanaAsistencias() {
    final rol = _rol_actual;
    if (rol == RolAuditoria.becario) return _construirPestanaExtractos();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: true,
                icon: Icon(Icons.fact_check_outlined, size: 16),
                label: Text("Auditoría institucional", style: TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: false,
                icon: Icon(Icons.calendar_month_outlined, size: 16),
                label: Text("Extractos mensuales", style: TextStyle(fontSize: 12)),
              ),
            ],
            selected: {_ver_auditoria_institucional},
            onSelectionChanged: (s) =>
                setState(() => _ver_auditoria_institucional = s.first),
          ),
        ),
        Expanded(
          child: _ver_auditoria_institucional
              ? AuditoriaAsistenciaVista(rol: rol)
              : _construirPestanaExtractos(),
        ),
      ],
    );
  }

  Widget _construirPestanaExtractos() {
    final extractos_async = ref.watch(extractos_mensuales_proveedor);

    return RefreshIndicator(
      color: BumandColores.NARANJA_OSCURO,
      backgroundColor: BumandColores.AZUL_DIACONIA,
      onRefresh: () async {
        ref.invalidate(historial_asistencia_proveedor);
        ref.invalidate(extractos_mensuales_proveedor);
      },
      child: Column(
        children: [
          // 1. Buscador tecleable superior
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _BORDE),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _controlador_busqueda_asistencia,
              decoration: InputDecoration(
                hintText: "Teclea un mes (ej. Enero 2027, Diciembre 2026)...",
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF94A3B8),
                  fontWeight: FontWeight.w400,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: BumandColores.AZUL_DIACONIA,
                  size: 20,
                ),
                suffixIcon: _controlador_busqueda_asistencia.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Color(0xFF94A3B8),
                        ),
                        onPressed: () {
                          _controlador_busqueda_asistencia.clear();
                          setState(() {});
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),

          // 2. Píldoras horizontales seleccionables de meses
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _obtenerMesesDisponibles().map((opcion) {
                  final seleccionado =
                      _mes_seleccionado_asistencia.toLowerCase() ==
                          opcion.clave.toLowerCase();
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(opcion.etiqueta),
                      selected: seleccionado,
                      onSelected: (_) {
                        setState(() {
                          _mes_seleccionado_asistencia = opcion.clave;
                          if (opcion.clave != "todos") {
                            _controlador_busqueda_asistencia.clear();
                          }
                        });
                      },
                      selectedColor: BumandColores.AZUL_DIACONIA,
                      backgroundColor: Colors.white,
                      labelStyle: TextStyle(
                        color:
                            seleccionado ? Colors.white : const Color(0xFF475569),
                        fontWeight:
                            seleccionado ? FontWeight.bold : FontWeight.w600,
                        fontSize: 12,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: seleccionado
                              ? BumandColores.AZUL_DIACONIA
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // 3. Contenido según filtro
          Expanded(
            child: extractos_async.when(
              data: (lista_extractos) {
                final todos = lista_extractos;

                final query = _controlador_busqueda_asistencia.text.trim().toLowerCase();

                List<ExtractoMensualAsistencia> filtrados;
                if (query.isNotEmpty) {
                  filtrados = todos.where((e) {
                    return e.mes_nombre.toLowerCase().contains(query) ||
                        e.mes_corto.toLowerCase().contains(query) ||
                        e.mes_id.toLowerCase().contains(query);
                  }).toList();
                } else if (_mes_seleccionado_asistencia != "todos") {
                  filtrados = todos.where((e) {
                    return PeriodoBancario.sonEquivalentes(
                          e.mes_id,
                          _mes_seleccionado_asistencia,
                        ) ||
                        PeriodoBancario.sonEquivalentes(
                          e.mes_nombre,
                          _mes_seleccionado_asistencia,
                        );
                  }).toList();
                } else {
                  filtrados = todos;
                }

                // Caso A: Sin resultados o sin registros en base de datos
                if (filtrados.isEmpty) {
                  final sin_filtro =
                      query.isEmpty && _mes_seleccionado_asistencia == "todos";
                  final etiqueta_buscada = query.isNotEmpty
                      ? query
                      : PeriodoBancario.normalizarATexto(
                          _mes_seleccionado_asistencia,
                        );
                  return ListView(
                    padding: const EdgeInsets.all(32),
                    children: [
                      const SizedBox(height: 20),
                      Icon(
                        sin_filtro
                            ? Icons.event_note_outlined
                            : Icons.search_off_rounded,
                        size: 48,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          sin_filtro
                              ? "Aún no tienes asistencias registradas"
                              : "No se encontraron registros para '$etiqueta_buscada'",
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          sin_filtro
                              ? "Tus marcaciones de ingreso y salida aparecerán aquí cuando se registren en la base de datos."
                              : "Verifica el nombre del mes o selecciona 'Todos los meses'.",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                      if (!sin_filtro) ...[
                        const SizedBox(height: 16),
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              _controlador_busqueda_asistencia.clear();
                              setState(() => _mes_seleccionado_asistencia = "todos");
                            },
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text("Ver todos los meses"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: BumandColores.AZUL_DIACONIA,
                              side: const BorderSide(
                                color: BumandColores.AZUL_DIACONIA,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                }

                // Caso B: Mes Único Seleccionado o Tecleado (ej. Mayo) -> Extracto bancario completo en pantalla
                if (filtrados.length == 1 &&
                    (_mes_seleccionado_asistencia != "todos" || query.isNotEmpty)) {
                  return _construirVistaMesUnicoConExtracto(filtrados.first);
                }

                // Caso C: Lista de Meses (Todos los meses o coincidencia múltiple)
                final total_horas_gestion = todos.fold<double>(
                  0.0,
                  (acc, e) => acc + e.horas_totales,
                );

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtrados.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              BumandColores.AZUL_DIACONIA,
                              BumandColores.azulMarinoSecundario,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: BumandColores.AZUL_DIACONIA
                                  .withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _kpiMetricaBlanco(
                              formatearHorasDecimalAHhmmss(total_horas_gestion),
                              "Horas Gestión",
                              Icons.timer_outlined,
                            ),
                            Container(
                              height: 36,
                              width: 1,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                            _kpiMetricaBlanco(
                              "36:00:00",
                              "Meta Mensual",
                              Icons.verified_outlined,
                            ),
                            Container(
                              height: 36,
                              width: 1,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                            _kpiMetricaBlanco(
                              "${todos.length} meses",
                              "Meses Registrados",
                              Icons.calendar_month_outlined,
                            ),
                          ],
                        ),
                      );
                    }

                    final item = filtrados[i - 1];
                    return _construirTarjetaMensualAsistencia(item);
                  },
                );
              },
              loading: () => CargandoSkeleton.lista(cantidad: 4, alto_item: 120),
              error: (err, _) => ErrorWidgetPersonalizado(
                mensaje: "Error al cargar extractos mensuales",
                detalles: [err.toString()],
                alReintentar: () => ref.invalidate(extractos_mensuales_proveedor),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Despliega directamente el extracto bancario completo del mes seleccionado
  Widget _construirVistaMesUnicoConExtracto(ExtractoMensualAsistencia extracto) {
    List<MovimientoExtractoAsistencia> movimientos = extracto.movimientos;
    if (_filtro_actividad_inline != "todos") {
      movimientos = movimientos.where((m) {
        if (_filtro_actividad_inline == "practicas") {
          return m.tipo == "practicas" || m.actividad.toLowerCase().contains("práctica");
        }
        if (_filtro_actividad_inline == "liderazgo") {
          return m.tipo == "liderazgo" ||
              m.tipo == "escuela_lideres" ||
              m.actividad.toLowerCase().contains("líder") ||
              m.actividad.toLowerCase().contains("lider");
        }
        if (_filtro_actividad_inline == "servicio") {
          return m.tipo == "servicio" || m.actividad.toLowerCase().contains("servicio");
        }
        return m.tipo == _filtro_actividad_inline;
      }).toList();
    }

    final horas = extracto.horas_totales;
    const meta = 36.0;
    final cumplio = horas >= meta;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // Tarjeta Resumen Principal del Mes
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                BumandColores.azulMarinoSecundario,
                BumandColores.AZUL_DIACONIA,
                BumandColores.TURQUESA_DIACONIA,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: BumandColores.azulMarinoSecundario.withValues(alpha: 0.3),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        extracto.mes_nombre,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      extracto.estado,
                      style: TextStyle(
                        color: cumplio
                            ? const Color(0xFF6EE7B7)
                            : BumandColores.AMARILLO_RADIANTE,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                "HORAS DE PRÁCTICAS PREPROFESIONALES",
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                extracto.horas_totales_hms,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 14),
              Divider(
                color: Colors.white.withValues(alpha: 0.25),
                height: 1,
                thickness: 1,
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "META MENSUAL PRÁCTICAS (36:00:00)",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        if (cumplio)
                          Text(
                            "${extracto.diferencia_hms} · ${extracto.porcentaje_cumplido}% Cumplido",
                            style: const TextStyle(
                              color: BumandColores.AMARILLO_RADIANTE,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        else
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              border: Border.all(
                                color: const Color(0xFFEF4444),
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Color(0xFFDC2626),
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    "¡Le faltan ${extracto.faltante_hms} para cumplir las 36:00:00!",
                                    style: const TextStyle(
                                      color: Color(0xFFDC2626),
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'Poppins',
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "${extracto.jornadas_totales} días",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "${extracto.tasa_puntualidad}% punt.",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Barra de encabezado del extracto diario ("encimita nomás")
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Extracto diario de entradas y salidas",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                Text(
                  "Mostrando ${movimientos.length} de ${extracto.jornadas_totales} jornadas",
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                DetalleExtractoAsistenciaPantalla.navegar(
                  context,
                  extracto: extracto,
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.25),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Pantalla completa",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: BumandColores.AZUL_DIACONIA,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 13,
                      color: BumandColores.AZUL_DIACONIA,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Filtros por actividad inline
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              {"id": "todos", "etiqueta": "Todos"},
              {"id": "practicas", "etiqueta": "Prácticas"},
              {"id": "liderazgo", "etiqueta": "Escuela de Líderes"},
              {"id": "servicio", "etiqueta": "Servicio"},
            ].map((op) {
              final sel = _filtro_actividad_inline == op["id"];
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(op["etiqueta"]!),
                  selected: sel,
                  onSelected: (_) {
                    setState(() => _filtro_actividad_inline = op["id"]!);
                  },
                  selectedColor: BumandColores.AZUL_DIACONIA,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: sel ? Colors.white : const Color(0xFF475569),
                    fontWeight: sel ? FontWeight.bold : FontWeight.w600,
                    fontSize: 11.5,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: sel
                          ? BumandColores.AZUL_DIACONIA
                          : const Color(0xFFCBD5E1),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        const SizedBox(height: 10),

        // Tabla de movimientos bancaria
        _construirTablaMovimientosInline(movimientos),
      ],
    );
  }

  /// Tabla / Lista bancaria de movimientos diarios del mes
  Widget _construirTablaMovimientosInline(
    List<MovimientoExtractoAsistencia> movimientos,
  ) {
    if (movimientos.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Icon(
              Icons.event_busy_outlined,
              size: 36,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 8),
            const Text(
              "Sin registros para este filtro",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF475569),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            // Cabecera bancaria
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 50,
                    child: Text(
                      "FECHA",
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "DETALLE Y HORARIO (ENTRADA → SALIDA)",
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  SizedBox(
                    width: 82,
                    child: Text(
                      "HORAS / ACUM.",
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Filas diarias
            for (int i = 0; i < movimientos.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF1F5F9),
                  indent: 12,
                  endIndent: 12,
                ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _abrirDetalleMovimiento(movimientos[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        // Columna 1: Badge de fecha
                        Container(
                          width: 50,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            children: [
                              Text(
                                movimientos[i].fecha_formateada,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              Text(
                                movimientos[i].dia_semana,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 8),

                        // Columna 2: Actividad, sede y píldora de horario
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                movimientos[i].actividad,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 1),
                              Text(
                                movimientos[i].lugar,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: Color(0xFF64748B),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.circle,
                                      size: 6,
                                      color: Color(0xFF10B981),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      movimientos[i].hora_entrada,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF334155),
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Text(
                                        "→",
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.circle,
                                      size: 6,
                                      color: BumandColores.AMARILLO_RADIANTE,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      movimientos[i].hora_salida,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF334155),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _construirBadgesYAccionesMovimiento(movimientos[i]),
                            ],
                          ),
                        ),

                        const SizedBox(width: 6),

                        // Columna 3: Horas y Acumulado
                        SizedBox(
                          width: 92,
                          child: Builder(
                            builder: (context) {
                              final es_lideres = movimientos[i].tipo.contains("lider") ||
                                  movimientos[i].actividad.toLowerCase().contains("lider") ||
                                  movimientos[i].actividad.toLowerCase().contains("líder");
                              if (es_lideres) {
                                final puntual = movimientos[i].es_puntual;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      "00:00:00",
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: puntual ? const Color(0xFF059669) : const Color(0xFFD97706),
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    const Text(
                                      "No suma a prácticas",
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    movimientos[i].horas_dia_hms == "En curso"
                                        ? "En curso"
                                        : "+${movimientos[i].horas_dia_hms}",
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: movimientos[i].horas_dia_hms == "En curso"
                                          ? const Color(0xFFD97706)
                                          : BumandColores.AZUL_DIACONIA,
                                    ),
                                  ),
                                  Text(
                                    "Acum: ${movimientos[i].horas_acumuladas_hms}",
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _movimientoEsEscuelaLideres(MovimientoExtractoAsistencia m) {
    final actividad = m.actividad.toLowerCase();
    return m.tipo.contains("lider") ||
        actividad.contains("lider") ||
        actividad.contains("líder");
  }

  bool _movimientoAprobadoAdministracion(MovimientoExtractoAsistencia m) =>
      m.estado_aprobacion == 'aprobado_administracion' ||
      m.estado == 'convalidado' ||
      m.estado_aprobacion == 'convalidado';

  void _abrirDetalleMovimiento(MovimientoExtractoAsistencia m) {
    final es_lideres = _movimientoEsEscuelaLideres(m);
    final aprobado = _movimientoAprobadoAdministracion(m);
    final tardanza = !m.es_puntual || m.minutos_retraso > 0;
    final requiere_justificar = !aprobado && (tardanza || !m.dentro_geocerca);
    final multa_vigente = aprobado ? 0.0 : m.monto_multa_bs;
    DetalleAsistenciaModal.mostrar(
      context,
      titulo: "Jornada ${m.fecha_formateada} · ${m.dia_semana}",
      subtitulo: "Fecha: ${m.fecha_formateada} · ${m.actividad}",
      tipo_registro: m.actividad,
      lugar: m.lugar,
      ingreso: m.hora_entrada,
      salida: m.hora_salida,
      horas_trabajadas: es_lideres
          ? "00:00:00 (No suma horas a prácticas)"
          : m.horas_dia_hms,
      distancia: "${m.distancia_gps.round()} m",
      dentro_geocerca: m.dentro_geocerca,
      latitud: m.lat_ingreso,
      longitud: m.lng_ingreso,
      becario_nombre: m.becario_nombre,
      carrera: m.carrera,
      minutos_retraso: m.minutos_retraso,
      monto_multa_bs: multa_vigente,
      confirmacion_presencial: es_lideres ? m.confirmacion_presencial : null,
      estado_aprobacion_texto:
          aprobado ? "Aprobado por Administración (Exento de multa)" : null,
      al_justificar: requiere_justificar ? () => _justificarMovimiento(m) : null,
    );
  }

  Future<void> _justificarMovimiento(MovimientoExtractoAsistencia m) async {
    final es_lideres = _movimientoEsEscuelaLideres(m);
    final fecha =
        "${m.fecha.year.toString().padLeft(4, '0')}-${m.fecha.month.toString().padLeft(2, '0')}-${m.fecha.day.toString().padLeft(2, '0')}";
    final tipo = es_lideres ? 'escuela_lideres' : 'asistencia_practicas';
    final enviada = await SolicitarJustificacionDialogo.mostrar(
      context,
      becario_id: m.becario_id,
      becario_nombre: m.becario_nombre,
      referencia_id: m.registro_id,
      fecha_inicial: fecha,
      tipo_inicial: tipo,
      tipo_incidencia: tipo,
      sede_nombre: m.lugar,
      motivo_sugerido: m.minutos_retraso > 0
          ? "Retraso de ${m.minutos_retraso} min registrado en marcación"
          : null,
    );
    if (enviada == true) {
      ref.invalidate(mis_justificaciones_proveedor);
    }
  }

  Widget _badgeMovimiento(
    String etiqueta,
    Color fondo,
    Color borde,
    Color color_texto,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borde),
      ),
      child: Text(
        etiqueta,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          color: color_texto,
        ),
      ),
    );
  }

  /// Badges (Tardanza, Multa, Verificado presencial, Aprobado) y acciones
  /// (Ver detalle, Justificar) de una fila del historial, idénticos a Web.
  Widget _construirBadgesYAccionesMovimiento(MovimientoExtractoAsistencia m) {
    final es_lideres = _movimientoEsEscuelaLideres(m);
    final aprobado = _movimientoAprobadoAdministracion(m);
    final tardanza = !m.es_puntual || m.minutos_retraso > 0;
    final multa_vigente = aprobado ? 0.0 : m.monto_multa_bs;
    final requiere_justificar = !aprobado && (tardanza || !m.dentro_geocerca);

    if (!es_lideres && !tardanza && !aprobado) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (tardanza)
                _badgeMovimiento(
                  "⚠ Tardanza",
                  const Color(0xFFFEF3C7),
                  const Color(0xFFFDE68A),
                  const Color(0xFF92400E),
                ),
              if (multa_vigente > 0)
                _badgeMovimiento(
                  "Multa Escuela de Líderes: Bs ${multa_vigente.toStringAsFixed(2)} (${m.minutos_retraso}m)",
                  const Color(0xFFFFF1F2),
                  const Color(0xFFFDA4AF),
                  const Color(0xFFBE123C),
                ),
              if (aprobado)
                _badgeMovimiento(
                  "✓ Aprobado por Administración (Exento de multa)",
                  const Color(0xFFD1FAE5),
                  const Color(0xFF6EE7B7),
                  const Color(0xFF065F46),
                ),
            ],
          ),
          if (es_lideres && m.confirmacion_presencial)
            const Padding(
              padding: EdgeInsets.only(top: 3),
              child: Text(
                "✓ Verificado presencial",
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF047857),
                ),
              ),
            ),
          const SizedBox(height: 2),
          Row(
            children: [
              InkWell(
                onTap: () => _abrirDetalleMovimiento(m),
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.visibility_outlined,
                      size: 18, color: Color(0xFF035683)),
                ),
              ),
              if (requiere_justificar) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => _justificarMovimiento(m),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: BumandColores.AMARILLO_RADIANTE.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: BumandColores.AMARILLO_RADIANTE),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.assignment_turned_in_rounded,
                            size: 13, color: Color(0xFF035683)),
                        SizedBox(width: 4),
                        Text(
                          "Justificar",
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF035683),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Tarjeta mensual de resumen cuando se listan todos los meses
  Widget _construirTarjetaMensualAsistencia(ExtractoMensualAsistencia item) {
    final previas = item.movimientos.reversed.take(2).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _BORDE),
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
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            DetalleExtractoAsistenciaPantalla.navegar(
              context,
              extracto: item,
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: BumandColores.AZUL_DIACONIA
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.calendar_today_rounded,
                            size: 16,
                            color: BumandColores.AZUL_DIACONIA,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          item.mes_nombre,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15.5,
                            color: BumandColores.NEGRO,
                          ),
                        ),
                      ],
                    ),
                    _chipEstadoMes(item.estado),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Total de Horas",
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.horas_totales_hms,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: BumandColores.AZUL_DIACONIA,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Días Asistidos",
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "${item.jornadas_totales} jornadas",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Puntualidad",
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "${item.tasa_puntualidad}%",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF047857),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (previas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 10),
                  Text(
                    "ÚLTIMAS JORNADAS DEL MES",
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade500,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final mov in previas)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "${mov.fecha_formateada} ${mov.dia_semana}",
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              mov.actividad,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            "${mov.hora_entrada} → ${mov.hora_salida}",
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Builder(
                            builder: (context) {
                              final es_lideres = mov.tipo.contains("lider") ||
                                  mov.actividad.toLowerCase().contains("lider") ||
                                  mov.actividad.toLowerCase().contains("líder");
                              if (es_lideres) {
                                return Text(
                                  mov.es_puntual ? "✓ Asistencia" : "⚠ Multa",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: mov.es_puntual ? const Color(0xFF059669) : const Color(0xFFD97706),
                                  ),
                                );
                              }
                              return Text(
                                mov.horas_dia_hms == "En curso"
                                    ? "En curso"
                                    : "+${mov.horas_dia_hms}",
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: BumandColores.AZUL_DIACONIA,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.receipt_long_rounded,
                          size: 16,
                          color: BumandColores.AZUL_DIACONIA,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "Ver extracto completo de entradas y salidas (${item.jornadas_totales} días)",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: BumandColores.AZUL_DIACONIA,
                          ),
                        ),
                      ],
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 12,
                      color: BumandColores.AZUL_DIACONIA,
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

  Widget _chipEstadoMes(String estado) {
    final cumplida = estado.toUpperCase().contains("CUMPLIDA");
    final color_fondo =
        cumplida ? const Color(0xFFECFDF5) : const Color(0xFFFEF3C7);
    final color_borde =
        cumplida ? const Color(0xFF10B981) : BumandColores.AMARILLO_RADIANTE;
    final color_texto =
        cumplida ? const Color(0xFF047857) : const Color(0xFF92400E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color_fondo,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color_borde),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            cumplida ? Icons.check_circle_rounded : Icons.pending_rounded,
            size: 12,
            color: color_texto,
          ),
          const SizedBox(width: 4),
          Text(
            estado,
            style: TextStyle(
              color: color_texto,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  String _filtro_permiso = 'todos';

  Widget _construirPestanaPermisos() {
    final solicitudes_async = ref.watch(mis_justificaciones_proveedor);

    return RefreshIndicator(
      color: BumandColores.NARANJA_OSCURO,
      backgroundColor: BumandColores.AZUL_DIACONIA,
      onRefresh: () async => ref.invalidate(mis_justificaciones_proveedor),
      child: solicitudes_async.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (err, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(
                "Error al cargar solicitudes de permisos: $err",
                style: TextStyle(color: Colors.red.shade800),
              ),
            ),
          ],
        ),
        data: (resultado) {
          final usuario = ref.read(autenticacion_proveedor).usuario;
          final es_mentor = _rol_actual == RolAuditoria.supervisor;
          var solicitudes = resultado.datos ?? [];
          if (es_mentor && usuario != null) {
            solicitudes = solicitudes.where((s) {
              final sup_id = FiltroMentor.extraerSupervisorId(s);
              return sup_id == null || sup_id == usuario.id;
            }).toList();
          }
          final filtradas = _filtrarSolicitudesPermisos(solicitudes);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
            children: [
              if (es_mentor) ...[
                _construirBadgeFiltroMentor(
                  "Mostrando permisos de tus becarios designados",
                ),
                const SizedBox(height: 10),
              ],
              // 1. Tarjeta informativa del flujo institucional de 2 niveles
              _construirTarjetaInformativaPermisos(),
              const SizedBox(height: 12),

              // 2. Filtros de estado rápido
              _construirFiltrosPermisos(),
              const SizedBox(height: 12),

              // 3. Listado o Estado Vacío
              if (filtradas.isEmpty)
                _construirEstadoVacioPermisos()
              else
                for (final s in filtradas) _construirTarjetaSolicitudPermiso(s),
            ],
          );
        },
      ),
    );
  }

  Widget _construirTarjetaInformativaPermisos() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.rule_folder_rounded,
              color: BumandColores.AZUL_DIACONIA,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Flujo de Aprobación en 2 Niveles",
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.NEGRO,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  "1° Paso: Revisión del Mentor asignado.\n"
                  "2° Paso: Aprobación definitiva por Administración.\n"
                  "Los permisos de viernes aprobados cuentan con exención total de multa.",
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirFiltrosPermisos() {
    final opciones = [
      ('todos', 'Todos'),
      ('pendiente', '1. Pendientes'),
      ('revisado_supervisor', '2. Revisados'),
      ('aprobado_administracion', 'Aprobados'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: opciones.map((op) {
          final seleccionado = _filtro_permiso == op.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(op.$2),
              selected: seleccionado,
              selectedColor: BumandColores.AZUL_DIACONIA,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: seleccionado ? Colors.white : const Color(0xFF334155),
                fontSize: 12,
                fontWeight: seleccionado ? FontWeight.bold : FontWeight.w500,
              ),
              side: BorderSide(
                color: seleccionado
                    ? BumandColores.AZUL_DIACONIA
                    : const Color(0xFFCBD5E1),
              ),
              onSelected: (val) {
                if (val) setState(() => _filtro_permiso = op.$1);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  List<Map<String, dynamic>> _filtrarSolicitudesPermisos(
      List<Map<String, dynamic>> lista) {
    if (_filtro_permiso == 'todos') return lista;
    return lista.where((s) => s['estado'] == _filtro_permiso).toList();
  }

  Widget _construirEstadoVacioPermisos() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(Icons.assignment_turned_in_outlined, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 14),
          const Text(
            "Sin solicitudes de permisos",
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: BumandColores.NEGRO),
          ),
          const SizedBox(height: 6),
          Text(
            "Tus solicitudes radicadas aparecerán aquí con seguimiento en tiempo real de aprobación.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaSolicitudPermiso(Map<String, dynamic> s) {
    final estado = s['estado']?.toString() ?? 'pendiente';
    final tipo = s['tipo_incidencia']?.toString() ?? 'otro';
    final fecha = s['fecha_incidencia']?.toString() ?? '';
    final motivo = s['motivo']?.toString() ?? 'Sin motivo especificado';
    final descripcion = s['descripcion']?.toString() ?? '';
    final archivo = s['nombre_archivo_prueba']?.toString();
    final archivo_url = (s['archivo_prueba_url'] ??
            s['archivo_probatorio_url'] ??
            s['comprobante_url'])
        ?.toString()
        .trim();
    final obs_sup = s['observacion_supervisor']?.toString();
    final obs_adm = s['observacion_admin']?.toString();
    final fecha_sup = s['fecha_revision_supervisor']?.toString();
    final fecha_adm = s['fecha_aprobacion_admin']?.toString();
    final becario_nombre = _rol_actual != RolAuditoria.becario
        ? FiltroMentor.extraerBecarioNombre(s)
        : null;

    final es_actividad_viernes = tipo == 'escuela_lideres' ||
        tipo == 'asistencia_evento' ||
        fecha.toLowerCase().contains('vie');
    final permiso_aprobado =
        estado == 'aprobado_administracion' || estado == 'aprobada';

    String tipo_legible = 'Actividad';
    Color color_tipo = BumandColores.AZUL_DIACONIA;
    if (tipo == 'escuela_lideres') {
      tipo_legible = 'Escuela de Líderes (Viernes)';
      color_tipo = const Color(0xFF7C3AED);
    } else if (tipo == 'asistencia_evento') {
      tipo_legible = 'Acción de Servicio (Viernes)';
      color_tipo = BumandColores.azulPetroleo;
    } else if (tipo == 'asistencia_practicas') {
      tipo_legible = 'Prácticas Institucionales';
      color_tipo = BumandColores.AZUL_DIACONIA;
    } else {
      tipo_legible = 'Otro';
      color_tipo = Colors.teal;
    }

    String estado_legible = '1. Pendiente de Revisión';
    Color color_estado = const Color(0xFFD97706);
    Color fondo_estado = const Color(0xFFFEF3C7);
    IconData icono_estado = Icons.hourglass_top_rounded;

    if (estado == 'revisado_supervisor') {
      estado_legible = '2. Revisado por Mentor';
      color_estado = const Color(0xFF0284C7);
      fondo_estado = const Color(0xFFE0F2FE);
      icono_estado = Icons.supervised_user_circle_rounded;
    } else if (permiso_aprobado) {
      estado_legible = '3. Aprobado por Administración';
      color_estado = const Color(0xFF059669);
      fondo_estado = const Color(0xFFD1FAE5);
      icono_estado = Icons.check_circle_rounded;
    } else if (estado.contains('rechazado')) {
      estado_legible = 'Rechazado';
      color_estado = const Color(0xFFDC2626);
      fondo_estado = const Color(0xFFFEE2E2);
      icono_estado = Icons.cancel_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _BORDE),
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
          if (becario_nombre != null && becario_nombre.isNotEmpty) ...[
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 15,
                  color: BumandColores.AZUL_DIACONIA,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    becario_nombre,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: BumandColores.AZUL_DIACONIA,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          // Cabecera: Tipo + Fecha
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color_tipo.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tipo_legible,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: color_tipo,
                  ),
                ),
              ),
              Text(
                fecha,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Motivo
          Text(
            motivo,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          if (descripcion.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              descripcion,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF475569),
                height: 1.3,
              ),
            ),
          ],
          const SizedBox(height: 10),

          // Archivo probatorio adjunto
          if ((archivo != null && archivo.isNotEmpty) ||
              (archivo_url != null && archivo_url.isNotEmpty)) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_rounded,
                    size: 16,
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (archivo != null && archivo.isNotEmpty)
                          ? archivo
                          : 'Comprobante adjunto',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (archivo_url != null && archivo_url.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => VisorArchivoEstandarModal.mostrar(
                        context,
                        url: archivo_url,
                        nombre_archivo: archivo,
                        titulo: 'Comprobante de Justificación',
                        subtitulo: motivo,
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: BumandColores.azulMarinoProfundo,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.visibility_outlined, size: 15),
                      label: const Text(
                        'Visualizar',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  else
                    const Text(
                      "Respaldo",
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: BumandColores.AZUL_DIACONIA,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Estado del flujo
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: fondo_estado,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icono_estado, size: 14, color: color_estado),
                const SizedBox(width: 6),
                Text(
                  estado_legible,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: color_estado,
                  ),
                ),
              ],
            ),
          ),

          // Observaciones de supervisor y admin
          if (obs_sup != null && obs_sup.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Revisión Mentor${fecha_sup != null ? ' ($fecha_sup)' : ''}:",
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    obs_sup,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155)),
                  ),
                ],
              ),
            ),
          ],

          if (obs_adm != null && obs_adm.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Aprobación Administración${fecha_adm != null ? ' ($fecha_adm)' : ''}:",
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    obs_adm,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF166534)),
                  ),
                ],
              ),
            ),
          ],

          // Badge de Exención de Multa de Viernes
          if (es_actividad_viernes && permiso_aprobado) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_rounded, size: 14, color: Color(0xFF047857)),
                  SizedBox(width: 6),
                  Text(
                    "Exención total de multa de viernes aplicada",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF047857),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirPestanaPasajes() {
    final solicitudes_async = ref.watch(solicitudes_pasajes_proveedor);

    return RefreshIndicator(
      color: BumandColores.NARANJA_OSCURO,
      backgroundColor: BumandColores.AZUL_DIACONIA,
      onRefresh: () async => ref.invalidate(solicitudes_pasajes_proveedor),
      child: solicitudes_async.when(
        data: (solicitudes_cruda) {
          final usuario = ref.read(autenticacion_proveedor).usuario;
          final es_mentor = _rol_actual == RolAuditoria.supervisor;
          final solicitudes = es_mentor && usuario != null
              ? solicitudes_cruda
                  .where(
                    (s) =>
                        s.supervisor_id == null ||
                        s.supervisor_id == usuario.id,
                  )
                  .toList()
              : solicitudes_cruda;
          if (solicitudes.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (es_mentor) ...[
                  _construirBadgeFiltroMentor(
                    "Mostrando pasajes de tus becarios designados",
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 60),
                Icon(
                  Icons.directions_bus_outlined,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 16),
                const Text(
                  "Sin solicitudes de pasajes",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.NEGRO,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  es_mentor
                      ? "Tus becarios designados aún no registran solicitudes de pasajes para este periodo."
                      : "Aún no registras solicitudes de pasajes para este periodo.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            );
          }
          final lista = solicitudes;

          final total_acumulado = lista.fold<double>(
            0.0,
            (acc, s) => acc + s.monto_total,
          );
          final total_devolucion = lista.fold<double>(
            0.0,
            (acc, s) => acc + s.monto_devolucion,
          );
          final total_multas = lista.fold<double>(
            0.0,
            (acc, s) => acc + s.multas_asistencia_bs,
          );
          final total_liquido = lista.fold<double>(
            0.0,
            (acc, s) => acc + s.monto_liquido_pagable,
          );

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: lista.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Column(
                  children: [
                    if (es_mentor) ...[
                      _construirBadgeFiltroMentor(
                        "Mostrando pasajes de tus becarios designados",
                      ),
                      const SizedBox(height: 12),
                    ],
                    Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        BumandColores.AZUL_DIACONIA,
                        BumandColores.azulMarinoSecundario,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Expanded(
                            child: _kpiMetricaBlanco(
                              "Bs. ${total_acumulado.toStringAsFixed(2)}",
                              "Total declarado",
                              Icons.payments_outlined,
                            ),
                          ),
                          Container(
                            height: 36,
                            width: 1,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                          Expanded(
                            child: _kpiMetricaBlanco(
                              "Bs. ${total_devolucion.toStringAsFixed(2)}",
                              "Reembolso 80%",
                              Icons.savings_outlined,
                            ),
                          ),
                          Container(
                            height: 36,
                            width: 1,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                          Expanded(
                            child: _kpiMetricaBlanco(
                              "Bs. ${total_liquido.toStringAsFixed(2)}",
                              "Líquido Pagable",
                              Icons.account_balance_wallet_outlined,
                            ),
                          ),
                        ],
                      ),
                      if (total_multas > 0) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFFCA5A5).withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            "(-) Descuento por Multas acumulado: Bs. ${total_multas.toStringAsFixed(2)}",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFFECACA),
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                    ),
                  ],
                );
              }

              final item = lista[i - 1];
              final estado_color = _colorEstadoPasaje(item.estado);
              final nombre_becario = item.becario_nombre;
              final observaciones = item.observaciones;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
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
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      DetalleHistorialPasajePantalla.navegar(
                        context,
                        solicitud: item,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: BumandColores.AZUL_DIACONIA
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.directions_bus,
                                        size: 16,
                                        color: BumandColores.AZUL_DIACONIA,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_rol_actual !=
                                                  RolAuditoria.becario &&
                                              nombre_becario != null &&
                                              nombre_becario.isNotEmpty)
                                            Text(
                                              nombre_becario,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                                color:
                                                    BumandColores.AZUL_DIACONIA,
                                              ),
                                            ),
                                          Text(
                                            FormatoPasajes.periodo(item.periodo),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: BumandColores.NEGRO,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: estado_color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: estado_color.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Text(
                                  _etiquetaEstadoPasaje(item.estado),
                                  style: TextStyle(
                                    color: estado_color,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      "Total Declarado",
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    Text(
                                      "Bs. ${item.monto_total.toStringAsFixed(2)}",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: BumandColores.NEGRO,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      "Reembolso 80%",
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF475569),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      "Bs. ${item.monto_devolucion.toStringAsFixed(2)}",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        "(-) Descuento por Multas:",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFFDC2626),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      "- Bs. ${item.multas_asistencia_bs.toStringAsFixed(2)}",
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: item.multas_asistencia_bs > 0
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        "Líquido Pagable (Neto):",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF047857),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      "Bs. ${item.monto_liquido_pagable.toStringAsFixed(2)}",
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF047857),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (observaciones != null &&
                              observaciones.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              observaciones,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.alt_route_rounded,
                                      size: 16,
                                      color: BumandColores.AZUL_DIACONIA,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        item.recorridos.isNotEmpty
                                            ? "Ver paradas declaradas (${item.recorridos.length})"
                                            : "Ver paradas declaradas",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: BumandColores.AZUL_DIACONIA,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 12,
                                color: BumandColores.AZUL_DIACONIA,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => CargandoSkeleton.lista(cantidad: 3, alto_item: 100),
        error: (e, _) => ErrorWidgetPersonalizado(
          mensaje: "Error al cargar historial de pasajes",
          detalles: [e.toString()],
          alReintentar: () => ref.invalidate(solicitudes_pasajes_proveedor),
        ),
      ),
    );
  }


  Color _colorEstadoPasaje(String estado) {
    switch (estado.toLowerCase()) {
      case "aprobado":
      case "aprobado_administracion":
      case "pagado":
        return const Color(0xFF10B981);
      case "revisado_supervisor":
      case "enviado":
      case "en revisión":
      case "en revision":
        return BumandColores.AZUL_DIACONIA;
      case "pendiente":
        return const Color(0xFFD97706);
      case "observado":
      case "rechazado":
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF64748B);
    }
  }

  String _etiquetaEstadoPasaje(String estado) {
    switch (estado.toLowerCase()) {
      case "pendiente":
        return "1. PENDIENTE";
      case "revisado_supervisor":
        return "2. REVISADO MENTOR";
      case "aprobado_administracion":
        return "✓ APROBADO ADMIN";
      case "aprobado":
        return "APROBADO";
      case "pagado":
        return "PAGADO";
      case "rechazado":
      case "observado":
        return "CON OBSERVACIONES";
      default:
        return estado.toUpperCase();
    }
  }

  Widget _construirPestanaMultas() {
    final multas_async = ref.watch(mis_multas_proveedor);

    return RefreshIndicator(
      color: BumandColores.NARANJA_OSCURO,
      backgroundColor: BumandColores.AZUL_DIACONIA,
      onRefresh: () async => ref.invalidate(mis_multas_proveedor),
      child: multas_async.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (err, _) => ErrorWidgetPersonalizado(
          mensaje: "Error al cargar registro de multas e incidencias",
          detalles: [err.toString()],
          alReintentar: () => ref.invalidate(mis_multas_proveedor),
        ),
        data: (resultado) {
          if (!resultado.exito) {
            return ErrorWidgetPersonalizado(
              mensaje:
                  resultado.error ?? "No se pudieron cargar las multas reales",
              alReintentar: () => ref.invalidate(mis_multas_proveedor),
            );
          }

          final usuario = ref.read(autenticacion_proveedor).usuario;
          final es_mentor = _rol_actual == RolAuditoria.supervisor;
          final mostrar_becario = _rol_actual != RolAuditoria.becario;
          var registros_multas = resultado.datos ?? const <Map<String, dynamic>>[];

          if (es_mentor && usuario != null) {
            registros_multas = registros_multas.where((m) {
              final sup_id = FiltroMentor.extraerSupervisorId(m);
              return sup_id == null || sup_id == usuario.id;
            }).toList();
          }

          final multas_reales = registros_multas
              .map(
                (m) => _MultaIncidenciaVista.desdeMapa(
                  m,
                  mostrar_becario: mostrar_becario,
                ),
              )
              .toList();

          final total_multas_bs = multas_reales
              .where((m) => !m.es_exonerada)
              .fold<double>(0.0, (acc, m) => acc + m.monto_efectivo_bs);
          final total_minutos = multas_reales
              .where((m) => !m.es_exonerada)
              .fold<int>(0, (acc, m) => acc + m.minutos_efectivos);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (es_mentor) ...[
                _construirBadgeFiltroMentor(
                  "Mostrando multas e incidencias de tus becarios designados",
                ),
                const SizedBox(height: 12),
              ],
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFB91C1C),
                      Color(0xFFDC2626),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _kpiMetricaBlanco(
                      "Bs. ${total_multas_bs.toStringAsFixed(2)}",
                      "Total Retención",
                      Icons.money_off_csred_outlined,
                    ),
                    Container(
                      height: 36,
                      width: 1,
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                    _kpiMetricaBlanco(
                      "$total_minutos min",
                      "Minutos Retraso",
                      Icons.timer_outlined,
                    ),
                    Container(
                      height: 36,
                      width: 1,
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                    _kpiMetricaBlanco(
                      "Por tramos",
                      "Escala Oficial",
                      Icons.receipt_long_outlined,
                    ),
                  ],
                ),
              ),
              if (multas_reales.isEmpty) ...[
                const SizedBox(height: 44),
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 64,
                  color: Colors.green.shade500,
                ),
                const SizedBox(height: 16),
                const Text(
                  "Sin multas ni incidencias",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.NEGRO,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "¡Felicidades! Mantienes un registro ejemplar sin sanciones registradas.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
              ] else ...[
                const SizedBox(height: 16),
                const Text(
                  "DESGLOSE DE INCIDENCIAS DE VIERNES",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                for (final multa in multas_reales)
                  _construirTarjetaIncidencia(multa),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _construirTarjetaIncidencia(_MultaIncidenciaVista multa) {
    final es_exonerada = multa.es_exonerada;
    final es_deducida = multa.estado_deducido;
    final color_estado = es_exonerada
        ? const Color(0xFF059669)
        : (es_deducida ? const Color(0xFF059669) : const Color(0xFFD97706));
    final icono_estado = es_exonerada
        ? Icons.verified_outlined
        : (es_deducida
            ? Icons.check_circle_outline
            : Icons.schedule_outlined);

    return Container(
      key: ValueKey('tarjeta_multa_${multa.clave_unica}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: es_exonerada ? const Color(0xFFCBD5E1) : _BORDE,
        ),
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
          if (multa.becario_nombre != null &&
              multa.becario_nombre!.isNotEmpty) ...[
            Text(
              multa.becario_nombre!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: BumandColores.AZUL_DIACONIA,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                multa.fecha,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: BumandColores.NEGRO,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: es_exonerada
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: es_exonerada
                        ? const Color(0xFF10B981)
                        : const Color(0xFFFCA5A5),
                  ),
                ),
                child: Text(
                  es_exonerada
                      ? "Bs. 0.00"
                      : "Bs. ${multa.monto_efectivo_bs.toStringAsFixed(2)}",
                  style: TextStyle(
                    color: es_exonerada
                        ? const Color(0xFF047857)
                        : const Color(0xFFB91C1C),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            multa.motivo,
            style: TextStyle(
              fontSize: 12.5,
              color: es_exonerada
                  ? const Color(0xFF64748B)
                  : const Color(0xFF334155),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  "Llegada: ${multa.hora_llegada} (Límite: ${multa.hora_limite})",
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                es_exonerada
                    ? "Exonerada"
                    : "${multa.minutos_efectivos} min de retraso",
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: es_exonerada
                      ? const Color(0xFF64748B)
                      : const Color(0xFFDC2626),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                icono_estado,
                size: 13,
                color: color_estado,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  multa.estado_etiqueta,
                  style: TextStyle(
                    fontSize: 11,
                    color: color_estado,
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


  Widget _construirBadgeFiltroMentor(String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFE0F2FE),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.filter_alt_outlined,
            size: 15,
            color: Color(0xFF0369A1),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0369A1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiMetricaBlanco(String valor, String etiqueta, IconData icono) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Icon(icono, color: Colors.white, size: 20),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              valor,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            etiqueta,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFD6F1F7),
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _MultaIncidenciaVista {
  final String clave_unica;
  final String? becario_nombre;
  final String fecha;
  final String hora_llegada;
  final String hora_limite;
  final int minutos_efectivos;
  final double monto_efectivo_bs;
  final String motivo;
  final String estado_etiqueta;
  final bool es_exonerada;
  final bool estado_deducido;

  const _MultaIncidenciaVista({
    required this.clave_unica,
    required this.becario_nombre,
    required this.fecha,
    required this.hora_llegada,
    required this.hora_limite,
    required this.minutos_efectivos,
    required this.monto_efectivo_bs,
    required this.motivo,
    required this.estado_etiqueta,
    required this.es_exonerada,
    required this.estado_deducido,
  });

  static double _parsearDouble(dynamic valor) {
    if (valor == null) return 0.0;
    if (valor is num) return valor.toDouble();
    return double.tryParse(valor.toString().trim().replaceAll(',', '.')) ?? 0.0;
  }

  static int _parsearInt(dynamic valor) {
    if (valor == null) return 0;
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    return int.tryParse(valor.toString().trim()) ?? 0;
  }

  static String? _textoNoVacio(dynamic valor) {
    if (valor == null) return null;
    final texto = valor.toString().trim();
    return texto.isEmpty ? null : texto;
  }

  static String _formatearFechaReal(
    Map<String, dynamic> multa,
    Map<String, dynamic>? asistencia,
  ) {
    final candidatos = [
      asistencia?['fecha'],
      multa['fecha'],
      multa['fecha_aplicacion'],
      multa['created_at'],
    ];
    for (final raw in candidatos) {
      final texto = _textoNoVacio(raw);
      if (texto == null) continue;
      if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(texto)) {
        return texto;
      }
      final fecha_parseada = DateTime.tryParse(texto);
      if (fecha_parseada != null) {
        final bolivia = fecha_parseada.isUtc
            ? fecha_parseada.subtract(const Duration(hours: 4))
            : fecha_parseada;
        final anio = bolivia.year.toString().padLeft(4, '0');
        final mes = bolivia.month.toString().padLeft(2, '0');
        final dia = bolivia.day.toString().padLeft(2, '0');
        return '$anio-$mes-$dia';
      }
      if (texto.length >= 10 &&
          RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(texto)) {
        return texto.substring(0, 10);
      }
      return texto;
    }
    return 'Fecha no disponible';
  }

  static String _formatearHoraReal(
    Map<String, dynamic> multa,
    Map<String, dynamic>? asistencia,
  ) {
    final candidatos = [
      multa['hora_ingreso'],
      asistencia?['hora_ingreso'],
      asistencia?['horaIngreso'],
      multa['hora_llegada'],
      multa['hora_entrada'],
    ];
    for (final raw in candidatos) {
      final texto = _textoNoVacio(raw);
      if (texto != null && texto != '--:--' && texto != '--:--:--') {
        return texto;
      }
    }

    final fecha_aplicacion = _textoNoVacio(multa['fecha_aplicacion']);
    if (fecha_aplicacion != null && fecha_aplicacion.contains('T')) {
      final fecha_parseada = DateTime.tryParse(fecha_aplicacion);
      if (fecha_parseada != null) {
        final bolivia = fecha_parseada.isUtc
            ? fecha_parseada.subtract(const Duration(hours: 4))
            : fecha_parseada;
        final hh = bolivia.hour.toString().padLeft(2, '0');
        final mm = bolivia.minute.toString().padLeft(2, '0');
        final ss = bolivia.second.toString().padLeft(2, '0');
        return '$hh:$mm:$ss';
      }
    }
    return 'No registrada';
  }

  static String _formatearHoraLimite(
    Map<String, dynamic> multa,
    Map<String, dynamic>? asistencia,
  ) {
    final candidatos = [
      multa['hora_prevista'],
      asistencia?['hora_prevista'],
      asistencia?['horaPrevista'],
      multa['hora_limite'],
    ];
    for (final raw in candidatos) {
      final texto = _textoNoVacio(raw);
      if (texto != null) {
        return texto;
      }
    }
    return '14:30';
  }

  factory _MultaIncidenciaVista.desdeMapa(
    Map<String, dynamic> multa, {
    required bool mostrar_becario,
  }) {
    final asistencia_mapa = multa['asistencia'] is Map
        ? Map<String, dynamic>.from(multa['asistencia'] as Map)
        : (multa['registro_asistencia'] is Map
            ? Map<String, dynamic>.from(multa['registro_asistencia'] as Map)
            : null);

    final monto_real = _parsearDouble(multa['monto_bs'] ?? multa['monto']);
    final minutos_reales = _parsearInt(
      multa['minutos_retraso'] ?? asistencia_mapa?['minutos_retraso'],
    );
    final estado_crudo = (_textoNoVacio(multa['estado']) ?? '').toLowerCase();
    final estado_aprobacion =
        (_textoNoVacio(asistencia_mapa?['estado_aprobacion']) ?? '')
            .toLowerCase();
    final motivo_crudo = _textoNoVacio(multa['motivo']) ?? '';
    final motivo_lower = motivo_crudo.toLowerCase();

    final es_exonerada = estado_crudo.contains('anulad') ||
        estado_crudo.contains('exonerad') ||
        estado_crudo.contains('justificad') ||
        estado_crudo.contains('condonad') ||
        estado_aprobacion == 'aprobado_administracion' ||
        motivo_lower.contains('anulada') ||
        motivo_lower.contains('exonerada') ||
        monto_real <= 0.0;

    final deducido_en_planilla = multa['deducido_en_planilla'] == true ||
        estado_crudo.contains('deducid') ||
        estado_crudo.contains('planilla');

    final String estado_etiqueta;
    if (es_exonerada) {
      estado_etiqueta = 'Exonerada / Justificada';
    } else if (deducido_en_planilla) {
      estado_etiqueta = 'Deducido en planilla de pasajes';
    } else if (estado_crudo.contains('pendiente') ||
        multa['deducido_en_planilla'] == false ||
        estado_crudo.isEmpty) {
      estado_etiqueta = 'Pendiente';
    } else {
      estado_etiqueta = _textoNoVacio(multa['estado']) ?? 'Pendiente';
    }

    final fecha = _formatearFechaReal(multa, asistencia_mapa);
    final hora_llegada = _formatearHoraReal(multa, asistencia_mapa);
    final hora_limite = _formatearHoraLimite(multa, asistencia_mapa);
    final motivo = motivo_crudo.isNotEmpty
        ? motivo_crudo
        : (es_exonerada
            ? 'Exonerada / Justificada por Administración'
            : 'Retraso en asistencia a Escuela de Líderes');
    final clave_unica =
        '${multa['id'] ?? multa['asistencia_id'] ?? '${fecha}_$hora_llegada'}';

    return _MultaIncidenciaVista(
      clave_unica: clave_unica,
      becario_nombre:
          mostrar_becario ? FiltroMentor.extraerBecarioNombre(multa) : null,
      fecha: fecha,
      hora_llegada: hora_llegada,
      hora_limite: hora_limite,
      minutos_efectivos: es_exonerada ? 0 : minutos_reales,
      monto_efectivo_bs: es_exonerada ? 0.0 : monto_real,
      motivo: motivo,
      estado_etiqueta: estado_etiqueta,
      es_exonerada: es_exonerada,
      estado_deducido: !es_exonerada && deducido_en_planilla,
    );
  }
}

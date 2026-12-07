import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/constantes/api-constantes.dart';
import '../../../nucleo/tema/colores.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../modelos/refrigerio-modelo.dart';
import '../proveedores/refrigerios-proveedor.dart';

class RendirRefrigerioModal extends ConsumerStatefulWidget {
  final RefrigerioModelo? refrigerio;

  const RendirRefrigerioModal({
    super.key,
    this.refrigerio,
  });

  static Future<void> mostrar(BuildContext context, [RefrigerioModelo? refrigerio]) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RendirRefrigerioModal(refrigerio: refrigerio),
    );
  }

  @override
  ConsumerState<RendirRefrigerioModal> createState() => _RendirRefrigerioModalState();
}

class _RendirRefrigerioModalState extends ConsumerState<RendirRefrigerioModal> {
  final _clave_form = GlobalKey<FormState>();

  static const double _COSTO_OFICIAL_RACION_BS = 5.0;

  late DateTime _fecha_entrega;
  late TextEditingController _evento_ctrl;
  late TextEditingController _cantidad_ctrl;
  late TextEditingController _costo_total_ctrl;
  late TextEditingController _responsable_ctrl;
  late TextEditingController _observaciones_ctrl;

  bool _cantidad_editada_manualmente = false;
  bool _costo_total_editado_manualmente = false;
  String? _encargado_1;
  String? _encargado_2;
  String _sede_seleccionada = '';
  String _bloque_seleccionado = 'Bloque B (Auditorio / Cocina Diaconía)';
  bool _guardando = false;

  List<String> _sedes = [];

  final List<String> _bloques = const [
    'Bloque A (Administración)',
    'Bloque B (Auditorio / Cocina Diaconía)',
    'Bloque Único',
  ];

  @override
  void initState() {
    super.initState();
    final item = widget.refrigerio;

    if (item != null && item.fecha.isNotEmpty) {
      _fecha_entrega = DateTime.tryParse(item.fecha) ?? DateTime.now();
    } else {
      _fecha_entrega = DateTime.now();
    }

    _evento_ctrl = TextEditingController(
      text: item?.evento_o_jornada.isNotEmpty == true
          ? item!.evento_o_jornada
          : 'Escuela de Líderes (Viernes Formativo)',
    );

    final becarios_init = ref.read(lista_becarios_refrigerios_proveedor);
    final cantidad_inicial = (item != null && item.cantidad_raciones > 0)
        ? item.cantidad_raciones
        : (becarios_init.isNotEmpty ? becarios_init.length : 23);
    final total_inicial = (item != null && item.costo_total_bs > 0)
        ? item.costo_total_bs
        : (cantidad_inicial * _COSTO_OFICIAL_RACION_BS);

    _cantidad_ctrl = TextEditingController(text: cantidad_inicial.toString());
    _costo_total_ctrl = TextEditingController(text: total_inicial.toStringAsFixed(2));

    _responsable_ctrl = TextEditingController(
      text: item?.responsable_entrega.isNotEmpty == true
          ? item!.responsable_entrega
          : 'Coordinación General BUMAND',
    );

    _observaciones_ctrl = TextEditingController(
      text: item?.observaciones ?? item?.menu_detalle ?? '',
    );

    _encargado_1 = item?.becario_encargado_1_nombre;
    _encargado_2 = item?.becario_encargado_2_nombre;

    if (item != null) {
      if (item.sede_nombre.isNotEmpty) {
        if (!_sedes.contains(item.sede_nombre)) {
          _sedes = [item.sede_nombre, ..._sedes];
        }
        _sede_seleccionada = item.sede_nombre;
      }
      if (_bloques.contains(item.bloque)) {
        _bloque_seleccionado = item.bloque;
      }
    }
    Future.microtask(() => _cargarSedesDesdeServidor());
  }

  Future<void> _cargarSedesDesdeServidor() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token =
          ref.read(autenticacion_proveedor).usuario?.token ??
          prefs.getString('token');
      final res = await http
          .get(
            Uri.parse('${ApiConstantes.RUTA_BASE}/api/lugares-practica'),
            headers: {
              'Content-Type': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final raw = jsonDecode(res.body);
        if (raw is List) {
          final nombres = raw
              .whereType<Map>()
              .map((m) => (m['nombre'] ?? '').toString().trim())
              .where((n) => n.isNotEmpty)
              .toSet()
              .toList();
          if (nombres.isNotEmpty && mounted) {
            setState(() {
              _sedes = nombres;
              if (!_sedes.contains(_sede_seleccionada)) {
                _sede_seleccionada = _sedes.first;
              }
            });
          }
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _evento_ctrl.dispose();
    _cantidad_ctrl.dispose();
    _costo_total_ctrl.dispose();
    _responsable_ctrl.dispose();
    _observaciones_ctrl.dispose();
    super.dispose();
  }

  ({int raciones, double unitario, double total, double presupuesto}) _obtenerCalculoActual() {
    final cant = (int.tryParse(_cantidad_ctrl.text.trim()) ?? 0).clamp(0, 10000);
    final total = double.tryParse(_costo_total_ctrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final unitario = cant > 0 ? double.parse((total / cant).toStringAsFixed(2)) : 0.0;
    final presupuesto = double.parse((cant * _COSTO_OFICIAL_RACION_BS).toStringAsFixed(2));
    return (raciones: cant, unitario: unitario, total: total, presupuesto: presupuesto);
  }

  void _alCambiarCantidad(String val) {
    _cantidad_editada_manualmente = true;
    if (!_costo_total_editado_manualmente) {
      final cant = int.tryParse(val.trim()) ?? 0;
      if (cant > 0) {
        _costo_total_ctrl.text = (cant * _COSTO_OFICIAL_RACION_BS).toStringAsFixed(2);
      }
    }
    setState(() {});
  }

  void _alCambiarCostoTotal(String _) {
    _costo_total_editado_manualmente = true;
    setState(() {});
  }

  Future<void> _seleccionarFecha() async {
    final nueva_fecha = await showDatePicker(
      context: context,
      initialDate: _fecha_entrega,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: BumandColores.azulMarinoProfundo,
              onPrimary: Colors.white,
              onSurface: BumandColores.azulMarinoSecundario,
            ),
          ),
          child: child!,
        );
      },
    );

    if (nueva_fecha != null) {
      setState(() {
        _fecha_entrega = nueva_fecha;
      });
    }
  }

  Future<void> _guardarRendicion() async {
    if (!_clave_form.currentState!.validate()) {
      return;
    }

    final usuario_actual = ref.read(autenticacion_proveedor).usuario;
    final es_admin_o_mentor = usuario_actual != null &&
        (usuario_actual.rol.toLowerCase().trim() == 'administrador' ||
            usuario_actual.rol.toLowerCase().trim() == 'supervisor');

    if ((widget.refrigerio == null || widget.refrigerio!.id <= 0) && !es_admin_o_mentor) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Solo los becarios de la dupla designada pueden registrar su turno asignado.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final calculo = _obtenerCalculoActual();
    final cant = calculo.raciones;
    final unitario = calculo.unitario;
    final total = double.parse(calculo.total.toStringAsFixed(2));
    final presupuesto_ref = calculo.presupuesto;
    if (cant < 1 || total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa una cantidad de raciones válida y un costo total mayor a Bs 0.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final fecha_str =
        '${_fecha_entrega.year.toString().padLeft(4, '0')}-${_fecha_entrega.month.toString().padLeft(2, '0')}-${_fecha_entrega.day.toString().padLeft(2, '0')}';

    final enc1 = (_encargado_1 ?? '').trim();
    final enc2 = (_encargado_2 ?? '').trim();
    if (enc1.isEmpty || enc2.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona los dos becarios encargados desde el directorio de base de datos.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final obs = _observaciones_ctrl.text.trim();

    final datos = <String, dynamic>{
      'fecha': fecha_str,
      'actividad_viernes': _evento_ctrl.text.trim(),
      'evento_vinculado': _evento_ctrl.text.trim(),
      'descripcion': _evento_ctrl.text.trim(),
      'sede': _sede_seleccionada,
      'sede_nombre': _sede_seleccionada,
      'bloque': _bloque_seleccionado,
      'cantidad_raciones': cant,
      'costo_unitario_bs': unitario,
      'costo_total_bs': total,
      'presupuesto_referencial_bs': presupuesto_ref,
      'porcentaje_devolucion': 100,
      'monto_devolucion_bs': total,
      'becario_encargado_1_nombre': enc1,
      'becario_encargado_2_nombre': enc2,
      'responsable_entrega': _responsable_ctrl.text.trim(),
      'observaciones': obs.isNotEmpty ? obs : 'Detalle de alimentos entregados a los becarios.',
      'menu_descripcion': obs.isNotEmpty ? obs : 'Suministro institucional de refrigerio.',
      'estado_reposicion': 'rendido_pendiente',
    };

    setState(() => _guardando = true);

    try {
      bool exito = false;
      if (widget.refrigerio != null && widget.refrigerio!.id > 0) {
        final titulo_menu = _evento_ctrl.text.trim();
        exito = await ref.read(refrigerios_proveedor.notifier).rendirRefrigerio(
              id: widget.refrigerio!.id,
              menu_detalle: titulo_menu.isNotEmpty ? titulo_menu : (obs.isNotEmpty ? obs : 'Refrigerio de Viernes'),
              modalidad_preparacion: widget.refrigerio!.modalidad_preparacion,
              ingredientes: widget.refrigerio!.ingredientes,
              costo_total_bs: total,
              cantidad_raciones: cant,
              sede_nombre: _sede_seleccionada,
              bloque: _bloque_seleccionado,
              responsable_entrega: _responsable_ctrl.text.trim(),
              observaciones: obs.isNotEmpty ? obs : null,
            );
      } else {
        exito = await ref.read(refrigerios_proveedor.notifier).registrarRacionesRefrigerio(datos);
      }
      if (!exito) {
        throw Exception('El servidor no pudo guardar la rendición');
      }

      if (!mounted) return;
      Navigator.of(context).pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '¡Rendición registrada exitosamente! Devolución íntegra al 100% por Bs ${total.toStringAsFixed(2)}.',
            style: GoogleFonts.montserrat(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF059669),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ocurrió un error al guardar la rendición. Intente nuevamente.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final becarios_disponibles = ref.watch(lista_becarios_refrigerios_proveedor);

    // Sincronizar cantidad inicial si aún no fue editada manualmente
    if (!_cantidad_editada_manualmente &&
        widget.refrigerio == null &&
        becarios_disponibles.isNotEmpty &&
        _cantidad_ctrl.text == '23') {
      _cantidad_ctrl.text = becarios_disponibles.length.toString();
      if (!_costo_total_editado_manualmente) {
        _costo_total_ctrl.text =
            (becarios_disponibles.length * _COSTO_OFICIAL_RACION_BS).toStringAsFixed(2);
      }
    }

    // Asegurar que los seleccionados existan en la lista
    if (_encargado_1 == null && becarios_disponibles.isNotEmpty) {
      _encargado_1 = becarios_disponibles.first;
    }
    if (_encargado_2 == null && becarios_disponibles.length > 1) {
      _encargado_2 = becarios_disponibles[1];
    } else if (_encargado_2 == null && becarios_disponibles.isNotEmpty) {
      _encargado_2 = becarios_disponibles.first;
    }

    final calculo_actual = _obtenerCalculoActual();
    final cant_actual = calculo_actual.raciones;
    final total_presupuesto_oficial = calculo_actual.presupuesto;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.94,
      ),
      decoration: const BoxDecoration(
        color: BumandColores.blanco,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Asa de arrastre
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: BumandColores.grisClaro,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Encabezado del Modal
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: BumandColores.grisClaro)),
                color: Color(0xFFF8FAFC),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: BumandColores.azulMarinoProfundo.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.restaurant_menu_rounded,
                      color: BumandColores.azulMarinoProfundo,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Registrar Raciones de Refrigerio',
                          style: GoogleFonts.montserrat(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: BumandColores.azulMarinoSecundario,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Descargo oficial de la dupla del viernes para devolución íntegra al 100%.',
                          style: GoogleFonts.montserrat(
                            fontSize: 10.5,
                            color: BumandColores.textoSecundario,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: BumandColores.grisMedio),
                  ),
                ],
              ),
            ),

            // Cuerpo del Formulario Escroleable
            Expanded(
              child: Form(
                key: _clave_form,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                  children: [
                    // Banner Amarillo Informativo Oficial
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.monetization_on_rounded,
                            color: Color(0xFFD97706),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Presupuesto Oficial: Bs ${_COSTO_OFICIAL_RACION_BS.toStringAsFixed(2)} por persona ($cant_actual raciones × Bs 5.00 = Bs ${total_presupuesto_oficial.toStringAsFixed(2)})',
                                  style: GoogleFonts.montserrat(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF92400E),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Ingresa las raciones y el costo total gastado; el costo unitario se calcula automáticamente para devolución al 100%.',
                                  style: GoogleFonts.montserrat(
                                    fontSize: 10.5,
                                    color: const Color(0xFFB45309),
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Fila 1: Fecha de Entrega y Evento Vinculado
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _construirEtiqueta('Fecha de Entrega (Viernes)'),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: widget.refrigerio != null ? null : _seleccionarFecha,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: BumandColores.fondo,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: BumandColores.grisClaro),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${_fecha_entrega.year}-${_fecha_entrega.month.toString().padLeft(2, '0')}-${_fecha_entrega.day.toString().padLeft(2, '0')}',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: BumandColores.negro,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.calendar_month_rounded,
                                        size: 18,
                                        color: BumandColores.azulMarinoProfundo,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _construirEtiqueta('Evento o Jornada Vinculada'),
                              const SizedBox(height: 4),
                              TextFormField(
                                controller: _evento_ctrl,
                                style: GoogleFonts.montserrat(fontSize: 12),
                                decoration: _construirDecoracionInput(
                                  hint: 'Escuela de Líderes (Viernes Formativo)',
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Fila 2: Dupla de Becarios Encargados del Viernes
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.group_rounded,
                                size: 16,
                                color: BumandColores.azulMarinoProfundo,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Dupla de Becarios Encargados del Viernes',
                                style: GoogleFonts.montserrat(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: BumandColores.azulMarinoSecundario,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (widget.refrigerio != null)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: BumandColores.blanco,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: BumandColores.grisClaro),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.lock_outline_rounded,
                                    size: 16,
                                    color: BumandColores.azulMarinoProfundo,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${_encargado_1 ?? widget.refrigerio?.becario_encargado_1_nombre ?? 'Encargado 1'} y ${_encargado_2 ?? widget.refrigerio?.becario_encargado_2_nombre ?? 'Encargado 2'}',
                                      style: GoogleFonts.montserrat(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: BumandColores.azulMarinoSecundario,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _construirEtiqueta('Becario Encargado 1'),
                                      const SizedBox(height: 4),
                                      DropdownButtonFormField<String>(
                                        initialValue: becarios_disponibles.contains(_encargado_1)
                                            ? _encargado_1
                                            : (becarios_disponibles.isNotEmpty
                                                ? becarios_disponibles.first
                                                : null),
                                        isExpanded: true,
                                        style: GoogleFonts.montserrat(
                                          fontSize: 11,
                                          color: BumandColores.negro,
                                        ),
                                        decoration: _construirDecoracionInput(hint: 'Encargado 1'),
                                        items: becarios_disponibles
                                            .map((b) => DropdownMenuItem(
                                                  value: b,
                                                  child: Text(b, overflow: TextOverflow.ellipsis),
                                                ))
                                            .toList(),
                                        onChanged: (val) => setState(() => _encargado_1 = val),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _construirEtiqueta('Becario Encargado 2'),
                                      const SizedBox(height: 4),
                                      DropdownButtonFormField<String>(
                                        initialValue: becarios_disponibles.contains(_encargado_2)
                                            ? _encargado_2
                                            : (becarios_disponibles.length > 1
                                                ? becarios_disponibles[1]
                                                : (becarios_disponibles.isNotEmpty
                                                    ? becarios_disponibles.first
                                                    : null)),
                                        isExpanded: true,
                                        style: GoogleFonts.montserrat(
                                          fontSize: 11,
                                          color: BumandColores.negro,
                                        ),
                                        decoration: _construirDecoracionInput(hint: 'Encargado 2'),
                                        items: becarios_disponibles
                                            .map((b) => DropdownMenuItem(
                                                  value: b,
                                                  child: Text(b, overflow: TextOverflow.ellipsis),
                                                ))
                                            .toList(),
                                        onChanged: (val) => setState(() => _encargado_2 = val),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Fila 3: Cantidad de Raciones, Costo Total real y Costo Unitario auto-calculado
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: BumandColores.grisClaro),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Cálculo de Raciones y Costo Unitario',
                                style: GoogleFonts.montserrat(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: BumandColores.azulMarinoSecundario,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: BumandColores.azulCieloSuave.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Unitario auto',
                                  style: GoogleFonts.montserrat(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF00808E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _construirEtiqueta('Raciones'),
                                    const SizedBox(height: 4),
                                    TextFormField(
                                      controller: _cantidad_ctrl,
                                      keyboardType: TextInputType.number,
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: BumandColores.azulMarinoSecundario,
                                      ),
                                      decoration: _construirDecoracionInput(hint: '23'),
                                      onChanged: _alCambiarCantidad,
                                      validator: (v) {
                                        final n = int.tryParse((v ?? '').trim());
                                        return (n == null || n < 1) ? 'Mín. 1' : null;
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _construirEtiqueta('Total (Bs)'),
                                    const SizedBox(height: 4),
                                    TextFormField(
                                      controller: _costo_total_ctrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(decimal: true),
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: BumandColores.azulMarinoProfundo,
                                      ),
                                      decoration: _construirDecoracionInput(hint: '115.00'),
                                      onChanged: _alCambiarCostoTotal,
                                      validator: (v) {
                                        final n = double.tryParse(
                                            (v ?? '').trim().replaceAll(',', '.'));
                                        return (n == null || n <= 0) ? 'Inválido' : null;
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _construirTarjetaCalculada(
                                  etiqueta: 'Unitario (Bs)',
                                  valor: 'Bs ${calculo_actual.unitario.toStringAsFixed(2)}',
                                  destacado: true,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Fila 4: Sede Institucional y Bloque
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _construirEtiqueta('Sede Institucional'),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<String>(
                                initialValue: _sede_seleccionada,
                                isExpanded: true,
                                style: GoogleFonts.montserrat(
                                  fontSize: 11,
                                  color: BumandColores.negro,
                                ),
                                decoration: _construirDecoracionInput(),
                                items: _sedes
                                    .map((s) => DropdownMenuItem(
                                          value: s,
                                          child: Text(s, overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _sede_seleccionada = val);
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _construirEtiqueta('Bloque'),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<String>(
                                initialValue: _bloque_seleccionado,
                                isExpanded: true,
                                style: GoogleFonts.montserrat(
                                  fontSize: 11,
                                  color: BumandColores.negro,
                                ),
                                decoration: _construirDecoracionInput(),
                                items: _bloques
                                    .map((b) => DropdownMenuItem(
                                          value: b,
                                          child: Text(b, overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _bloque_seleccionado = val);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Fila 5: Supervisor / Responsable de Entrega
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _construirEtiqueta('Mentor / Responsable de Entrega'),
                        const SizedBox(height: 4),
                        TextFormField(
                          controller: _responsable_ctrl,
                          style: GoogleFonts.montserrat(fontSize: 12),
                          decoration: _construirDecoracionInput(
                            hint: 'Coordinación General BUMAND',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Fila 6: Observaciones / Menú Detallado
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _construirEtiqueta('Observaciones / Menú Detallado'),
                        const SizedBox(height: 4),
                        TextFormField(
                          controller: _observaciones_ctrl,
                          maxLines: 3,
                          style: GoogleFonts.montserrat(fontSize: 12),
                          decoration: _construirDecoracionInput(
                            hint: 'Detalle de los alimentos entregados a los becarios...',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Pie de Acciones: Botón Cancelar y Guardar Rendición
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: BumandColores.grisClaro)),
                color: Color(0xFFF8FAFC),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        side: const BorderSide(color: BumandColores.grisClaro),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Cancelar',
                        style: GoogleFonts.montserrat(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: BumandColores.negro,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: BumandColores.azulMarinoProfundo,
                        foregroundColor: BumandColores.blanco,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        elevation: 1,
                      ),
                      onPressed: _guardando ? null : _guardarRendicion,
                      icon: _guardando
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline_rounded, size: 18),
                      label: Text(
                        _guardando ? 'Guardando...' : 'Guardar Rendición',
                        style: GoogleFonts.montserrat(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirTarjetaCalculada({
    required String etiqueta,
    required String valor,
    bool destacado = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: BumandColores.blanco,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: destacado
              ? BumandColores.azulCieloSuave.withValues(alpha: 0.5)
              : BumandColores.grisClaro,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta,
            style: GoogleFonts.montserrat(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: BumandColores.grisMedio,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: destacado
                  ? BumandColores.azulMarinoProfundo
                  : BumandColores.azulMarinoSecundario,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirEtiqueta(String texto) {
    return Text(
      texto,
      style: GoogleFonts.montserrat(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: BumandColores.azulMarinoSecundario,
      ),
    );
  }

  InputDecoration _construirDecoracionInput({String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.montserrat(fontSize: 11, color: BumandColores.grisMedio),
      filled: true,
      fillColor: BumandColores.fondo,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BumandColores.grisClaro),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BumandColores.grisClaro),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BumandColores.azulMarinoProfundo, width: 1.5),
      ),
    );
  }
}

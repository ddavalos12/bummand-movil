import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/constantes/api-constantes.dart';
import '../../autenticacion/modelos/usuario-modelo.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../modelos/refrigerio-modelo.dart';

class BecariosRefrigeriosNotificador extends Notifier<List<String>> {
  @override
  List<String> build() {
    ref.watch(autenticacion_proveedor);
    Future.microtask(() => cargarBecarios());
    return const [];
  }

  Future<void> cargarBecarios() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      final token =
          ref.read(autenticacion_proveedor).usuario?.token ??
          preferencias.getString('token');
      final cabeceras = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      http.Response respuesta = await http
          .get(
            Uri.parse('${ApiConstantes.RUTA_BASE}/api/becarios/directorio-nombres'),
            headers: cabeceras,
          )
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode != 200) {
        respuesta = await http
            .get(
              Uri.parse('${ApiConstantes.RUTA_BASE}/api/becarios'),
              headers: cabeceras,
            )
            .timeout(const Duration(seconds: 15));
      }

      if (respuesta.statusCode == 200) {
        final dinamico = jsonDecode(respuesta.body);
        if (dinamico is List) {
          final nombres = dinamico
              .whereType<Map>()
              .map((b) {
                final bm = Map<String, dynamic>.from(b);
                final usuario_map = bm['usuario'] is Map
                    ? Map<String, dynamic>.from(bm['usuario'] as Map)
                    : null;
                final nom_directo = (bm['nombre'] ?? usuario_map?['nombre'] ?? '')
                    .toString()
                    .trim();
                if (nom_directo.isNotEmpty) return nom_directo;
                final nom = (bm['nombres'] ?? '').toString().trim();
                final ape = (bm['apellidos'] ?? bm['apellido'] ?? '').toString().trim();
                final compuesto = '$nom $ape'.trim();
                return compuesto.isNotEmpty ? compuesto : null;
              })
              .whereType<String>()
              .toSet()
              .toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

          state = nombres;
        }
      }
    } catch (_) {
      // Mantiene el estado real recuperado de BD
    }
  }
}

final lista_becarios_refrigerios_proveedor =
    NotifierProvider<BecariosRefrigeriosNotificador, List<String>>(
  BecariosRefrigeriosNotificador.new,
);

class RefrigeriosNotificador extends Notifier<List<RefrigerioModelo>> {
  @override
  List<RefrigerioModelo> build() {
    ref.watch(autenticacion_proveedor);
    Future.microtask(() => cargarRefrigerios());
    return const [];
  }

  Future<String?> _obtenerToken() async {
    final token_memoria = ref.read(autenticacion_proveedor).usuario?.token;
    if (token_memoria != null && token_memoria.isNotEmpty) return token_memoria;
    final preferencias = await SharedPreferences.getInstance();
    return preferencias.getString('token');
  }

  Future<Map<String, String>> _obtenerCabeceras() async {
    final token = await _obtenerToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Carga los registros de refrigerios institucionales desde el backend
  Future<void> cargarRefrigerios() async {
    try {
      final cabeceras = await _obtenerCabeceras();
      final url = '${ApiConstantes.RUTA_BASE}/api/refrigerios';
      final respuesta = await http
          .get(Uri.parse(url), headers: cabeceras)
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode == 200) {
        final cuerpo = jsonDecode(respuesta.body);
        if (cuerpo is List) {
          final lista = cuerpo
              .whereType<Map>()
              .map((r) => RefrigerioModelo.desdeJson(Map<String, dynamic>.from(r)))
              .toList();

          // Ordenar por fecha descendente
          lista.sort((a, b) => b.fecha.compareTo(a.fecha));
          state = lista;
          return;
        }
      }
    } catch (_) {
      // En caso de fallo o timeout se preserva el estado actual
    }
  }

  /// Registra una nueva rendición o raciones de refrigerio en el backend (POST /api/refrigerios)
  Future<bool> registrarRacionesRefrigerio(Map<String, dynamic> datos) async {
    try {
      final cabeceras = await _obtenerCabeceras();
      final url = '${ApiConstantes.RUTA_BASE}/api/refrigerios';

      final respuesta = await http
          .post(
            Uri.parse(url),
            headers: cabeceras,
            body: jsonEncode(datos),
          )
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final cuerpo = jsonDecode(respuesta.body);
        if (cuerpo is Map<String, dynamic>) {
          final nuevo = RefrigerioModelo.desdeJson(cuerpo);
          state = [nuevo, ...state.where((r) => r.id != nuevo.id)];
        }
        await cargarRefrigerios();
        return true;
      }
    } catch (_) {}

    return false;
  }

  /// Confirma el recojo individual del refrigerio mediante PATCH /api/refrigerios/:id/confirmar-recojo
  Future<String?> confirmarRecojo(int id_refrigerio, {String? comentario}) async {
    final ahora = DateTime.now();
    final hora_str =
        '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')} hrs';
    final codigo =
        'CR-${ahora.year}-${ahora.month.toString().padLeft(2, '0')}${ahora.day.toString().padLeft(2, '0')}-${id_refrigerio.toString().padLeft(2, '0')}';

    final auth = ref.read(autenticacion_proveedor);
    final usuario = auth.usuario;
    if (usuario == null || usuario.id <= 0) {
      return 'Sesión no válida. Inicia sesión nuevamente.';
    }

    final cuerpo_firma = {
      'nombre_becario': usuario.nombre,
      'fecha_hora': ahora.toIso8601String(),
      'hora_recojo': hora_str,
      'recogido': true,
      'comentario': comentario ?? 'Recibido a conformidad',
    };

    try {
      final cabeceras = await _obtenerCabeceras();
      final url_patch =
          '${ApiConstantes.RUTA_BASE}/api/refrigerios/$id_refrigerio/confirmar-recojo';

      final respuesta = await http
          .patch(
            Uri.parse(url_patch),
            headers: cabeceras,
            body: jsonEncode(cuerpo_firma),
          )
          .timeout(const Duration(seconds: 12));

      if (respuesta.statusCode == 200 || respuesta.statusCode == 201) {
        final datos = jsonDecode(respuesta.body);
        if (datos is Map<String, dynamic>) {
          var actualizado = RefrigerioModelo.desdeJson(datos);
          if (actualizado.codigo_constancia == null ||
              actualizado.codigo_constancia!.isEmpty) {
            actualizado = actualizado.copiarCon(codigo_constancia: codigo);
          }
          state = state.map((r) => r.id == id_refrigerio ? actualizado : r).toList();
        } else {
          await cargarRefrigerios();
        }
        return null;
      }

      if (respuesta.statusCode == 404) {
        final actual = state.firstWhere(
          (r) => r.id == id_refrigerio,
          orElse: () => RefrigerioModelo(
            id: id_refrigerio,
            fecha: '',
            evento_o_jornada: '',
            sede_nombre: '',
            bloque: '',
            horario_distribucion: '',
            cantidad_raciones: 0,
            menu_detalle: '',
            responsable_entrega: '',
            recogido: false,
          ),
        );
        final firmas_actuales = List<Map<String, dynamic>>.from(actual.firmas_conformidad)
          ..add({
            'becario_id': usuario.id,
            ...cuerpo_firma,
            'codigo_constancia': codigo,
          });
        final url_put = '${ApiConstantes.RUTA_BASE}/api/refrigerios/$id_refrigerio';
        final resp_put = await http
            .put(
              Uri.parse(url_put),
              headers: cabeceras,
              body: jsonEncode({'firmas_conformidad': firmas_actuales}),
            )
            .timeout(const Duration(seconds: 12));
        if (resp_put.statusCode == 200 || resp_put.statusCode == 201) {
          await cargarRefrigerios();
          return null;
        }
      }

      try {
        final error_json = jsonDecode(respuesta.body);
        if (error_json is Map) {
          final msg = error_json['mensaje'] ?? error_json['message'];
          if (msg != null && msg.toString().trim().isNotEmpty) {
            return msg is List ? msg.join(', ') : msg.toString();
          }
        }
      } catch (_) {}

      return 'El servidor rechazó el registro (${respuesta.statusCode})';
    } catch (_) {
      return 'Sin conexión con el servidor para registrar el recojo.';
    }
  }

  /// Registra la rendición del menú e insumos en el backend (PATCH /api/refrigerios/:id/rendir)
  Future<bool> rendirRefrigerio({
    required int id,
    required String menu_detalle,
    required String modalidad_preparacion,
    required List<IngredienteRefrigerioModelo> ingredientes,
    required double costo_total_bs,
    int? cantidad_raciones,
    String? sede_nombre,
    String? bloque,
    String? responsable_entrega,
    String? observaciones,
  }) async {
    try {
      final cabeceras = await _obtenerCabeceras();
      final url = '${ApiConstantes.RUTA_BASE}/api/refrigerios/$id/rendir';

      final Map<String, dynamic> cuerpo = {
        'descripcion': menu_detalle,
        'menu_detalle': menu_detalle,
        'modalidad_preparacion': modalidad_preparacion,
        'costo_total_bs': costo_total_bs,
        if (cantidad_raciones != null && cantidad_raciones > 0)
          'cantidad_raciones': cantidad_raciones,
        if (sede_nombre != null && sede_nombre.trim().isNotEmpty)
          'sede_nombre': sede_nombre.trim(),
        if (bloque != null && bloque.trim().isNotEmpty)
          'bloque': bloque.trim(),
        if (responsable_entrega != null && responsable_entrega.trim().isNotEmpty)
          'responsable_entrega': responsable_entrega.trim(),
        'detalle_ingredientes': ingredientes.map((i) => i.aJson()).toList(),
      };
      if (observaciones != null) {
        cuerpo['observaciones'] = observaciones;
      }

      final respuesta = await http
          .patch(
            Uri.parse(url),
            headers: cabeceras,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 15));

      if (respuesta.statusCode == 200) {
        final datos = jsonDecode(respuesta.body);
        if (datos is Map<String, dynamic>) {
          final actualizado = RefrigerioModelo.desdeJson(datos);
          state = state.map((r) => r.id == id ? actualizado : r).toList();
        }
        return true;
      }
    } catch (_) {}

    return false;
  }

  /// Elimina un registro de refrigerio desde el backend y sincroniza el estado
  Future<bool> eliminarRefrigerio(int id) async {
    try {
      final cabeceras = await _obtenerCabeceras();
      final url = '${ApiConstantes.RUTA_BASE}/api/refrigerios/$id';
      final respuesta = await http
          .delete(Uri.parse(url), headers: cabeceras)
          .timeout(const Duration(seconds: 15));
      if (respuesta.statusCode == 200 || respuesta.statusCode == 204) {
        state = state.where((r) => r.id != id).toList();
        await cargarRefrigerios();
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Registro de aprobación de devolución por Administración
  void aprobarDevolucion({
    required int id,
    required int becario_receptor_id,
    required String becario_receptor_nombre,
    required String fecha_entrega,
  }) {
    state = state.map((r) {
      if (r.id == id) {
        return r.copiarCon(
          estado: 'aprobado_administracion',
          becario_receptor_devolucion_id: becario_receptor_id,
          becario_receptor_devolucion_nombre: becario_receptor_nombre,
          fecha_entrega_devolucion: fecha_entrega,
        );
      }
      return r;
    }).toList();
  }
}

final refrigerios_proveedor =
    NotifierProvider<RefrigeriosNotificador, List<RefrigerioModelo>>(
  RefrigeriosNotificador.new,
);

class FiltroBusquedaNotificador extends Notifier<String> {
  @override
  String build() => '';

  void actualizar(String termino) => state = termino;
  void limpiar() => state = '';
}

final filtro_busqueda_refrigerios_proveedor =
    NotifierProvider<FiltroBusquedaNotificador, String>(
  FiltroBusquedaNotificador.new,
);

class FiltroEstadoRecojoNotificador extends Notifier<String?> {
  @override
  String? build() => null; // null = todos, 'recogido', 'pendiente'

  void seleccionar(String? estado) => state = estado;
}

final filtro_estado_recojo_proveedor =
    NotifierProvider<FiltroEstadoRecojoNotificador, String?>(
  FiltroEstadoRecojoNotificador.new,
);

bool _esRegistroVisibleParaUsuario(
  RefrigerioModelo registro,
  UsuarioModelo? usuario,
) {
  if (usuario == null) return false;
  final rol = usuario.rol.toLowerCase().trim();
  if (rol == 'administrador' || rol == 'supervisor') return true;
  if (rol != 'becario') return false;
  return registro.esParteDeLaDupla(
    becario_id: usuario.becario_id,
    nombre: usuario.nombre,
  );
}

final refrigerios_visibles_usuario_proveedor = Provider<List<RefrigerioModelo>>((ref) {
  final todos = ref.watch(refrigerios_proveedor);
  final usuario = ref.watch(autenticacion_proveedor).usuario;
  return todos.where((r) => _esRegistroVisibleParaUsuario(r, usuario)).toList();
});

final refrigerios_filtrados_proveedor = Provider<List<RefrigerioModelo>>((ref) {
  final visibles = ref.watch(refrigerios_visibles_usuario_proveedor);
  final busqueda = ref.watch(filtro_busqueda_refrigerios_proveedor).toLowerCase().trim();
  final filtro_estado = ref.watch(filtro_estado_recojo_proveedor);
  final auth = ref.watch(autenticacion_proveedor);
  final usuario = auth.usuario;
  final becario_id_filtro = usuario?.rol.toLowerCase().trim() == 'becario'
      ? usuario?.becario_id
      : null;

  return visibles.where((r) {
    final recogido_por_mi = r.estaRecogidoPor(
      becario_id: becario_id_filtro,
      nombre: usuario?.nombre,
    );

    if (filtro_estado == 'recogido' && !recogido_por_mi) return false;
    if (filtro_estado == 'pendiente' && recogido_por_mi) return false;

    if (busqueda.isEmpty) return true;

    final coincide_texto = r.evento_o_jornada.toLowerCase().contains(busqueda) ||
        r.menu_detalle.toLowerCase().contains(busqueda) ||
        r.sede_nombre.toLowerCase().contains(busqueda) ||
        r.responsable_entrega.toLowerCase().contains(busqueda) ||
        (r.becario_encargado_1_nombre?.toLowerCase().contains(busqueda) ?? false) ||
        (r.becario_encargado_2_nombre?.toLowerCase().contains(busqueda) ?? false) ||
        r.fecha.contains(busqueda);

    return coincide_texto;
  }).toList();
});

final refrigerio_activo_hoy_proveedor = Provider<RefrigerioModelo?>((ref) {
  final visibles = ref.watch(refrigerios_visibles_usuario_proveedor);
  if (visibles.isEmpty) return null;
  const prioridades = [
    'sorteado_programado',
    'sorteado',
    'programado',
    'rendido_pendiente',
    'rendido',
    'revisado_supervisor',
  ];
  for (final estado in prioridades) {
    for (final item in visibles) {
      if (item.estado == estado) return item;
    }
  }
  return visibles.first;
});

class InfoTurnoDupla {
  final bool es_encargado;
  final RefrigerioModelo? refrigerio;
  final String companero_nombre;
  final String mi_nombre;
  final int mi_id;
  final double mi_gasto;
  final double gasto_companero;
  final bool ya_rendido;
  final bool devolucion_entregada;
  final bool yo_recibi_devolucion;

  const InfoTurnoDupla({
    required this.es_encargado,
    this.refrigerio,
    this.companero_nombre = '',
    this.mi_nombre = '',
    this.mi_id = 0,
    this.mi_gasto = 0.0,
    this.gasto_companero = 0.0,
    this.ya_rendido = false,
    this.devolucion_entregada = false,
    this.yo_recibi_devolucion = false,
  });
}

/// Detecta si el becario autenticado es encargado del refrigerio este viernes
final turno_dupla_activo_proveedor = Provider<InfoTurnoDupla>((ref) {
  final auth = ref.watch(autenticacion_proveedor);
  final usuario = auth.usuario;
  final es_becario = usuario != null && usuario.rol.toLowerCase().trim() == 'becario';
  if (!es_becario) {
    return const InfoTurnoDupla(es_encargado: false);
  }

  final int? mi_becario_id = usuario.becario_id;
  final mi_id = mi_becario_id ?? 0;
  final mi_nombre = usuario.nombre.isNotEmpty ? usuario.nombre : '';

  final visibles = ref.watch(refrigerios_visibles_usuario_proveedor);
  if (visibles.isEmpty) {
    return InfoTurnoDupla(
      es_encargado: false,
      mi_nombre: mi_nombre,
      mi_id: mi_id,
    );
  }

  // Priorizar turnos pendientes de rendición o aprobación donde integre la dupla
  const prioridades = [
    'sorteado_programado',
    'sorteado',
    'programado',
    'rendido_pendiente',
    'rendido',
    'revisado_supervisor',
  ];
  RefrigerioModelo? refrigerio_turno;
  for (final estado in prioridades) {
    for (final ref_item in visibles) {
      if (ref_item.estado == estado &&
          ref_item.esParteDeLaDupla(becario_id: mi_becario_id, nombre: mi_nombre)) {
        refrigerio_turno = ref_item;
        break;
      }
    }
    if (refrigerio_turno != null) break;
  }
  refrigerio_turno ??= visibles.firstWhere(
    (ref_item) => ref_item.esParteDeLaDupla(becario_id: mi_becario_id, nombre: mi_nombre),
    orElse: () => visibles.first,
  );

  if (!refrigerio_turno.esParteDeLaDupla(becario_id: mi_becario_id, nombre: mi_nombre)) {
    return InfoTurnoDupla(
      es_encargado: false,
      mi_nombre: mi_nombre,
      mi_id: mi_id,
    );
  }

  final companero = refrigerio_turno.obtenerCompaneroDupla(
        becario_id: mi_becario_id,
        nombre: mi_nombre,
      ) ??
      'Compañero de Dupla';

  final mi_gasto = refrigerio_turno.gastoPorBecario(
    becario_id: mi_becario_id,
    nombre: mi_nombre,
  );

  double gasto_comp = 0.0;
  for (final ing in refrigerio_turno.ingredientes) {
    final no_es_mio = (mi_becario_id != null &&
            ing.pagado_por_becario_id != null &&
            ing.pagado_por_becario_id != mi_becario_id) ||
        (ing.pagado_por_nombre != null &&
            mi_nombre.isNotEmpty &&
            ing.pagado_por_nombre!.toLowerCase() != mi_nombre.toLowerCase());
    if (no_es_mio) {
      gasto_comp += ing.costo_bs;
    }
  }

  final ya_rendido = refrigerio_turno.estado != 'programado' &&
      refrigerio_turno.estado != 'sorteado' &&
      refrigerio_turno.estado != 'sorteado_programado';
  final entregada = refrigerio_turno.devolucionEntregada;
  final yo_recibi = entregada &&
      ((mi_becario_id != null &&
              refrigerio_turno.becario_receptor_devolucion_id == mi_becario_id) ||
          (mi_nombre.isNotEmpty &&
              refrigerio_turno.becario_receptor_devolucion_nombre?.toLowerCase() ==
                  mi_nombre.toLowerCase()));

  return InfoTurnoDupla(
    es_encargado: true,
    refrigerio: refrigerio_turno,
    companero_nombre: companero,
    mi_nombre: mi_nombre,
    mi_id: mi_id,
    mi_gasto: mi_gasto,
    gasto_companero: gasto_comp,
    ya_rendido: ya_rendido,
    devolucion_entregada: entregada,
    yo_recibi_devolucion: yo_recibi,
  );
});

final total_refrigerios_recogidos_proveedor = Provider<int>((ref) {
  final lista = ref.watch(refrigerios_visibles_usuario_proveedor);
  final auth = ref.watch(autenticacion_proveedor);
  final usuario = auth.usuario;
  final becario_id_filtro = usuario?.rol.toLowerCase().trim() == 'becario'
      ? usuario?.becario_id
      : null;

  return lista.where((r) => r.estaRecogidoPor(
    becario_id: becario_id_filtro,
    nombre: usuario?.nombre,
  )).length;
});

final total_refrigerios_programados_proveedor = Provider<int>((ref) {
  final lista = ref.watch(refrigerios_visibles_usuario_proveedor);
  return lista.length;
});

final porcentaje_recojo_proveedor = Provider<int>((ref) {
  final total = ref.watch(total_refrigerios_programados_proveedor);
  if (total == 0) return 0;
  final recogidos = ref.watch(total_refrigerios_recogidos_proveedor);
  return ((recogidos / total) * 100).round();
});

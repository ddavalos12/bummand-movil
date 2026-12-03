import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../modelos/recorrido-modelo.dart';
import '../proveedores/pasajes-proveedor.dart';
import '../utilidades/formato-pasajes.dart';
import '../../../nucleo/tema/colores.dart';
import '../../../compartido/componentes/seleccionador_fecha.dart';
import '../../../widgets-comunes/barra-superior-bumand.dart';
import '../../asistencia/proveedores/asistencia-proveedor.dart';
import '../../autenticacion/proveedores/autenticacion-proveedor.dart';
import '../../refrigerios/pantallas/refrigerios-pantalla.dart';

class _ParadaRuta {
  final TextEditingController controlador;
  Position? posicion_gps;
  bool confirmada = false;

  _ParadaRuta({
    required this.controlador,
  });

  void dispose() {
    controlador.dispose();
  }
}

class _TramoTarifa {
  double monto;
  String? nombre;
  final TextEditingController controlador_personalizado;

  _TramoTarifa({
    required this.monto,
    this.nombre,
    required this.controlador_personalizado,
  });

  void dispose() {
    controlador_personalizado.dispose();
  }
}

class DeclararRecorridoPantalla extends ConsumerStatefulWidget {
  final String? destino_inicial;
  final String? tipo_actividad_inicial;
  final bool es_pestana;
  final bool solo_hoy;

  const DeclararRecorridoPantalla({
    super.key,
    this.destino_inicial,
    this.tipo_actividad_inicial,
    this.es_pestana = false,
    this.solo_hoy = false,
  });

  @override
  ConsumerState<DeclararRecorridoPantalla> createState() =>
      _DeclararRecorridoPantallaState();
}

class _DeclararRecorridoPantallaState
    extends ConsumerState<DeclararRecorridoPantalla> {
  static const _CLAVE_ORIGEN = "pasajes_ultimo_origen";
  static const _CLAVE_DESTINO = "pasajes_ultimo_destino";

  final _clave_formulario = GlobalKey<FormState>();
  final _apoyo_controlador = TextEditingController();
  final _tramo_intermedio_ida_controlador = TextEditingController();
  final _tramo_intermedio_vuelta_controlador = TextEditingController();

  DateTime _fecha = DateTime.now();
  bool _guardando = false;
  String? _capturando_gps_id;
  String _tipo_actividad = "Prácticas";
  String get tipo_actividad_seleccionado => _tipo_actividad;
  bool _formulario_inicializado_con_hoy = false;
  int? _id_recorrido_ida_hoy;
  int? _id_recorrido_vuelta_hoy;

  bool _solo_ida_seleccionado = false;
  bool _vuelta_personalizada = false;
  DateTime? _hora_llegada_gps;

  static const List<String> TIPOS_ACTIVIDAD = [
    "Prácticas",
    "Acciones de Servicio",
  ];

  late final _ParadaRuta _salida_ida;
  late final _ParadaRuta _llegada_ida;
  late final _ParadaRuta _salida_vuelta;
  late final _ParadaRuta _llegada_vuelta;

  final List<_TramoTarifa> _tramos_ida = [];
  final List<_TramoTarifa> _tramos_vuelta = [];

  List<Map<String, dynamic>> _tarifas = [];
  bool _cargando_tarifas = false;

  final Map<String, String> _cache_nominatim = {};

  bool get _esSoloIdaRestringido {
    final usuario = ref.watch(autenticacion_proveedor).usuario;
    final clave_actividad = _tipo_actividad == "Prácticas"
        ? "practicas"
        : "acciones_servicio";
    final configuracion = usuario?.configuracion_pasajes_actividades;
    final modalidad = configuracion?[clave_actividad] ??
        usuario?.modalidad_pasajes ??
        'ida_y_vuelta';
    return modalidad == 'solo_ida';
  }

  bool get _esSoloIdaEfectivo => _esSoloIdaRestringido || _solo_ida_seleccionado;

  @override
  void initState() {
    super.initState();
    _tipo_actividad =
        widget.tipo_actividad_inicial == "Acciones de Servicio"
            ? "Acciones de Servicio"
            : "Prácticas";
    final destino_base =
        (widget.destino_inicial != null && widget.destino_inicial!.isNotEmpty)
            ? widget.destino_inicial!
            : "";

    _salida_ida = _ParadaRuta(controlador: TextEditingController());
    _llegada_ida = _ParadaRuta(
      controlador: TextEditingController(text: destino_base),
    );
    _salida_vuelta = _ParadaRuta(
      controlador: TextEditingController(text: destino_base),
    );
    _llegada_vuelta = _ParadaRuta(controlador: TextEditingController());

    _tramos_ida.add(
      _TramoTarifa(
        monto: 0.0,
        nombre: "Cargando tarifa...",
        controlador_personalizado: TextEditingController(text: "0.00"),
      ),
    );
    _tramos_vuelta.add(
      _TramoTarifa(
        monto: 0.0,
        nombre: "Cargando tarifa...",
        controlador_personalizado: TextEditingController(text: "0.00"),
      ),
    );

    _cargarTarifas();
    _inicializarUbicacionesIniciales();
  }

  Future<void> _inicializarUbicacionesIniciales() async {
    await _cargarUltimoRecorrido();
    if (!mounted) return;
    await _autoDetectarLlegadaGps();
  }

  Future<void> _autoDetectarLlegadaGps() async {
    try {
      if (_llegada_ida.posicion_gps != null) return;

      final habilitado = await Geolocator.isLocationServiceEnabled();
      if (!habilitado) return;
      final permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.deniedForever) {
        return;
      }

      Position? posicion;
      try {
        posicion = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 7),
          ),
        );
      } catch (_) {
        posicion = await Geolocator.getLastKnownPosition();
      }

      if (!mounted || posicion == null) return;

      final nombre_resuelto = await _resolverNombreUbicacion(posicion);
      if (!mounted) return;

      final texto_actual_llegada = _llegada_ida.controlador.text.trim();
      final texto_salida = _salida_ida.controlador.text.trim();
      final usar_resuelto = texto_actual_llegada.isEmpty ||
          texto_actual_llegada.startsWith('Ubicación GPS (');

      setState(() {
        _llegada_ida.posicion_gps = posicion;
        _llegada_ida.confirmada = true;
        _hora_llegada_gps = DateTime.now();
        if (usar_resuelto &&
            nombre_resuelto.toLowerCase() != texto_salida.toLowerCase()) {
          _llegada_ida.controlador.text = nombre_resuelto;
        }
      });
    } catch (_) {}
  }

  Future<String> _resolverNombreUbicacion(Position posicion) async {
    try {
      final perfil_datos = ref.read(perfil_proveedor).asData?.value.datos;
      final lugar_raw = perfil_datos?["lugarPractica"];
      if (lugar_raw is Map) {
        final lat_sede = double.tryParse((lugar_raw["latitud"] ?? "").toString());
        final lng_sede = double.tryParse((lugar_raw["longitud"] ?? "").toString());
        final nombre_sede = (lugar_raw["nombre"] ?? "").toString().trim();
        if (lat_sede != null && lng_sede != null && nombre_sede.isNotEmpty) {
          final distancia_m = Geolocator.distanceBetween(
            posicion.latitude,
            posicion.longitude,
            lat_sede,
            lng_sede,
          );
          if (distancia_m <= 250.0) {
            return nombre_sede;
          }
        }
      }
    } catch (_) {}

    return _obtenerCalleGps(posicion);
  }

  Future<void> _cargarTarifas() async {
    setState(() => _cargando_tarifas = true);
    final repo = ref.read(pasajes_repositorio_proveedor);
    final resultado = await repo.obtenerTarifas();
    if (mounted) {
      if (resultado.exito &&
          resultado.datos != null &&
          resultado.datos!.isNotEmpty) {
        final vistos = <String>{};
        final lista = <Map<String, dynamic>>[];
        for (final raw in resultado.datos!) {
          if (raw['activo'] == false) continue;
          final medio_base =
              (raw['nombre'] ?? raw['medio_transporte'] ?? 'Transporte')
                  .toString()
                  .trim();
          if (medio_base == "Otro (escribir monto)...") continue;
          final desc = (raw['descripcion'] ?? '').toString().trim();
          final id_val = raw['id'];
          final monto_val = double.tryParse(
                (raw['costo_bs'] ?? raw['monto'] ?? '0').toString(),
              ) ??
              0.0;

          var nombre_final = medio_base;
          if (vistos.contains(nombre_final)) {
            nombre_final = desc.isNotEmpty
                ? "$medio_base ($desc)"
                : "$medio_base (${id_val ?? lista.length + 1})";
          }
          while (vistos.contains(nombre_final)) {
            nombre_final = "$nombre_final #${lista.length + 1}";
          }
          vistos.add(nombre_final);

          lista.add({
            ...raw,
            "nombre": nombre_final,
            "monto": monto_val,
            "costo_bs": monto_val,
          });
        }

        final primera_tarifa = lista.isNotEmpty ? lista.first : null;
        lista.add({"nombre": "Otro (escribir monto)...", "monto": 0.0});

        setState(() {
          _tarifas = lista;
          _cargando_tarifas = false;

          if (primera_tarifa != null) {
            final nombre_defecto = primera_tarifa["nombre"] as String;
            final monto_defecto = (primera_tarifa["monto"] as num).toDouble();

            for (final tramo in _tramos_ida) {
              final existe = _tarifas.any((t) => t["nombre"] == tramo.nombre);
              if (!existe) {
                tramo.nombre = nombre_defecto;
                tramo.monto = monto_defecto;
                tramo.controlador_personalizado.text =
                    monto_defecto.toStringAsFixed(2);
              }
            }
            for (final tramo in _tramos_vuelta) {
              final existe = _tarifas.any((t) => t["nombre"] == tramo.nombre);
              if (!existe && tramo.nombre != "Ida en reversa") {
                tramo.nombre = nombre_defecto;
                tramo.monto = monto_defecto;
                tramo.controlador_personalizado.text =
                    monto_defecto.toStringAsFixed(2);
              }
            }
          }
        });
      } else {
        setState(() => _cargando_tarifas = false);
      }
    }
  }

  @override
  void dispose() {
    _apoyo_controlador.dispose();
    _tramo_intermedio_ida_controlador.dispose();
    _tramo_intermedio_vuelta_controlador.dispose();
    _salida_ida.dispose();
    _llegada_ida.dispose();
    _salida_vuelta.dispose();
    _llegada_vuelta.dispose();
    for (final t in _tramos_ida) {
      t.dispose();
    }
    for (final t in _tramos_vuelta) {
      t.dispose();
    }
    super.dispose();
  }

  bool _esMismaFecha(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _invertirTramoIntermedio(String texto) {
    final limpio = texto.trim();
    if (limpio.isEmpty) return '';
    final segmentos = limpio
        .split(RegExp(r'\s*(?:→|->|–|—|-)\s*'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return segmentos.length > 1 ? segmentos.reversed.join(' → ') : limpio;
  }

  Position? _construirPosicion(double? lat, double? lng) {
    if (lat == null || lng == null) return null;
    return Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }

  String _extraerIntermedioDesdeRecorrido(
    RecorridoModelo rec,
    String origen_texto,
    String destino_texto,
  ) {
    String intermedio_texto = '';
    if (rec.detalle_tramos_json != null && rec.detalle_tramos_json!.isNotEmpty) {
      try {
        final json_data =
            jsonDecode(rec.detalle_tramos_json!) as Map<String, dynamic>;
        if (json_data['tramo_intermedio'] != null) {
          intermedio_texto = json_data['tramo_intermedio'].toString().trim();
        }
        if (intermedio_texto.isEmpty && json_data['calles_paradas'] is List) {
          final lista_json = (json_data['calles_paradas'] as List)
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (lista_json.length > 2) {
            intermedio_texto =
                lista_json.sublist(1, lista_json.length - 1).join(' → ');
          }
        }
      } catch (_) {}
    }
    if (intermedio_texto.isEmpty &&
        rec.calles_declaradas != null &&
        rec.calles_declaradas!.trim().isNotEmpty) {
      final crudo = rec.calles_declaradas!.trim();
      final partes = crudo
          .split(' → ')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (partes.length > 2) {
        intermedio_texto = partes.sublist(1, partes.length - 1).join(' → ');
      } else if (crudo != '$origen_texto → $destino_texto' &&
          crudo != origen_texto &&
          crudo != destino_texto) {
        intermedio_texto = crudo;
      }
    }
    return intermedio_texto;
  }

  void _cargarDatosDesdeRecorridosExistentes(
    RecorridoModelo? ida,
    RecorridoModelo? vuelta,
  ) {
    _id_recorrido_ida_hoy = ida?.id;
    _id_recorrido_vuelta_hoy = vuelta?.id;

    if (ida != null) {
      if (ida.tipo_actividad != null && ida.tipo_actividad!.trim().isNotEmpty) {
        final t_raw = ida.tipo_actividad!.toLowerCase();
        if (t_raw.contains('accion') || t_raw.contains('servicio')) {
          _tipo_actividad = 'Acciones de Servicio';
        } else if (t_raw.contains('practica')) {
          _tipo_actividad = 'Prácticas';
        }
      }

      if (ida.apoyo_realizado != null && ida.apoyo_realizado!.isNotEmpty) {
        final texto = ida.apoyo_realizado!;
        if (texto.startsWith('[')) {
          final fin_actividad = texto.indexOf(']');
          if (fin_actividad > 1) {
            final act = texto.substring(1, fin_actividad);
            if (TIPOS_ACTIVIDAD.contains(act)) {
              _tipo_actividad = act;
            }
            final resto = texto.substring(fin_actividad + 1).trim();
            final partes_resto = resto.split('| Calles:');
            if (partes_resto.isNotEmpty) {
              final limpio = partes_resto.first.trim();
              if (!limpio.startsWith('Calles:')) {
                _apoyo_controlador.text = limpio;
              }
            }
          }
        } else {
          final partes = texto.split('| Calles:');
          _apoyo_controlador.text = partes.first.trim();
        }
      }

      final origen_texto = ida.origen.trim();
      final destino_texto = ida.destino.trim();
      final intermedio_texto =
          _extraerIntermedioDesdeRecorrido(ida, origen_texto, destino_texto);

      _salida_ida.controlador.text = origen_texto;
      _salida_ida.posicion_gps =
          _construirPosicion(ida.lat_origen, ida.lng_origen);
      _salida_ida.confirmada = _salida_ida.posicion_gps != null;

      _tramo_intermedio_ida_controlador.text = intermedio_texto;

      _llegada_ida.controlador.text = destino_texto;
      _llegada_ida.posicion_gps =
          _construirPosicion(ida.lat_destino, ida.lng_destino);
      _llegada_ida.confirmada = _llegada_ida.posicion_gps != null;

      if (ida.detalle_tramos_json != null &&
          ida.detalle_tramos_json!.isNotEmpty) {
        try {
          final json_data =
              jsonDecode(ida.detalle_tramos_json!) as Map<String, dynamic>;
          if (json_data['hora_llegada'] != null) {
            _hora_llegada_gps =
                DateTime.tryParse(json_data['hora_llegada'].toString());
          }
        } catch (_) {}
      }

      List<Map<String, dynamic>> tramos_data = [];
      if (ida.detalle_tramos_json != null &&
          ida.detalle_tramos_json!.isNotEmpty) {
        try {
          final json_data =
              jsonDecode(ida.detalle_tramos_json!) as Map<String, dynamic>;
          if (json_data['tramos'] is List) {
            tramos_data = (json_data['tramos'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
        } catch (_) {}
      }
      if (tramos_data.isNotEmpty) {
        for (final t in _tramos_ida) {
          t.dispose();
        }
        _tramos_ida.clear();
        for (final item in tramos_data) {
          final monto = double.tryParse(item['monto']?.toString() ?? '') ?? 0.0;
          final nombre = item['nombre']?.toString() ?? '';
          _tramos_ida.add(
            _TramoTarifa(
              monto: monto,
              nombre: nombre,
              controlador_personalizado:
                  TextEditingController(text: monto.toStringAsFixed(2)),
            ),
          );
        }
      } else if (ida.tarifa > 0) {
        for (final t in _tramos_ida) {
          t.dispose();
        }
        _tramos_ida.clear();
        _tramos_ida.add(
          _TramoTarifa(
            monto: ida.tarifa,
            nombre: ida.medio_transporte ?? "",
            controlador_personalizado:
                TextEditingController(text: ida.tarifa.toStringAsFixed(2)),
          ),
        );
      }

      _solo_ida_seleccionado = vuelta == null;
    }

    if (vuelta != null && ida != null) {
      final origen_vuelta_txt = vuelta.origen.trim();
      final destino_vuelta_txt = vuelta.destino.trim();
      final intermedio_vuelta_txt = _extraerIntermedioDesdeRecorrido(
        vuelta,
        origen_vuelta_txt,
        destino_vuelta_txt,
      );

      final es_misma_ruta_inversa =
          origen_vuelta_txt.toLowerCase() == ida.destino.trim().toLowerCase() &&
              destino_vuelta_txt.toLowerCase() ==
                  ida.origen.trim().toLowerCase() &&
              (vuelta.tarifa - ida.tarifa).abs() < 0.01;

      _vuelta_personalizada = !es_misma_ruta_inversa;

      _salida_vuelta.controlador.text = origen_vuelta_txt;
      _salida_vuelta.posicion_gps =
          _construirPosicion(vuelta.lat_origen, vuelta.lng_origen);
      _salida_vuelta.confirmada = _salida_vuelta.posicion_gps != null;

      _tramo_intermedio_vuelta_controlador.text = intermedio_vuelta_txt;

      _llegada_vuelta.controlador.text = destino_vuelta_txt;
      _llegada_vuelta.posicion_gps =
          _construirPosicion(vuelta.lat_destino, vuelta.lng_destino);
      _llegada_vuelta.confirmada = _llegada_vuelta.posicion_gps != null;

      List<Map<String, dynamic>> tramos_data = [];
      if (vuelta.detalle_tramos_json != null &&
          vuelta.detalle_tramos_json!.isNotEmpty) {
        try {
          final json_data =
              jsonDecode(vuelta.detalle_tramos_json!) as Map<String, dynamic>;
          if (json_data['tramos'] is List) {
            tramos_data = (json_data['tramos'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
        } catch (_) {}
      }
      if (tramos_data.isNotEmpty) {
        for (final t in _tramos_vuelta) {
          t.dispose();
        }
        _tramos_vuelta.clear();
        for (final item in tramos_data) {
          final monto = double.tryParse(item['monto']?.toString() ?? '') ?? 0.0;
          final nombre = item['nombre']?.toString() ?? '';
          _tramos_vuelta.add(
            _TramoTarifa(
              monto: monto,
              nombre: nombre,
              controlador_personalizado:
                  TextEditingController(text: monto.toStringAsFixed(2)),
            ),
          );
        }
      } else if (vuelta.tarifa > 0) {
        for (final t in _tramos_vuelta) {
          t.dispose();
        }
        _tramos_vuelta.clear();
        _tramos_vuelta.add(
          _TramoTarifa(
            monto: vuelta.tarifa,
            nombre: vuelta.medio_transporte ?? "",
            controlador_personalizado:
                TextEditingController(text: vuelta.tarifa.toStringAsFixed(2)),
          ),
        );
      }
    }

    setState(() {});
  }

  Future<void> _cargarUltimoRecorrido() async {
    final preferencias = await SharedPreferences.getInstance();
    final origen = preferencias.getString(_CLAVE_ORIGEN);
    final destino = preferencias.getString(_CLAVE_DESTINO);
    if (!mounted) return;
    setState(() {
      if (origen != null &&
          origen.isNotEmpty &&
          _salida_ida.controlador.text.trim().isEmpty) {
        _salida_ida.controlador.text = origen;
        if (_llegada_vuelta.controlador.text.trim().isEmpty) {
          _llegada_vuelta.controlador.text = origen;
        }
      }
      if (widget.destino_inicial != null && widget.destino_inicial!.isNotEmpty) {
        _llegada_ida.controlador.text = widget.destino_inicial!;
      } else if (destino != null &&
          destino.isNotEmpty &&
          _llegada_ida.controlador.text.trim().isEmpty &&
          (origen == null ||
              destino.trim().toLowerCase() != origen.trim().toLowerCase())) {
        _llegada_ida.controlador.text = destino;
      }
      if (_salida_vuelta.controlador.text.trim().isEmpty) {
        _salida_vuelta.controlador.text = _llegada_ida.controlador.text;
      }
    });
  }

  void _mensaje(String texto, {bool es_error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor:
            es_error ? Colors.red.shade700 : BumandColores.TURQUESA_DIACONIA,
      ),
    );
  }

  String _limpiarNombreCiudad(String? crudo) {
    if (crudo == null) return '';
    return crudo
        .replaceFirst(
          RegExp(r'^Municipio\s+Nuestra\s+Se[ñn]ora\s+de\s+',
              caseSensitive: false),
          '',
        )
        .replaceFirst(RegExp(r'^Municipio\s+de\s+', caseSensitive: false), '')
        .trim();
  }

  String? _primerValorValido(List<dynamic> candidatos) {
    for (final c in candidatos) {
      final texto = c?.toString().trim() ?? '';
      if (texto.isEmpty) continue;
      final lower = texto.toLowerCase();
      if (lower == 'yes' ||
          lower == 'no' ||
          lower == 'true' ||
          lower == 'false') {
        continue;
      }
      return texto;
    }
    return null;
  }

  Future<String> _obtenerCalleGps(Position pos) async {
    final clave_cache =
        '${pos.latitude.toStringAsFixed(4)},${pos.longitude.toStringAsFixed(4)}';
    final en_cache = _cache_nominatim[clave_cache];
    if (en_cache != null && en_cache.isNotEmpty) {
      return en_cache;
    }

    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=${pos.latitude}&lon=${pos.longitude}&zoom=18&addressdetails=1',
      );
      final respuesta = await http.get(
        uri,
        headers: {'User-Agent': 'BumandMovilApp/1.0', 'Accept-Language': 'es'},
      ).timeout(const Duration(seconds: 8));

      if (respuesta.statusCode == 200) {
        final dynamic datos = jsonDecode(respuesta.body);
        if (datos is Map<String, dynamic>) {
          final direccion = datos['address'] as Map<String, dynamic>?;
          if (direccion != null) {
            final calle_via = _primerValorValido([
              direccion['road'],
              direccion['pedestrian'],
              direccion['footway'],
              direccion['path'],
              direccion['residential'],
            ]);

            final poi_edificio = _primerValorValido([
              direccion['bus_station'],
              direccion['terminal'],
              direccion['station'],
              direccion['public_building'],
              direccion['amenity'],
              direccion['building'],
              direccion['office'],
              direccion['commercial'],
              direccion['retail'],
              direccion['tourism'],
              direccion['leisure'],
              direccion['shop'],
              direccion['historic'],
              direccion['healthcare'],
            ]);

            final categoria = (datos['category'] ?? '').toString().toLowerCase();
            final tipo_lugar = (datos['type'] ?? '').toString().toLowerCase();
            final es_administrativo = categoria == 'boundary' ||
                tipo_lugar == 'administrative' ||
                tipo_lugar == 'suburb' ||
                tipo_lugar == 'neighbourhood' ||
                tipo_lugar == 'quarter' ||
                tipo_lugar == 'city' ||
                tipo_lugar == 'town';
            final nombre_lugar = es_administrativo
                ? null
                : _primerValorValido([datos['name']]);

            final dynamic barrio_obj = direccion['neighbourhood'] ??
                direccion['quarter'] ??
                direccion['suburb'];

            final suburb_raw = direccion['suburb']?.toString().trim();
            final distrito_raw = (direccion['city_district'] ??
                    direccion['city'] ??
                    direccion['town'])
                ?.toString()
                .trim();

            final calle = calle_via ?? poi_edificio ?? nombre_lugar;
            String? barrio = barrio_obj?.toString().trim();
            final distrito = _limpiarNombreCiudad(distrito_raw);
            final ciudad = _limpiarNombreCiudad(
              direccion['city']?.toString() ?? direccion['town']?.toString(),
            );

            // OpenStreetMap suele etiquetar calles de Bella Vista (ej. Pastor Tejada) bajo "Irpavi" u "Obrajes".
            final en_corredor_bella_vista =
                (pos.latitude >= -16.5355 &&
                        pos.latitude <= -16.5195 &&
                        pos.longitude >= -68.1070 &&
                        pos.longitude <= -68.0915) ||
                    (calle != null &&
                        (calle.toLowerCase().contains('pastor tejada') ||
                            calle.toLowerCase().contains('bella vista')));
            if (en_corredor_bella_vista &&
                (barrio == null ||
                    barrio.toLowerCase().contains('irpavi') ||
                    barrio.toLowerCase().contains('obrajes'))) {
              barrio = 'Bella Vista';
            }

            String? texto_resuelto;
            if (calle != null && calle.isNotEmpty) {
              if (barrio != null &&
                  barrio.isNotEmpty &&
                  barrio.toLowerCase() != calle.toLowerCase()) {
                texto_resuelto = '$calle, $barrio';
              } else if (distrito.isNotEmpty &&
                  distrito.toLowerCase() != calle.toLowerCase()) {
                texto_resuelto = '$calle, $distrito';
              } else {
                texto_resuelto = calle;
              }
            } else {
              final zona = (barrio != null && barrio.isNotEmpty)
                  ? barrio
                  : (distrito.isNotEmpty ? distrito : null);
              if (zona != null) {
                final contexto = (suburb_raw != null &&
                        suburb_raw.isNotEmpty &&
                        suburb_raw.toLowerCase() != zona.toLowerCase() &&
                        !en_corredor_bella_vista)
                    ? suburb_raw
                    : ciudad;
                texto_resuelto = contexto.isNotEmpty &&
                        contexto.toLowerCase() != zona.toLowerCase()
                    ? 'Zona $zona, $contexto'
                    : 'Zona $zona';
              }
            }

            if (texto_resuelto != null && texto_resuelto.isNotEmpty) {
              _cache_nominatim[clave_cache] = texto_resuelto;
              return texto_resuelto;
            }
          }
        }
      }
    } catch (_) {}
    return 'Ubicación GPS (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
  }

  Future<bool> _capturarGpsParada({
    required String identificador,
    required _ParadaRuta parada,
    required _ParadaRuta otro_extremo,
    required bool es_llegada_principal,
  }) async {
    setState(() => _capturando_gps_id = identificador);
    HapticFeedback.selectionClick();
    try {
      final servicio_habilitado = await Geolocator.isLocationServiceEnabled();
      if (!servicio_habilitado) {
        _mensaje("Activa el servicio de GPS", es_error: true);
        return false;
      }

      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
        if (permiso == LocationPermission.denied ||
            permiso == LocationPermission.deniedForever) {
          _mensaje("Permiso GPS denegado", es_error: true);
          return false;
        }
      }

      Position? posicion;
      try {
        posicion = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        posicion = await Geolocator.getLastKnownPosition();
      }

      if (!mounted) return false;
      if (posicion == null) {
        _mensaje("No se pudo obtener la ubicación GPS", es_error: true);
        return false;
      }

      final texto_previo = parada.controlador.text.trim();
      final nombre_detectado = await _resolverNombreUbicacion(posicion);
      if (!mounted) return false;

      final otro_texto = otro_extremo.controlador.text.trim();
      final mantener_etiqueta_previa = texto_previo.isNotEmpty &&
          !texto_previo.startsWith('Ubicación GPS (') &&
          texto_previo.toLowerCase() != otro_texto.toLowerCase();

      final texto_resuelto =
          mantener_etiqueta_previa ? texto_previo : nombre_detectado;

      setState(() {
        parada.posicion_gps = posicion;
        parada.confirmada = true;
        parada.controlador.text = texto_resuelto;
        if (es_llegada_principal) {
          _hora_llegada_gps = DateTime.now();
        }
      });

      _mensaje("📍 GPS marcado: $texto_resuelto");
      return true;
    } catch (_) {
      if (!mounted) return false;
      _mensaje("No se pudo obtener la ubicación GPS", es_error: true);
      return false;
    } finally {
      if (mounted) setState(() => _capturando_gps_id = null);
    }
  }

  double _calcularSubtotal(List<_TramoTarifa> tramos) {
    return tramos.fold(0.0, (acc, t) => acc + t.monto);
  }

  String _formatearHora(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  void _alternarVueltaPersonalizada(bool activar) {
    setState(() {
      _vuelta_personalizada = activar;
      if (activar) {
        if (_salida_vuelta.controlador.text.trim().isEmpty) {
          _salida_vuelta.controlador.text = _llegada_ida.controlador.text.trim();
          _salida_vuelta.posicion_gps = _llegada_ida.posicion_gps;
          _salida_vuelta.confirmada = _llegada_ida.confirmada;
        }
        if (_llegada_vuelta.controlador.text.trim().isEmpty) {
          _llegada_vuelta.controlador.text = _salida_ida.controlador.text.trim();
          _llegada_vuelta.posicion_gps = _salida_ida.posicion_gps;
          _llegada_vuelta.confirmada = _salida_ida.confirmada;
        }
        if (_tramo_intermedio_vuelta_controlador.text.trim().isEmpty) {
          _tramo_intermedio_vuelta_controlador.text =
              _invertirTramoIntermedio(_tramo_intermedio_ida_controlador.text);
        }
        final subtotal_ida = _calcularSubtotal(_tramos_ida);
        if (_calcularSubtotal(_tramos_vuelta) <= 0 && subtotal_ida > 0) {
          for (final t in _tramos_vuelta) {
            t.dispose();
          }
          _tramos_vuelta.clear();
          for (final t in _tramos_ida) {
            _tramos_vuelta.add(
              _TramoTarifa(
                monto: t.monto,
                nombre: t.nombre,
                controlador_personalizado:
                    TextEditingController(text: t.monto.toStringAsFixed(2)),
              ),
            );
          }
        }
      }
    });
  }

  Future<void> _guardarRecorridoFinal() async {
    final origen = _salida_ida.controlador.text.trim();
    final destino = _llegada_ida.controlador.text.trim();

    if (origen.isEmpty) {
      _mensaje("Escribe el punto de salida (origen)", es_error: true);
      return;
    }

    if (destino.isEmpty) {
      _mensaje("Completa el punto de llegada (oficina/destino)", es_error: true);
      return;
    }

    if (origen.toLowerCase() == destino.toLowerCase()) {
      _mensaje(
        "El punto de salida y llegada no pueden ser la misma ubicación",
        es_error: true,
      );
      return;
    }

    if (_llegada_ida.posicion_gps == null) {
      _mensaje(
        "Marca el GPS en el punto de llegada (oficina/destino)",
        es_error: true,
      );
      return;
    }

    final total_ida = _calcularSubtotal(_tramos_ida);
    if (total_ida <= 0) {
      _mensaje("Selecciona al menos una tarifa para el recorrido", es_error: true);
      return;
    }

    final incluir_vuelta = !_esSoloIdaEfectivo;
    String origen_vuelta = destino;
    String destino_vuelta = origen;
    String intermedio_vuelta =
        _invertirTramoIntermedio(_tramo_intermedio_ida_controlador.text);
    double total_vuelta = total_ida;
    List<_TramoTarifa> tramos_vuelta_efectivos = _tramos_ida;

    if (incluir_vuelta && _vuelta_personalizada) {
      origen_vuelta = _salida_vuelta.controlador.text.trim();
      destino_vuelta = _llegada_vuelta.controlador.text.trim();
      intermedio_vuelta = _tramo_intermedio_vuelta_controlador.text.trim();
      total_vuelta = _calcularSubtotal(_tramos_vuelta);
      tramos_vuelta_efectivos = _tramos_vuelta;

      if (origen_vuelta.isEmpty || destino_vuelta.isEmpty) {
        _mensaje(
          "Completa salida y llegada de la vuelta personalizada",
          es_error: true,
        );
        return;
      }
      if (origen_vuelta.toLowerCase() == destino_vuelta.toLowerCase()) {
        _mensaje(
          "La salida y llegada de la vuelta no pueden ser la misma ubicación",
          es_error: true,
        );
        return;
      }
      if (total_vuelta <= 0) {
        _mensaje("Selecciona una tarifa para la vuelta", es_error: true);
        return;
      }
    }

    setState(() => _guardando = true);

    final fecha_str = FormatoPasajes.fechaApi(_fecha);
    final texto_apoyo = _apoyo_controlador.text.trim();
    final repositorio = ref.read(pasajes_repositorio_proveedor);

    if (_id_recorrido_ida_hoy != null) {
      await repositorio.eliminarRecorrido(_id_recorrido_ida_hoy!);
    }
    if (_id_recorrido_vuelta_hoy != null) {
      await repositorio.eliminarRecorrido(_id_recorrido_vuelta_hoy!);
    }

    final tramo_intermedio_ida = _tramo_intermedio_ida_controlador.text.trim();
    final calles_ida =
        tramo_intermedio_ida.isNotEmpty ? tramo_intermedio_ida : null;

    final medios_ida_set = _tramos_ida
        .map((t) => t.nombre ?? "")
        .where((n) => n.isNotEmpty)
        .toSet();
    final medios_ida =
        medios_ida_set.isNotEmpty ? medios_ida_set.join(" + ") : "";

    final detalle_ida_json = jsonEncode({
      "sentido": "ida",
      if (_hora_llegada_gps != null)
        "hora_llegada": _hora_llegada_gps!.toIso8601String(),
      "calles_paradas": [origen, destino],
      if (tramo_intermedio_ida.isNotEmpty)
        "tramo_intermedio": tramo_intermedio_ida,
      "tramos": _tramos_ida
          .map((t) => {"nombre": t.nombre ?? "", "monto": t.monto})
          .toList(),
    });

    final tipo_actividad_api = _tipo_actividad == 'Acciones de Servicio'
        ? 'acciones_servicio'
        : 'practicas';
    final apoyo_opcional = texto_apoyo.isNotEmpty ? texto_apoyo : null;

    final ida = await repositorio.agregarRecorrido(
      fecha: fecha_str,
      tramo: "ida",
      origen: origen,
      destino: destino,
      tarifa: total_ida,
      tipo_actividad: tipo_actividad_api,
      apoyo_realizado: apoyo_opcional,
      calles_declaradas: calles_ida,
      medio_transporte: medios_ida,
      detalle_tramos_json: detalle_ida_json,
      lat_origen: _salida_ida.posicion_gps?.latitude,
      lng_origen: _salida_ida.posicion_gps?.longitude,
      lat_destino: _llegada_ida.posicion_gps?.latitude,
      lng_destino: _llegada_ida.posicion_gps?.longitude,
    );

    if (!mounted) return;

    if (!ida.exito) {
      setState(() => _guardando = false);
      _mensaje(ida.error ?? "Error al registrar el recorrido", es_error: true);
      return;
    }

    if (incluir_vuelta && total_vuelta > 0) {
      final calles_vuelta =
          intermedio_vuelta.isNotEmpty ? intermedio_vuelta : null;
      final medios_vuelta_set = tramos_vuelta_efectivos
          .map((t) => t.nombre ?? "")
          .where((n) => n.isNotEmpty)
          .toSet();
      final medios_vuelta =
          medios_vuelta_set.isNotEmpty ? medios_vuelta_set.join(" + ") : "";

      final detalle_vuelta_json = jsonEncode({
        "sentido": "vuelta",
        "calles_paradas": [origen_vuelta, destino_vuelta],
        if (intermedio_vuelta.isNotEmpty)
          "tramo_intermedio": intermedio_vuelta,
        "tramos": tramos_vuelta_efectivos
            .map((t) => {"nombre": t.nombre ?? "", "monto": t.monto})
            .toList(),
      });

      final lat_origen_vuelta = _vuelta_personalizada
          ? (_salida_vuelta.posicion_gps?.latitude ??
              _llegada_ida.posicion_gps?.latitude)
          : _llegada_ida.posicion_gps?.latitude;
      final lng_origen_vuelta = _vuelta_personalizada
          ? (_salida_vuelta.posicion_gps?.longitude ??
              _llegada_ida.posicion_gps?.longitude)
          : _llegada_ida.posicion_gps?.longitude;
      final lat_destino_vuelta = _vuelta_personalizada
          ? (_llegada_vuelta.posicion_gps?.latitude ??
              _salida_ida.posicion_gps?.latitude)
          : _salida_ida.posicion_gps?.latitude;
      final lng_destino_vuelta = _vuelta_personalizada
          ? (_llegada_vuelta.posicion_gps?.longitude ??
              _salida_ida.posicion_gps?.longitude)
          : _salida_ida.posicion_gps?.longitude;

      final vuelta = await repositorio.agregarRecorrido(
        fecha: fecha_str,
        tramo: "vuelta",
        origen: origen_vuelta,
        destino: destino_vuelta,
        tarifa: total_vuelta,
        tipo_actividad: tipo_actividad_api,
        apoyo_realizado: apoyo_opcional,
        calles_declaradas: calles_vuelta,
        medio_transporte: medios_vuelta,
        detalle_tramos_json: detalle_vuelta_json,
        lat_origen: lat_origen_vuelta,
        lng_origen: lng_origen_vuelta,
        lat_destino: lat_destino_vuelta,
        lng_destino: lng_destino_vuelta,
      );

      if (!mounted) return;
      if (!vuelta.exito) {
        setState(() => _guardando = false);
        _mensaje(
          vuelta.error ?? "Error al registrar la vuelta",
          es_error: true,
        );
        return;
      }
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_CLAVE_ORIGEN, origen);
    await prefs.setString(_CLAVE_DESTINO, destino);

    ref.invalidate(solicitudes_pasajes_proveedor);

    if (!mounted) return;
    if (widget.es_pestana) {
      setState(() {
        _guardando = false;
        _formulario_inicializado_con_hoy = false;
      });
      _mensaje(
        (_id_recorrido_ida_hoy != null || _id_recorrido_vuelta_hoy != null)
            ? "✓ Recorrido de hoy actualizado correctamente"
            : "✓ Recorrido de hoy guardado correctamente",
      );
    } else {
      _mensaje("✓ Recorrido del día guardado correctamente");
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtotal_ida = _calcularSubtotal(_tramos_ida);
    final subtotal_vuelta = _esSoloIdaEfectivo
        ? 0.0
        : (_vuelta_personalizada
            ? _calcularSubtotal(_tramos_vuelta)
            : subtotal_ida);
    final total_dia = subtotal_ida + subtotal_vuelta;
    final devolucion_80 = total_dia * 0.8;

    final solicitudes_async = ref.watch(solicitudes_pasajes_proveedor);
    final solicitudes = solicitudes_async.asData?.value ?? [];
    final hoy = DateTime.now();

    RecorridoModelo? rec_ida_hoy;
    RecorridoModelo? rec_vuelta_hoy;

    for (final s in solicitudes) {
      for (final r in s.recorridos) {
        if (_esMismaFecha(r.fecha, hoy)) {
          if (r.tramo.toLowerCase() == 'ida') {
            rec_ida_hoy = r;
          } else if (r.tramo.toLowerCase() == 'vuelta') {
            rec_vuelta_hoy = r;
          }
        }
      }
    }

    if (widget.solo_hoy &&
        !_formulario_inicializado_con_hoy &&
        (rec_ida_hoy != null || rec_vuelta_hoy != null)) {
      _formulario_inicializado_con_hoy = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _cargarDatosDesdeRecorridosExistentes(rec_ida_hoy, rec_vuelta_hoy);
        }
      });
    }

    final bool ya_declarado_hoy = (rec_ida_hoy != null ||
        rec_vuelta_hoy != null ||
        _id_recorrido_ida_hoy != null);

    return Scaffold(
      backgroundColor: BumandColores.fondo,
      appBar: widget.es_pestana
          ? BarraSuperiorBumand(
              titulo: "Declarar pasajes",
              subtitulo: "Recorrido de hoy",
              alTocarLogo: () =>
                  ref.read(menu_principal_proveedor.notifier).mostrar(),
            )
          : AppBar(
              title: const Text(
                "Declarar recorrido",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              backgroundColor: Colors.white,
              elevation: 0,
              foregroundColor: BumandColores.NEGRO,
            ),
      body: Form(
        key: _clave_formulario,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.solo_hoy && ya_declarado_hoy)
              _construirTarjetaEstadoHoy(rec_ida_hoy, rec_vuelta_hoy)
            else
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: Color(0xFF10B981),
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        widget.solo_hoy
                            ? "Declaración activa para hoy"
                            : "Correo y datos confirmados",
                        style: const TextStyle(
                          color: Color(0xFF065F46),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),

            _construirMapaRutaRecorrido(),
            const SizedBox(height: 14),

            _construirSelectorTipoActividad(),
            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const RefrigeriosPantalla(),
                    ),
                  );
                },
                icon: const Icon(
                  Icons.restaurant_menu_rounded,
                  size: 19,
                  color: BumandColores.AZUL_DIACONIA,
                ),
                label: const Text(
                  "Refrigerios de Escuela de Líderes (Confirmar recojo / Rendir)",
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFF0F9FF),
                  side: const BorderSide(
                    color: BumandColores.AZUL_DIACONIA,
                    width: 1.3,
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            if (widget.solo_hoy)
              _construirTarjetaFechaHoy()
            else
              SeleccionadorFecha(
                fecha: _fecha,
                onCambiada: (v) => setState(() => _fecha = v),
                primeraFecha: DateTime(
                  DateTime.now().year,
                  DateTime.now().month - 2,
                  1,
                ),
                ultimaFecha: DateTime.now(),
                etiqueta: "Fecha del recorrido",
              ),
            const SizedBox(height: 14),

            _construirFormularioUnicoRuta(subtotal_ida, subtotal_vuelta),
            const SizedBox(height: 14),

            Row(
              children: const [
                Text(
                  "Apoyo realizado",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                SizedBox(width: 6),
                Text(
                  "(opcional)",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _apoyo_controlador,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: "Ej. Envío de reportes, control CAEDEC",
                prefixIcon: const Icon(
                  Icons.assignment_outlined,
                  color: BumandColores.AZUL_DIACONIA,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 16),

            _construirTarjetaCalculo(
              subtotal_ida,
              subtotal_vuelta,
              total_dia,
              devolucion_80,
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _guardando ? null : _guardarRecorridoFinal,
                style: ElevatedButton.styleFrom(
                  backgroundColor: BumandColores.amarilloRadiante,
                  foregroundColor: BumandColores.azulMarinoSecundario,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: _guardando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        (widget.solo_hoy && ya_declarado_hoy)
                            ? Icons.published_with_changes_rounded
                            : Icons.check_circle_outline,
                      ),
                label: Text(
                  widget.solo_hoy
                      ? (ya_declarado_hoy
                          ? "Actualizar recorrido de hoy"
                          : "Guardar recorrido de hoy")
                      : "Guardar recorrido del día",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _construirFormularioUnicoRuta(
    double subtotal_ida,
    double subtotal_vuelta,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: BumandColores.TURQUESA_DIACONIA,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "Ruta del viaje",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: BumandColores.azulMarinoSecundario,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  _esSoloIdaEfectivo ? "Solo ida" : "Ida y vuelta",
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                ),
              ),
            ],
          ),

          if (!_esSoloIdaRestringido) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: BumandColores.fondoPantalla,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _solo_ida_seleccionado = false),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: !_solo_ida_seleccionado
                              ? BumandColores.AZUL_DIACONIA
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "Ida y vuelta",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: !_solo_ida_seleccionado
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _solo_ida_seleccionado = true;
                        _vuelta_personalizada = false;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _solo_ida_seleccionado
                              ? BumandColores.AZUL_DIACONIA
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "Solo ida",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: _solo_ida_seleccionado
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          _construirCajaSalidaLibre(
            titulo: "1 · Salida / Origen (puedes escribirlo desde la oficina)",
            parada: _salida_ida,
            otro_extremo: _llegada_ida,
            identificador_gps: 'salida_ida',
            pista: "Ej: Av. Juan Pablo II, Villa Adela",
          ),

          _construirCampoTramoIntermedio(
            controlador: _tramo_intermedio_ida_controlador,
            titulo: "2 · Tramo intermedio / Transbordo (opcional, sin GPS)",
            pista: "Ej: Ceja, Av. 6 de Marzo",
          ),

          _construirCajaLlegadaGps(
            titulo: "3 · Llegada / Oficina (GPS requerido al llegar)",
            parada: _llegada_ida,
            otro_extremo: _salida_ida,
            identificador_gps: 'llegada_ida',
            pista: "Ej: Oficina Central Diaconía",
          ),

          const Divider(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "TARIFA DEL TRAMO (La Paz y El Alto)",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF475569),
                ),
              ),
              Text(
                "Bs ${subtotal_ida.toStringAsFixed(2)}",
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: BumandColores.AZUL_DIACONIA,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          for (int t = 0; t < _tramos_ida.length; t++)
            _construirSelectorTarifaTramo(_tramos_ida[t], () {
              if (_tramos_ida.length > 1) {
                setState(() {
                  _tramos_ida[t].dispose();
                  _tramos_ida.removeAt(t);
                });
              }
            }),

          TextButton.icon(
            onPressed: () {
              setState(() {
                final tarifa_inicial = _tarifas.firstWhere(
                  (t) => t["nombre"] != "Otro (escribir monto)...",
                  orElse: () => {
                    "nombre": "Otro (escribir monto)...",
                    "monto": 0.0,
                  },
                );
                final monto_ini = double.tryParse(
                      (tarifa_inicial["monto"] ??
                              tarifa_inicial["costo_bs"] ??
                              '0')
                          .toString(),
                    ) ??
                    0.0;
                _tramos_ida.add(
                  _TramoTarifa(
                    monto: monto_ini,
                    nombre: tarifa_inicial["nombre"] as String,
                    controlador_personalizado: TextEditingController(
                      text: monto_ini.toStringAsFixed(2),
                    ),
                  ),
                );
              });
            },
            icon: const Icon(Icons.add_road, size: 16),
            label: const Text("Agregar tramo de tarifa (transbordo)"),
            style: TextButton.styleFrom(
              foregroundColor: BumandColores.AZUL_DIACONIA,
            ),
          ),

          if (!_esSoloIdaEfectivo) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.swap_horiz_rounded,
                    size: 18,
                    color: BumandColores.AZUL_DIACONIA,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _vuelta_personalizada
                          ? "Vuelta personalizada activa (Bs ${subtotal_vuelta.toStringAsFixed(2)})"
                          : "La vuelta se registra automáticamente en sentido inverso (Bs ${subtotal_ida.toStringAsFixed(2)})",
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF334155),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        _alternarVueltaPersonalizada(!_vuelta_personalizada),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _vuelta_personalizada ? "Misma ruta" : "Otra ruta",
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: BumandColores.AZUL_DIACONIA,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_vuelta_personalizada) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Detalle de Vuelta (opcional si regresaste por otra ruta)",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF92400E),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _construirCajaSalidaLibre(
                      titulo: "Salida de vuelta",
                      parada: _salida_vuelta,
                      otro_extremo: _llegada_vuelta,
                      identificador_gps: 'salida_vuelta',
                      pista: "Ej: Oficina Central Diaconía",
                    ),
                    _construirCampoTramoIntermedio(
                      controlador: _tramo_intermedio_vuelta_controlador,
                      titulo: "Tramo intermedio de vuelta (opcional)",
                      pista: "Ej: Ceja",
                    ),
                    _construirCajaSalidaLibre(
                      titulo: "Llegada de vuelta",
                      parada: _llegada_vuelta,
                      otro_extremo: _salida_vuelta,
                      identificador_gps: 'llegada_vuelta',
                      pista: "Ej: Villa Adela, El Alto",
                    ),
                    const Text(
                      "Tarifa de la vuelta",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (int t = 0; t < _tramos_vuelta.length; t++)
                      _construirSelectorTarifaTramo(_tramos_vuelta[t], () {
                        if (_tramos_vuelta.length > 1) {
                          setState(() {
                            _tramos_vuelta[t].dispose();
                            _tramos_vuelta.removeAt(t);
                          });
                        }
                      }),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _construirCajaSalidaLibre({
    required String titulo,
    required _ParadaRuta parada,
    required _ParadaRuta otro_extremo,
    required String identificador_gps,
    required String pista,
  }) {
    final capturando = _capturando_gps_id == identificador_gps;
    final tiene_gps = parada.posicion_gps != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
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
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.azulMarinoSecundario,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: tiene_gps
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  tiene_gps ? "GPS opcional ✓" : "Sin GPS (libre)",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: tiene_gps
                        ? const Color(0xFF065F46)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CampoParadaTexto(
                  key: ObjectKey(parada.controlador),
                  controlador: parada.controlador,
                  pista: pista,
                  alCambiar: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _capturando_gps_id != null
                    ? null
                    : () => _capturarGpsParada(
                          identificador: identificador_gps,
                          parada: parada,
                          otro_extremo: otro_extremo,
                          es_llegada_principal: false,
                        ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (capturando)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: BumandColores.AZUL_DIACONIA,
                          ),
                        )
                      else
                        Icon(
                          Icons.my_location_rounded,
                          size: 15,
                          color: tiene_gps
                              ? const Color(0xFF16A34A)
                              : const Color(0xFF64748B),
                        ),
                      const SizedBox(width: 4),
                      const Text(
                        "GPS",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirCajaLlegadaGps({
    required String titulo,
    required _ParadaRuta parada,
    required _ParadaRuta otro_extremo,
    required String identificador_gps,
    required String pista,
  }) {
    final capturando = _capturando_gps_id == identificador_gps;
    final tiene_gps = parada.posicion_gps != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tiene_gps ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: tiene_gps
              ? const Color(0xFF10B981).withValues(alpha: 0.55)
              : const Color(0xFFF59E0B).withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.azulMarinoSecundario,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: tiene_gps
                      ? const Color(0xFF10B981)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  tiene_gps
                      ? (_hora_llegada_gps != null
                          ? "✓ GPS ${_formatearHora(_hora_llegada_gps!)}"
                          : "✓ GPS marcado")
                      : "GPS llegada",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: tiene_gps ? Colors.white : const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _CampoParadaTexto(
            key: ObjectKey(parada.controlador),
            controlador: parada.controlador,
            pista: pista,
            alCambiar: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _capturando_gps_id != null
                  ? null
                  : () => _capturarGpsParada(
                        identificador: identificador_gps,
                        parada: parada,
                        otro_extremo: otro_extremo,
                        es_llegada_principal: true,
                      ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: tiene_gps
                      ? Colors.white
                      : BumandColores.AZUL_DIACONIA,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: tiene_gps
                        ? const Color(0xFF10B981)
                        : BumandColores.AZUL_DIACONIA,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (capturando)
                      SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tiene_gps
                              ? BumandColores.AZUL_DIACONIA
                              : Colors.white,
                        ),
                      )
                    else
                      Icon(
                        Icons.location_on,
                        size: 16,
                        color: tiene_gps
                            ? const Color(0xFF16A34A)
                            : Colors.white,
                      ),
                    const SizedBox(width: 6),
                    Text(
                      tiene_gps
                          ? "✓ GPS de llegada marcado (toca para actualizar)"
                          : "Marcar llegada con GPS",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: tiene_gps
                            ? const Color(0xFF065F46)
                            : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaEstadoHoy(
    RecorridoModelo? ida_hoy,
    RecorridoModelo? vuelta_hoy,
  ) {
    final subtotal_registrado =
        (ida_hoy?.tarifa ?? 0.0) + (vuelta_hoy?.tarifa ?? 0.0);
    final devolucion_registrada = subtotal_registrado * 0.8;

    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF86EFAC)),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Color(0xFF16A34A),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Recorrido de hoy declarado",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF14532D),
                      ),
                    ),
                    Text(
                      "Disponible para editar sólo hoy · Puedes ajustar cualquier parada o tarifa",
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF15803D),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFDCFCE7)),
            ),
            child: Column(
              children: [
                if (ida_hoy != null)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          "Ida: ${ida_hoy.origen} → ${ida_hoy.destino}",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "Bs ${ida_hoy.tarifa.toStringAsFixed(2)}",
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: BumandColores.AZUL_DIACONIA,
                        ),
                      ),
                    ],
                  ),
                if (vuelta_hoy != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          "Vuelta: ${vuelta_hoy.origen} → ${vuelta_hoy.destino}",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "Bs ${vuelta_hoy.tarifa.toStringAsFixed(2)}",
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: BumandColores.AZUL_DIACONIA,
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 12, color: Color(0xFFE2E8F0)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Total guardado (Devolución 80%):",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      "Bs ${subtotal_registrado.toStringAsFixed(2)} (Bs ${devolucion_registrada.toStringAsFixed(2)})",
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaFechaHoy() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBAE6FD)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.calendar_today_rounded,
              color: BumandColores.AZUL_DIACONIA,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Recorrido de hoy: ${FormatoPasajes.fechaCompleta(_fecha)}",
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                const Row(
                  children: [
                    Icon(
                      Icons.lock_clock_outlined,
                      size: 13,
                      color: Color(0xFF0284C7),
                    ),
                    SizedBox(width: 4),
                    Text(
                      "Disponible para editar sólo hoy",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: const Text(
              "HOY",
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF065F46),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirSelectorTipoActividad() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Tipo de actividad",
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: TIPOS_ACTIVIDAD.map((opcion) {
              final seleccionado = _tipo_actividad == opcion;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _tipo_actividad = opcion;
                      if (_esSoloIdaRestringido) {
                        _vuelta_personalizada = false;
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: seleccionado
                          ? BumandColores.AZUL_DIACONIA
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      opcion,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            seleccionado ? FontWeight.bold : FontWeight.w500,
                        color: seleccionado
                            ? Colors.white
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        if (_esSoloIdaRestringido) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 16,
                  color: BumandColores.AZUL_DIACONIA,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Modalidad asignada por Administración: Solo Ida (80% del apoyo)",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: BumandColores.AZUL_DIACONIA,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _construirCampoTramoIntermedio({
    required TextEditingController controlador,
    required String titulo,
    required String pista,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: BumandColores.blancoPuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: BumandColores.azulCieloSuave.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.alt_route_rounded,
                size: 16,
                color: BumandColores.azulMarinoProfundo,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: BumandColores.azulMarinoSecundario,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controlador,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13.5),
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(
              hintText: pista,
              hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
              isDense: true,
              filled: true,
              fillColor: BumandColores.fondoPantalla,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: BumandColores.bordeNeutro),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: BumandColores.bordeNeutro),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: BumandColores.azulMarinoProfundo,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirSelectorTarifaTramo(
    _TramoTarifa tramo,
    VoidCallback alEliminar,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _tarifas.any((p) => p["nombre"] == tramo.nombre)
                        ? tramo.nombre
                        : null,
                    hint: Text(
                      tramo.nombre != null && tramo.nombre!.isNotEmpty
                          ? (tramo.nombre == "Otro (escribir monto)..."
                              ? "Otro (Bs ${tramo.monto.toStringAsFixed(2)})"
                              : tramo.nombre!)
                          : (_cargando_tarifas
                              ? "Cargando tarifas oficiales..."
                              : "Selecciona una tarifa..."),
                      style: const TextStyle(fontSize: 13),
                    ),
                    isExpanded: true,
                    items: [
                      ..._tarifas.map((p) {
                        final nombre = p["nombre"] as String;
                        final monto = double.tryParse(
                              (p["monto"] ?? p["costo_bs"] ?? '0').toString(),
                            ) ??
                            0.0;
                        final desc = (p["descripcion"] ?? "").toString().trim();
                        final etiqueta = nombre == "Otro (escribir monto)..."
                            ? nombre
                            : (desc.isNotEmpty && !nombre.contains(desc)
                                ? "Bs ${monto.toStringAsFixed(2)} — $nombre · $desc"
                                : "Bs ${monto.toStringAsFixed(2)} — $nombre");
                        return DropdownMenuItem<String>(
                          value: nombre,
                          child: Text(
                            etiqueta,
                            style: const TextStyle(fontSize: 12.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ],
                    onChanged: (nuevoNombre) {
                      if (nuevoNombre != null) {
                        final item = _tarifas.firstWhere(
                          (p) => p["nombre"] == nuevoNombre,
                          orElse: () => {"nombre": nuevoNombre, "monto": 0.0},
                        );
                        final monto = double.tryParse(
                              (item["monto"] ?? item["costo_bs"] ?? '0')
                                  .toString(),
                            ) ??
                            0.0;
                        setState(() {
                          tramo.nombre = nuevoNombre;
                          if (nuevoNombre != "Otro (escribir monto)...") {
                            tramo.monto = monto;
                            tramo.controlador_personalizado.text =
                                monto.toStringAsFixed(2);
                          }
                        });
                      }
                    },
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: alEliminar,
              ),
            ],
          ),
          if (tramo.nombre == "Otro (escribir monto)...") ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  "Bs ",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: tramo.controlador_personalizado,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      hintText: "0.00",
                    ),
                    onChanged: (val) {
                      final n = double.tryParse(val.replaceAll(',', '.')) ?? 0.0;
                      setState(() {
                        tramo.monto = n;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    "Ingresa el monto del tramo",
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirTarjetaCalculo(
    double subtotal_ida,
    double subtotal_vuelta,
    double total_dia,
    double devolucion_80,
  ) {
    return Container(
      width: double.infinity,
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
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: BumandColores.AZUL_DIACONIA.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Monto total del pasaje",
                style: TextStyle(
                  color: Color(0xFFBEE3F8),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                _esSoloIdaEfectivo
                    ? "Solo ida: Bs ${subtotal_ida.toStringAsFixed(2)}"
                    : "Ida Bs ${subtotal_ida.toStringAsFixed(2)} + Vuelta Bs ${subtotal_vuelta.toStringAsFixed(2)}",
                style: const TextStyle(
                  color: Color(0xFFBEE3F8),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Text(
            "Bs ${total_dia.toStringAsFixed(2)}",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Divider(height: 18, color: Colors.white24),
          const Text(
            "Devolución del 80%",
            style: TextStyle(
              color: Color(0xFFBEE3F8),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            "Bs ${devolucion_80.toStringAsFixed(2)}",
            style: const TextStyle(
              color: BumandColores.NARANJA,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirMapaRutaRecorrido() {
    final intermedio_txt = _tramo_intermedio_ida_controlador.text.trim();
    final origen_crudo = _salida_ida.controlador.text.trim();
    final destino_crudo = _llegada_ida.controlador.text.trim();
    final nombres_paradas = <String>[
      if (origen_crudo.isNotEmpty) origen_crudo,
      if (intermedio_txt.isNotEmpty) intermedio_txt,
      if (destino_crudo.isNotEmpty) destino_crudo,
    ];
    final origen_txt =
        origen_crudo.isNotEmpty ? origen_crudo : "Salida por definir";
    final destino_txt =
        destino_crudo.isNotEmpty ? destino_crudo : "Oficina / Llegada";
    final medios_txt = _tramos_ida
        .map((t) => t.nombre ?? "")
        .where((n) => n.isNotEmpty)
        .toSet()
        .join(" + ");
    final tiene_gps_llegada = _llegada_ida.posicion_gps != null;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            BumandColores.AZUL_DIACONIA,
            BumandColores.azulMarinoSecundario,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: BumandColores.azulMarinoSecundario.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.map_outlined,
                      color: Color(0xFF38BDF8),
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _esSoloIdaEfectivo
                        ? "Mapa de Ruta · Solo Ida"
                        : "Mapa de Ruta · Ida y Vuelta",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (tiene_gps_llegada
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B))
                      .withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (tiene_gps_llegada
                            ? const Color(0xFF34D399)
                            : const Color(0xFFFBBF24))
                        .withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  tiene_gps_llegada ? "GPS llegada ✓" : "GPS en llegada",
                  style: TextStyle(
                    color: tiene_gps_llegada
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFFFDE68A),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 112,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: CustomPaint(
                painter: _PintorMapaTrayecto(
                  paradas: nombres_paradas.isEmpty
                      ? ["Salida", "Oficina / Llegada"]
                      : nombres_paradas,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.trip_origin,
                size: 13,
                color: Color(0xFF38BDF8),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  "$origen_txt  →  $destino_txt",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                medios_txt.isNotEmpty ? medios_txt : "Sin medio",
                style: const TextStyle(
                  color: Color(0xFFFBBF24),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PintorMapaTrayecto extends CustomPainter {
  final List<String> paradas;

  _PintorMapaTrayecto({required this.paradas});

  @override
  void paint(Canvas canvas, Size size) {
    final fondo_paint = Paint()..color = BumandColores.azulMarinoSecundario;
    canvas.drawRect(Offset.zero & size, fondo_paint);

    final grilla_paint = Paint()
      ..color = const Color(0xFF1E3A5F).withValues(alpha: 0.55)
      ..strokeWidth = 1;

    const paso_grilla = 24.0;
    for (double x = 0; x < size.width; x += paso_grilla) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grilla_paint);
    }
    for (double y = 0; y < size.height; y += paso_grilla) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grilla_paint);
    }

    final avenida_paint = Paint()
      ..color = const Color(0xFF334155).withValues(alpha: 0.7)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    final via_path = Path()
      ..moveTo(0, size.height * 0.75)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.25,
        size.width,
        size.height * 0.45,
      );
    canvas.drawPath(via_path, avenida_paint);

    final total = paradas.length < 2 ? 2 : paradas.length;
    final puntos = <Offset>[];
    const margen_x = 34.0;
    final ancho_util = (size.width - margen_x * 2).clamp(40.0, size.width);

    for (int i = 0; i < total; i++) {
      final t = total == 1 ? 0.5 : i / (total - 1);
      final x = margen_x + ancho_util * t;
      final variacion_y = (i.isEven ? 0.62 : 0.36);
      final y = size.height * variacion_y;
      puntos.add(Offset(x, y));
    }

    final ruta_sombra = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.28)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final ruta_paint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path_ruta = Path()..moveTo(puntos.first.dx, puntos.first.dy);
    for (int i = 1; i < puntos.length; i++) {
      final prev = puntos[i - 1];
      final curr = puntos[i];
      final ctrl_x = (prev.dx + curr.dx) / 2;
      path_ruta.cubicTo(ctrl_x, prev.dy, ctrl_x, curr.dy, curr.dx, curr.dy);
    }
    canvas.drawPath(path_ruta, ruta_sombra);
    canvas.drawPath(path_ruta, ruta_paint);

    for (int i = 0; i < puntos.length; i++) {
      final p = puntos[i];
      final es_extremo = i == 0 || i == puntos.length - 1;
      final color_nodo = i == 0
          ? const Color(0xFF38BDF8)
          : (i == puntos.length - 1
              ? const Color(0xFF10B981)
              : const Color(0xFFFBBF24));

      canvas.drawCircle(
        p,
        es_extremo ? 9 : 6,
        Paint()..color = color_nodo.withValues(alpha: 0.28),
      );
      canvas.drawCircle(
        p,
        es_extremo ? 5.5 : 4,
        Paint()..color = color_nodo,
      );
      canvas.drawCircle(
        p,
        2,
        Paint()..color = Colors.white,
      );

      final texto_parada = i < paradas.length ? paradas[i] : "Parada ${i + 1}";
      final etiqueta_corta = texto_parada.length > 16
          ? "${texto_parada.substring(0, 15)}…"
          : texto_parada;

      final tp = TextPainter(
        text: TextSpan(
          text: etiqueta_corta,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final dy_texto = (i.isEven) ? p.dy + 10 : p.dy - 22;
      final dx_texto =
          (p.dx - tp.width / 2).clamp(6.0, size.width - tp.width - 6.0);

      final rect_etiqueta = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          dx_texto - 4,
          dy_texto - 2,
          tp.width + 8,
          tp.height + 4,
        ),
        const Radius.circular(5),
      );
      canvas.drawRRect(
        rect_etiqueta,
        Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.85),
      );
      tp.paint(canvas, Offset(dx_texto, dy_texto));
    }
  }

  @override
  bool shouldRepaint(covariant _PintorMapaTrayecto oldDelegate) {
    return oldDelegate.paradas.join('|') != paradas.join('|');
  }
}

class _CampoParadaTexto extends StatelessWidget {
  final TextEditingController controlador;
  final String pista;
  final ValueChanged<String>? alCambiar;

  const _CampoParadaTexto({
    super.key,
    required this.controlador,
    required this.pista,
    this.alCambiar,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controlador,
      onChanged: alCambiar,
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        hintText: pista,
        hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: BumandColores.AZUL_DIACONIA,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}

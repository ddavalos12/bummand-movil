import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../nucleo/constantes/api-constantes.dart';
import '../nucleo/tema/colores.dart';
import '../nucleo/utilidades/descargador_archivo.dart';
import 'cargando-skeleton.dart';

enum TipoArchivoVisor {
  imagen,
  pdf,
  otro,
}

class VisorArchivoEstandarModal extends StatefulWidget {
  final String url;
  final String? nombre_archivo;
  final String? titulo;
  final String? subtitulo;
  final http.Client? cliente_http;
  final Future<String?> Function()? obtener_token;
  final Future<String?> Function(List<int> bytes, String nombre_archivo)?
      guardar_archivo;

  const VisorArchivoEstandarModal({
    super.key,
    required this.url,
    this.nombre_archivo,
    this.titulo,
    this.subtitulo,
    this.cliente_http,
    this.obtener_token,
    this.guardar_archivo,
  });

  static Future<void> mostrar(
    BuildContext context, {
    required String url,
    String? nombre_archivo,
    String? titulo,
    String? subtitulo,
    http.Client? cliente_http,
    Future<String?> Function()? obtener_token,
    Future<String?> Function(List<int> bytes, String nombre_archivo)?
        guardar_archivo,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VisorArchivoEstandarModal(
        url: url,
        nombre_archivo: nombre_archivo,
        titulo: titulo,
        subtitulo: subtitulo,
        cliente_http: cliente_http,
        obtener_token: obtener_token,
        guardar_archivo: guardar_archivo,
      ),
    );
  }

  static String resolverUrlArchivo(String url_cruda) {
    final limpia = url_cruda.trim();
    if (limpia.isEmpty) return '';
    if (limpia.startsWith('http://') || limpia.startsWith('https://')) {
      return limpia;
    }
    if (limpia.startsWith('/')) {
      return '${ApiConstantes.RUTA_BASE}$limpia';
    }
    return '${ApiConstantes.RUTA_BASE}/$limpia';
  }

  static bool requiereAutorizacion(String url_completa) {
    final limpia = url_completa.trim();
    if (limpia.isEmpty) return false;
    final uri_archivo = Uri.tryParse(limpia);
    final uri_base = Uri.tryParse(ApiConstantes.RUTA_BASE);
    if (uri_archivo == null || uri_base == null) return false;
    if (!uri_archivo.hasScheme) return true;
    return uri_archivo.scheme == uri_base.scheme &&
        uri_archivo.host.toLowerCase() == uri_base.host.toLowerCase() &&
        uri_archivo.port == uri_base.port;
  }

  static String extraerNombreArchivo(String url, {String? nombre_archivo}) {
    if (nombre_archivo != null && nombre_archivo.trim().isNotEmpty) {
      return nombre_archivo.trim();
    }
    final sin_consulta = url.trim().split('?').first.split('#').first;
    final segmentos = sin_consulta.split('/');
    if (segmentos.isNotEmpty && segmentos.last.trim().isNotEmpty) {
      return Uri.decodeComponent(segmentos.last.trim());
    }
    return 'documento';
  }

  static String formatearTamanoBytes(int cantidad_bytes) {
    if (cantidad_bytes < 1024) {
      return '$cantidad_bytes B';
    }
    if (cantidad_bytes < 1024 * 1024) {
      return '${(cantidad_bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(cantidad_bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static bool esPdfValido(List<int> bytes) {
    if (bytes.length < 5) return false;
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D;
  }

  static bool esImagenValida(List<int> bytes) {
    if (bytes.length < 4) return false;
    final es_png = bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    if (es_png) return true;

    final es_jpeg = bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
    if (es_jpeg) return true;

    final es_gif = bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38;
    if (es_gif) return true;

    final es_webp = bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;
    return es_webp;
  }

  static TipoArchivoVisor detectarTipoArchivo({
    required String url,
    String? nombre_archivo,
    String? tipo_contenido,
    List<int>? bytes,
  }) {
    if (bytes != null && bytes.isNotEmpty) {
      if (esPdfValido(bytes)) return TipoArchivoVisor.pdf;
      if (esImagenValida(bytes)) return TipoArchivoVisor.imagen;
    }

    final mime = (tipo_contenido ?? '').toLowerCase();
    if (mime.startsWith('image/')) {
      return TipoArchivoVisor.imagen;
    }
    if (mime.contains('application/pdf')) {
      return TipoArchivoVisor.pdf;
    }

    final candidatos = <String>[
      ?nombre_archivo,
      url,
    ];
    for (final candidato in candidatos) {
      final limpio = candidato.trim().split('?').first.split('#').first.toLowerCase();
      if (limpio.endsWith('.jpg') ||
          limpio.endsWith('.jpeg') ||
          limpio.endsWith('.png') ||
          limpio.endsWith('.webp') ||
          limpio.endsWith('.gif')) {
        return TipoArchivoVisor.imagen;
      }
      if (limpio.endsWith('.pdf')) {
        return TipoArchivoVisor.pdf;
      }
    }

    return TipoArchivoVisor.otro;
  }

  static String? detectarErrorRespuesta({
    required int codigo_estado,
    required List<int> bytes,
    String? tipo_contenido,
    TipoArchivoVisor? tipo_esperado,
  }) {
    final mime = (tipo_contenido ?? '').toLowerCase();
    final json_error = _intentarLeerJsonError(bytes, mime);

    if (codigo_estado == 404) {
      if (json_error != null) return json_error;
      return 'El archivo solicitado no se encuentra disponible en el servidor.';
    }
    if (codigo_estado == 401 || codigo_estado == 403) {
      return 'No tienes autorización para visualizar este archivo o tu sesión expiró.';
    }
    if (codigo_estado < 200 || codigo_estado >= 300) {
      if (json_error != null) return json_error;
      return 'No se pudo obtener el archivo en este momento. Intenta nuevamente.';
    }

    if (bytes.isEmpty) {
      return 'El archivo descargado está vacío o dañado.';
    }

    if (json_error != null) {
      return json_error;
    }

    if (mime.contains('text/html') &&
        (tipo_esperado == TipoArchivoVisor.pdf ||
            tipo_esperado == TipoArchivoVisor.imagen)) {
      return 'El servidor devolvió una página inesperada en lugar del documento.';
    }

    if (tipo_esperado == TipoArchivoVisor.pdf && !esPdfValido(bytes)) {
      return 'El archivo recibido no corresponde a un documento PDF válido.';
    }

    if (tipo_esperado == TipoArchivoVisor.imagen && !esImagenValida(bytes)) {
      return 'La imagen recibida está dañada o tiene un formato no compatible.';
    }

    return null;
  }

  static String? _intentarLeerJsonError(List<int> bytes, String mime) {
    if (bytes.isEmpty) return null;
    final parece_json = mime.contains('application/json') || bytes.first == 0x7B;
    if (!parece_json) return null;

    try {
      final texto = utf8.decode(bytes, allowMalformed: true).trim();
      if (!texto.startsWith('{')) return null;
      final decodificado = jsonDecode(texto);
      if (decodificado is! Map) return null;

      final mapa = Map<String, dynamic>.from(decodificado);
      final codigo = (mapa['codigo'] ?? mapa['code'] ?? '').toString().toUpperCase();
      if (codigo == 'ERR-9002' || texto.toUpperCase().contains('ERR-9002')) {
        return 'El archivo ya no está disponible o fue movido del almacenamiento.';
      }

      final tiene_indicador_error = mapa.containsKey('error') ||
          mapa.containsKey('codigo') ||
          mapa.containsKey('statusCode') ||
          mapa['exito'] == false;
      if (!tiene_indicador_error) return null;

      final mensaje = (mapa['mensaje'] ?? mapa['message'] ?? '').toString().trim();
      if (mensaje.isNotEmpty &&
          mensaje.length <= 160 &&
          !mensaje.toLowerCase().contains('exception') &&
          !mensaje.toLowerCase().contains('stack')) {
        return mensaje;
      }
      return 'El archivo no se pudo cargar desde el servidor.';
    } catch (_) {
      return null;
    }
  }

  @override
  State<VisorArchivoEstandarModal> createState() =>
      _VisorArchivoEstandarModalState();
}

class _VisorArchivoEstandarModalState extends State<VisorArchivoEstandarModal> {
  bool _cargando = true;
  bool _guardando = false;
  Uint8List? _bytes_archivo;
  TipoArchivoVisor _tipo_archivo = TipoArchivoVisor.otro;
  String? _tipo_contenido;
  String? _mensaje_error;
  String? _aviso_accion;
  bool _es_error_aviso = false;

  late final String _url_resuelta;
  late final String _nombre_visible;

  @override
  void initState() {
    super.initState();
    _url_resuelta = VisorArchivoEstandarModal.resolverUrlArchivo(widget.url);
    _nombre_visible = VisorArchivoEstandarModal.extraerNombreArchivo(
      _url_resuelta,
      nombre_archivo: widget.nombre_archivo,
    );
    _cargarArchivo();
  }

  Future<String?> _resolverToken() async {
    if (widget.obtener_token != null) {
      return widget.obtener_token!();
    }
    try {
      final preferencias = await SharedPreferences.getInstance();
      return preferencias.getString('token');
    } catch (_) {
      return null;
    }
  }

  Future<void> _cargarArchivo() async {
    setState(() {
      _cargando = true;
      _mensaje_error = null;
      _aviso_accion = null;
      _es_error_aviso = false;
    });

    if (_url_resuelta.isEmpty) {
      setState(() {
        _cargando = false;
        _mensaje_error = 'No se encontró una dirección válida para este archivo.';
      });
      return;
    }

    final cliente = widget.cliente_http ?? http.Client();
    final debe_cerrar_cliente = widget.cliente_http == null;

    try {
      final cabeceras = <String, String>{};
      if (VisorArchivoEstandarModal.requiereAutorizacion(_url_resuelta)) {
        final token = await _resolverToken();
        if (token != null && token.trim().isNotEmpty) {
          cabeceras['Authorization'] = 'Bearer ${token.trim()}';
        }
      }

      final respuesta = await cliente
          .get(Uri.parse(_url_resuelta), headers: cabeceras)
          .timeout(const Duration(seconds: 20));

      if (!mounted) return;

      final tipo_contenido = respuesta.headers['content-type'];
      final tipo_esperado = VisorArchivoEstandarModal.detectarTipoArchivo(
        url: _url_resuelta,
        nombre_archivo: _nombre_visible,
        tipo_contenido: tipo_contenido,
      );

      final error_detectado = VisorArchivoEstandarModal.detectarErrorRespuesta(
        codigo_estado: respuesta.statusCode,
        bytes: respuesta.bodyBytes,
        tipo_contenido: tipo_contenido,
        tipo_esperado: tipo_esperado,
      );

      if (error_detectado != null) {
        setState(() {
          _cargando = false;
          _bytes_archivo = null;
          _mensaje_error = error_detectado;
        });
        return;
      }

      final tipo_final = VisorArchivoEstandarModal.detectarTipoArchivo(
        url: _url_resuelta,
        nombre_archivo: _nombre_visible,
        tipo_contenido: tipo_contenido,
        bytes: respuesta.bodyBytes,
      );

      setState(() {
        _cargando = false;
        _bytes_archivo = Uint8List.fromList(respuesta.bodyBytes);
        _tipo_contenido = tipo_contenido;
        _tipo_archivo = tipo_final;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _bytes_archivo = null;
        _mensaje_error =
            'No se pudo conectar con el servidor para cargar el archivo. Verifica tu conexión e intenta nuevamente.';
      });
    } finally {
      if (debe_cerrar_cliente) {
        cliente.close();
      }
    }
  }

  Future<void> _guardarCopiaLocal() async {
    final bytes = _bytes_archivo;
    if (bytes == null || bytes.isEmpty || _guardando) return;

    setState(() {
      _guardando = true;
      _aviso_accion = null;
      _es_error_aviso = false;
    });

    try {
      final funcion_guardar = widget.guardar_archivo ?? guardarBytesPdfConRuta;
      final ruta_guardada = await funcion_guardar(bytes, _nombre_visible);
      if (!mounted) return;
      setState(() {
        _guardando = false;
        if (ruta_guardada != null && ruta_guardada.isNotEmpty) {
          _es_error_aviso = false;
          _aviso_accion = 'Copia guardada en: $ruta_guardada';
        } else {
          _es_error_aviso = true;
          _aviso_accion =
              'No se pudo guardar la copia en el dispositivo. Puedes copiar el enlace del documento.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _es_error_aviso = true;
        _aviso_accion =
            'Ocurrió un problema al guardar la copia local del documento.';
      });
    }
  }

  Future<void> _copiarEnlace() async {
    await Clipboard.setData(ClipboardData(text: _url_resuelta));
    if (!mounted) return;
    setState(() {
      _es_error_aviso = false;
      _aviso_accion = 'Enlace del archivo copiado al portapapeles.';
    });
  }

  IconData _iconoPorTipo() {
    switch (_tipo_archivo) {
      case TipoArchivoVisor.imagen:
        return Icons.image_rounded;
      case TipoArchivoVisor.pdf:
        return Icons.picture_as_pdf_rounded;
      case TipoArchivoVisor.otro:
        return Icons.insert_drive_file_rounded;
    }
  }

  Color _colorPorTipo() {
    switch (_tipo_archivo) {
      case TipoArchivoVisor.imagen:
        return BumandColores.azulCieloSuave;
      case TipoArchivoVisor.pdf:
        return const Color(0xFFDC2626);
      case TipoArchivoVisor.otro:
        return BumandColores.azulMarinoProfundo;
    }
  }

  String _etiquetaTipo() {
    switch (_tipo_archivo) {
      case TipoArchivoVisor.imagen:
        return 'Imagen';
      case TipoArchivoVisor.pdf:
        return 'Documento PDF';
      case TipoArchivoVisor.otro:
        return 'Archivo adjunto';
    }
  }

  @override
  Widget build(BuildContext context) {
    final altura_maxima = MediaQuery.of(context).size.height * 0.92;
    final padding_inferior = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      height: altura_maxima,
      decoration: const BoxDecoration(
        color: BumandColores.blancoPuro,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: BumandColores.bordeNeutro,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          _construirCabecera(context),
          const Divider(height: 1, color: BumandColores.bordeNeutro),
          Expanded(
            child: _cargando
                ? _construirSkeletonCarga()
                : (_mensaje_error != null
                    ? _construirVistaError()
                    : _construirContenidoArchivo()),
          ),
          if (_aviso_accion != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _es_error_aviso
                      ? const Color(0xFFFEF2F2)
                      : const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _es_error_aviso
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFF86EFAC),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _es_error_aviso
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: _es_error_aviso
                          ? const Color(0xFFDC2626)
                          : const Color(0xFF047857),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _aviso_accion!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _es_error_aviso
                              ? const Color(0xFF991B1B)
                              : const Color(0xFF065F46),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SizedBox(height: padding_inferior + 12),
        ],
      ),
    );
  }

  Widget _construirCabecera(BuildContext context) {
    final titulo_visible = (widget.titulo != null && widget.titulo!.trim().isNotEmpty)
        ? widget.titulo!.trim()
        : 'Visualizador de Archivo';
    final color_icono = _cargando
        ? BumandColores.azulMarinoProfundo
        : _colorPorTipo();

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color_icono.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              _cargando ? Icons.description_outlined : _iconoPorTipo(),
              color: color_icono,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo_visible,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: BumandColores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.subtitulo?.trim().isNotEmpty == true
                      ? widget.subtitulo!.trim()
                      : _nombre_visible,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: BumandColores.textoSecundario,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cerrar visualizador',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.close_rounded,
              color: BumandColores.textoSecundario,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirSkeletonCarga() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: BumandColores.fondoPantalla,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: BumandColores.bordeNeutro),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CargandoSkeleton.tarjeta(
                  alto: 260,
                  radio_borde: BorderRadius.circular(16),
                  margen: const EdgeInsets.only(bottom: 16),
                ),
                Row(
                  children: [
                    CargandoSkeleton(
                      ancho: 92,
                      alto: 24,
                      radio_borde: BorderRadius.circular(999),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: CargandoSkeleton.linea(alto: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CargandoSkeleton.linea(ancho: 190, alto: 12),
                const SizedBox(height: 18),
                CargandoSkeleton(
                  ancho: double.infinity,
                  alto: 46,
                  radio_borde: BorderRadius.circular(14),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'Cargando y verificando documento...',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: BumandColores.textoSecundario,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirVistaError() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFFECACA)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  color: Color(0xFFDC2626),
                  size: 32,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'No se pudo visualizar el archivo',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF991B1B),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _mensaje_error ??
                    'Ocurrió un problema inesperado al abrir el documento.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF7F1D1D),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _cargarArchivo,
                style: ElevatedButton.styleFrom(
                  backgroundColor: BumandColores.azulMarinoProfundo,
                  foregroundColor: BumandColores.blancoPuro,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  'Reintentar',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirContenidoArchivo() {
    final bytes = _bytes_archivo;
    if (bytes == null) {
      return _construirVistaError();
    }

    if (_tipo_archivo == TipoArchivoVisor.imagen) {
      return _construirVistaImagen(bytes);
    }
    return _construirVistaFichaDocumento(bytes);
  }

  Widget _construirVistaImagen(Uint8List bytes) {
    final tamano_legible =
        VisorArchivoEstandarModal.formatearTamanoBytes(bytes.length);

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: BumandColores.fondoPantalla,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: BumandColores.bordeNeutro),
              ),
              clipBehavior: Clip.antiAlias,
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.5,
                child: Center(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.broken_image_outlined,
                            size: 40,
                            color: BumandColores.textoSecundario,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'No se pudo renderizar esta imagen.',
                            style: TextStyle(
                              fontSize: 13,
                              color: BumandColores.textoSecundario,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BumandColores.fondoPantalla,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: BumandColores.bordeNeutro),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _construirChipMetadato(
                      etiqueta: 'Imagen',
                      color: BumandColores.azulCieloSuave,
                    ),
                    const SizedBox(width: 8),
                    _construirChipMetadato(
                      etiqueta: tamano_legible,
                      color: BumandColores.azulMarinoProfundo,
                    ),
                    const Spacer(),
                    const Text(
                      'Pellizca para ampliar',
                      style: TextStyle(
                        fontSize: 11,
                        color: BumandColores.textoSecundario,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _guardando ? null : _guardarCopiaLocal,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BumandColores.azulMarinoProfundo,
                          foregroundColor: BumandColores.blancoPuro,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _guardando
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: BumandColores.blancoPuro,
                                ),
                              )
                            : const Icon(Icons.save_alt_rounded, size: 18),
                        label: Text(
                          _guardando ? 'Guardando...' : 'Guardar copia',
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _copiarEnlace,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: BumandColores.azulMarinoSecundario,
                        side: const BorderSide(color: BumandColores.bordeNeutro),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text(
                        'Enlace',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirVistaFichaDocumento(Uint8List bytes) {
    final tamano_legible =
        VisorArchivoEstandarModal.formatearTamanoBytes(bytes.length);
    final es_pdf = _tipo_archivo == TipoArchivoVisor.pdf;
    final color_acento = _colorPorTipo();
    final tipo_mime_visible = (_tipo_contenido != null &&
            _tipo_contenido!.trim().isNotEmpty)
        ? _tipo_contenido!.split(';').first.trim()
        : (es_pdf ? 'application/pdf' : 'application/octet-stream');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: BumandColores.fondoPantalla,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: BumandColores.bordeNeutro),
            ),
            child: Column(
              children: [
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: color_acento.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(
                    _iconoPorTipo(),
                    size: 42,
                    color: color_acento,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: Color(0xFF15803D),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        es_pdf ? 'PDF verificado ✓' : 'Archivo verificado ✓',
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _nombre_visible,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: BumandColores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _construirChipMetadato(
                      etiqueta: _etiquetaTipo(),
                      color: color_acento,
                    ),
                    _construirChipMetadato(
                      etiqueta: tamano_legible,
                      color: BumandColores.azulMarinoProfundo,
                    ),
                    _construirChipMetadato(
                      etiqueta: tipo_mime_visible,
                      color: BumandColores.azulPetroleo,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  es_pdf
                      ? 'El documento PDF se validó correctamente. Guarda una copia en tu dispositivo para abrirlo con tu lector de PDF preferido.'
                      : 'El archivo se validó correctamente. Guarda una copia en tu dispositivo para consultarlo.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: BumandColores.textoSecundario,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _guardando ? null : _guardarCopiaLocal,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BumandColores.azulMarinoProfundo,
                      foregroundColor: BumandColores.blancoPuro,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _guardando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: BumandColores.blancoPuro,
                            ),
                          )
                        : const Icon(Icons.save_alt_rounded, size: 19),
                    label: Text(
                      _guardando
                          ? 'Guardando copia...'
                          : 'Guardar copia en dispositivo',
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _copiarEnlace,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BumandColores.azulMarinoSecundario,
                      side: const BorderSide(color: BumandColores.bordeNeutro),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text(
                      'Copiar enlace del documento',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirChipMetadato({
    required String etiqueta,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        etiqueta,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'descargador_archivo_modelo.dart';

const MethodChannel _canal_descargas_android = MethodChannel(
  'bo.bumand/descargas',
);

@visibleForTesting
bool? depurar_forzar_android_descargas;

bool _debeUsarCanalAndroid() {
  if (depurar_forzar_android_descargas != null) {
    return depurar_forzar_android_descargas!;
  }
  return !kIsWeb && Platform.isAndroid;
}

String _sanitizarNombreArchivo(String nombre_archivo) {
  final limpio = nombre_archivo.trim().replaceAll(
    RegExp(r'[^a-zA-Z0-9._-]'),
    '_',
  );
  return limpio.isEmpty ? 'documento.pdf' : limpio;
}

Future<ResultadoDescargaArchivo> guardarArchivoEnDescargas(
  List<int> bytes,
  String nombre_archivo, {
  String? mime_type,
}) async {
  final nombre_seguro = _sanitizarNombreArchivo(nombre_archivo);
  final tipo_mime = (mime_type != null && mime_type.trim().isNotEmpty)
      ? mime_type.trim()
      : inferirMimeTypePorNombre(nombre_seguro);

  if (bytes.isEmpty) {
    return ResultadoDescargaArchivo(
      exito: false,
      nombre_archivo: nombre_seguro,
      mime_type: tipo_mime,
      error: 'El archivo descargado está vacío.',
    );
  }

  if (_debeUsarCanalAndroid()) {
    try {
      final respuesta = await _canal_descargas_android
          .invokeMethod<dynamic>('guardarEnDescargas', {
            'bytes': Uint8List.fromList(bytes),
            'nombre_archivo': nombre_seguro,
            'mime_type': tipo_mime,
          });

      if (respuesta is Map) {
        final mapa = Map<String, dynamic>.from(respuesta);
        final exito = mapa['exito'] == true;
        final uri = mapa['uri']?.toString();
        final ruta_visible = mapa['ruta_visible']?.toString();
        if (exito && uri != null && uri.isNotEmpty) {
          return ResultadoDescargaArchivo(
            exito: true,
            uri: uri,
            ruta_visible: (ruta_visible != null && ruta_visible.isNotEmpty)
                ? ruta_visible
                : 'Descargas/BUMAND/$nombre_seguro',
            nombre_archivo: nombre_seguro,
            mime_type: tipo_mime,
          );
        }
        return ResultadoDescargaArchivo(
          exito: false,
          nombre_archivo: nombre_seguro,
          mime_type: tipo_mime,
          error: mapa['error']?.toString() ??
              'No se pudo guardar el archivo en Descargas/BUMAND.',
        );
      }

      return ResultadoDescargaArchivo(
        exito: false,
        nombre_archivo: nombre_seguro,
        mime_type: tipo_mime,
        error: 'Respuesta inválida del sistema al guardar en Descargas/BUMAND.',
      );
    } on MissingPluginException {
      return ResultadoDescargaArchivo(
        exito: false,
        nombre_archivo: nombre_seguro,
        mime_type: tipo_mime,
        error: 'El canal nativo de descargas no está disponible en este entorno.',
      );
    } on PlatformException catch (e) {
      return ResultadoDescargaArchivo(
        exito: false,
        nombre_archivo: nombre_seguro,
        mime_type: tipo_mime,
        error: e.message ?? 'Error nativo al guardar el archivo en Descargas.',
      );
    } catch (_) {
      return ResultadoDescargaArchivo(
        exito: false,
        nombre_archivo: nombre_seguro,
        mime_type: tipo_mime,
        error: 'No se pudo guardar el archivo en Descargas/BUMAND.',
      );
    }
  }

  try {
    final directorio_descargas = _resolverDirectorioDescargasEscritorio();
    if (directorio_descargas == null) {
      return ResultadoDescargaArchivo(
        exito: false,
        nombre_archivo: nombre_seguro,
        mime_type: tipo_mime,
        error: 'No se encontró una carpeta de Descargas disponible.',
      );
    }

    final carpeta_bumand = Directory(
      '${directorio_descargas.path}${Platform.pathSeparator}BUMAND',
    );
    if (!await carpeta_bumand.exists()) {
      await carpeta_bumand.create(recursive: true);
    }

    final archivo = File(
      '${carpeta_bumand.path}${Platform.pathSeparator}$nombre_seguro',
    );
    await archivo.writeAsBytes(bytes, flush: true);

    return ResultadoDescargaArchivo(
      exito: true,
      uri: archivo.uri.toString(),
      ruta_visible: 'Descargas/BUMAND/$nombre_seguro',
      nombre_archivo: nombre_seguro,
      mime_type: tipo_mime,
    );
  } catch (_) {
    return ResultadoDescargaArchivo(
      exito: false,
      nombre_archivo: nombre_seguro,
      mime_type: tipo_mime,
      error: 'No se pudo escribir el archivo en la carpeta Descargas/BUMAND.',
    );
  }
}

Directory? _resolverDirectorioDescargasEscritorio() {
  final hogar = Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'];
  if (hogar == null || hogar.trim().isEmpty) return null;
  final downloads = Directory('$hogar${Platform.pathSeparator}Downloads');
  if (downloads.existsSync()) return downloads;
  final descargas = Directory('$hogar${Platform.pathSeparator}Descargas');
  if (descargas.existsSync()) return descargas;
  return downloads;
}

Future<String?> guardarBytesPdfConRuta(
  List<int> bytes,
  String nombre_archivo,
) async {
  final resultado = await guardarArchivoEnDescargas(
    bytes,
    nombre_archivo,
    mime_type: inferirMimeTypePorNombre(nombre_archivo),
  );
  if (!resultado.exito) return null;
  return resultado.ruta_visible ?? resultado.uri;
}

Future<bool> descargarBytesPdf(List<int> bytes, String nombre_archivo) async {
  final resultado = await guardarArchivoEnDescargas(
    bytes,
    nombre_archivo,
    mime_type: 'application/pdf',
  );
  return resultado.exito;
}

Future<bool> abrirArchivoDescargado(String uri, String mime_type) async {
  if (kIsWeb || uri.trim().isEmpty) return false;
  if (!_debeUsarCanalAndroid()) return false;
  try {
    final abierto = await _canal_descargas_android.invokeMethod<bool>(
      'abrirArchivo',
      {
        'uri': uri.trim(),
        'mime_type': mime_type.trim().isEmpty
            ? 'application/pdf'
            : mime_type.trim(),
      },
    );
    return abierto == true;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  } catch (_) {
    return false;
  }
}

Future<bool> compartirArchivoDescargado(
  String uri,
  String nombre_archivo,
  String mime_type,
) async {
  if (kIsWeb || uri.trim().isEmpty) return false;
  if (!_debeUsarCanalAndroid()) return false;
  try {
    final compartido = await _canal_descargas_android.invokeMethod<bool>(
      'compartirArchivo',
      {
        'uri': uri.trim(),
        'nombre_archivo': _sanitizarNombreArchivo(nombre_archivo),
        'mime_type': mime_type.trim().isEmpty
            ? 'application/pdf'
            : mime_type.trim(),
      },
    );
    return compartido == true;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  } catch (_) {
    return false;
  }
}

Future<bool> abrirUrlEnNavegador(String url) async => false;

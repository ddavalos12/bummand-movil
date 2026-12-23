// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

import 'descargador_archivo_modelo.dart';

Future<ResultadoDescargaArchivo> guardarArchivoEnDescargas(
  List<int> bytes,
  String nombre_archivo, {
  String? mime_type,
}) async {
  final tipo_mime = (mime_type != null && mime_type.trim().isNotEmpty)
      ? mime_type.trim()
      : inferirMimeTypePorNombre(nombre_archivo);
  if (bytes.isEmpty) {
    return ResultadoDescargaArchivo(
      exito: false,
      nombre_archivo: nombre_archivo,
      mime_type: tipo_mime,
      error: 'El archivo descargado está vacío.',
    );
  }
  final blob = html.Blob([bytes], tipo_mime);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.document.createElement('a') as html.AnchorElement
    ..href = url
    ..style.display = 'none'
    ..download = nombre_archivo;
  html.document.body?.children.add(anchor);
  anchor.click();
  html.document.body?.children.remove(anchor);
  html.Url.revokeObjectUrl(url);
  return ResultadoDescargaArchivo(
    exito: true,
    uri: nombre_archivo,
    ruta_visible: 'Descargas/$nombre_archivo',
    nombre_archivo: nombre_archivo,
    mime_type: tipo_mime,
  );
}

Future<bool> descargarBytesPdf(List<int> bytes, String nombre_archivo) async {
  final resultado = await guardarArchivoEnDescargas(
    bytes,
    nombre_archivo,
    mime_type: 'application/pdf',
  );
  return resultado.exito;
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
  return resultado.exito ? (resultado.ruta_visible ?? nombre_archivo) : null;
}

Future<bool> abrirArchivoDescargado(String uri, String mime_type) async => false;

Future<bool> compartirArchivoDescargado(
  String uri,
  String nombre_archivo,
  String mime_type,
) async => false;

Future<bool> abrirUrlEnNavegador(String url) async {
  html.window.open(url, '_blank');
  return true;
}

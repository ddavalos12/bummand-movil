// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

Future<bool> descargarBytesPdf(List<int> bytes, String nombre_archivo) async {
  final blob = html.Blob([bytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.document.createElement('a') as html.AnchorElement
    ..href = url
    ..style.display = 'none'
    ..download = nombre_archivo;
  html.document.body?.children.add(anchor);
  anchor.click();
  html.document.body?.children.remove(anchor);
  html.Url.revokeObjectUrl(url);
  return true;
}

Future<String?> guardarBytesPdfConRuta(
  List<int> bytes,
  String nombre_archivo,
) async {
  final exito = await descargarBytesPdf(bytes, nombre_archivo);
  return exito ? nombre_archivo : null;
}

Future<bool> abrirUrlEnNavegador(String url) async {
  html.window.open(url, '_blank');
  return true;
}

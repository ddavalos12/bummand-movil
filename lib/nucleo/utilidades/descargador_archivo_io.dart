import 'dart:io';

Future<String?> guardarBytesPdfConRuta(
  List<int> bytes,
  String nombre_archivo,
) async {
  final nombre_seguro = nombre_archivo.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  try {
    Directory directorio = Directory('/storage/emulated/0/Download');
    if (!await directorio.exists()) {
      directorio = Directory.systemTemp;
    }
    final archivo = File('${directorio.path}/$nombre_seguro');
    await archivo.writeAsBytes(bytes, flush: true);
    return archivo.path;
  } catch (_) {
    try {
      final archivo = File('${Directory.systemTemp.path}/$nombre_seguro');
      await archivo.writeAsBytes(bytes, flush: true);
      return archivo.path;
    } catch (_) {
      return null;
    }
  }
}

Future<bool> descargarBytesPdf(List<int> bytes, String nombre_archivo) async {
  final ruta = await guardarBytesPdfConRuta(bytes, nombre_archivo);
  return ruta != null;
}

Future<bool> abrirUrlEnNavegador(String url) async => false;

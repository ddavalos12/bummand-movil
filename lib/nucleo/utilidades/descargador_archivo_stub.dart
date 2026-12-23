import 'descargador_archivo_modelo.dart';

Future<ResultadoDescargaArchivo> guardarArchivoEnDescargas(
  List<int> bytes,
  String nombre_archivo, {
  String? mime_type,
}) async =>
    ResultadoDescargaArchivo(
      exito: false,
      nombre_archivo: nombre_archivo,
      mime_type: mime_type ?? inferirMimeTypePorNombre(nombre_archivo),
      error: 'Descarga de archivos no soportada en esta plataforma.',
    );

Future<String?> guardarBytesPdfConRuta(
  List<int> bytes,
  String nombre_archivo,
) async => null;

Future<bool> descargarBytesPdf(List<int> bytes, String nombre_archivo) async => false;

Future<bool> abrirArchivoDescargado(String uri, String mime_type) async => false;

Future<bool> compartirArchivoDescargado(
  String uri,
  String nombre_archivo,
  String mime_type,
) async => false;

Future<bool> abrirUrlEnNavegador(String url) async => false;

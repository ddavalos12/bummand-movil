class ResultadoDescargaArchivo {
  final bool exito;
  final String? uri;
  final String? ruta_visible;
  final String nombre_archivo;
  final String mime_type;
  final String? error;

  const ResultadoDescargaArchivo({
    required this.exito,
    required this.nombre_archivo,
    this.mime_type = 'application/pdf',
    this.uri,
    this.ruta_visible,
    this.error,
  });
}

String inferirMimeTypePorNombre(String nombre_archivo) {
  final minuscula = nombre_archivo.trim().toLowerCase();
  if (minuscula.endsWith('.jpg') || minuscula.endsWith('.jpeg')) {
    return 'image/jpeg';
  }
  if (minuscula.endsWith('.png')) {
    return 'image/png';
  }
  if (minuscula.endsWith('.webp')) {
    return 'image/webp';
  }
  if (minuscula.endsWith('.pdf')) {
    return 'application/pdf';
  }
  return 'application/octet-stream';
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../nucleo/tema/colores.dart';

OverlayEntry? _entrada_aviso_activa;
Timer? _temporizador_aviso_activo;

/// Muestra un aviso flotante encima de cualquier `showModalBottomSheet` o `Dialog`,
/// usando el `rootOverlay` para evitar que el `SnackBar` quede oculto detrás del modal.
void mostrarAvisoSobreModal(
  BuildContext context, {
  required String mensaje,
  bool es_error = false,
  bool es_advertencia = false,
  Duration duracion = const Duration(seconds: 4),
}) {
  final texto_limpio = mensaje.trim();
  if (texto_limpio.isEmpty) return;

  _temporizador_aviso_activo?.cancel();
  _temporizador_aviso_activo = null;
  if (_entrada_aviso_activa != null) {
    try {
      _entrada_aviso_activa?.remove();
    } catch (_) {}
    _entrada_aviso_activa = null;
  }

  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(texto_limpio),
        backgroundColor: es_error
            ? const Color(0xFFDC2626)
            : es_advertencia
                ? const Color(0xFFD97706)
                : BumandColores.AZUL_DIACONIA,
        duration: duracion,
      ),
    );
    return;
  }

  late final OverlayEntry entrada;
  void cerrarAviso() {
    _temporizador_aviso_activo?.cancel();
    _temporizador_aviso_activo = null;
    if (entrada.mounted) {
      try {
        entrada.remove();
      } catch (_) {}
    }
    if (_entrada_aviso_activa == entrada) {
      _entrada_aviso_activa = null;
    }
  }

  final Color color_fondo = es_error
      ? const Color(0xFFDC2626)
      : es_advertencia
          ? const Color(0xFFD97706)
          : BumandColores.azulMarinoProfundo;

  final IconData icono = es_error
      ? Icons.error_outline_rounded
      : es_advertencia
          ? Icons.warning_amber_rounded
          : Icons.check_circle_outline_rounded;

  entrada = OverlayEntry(
    builder: (ctx) => Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Material(
            color: Colors.transparent,
            elevation: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: color_fondo,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icono, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      texto_limpio,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: cerrarAviso,
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  _entrada_aviso_activa = entrada;
  overlay.insert(entrada);
  _temporizador_aviso_activo = Timer(duracion, cerrarAviso);
}

/// Banner inline persistente dentro de modales para retroalimentación de error o éxito.
class BannerAvisoModal extends StatelessWidget {
  final String mensaje;
  final bool es_error;
  final VoidCallback? al_cerrar;

  const BannerAvisoModal({
    super.key,
    required this.mensaje,
    this.es_error = false,
    this.al_cerrar,
  });

  @override
  Widget build(BuildContext context) {
    final color_fondo =
        es_error ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5);
    final color_borde =
        es_error ? const Color(0xFFFECACA) : const Color(0xFF86EFAC);
    final color_texto =
        es_error ? const Color(0xFFB91C1C) : const Color(0xFF065F46);
    final icono = es_error
        ? Icons.error_outline_rounded
        : Icons.check_circle_outline_rounded;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color_fondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color_borde),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 18, color: color_texto),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              mensaje,
              style: TextStyle(
                color: color_texto,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          if (al_cerrar != null) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: al_cerrar,
              child: Icon(Icons.close_rounded, size: 16, color: color_texto),
            ),
          ],
        ],
      ),
    );
  }
}

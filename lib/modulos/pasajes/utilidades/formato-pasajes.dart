import '../../../nucleo/utilidades/periodo-bancario.dart';

class FormatoPasajes {
  static const _MESES = PeriodoBancario.NOMBRES_MESES;

  static const DIA_ENVIO_FORMULARIO = PeriodoBancario.DIA_CIERRE_ENVIO;

  static const diaEnvioFormulario = DIA_ENVIO_FORMULARIO;

  static double numero(dynamic valor) =>
      double.tryParse(valor?.toString() ?? "") ?? 0;

  static String bs(dynamic valor) => "Bs ${numero(valor).toStringAsFixed(2)}";

  static (int anio, int mes) parsearPeriodo(
    String periodo_str, {
    DateTime? referencia,
  }) {
    final parseado = PeriodoBancario.parsear(
      periodo_str,
      referencia: referencia,
    );
    if (parseado != null) {
      return (parseado.anio, parseado.mes);
    }
    final actual = PeriodoBancario.actual(referencia);
    return (actual.anio, actual.mes);
  }

  static String periodo(String periodo_str) {
    final parseado = PeriodoBancario.parsear(periodo_str);
    if (parseado != null) {
      return parseado.etiqueta;
    }
    return periodo_str;
  }

  static String normalizarPeriodoIso(
    String periodo_str, {
    DateTime? referencia,
  }) =>
      PeriodoBancario.normalizarAIso(periodo_str, referencia: referencia);

  static bool sonMismoPeriodo(
    String periodo_a,
    String periodo_b, {
    DateTime? referencia,
  }) =>
      PeriodoBancario.sonEquivalentes(
        periodo_a,
        periodo_b,
        referencia: referencia,
      );

  static String diaMes(DateTime fecha) {
    return "${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}";
  }

  static String periodoDe(DateTime fecha) =>
      PeriodoBancario.periodoIsoDesdeFecha(fecha);

  static String periodoDeFechaIso(
    String fecha_iso, {
    DateTime? referencia_fallback,
  }) =>
      PeriodoBancario.periodoIsoDesdeFechaIso(
        fecha_iso,
        referencia_fallback: referencia_fallback,
      );

  static String get periodoActual => PeriodoBancario.periodoIsoActual();

  static DateTime fechaHabilitada(String periodo_str) {
    final (anio, mes) = parsearPeriodo(periodo_str);
    return DateTime(anio, mes, DIA_ENVIO_FORMULARIO);
  }

  static bool puedeEnviar(
    String periodo_str, {
    DateTime? referencia,
  }) {
    final hoy = PeriodoBancario.ahoraBolivia(referencia);
    return !DateTime(
      hoy.year,
      hoy.month,
      hoy.day,
    ).isBefore(fechaHabilitada(periodo_str));
  }

  static String ddmmyyyy(DateTime f) =>
      "${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}";

  static String fechaCompleta(DateTime f) {
    const dias = [
      "Lunes",
      "Martes",
      "Miércoles",
      "Jueves",
      "Viernes",
      "Sábado",
      "Domingo",
    ];
    final dia_semana = dias[f.weekday - 1];
    final mes = _MESES[f.month - 1];
    return "$dia_semana, ${f.day} de $mes de ${f.year}";
  }

  static String fechaApi(DateTime fecha) =>
      "${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}";
}

/// Utilidad centralizada para el cálculo del periodo bancario mensual
/// con corte oficial el día 25 en hora de Bolivia (UTC-4).
///
/// Regla institucional (ciclo 25..24):
/// - Días 1 al 24 del mes M → periodo `YYYY-MM` (mes M).
/// - Días 25 al fin del mes M → periodo del mes siguiente M+1
///   (si M == 12 → enero del año siguiente, ej. `2026-12-25` → `2027-01` / `Enero 2027`).
/// - Rango de cada periodo `YYYY-MM`: del día `25` del mes anterior al día `24`
///   del mes `YYYY-MM` (inclusive).
/// - El día `24` es el cierre del mes y habilitación de envío del formulario.
class PeriodoBancarioInfo {
  final int anio;
  final int mes;

  const PeriodoBancarioInfo({
    required this.anio,
    required this.mes,
  });

  /// Código ISO del periodo en formato `YYYY-MM` (ej. `"2027-01"`).
  String get codigo_iso =>
      '${anio.toString().padLeft(4, '0')}-${mes.toString().padLeft(2, '0')}';

  /// Nombre completo del mes en español (ej. `"Enero"`).
  String get nombre_mes => PeriodoBancario.NOMBRES_MESES[mes - 1];

  /// Nombre abreviado del mes en español (ej. `"Ene"`).
  String get nombre_mes_corto => PeriodoBancario.NOMBRES_MESES_CORTOS[mes - 1];

  /// Etiqueta legible completa (ej. `"Enero 2027"`).
  String get etiqueta => '$nombre_mes $anio';

  /// Fecha de inicio del ciclo bancario (día 25 del mes anterior).
  DateTime get fecha_inicio {
    final anio_anterior = mes == 1 ? anio - 1 : anio;
    final mes_anterior = mes == 1 ? 12 : mes - 1;
    return DateTime(anio_anterior, mes_anterior, PeriodoBancario.DIA_CORTE);
  }

  /// Fecha de fin del ciclo bancario (día 24 del mes del periodo).
  DateTime get fecha_fin =>
      DateTime(anio, mes, PeriodoBancario.DIA_CIERRE_ENVIO);

  /// Fecha de presentación / habilitación de envío (día 24 del mes del periodo).
  DateTime get fecha_presentacion =>
      DateTime(anio, mes, PeriodoBancario.DIA_CIERRE_ENVIO);

  /// Rango legible del ciclo (ej. `"25 Dic – 24 Ene"` o `"25 Nov – 24 Dic"`).
  String get rango_ciclo_texto {
    final ini = fecha_inicio;
    final fin = fecha_fin;
    final mes_ini_corto = PeriodoBancario.NOMBRES_MESES_CORTOS[ini.month - 1];
    final mes_fin_corto = PeriodoBancario.NOMBRES_MESES_CORTOS[fin.month - 1];
    return '${ini.day} $mes_ini_corto – ${fin.day} $mes_fin_corto';
  }

  /// Fecha de presentación en formato `DD/MM/YYYY` (ej. `"24/01/2027"`).
  String get fecha_presentacion_ddmmyyyy =>
      '${PeriodoBancario.DIA_CIERRE_ENVIO.toString().padLeft(2, '0')}/${mes.toString().padLeft(2, '0')}/${anio.toString().padLeft(4, '0')}';

  /// Devuelve el periodo inmediatamente siguiente (ej. `2026-12` → `2027-01`).
  PeriodoBancarioInfo get siguiente => mes == 12
      ? PeriodoBancarioInfo(anio: anio + 1, mes: 1)
      : PeriodoBancarioInfo(anio: anio, mes: mes + 1);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PeriodoBancarioInfo &&
          anio == other.anio &&
          mes == other.mes;

  @override
  int get hashCode => Object.hash(anio, mes);

  @override
  String toString() => '$etiqueta ($codigo_iso)';
}

class PeriodoBancario {
  /// Día en que inicia el nuevo mes bancario institucional (`dia >= 25` → mes siguiente).
  static const int DIA_CORTE_MENSUAL_BANCARIO = 25;
  static const int DIA_CORTE = DIA_CORTE_MENSUAL_BANCARIO;

  /// Último día del ciclo (`25..24`) y día de habilitación de envío de formularios.
  static const int DIA_CIERRE_ENVIO = 24;

  static const int DESFASE_BOLIVIA_HORAS = -4;
  static const int ANIO_INICIO_GESTION = 2026;
  static const int MES_INICIO_GESTION = 3;

  static const List<String> NOMBRES_MESES = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  static const List<String> NOMBRES_MESES_CORTOS = [
    'Ene',
    'Feb',
    'Mar',
    'Abr',
    'May',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Oct',
    'Nov',
    'Dic',
  ];

  static const Map<String, int> _MAPA_MESES_ES = {
    'enero': 1,
    'febrero': 2,
    'marzo': 3,
    'abril': 4,
    'mayo': 5,
    'junio': 6,
    'julio': 7,
    'agosto': 8,
    'septiembre': 9,
    'setiembre': 9,
    'octubre': 10,
    'noviembre': 11,
    'diciembre': 12,
  };

  /// Devuelve la fecha y hora civil de Bolivia (UTC-4).
  ///
  /// - Si `referencia` es `null`, convierte `DateTime.now().toUtc()` a UTC-4.
  /// - Si `referencia` es UTC (`isUtc == true`), resta 4 horas para obtener la
  ///   fecha/hora civil boliviana exacta.
  /// - Si `referencia` es local (ej. una fecha de calendario `DateTime(2026, 12, 24)`
  ///   proveniente de `DateTime.parse('YYYY-MM-DD')` o `DatePicker`), respeta sus
  ///   componentes de calendario sin desplazar el día por zona horaria del host.
  static DateTime ahoraBolivia([DateTime? referencia]) {
    if (referencia == null) {
      final bo = DateTime.now().toUtc().add(
        const Duration(hours: DESFASE_BOLIVIA_HORAS),
      );
      return DateTime(
        bo.year,
        bo.month,
        bo.day,
        bo.hour,
        bo.minute,
        bo.second,
        bo.millisecond,
      );
    }
    if (referencia.isUtc) {
      final bo = referencia.add(const Duration(hours: DESFASE_BOLIVIA_HORAS));
      return DateTime(
        bo.year,
        bo.month,
        bo.day,
        bo.hour,
        bo.minute,
        bo.second,
        bo.millisecond,
      );
    }
    return referencia;
  }

  /// Calcula el periodo bancario correspondiente a una fecha dada (corte día 25).
  static PeriodoBancarioInfo desdeFecha(DateTime fecha) {
    final bo = ahoraBolivia(fecha);
    var anio = bo.year;
    var mes = bo.month;
    if (bo.day >= DIA_CORTE) {
      if (mes == 12) {
        anio += 1;
        mes = 1;
      } else {
        mes += 1;
      }
    }
    return PeriodoBancarioInfo(anio: anio, mes: mes);
  }

  /// Calcula el periodo bancario actual en hora de Bolivia (UTC-4).
  static PeriodoBancarioInfo actual([DateTime? referencia]) =>
      desdeFecha(ahoraBolivia(referencia));

  /// Código ISO `"YYYY-MM"` del periodo para `fecha` (ej. `2026-12-25` → `"2027-01"`).
  static String periodoIsoDesdeFecha(DateTime fecha) =>
      desdeFecha(fecha).codigo_iso;

  /// Código ISO `"YYYY-MM"` del periodo actual en Bolivia.
  static String periodoIsoActual([DateTime? referencia]) =>
      actual(referencia).codigo_iso;

  /// Etiqueta legible `"Mes YYYY"` para `fecha` (ej. `2026-12-25` → `"Enero 2027"`).
  static String periodoTextoDesdeFecha(DateTime fecha) =>
      desdeFecha(fecha).etiqueta;

  /// Etiqueta legible `"Mes YYYY"` del periodo actual en Bolivia.
  static String periodoTextoActual([DateTime? referencia]) =>
      actual(referencia).etiqueta;

  /// Calcula el código ISO `"YYYY-MM"` a partir de una fecha ISO `"YYYY-MM-DD"`
  /// o marca temporal ISO-8601 usando corte del día 25.
  static String periodoIsoDesdeFechaIso(
    String fecha_iso, {
    DateTime? referencia_fallback,
  }) {
    final limpia = fecha_iso.trim();
    if (limpia.isEmpty) {
      return periodoIsoActual(referencia_fallback);
    }
    final parseada = DateTime.tryParse(limpia);
    if (parseada != null) {
      return periodoIsoDesdeFecha(parseada);
    }
    if (limpia.length >= 10) {
      final solo_fecha = DateTime.tryParse(limpia.substring(0, 10));
      if (solo_fecha != null) {
        return periodoIsoDesdeFecha(solo_fecha);
      }
    }
    return periodoIsoActual(referencia_fallback);
  }

  /// Parsea un periodo en formato `"YYYY-MM"`, `"YYYY/MM"`, `"MM/YYYY"`,
  /// `"Enero 2027"`, etc. Devuelve `null` si no se reconoce.
  static PeriodoBancarioInfo? parsear(
    String periodo_str, {
    DateTime? referencia,
  }) {
    final limpio = periodo_str.trim().toLowerCase();
    if (limpio.isEmpty) return null;

    // Formato numérico YYYY-MM, YYYY/MM, MM/YYYY o MM-YYYY
    if ((limpio.contains('-') || limpio.contains('/')) &&
        !limpio.contains(' ')) {
      final sep = limpio.contains('-') ? '-' : '/';
      final partes = limpio.split(sep);
      if (partes.length == 2) {
        final p0 = int.tryParse(partes[0]);
        final p1 = int.tryParse(partes[1]);
        if (p0 != null && p1 != null) {
          if (p0 > 1000 && p1 >= 1 && p1 <= 12) {
            return PeriodoBancarioInfo(anio: p0, mes: p1);
          }
          if (p1 > 1000 && p0 >= 1 && p0 <= 12) {
            return PeriodoBancarioInfo(anio: p1, mes: p0);
          }
        }
      }
    }

    int mes_encontrado = 0;
    for (final entrada in _MAPA_MESES_ES.entries) {
      if (limpio.contains(entrada.key)) {
        mes_encontrado = entrada.value;
        break;
      }
    }

    if (mes_encontrado > 0) {
      final match_anio = RegExp(r'\b(20\d\d)\b').firstMatch(limpio);
      final anio_encontrado = match_anio != null
          ? (int.tryParse(match_anio.group(1)!) ?? actual(referencia).anio)
          : actual(referencia).anio;
      return PeriodoBancarioInfo(anio: anio_encontrado, mes: mes_encontrado);
    }

    return null;
  }

  /// Normaliza cualquier representación válida (`"Enero 2027"`, `"2027-01"`)
  /// al formato ISO `"YYYY-MM"` (`"2027-01"`).
  static String normalizarAIso(
    String periodo_str, {
    DateTime? referencia,
  }) {
    final parseado = parsear(periodo_str, referencia: referencia);
    return parseado?.codigo_iso ?? periodo_str.trim();
  }

  /// Normaliza cualquier representación válida (`"2027-01"`, `"Enero 2027"`)
  /// al formato legible `"Mes YYYY"` (`"Enero 2027"`).
  static String normalizarATexto(
    String periodo_str, {
    DateTime? referencia,
  }) {
    final parseado = parsear(periodo_str, referencia: referencia);
    return parseado?.etiqueta ?? periodo_str.trim();
  }

  /// Compara dos periodos aceptando indistintamente `"Enero 2027"` y `"2027-01"`.
  static bool sonEquivalentes(
    String periodo_a,
    String periodo_b, {
    DateTime? referencia,
  }) {
    final a = parsear(periodo_a, referencia: referencia);
    final b = parsear(periodo_b, referencia: referencia);
    if (a != null && b != null) {
      return a == b;
    }
    return periodo_a.trim().toLowerCase() == periodo_b.trim().toLowerCase();
  }

  /// Genera la lista descendente de periodos bancarios desde el periodo tope
  /// en Bolivia hasta `(anio_inicio, mes_inicio)` inclusive (por defecto Marzo 2026).
  ///
  /// Cuando `incluir_siguiente_en_cierre` es `true` y estamos en el día 24
  /// (cierre del ciclo), incluye también el próximo periodo entrante (ej. hoy
  /// `2026-12-24` ofrece `Enero 2027 (2027-01)`, `Diciembre 2026 (2026-12)`, ...,
  /// `Marzo 2026 (2026-03)`), y desde el día 25 `Enero 2027` pasa a ser el
  /// periodo activo manteniendo intacto todo 2026.
  static List<PeriodoBancarioInfo> generarPeriodosDisponibles({
    DateTime? referencia,
    int anio_inicio = ANIO_INICIO_GESTION,
    int mes_inicio = MES_INICIO_GESTION,
    bool incluir_siguiente_en_cierre = true,
  }) {
    final bo = ahoraBolivia(referencia);
    final periodo_actual = desdeFecha(bo);
    final periodo_tope =
        incluir_siguiente_en_cierre && bo.day == DIA_CIERRE_ENVIO
            ? periodo_actual.siguiente
            : periodo_actual;
    final lista = <PeriodoBancarioInfo>[];

    var anio = periodo_tope.anio;
    var mes = periodo_tope.mes;

    while (anio > anio_inicio || (anio == anio_inicio && mes >= mes_inicio)) {
      lista.add(PeriodoBancarioInfo(anio: anio, mes: mes));
      if (mes == 1) {
        anio -= 1;
        mes = 12;
      } else {
        mes -= 1;
      }
    }

    if (lista.isEmpty) {
      lista.add(periodo_actual);
    }

    return lista;
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bumand_movil/modulos/asistencia/modelos/orden-confirmacion-modelo.dart';
import 'package:bumand_movil/modulos/asistencia/pantallas/detalle-extracto-asistencia-pantalla.dart';
import 'package:bumand_movil/modulos/asistencia/pantallas/historial-asistencia-pantalla.dart';
import 'package:bumand_movil/modulos/asistencia/proveedores/asistencia-proveedor.dart';
import 'package:bumand_movil/modulos/pasajes/modelos/solicitud-pasaje-modelo.dart';
import 'package:bumand_movil/modulos/pasajes/repositorios/pasajes-repositorio.dart';
import 'package:bumand_movil/modulos/pasajes/utilidades/formato-pasajes.dart';
import 'package:bumand_movil/nucleo/utilidades/periodo-bancario.dart';

void main() {
  group('PeriodoBancario — corte oficial día 25 (ciclo 25..24, Bolivia UTC-4)', () {
    test('2026-12-24 sigue perteneciendo a 2026-12 / Diciembre 2026 (rango 25 Nov – 24 Dic)', () {
      expect(PeriodoBancario.DIA_CORTE_MENSUAL_BANCARIO, 25);
      expect(PeriodoBancario.DIA_CIERRE_ENVIO, 24);

      final periodo = PeriodoBancario.actual(DateTime(2026, 12, 24));
      expect(periodo.anio, 2026);
      expect(periodo.mes, 12);
      expect(periodo.codigo_iso, '2026-12');
      expect(periodo.nombre_mes, 'Diciembre');
      expect(periodo.etiqueta, 'Diciembre 2026');
      expect(periodo.fecha_inicio, DateTime(2026, 11, 25));
      expect(periodo.fecha_fin, DateTime(2026, 12, 24));
      expect(periodo.fecha_presentacion, DateTime(2026, 12, 24));
      expect(periodo.rango_ciclo_texto, '25 Nov – 24 Dic');
      expect(periodo.fecha_presentacion_ddmmyyyy, '24/12/2026');
    });

    test('2026-12-25 inicia el ciclo 2027-01 / Enero 2027 (rango 25 Dic – 24 Ene)', () {
      final periodo = PeriodoBancario.actual(DateTime(2026, 12, 25));

      expect(periodo.anio, 2027);
      expect(periodo.mes, 1);
      expect(periodo.codigo_iso, '2027-01');
      expect(periodo.nombre_mes, 'Enero');
      expect(periodo.etiqueta, 'Enero 2027');
      expect(periodo.fecha_inicio, DateTime(2026, 12, 25));
      expect(periodo.fecha_fin, DateTime(2027, 1, 24));
      expect(periodo.fecha_presentacion, DateTime(2027, 1, 24));
      expect(periodo.rango_ciclo_texto, '25 Dic – 24 Ene');
      expect(periodo.fecha_presentacion_ddmmyyyy, '24/01/2027');
    });

    test('respeta estrictamente el desfase Bolivia UTC-4 en la medianoche del 25 de diciembre', () {
      // 2026-12-25 03:59 UTC == 2026-12-24 23:59 Bolivia → aún Diciembre 2026
      final antes_medianoche_bo = PeriodoBancario.actual(
        DateTime.utc(2026, 12, 25, 3, 59),
      );
      expect(antes_medianoche_bo.codigo_iso, '2026-12');
      expect(antes_medianoche_bo.etiqueta, 'Diciembre 2026');

      // 2026-12-25 04:00 UTC == 2026-12-25 00:00 Bolivia → ya Enero 2027
      final medianoche_bo = PeriodoBancario.actual(
        DateTime.utc(2026, 12, 25, 4, 0),
      );
      expect(medianoche_bo.codigo_iso, '2027-01');
      expect(medianoche_bo.etiqueta, 'Enero 2027');
    });

    test('2027-01-24 pertenece a 2027-01 y 2027-01-25 salta a 2027-02', () {
      expect(
        PeriodoBancario.periodoIsoDesdeFecha(DateTime(2027, 1, 24)),
        '2027-01',
      );
      expect(
        PeriodoBancario.periodoTextoDesdeFecha(DateTime(2027, 1, 24)),
        'Enero 2027',
      );
      expect(
        PeriodoBancario.periodoIsoDesdeFecha(DateTime(2027, 1, 25)),
        '2027-02',
      );
      expect(
        PeriodoBancario.periodoTextoDesdeFecha(DateTime(2027, 1, 25)),
        'Febrero 2027',
      );
    });
  });

  group('HistorialAsistenciaPantalla.obtenerMesesDisponibles', () {
    test('el 24/12/2026 (cierre) incluye Enero 2027 y todo 2026 desde Diciembre hasta Marzo', () {
      final opciones = HistorialAsistenciaPantalla.obtenerMesesDisponibles(
        DateTime(2026, 12, 24),
      );

      expect(opciones.first.clave, 'todos');
      expect(opciones.first.etiqueta, 'Todos los meses');
      expect(opciones[1].clave, '2027-01');
      expect(opciones[1].etiqueta, 'Enero 2027');
      expect(opciones[2].clave, '2026-12');
      expect(opciones[2].etiqueta, 'Diciembre 2026');
      expect(opciones.last.clave, '2026-03');
      expect(opciones.last.etiqueta, 'Marzo 2026');
      expect(opciones.length, 12); // todos + 11 meses
    });

    test('el 25/12/2026 mantiene Enero 2027 como periodo activo SIN borrar 2026', () {
      final opciones = HistorialAsistenciaPantalla.obtenerMesesDisponibles(
        DateTime(2026, 12, 25),
      );

      expect(opciones[1].clave, '2027-01');
      expect(opciones[1].etiqueta, 'Enero 2027');
      expect(opciones[2].clave, '2026-12');
      expect(opciones[2].etiqueta, 'Diciembre 2026');
      expect(opciones.last.clave, '2026-03');
      expect(opciones.last.etiqueta, 'Marzo 2026');
      expect(opciones.length, 12);

      // Sin colisiones de clave
      final claves = opciones.map((o) => o.clave).toSet();
      expect(claves.length, opciones.length);
    });

    test('no colisiona claves entre años distintos (ej. Marzo 2027 vs Marzo 2026)', () {
      final opciones = HistorialAsistenciaPantalla.obtenerMesesDisponibles(
        DateTime(2027, 3, 25),
      );

      final claves = opciones.map((o) => o.clave).toList();
      expect(claves.contains('2027-04'), isTrue);
      expect(claves.contains('2027-03'), isTrue);
      expect(claves.contains('2026-03'), isTrue);
      expect(claves.toSet().length, claves.length);

      final etiquetas = opciones.map((o) => o.etiqueta).toList();
      expect(etiquetas.contains('Marzo 2027'), isTrue);
      expect(etiquetas.contains('Marzo 2026'), isTrue);
    });

    test('el 23/12/2026 comienza en Diciembre 2026 y aún no incluye Enero 2027', () {
      final opciones = HistorialAsistenciaPantalla.obtenerMesesDisponibles(
        DateTime(2026, 12, 23),
      );
      expect(opciones[1].clave, '2026-12');
      expect(opciones[1].etiqueta, 'Diciembre 2026');
      expect(opciones.any((o) => o.clave == '2027-01'), isFalse);
    });
  });

  group('Confirmación de datos y Detalle Extracto con corte día 25', () {
    test('OrdenConfirmacionModelo y OrdenConfirmacionNotificador devuelven Diciembre 2026 el 24/12 y Enero 2027 el 25/12', () {
      final dia_24 = DateTime(2026, 12, 24);
      final dia_25 = DateTime(2026, 12, 25);

      expect(
        OrdenConfirmacionModelo.periodoActualPorDefecto(dia_24),
        'Diciembre 2026',
      );
      expect(
        OrdenConfirmacionNotificador.periodoActualTexto(dia_24),
        'Diciembre 2026',
      );
      expect(
        OrdenConfirmacionModelo.periodoActualPorDefecto(dia_25),
        'Enero 2027',
      );
      expect(
        OrdenConfirmacionNotificador.periodoActualTexto(dia_25),
        'Enero 2027',
      );
      expect(
        OrdenConfirmacionModelo.periodoActualPorDefecto(
          DateTime.utc(2026, 12, 25, 4, 0),
        ),
        'Enero 2027',
      );
    });

    test('DetalleExtractoAsistenciaPantalla fallback calcula 2026-12 el 24/12 y 2027-01 el 25/12', () {
      final fallback_24 =
          DetalleExtractoAsistenciaPantalla.crearExtractoFallback(
            referencia: DateTime(2026, 12, 24),
          );
      expect(fallback_24.mes_id, '2026-12');
      expect(fallback_24.mes_nombre, 'Diciembre 2026');
      expect(fallback_24.anio, 2026);
      expect(fallback_24.mes_numero, 12);

      final fallback_25 =
          DetalleExtractoAsistenciaPantalla.crearExtractoFallback(
            referencia: DateTime(2026, 12, 25),
          );
      expect(fallback_25.mes_id, '2027-01');
      expect(fallback_25.mes_nombre, 'Enero 2027');
      expect(fallback_25.mes_corto, 'Enero');
      expect(fallback_25.anio, 2027);
      expect(fallback_25.mes_numero, 1);

      final con_mes_inicial =
          DetalleExtractoAsistenciaPantalla.crearExtractoFallback(
            mes_inicial: 'Enero 2027',
            referencia: DateTime(2026, 12, 24),
          );
      expect(con_mes_inicial.mes_id, '2027-01');
      expect(con_mes_inicial.mes_nombre, 'Enero 2027');
      expect(con_mes_inicial.anio, 2027);
      expect(con_mes_inicial.mes_numero, 1);
    });
  });

  group('Pasajes — normalización Enero 2027 ↔ 2027-01, envío día 24 y corte día 25', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'token': 'token_prueba'});
    });

    test('SolicitudPasajeModelo.desdeJson normaliza "Enero 2027" a "2027-01" y compara equivalencia', () {
      final solicitud = SolicitudPasajeModelo.desdeJson({
        'id': 99,
        'periodo': 'Enero 2027',
        'estado': 'borrador',
        'monto_total': 50.0,
        'monto_devolucion': 40.0,
        'recorridos': [],
      });

      expect(solicitud.periodo, '2027-01');
      expect(solicitud.periodo_iso, '2027-01');
      expect(solicitud.periodo_texto, 'Enero 2027');
      expect(solicitud.coincidePeriodo('2027-01'), isTrue);
      expect(solicitud.coincidePeriodo('Enero 2027'), isTrue);
      expect(solicitud.coincidePeriodo('Diciembre 2026'), isFalse);
      expect(FormatoPasajes.sonMismoPeriodo('Enero 2027', '2027-01'), isTrue);
      expect(FormatoPasajes.sonMismoPeriodo('Diciembre 2026', '2026-12'), isTrue);
      expect(FormatoPasajes.sonMismoPeriodo('Diciembre 2026', '2027-01'), isFalse);
      expect(FormatoPasajes.periodo(solicitud.periodo), 'Enero 2027');
    });

    test('FormatoPasajes aplica corte 25 para periodoDe y habilita envío de Diciembre 2026 el día 24/12', () {
      final dia_24 = DateTime(2026, 12, 24);
      final dia_25 = DateTime(2026, 12, 25);

      expect(FormatoPasajes.periodoDe(dia_24), '2026-12');
      expect(FormatoPasajes.periodoDe(dia_25), '2027-01');
      expect(FormatoPasajes.periodoDeFechaIso('2026-12-24'), '2026-12');
      expect(FormatoPasajes.periodoDeFechaIso('2026-12-25'), '2027-01');

      // Hoy 24/12/2026 los becarios SÍ pueden enviar Diciembre 2026, pero NO Enero 2027
      expect(
        FormatoPasajes.puedeEnviar('Diciembre 2026', referencia: dia_24),
        isTrue,
      );
      expect(
        FormatoPasajes.puedeEnviar('Enero 2027', referencia: dia_24),
        isFalse,
      );
      // Enero 2027 se habilita desde el 2027-01-24
      expect(
        FormatoPasajes.puedeEnviar('Enero 2027', referencia: DateTime(2027, 1, 24)),
        isTrue,
      );
    });

    test('PasajesRepositorio usa corte día 25 en fallback de confirmación (24/12 → 2026-12, 25/12 → 2027-01)', () async {
      final periodos_confirmados = <String>[];

      Future<void> probarFecha(String fecha) async {
        int intentos = 0;
        final cliente_mock = MockClient((solicitud) async {
          if (solicitud.url.path.endsWith('/confirmar-datos')) {
            final cuerpo = jsonDecode(solicitud.body) as Map<String, dynamic>;
            periodos_confirmados.add(cuerpo['periodo'].toString());
            return http.Response(jsonEncode({'ok': true}), 200);
          }
          if (solicitud.url.path.endsWith('/recorridos')) {
            intentos += 1;
            if (intentos == 1) {
              return http.Response(
                jsonEncode({
                  'codigo': 'DATOS_NO_CONFIRMADOS',
                  'mensaje': 'Debes confirmar tus datos antes de declarar recorridos',
                }),
                400,
              );
            }
            return http.Response(jsonEncode({'id': 1}), 201);
          }
          return http.Response('{}', 404);
        });

        final repo = PasajesRepositorio(cliente: cliente_mock);
        final res = await repo.agregarRecorrido(
          fecha: fecha,
          tramo: 'ida',
          origen: 'Ceja',
          destino: 'Sede Central',
          tarifa: 3.0,
        );
        expect(res.exito, isTrue);
      }

      await probarFecha('2026-12-24');
      await probarFecha('2026-12-25');

      expect(periodos_confirmados, equals(['2026-12', '2027-01']));
    });
  });
}

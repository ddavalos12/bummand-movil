import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bumand_movil/modulos/asistencia/repositorios/asistencia-repositorio.dart';

void main() {
  group('AsistenciaRepositorio Pruebas de Geocerca', () {
    final repo = AsistenciaRepositorio();

    Position crearPosicion({
      required double latitud,
      required double longitud,
      double precision = 5.0,
      bool simulada = false,
    }) {
      return Position(
        latitude: latitud,
        longitude: longitud,
        timestamp: DateTime.now(),
        accuracy: precision,
        altitude: 3600.0,
        altitudeAccuracy: 1.0,
        heading: 0.0,
        headingAccuracy: 1.0,
        speed: 0.0,
        speedAccuracy: 0.0,
        isMocked: simulada,
      );
    }

    test('fórmula unificada: max(radio, 80) + clamp(precision, 0, 50)', () {
      expect(AsistenciaRepositorio.RADIO_MINIMO_OPERATIVO_M, 80.0);
      expect(AsistenciaRepositorio.MARGEN_GPS_MAXIMO_M, 50.0);

      expect(AsistenciaRepositorio.calcularRadioBase(50.0), 80.0);
      expect(AsistenciaRepositorio.calcularRadioBase(60.0), 80.0);
      expect(AsistenciaRepositorio.calcularRadioBase(80.0), 80.0);
      expect(AsistenciaRepositorio.calcularRadioBase(120.0), 120.0);

      expect(AsistenciaRepositorio.calcularMargenGps(-5.0), 0.0);
      expect(AsistenciaRepositorio.calcularMargenGps(15.0), 15.0);
      expect(AsistenciaRepositorio.calcularMargenGps(50.0), 50.0);
      expect(AsistenciaRepositorio.calcularMargenGps(120.0), 50.0);

      expect(
        AsistenciaRepositorio.calcularRadioEfectivo(
          radio_tolerancia_m: 60.0,
          precision_gps: 10.0,
        ),
        90.0,
      );
      expect(
        AsistenciaRepositorio.calcularRadioEfectivo(
          radio_tolerancia_m: 60.0,
          precision_gps: 120.0,
        ),
        130.0,
      );
      expect(
        AsistenciaRepositorio.calcularRadioEfectivo(
          radio_tolerancia_m: 100.0,
          precision_gps: 25.0,
        ),
        125.0,
      );
    });

    test('validarGeocerca retorna true cuando esta dentro del radio de tolerancia', () {
      final pos = crearPosicion(latitud: -16.5000, longitud: -68.1500);
      final resultado = repo.validarGeocerca(
        posicion: pos,
        latitud_destino: -16.5000,
        longitud_destino: -68.1500,
        radio_tolerancia_m: 60,
      );

      expect(resultado, isTrue);
    });

    test('validarGeocerca aplica piso 80m y tope 50m de precisión (rechaza 145m con radio 60m y precisión 120m)', () {
      // ~120 m al norte (~0.00108 grados de latitud) -> dentro de 80 + 50 = 130 m
      final pos_en_rango = crearPosicion(
        latitud: -16.49892,
        longitud: -68.1500,
        precision: 120.0,
      );
      final dist_en_rango = repo.calcularDistancia(
        posicion: pos_en_rango,
        latitud_destino: -16.5000,
        longitud_destino: -68.1500,
      );
      expect(dist_en_rango, greaterThan(110.0));
      expect(dist_en_rango, lessThan(130.0));
      expect(
        repo.validarGeocerca(
          posicion: pos_en_rango,
          latitud_destino: -16.5000,
          longitud_destino: -68.1500,
          radio_tolerancia_m: 60.0,
        ),
        isTrue,
      );

      // ~145 m al norte (~0.00131 grados de latitud) -> fuera de 130 m (aunque antes el piso 150+120=270 lo aprobaba)
      final pos_fuera = crearPosicion(
        latitud: -16.49869,
        longitud: -68.1500,
        precision: 120.0,
      );
      final dist_fuera = repo.calcularDistancia(
        posicion: pos_fuera,
        latitud_destino: -16.5000,
        longitud_destino: -68.1500,
      );
      expect(dist_fuera, greaterThan(135.0));
      expect(dist_fuera, lessThan(160.0));
      expect(
        repo.validarGeocerca(
          posicion: pos_fuera,
          latitud_destino: -16.5000,
          longitud_destino: -68.1500,
          radio_tolerancia_m: 60.0,
        ),
        isFalse,
      );
    });

    test('validarGeocerca retorna false cuando la ubicacion esta fuera de rango', () {
      final pos = crearPosicion(latitud: -16.2000, longitud: -68.1500);
      final resultado = repo.validarGeocerca(
        posicion: pos,
        latitud_destino: -16.5000,
        longitud_destino: -68.1500,
        radio_tolerancia_m: 100,
      );

      expect(resultado, isFalse);
    });

    test('validarGeocerca rechaza ubicaciones simuladas', () {
      final pos_simulada = crearPosicion(
        latitud: -16.5000,
        longitud: -68.1500,
        simulada: true,
      );
      final resultado = repo.validarGeocerca(
        posicion: pos_simulada,
        latitud_destino: -16.5000,
        longitud_destino: -68.1500,
        radio_tolerancia_m: 100,
      );

      expect(resultado, isFalse);
    });

    test('calcularDistancia retorna distancia mayor a cero para puntos distintos', () {
      final pos = crearPosicion(latitud: -16.5000, longitud: -68.1500);
      final distancia = repo.calcularDistancia(
        posicion: pos,
        latitud_destino: -16.5050,
        longitud_destino: -68.1550,
      );

      expect(distancia, greaterThan(0));
    });

    test('normalizarBloquesSede limpia cadenas JSON serializadas como ["Agencia Rotativa"]', () {
      expect(
        AsistenciaRepositorio.normalizarBloquesSede('["Agencia Rotativa"]'),
        equals(['Agencia Rotativa']),
      );
      expect(
        AsistenciaRepositorio.normalizarBloquesSede(['["Agencia Rotativa"]']),
        equals(['Agencia Rotativa']),
      );
      expect(
        AsistenciaRepositorio.normalizarBloquesSede('Bloque A, Bloque B'),
        equals(['Bloque A', 'Bloque B']),
      );
      expect(
        AsistenciaRepositorio.normalizarBloquesSede(['Bloque A', 'Bloque B']),
        equals(['Bloque A', 'Bloque B']),
      );
      expect(
        AsistenciaRepositorio.normalizarBloquesSede(null),
        isEmpty,
      );
    });

    test('obtenerFechaHoyBoliviaIso convierte correctamente desde UTC-4', () {
      expect(
        AsistenciaRepositorio.obtenerFechaHoyBoliviaIso(
          DateTime.utc(2026, 12, 23, 2, 30),
        ),
        equals('2026-12-22'),
      );
      expect(
        AsistenciaRepositorio.obtenerFechaHoyBoliviaIso(
          DateTime.utc(2026, 12, 23, 4, 0),
        ),
        equals('2026-12-23'),
      );
    });
  });

  group('AsistenciaRepositorio obtenerMisMultas', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'token': 'token_prueba'});
    });

    test('becario consulta GET /api/asistencia/multas/mis-multas y devuelve lista real', () async {
      Uri? uri_solicitada;
      final cliente_mock = MockClient((solicitud) async {
        uri_solicitada = solicitud.url;
        return http.Response(
          jsonEncode([
            {
              'id': 5,
              'becario_id': 18,
              'asistencia_id': 210,
              'minutos_retraso': 12,
              'monto_bs': '20.00',
              'motivo': 'Retraso de 12 min en Escuela de Líderes (de 11 a 30 minutos (Bs 20))',
              'fecha_aplicacion': '2026-11-27T18:42:00.000Z',
              'es_institucional': true,
              'asistencia': {
                'id': 210,
                'tipo': 'escuela_lideres',
                'fecha': '2026-11-27',
                'hora_ingreso': '14:42:10',
                'hora_prevista': '14:30',
                'minutos_retraso': 12,
              },
            },
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final repo = AsistenciaRepositorio(cliente: cliente_mock);
      final resultado = await repo.obtenerMisMultas();

      expect(uri_solicitada?.path, equals('/api/asistencia/multas/mis-multas'));
      expect(resultado.exito, isTrue);
      expect(resultado.datos, hasLength(1));
      expect(resultado.datos!.first['monto_bs'], equals('20.00'));
      expect(resultado.datos!.first['asistencia']['hora_ingreso'], equals('14:42:10'));
    });

    test('administrador consulta GET /api/asistencia/multas', () async {
      Uri? uri_solicitada;
      final cliente_mock = MockClient((solicitud) async {
        uri_solicitada = solicitud.url;
        return http.Response(jsonEncode([]), 200);
      });

      final repo = AsistenciaRepositorio(cliente: cliente_mock);
      final resultado = await repo.obtenerMisMultas(es_admin: true);

      expect(uri_solicitada?.path, equals('/api/asistencia/multas'));
      expect(resultado.exito, isTrue);
      expect(resultado.datos, isEmpty);
    });
  });
}

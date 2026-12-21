import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bumand_movil/modulos/autenticacion/modelos/usuario-modelo.dart';
import 'package:bumand_movil/modulos/notificaciones/modelos/recordatorio-programado-modelo.dart';
import 'package:bumand_movil/modulos/notificaciones/servicios/recordatorios-locales-servicio.dart';

class _AdaptadorMemoria implements AdaptadorNotificacionesLocales {
  final Map<int, RecordatorioProgramadoModelo> activas = {};
  final List<int> historial_cancelaciones = [];
  int llamadas_inicializar = 0;

  @override
  Future<void> inicializar({bool solicitar_permisos = false}) async {
    llamadas_inicializar++;
  }

  @override
  Future<void> programar(RecordatorioProgramadoModelo recordatorio) async {
    activas[recordatorio.id] = recordatorio;
  }

  @override
  Future<void> cancelar(int id) async {
    historial_cancelaciones.add(id);
    activas.remove(id);
  }

  @override
  Future<List<int>> obtenerIdsPendientes() async {
    return activas.keys.toList();
  }
}

void main() {
  group('RecordatoriosLocalesServicio Idempotencia y Cancelación', () {
    late _AdaptadorMemoria adaptador;
    late RecordatoriosLocalesServicio servicio;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      adaptador = _AdaptadorMemoria();
      servicio = RecordatoriosLocalesServicio(adaptador: adaptador);
    });

    const becario = UsuarioModelo(
      id: 30,
      becario_id: 15,
      nombre: 'Selena Pillco',
      correo: 'selena@bumand.bo',
      rol: 'becario',
      token: 'tok-selena',
      horario_semanal: {
        'lunes': '10:00 - 14:00',
        'miercoles': '10:00 - 14:00',
      },
    );

    test('reprogramar múltiples veces es idempotente y no acumula duplicados', () async {
      final ahora = DateTime.utc(2026, 12, 21, 12, 0); // Lunes 08:00 BO

      final primera = await servicio.reprogramarDesdeSesion(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 3,
      );
      final segunda = await servicio.reprogramarDesdeSesion(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 3,
      );

      expect(primera.length, 12); // Lunes (6) + Miércoles (6)
      expect(segunda.length, 12);
      expect(adaptador.activas.length, 12);
      expect(
        adaptador.historial_cancelaciones.length,
        greaterThanOrEqualTo(12),
      );
    });

    test('cancela los recordatorios restantes del día cuando se registra asistencia o pasajes', () async {
      final ahora = DateTime.utc(2026, 12, 21, 12, 0); // Lunes 08:00 BO

      await servicio.reprogramarDesdeSesion(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 0,
      );
      expect(adaptador.activas.length, 6);

      // El becario registra asistencia hoy -> deben quedar solo los 3 de pasajes
      final tras_asistencia = await servicio.reprogramarDesdeSesion(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 0,
        estado_registros: const EstadoRegistrosDia(
          fechas_asistencia_practicas: {'2026-12-21'},
        ),
      );
      expect(tras_asistencia.length, 3);
      expect(adaptador.activas.length, 3);
      expect(
        adaptador.activas.values.every(
          (r) => r.tipo == TipoRecordatorioProgramado.pasajes,
        ),
        isTrue,
      );

      // El becario registra sus pasajes hoy -> deben cancelarse todos los de hoy
      final tras_pasajes = await servicio.reprogramarDesdeSesion(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 0,
        estado_registros: const EstadoRegistrosDia(
          fechas_asistencia_practicas: {'2026-12-21'},
          fechas_pasajes_registrados: {'2026-12-21'},
        ),
      );
      expect(tras_pasajes, isEmpty);
      expect(adaptador.activas, isEmpty);
    });

    test('cancelarTodos y cierre de sesión eliminan todas las notificaciones programadas y resumen', () async {
      final ahora = DateTime.utc(2026, 12, 21, 12, 0);

      await servicio.reprogramarDesdeSesion(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 2,
      );
      expect(adaptador.activas, isNotEmpty);

      final resumen_previo = await servicio.obtenerResumenProgramados(
        ahora_referencia: ahora,
      );
      expect(resumen_previo.length, equals(adaptador.activas.length));

      await servicio.cancelarTodos();
      expect(adaptador.activas, isEmpty);

      final resumen_final = await servicio.obtenerResumenProgramados(
        ahora_referencia: ahora,
      );
      expect(resumen_final, isEmpty);
    });
  });
}

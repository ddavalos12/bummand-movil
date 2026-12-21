import 'package:flutter_test/flutter_test.dart';
import 'package:bumand_movil/modulos/autenticacion/modelos/usuario-modelo.dart';
import 'package:bumand_movil/modulos/eventos/modelos/evento.dart';
import 'package:bumand_movil/modulos/notificaciones/modelos/recordatorio-programado-modelo.dart';
import 'package:bumand_movil/modulos/notificaciones/servicios/calculador-recordatorios-servicio.dart';
import 'package:bumand_movil/modulos/pasajes/modelos/recorrido-modelo.dart';
import 'package:bumand_movil/modulos/pasajes/modelos/solicitud-pasaje-modelo.dart';

void main() {
  group('CalculadorRecordatoriosServicio', () {
    test('calcula avisos exactos 30, 20 y 10 min antes de asistencia y pasajes en America/La_Paz', () {
      const becario = UsuarioModelo(
        id: 10,
        becario_id: 5,
        nombre: 'Nilda Churata',
        correo: 'nilda@bumand.bo',
        rol: 'becario',
        token: 'tok',
        horario_semanal: {
          'lunes': '13:00 - 16:30',
          'miercoles': '09:00 - 13:00',
        },
      );

      // Lunes 2026-12-21 a las 08:00 hora Bolivia (12:00 UTC)
      final ahora = DateTime.utc(2026, 12, 21, 12, 0);

      final lista = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 3,
      );

      final lunes_asistencia = lista
          .where(
            (r) =>
                r.fecha_iso == '2026-12-21' &&
                r.tipo == TipoRecordatorioProgramado.asistencia,
          )
          .toList();
      final lunes_pasajes = lista
          .where(
            (r) =>
                r.fecha_iso == '2026-12-21' &&
                r.tipo == TipoRecordatorioProgramado.pasajes,
          )
          .toList();

      expect(lunes_asistencia.length, 3);
      expect(
        lunes_asistencia.map((r) => r.minutos_antes).toList(),
        equals([30, 20, 10]),
      );
      expect(
        lunes_asistencia.map((r) => r.momento_disparo_utc).toList(),
        equals([
          DateTime.utc(2026, 12, 21, 16, 30), // 12:30 BO
          DateTime.utc(2026, 12, 21, 16, 40), // 12:40 BO
          DateTime.utc(2026, 12, 21, 16, 50), // 12:50 BO
        ]),
      );

      expect(lunes_pasajes.length, 3);
      expect(
        lunes_pasajes.map((r) => r.minutos_antes).toList(),
        equals([30, 20, 10]),
      );
      expect(
        lunes_pasajes.map((r) => r.momento_disparo_utc).toList(),
        equals([
          DateTime.utc(2026, 12, 21, 20, 0), // 16:00 BO
          DateTime.utc(2026, 12, 21, 20, 10), // 16:10 BO
          DateTime.utc(2026, 12, 21, 20, 20), // 16:20 BO
        ]),
      );

      // Miércoles 2026-12-23 también incluido en días siguientes
      final miercoles = lista.where((r) => r.fecha_iso == '2026-12-23').toList();
      expect(miercoles.length, 6);
    });

    test('prioriza horarios_apoyo activos e ignora los inactivos', () {
      const becario = UsuarioModelo(
        id: 11,
        becario_id: 6,
        nombre: 'Daniel Davalos',
        correo: 'daniel@bumand.bo',
        rol: 'becario',
        token: 'tok',
        horario_semanal: {'martes': '08:00 - 12:00'},
        horarios_apoyo: [
          HorarioApoyoSesion(
            id: 1,
            dia_semana: 2,
            hora_inicio: '12:00',
            hora_fin: '16:00',
            turno: 'tarde',
            activo: true,
          ),
          HorarioApoyoSesion(
            id: 2,
            dia_semana: 3,
            hora_inicio: '08:00',
            hora_fin: '12:00',
            turno: 'mañana',
            activo: false,
          ),
        ],
      );

      // Martes 2026-12-22 07:00 BO (11:00 UTC)
      final ahora = DateTime.utc(2026, 12, 22, 11, 0);
      final lista = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 2,
      );

      final martes_asist = lista
          .where(
            (r) =>
                r.fecha_iso == '2026-12-22' &&
                r.tipo == TipoRecordatorioProgramado.asistencia,
          )
          .toList();
      expect(martes_asist.length, 3);
      expect(martes_asist.first.hora_objetivo, '12:00');
      expect(lista.where((r) => r.fecha_iso == '2026-12-23'), isEmpty);
    });

    test('usa respaldo limpio lunes a viernes cuando la sesión no tiene horario explícito', () {
      const becario = UsuarioModelo(
        id: 12,
        becario_id: 7,
        nombre: 'Edgar Alarcon',
        correo: 'edgar@bumand.bo',
        rol: 'becario',
        token: 'tok',
        horario_semanal: {},
      );

      // Domingo 2026-12-20 18:00 BO (22:00 UTC)
      final ahora = DateTime.utc(2026, 12, 20, 22, 0);
      final lista = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 2,
      );

      final lunes = lista.where((r) => r.fecha_iso == '2026-12-21').toList();
      expect(lunes.length, 6);
      expect(
        lunes.where((r) => r.tipo == TipoRecordatorioProgramado.asistencia).first.hora_objetivo,
        '08:30',
      );
      expect(
        lunes.where((r) => r.tipo == TipoRecordatorioProgramado.pasajes).first.hora_objetivo,
        '12:30',
      );
      expect(lista.where((r) => r.fecha_iso == '2026-12-20'), isEmpty);
    });

    test('programa Escuela de Líderes los viernes y consolida pasajes al cierre del día sin duplicar', () {
      const becario = UsuarioModelo(
        id: 13,
        becario_id: 8,
        nombre: 'Becario Viernes',
        correo: 'viernes@bumand.bo',
        rol: 'becario',
        token: 'tok',
        horario_semanal: {'viernes': '09:00 - 14:00'},
      );

      // Viernes 2026-12-25 07:00 BO (11:00 UTC)
      final ahora = DateTime.utc(2026, 12, 25, 11, 0);
      final lista = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: ahora,
        dias_horizonte: 0,
      );

      final asist_practicas = lista
          .where(
            (r) =>
                r.tipo == TipoRecordatorioProgramado.asistencia &&
                r.origen == OrigenJornadaRecordatorio.practicas,
          )
          .toList();
      final asist_escuela = lista
          .where(
            (r) =>
                r.tipo == TipoRecordatorioProgramado.asistencia &&
                r.origen == OrigenJornadaRecordatorio.escuela_lideres,
          )
          .toList();
      final pasajes = lista
          .where((r) => r.tipo == TipoRecordatorioProgramado.pasajes)
          .toList();

      expect(asist_practicas.length, 3);
      expect(asist_practicas.first.hora_objetivo, '09:00');
      expect(asist_escuela.length, 3);
      expect(asist_escuela.first.hora_objetivo, '14:30');
      expect(pasajes.length, 3);
      expect(pasajes.first.hora_objetivo, '16:30');
    });

    test('omite asistencia o pasajes del día cuando ya fueron registrados y procesa eventos próximos', () {
      const becario = UsuarioModelo(
        id: 14,
        becario_id: 9,
        nombre: 'Becario Con Registros',
        correo: 'reg@bumand.bo',
        rol: 'becario',
        token: 'tok',
        horario_semanal: {'lunes': '10:00 - 14:00'},
      );

      const evento_programado = Evento(
        id: 99,
        titulo: 'Acción de Servicio Solidaria',
        descripcion: 'Jornada',
        tipo_evento: 'servicio_diaconal',
        fecha: '2026-12-22',
        hora_inicio: '09:00',
        hora_fin: '12:00',
        latitud: -16.5,
        longitud: -68.15,
        radio_tolerancia_m: 100,
        direccion_referencia: 'El Alto',
        estado: 'programado',
      );

      const evento_cancelado = Evento(
        id: 100,
        titulo: 'Evento Cancelado',
        descripcion: 'No avisar',
        tipo_evento: 'reunion',
        fecha: '2026-12-22',
        hora_inicio: '15:00',
        hora_fin: '17:00',
        latitud: -16.5,
        longitud: -68.15,
        radio_tolerancia_m: 100,
        direccion_referencia: 'El Alto',
        estado: 'cancelado',
      );

      final estado = CalculadorRecordatoriosServicio.extraerEstadoRegistrosDesdeListas(
        historial_asistencias: const [
          {'fecha': '2026-12-21', 'tipo': 'practicas'},
        ],
        solicitudes_pasajes: [
          SolicitudPasajeModelo(
            id: 1,
            periodo: '2026-12',
            estado: 'borrador',
            monto_total: 5,
            monto_devolucion: 4,
            recorridos: [
              RecorridoModelo(
                id: 10,
                fecha: DateTime(2026, 12, 22),
                tramo: 'ida',
                origen: 'A',
                destino: 'B',
                tarifa: 2.5,
              ),
            ],
          ),
        ],
        eventos: const [evento_programado, evento_cancelado],
      );

      // Lunes 2026-12-21 08:00 BO (12:00 UTC)
      final ahora = DateTime.utc(2026, 12, 21, 12, 0);
      final lista = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: ahora,
        eventos_proximos: const [evento_programado, evento_cancelado],
        estado_registros: estado,
        dias_horizonte: 2,
      );

      // Lunes: ya marcó asistencia -> 0 asistencia, 3 pasajes
      expect(
        lista.where(
          (r) =>
              r.fecha_iso == '2026-12-21' &&
              r.tipo == TipoRecordatorioProgramado.asistencia,
        ),
        isEmpty,
      );
      expect(
        lista.where(
          (r) =>
              r.fecha_iso == '2026-12-21' &&
              r.tipo == TipoRecordatorioProgramado.pasajes,
        ).length,
        3,
      );

      // Martes: evento programado genera 3 asistencia, pero ya registró pasajes -> 0 pasajes; evento cancelado ignorado
      final martes_asist = lista
          .where(
            (r) =>
                r.fecha_iso == '2026-12-22' &&
                r.tipo == TipoRecordatorioProgramado.asistencia,
          )
          .toList();
      expect(martes_asist.length, 3);
      expect(martes_asist.first.evento_id, 99);
      expect(
        lista.where(
          (r) =>
              r.fecha_iso == '2026-12-22' &&
              r.tipo == TipoRecordatorioProgramado.pasajes,
        ),
        isEmpty,
      );
    });

    test('no genera recordatorios para roles no becarios y genera IDs únicos deterministas', () {
      const supervisor = UsuarioModelo(
        id: 2,
        nombre: 'Supervisor',
        correo: 'sup@bumand.bo',
        rol: 'supervisor',
        token: 'tok',
      );
      final lista_sup = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: supervisor,
        ahora_referencia: DateTime.utc(2026, 12, 21, 12, 0),
      );
      expect(lista_sup, isEmpty);

      const becario = UsuarioModelo(
        id: 20,
        becario_id: 12,
        nombre: 'Becario',
        correo: 'bec@bumand.bo',
        rol: 'becario',
        token: 'tok',
        horario_semanal: {
          'lunes': '08:00 - 12:00',
          'martes': '08:00 - 12:00',
          'miercoles': '08:00 - 12:00',
          'jueves': '08:00 - 12:00',
          'viernes': '08:00 - 12:00',
        },
      );
      final lista_a = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: DateTime.utc(2026, 12, 21, 11, 0),
        dias_horizonte: 10,
      );
      final lista_b = CalculadorRecordatoriosServicio.calcularRecordatorios(
        usuario: becario,
        ahora_referencia: DateTime.utc(2026, 12, 21, 11, 0),
        dias_horizonte: 10,
      );

      expect(lista_a, equals(lista_b));
      final ids = lista_a.map((r) => r.id).toSet();
      expect(ids.length, equals(lista_a.length));
      for (final id in ids) {
        expect(CalculadorRecordatoriosServicio.esIdRecordatorioPropio(id), isTrue);
      }
      expect(lista_a.length, lessThanOrEqualTo(CalculadorRecordatoriosServicio.MAXIMO_NOTIFICACIONES_PROGRAMADAS));
    });
  });
}

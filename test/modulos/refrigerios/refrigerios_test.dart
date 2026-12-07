import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bumand_movil/modulos/autenticacion/modelos/usuario-modelo.dart';
import 'package:bumand_movil/modulos/autenticacion/proveedores/autenticacion-proveedor.dart';
import 'package:bumand_movil/modulos/refrigerios/modelos/refrigerio-modelo.dart';
import 'package:bumand_movil/modulos/refrigerios/proveedores/refrigerios-proveedor.dart';

class _AutenticacionFalsaNotificador extends AutenticacionNotificador {
  final UsuarioModelo? _usuario;
  _AutenticacionFalsaNotificador(this._usuario);

  @override
  AutenticacionEstado build() => AutenticacionEstado(usuario: _usuario);
}

class _RefrigeriosFalsosNotificador extends RefrigeriosNotificador {
  final List<RefrigerioModelo> _iniciales;
  _RefrigeriosFalsosNotificador(this._iniciales);

  @override
  List<RefrigerioModelo> build() => _iniciales;
}

void main() {
  group('IngredienteRefrigerioModelo Tests', () {
    test('Creación y serialización JSON correcta', () {
      const ingrediente = IngredienteRefrigerioModelo(
        insumo: 'Huevos de granja',
        cantidad: '30 u',
        costo_bs: 35.50,
        pagado_por_becario_id: 1,
        pagado_por_nombre: 'María Catunta Laime',
      );

      final json = ingrediente.aJson();
      expect(json['insumo'], 'Huevos de granja');
      expect(json['costo_bs'], 35.50);
      expect(json['pagado_por_nombre'], 'María Catunta Laime');

      final deserializado = IngredienteRefrigerioModelo.deJson(json);
      expect(deserializado.insumo, 'Huevos de granja');
      expect(deserializado.costo_bs, 35.50);
      expect(deserializado.pagado_por_becario_id, 1);
      expect(deserializado.pagado_por_nombre, 'María Catunta Laime');
    });

    test('copiarCon modifica atributos correctamente', () {
      const ingrediente = IngredienteRefrigerioModelo(
        insumo: 'Pan',
        cantidad: '50 u',
        costo_bs: 40.0,
      );

      final modificado = ingrediente.copiarCon(
        costo_bs: 45.0,
        pagado_por_nombre: 'Juan Quispe',
      );

      expect(modificado.insumo, 'Pan');
      expect(modificado.costo_bs, 45.0);
      expect(modificado.pagado_por_nombre, 'Juan Quispe');
    });
  });

  group('RefrigerioModelo - Dupla y Devolución 100% Tests', () {
    const refrigerio_prueba = RefrigerioModelo(
      id: 10,
      fecha: '2026-10-30',
      evento_o_jornada: 'Viernes Formativo',
      menu_detalle: 'Sándwich de huevo',
      sede_nombre: 'Oficina Central El Alto',
      bloque: 'Bloque B',
      responsable_entrega: 'Angel Ali',
      horario_distribucion: '16:00 - 17:30',
      recogido: false,
      becario_encargado_1_id: 1,
      becario_encargado_1_nombre: 'María Catunta Laime',
      becario_encargado_2_id: 2,
      becario_encargado_2_nombre: 'Juan Carlos Quispe',
      modalidad_preparacion: 'cocina_diaconia',
      cantidad_raciones: 23,
      costo_unitario_bs: 6.0,
      costo_total_bs: 138.0,
      porcentaje_devolucion: 100,
      monto_devolucion_bs: 138.0,
      estado: 'sorteado',
      ingredientes: [
        IngredienteRefrigerioModelo(
          insumo: 'Huevos',
          cantidad: '30 u',
          costo_bs: 38.0,
          pagado_por_becario_id: 1,
          pagado_por_nombre: 'María Catunta Laime',
        ),
        IngredienteRefrigerioModelo(
          insumo: 'Pan',
          cantidad: '50 u',
          costo_bs: 40.0,
          pagado_por_becario_id: 1,
          pagado_por_nombre: 'María Catunta Laime',
        ),
        IngredienteRefrigerioModelo(
          insumo: 'Té y Café',
          cantidad: '1 pack',
          costo_bs: 30.0,
          pagado_por_becario_id: 2,
          pagado_por_nombre: 'Juan Carlos Quispe',
        ),
        IngredienteRefrigerioModelo(
          insumo: 'Tomate y condimentos',
          cantidad: 'Varios',
          costo_bs: 30.0,
          pagado_por_becario_id: 2,
          pagado_por_nombre: 'Juan Carlos Quispe',
        ),
      ],
    );

    test('esParteDeLaDupla detecta correctamente por ID y por Nombre', () {
      expect(refrigerio_prueba.esParteDeLaDupla(becario_id: 1), isTrue);
      expect(refrigerio_prueba.esParteDeLaDupla(becario_id: 2), isTrue);
      expect(refrigerio_prueba.esParteDeLaDupla(becario_id: 99), isFalse);

      expect(
        refrigerio_prueba.esParteDeLaDupla(nombre: 'María Catunta Laime'),
        isTrue,
      );
      expect(
        refrigerio_prueba.esParteDeLaDupla(nombre: 'maría catunta laime'),
        isTrue,
      );
      expect(
        refrigerio_prueba.esParteDeLaDupla(nombre: 'Pedro Perez'),
        isFalse,
      );
    });

    test('obtenerCompaneroDupla retorna el compañero correspondiente', () {
      expect(
        refrigerio_prueba.obtenerCompaneroDupla(becario_id: 1),
        'Juan Carlos Quispe',
      );
      expect(
        refrigerio_prueba.obtenerCompaneroDupla(becario_id: 2),
        'María Catunta Laime',
      );
      expect(
        refrigerio_prueba.obtenerCompaneroDupla(nombre: 'María Catunta Laime'),
        'Juan Carlos Quispe',
      );
      expect(
        refrigerio_prueba.obtenerCompaneroDupla(nombre: 'Juan Carlos Quispe'),
        'María Catunta Laime',
      );
      expect(
        refrigerio_prueba.obtenerCompaneroDupla(nombre: 'Otro Becario'),
        isNull,
      );
    });

    test('gastoPorBecario calcula con exactitud los gastos de cada integrante', () {
      final gasto_maria = refrigerio_prueba.gastoPorBecario(becario_id: 1);
      final gasto_juan = refrigerio_prueba.gastoPorBecario(becario_id: 2);

      // María pagó 38.0 + 40.0 = 78.0 Bs
      expect(gasto_maria, 78.0);
      // Juan pagó 30.0 + 30.0 = 60.0 Bs
      expect(gasto_juan, 60.0);

      // Total coincide con el costo total rendido
      expect(gasto_maria + gasto_juan, refrigerio_prueba.costo_total_bs);
    });

    test('devolucionEntregada se activa al aprobarse por administración y fijar receptor', () {
      expect(refrigerio_prueba.devolucionEntregada, isFalse);

      final aprobado = refrigerio_prueba.copiarCon(
        estado: 'aprobado_administracion',
        becario_receptor_devolucion_id: 1,
        becario_receptor_devolucion_nombre: 'María Catunta Laime',
        fecha_entrega_devolucion: '2026-10-30 17:30',
      );

      expect(aprobado.devolucionEntregada, isTrue);
      expect(aprobado.monto_devolucion_bs, 138.0);
      expect(aprobado.porcentaje_devolucion, 100);
      expect(aprobado.becario_receptor_devolucion_nombre, 'María Catunta Laime');
    });

    test('modalidadLegible y estadoLegible devuelven textos oficiales BUMAND', () {
      expect(
        refrigerio_prueba.modalidadLegible,
        'Preparado en Cocina de Diaconía',
      );
      expect(
        refrigerio_prueba.copiarCon(modalidad_preparacion: 'traido_de_casa').modalidadLegible,
        'Elaborado en Casa',
      );
      expect(
        refrigerio_prueba.copiarCon(modalidad_preparacion: 'compra_directa').modalidadLegible,
        'Compra Directa',
      );

      expect(refrigerio_prueba.estadoLegible, 'Programado');
      expect(
        refrigerio_prueba.copiarCon(estado: 'rendido_pendiente').estadoLegible,
        'Rendido (Pendiente Revisión)',
      );
      expect(
        refrigerio_prueba.copiarCon(estado: 'revisado_supervisor').estadoLegible,
        'Revisado por Mentor',
      );
      expect(
        refrigerio_prueba.copiarCon(estado: 'aprobado_administracion').estadoLegible,
        'Aprobado por Administración (Devolución 100%)',
      );
    });
  });

  group('UsuarioModelo becario_id Tests', () {
    test('UsuarioModelo.desdeJson extrae becario_id directo o desde objeto becario', () {
      final u_directo = UsuarioModelo.desdeJson({
        'id': 20,
        'becario_id': 4,
        'nombre': 'Nilda Churata',
        'correo': 'nilda@diaconia.bo',
        'rol': 'becario',
        'token': 'tok',
      });
      final u_anidado = UsuarioModelo.desdeJson({
        'id': 21,
        'nombre': 'Joel Mamani',
        'correo': 'joel@diaconia.bo',
        'rol': 'becario',
        'token': 'tok',
        'becario': {'id': 7},
      });

      expect(u_directo.becario_id, 4);
      expect(u_anidado.becario_id, 7);
    });
  });

  group('Refrigerios Riverpod Providers Tests', () {
    const lista_duplas_ejemplo = [
      RefrigerioModelo(
        id: 1,
        fecha: '2026-10-30',
        evento_o_jornada: 'Viernes Formativo 1',
        menu_detalle: 'Sándwich de huevo',
        sede_nombre: 'Oficina Central El Alto',
        bloque: 'Bloque B',
        responsable_entrega: 'Coordinación General BUMAND',
        horario_distribucion: '16:00 - 17:30',
        recogido: false,
        becario_encargado_1_id: 1,
        becario_encargado_1_nombre: 'María Catunta Laime',
        becario_encargado_2_id: 2,
        becario_encargado_2_nombre: 'Juan Carlos Quispe',
        estado: 'sorteado_programado',
        costo_total_bs: 0.0,
        monto_devolucion_bs: 0.0,
      ),
      RefrigerioModelo(
        id: 2,
        fecha: '2026-11-06',
        evento_o_jornada: 'Viernes Formativo 2',
        menu_detalle: 'Salteñas y té',
        sede_nombre: 'Oficina Central El Alto',
        bloque: 'Bloque B',
        responsable_entrega: 'Coordinación General BUMAND',
        horario_distribucion: '16:00 - 17:30',
        recogido: false,
        becario_encargado_1_id: 8,
        becario_encargado_1_nombre: 'Claudia Cabrera',
        becario_encargado_2_id: 9,
        becario_encargado_2_nombre: 'Alejandro Paredes',
        estado: 'rendido_pendiente',
        costo_total_bs: 115.0,
        monto_devolucion_bs: 115.0,
      ),
    ];

    test('turno_dupla_activo_proveedor detecta a María Catunta como encargada y oculta duplas ajenas', () {
      const becaria_maria = UsuarioModelo(
        id: 11,
        becario_id: 1,
        nombre: 'María Catunta Laime',
        correo: 'maria@diaconia.bo',
        rol: 'becario',
        token: 'tok',
      );
      final contenedor = ProviderContainer(
        overrides: [
          autenticacion_proveedor.overrideWith(() => _AutenticacionFalsaNotificador(becaria_maria)),
          refrigerios_proveedor.overrideWith(() => _RefrigeriosFalsosNotificador(lista_duplas_ejemplo)),
        ],
      );
      addTearDown(contenedor.dispose);

      final visibles = contenedor.read(refrigerios_filtrados_proveedor);
      final activo = contenedor.read(refrigerio_activo_hoy_proveedor);
      final turno = contenedor.read(turno_dupla_activo_proveedor);

      expect(visibles.length, 1);
      expect(visibles.first.id, 1);
      expect(activo?.id, 1);
      expect(turno.es_encargado, isTrue);
      expect(turno.companero_nombre, 'Juan Carlos Quispe');
      expect(turno.mi_nombre, 'María Catunta Laime');
      expect(turno.refrigerio?.cantidad_raciones, 23);
      expect(turno.refrigerio?.porcentaje_devolucion, 100);
    });

    test('becario fuera de dupla no ve historial ajeno ni puede ver turno activo aunque busque por nombre', () {
      const becario_externo = UsuarioModelo(
        id: 13,
        becario_id: 3,
        nombre: 'Carlos Luna',
        correo: 'carlos@diaconia.bo',
        rol: 'becario',
        token: 'tok',
      );
      final contenedor = ProviderContainer(
        overrides: [
          autenticacion_proveedor.overrideWith(() => _AutenticacionFalsaNotificador(becario_externo)),
          refrigerios_proveedor.overrideWith(() => _RefrigeriosFalsosNotificador(lista_duplas_ejemplo)),
        ],
      );
      addTearDown(contenedor.dispose);

      contenedor
          .read(filtro_busqueda_refrigerios_proveedor.notifier)
          .actualizar('Claudia Cabrera');

      expect(contenedor.read(refrigerios_filtrados_proveedor), isEmpty);
      expect(contenedor.read(refrigerio_activo_hoy_proveedor), isNull);
      expect(contenedor.read(total_refrigerios_programados_proveedor), 0);
      expect(contenedor.read(turno_dupla_activo_proveedor).es_encargado, isFalse);
    });

    test('administrador no colisiona con becario_encargado_1_id en turno_dupla_activo_proveedor', () {
      const admin = UsuarioModelo(
        id: 1,
        nombre: 'Daniel Davalos Admin',
        correo: 'admin@diaconia.bo',
        rol: 'administrador',
        token: 'tok',
      );
      final contenedor = ProviderContainer(
        overrides: [
          autenticacion_proveedor.overrideWith(() => _AutenticacionFalsaNotificador(admin)),
          refrigerios_proveedor.overrideWith(() => _RefrigeriosFalsosNotificador(lista_duplas_ejemplo)),
        ],
      );
      addTearDown(contenedor.dispose);

      final turno = contenedor.read(turno_dupla_activo_proveedor);
      expect(turno.es_encargado, isFalse);
      expect(contenedor.read(refrigerios_filtrados_proveedor).length, 2);
    });

    test('RefrigeriosNotificador.aprobarDevolucion registra receptor único del 100%', () {
      const becaria_maria = UsuarioModelo(
        id: 11,
        becario_id: 1,
        nombre: 'María Catunta Laime',
        correo: 'maria@diaconia.bo',
        rol: 'becario',
        token: 'tok',
      );
      final contenedor = ProviderContainer(
        overrides: [
          autenticacion_proveedor.overrideWith(() => _AutenticacionFalsaNotificador(becaria_maria)),
          refrigerios_proveedor.overrideWith(() => _RefrigeriosFalsosNotificador(lista_duplas_ejemplo)),
        ],
      );
      addTearDown(contenedor.dispose);

      final notificador = contenedor.read(refrigerios_proveedor.notifier);

      notificador.aprobarDevolucion(
        id: 1,
        becario_receptor_id: 1,
        becario_receptor_nombre: 'María Catunta Laime',
        fecha_entrega: '2026-10-30 17:30',
      );

      final lista_actualizada = contenedor.read(refrigerios_proveedor);
      final ref_actualizado = lista_actualizada.firstWhere((r) => r.id == 1);

      expect(ref_actualizado.estado, 'aprobado_administracion');
      expect(ref_actualizado.devolucionEntregada, isTrue);
      expect(ref_actualizado.becario_receptor_devolucion_id, 1);
      expect(ref_actualizado.becario_receptor_devolucion_nombre, 'María Catunta Laime');
    });

    test('filtro_busqueda_refrigerios_proveedor filtra por compañero dentro de las duplas del becario', () {
      const becaria_claudia = UsuarioModelo(
        id: 18,
        becario_id: 8,
        nombre: 'Claudia Cabrera',
        correo: 'claudia@diaconia.bo',
        rol: 'becario',
        token: 'tok',
      );
      final contenedor = ProviderContainer(
        overrides: [
          autenticacion_proveedor.overrideWith(() => _AutenticacionFalsaNotificador(becaria_claudia)),
          refrigerios_proveedor.overrideWith(() => _RefrigeriosFalsosNotificador(lista_duplas_ejemplo)),
        ],
      );
      addTearDown(contenedor.dispose);

      contenedor
          .read(filtro_busqueda_refrigerios_proveedor.notifier)
          .actualizar('Alejandro Paredes');

      final filtrados = contenedor.read(refrigerios_filtrados_proveedor);
      expect(filtrados.length, 1);
      expect(filtrados.first.becario_encargado_1_nombre, 'Claudia Cabrera');
    });
  });
}

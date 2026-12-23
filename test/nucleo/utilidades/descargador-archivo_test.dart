import 'package:bumand_movil/nucleo/utilidades/descargador_archivo.dart';
import 'package:bumand_movil/nucleo/utilidades/descargador_archivo_io.dart'
    as descargador_io;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const canal = MethodChannel('bo.bumand/descargas');

  setUp(() {
    descargador_io.depurar_forzar_android_descargas = true;
  });

  tearDown(() {
    descargador_io.depurar_forzar_android_descargas = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  group('Descargador de archivos nativo Android (bo.bumand/descargas)', () {
    test(
      'guardarArchivoEnDescargas invoca guardarEnDescargas y retorna URI + Descargas/BUMAND',
      () async {
        MethodCall? llamada_capturada;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, (llamada) async {
          llamada_capturada = llamada;
          return {
            'exito': true,
            'uri': 'content://media/external_primary/downloads/123',
            'ruta_visible': 'Descargas/BUMAND/Formulario_F03_Daniel.pdf',
          };
        });

        final resultado = await guardarArchivoEnDescargas(
          [37, 80, 68, 70, 45],
          'Formulario F03 Daniel.pdf',
          mime_type: 'application/pdf',
        );

        expect(resultado.exito, isTrue);
        expect(resultado.uri, 'content://media/external_primary/downloads/123');
        expect(
          resultado.ruta_visible,
          'Descargas/BUMAND/Formulario_F03_Daniel.pdf',
        );
        expect(llamada_capturada?.method, 'guardarEnDescargas');
        final argumentos = Map<String, dynamic>.from(
          llamada_capturada!.arguments as Map,
        );
        expect(argumentos['nombre_archivo'], 'Formulario_F03_Daniel.pdf');
        expect(argumentos['mime_type'], 'application/pdf');
        expect(argumentos['bytes'], isA<Uint8List>());
      },
    );

    test(
      'guardarArchivoEnDescargas NO cae a Directory.systemTemp cuando el canal nativo falla',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, (llamada) async {
          throw PlatformException(
            code: 'MEDIASTORE_ERROR',
            message: 'Sin espacio de almacenamiento',
          );
        });

        final resultado = await guardarArchivoEnDescargas(
          [37, 80, 68, 70, 45],
          'Formulario_F03_Error.pdf',
        );

        expect(resultado.exito, isFalse);
        expect(resultado.uri, isNull);
        expect(resultado.ruta_visible, isNull);
        expect(resultado.error, contains('Sin espacio'));
      },
    );

    test(
      'guardarBytesPdfConRuta devuelve null cuando falta el plugin nativo sin mentir con ruta temporal',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, null);

        final ruta = await guardarBytesPdfConRuta(
          [37, 80, 68, 70, 45],
          'Formulario_F03_SinPlugin.pdf',
        );

        expect(ruta, isNull);
      },
    );

    test(
      'abrirArchivoDescargado y compartirArchivoDescargado invocan el canal nativo y soportan fallos sin lanzar excepciones',
      () async {
        final metodos = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, (llamada) async {
          metodos.add(llamada.method);
          if (llamada.method == 'abrirArchivo') return true;
          if (llamada.method == 'compartirArchivo') return true;
          return false;
        });

        final abierto = await abrirArchivoDescargado(
          'content://media/external_primary/downloads/123',
          'application/pdf',
        );
        final compartido = await compartirArchivoDescargado(
          'content://media/external_primary/downloads/123',
          'Formulario_F03_Daniel.pdf',
          'application/pdf',
        );

        expect(abierto, isTrue);
        expect(compartido, isTrue);
        expect(metodos, ['abrirArchivo', 'compartirArchivo']);

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, null);

        expect(
          await abrirArchivoDescargado(
            'content://media/external_primary/downloads/123',
            'application/pdf',
          ),
          isFalse,
        );
        expect(
          await compartirArchivoDescargado(
            'content://media/external_primary/downloads/123',
            'Formulario_F03_Daniel.pdf',
            'application/pdf',
          ),
          isFalse,
        );
      },
    );
  });
}

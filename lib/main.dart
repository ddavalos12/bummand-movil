import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'nucleo/tema/tema.dart';
import 'modulos/autenticacion/pantallas/inicio-sesion-pantalla.dart';
import 'modulos/justificaciones/pantallas/permisos-pantalla.dart';
import 'modulos/devocionales/pantallas/devocionales-pantalla.dart';
import 'modulos/notificaciones/proveedores/recordatorios-proveedor.dart';
import 'modulos/notificaciones/servicios/recordatorios-locales-servicio.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final servicio_recordatorios = RecordatoriosLocalesServicio();
  await servicio_recordatorios.inicializar();
  runApp(
    ProviderScope(
      overrides: [
        recordatorios_locales_servicio_proveedor
            .overrideWithValue(servicio_recordatorios),
      ],
      child: const BumandApp(),
    ),
  );
}

class BumandApp extends ConsumerStatefulWidget {
  const BumandApp({super.key});

  @override
  ConsumerState<BumandApp> createState() => _BumandAppState();
}

class _BumandAppState extends ConsumerState<BumandApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(sincronizador_recordatorios_proveedor.notifier)
            .sincronizar(solicitar_permisos: true),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(
        ref.read(sincronizador_recordatorios_proveedor.notifier).sincronizar(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BUMAND',
      debugShowCheckedModeBanner: false,
      theme: BumandTema.temaClaro,
      home: const InicioSesionPantalla(),
      routes: {
        '/permisos': (context) => const PermisosPantalla(),
        '/citas': (context) => const DevocionalesPantalla(),
      },
    );
  }
}

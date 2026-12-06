import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../../../nucleo/utilidades/resultado.dart';

class EstadoBiometria {
  final bool dispositivo_compatible;
  final bool biometria_disponible;
  final bool cuenta_vinculada;
  final String? correo_vinculado;
  final String? nombre_vinculado;

  const EstadoBiometria({
    this.dispositivo_compatible = false,
    this.biometria_disponible = false,
    this.cuenta_vinculada = false,
    this.correo_vinculado,
    this.nombre_vinculado,
  });

  bool get puedeIngresarConHuella =>
      dispositivo_compatible && biometria_disponible && cuenta_vinculada;
}

class CredencialesBiometricas {
  final String correo;
  final String contrasena;
  final String? token;

  const CredencialesBiometricas({
    required this.correo,
    required this.contrasena,
    this.token,
  });
}

class BiometriaServicio {
  static const String CODIGO_CANCELADO = 'BIOMETRIA_CANCELADA';

  static const String _CLAVE_BIOMETRIA_HABILITADA =
      'bumand_biometria_habilitada';
  static const String _CLAVE_CORREO_SEGURO = 'bumand_biometria_correo';
  static const String _CLAVE_CONTRASENA_SEGURA = 'bumand_biometria_contrasena';
  static const String _CLAVE_NOMBRE_SEGURO = 'bumand_biometria_nombre';
  static const String _CLAVE_TOKEN_SEGURO = 'bumand_biometria_token';

  final LocalAuthentication _autenticacion_local;
  final FlutterSecureStorage _almacenamiento_seguro;

  BiometriaServicio({
    LocalAuthentication? autenticacion_local,
    FlutterSecureStorage? almacenamiento_seguro,
  })  : _autenticacion_local = autenticacion_local ?? LocalAuthentication(),
        _almacenamiento_seguro =
            almacenamiento_seguro ?? const FlutterSecureStorage();

  Future<EstadoBiometria> obtenerEstado() async {
    bool dispositivo_compatible = false;
    bool biometria_disponible = false;

    try {
      final soporta_biometria =
          await _autenticacion_local.canCheckBiometrics;
      final dispositivo_soportado =
          await _autenticacion_local.isDeviceSupported();
      dispositivo_compatible = soporta_biometria || dispositivo_soportado;

      if (dispositivo_compatible) {
        final tipos = await _autenticacion_local.getAvailableBiometrics();
        biometria_disponible = tipos.isNotEmpty || dispositivo_soportado;
      }
    } catch (_) {
      return const EstadoBiometria();
    }

    String? habilitada;
    String? correo;
    String? contrasena;
    String? nombre;

    try {
      habilitada = await _almacenamiento_seguro.read(
        key: _CLAVE_BIOMETRIA_HABILITADA,
      );
      correo = await _almacenamiento_seguro.read(key: _CLAVE_CORREO_SEGURO);
      contrasena = await _almacenamiento_seguro.read(
        key: _CLAVE_CONTRASENA_SEGURA,
      );
      nombre = await _almacenamiento_seguro.read(key: _CLAVE_NOMBRE_SEGURO);
    } catch (_) {
      return EstadoBiometria(
        dispositivo_compatible: dispositivo_compatible,
        biometria_disponible: biometria_disponible,
      );
    }

    final cuenta_vinculada = habilitada == 'true' &&
        correo != null &&
        correo.trim().isNotEmpty &&
        contrasena != null &&
        contrasena.isNotEmpty;

    return EstadoBiometria(
      dispositivo_compatible: dispositivo_compatible,
      biometria_disponible: biometria_disponible,
      cuenta_vinculada: cuenta_vinculada,
      correo_vinculado: cuenta_vinculada ? correo : null,
      nombre_vinculado: cuenta_vinculada ? nombre : null,
    );
  }

  Future<void> guardarCredencialesSeguras({
    required String correo,
    required String contrasena,
    required String token,
    required String nombre,
  }) async {
    final correo_limpio = correo.trim();
    if (correo_limpio.isEmpty || contrasena.isEmpty) return;

    try {
      await _almacenamiento_seguro.write(
        key: _CLAVE_BIOMETRIA_HABILITADA,
        value: 'true',
      );
      await _almacenamiento_seguro.write(
        key: _CLAVE_CORREO_SEGURO,
        value: correo_limpio,
      );
      await _almacenamiento_seguro.write(
        key: _CLAVE_CONTRASENA_SEGURA,
        value: contrasena,
      );
      await _almacenamiento_seguro.write(
        key: _CLAVE_TOKEN_SEGURO,
        value: token,
      );
      await _almacenamiento_seguro.write(
        key: _CLAVE_NOMBRE_SEGURO,
        value: nombre.trim(),
      );
    } catch (_) {}
  }

  Future<void> actualizarContrasenaSegura(String nueva_contrasena) async {
    if (nueva_contrasena.isEmpty) return;
    try {
      final habilitada = await _almacenamiento_seguro.read(
        key: _CLAVE_BIOMETRIA_HABILITADA,
      );
      if (habilitada == 'true') {
        await _almacenamiento_seguro.write(
          key: _CLAVE_CONTRASENA_SEGURA,
          value: nueva_contrasena,
        );
      }
    } catch (_) {}
  }

  Future<void> limpiarCredencialesSeguras() async {
    try {
      await _almacenamiento_seguro.delete(key: _CLAVE_BIOMETRIA_HABILITADA);
      await _almacenamiento_seguro.delete(key: _CLAVE_CORREO_SEGURO);
      await _almacenamiento_seguro.delete(key: _CLAVE_CONTRASENA_SEGURA);
      await _almacenamiento_seguro.delete(key: _CLAVE_TOKEN_SEGURO);
      await _almacenamiento_seguro.delete(key: _CLAVE_NOMBRE_SEGURO);
    } catch (_) {}
  }

  Future<Resultado<CredencialesBiometricas>>
      autenticarYObtenerCredenciales() async {
    final estado = await obtenerEstado();
    if (!estado.dispositivo_compatible) {
      return Resultado.fallido(
        'Este dispositivo no cuenta con soporte biométrico disponible.',
      );
    }
    if (!estado.biometria_disponible) {
      return Resultado.fallido(
        'Configura tu huella digital o desbloqueo biométrico en los ajustes del dispositivo.',
      );
    }
    if (!estado.cuenta_vinculada) {
      return Resultado.fallido(
        'Inicia sesión primero con tu correo y contraseña para vincular tu huella digital.',
      );
    }

    try {
      final autenticado = await _autenticacion_local.authenticate(
        localizedReason:
            'Verifica tu huella digital para ingresar a tu cuenta BUMAND',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );

      if (!autenticado) {
        return Resultado.fallido(CODIGO_CANCELADO);
      }
    } on LocalAuthException catch (e) {
      return Resultado.fallido(_traducirErrorBiometria(e.code));
    } on PlatformException catch (_) {
      return Resultado.fallido(
        'No se pudo validar tu huella digital. Intenta nuevamente o ingresa con tu correo y contraseña.',
      );
    } catch (_) {
      return Resultado.fallido(
        'Ocurrió un inconveniente con el sensor biométrico. Ingresa con tu correo y contraseña.',
      );
    }

    try {
      final correo = await _almacenamiento_seguro.read(
        key: _CLAVE_CORREO_SEGURO,
      );
      final contrasena = await _almacenamiento_seguro.read(
        key: _CLAVE_CONTRASENA_SEGURA,
      );
      final token = await _almacenamiento_seguro.read(
        key: _CLAVE_TOKEN_SEGURO,
      );

      if (correo == null ||
          correo.trim().isEmpty ||
          contrasena == null ||
          contrasena.isEmpty) {
        return Resultado.fallido(
          'Tu huella necesita vincularse nuevamente. Inicia sesión con tu correo y contraseña.',
        );
      }

      return Resultado.exitoso(
        CredencialesBiometricas(
          correo: correo.trim(),
          contrasena: contrasena,
          token: token,
        ),
      );
    } catch (_) {
      return Resultado.fallido(
        'No se pudieron recuperar tus credenciales seguras. Ingresa con tu correo y contraseña.',
      );
    }
  }

  String _traducirErrorBiometria(LocalAuthExceptionCode codigo) {
    switch (codigo) {
      case LocalAuthExceptionCode.userCanceled:
      case LocalAuthExceptionCode.systemCanceled:
      case LocalAuthExceptionCode.timeout:
        return CODIGO_CANCELADO;
      case LocalAuthExceptionCode.noBiometricsEnrolled:
      case LocalAuthExceptionCode.noCredentialsSet:
        return 'No tienes una huella digital registrada en tu dispositivo. Configúrala en Ajustes.';
      case LocalAuthExceptionCode.noBiometricHardware:
      case LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
        return 'El sensor biométrico no está disponible en este momento.';
      case LocalAuthExceptionCode.temporaryLockout:
        return 'Demasiados intentos fallidos. Espera unos segundos o ingresa con tu contraseña.';
      case LocalAuthExceptionCode.biometricLockout:
        return 'El sensor biométrico está bloqueado temporalmente. Desbloquea tu teléfono o ingresa con tu contraseña.';
      case LocalAuthExceptionCode.userRequestedFallback:
        return 'Ingresa con tu correo y contraseña.';
      case LocalAuthExceptionCode.authInProgress:
        return 'Ya hay una verificación biométrica en curso.';
      case LocalAuthExceptionCode.uiUnavailable:
      case LocalAuthExceptionCode.deviceError:
      case LocalAuthExceptionCode.unknownError:
        return 'No se pudo completar la verificación biométrica. Ingresa con tu correo y contraseña.';
    }
  }
}

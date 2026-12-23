package com.bumand.bumand_movil

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CANAL_DESCARGAS = "bo.bumand/descargas"
        private const val SUBCARPETA_DESCARGAS = "BUMAND"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CANAL_DESCARGAS,
        ).setMethodCallHandler { llamada, resultado ->
            when (llamada.method) {
                "guardarEnDescargas" -> manejarGuardarEnDescargas(llamada, resultado)
                "abrirArchivo" -> manejarAbrirArchivo(llamada, resultado)
                "compartirArchivo" -> manejarCompartirArchivo(llamada, resultado)
                else -> resultado.notImplemented()
            }
        }
    }

    private fun manejarGuardarEnDescargas(
        llamada: MethodCall,
        resultado: MethodChannel.Result,
    ) {
        val bytes = llamada.argument<ByteArray>("bytes")
        val nombreRaw = llamada.argument<String>("nombre_archivo")
        val mimeType = llamada.argument<String>("mime_type") ?: "application/pdf"

        if (bytes == null || bytes.isEmpty() || nombreRaw.isNullOrBlank()) {
            resultado.success(
                mapOf(
                    "exito" to false,
                    "error" to "Datos inválidos para guardar el archivo.",
                ),
            )
            return
        }

        val nombreSeguro = nombreRaw.trim().replace(Regex("[^a-zA-Z0-9._-]"), "_")

        Thread {
            val respuesta = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    guardarConMediaStore(bytes, nombreSeguro, mimeType)
                } else {
                    guardarEnAndroid9(bytes, nombreSeguro, mimeType)
                }
            } catch (e: Exception) {
                mapOf(
                    "exito" to false,
                    "error" to (e.localizedMessage ?: "No se pudo guardar el archivo en Descargas/BUMAND."),
                )
            }
            runOnUiThread {
                resultado.success(respuesta)
            }
        }.start()
    }

    private fun guardarConMediaStore(
        bytes: ByteArray,
        nombreArchivo: String,
        mimeType: String,
    ): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return guardarEnAndroid9(bytes, nombreArchivo, mimeType)
        }

        val rutaRelativa = "${Environment.DIRECTORY_DOWNLOADS}/$SUBCARPETA_DESCARGAS"
        val valores = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, nombreArchivo)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, rutaRelativa)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }

        val resolver = applicationContext.contentResolver
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, valores)
            ?: return mapOf(
                "exito" to false,
                "error" to "No se pudo crear el archivo en Descargas/BUMAND.",
            )

        try {
            resolver.openOutputStream(uri)?.use { flujo ->
                flujo.write(bytes)
                flujo.flush()
            } ?: throw IllegalStateException("No se pudo abrir el flujo de escritura.")

            val valoresFinales = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            resolver.update(uri, valoresFinales, null, null)

            var nombreFinal = nombreArchivo
            resolver.query(
                uri,
                arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val indice = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
                    if (indice >= 0) {
                        val valor = cursor.getString(indice)
                        if (!valor.isNullOrBlank()) {
                            nombreFinal = valor
                        }
                    }
                }
            }

            return mapOf(
                "exito" to true,
                "uri" to uri.toString(),
                "ruta_visible" to "Descargas/$SUBCARPETA_DESCARGAS/$nombreFinal",
            )
        } catch (e: Exception) {
            try {
                resolver.delete(uri, null, null)
            } catch (_: Exception) {
            }
            return mapOf(
                "exito" to false,
                "error" to (e.localizedMessage ?: "Error al escribir el archivo en MediaStore."),
            )
        }
    }

    @Suppress("DEPRECATION")
    private fun guardarEnAndroid9(
        bytes: ByteArray,
        nombreArchivo: String,
        mimeType: String,
    ): Map<String, Any?> {
        val directorioPublico = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            SUBCARPETA_DESCARGAS,
        )

        var archivoGuardado: File? = null
        var esPublico = false

        try {
            if (!directorioPublico.exists()) {
                directorioPublico.mkdirs()
            }
            if (directorioPublico.exists() && directorioPublico.canWrite()) {
                val destino = File(directorioPublico, nombreArchivo)
                FileOutputStream(destino).use { flujo ->
                    flujo.write(bytes)
                    flujo.flush()
                }
                archivoGuardado = destino
                esPublico = true
            }
        } catch (_: Exception) {
            archivoGuardado = null
        }

        if (archivoGuardado == null) {
            val baseApp = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                ?: return mapOf(
                    "exito" to false,
                    "error" to "No se encontró un directorio de descargas disponible.",
                )
            val directorioApp = File(baseApp, SUBCARPETA_DESCARGAS)
            if (!directorioApp.exists()) {
                directorioApp.mkdirs()
            }
            val destinoApp = File(directorioApp, nombreArchivo)
            FileOutputStream(destinoApp).use { flujo ->
                flujo.write(bytes)
                flujo.flush()
            }
            archivoGuardado = destinoApp
        }

        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(archivoGuardado.absolutePath),
            arrayOf(mimeType),
            null,
        )

        val uriProvider = FileProvider.getUriForFile(
            applicationContext,
            "${applicationContext.packageName}.descargas.fileprovider",
            archivoGuardado,
        )

        val rutaVisible = if (esPublico) {
            "Descargas/$SUBCARPETA_DESCARGAS/$nombreArchivo"
        } else {
            "Archivos de BUMAND/Descargas/$SUBCARPETA_DESCARGAS/$nombreArchivo"
        }

        return mapOf(
            "exito" to true,
            "uri" to uriProvider.toString(),
            "ruta_visible" to rutaVisible,
        )
    }

    private fun manejarAbrirArchivo(
        llamada: MethodCall,
        resultado: MethodChannel.Result,
    ) {
        val uriTexto = llamada.argument<String>("uri")
        val mimeType = llamada.argument<String>("mime_type") ?: "application/pdf"
        if (uriTexto.isNullOrBlank()) {
            resultado.success(false)
            return
        }

        try {
            val uri = Uri.parse(uriTexto)
            val intento = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intento)
            resultado.success(true)
        } catch (_: ActivityNotFoundException) {
            resultado.success(false)
        } catch (_: Exception) {
            resultado.success(false)
        }
    }

    private fun manejarCompartirArchivo(
        llamada: MethodCall,
        resultado: MethodChannel.Result,
    ) {
        val uriTexto = llamada.argument<String>("uri")
        val nombreArchivo = llamada.argument<String>("nombre_archivo") ?: "documento.pdf"
        val mimeType = llamada.argument<String>("mime_type") ?: "application/pdf"
        if (uriTexto.isNullOrBlank()) {
            resultado.success(false)
            return
        }

        try {
            val uri = Uri.parse(uriTexto)
            val intentoEnvio = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, nombreArchivo)
                putExtra(Intent.EXTRA_TITLE, nombreArchivo)
                clipData = ClipData.newRawUri(nombreArchivo, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val selector = Intent.createChooser(intentoEnvio, "Compartir $nombreArchivo").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(selector)
            resultado.success(true)
        } catch (_: Exception) {
            resultado.success(false)
        }
    }
}

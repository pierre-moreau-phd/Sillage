package com.peetstudio.sillage

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Activité unique de Sillage. Reçoit aussi les fichiers partagés depuis une autre application
 * (ACTION_SEND, ACTION_SEND_MULTIPLE, ACTION_VIEW) : chaque flux content:// dont le nom finit par
 * .fit, .gpx ou .tcx (éventuellement .gz) est copié dans le cache, puis le code Dart est prévenu
 * par le canal « sillage/share » ; il relève les fichiers par « take ».
 */
class MainActivity : FlutterActivity() {
    private val pending = mutableListOf<Map<String, String?>>()
    private val io = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> result.success(take())
                    "openInGarminConnect" -> openInGarminConnect(call.arguments as String, result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recréée (processus relancé) : l'intention a déjà été reçue.
        if (savedInstanceState == null) receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receive(intent)
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private fun openInGarminConnect(path: String, result: MethodChannel.Result) = try {
        result.success(GarminConnect.open(this, path))
    } catch (e: Exception) {
        result.error("open", e.message, null)
    }

    private fun take(): List<Map<String, String?>> =
        synchronized(pending) { pending.toList().also { pending.clear() } }

    /** Copie les fichiers de [intent] hors du fil de l'interface, puis prévient Dart. */
    private fun receive(intent: Intent?) {
        val uris = intent?.let(::urisOf).orEmpty()
        if (uris.isEmpty()) return
        io.execute {
            val received = uris.map(::copy)
            synchronized(pending) { pending.addAll(received) }
            runOnUiThread { channel?.invokeMethod("received", null) }
        }
    }

    @Suppress("DEPRECATION")
    private fun urisOf(intent: Intent): List<Uri> = when (intent.action) {
        Intent.ACTION_SEND -> listOfNotNull(
            if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            },
        )
        Intent.ACTION_SEND_MULTIPLE -> (
            if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            }
        ).orEmpty()
        Intent.ACTION_VIEW -> listOfNotNull(intent.data)
        else -> emptyList()
    }

    /**
     * Copie [uri] dans cache/shared/<horodatage>/<nom> ; un nom d'un autre type n'est pas lu
     * (filtre des envois en application/octet-stream).
     */
    private fun copy(uri: Uri): Map<String, String?> {
        val name = displayName(uri)
        val lower = name.lowercase()
        if (EXTENSIONS.none { lower.endsWith(it) || lower.endsWith("$it.gz") }) {
            return mapOf("name" to name, "path" to null, "error" to "unsupported")
        }
        return try {
            val dir = File(File(cacheDir, "shared"), System.nanoTime().toString())
            dir.mkdirs()
            val target = File(dir, name)
            var total = 0L
            contentResolver.openInputStream(uri)!!.use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        total += n
                        // Flux trop gros ou sans fin (relecture S4 2.1) : copie arrêtée.
                        if (total > MAX_BYTES) break
                        output.write(buffer, 0, n)
                    }
                }
            }
            if (total > MAX_BYTES) {
                dir.deleteRecursively()
                return mapOf("name" to name, "path" to null, "error" to "tooLarge")
            }
            mapOf("name" to name, "path" to target.absolutePath, "error" to null)
        } catch (e: Exception) {
            mapOf("name" to name, "path" to null, "error" to "unreadable")
        }
    }

    /** Nom affiché du fichier, sans séparateur de dossier. */
    private fun displayName(uri: Uri): String {
        val fromProvider = try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        } catch (e: Exception) {
            null
        }
        val raw = fromProvider ?: uri.lastPathSegment ?: "fichier"
        return raw.substringAfterLast('/').replace('\\', '_').trimStart('.').ifEmpty { "fichier" }
    }

    companion object {
        private const val CHANNEL = "sillage/share"
        private val EXTENSIONS = listOf(".fit", ".gpx", ".tcx")

        /** Plafond d'un fichier partagé : même valeur que `maxImportBytes` côté Dart. */
        private const val MAX_BYTES = 64L * 1024 * 1024
    }
}

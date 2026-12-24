package dev.aantekening.aantekening

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The app's one window, and what only the phone's system can do for it
 * (ADR 65): letting it read the notes folder, which a sync app keeps in
 * shared storage, and opening a file in another app.
 *
 * Its other half is lib/src/reading/phone.dart.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aantekening/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "mayReadFiles" -> result.success(Environment.isExternalStorageManager())
                    "askToReadFiles" -> {
                        askToReadFiles()
                        result.success(null)
                    }
                    "openFile" -> result.success(
                        openFile(
                            call.argument<String>("path")!!,
                            call.argument<String>("mimeType")!!,
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
    }

    /** Shows this app's own switch for it, or the list of every app's. */
    private fun askToReadFiles() {
        try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.fromParts("package", packageName, null),
                ),
            )
        } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
        }
    }

    /** Whether an app was found to open the file at [path], only to read. */
    private fun openFile(path: String, mimeType: String): Boolean {
        val uri = FileProvider.getUriForFile(this, "$packageName.files", File(path))
        val open = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, mimeType)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return try {
            startActivity(open)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}

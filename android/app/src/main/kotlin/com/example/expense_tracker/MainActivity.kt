package com.example.expense_tracker

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.InputStreamReader

class MainActivity : FlutterActivity() {
    private val CHANNEL = "expense_tracker/file_picker"
    private val PICK_FILE_REQUEST_CODE = 42201
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "pickJsonFile") {
                if (pendingResult != null) {
                    result.error("BUSY", "File picker is already active", null)
                    return@setMethodCallHandler
                }
                pendingResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "text/json", "application/octet-stream"))
                }
                try {
                    startActivityForResult(intent, PICK_FILE_REQUEST_CODE)
                } catch (e: Exception) {
                    pendingResult = null
                    result.error("UNAVAILABLE", "Cannot open file picker: ${e.localizedMessage}", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PICK_FILE_REQUEST_CODE) {
            val result = pendingResult
            pendingResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri: Uri = data.data!!
                try {
                    val inputStream = contentResolver.openInputStream(uri)
                        ?: throw java.io.IOException("Unable to open selected file")
                    val maxBytes = 20 * 1024 * 1024 // 20 MB safety cap
                    val buffer = ByteArray(8192)
                    val out = java.io.ByteArrayOutputStream()
                    var total = 0
                    inputStream.use { stream ->
                        while (true) {
                            val read = stream.read(buffer)
                            if (read == -1) break
                            total += read
                            if (total > maxBytes) {
                                throw java.io.IOException("Backup file exceeds maximum allowed size (20 MB)")
                            }
                            out.write(buffer, 0, read)
                        }
                    }
                    val content = out.toString(Charsets.UTF_8.name())
                    result?.success(content)
                } catch (e: Exception) {
                    result?.error("READ_ERROR", "Failed to read file: ${e.localizedMessage}", null)
                }
            } else {
                // User cancelled or no file selected
                result?.success(null)
            }
        }
    }
}

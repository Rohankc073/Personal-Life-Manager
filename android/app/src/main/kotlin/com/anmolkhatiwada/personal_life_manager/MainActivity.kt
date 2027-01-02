package com.anmolkhatiwada.personal_life_manager

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CHANNEL = "com.anmolkhatiwada.personal_life_manager/bundled_models"
        private const val ASSET_ROOT = "bundled_models"
        private const val COPY_BUFFER_BYTES = 64 * 1024
        private val extractLock = Any()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasBundledModels" -> {
                        val entries = assets.list(ASSET_ROOT) ?: emptyArray()
                        result.success(entries.isNotEmpty())
                    }
                    "extractBundledModels" -> {
                        val targetRoot = call.argument<String>("targetRoot")
                        if (targetRoot.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "targetRoot is required", null)
                            return@setMethodCallHandler
                        }
                        val mainHandler = Handler(Looper.getMainLooper())
                        Thread {
                            try {
                                val extracted = synchronized(extractLock) {
                                    extractAll(ASSET_ROOT, File(targetRoot, "models"))
                                }
                                mainHandler.post { result.success(extracted) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "EXTRACT_FAILED",
                                        e.message ?: "Failed to extract bundled models",
                                        null,
                                    )
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun extractAll(assetDir: String, destDir: File): List<String> {
        val entries = assets.list(assetDir) ?: return emptyList()
        val extracted = mutableListOf<String>()
        for (name in entries) {
            val childAssetPath = "$assetDir/$name"
            val grandChildren = assets.list(childAssetPath)
            if (grandChildren != null && grandChildren.isNotEmpty()) {
                extracted += extractAll(childAssetPath, File(destDir, name))
                continue
            }
            val destFile = File(destDir, name)
            val expectedLength = try {
                assets.openFd(childAssetPath).use { it.length }
            } catch (_: Exception) {
                -1L
            }
            if (destFile.exists() && expectedLength > 0L && destFile.length() == expectedLength) {
                continue
            }
            destDir.mkdirs()
            val partFile = File(destDir, "$name.part")
            try {
                assets.open(childAssetPath).use { input ->
                    FileOutputStream(partFile).use { output ->
                        val buffer = ByteArray(COPY_BUFFER_BYTES)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                        }
                        output.fd.sync()
                    }
                }
                if (destFile.exists()) destFile.delete()
                if (!partFile.renameTo(destFile)) {
                    throw IllegalStateException("Could not rename ${partFile.name} to ${destFile.name}")
                }
                extracted += destFile.absolutePath
            } catch (e: Exception) {
                if (partFile.exists()) partFile.delete()
                throw e
            }
        }
        return extracted
    }
}

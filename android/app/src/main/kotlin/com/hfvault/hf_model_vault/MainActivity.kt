package com.hfvault.hf_model_vault

import android.content.Intent
import android.os.Build
import android.os.StatFs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "com.hfvault/platform"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateForeground" -> {
                        val title = call.argument<String>("title") ?: "HF Vault"
                        val text = call.argument<String>("text") ?: "Downloading..."
                        val progress = call.argument<Int>("progress") ?: -1
                        val intent = Intent(this, DownloadForegroundService::class.java).apply {
                            action = DownloadForegroundService.ACTION_UPDATE
                            putExtra(DownloadForegroundService.EXTRA_TITLE, title)
                            putExtra(DownloadForegroundService.EXTRA_TEXT, text)
                            putExtra(DownloadForegroundService.EXTRA_PROGRESS, progress)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    }
                    "stopForeground" -> {
                        val intent = Intent(this, DownloadForegroundService::class.java).apply {
                            action = DownloadForegroundService.ACTION_STOP
                        }
                        startService(intent)
                        result.success(true)
                    }
                    "getFreeBytes" -> {
                        val path = call.argument<String>("path") ?: "/storage/emulated/0"
                        try {
                            var probe = File(path)
                            while (!probe.exists() && probe.parentFile != null) {
                                probe = probe.parentFile!!
                            }
                            val stat = StatFs(probe.absolutePath)
                            result.success(stat.availableBytes)
                        } catch (_: Exception) {
                            result.success(-1L)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

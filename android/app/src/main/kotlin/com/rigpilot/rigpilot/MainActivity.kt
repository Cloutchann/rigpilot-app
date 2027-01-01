package com.rigpilot.rigpilot

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val updaterChannel = "com.rigpilot.rigpilot/updater"
    private val ttsChannel = "com.rigpilot.rigpilot/tts"
    private val mainHandler = Handler(Looper.getMainLooper())

    private var mediaPlayer: MediaPlayer? = null
    private var pendingAudioResult: MethodChannel.Result? = null

    private var tts: TextToSpeech? = null
    private var ttsReady: Boolean = false
    private var pendingSpeakResult: MethodChannel.Result? = null
    private var pendingSpeakText: String? = null
    private var pendingSpeakSpeed: Float = 1.0f

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppInfo" -> {
                        try {
                            val pkgInfo = getPackageInfoCompat()
                            val updatesDir = File(cacheDir, "updates").apply { mkdirs() }
                            result.success(
                                mapOf(
                                    "versionName" to (pkgInfo.versionName ?: "1.0.0"),
                                    "buildNumber" to PackageInfoCompat.getLongVersionCode(pkgInfo).toInt(),
                                    "updatesDir" to updatesDir.absolutePath
                                )
                            )
                        } catch (e: Exception) {
                            result.error("APP_INFO_ERROR", e.message, null)
                        }
                    }

                    "canInstallPackages" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }

                    "openInstallPermissionSettings" -> {
                        try {
                            openUnknownSourcesSettings()
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.message, null)
                        }
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "APK path is required.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val updatesDir = File(cacheDir, "updates").apply { mkdirs() }
                            val apkFile = File(path)
                            if (!apkFile.exists()) {
                                result.error("FILE_NOT_FOUND", "Downloaded APK not found.", null)
                                return@setMethodCallHandler
                            }
                            val canonicalRoot = updatesDir.canonicalPath
                            val canonicalTarget = apkFile.canonicalPath
                            if (!canonicalTarget.startsWith(canonicalRoot + File.separator)) {
                                result.error("INVALID_PATH", "APK must reside inside the updates cache directory.", null)
                                return@setMethodCallHandler
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                openUnknownSourcesSettings()
                                result.success("permission_required")
                                return@setMethodCallHandler
                            }
                            val apkUri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                apkFile
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(installIntent)
                            result.success("launched")
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ttsChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getTtsCacheDir" -> {
                        try {
                            val ttsDir = File(cacheDir, "tts").apply { mkdirs() }
                            result.success(ttsDir.absolutePath)
                        } catch (e: Exception) {
                            result.error("TTS_CACHE_ERROR", e.message, null)
                        }
                    }

                    "playAudioFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Audio path is required.", null)
                            return@setMethodCallHandler
                        }
                        playAudioFile(path, result)
                    }

                    "speakLocal" -> {
                        val text = call.argument<String>("text")
                        val speed = (call.argument<Number>("speed")?.toFloat() ?: 1.0f)
                            .coerceIn(0.5f, 2.0f)
                        if (text.isNullOrBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        speakLocal(text, speed, result)
                    }

                    "stop" -> {
                        stopAllTts()
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun playAudioFile(path: String, result: MethodChannel.Result) {
        stopAllTts()
        try {
            val ttsDir = File(cacheDir, "tts").apply { mkdirs() }
            val audioFile = File(path)
            if (!audioFile.exists()) {
                result.success(false)
                return
            }
            val canonicalRoot = ttsDir.canonicalPath
            val canonicalTarget = audioFile.canonicalPath
            if (!canonicalTarget.startsWith(canonicalRoot + File.separator)) {
                result.error("INVALID_PATH", "Audio file must reside inside the tts cache directory.", null)
                return
            }

            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                setDataSource(canonicalTarget)
                setOnCompletionListener { mp ->
                    val pending = pendingAudioResult
                    pendingAudioResult = null
                    if (mediaPlayer === mp) mediaPlayer = null
                    mp.release()
                    pending?.success(true)
                }
                setOnErrorListener { mp, _, _ ->
                    val pending = pendingAudioResult
                    pendingAudioResult = null
                    if (mediaPlayer === mp) mediaPlayer = null
                    mp.release()
                    pending?.success(false)
                    true
                }
                prepare()
                start()
            }
            mediaPlayer = player
            pendingAudioResult = result
        } catch (_: Exception) {
            releaseMediaPlayer()
            result.success(false)
        }
    }

    private fun speakLocal(text: String, speed: Float, result: MethodChannel.Result) {
        stopAllTts()
        pendingSpeakResult = result
        pendingSpeakText = text
        pendingSpeakSpeed = speed

        if (tts == null) {
            tts = TextToSpeech(this) { status ->
                mainHandler.post {
                    if (status == TextToSpeech.SUCCESS) {
                        ttsReady = true
                        tts?.language = Locale.getDefault()
                        tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                            override fun onStart(utteranceId: String?) {}

                            override fun onDone(utteranceId: String?) {
                                mainHandler.post {
                                    val pending = pendingSpeakResult
                                    pendingSpeakResult = null
                                    pending?.success(true)
                                }
                            }

                            @Deprecated("Deprecated in Java")
                            override fun onError(utteranceId: String?) {
                                mainHandler.post {
                                    val pending = pendingSpeakResult
                                    pendingSpeakResult = null
                                    pending?.success(false)
                                }
                            }

                            override fun onError(utteranceId: String?, errorCode: Int) {
                                mainHandler.post {
                                    val pending = pendingSpeakResult
                                    pendingSpeakResult = null
                                    pending?.success(false)
                                }
                            }
                        })
                        val queuedText = pendingSpeakText
                        val queuedSpeed = pendingSpeakSpeed
                        pendingSpeakText = null
                        if (!queuedText.isNullOrBlank()) {
                            runLocalUtterance(queuedText, queuedSpeed)
                        }
                    } else {
                        ttsReady = false
                        val pending = pendingSpeakResult
                        pendingSpeakResult = null
                        pendingSpeakText = null
                        pending?.success(false)
                    }
                }
            }
            return
        }

        if (ttsReady) {
            pendingSpeakText = null
            runLocalUtterance(text, speed)
        }
    }

    private fun runLocalUtterance(text: String, speed: Float) {
        val engine = tts ?: run {
            val pending = pendingSpeakResult
            pendingSpeakResult = null
            pending?.success(false)
            return
        }
        engine.setSpeechRate(speed)
        val utteranceId = UUID.randomUUID().toString()
        val code = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, utteranceId)
        if (code != TextToSpeech.SUCCESS) {
            val pending = pendingSpeakResult
            pendingSpeakResult = null
            pending?.success(false)
        }
    }

    private fun releaseMediaPlayer() {
        val mp = mediaPlayer
        mediaPlayer = null
        if (mp != null) {
            try {
                if (mp.isPlaying) mp.stop()
            } catch (_: Exception) {
            }
            try {
                mp.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun stopAllTts() {
        releaseMediaPlayer()
        val audioPending = pendingAudioResult
        pendingAudioResult = null
        audioPending?.success(false)

        pendingSpeakText = null
        try {
            tts?.stop()
        } catch (_: Exception) {
        }
        val speakPending = pendingSpeakResult
        pendingSpeakResult = null
        speakPending?.success(false)
    }

    override fun onDestroy() {
        stopAllTts()
        try {
            tts?.shutdown()
        } catch (_: Exception) {
        }
        tts = null
        ttsReady = false
        super.onDestroy()
    }

    private fun getPackageInfoCompat(): PackageInfo {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(0)
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
    }

    private fun openUnknownSourcesSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        }
    }
}

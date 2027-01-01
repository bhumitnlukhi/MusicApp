package com.bestminders.melofy

import android.Manifest
import android.content.ContentUris
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.bestminders.melofy.voice.MediaVolume
import com.bestminders.melofy.voice.VoiceMicrophone
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : AudioServiceActivity() {
    private val CHANNEL = "com.bestminders.music_app/local_audio"
    private val WIDGET_CHANNEL = "com.bestminders.music_app/widget"
    private val PERMISSION_REQUEST_CODE = 1001
    // Calls waiting for the one permission dialog. All get the same answer.
    private val pendingResults = mutableListOf<MethodChannel.Result>()
    private var voiceMicrophone: VoiceMicrophone? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android 12+: the system splash (same emblem as launch_background)
        // cross-fades into the native launch screen underneath, which in turn
        // hands off to the Dart splash. Without this the system plays its own
        // exit animation and the launcher icon can flash.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.animate()
                    .alpha(0f)
                    .setDuration(220L)
                    .withEndAction { splashScreenView.remove() }
                    .start()
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MediaVolume.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        voiceMicrophone = VoiceMicrophone(this, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "updateWidgetState") {
                val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                MusicWidgetProvider.updatePlaybackState(applicationContext, isPlaying)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermission" -> {
                    result.success(hasAudioPermission())
                }
                "requestPermission" -> {
                    if (hasAudioPermission()) {
                        result.success(true)
                    } else {
                        pendingResults.add(result)
                        if (pendingResults.size == 1) requestAudioPermission()
                    }
                }
                "getLocalAudio" -> {
                    if (hasAudioPermission()) {
                        // A large library takes a while, so keep it off the UI thread.
                        thread {
                            val tracks = queryLocalAudio()
                            runOnUiThread { result.success(tracks) }
                        }
                    } else {
                        result.error("PERMISSION_DENIED", "Storage permission required", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // The microphone is never kept while the app is off screen.
    override fun onStart() {
        super.onStart()
        voiceMicrophone?.onAppStart()
    }

    override fun onStop() {
        voiceMicrophone?.stopForBackground()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voiceMicrophone?.release()
        voiceMicrophone = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun hasAudioPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_AUDIO) == PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestAudioPermission() {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        ActivityCompat.requestPermissions(this, arrayOf(permission), PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        voiceMicrophone?.onRequestPermissionsResult(requestCode)
        if (requestCode == PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingResults.forEach { it.success(granted) }
            pendingResults.clear()
        }
    }

    private fun queryLocalAudio(): List<Map<String, Any>> {
        val trackList = mutableListOf<Map<String, Any>>()
        val uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION
        )
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0"
        val sortOrder = "${MediaStore.Audio.Media.TITLE} ASC"

        try {
            contentResolver.query(uri, projection, selection, null, sortOrder)?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)

                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idCol)
                    val title = cursor.getString(titleCol) ?: "Unknown"
                    val artist = cursor.getString(artistCol) ?: "Unknown Artist"
                    val album = cursor.getString(albumCol) ?: "Device Audio"
                    val duration = cursor.getLong(durationCol)
                    val contentUri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)

                    trackList.add(
                        mapOf(
                            "id" to id.toString(),
                            "title" to title,
                            "artist" to artist,
                            "album" to album,
                            "duration" to duration,
                            "uri" to contentUri.toString()
                        )
                    )
                }
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
        return trackList
    }
}

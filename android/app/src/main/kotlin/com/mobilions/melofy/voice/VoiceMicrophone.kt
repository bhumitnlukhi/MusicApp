package com.bestminders.melofy.voice

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

private const val SAMPLE_RATE = 16000

// 50 ms of 16 bit mono audio, so levels arrive 20 times a second.
private const val CHUNK_BYTES = SAMPLE_RATE / 20 * 2
private const val PERMISSION_REQUEST = 1002

/**
 * The one owner of the microphone. Audio is sent to Dart in memory and is
 * never written to disk or logged.
 */
class VoiceMicrophone(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private class Session(val record: AudioRecord) {
        @Volatile var running = true
        var reader: Thread? = null
        var silencedCallback: AudioManager.AudioRecordingCallback? = null
    }

    private val main = Handler(Looper.getMainLooper())
    private val audio = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager
    private val waiting = mutableListOf<MethodChannel.Result>()
    private var sink: EventChannel.EventSink? = null
    private var session: Session? = null

    // True between the activity's onStart and onStop.
    private var visible = false

    init {
        MethodChannel(messenger, "melofy/voice/control").setMethodCallHandler(this)
        EventChannel(messenger, "melofy/voice/events").setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestPermission" -> requestPermission(result)
            "openSettings" -> {
                activity.startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", activity.packageName, null),
                    ),
                )
                result.success(null)
            }
            // Not part of Android backups.
            "modelDirectory" -> result.success(File(activity.noBackupFilesDir, "voice").path)
            "freeBytes" -> result.success(StatFs(activity.noBackupFilesDir.path).availableBytes)
            else -> result.notImplemented()
        }
    }

    // Listening starts when Dart subscribes and ends when it cancels.
    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        release()
        sink = events
        start()
    }

    override fun onCancel(arguments: Any?) {
        release()
        sink = null
    }

    fun onAppStart() {
        visible = true
    }

    /** The app left the screen: free the microphone and end the stream. */
    fun stopForBackground() {
        visible = false
        release()
        sink?.endOfStream()
        sink = null
    }

    private fun granted() = ContextCompat.checkSelfPermission(
        activity,
        Manifest.permission.RECORD_AUDIO,
    ) == PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (granted()) {
            result.success(true)
            return
        }
        waiting.add(result)
        if (waiting.size == 1) {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                PERMISSION_REQUEST,
            )
        }
    }

    fun onRequestPermissionsResult(requestCode: Int) {
        if (requestCode != PERMISSION_REQUEST) return
        val allowed = granted()
        waiting.forEach { it.success(allowed) }
        waiting.clear()
    }

    private fun inCall() = audio.mode == AudioManager.MODE_IN_CALL ||
        audio.mode == AudioManager.MODE_IN_COMMUNICATION ||
        audio.mode == AudioManager.MODE_RINGTONE

    private fun fail(code: String) {
        release()
        sink?.error(code, null, null)
        sink?.endOfStream()
        sink = null
    }

    @SuppressLint("MissingPermission")
    private fun start() {
        // Dart can ask late, after the model has loaded. Never record off screen.
        if (!visible) {
            sink?.endOfStream()
            sink = null
            return
        }
        if (!granted()) return fail("blocked")
        if (inCall()) return fail("busy")
        val smallest = AudioRecord.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        val record = try {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(smallest, CHUNK_BYTES * 8),
            )
        } catch (e: Exception) {
            return fail("error")
        }
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            return fail("busy")
        }
        try {
            record.startRecording()
        } catch (e: IllegalStateException) {
            record.release()
            return fail("busy")
        }
        if (record.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            record.release()
            return fail("busy")
        }
        val current = Session(record)
        session = current
        watchSilencing(current)
        current.reader = thread(name = "voice-mic") { read(current) }
    }

    /** Android 10 and later hand silence to one of two apps that record. */
    private fun watchSilencing(current: Session) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val callback = object : AudioManager.AudioRecordingCallback() {
            override fun onRecordingConfigChanged(configs: MutableList<AudioRecordingConfiguration>) {
                val silenced = configs.any {
                    it.clientAudioSessionId == current.record.audioSessionId && it.isClientSilenced
                }
                if (silenced && session === current) fail("busy")
            }
        }
        current.silencedCallback = callback
        audio.registerAudioRecordingCallback(callback, main)
    }

    private fun read(current: Session) {
        val id = current.record.audioSessionId
        val echo = if (AcousticEchoCanceler.isAvailable()) AcousticEchoCanceler.create(id) else null
        val noise = if (NoiseSuppressor.isAvailable()) NoiseSuppressor.create(id) else null
        echo?.enabled = true
        noise?.enabled = true
        val buffer = ByteArray(CHUNK_BYTES)
        var filled = 0
        try {
            while (current.running) {
                val count = current.record.read(buffer, filled, CHUNK_BYTES - filled)
                if (count <= 0) {
                    if (current.running) {
                        main.post { if (session === current) fail("error") }
                    }
                    break
                }
                filled += count
                if (filled < CHUNK_BYTES) continue
                filled = 0
                val chunk = buffer.copyOf()
                main.post {
                    if (session !== current) return@post
                    if (inCall()) fail("busy") else sink?.success(chunk)
                }
            }
        } finally {
            buffer.fill(0)
            echo?.release()
            noise?.release()
        }
    }

    /** Safe to call at any time. The microphone is free when this returns. */
    fun release() {
        val current = session ?: return
        session = null
        current.running = false
        current.silencedCallback?.let { audio.unregisterAudioRecordingCallback(it) }
        // Stopping unblocks a pending read.
        runCatching { current.record.stop() }
        current.reader?.join(500)
        current.record.release()
    }
}

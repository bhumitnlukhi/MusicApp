package com.bestminders.melofy.voice

import android.content.Context
import android.media.AudioManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

/** Android media volume for voice commands, as 0..1. */
object MediaVolume {
    private const val CHANNEL = "com.bestminders.music_app/volume"

    fun register(messenger: BinaryMessenger, context: Context) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getVolume" -> result.success(read(audio))
                "setVolume" -> {
                    val wanted = call.argument<Double>("volume")
                    if (wanted == null) {
                        result.error("bad_argument", "volume is missing", null)
                    } else {
                        write(audio, wanted)
                        result.success(read(audio))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun read(audio: AudioManager): Double {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        return audio.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
    }

    /** A request for louder or softer always moves at least one step. */
    private fun write(audio: AudioManager, wanted: Double) {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val current = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
        val target = wanted.coerceIn(0.0, 1.0) * max
        var index = target.roundToInt()
        if (index == current) {
            // Half a percent of slack, so asking for the same value stays put.
            val slack = 0.005 * max
            if (target > current + slack) index = current + 1
            if (target < current - slack) index = current - 1
        }
        try {
            audio.setStreamVolume(
                AudioManager.STREAM_MUSIC,
                index.coerceIn(0, max),
                AudioManager.FLAG_SHOW_UI,
            )
        } catch (e: SecurityException) {
            // Do Not Disturb can forbid the change. The old value is returned.
        }
    }
}

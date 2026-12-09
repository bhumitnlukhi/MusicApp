# Keep stack traces readable in Play Console after R8 obfuscation.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
-keepattributes Signature,*Annotation*,Exceptions,InnerClasses,EnclosingMethod

# Flutter's embedding references Play Core deferred-component classes that are
# not packaged in a standard app bundle. R8 should ignore those references.
-dontwarn com.google.android.play.core.**

# Background playback (just_audio_background / audio_service) is started from
# the manifest and uses reflection for the media service.
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }

# Dio / OkHttp platform warnings that are not present on Android.
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**

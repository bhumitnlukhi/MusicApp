// The platform interface is a dependency of just_audio, only needed here.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:music_app/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An in-memory audio engine, so that player logic can run without a device.
class FakeJustAudio extends JustAudioPlatform {
  FakePlayer? player;

  static FakeJustAudio install() {
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'com.ryanheise.audio_session',
      'com.bestminders.music_app/widget',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => null,
      );
    }
    final fake = FakeJustAudio();
    JustAudioPlatform.instance = fake;
    return fake;
  }

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async =>
      player = FakePlayer(request.id);

  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async => DisposePlayerResponse();

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
    DisposeAllPlayersRequest request,
  ) async => DisposeAllPlayersResponse();
}

class FakePlayer extends AudioPlayerPlatform {
  FakePlayer(super.id);

  static const length = Duration(minutes: 3);

  final _events = StreamController<PlaybackEventMessage>.broadcast();
  final loads = <LoadRequest>[];
  List<String> sources = [];
  int index = 0;
  Duration position = Duration.zero;
  Completer<PlayResponse>? _playing;

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  void emit({
    ProcessingStateMessage state = ProcessingStateMessage.ready,
    int? errorCode,
  }) {
    _events.add(
      PlaybackEventMessage(
        processingState: state,
        updateTime: DateTime.now(),
        updatePosition: position,
        bufferedPosition: position,
        duration: length,
        icyMetadata: null,
        currentIndex: index,
        androidAudioSessionId: null,
        errorCode: errorCode,
        errorMessage: errorCode == null ? null : 'failed',
      ),
    );
  }

  /// The song reaches its end and the next one starts.
  Future<void> finishSong() async {
    position = length;
    emit();
    await settle();
    index++;
    position = Duration.zero;
    emit();
    await settle();
  }

  static Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  static String _uri(AudioSourceMessage m) => (m as UriAudioSourceMessage).uri;

  /// The next songs cannot be fetched.
  bool failLoads = false;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    if (failLoads) {
      throw PlatformException(code: '2', message: 'Source error');
    }
    loads.add(request);
    final list = request.audioSourceMessage as ConcatenatingAudioSourceMessage;
    sources = list.children.map(_uri).toList();
    index = request.initialIndex ?? 0;
    position = request.initialPosition ?? Duration.zero;
    emit();
    return LoadResponse(duration: length);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) {
    // Like the real engine, this completes only when playback stops.
    return (_playing = Completer<PlayResponse>()).future;
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    if (_playing?.isCompleted == false) _playing!.complete(PlayResponse());
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    index = request.index ?? index;
    position = request.position ?? Duration.zero;
    emit();
    return SeekResponse();
  }

  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(
    ConcatenatingInsertAllRequest request,
  ) async {
    sources.insertAll(request.index, request.children.map(_uri));
    if (request.index <= index && sources.length > 1) index++;
    emit();
    return ConcatenatingInsertAllResponse();
  }

  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(
    ConcatenatingRemoveRangeRequest request,
  ) async {
    sources.removeRange(request.startIndex, request.endIndex);
    emit();
    return ConcatenatingRemoveRangeResponse();
  }

  @override
  Future<ConcatenatingMoveResponse> concatenatingMove(
    ConcatenatingMoveRequest request,
  ) async {
    sources.insert(request.newIndex, sources.removeAt(request.currentIndex));
    emit();
    return ConcatenatingMoveResponse();
  }

  /// Every volume asked for, newest last.
  List<double> volumes = [];

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async {
    volumes.add(request.volume);
    return SetVolumeResponse();
  }

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();

  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async =>
      SetPitchResponse();

  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
    SetSkipSilenceRequest request,
  ) async => SetSkipSilenceResponse();

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async => SetShuffleModeResponse();

  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
    SetShuffleOrderRequest request,
  ) async => SetShuffleOrderResponse();

  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
    SetAndroidAudioAttributesRequest request,
  ) async => SetAndroidAudioAttributesResponse();

  @override
  Future<SetAutomaticallyWaitsToMinimizeStallingResponse>
  setAutomaticallyWaitsToMinimizeStalling(
    SetAutomaticallyWaitsToMinimizeStallingRequest request,
  ) async => SetAutomaticallyWaitsToMinimizeStallingResponse();

  @override
  Future<AudioEffectSetEnabledResponse> audioEffectSetEnabled(
    AudioEffectSetEnabledRequest request,
  ) async => AudioEffectSetEnabledResponse();

  @override
  Future<AndroidEqualizerGetParametersResponse> androidEqualizerGetParameters(
    AndroidEqualizerGetParametersRequest request,
  ) async => AndroidEqualizerGetParametersResponse(
    parameters: AndroidEqualizerParametersMessage(
      minDecibels: -12,
      maxDecibels: 12,
      bands: [],
    ),
  );

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async =>
      DisposeResponse();
}

/// Catalog-like tracks whose urls carry a bitrate tag.
List<Track> fakeTracks(int count) => [
  for (var i = 0; i < count; i++)
    Track(
      id: 't$i',
      title: 'Song $i',
      artist: 'Artist',
      album: 'Album',
      albumId: 'a',
      imageUrl: '',
      streamUrl: 'http://stream/$i/song_320.mp4',
      duration: FakePlayer.length,
    ),
];

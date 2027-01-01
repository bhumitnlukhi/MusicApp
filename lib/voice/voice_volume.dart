import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../state/player_controller.dart';

/// Volume for spoken requests. Changes the phone's media volume, so that
/// "volume up" works when the app is already at full. Where the phone has no
/// such channel, the in-app volume is used.
class VoiceVolume {
  VoiceVolume(this._player);

  static const channel = MethodChannel('com.bestminders.music_app/volume');

  /// About three steps of Android's media volume.
  static const step = 0.2;

  final PlayerController _player;

  /// The volume 0..1, before a change.
  Future<double> current() async {
    try {
      final volume = await channel.invokeMethod<double>('getVolume');
      if (volume != null) return volume;
    } on MissingPluginException {
      // No phone volume here.
    } on PlatformException {
      // The phone refused.
    }
    return _player.userVolume;
  }

  /// Returns the volume now in use. Never goes to silence, and a request for
  /// softer never makes a very low or muted phone louder.
  Future<double> set(double volume) async {
    final now = await current();
    const least = PlayerController.minUserVolume;
    final floor = volume < now ? math.min(least, now) : least;
    final wanted = math.min(1.0, math.max(floor, volume));
    if (wanted == now) return now;
    try {
      final now = await channel.invokeMethod<double>('setVolume', {
        'volume': wanted,
      });
      if (now != null) return now;
    } on MissingPluginException {
      // No phone volume here.
    } on PlatformException {
      // The phone refused.
    }
    await _player.setUserVolume(wanted);
    return _player.userVolume;
  }
}

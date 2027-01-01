import 'package:flutter/material.dart';

import '../../voice/voice_controller.dart';
import '../navigation.dart';

/// Opens the screen a spoken request asked for. [context] is the navigator's
/// own context, since the voice sheet is already gone.
void goToVoiceDestination(BuildContext context, VoiceDestination destination) {
  void showTab(ShellTab tab) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    shellTabRequest.value = tab;
  }

  switch (destination) {
    case OpenHome():
      showTab(ShellTab.home);
    case OpenLibrary():
      showTab(ShellTab.library);
    case OpenLiked():
      context.openLiked();
    case OpenPlayer():
      // Never a second player on top of the first one.
      Navigator.of(context).popUntil((route) => route.isFirst);
      context.openNowPlaying();
    case OpenLyrics():
      context.openLyrics();
    case OpenQueue():
      context.openQueue();
    case OpenSettings():
      context.openSettings();
    case OpenSearch(:final query):
      context.openSearch(query);
  }
}

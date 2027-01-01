import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../voice/voice_controller.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import 'voice_sheet.dart';

const voiceButtonLabel = 'Talk to Melofy';

/// False on phones without a voice engine, and where no controller is
/// provided. No voice UI is shown then.
bool voiceSupported(BuildContext context) =>
    context.select<VoiceController?, bool>((v) => v?.isSupported ?? false);

/// The round microphone button. [blurred] is for the one that floats over
/// scrolling content beside the navigation bar.
class VoiceButton extends StatelessWidget {
  const VoiceButton({super.key, this.blurred = false, this.onTap});

  final bool blurred;

  /// Defaults to opening the voice sheet.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    void tap() => onTap == null ? openVoice(context) : onTap!();
    if (!blurred) {
      return GlassIconButton(
        Icons.mic_rounded,
        tooltip: voiceButtonLabel,
        size: 56,
        color: p.accentText,
        onTap: tap,
      );
    }
    return SizedBox.square(
      dimension: 56,
      child: GlassBar(
        child: Material(
          type: MaterialType.transparency,
          child: IconBtn(
            Icons.mic_rounded,
            tooltip: voiceButtonLabel,
            color: p.accentText,
            size: 24,
            onTap: tap,
          ),
        ),
      ),
    );
  }
}

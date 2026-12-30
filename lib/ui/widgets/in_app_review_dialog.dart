import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/in_app_review_controller.dart';

/// Clean in-app review bottom sheet modal.
class InAppReviewDialog extends StatefulWidget {
  const InAppReviewDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const InAppReviewDialog(),
    );
  }

  @override
  State<InAppReviewDialog> createState() => _InAppReviewDialogState();
}

class _InAppReviewDialogState extends State<InAppReviewDialog> {
  int _rating = 5;
  bool _submitted = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final controller = context.read<InAppReviewController>();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: p.border),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.paddingOf(context).bottom + 20,
      ),
      child: _submitted
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Icon(Icons.favorite_rounded, color: p.accent, size: 48),
                const SizedBox(height: 12),
                Text(
                  'Thank You!',
                  style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
                ),
                const SizedBox(height: 6),
                Text(
                  'Your feedback helps us make Melofy even better.',
                  textAlign: TextAlign.center,
                  style: AppText.ui(13, color: p.muted),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: AppColors.paper,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      'Done',
                      style: AppText.ui(14, weight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.star_rounded,
                        color: p.accent,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enjoying Melofy?',
                            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
                          ),
                          Text(
                            'Tap a star to rate your experience',
                            style: AppText.ui(12.5, color: p.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        GestureDetector(
                          onTap: () => setState(() => _rating = i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Icon(
                              i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                              color: i <= _rating ? p.accent : p.muted,
                              size: 38,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () {
                          controller.remindLater();
                          Navigator.of(context).pop();
                        },
                        child: Text(
                          'Remind Later',
                          style: AppText.ui(13, color: p.muted, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: AppColors.paper,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          controller.triggerNativeReview(userAsked: true);
                          setState(() => _submitted = true);
                        },
                        child: Text(
                          'Submit Rating',
                          style: AppText.ui(14, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

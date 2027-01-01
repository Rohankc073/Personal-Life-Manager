import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Single prominent universal audio button docked above the navigation bar.
/// Accepts any voice/text intent (Journal, Khata, Reminder, Decision) and
/// classifies it dynamically.
class MicFab extends StatelessWidget {
  const MicFab({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          'Speak anything. Detects journal, khata, or reminder automatically.',
      child: Material(
        color: AppTheme.slate,
        elevation: 0,
        shape: const StadiumBorder(
          side: BorderSide(color: AppTheme.gold, width: 1.5),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const StadiumBorder(),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.mic_rounded, color: AppTheme.gold, size: 24),
                SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Speak anything',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

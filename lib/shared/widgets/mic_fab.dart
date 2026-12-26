import 'package:flutter/material.dart';

class MicFab extends StatelessWidget {
  const MicFab({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FloatingActionButton.large(
    onPressed: onPressed,
    tooltip: 'Speak or type',
    child: const Icon(Icons.mic),
  );
}

import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';

class VaultScreen extends StatelessWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vault')),
      body: const ComingSoonView(
        icon: Icons.folder_special_rounded,
        accentColor: AppTheme.accentBlue,
        accentBackground: AppTheme.accentBlueBg,
        title: 'Encrypted Document Vault',
        subtitle:
            'Scan bills, receipts, warranties, and important IDs securely on '
            'this phone—searchable even offline.',
        highlights: [
          (
            icon: Icons.document_scanner_outlined,
            title: 'Camera & gallery scanner',
            detail:
                'Capture bills and documents in one tap with instant local '
                'AES-256 encryption.',
          ),
          (
            icon: Icons.translate_outlined,
            title: 'Offline Hindi & English OCR',
            detail:
                'Read amounts, dates, and text on-device using lightweight '
                'Devanagari + Latin recognition.',
          ),
          (
            icon: Icons.link_outlined,
            title: 'Smart tagging & Khata link',
            detail:
                'Find old bills fast and log extracted amounts straight into '
                'your Khata or daily timeline.',
          ),
          (
            icon: Icons.fingerprint_outlined,
            title: 'App lock protection',
            detail:
                'Keep sensitive IDs and warranties behind PIN and biometric '
                'verification.',
          ),
        ],
        footerNote: 'Everything stays encrypted locally on your device.',
      ),
    );
  }
}

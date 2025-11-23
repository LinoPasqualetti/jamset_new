import 'package:flutter/material.dart';
import 'package:jamset_new/main.dart'; // Importa main.dart per accedere alla navigatorKey globale
import 'package:jamset_new/platform/opener_platform_interface.dart';

class AndroidOpener implements OpenerPlatformInterface {
  @override
  Future<void> openPdf({
    required String filePath,
    required int page,
    BuildContext? context,
  }) async {
    final navigatorState = navigatorKey.currentState;
    if (navigatorState != null) {
      navigatorState.push(
        MaterialPageRoute(
          builder: (context) => PdfViewerAndroidScreen(
            filePath: filePath,
            initialPage: page,
          ),
        ),
      );
    }
  }
}


import 'package:flutter/widgets.dart';

class SplashProvider extends ChangeNotifier {
  Future<bool> verifyConnection() async {
    debugPrint('Offline mode active - skipping server ping');
    return true;
  }
}

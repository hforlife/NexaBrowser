import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Liens échangés avec les autres apps (côté Android : LinksChannel.kt).
///
///  - entrants : NexaBrowser choisi pour ouvrir un lien, ou texte partagé vers lui ;
///  - sortants : liens « intent:// » qui ouvrent une app installée ou le Play Store.
class LinkService {
  static const MethodChannel _channel = MethodChannel('nexa_browser/links');

  final StreamController<String> _incoming = StreamController<String>.broadcast();

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// Liens reçus pendant que l'app est ouverte.
  Stream<String> get incoming => _incoming.stream;

  /// Prépare la réception et retourne le lien qui a lancé l'app (ou null).
  ///
  /// Le gestionnaire est installé AVANT de demander le lien de démarrage :
  /// un lien arrivé entre-temps ne peut pas être perdu.
  Future<String?> start() async {
    if (!isSupported) return null;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'openLink' && call.arguments is String) _incoming.add(call.arguments as String);
      return null;
    });
    try {
      return await _channel.invokeMethod<String>('initialLink');
    } on PlatformException catch (e) {
      debugPrint('Lien de démarrage illisible : ${e.message}');
      return null;
    }
  }

  /// Ouvre l'app visée par un lien « intent:// ». Faux si elle n'est pas installée.
  Future<bool> openIntentUri(String uri) => _invokeBool('openIntentUri', {'uri': uri});

  /// Ouvre la fiche Play Store de l'app. Faux si le Play Store est absent.
  Future<bool> openStore(String packageName) => _invokeBool('openStore', {'package': packageName});

  Future<bool> _invokeBool(String method, Map<String, Object> arguments) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on PlatformException catch (e) {
      debugPrint('$method : ${e.message}');
      return false;
    }
  }
}

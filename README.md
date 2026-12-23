# NexaBrowser

Navigateur mobile léger (Flutter) pensé pour l'Afrique : **bloqueur de publicités**, **économie de données**, **détection et téléchargement de vidéos**.

## Fonctionnalités (v0.1)

| | |
|---|---|
| 🌐 Navigation | barre d'adresse intelligente (adresse ou recherche), onglets (12 max), tirer pour actualiser, bouton retour Android |
| 🧭 Navigateur par défaut | ouvre les liens touchés dans WhatsApp, Facebook… ; « Partager » un lien ou un texte vers NexaBrowser |
| 🗂 Onglets | rouverts au démarrage (seule la page affichée est rechargée) ; 3 pages au plus gardées en mémoire, les autres rechargées quand on y revient ; page rechargée (et non plus app fermée) si Android arrête le moteur de rendu faute de mémoire |
| 🕶 Onglets privés | ni historique ni cache conservés, jamais rouverts au démarrage ; les cookies restent partagés avec les autres onglets (limite d'Android WebView) |
| 🛡 Bloqueur de pubs | blocage réseau par domaine (Android) + masquage des emplacements vides ; liste de base intégrée, liste complète (~150 000 domaines) téléchargeable dans Paramètres ; compteur de pubs bloquées par page |
| 📉 Économie de données | images non chargées, vidéos sans lecture automatique |
| 🎬 Détection vidéo | MP4/WEBM/MP3… et flux HLS (.m3u8), via le réseau et les balises `<video>` (y compris dans les iframes) ; bouton flottant avec compteur |
| ⬇️ Téléchargements | moteur natif Android : continue app fermée (service au premier plan), notifications avec Pause / Reprendre / Annuler, 2 simultanés, reprise HTTP Range, nouvel essai automatique et reprise au retour du réseau, HLS (TS, fMP4, audio séparé) converti en `.mp4` sans réencodage |
| ⭐ Favoris, 🕘 Historique | SQLite, recherche dans l'historique |
| 🖥 Version ordinateur | bascule à la volée |
| 🔗 Liens externes | WhatsApp, téléphone, e-mail ; `intent://` : l'app si elle est installée, sinon la page de secours du site, sinon la fiche Play Store |

YouTube est volontairement exclu du téléchargement (règlement Google Play).

## Installation

Prérequis : Flutter installé (`flutter doctor` sans erreur pour Android).

```bash
cd NexaBrowser
bash setup.sh     # vérifie Flutter et installe les dépendances
flutter test      # tests unitaires (URL, bloqueur, détection vidéo, HLS)
flutter run       # sur un téléphone Android branché ou un émulateur
```

Les dossiers `android/` et `ios/` sont dans le dépôt avec tous leurs réglages : ne pas relancer `flutter create .`.

APK de test : `flutter build apk --release --split-per-abi` → `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (téléphones récents) ou `app-armeabi-v7a-release.apk` (anciens).

Signature de publication : créer `android/key.properties` (jamais commité) :

```properties
storeFile=/chemin/vers/nexabrowser-upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

Sans ce fichier, la version release est signée avec la clé de debug : bien pour tester, refusée par le Play Store.
Identifiant de l'app : `com.hdeveloppement.nexabrowser` (définitif). Icône 512 px pour la fiche Play Store : `docs/icone-512.png`.

## Où vont les fichiers téléchargés ?

Android 10 et plus : dossier public **Téléchargements/NexaBrowser** (MediaStore, aucune permission).
Android 9 et moins : même dossier si la permission de stockage est accordée, sinon
`Android/data/com.hdeveloppement.nexabrowser/files/Download/NexaBrowser/`.

Le moteur est en Kotlin (`android/app/src/main/kotlin/com/nexa/nexa_browser/download/`) ;
Dart (`lib/services/download_service.dart`) ne fait que l'afficher et le piloter.

Tests du moteur :

```bash
cd android && ./gradlew :app:testDebugUnitTest      # tests JVM (HLS, reprise, erreurs)
flutter test integration_test/downloads_test.dart \
  --dart-define=NEXA_TEST_SERVER=http://10.0.2.2:8765 \
  --dart-define=NEXA_CLIP_SIZE=… --dart-define=NEXA_BIG_SIZE=…   # sur émulateur, serveur de test requis
```

## Structure

```
lib/
├── main.dart                     # démarrage, création des services
├── app_scope.dart                # accès aux services depuis les widgets
├── core/                         # constantes, thème, URL, formatage
├── models/                       # DetectedMedia, DownloadTask, SiteEntry
├── services/
│   ├── adblock_service.dart      # liste de domaines, blocage, règles iOS
│   ├── media_detector.dart       # reconnaissance des médias + script JS injecté
│   ├── hls_parser.dart           # lecture des .m3u8
│   ├── download_service.dart     # file d'attente, reprise, HLS
│   ├── database_service.dart     # SQLite
│   └── settings_service.dart     # réglages
├── state/                        # BrowserController (onglets), BrowserTab
└── ui/
    ├── browser_screen.dart       # écran principal, barre du bas, menu
    ├── widgets/                  # WebView d'onglet, barre d'adresse, accueil, vidéos détectées
    └── screens/                  # onglets, favoris, historique, téléchargements, paramètres
```

## Limites connues / prochaines étapes

- iOS : WebKit ne permet pas d'intercepter les requêtes → blocage par règles natives (3 000 domaines max) et détection vidéo par script uniquement.
- Les flux HLS chiffrés (DRM, AES) ne sont pas téléchargeables.
- Un onglet rechargé (déchargé, rouvert au démarrage ou après un arrêt du moteur de rendu) perd son historique « Précédent ».
- Le bloqueur passe par Dart pour chaque requête (limite de `flutter_inappwebview`) : à déplacer côté Kotlin si les mesures en release le justifient.
- Cœur Rust (adblock-rust de Brave, règles EasyList complètes) à brancher via `flutter_rust_bridge` derrière `AdblockService`.
- Intégration NexaFiles : envoyer les fichiers téléchargés dans le gestionnaire.

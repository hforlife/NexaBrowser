# NexaBrowser

Navigateur mobile léger (Flutter) pensé pour l'Afrique : **bloqueur de publicités**, **économie de données**, **détection et téléchargement de vidéos**.

## Fonctionnalités (v0.1)

| | |
|---|---|
| 🌐 Navigation | barre d'adresse intelligente (adresse ou recherche), onglets (12 max), tirer pour actualiser, bouton retour Android |
| 🧭 Navigateur par défaut | ouvre les liens touchés dans WhatsApp, Facebook… ; « Partager » un lien ou un texte vers NexaBrowser |
| 🗂 Onglets | rouverts au démarrage (seule la page affichée est rechargée) ; 3 pages au plus gardées en mémoire, les autres rechargées quand on y revient ; page rechargée (et non plus app fermée) si Android arrête le moteur de rendu faute de mémoire |
| 🕶 Onglets privés | ni historique ni cache conservés, jamais rouverts au démarrage ; les cookies restent partagés avec les autres onglets (limite d'Android WebView) |
| 🛡 Bloqueur de pubs | moteur **adblock-rust** (Brave) qui lit les listes de **uBlock Origin** : blocage réseau, règles par site et masquage cosmétique (« ## ») ; EasyList et EasyPrivacy intégrées, 7 autres listes à activer dans **Extensions** (Liste FR, uBlock filters, cookies…) ; désactivable entièrement ou par site ; compteur de pubs bloquées par page |
| 📉 Économie de données | images non chargées, vidéos sans lecture automatique |
| 🎬 Détection vidéo | MP4/WEBM/MP3… et flux HLS (.m3u8), via le réseau et les balises `<video>` (y compris dans les iframes) ; bouton flottant avec compteur |
| ⬇️ Téléchargements | moteur natif Android : continue app fermée (service au premier plan), notifications avec Pause / Reprendre / Annuler, 2 simultanés, reprise HTTP Range, nouvel essai automatique et reprise au retour du réseau, HLS (TS, fMP4, audio séparé) converti en `.mp4` sans réencodage |
| ⭐ Favoris, 🕘 Historique | SQLite, recherche dans l'historique |
| 🖥 Version ordinateur | bascule à la volée |
| 🔗 Liens externes | WhatsApp, téléphone, e-mail ; `intent://` : l'app si elle est installée, sinon la page de secours du site, sinon la fiche Play Store |

YouTube est volontairement exclu du téléchargement (règlement Google Play).

## Installation

Prérequis :
- Flutter installé (`flutter doctor` sans erreur pour Android) ;
- Rust, pour le moteur de blocage (`native/adblock`) : [rustup](https://rustup.rs), puis
  `rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android` et
  `cargo install cargo-ndk`. Gradle compile la bibliothèque tout seul avant chaque build Android
  (quelques minutes la première fois, puis seulement quand le code Rust change).

```bash
cd NexaBrowser
bash setup.sh     # vérifie Flutter et installe les dépendances
cargo build --release --lib --manifest-path native/adblock/Cargo.toml   # moteur pour les tests sur PC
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
native/adblock/                   # moteur de blocage Rust (adblock-rust), interface C pour Dart
lib/
├── main.dart                     # démarrage, création des services
├── app_scope.dart                # accès aux services depuis les widgets
├── core/                         # constantes, thème, URL, formatage
├── models/                       # DetectedMedia, DownloadTask, SiteEntry
├── services/
│   ├── adblock/                  # bloqueur : service, listes de filtres, moteur Rust (FFI), repli par domaines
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
- Bloqueur : les « scriptlets » de uBlock Origin (`##+js(...)`) et les redirections vers des ressources neutres ne sont pas appliqués ; les requêtes concernées sont simplement bloquées ou laissées passer. Android ne donne pas la nature d'une requête (script, image…) : elle est devinée d'après l'en-tête Accept et l'extension.
- iOS : pas de bibliothèque Rust compilée ; le bloqueur y retombe sur la liste de domaines.
- Intégration NexaFiles : envoyer les fichiers téléchargés dans le gestionnaire.

#!/usr/bin/env bash
# Prépare le projet sur votre machine : vérifie Flutter et installe les dépendances.
# Les dossiers android/ et ios/ sont déjà dans le dépôt, avec leurs réglages
# (permissions, nom, icône, moteur de téléchargement natif) : ne pas relancer
# « flutter create », qui écraserait une partie de ces réglages.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v flutter >/dev/null 2>&1; then
  echo "❌ Flutter introuvable. Installez-le : https://docs.flutter.dev/get-started/install"
  exit 1
fi

echo "▶ Téléchargement des dépendances…"
flutter pub get

echo ""
echo "✅ Prêt ! Branchez un téléphone Android (ou lancez un émulateur) puis :"
echo "   flutter run"

import 'package:flutter/widgets.dart';

/// Toutes les icônes de l'app : bibliothèque Phosphor (licence MIT, voir
/// assets/fonts/PHOSPHOR-LICENSE.txt), trait « Regular », variante pleine
/// « Fill » pour les états actifs. Seules ces deux polices sont embarquées,
/// et la compilation n'en garde que les icônes utilisées ici.
///
/// Pour ajouter une icône : son code se trouve sur https://phosphoricons.com
/// (ou dans le paquet phosphor_flutter), à recopier ci-dessous.
///
/// Les écrans n'utilisent que ces noms : changer de bibliothèque ou d'icône
/// se fait ici, et seulement ici.
class AppIcons {
  AppIcons._();

  static const String _regular = 'PhosphorRegular';
  static const String _fill = 'PhosphorFill';

  // Navigation
  static const IconData back = IconData(0xe058, fontFamily: _regular); // arrowLeft
  static const IconData forward = IconData(0xe06c, fontFamily: _regular); // arrowRight
  static const IconData home = IconData(0xe2c2, fontFamily: _regular); // house
  static const IconData homeActive = IconData(0xe2c2, fontFamily: _fill); // house
  static const IconData more = IconData(0xe208, fontFamily: _regular); // dotsThreeVertical
  static const IconData chevronRight = IconData(0xe13a, fontFamily: _regular); // caretRight
  static const IconData expand = IconData(0xe136, fontFamily: _regular); // caretDown
  static const IconData collapse = IconData(0xe13c, fontFamily: _regular); // caretUp
  static const IconData close = IconData(0xe4f6, fontFamily: _regular); // x
  static const IconData add = IconData(0xe3d4, fontFamily: _regular); // plus
  static const IconData openExternal = IconData(0xe5de, fontFamily: _regular); // arrowSquareOut

  // Barre d'adresse
  static const IconData search = IconData(0xe30c, fontFamily: _regular); // magnifyingGlass
  static const IconData lock = IconData(0xe308, fontFamily: _regular); // lockSimple
  static const IconData lockOpen = IconData(0xe30a, fontFamily: _regular); // lockSimpleOpen
  static const IconData reload = IconData(0xe036, fontFamily: _regular); // arrowClockwise

  // Onglets
  static const IconData newTab = IconData(0xe3d6, fontFamily: _regular); // plusCircle
  static const IconData privateTab = IconData(0xe83e, fontFamily: _regular); // detective
  static const IconData privateTabActive = IconData(0xe83e, fontFamily: _fill); // detective
  static const IconData tabs = IconData(0xe0f8, fontFamily: _regular); // cards
  static const IconData tabGroup = IconData(0xe260, fontFamily: _regular); // folders
  static const IconData tabGroupAdd = IconData(0xe25e, fontFamily: _regular); // folderSimplePlus
  static const IconData tabGroupLeave = IconData(0xe256, fontFamily: _regular); // folderOpen
  static const IconData inactive = IconData(0xe2c0, fontFamily: _regular); // hourglassSimpleMedium
  static const IconData restore = IconData(0xe08a, fontFamily: _regular); // arrowUUpLeft
  static const IconData sleeping = IconData(0xe330, fontFamily: _regular); // moon
  static const IconData selected = IconData(0xe184, fontFamily: _fill); // checkCircle
  static const IconData rename = IconData(0xe3b4, fontFamily: _regular); // pencilSimple
  static const IconData color = IconData(0xe5b8, fontFamily: _regular); // swatches
  static const IconData tabSettings = IconData(0xe434, fontFamily: _regular); // slidersHorizontal

  // Bloqueur et extensions
  static const IconData extensions = IconData(0xe596, fontFamily: _regular); // puzzlePiece
  static const IconData filterList = IconData(0xe2f4, fontFamily: _regular); // listDashes
  static const IconData shield = IconData(0xe40c, fontFamily: _regular); // shieldCheck
  static const IconData shieldActive = IconData(0xe40c, fontFamily: _fill); // shieldCheck
  static const IconData shieldOff = IconData(0xe410, fontFamily: _regular); // shieldSlash
  static const IconData allowedSites = IconData(0xeadc, fontFamily: _regular); // listChecks
  static const IconData stats = IconData(0xe156, fontFamily: _regular); // chartLineUp

  // Menu et réglages
  static const IconData bookmark = IconData(0xe46a, fontFamily: _regular); // star
  static const IconData bookmarkActive = IconData(0xe46a, fontFamily: _fill); // star
  static const IconData bookmarks = IconData(0xe0ec, fontFamily: _regular); // bookmarks
  static const IconData history = IconData(0xe1a0, fontFamily: _regular); // clockCounterClockwise
  static const IconData download = IconData(0xe20c, fontFamily: _regular); // downloadSimple
  static const IconData desktop = IconData(0xe560, fontFamily: _regular); // desktop
  static const IconData dataSaver = IconData(0xe2da, fontFamily: _regular); // leaf
  static const IconData dataSaverActive = IconData(0xe2da, fontFamily: _fill); // leaf
  static const IconData settings = IconData(0xe272, fontFamily: _regular); // gearSix
  static const IconData update = IconData(0xe094, fontFamily: _regular); // arrowsClockwise
  static const IconData autoUpdate = IconData(0xe4ea, fontFamily: _regular); // wifiHigh
  static const IconData reset = IconData(0xe038, fontFamily: _regular); // arrowCounterClockwise
  static const IconData clearData = IconData(0xec54, fontFamily: _regular); // broom
  static const IconData delete = IconData(0xe4a6, fontFamily: _regular); // trash
  static const IconData info = IconData(0xe2ce, fontFamily: _regular); // info
  static const IconData hide = IconData(0xe224, fontFamily: _regular); // eyeSlash
  static const IconData cookie = IconData(0xe6ca, fontFamily: _regular); // cookie
  static const IconData site = IconData(0xe28e, fontFamily: _regular); // globeSimple
  static const IconData appearance = IconData(0xe18c, fontFamily: _regular); // circleHalf

  // Médias et fichiers
  static const IconData video = IconData(0xe792, fontFamily: _regular); // filmStrip
  static const IconData videoDetection = IconData(0xe4da, fontFamily: _regular); // videoCamera
  static const IconData audio = IconData(0xe340, fontFamily: _regular); // musicNotes
  static const IconData stream = IconData(0xe0f2, fontFamily: _regular); // broadcast
  static const IconData play = IconData(0xe3d2, fontFamily: _regular); // playCircle
  static const IconData pause = IconData(0xe3a0, fontFamily: _regular); // pauseCircle
  static const IconData image = IconData(0xe2ca, fontFamily: _regular); // image
  static const IconData pdf = IconData(0xe702, fontFamily: _regular); // filePdf
  static const IconData file = IconData(0xe230, fontFamily: _regular); // file
}

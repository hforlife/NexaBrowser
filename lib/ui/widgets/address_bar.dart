import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../services/adblock/adblock_service.dart';
import '../../services/settings_service.dart';
import '../../state/browser_tab.dart';
import 'adblock_sheet.dart';
import '../../core/app_icons.dart';

/// Barre d'adresse : affiche le site, permet de taper une adresse ou une recherche.
class AddressBar extends StatefulWidget {
  const AddressBar({
    super.key,
    required this.tab,
    required this.onSubmit,
    required this.onReloadOrStop,
  });

  final BrowserTab tab;
  final ValueChanged<String> onSubmit;
  final VoidCallback onReloadOrStop;

  @override
  State<AddressBar> createState() => _AddressBarState();
}

class _AddressBarState extends State<AddressBar> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
    widget.tab.addListener(_onTabChanged);
    _controller.text = _shortUrl(widget.tab.url);
  }

  @override
  void didUpdateWidget(AddressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      oldWidget.tab.removeListener(_onTabChanged);
      widget.tab.addListener(_onTabChanged);
      _focus.unfocus();
      _controller.text = _shortUrl(widget.tab.url);
    }
  }

  @override
  void dispose() {
    widget.tab.removeListener(_onTabChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Sans focus : adresse courte (« site.com/page ») ; avec focus : adresse complète.
  static String _shortUrl(String url) => url.isEmpty ? '' : UrlUtils.displayUrl(url);

  /// L'onglet a changé (URL, chargement, compteur de pubs…).
  void _onTabChanged() {
    if (!mounted) return;
    setState(() {
      // Ne pas écraser ce que l'utilisateur est en train de taper
      if (!_focus.hasFocus) _controller.text = _shortUrl(widget.tab.url);
    });
  }

  void _onFocusChanged() {
    setState(() {
      if (_focus.hasFocus) {
        _controller.text = widget.tab.url;
        _controller.selection =
            TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
      } else {
        _controller.text = _shortUrl(widget.tab.url);
      }
    });
  }

  void _submit(String value) {
    _focus.unfocus();
    if (value.trim().isNotEmpty) widget.onSubmit(value);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final BrowserTab tab = widget.tab;
    final bool secure = tab.url.startsWith('https://');
    final bool editing = _focus.hasFocus;

    final Widget leading = tab.isPrivate
        ? Icon(AppIcons.privateTab, size: 20, color: scheme.primary)
        : Icon(
            tab.url.isEmpty || editing ? AppIcons.search : (secure ? AppIcons.lock : AppIcons.lockOpen),
            size: 18,
            color: tab.url.isEmpty || secure || editing ? scheme.onSurfaceVariant : scheme.error,
            semanticLabel: tab.url.isEmpty || editing
                ? null
                : (secure ? 'Connexion sécurisée' : 'Connexion non sécurisée'),
          );

    final Widget? trailing = editing
        ? IconButton(
            tooltip: 'Effacer',
            icon: const Icon(AppIcons.close, size: 20),
            onPressed: _controller.clear,
          )
        : tab.isStartPage
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ShieldButton(tab: tab),
                  IconButton(
                    tooltip: tab.isLoading ? 'Arrêter' : 'Actualiser',
                    icon: Icon(tab.isLoading ? AppIcons.close : AppIcons.reload, size: 22),
                    onPressed: widget.onReloadOrStop,
                  ),
                ],
              );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        autocorrect: false,
        onSubmitted: _submit,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: InputDecoration(
          // Sur l'accueil, la pastille laisse voir le dégradé
          fillColor: tab.isStartPage
              ? (Theme.of(context).brightness == Brightness.dark
                  ? scheme.surfaceContainerHigh.withValues(alpha: 0.8)
                  : Colors.white.withValues(alpha: 0.8))
              : null,
          hintText: tab.isPrivate ? 'Recherche privée ou adresse' : 'Rechercher ou saisir une adresse',
          prefixIcon: Padding(padding: const EdgeInsets.all(10), child: leading),
          prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          suffixIcon: trailing,
          suffixIconConstraints: const BoxConstraints(minHeight: 44),
        ),
      ),
    );
  }
}

/// Bouclier : nombre de publicités bloquées sur la page ; barré si le site
/// est autorisé. Toucher ouvre [AdblockSheet].
class _ShieldButton extends StatelessWidget {
  const _ShieldButton({required this.tab});

  final BrowserTab tab;

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final SettingsService settings = scope.settings;
    final AdblockService adblock = scope.adblock;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: Listenable.merge([settings, adblock.exceptions]),
      builder: (BuildContext context, _) {
        if (!settings.adblockEnabled || tab.site.isEmpty) return const SizedBox.shrink();
        final bool active = adblock.isActiveOn(tab.site);
        final int count = tab.blockedCount;
        final bool showCount = active && count > 0;
        return Tooltip(
          message: active
              ? '$count publicité${count > 1 ? 's' : ''} et traqueur${count > 1 ? 's' : ''} bloqué${count > 1 ? 's' : ''}'
              : 'Bloqueur désactivé sur ce site',
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => AdblockSheet.show(context, tab),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.symmetric(horizontal: showCount ? 8 : 4, vertical: 4),
                  decoration: BoxDecoration(
                    color: showCount ? scheme.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        active ? AppIcons.shield : AppIcons.shieldOff,
                        size: 18,
                        color: showCount ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                      ),
                      if (showCount) ...[
                        const SizedBox(width: 4),
                        Text(
                          count > 99 ? '99+' : '$count',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimaryContainer,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

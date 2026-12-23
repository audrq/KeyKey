import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/desktop_shortcuts.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/add_panel.dart';
import 'package:keykey/app/ui/fluent_nav_pane.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_motion.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/app/ui/kk_split_view.dart';
import 'package:keykey/app/ui/kk_unlock_reveal.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/authenticator/presentation/scanned_code_handler.dart';
import 'package:keykey/features/generator/presentation/generator_sheet.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/lock/presentation/lock_dial.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/presentation/sync_screen.dart';
import 'package:keykey/features/vault/application/app_icon_backfill.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Sekmelerin kabuğu: alttaki cam menü ve "+" kutusu. Kutu uygulamanın
/// kendi penceresinde çizilir, ayrı pencere açmaz. Masaüstünde geniş
/// pencerede alt menünün yerine soldaki gezinme rayı.
class AppShell extends ConsumerStatefulWidget {
  const new({required this.navigationShell, this.kasaNavigator, super.key});

  final StatefulNavigationShell navigationShell;

  /// Masaüstünde Kasa sekmesinin liste ile ayrıntıyı yan yana gösteren iç
  /// gezgini; telefonda yok.
  final GlobalKey<NavigatorState>? kasaNavigator;

  /// Sekmelerin sırası.
  static const int homeTab = 0;
  static const int kasaTab = 1;

  /// Kilit açılışında kasanın üstünde solan logo katmanı (testler için).
  static const Key revealKey = ValueKey('kk-unlock-reveal');

  /// Geniş pencerede rayı ve ayırıcıları da kapsayan zemin (testler için).
  static const Key wideGroundKey = ValueKey('kk-wide-ground');

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with TickerProviderStateMixin {
  late final AnimationController _panel = AnimationController(
    vsync: this,
    duration: KkMotion.panelOpen,
    reverseDuration: KkMotion.panelClose,
  )..addStatusListener((_) => setState(() {}));

  /// Geniş penceredeki kabuğun odak düğümü. Yan menüye fareyle basılınca
  /// odak buraya alınır: Tab baştan başlar, gizlenen ya da dönülen sekmede
  /// kalınan yerden devam etmez.
  final _shellFocus = FocusNode(debugLabel: 'kk-shell', skipTraversal: true);

  late final AnimationController _tabFade = AnimationController(
    vsync: this,
    duration: KkMotion.fast,
    value: 1,
  );

  bool _open = false;

  /// Windows'ta gezinme bölmesi: `null` ise pencere genişliğine göre,
  /// ☰ ile kullanıcının seçtiği.
  bool? _paneOpen;

  /// Windows'ta **+ Yeni** menüsü ve açık olup olmadığı.
  final _addMenu = MenuController();
  bool _menuOpen = false;

  /// Bir seçim işlenirken ikinci dokunuş yok sayılır.
  bool _handling = false;

  @override
  void dispose() {
    _releaseBack();
    _panel.dispose();
    _tabFade.dispose();
    _shellFocus.dispose();
    super.dispose();
  }

  /// Kutu açıkken geri tuşu önce kutuyu kapatır. Öncelik her açılışta
  /// yeniden alınır; sonradan açılan sayfaların dinleyicileri (ör. çöp
  /// kutusu) önceliği almış olabilir.
  ChildBackButtonDispatcher? _back;

  Future<bool> _onBack() async {
    if (!_open) return false;
    _closePanel();
    return true;
  }

  void _grabBack() {
    _releaseBack();
    final parent = Router.maybeOf(context)?.backButtonDispatcher;
    if (parent == null) return;
    _back = parent.createChildBackButtonDispatcher()
      ..addCallback(_onBack)
      ..takePriority();
  }

  void _releaseBack() {
    final back = _back;
    if (back == null) return;
    back.removeCallback(_onBack);
    back.parent.forget(back);
    _back = null;
  }

  void _openPanel() {
    _handling = false;
    _grabBack();
    _panel
      ..duration = KkMotion.of(context, KkMotion.panelOpen)
      ..reverseDuration = KkMotion.of(context, KkMotion.panelClose);
    setState(() => _open = true);
    _panel.forward();
  }

  void _closePanel() {
    if (!_open) return;
    _releaseBack();
    _panel.reverseDuration = KkMotion.of(context, KkMotion.panelClose);
    setState(() => _open = false);
    _panel.reverse();
  }

  Future<void> _choose(AddChoice choice) async {
    if (_handling) return;
    _handling = true;
    _closePanel();
    final router = GoRouter.of(context);
    switch (choice) {
      case AddChoice.password:
        router.go(AppRoutes.vaultNew);
      case AddChoice.card:
        router.go(AppRoutes.cardNew);
      case AddChoice.note:
        router.go(AppRoutes.noteNew);
      case AddChoice.otpManual:
        router.go(AppRoutes.authenticatorNew);
      case AddChoice.otpScan:
        router.go(AppRoutes.authenticatorScan);
      case AddChoice.otpImage:
        router.go(AppRoutes.authenticator);
        await readQrFromImage(context, ref, replace: false);
      case AddChoice.otpClipboard:
        router.go(AppRoutes.authenticator);
        await readQrFromClipboard(context, ref);
      case AddChoice.otpImport:
        router.go(AppRoutes.authenticator);
        await importFromFile(context, ref);
      case AddChoice.generator:
        // Kayıt açmadan: üretilen parola kopyalanır.
        await showGeneratorSheet(context, standalone: true);
    }
  }

  void _selectTab(int index) {
    _closePanel();
    final shell = widget.navigationShell;
    if (index != shell.currentIndex) {
      _tabFade
        ..duration = KkMotion.of(context, KkMotion.fast)
        ..value = 0.6
        ..forward();
      shell.goBranch(index);
      return;
    }
    // Etkin sekmeye dokunmak bir üst ekrana döner. goBranch'in
    // initialLocation'ı PopScope'u atlıyor ve formdaki kaydedilmemiş
    // değişiklikler sorulmadan gidiyordu; maybePop soruyor.
    final inner = index == AppShell.kasaTab
        ? widget.kasaNavigator?.currentState
        : null;
    final navigator =
        inner ?? shell.route.branches[index].navigatorKey.currentState;
    unawaited(_popOrKasa(index, navigator));
  }

  /// Bir üst ekrana döner. Kartlar ve Notlar listesi Kasa'nın altında
  /// değil, yanında durur (ör. + ile eklenen notun listesi); dönülecek ekran
  /// yoksa Kasa açılır.
  Future<void> _popOrKasa(int index, NavigatorState? navigator) async {
    final popped = await navigator?.maybePop() ?? false;
    if (popped || !mounted || index != AppShell.kasaTab) return;
    final router = GoRouter.of(context);
    if (router.state.uri.path != AppRoutes.vault) router.go(AppRoutes.vault);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Bağlı uygulamaların simgeleri kayda eklenir (masaüstünde görünsün).
    ref.watch(appIconBackfillProvider);
    final passwordEnabled = ref.watch(
      loginsControllerProvider.select((state) => state is LoginsLoaded),
    );
    final otpEnabled = ref.watch(
      otpsControllerProvider.select((state) => state is OtpsLoaded),
    );
    final showPanel = _open || _panel.isAnimating || _panel.value > 0;
    // Ana parola ya da kurtarma anahtarı başka telefonda değişti: bir kez
    // söylenir.
    ref.listen(syncControllerProvider, (_, _) {
      final notice = ref.read(syncControllerProvider.notifier).consumeNotice();
      final text = notice == null ? null : syncNoticeText(l10n, notice);
      if (text != null) showKkSnack(context, text);
    });

    final wide = kkIsWide(context);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    // Windows görünümü: her genişlikte soldaki gezinme bölmesi.
    final fluent = capabilities.wideLayout;
    final items = [
      GlassNavItem(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: l10n.navHome,
      ),
      GlassNavItem(
        icon: Icons.wallet_outlined,
        selectedIcon: Icons.wallet_rounded,
        label: l10n.navVault,
      ),
      GlassNavItem(
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
        label: l10n.navAuthenticator,
      ),
      GlassNavItem(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        label: l10n.navSettings,
      ),
    ];
    final content = Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            excluding: _open,
            child: FadeTransition(
              opacity: _tabFade,
              child: widget.navigationShell,
            ),
          ),
        ),
        // Kilit açılışı: kadranın topuzu kasanın üstünde büyüyerek solar.
        // Anahtar şart: "+" menüsü eklenince katman sırası kayıyor ve
        // anahtarsız katman yeniden kurulup topuzu baştan oynatıyordu.
        const Positioned.fill(
          key: ValueKey('unlock-reveal-layer'),
          child: KkUnlockReveal(
            contentKey: AppShell.revealKey,
            child: LockDialKnob(size: 168),
          ),
        ),
      ],
    );

    if (fluent) {
      return DesktopCommandScope(
        commands: DesktopCommands(
          add: _menuOpen ? null : _addMenu.open,
          dismiss: _menuOpen ? _addMenu.close : null,
        ),
        child: _fluentScaffold(
          context,
          items,
          content,
          passwordEnabled: passwordEnabled,
          otpEnabled: otpEnabled,
          capabilities: capabilities,
        ),
      );
    }
    return DesktopCommandScope(
      commands: DesktopCommands(
        add: _open ? null : _openPanel,
        dismiss: _open ? _closePanel : null,
      ),
      // + paneli menünün de üstünde: açılınca onu örter.
      child: Stack(
        children: [
          Positioned.fill(
            child: _scaffold(context, l10n, wide, items, content),
          ),
          if (showPanel)
            Positioned.fill(
              child: AddPanel(
                animation: _panel,
                passwordEnabled: passwordEnabled,
                otpEnabled: otpEnabled,
                onChosen: (choice) => unawaited(_choose(choice)),
                onDismiss: _closePanel,
                cameraEnabled: capabilities.cameraQr,
                clipboardImageEnabled: capabilities.clipboardImage,
              ),
            ),
        ],
      ),
    );
  }

  /// Windows: solda gezinme bölmesi, sağda sol üst köşesi yuvarlak içerik
  /// katmanı (`resources/docs/windows-gorunumu.md`).
  Widget _fluentScaffold(
    BuildContext context,
    List<GlassNavItem> items,
    Widget content, {
    required bool passwordEnabled,
    required bool otpEnabled,
    required PlatformCapabilities capabilities,
  }) {
    final glass = KkGlass.of(context);
    final expanded =
        _paneOpen ??
        MediaQuery.sizeOf(context).width >= FluentNavPane.expandedBreakpoint;
    const corner = BorderRadius.only(topLeft: Radius.circular(8));
    return Scaffold(
      backgroundColor: Colors.transparent,
      // Kabuk saydam: bölmenin arkası boyanmazsa Windows'un temizleme rengi
      // (siyah) görünür.
      body: ColoredBox(
        key: AppShell.wideGroundKey,
        color: glass.ground,
        child: Focus(
          focusNode: _shellFocus,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) => _shellFocus.requestFocus(),
                child: FluentNavPane(
                  items: items,
                  selectedIndex: widget.navigationShell.currentIndex,
                  onSelected: _selectTab,
                  expanded: expanded,
                  onToggle: () => setState(() => _paneOpen = !expanded),
                  addMenu: _addMenu,
                  onAdd: (choice) {
                    _addMenu.close();
                    unawaited(_choose(choice));
                  },
                  onLock: () =>
                      ref.read(vaultControllerProvider.notifier).lock(),
                  onMenuChanged: (open) {
                    if (mounted && open != _menuOpen) {
                      setState(() => _menuOpen = open);
                    }
                  },
                  passwordEnabled: passwordEnabled,
                  otpEnabled: otpEnabled,
                  cameraEnabled: capabilities.cameraQr,
                  clipboardImageEnabled: capabilities.clipboardImage,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: corner,
                      border: Border(
                        left: BorderSide(color: glass.hairline),
                        top: BorderSide(color: glass.hairline),
                      ),
                    ),
                    child: ClipRRect(borderRadius: corner, child: content),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scaffold(
    BuildContext context,
    AppLocalizations l10n,
    bool wide,
    List<GlassNavItem> items,
    Widget content,
  ) {
    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closePanel();
      },
      child: Scaffold(
        extendBody: true,
        backgroundColor: Colors.transparent,
        body: wide
            // Kabuk saydam: ray ve ayırıcıların arkası boyanmazsa Windows'un
            // temizleme rengi (siyah) görünür.
            ? ColoredBox(
                key: AppShell.wideGroundKey,
                color: KkGlass.of(context).ground,
                child: Focus(
                  focusNode: _shellFocus,
                  child: Row(
                    children: [
                      Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (_) => _shellFocus.requestFocus(),
                        child: _WideRail(
                          items: items,
                          selectedIndex: widget.navigationShell.currentIndex,
                          onSelected: _selectTab,
                          addOpen: _open,
                          addLabel: l10n.vaultAdd,
                          closeLabel: l10n.addClose,
                          onAdd: _open ? _closePanel : _openPanel,
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: content),
                    ],
                  ),
                ),
              )
            : content,
        bottomNavigationBar: wide
            ? null
            // Panel açıkken menü panelin altında kalır; ekran okuyucu da onu
            // görmez.
            : ExcludeSemantics(
                excluding: _open,
                child: GlassNavBar(
                  selectedIndex: widget.navigationShell.currentIndex,
                  onSelected: _selectTab,
                  onAdd: _open ? _closePanel : _openPanel,
                  addOpen: _open,
                  addLabel: l10n.vaultAdd,
                  closeLabel: l10n.addClose,
                  tabsHidden: _open,
                  items: items,
                ),
              ),
      ),
    );
  }
}

/// Geniş pencerede soldaki gezinme rayı: üstte "+" düğmesi, altında
/// sekmeler.
class _WideRail extends StatelessWidget {
  const new({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.addOpen,
    required this.addLabel,
    required this.closeLabel,
    required this.onAdd,
  });

  final List<GlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool addOpen;
  final String addLabel;
  final String closeLabel;
  final VoidCallback onAdd;

  // Tab yukarıdan aşağı: "+" ve sekmeler sırayla. Okuma sırası etiket
  // yüksekliklerine göre Ayarlar'ı araya sokuyor, "+"yı sona atıyordu.
  @override
  Widget build(BuildContext context) =>
      FocusTraversalGroup(policy: WidgetOrderTraversalPolicy(), child: _rail());

  Widget _rail() => NavigationRail(
    backgroundColor: Colors.transparent,
    selectedIndex: selectedIndex,
    onDestinationSelected: onSelected,
    labelType: NavigationRailLabelType.all,
    leading: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: FloatingActionButton(
        key: GlassNavBar.addKey,
        elevation: 0,
        tooltip: addOpen ? closeLabel : addLabel,
        onPressed: onAdd,
        child: Icon(addOpen ? Icons.close_rounded : Icons.add_rounded),
      ),
    ),
    destinations: [
      for (final item in items)
        NavigationRailDestination(
          icon: Icon(item.icon),
          selectedIcon: Icon(item.selectedIcon),
          label: Text(item.label),
        ),
    ],
  );
}

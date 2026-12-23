import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderFamily;
import 'package:go_router/go_router.dart';
import 'package:keykey/app/desktop_shortcuts.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/kk_animated_items.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_menu.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/backup/presentation/login_import_screen.dart';
import 'package:keykey/features/backup/presentation/restore_screen.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/vault_entries.dart';
import 'package:keykey/features/vault/presentation/bulk_actions.dart';
import 'package:keykey/features/vault/presentation/folder_picker.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:keykey/features/vault/presentation/vault_entry_tiles.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Kayıt simge kutusunun Hero etiketi: listeden ayrıntıya geçerken kutu
/// yerinden yeni yerine taşınır.
String loginAvatarHeroTag(String idHex) => 'login-avatar-$idHex';

enum _VaultAction { sortName, sortRecent, folder, select, report, trash }

/// Bir kayıt türünün tam listesi: Parolalar, Kartlar ya da Notlar (Kasa
/// özetindeki "›"). Arama, klasör süzgeci, sıralama, toplu seçim ve çöp
/// kutusu o türe ait (tasarım belgesi, "Tür listeleri").
class VaultScreen extends ConsumerStatefulWidget {
  const new({this.kind = VaultKind.login, super.key});

  /// Etkin süzgecin satırı (testler için).
  static const Key filterKey = ValueKey('vault-filter-line');

  final VaultKind kind;

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

/// Bir sekmenin liste durumu: arama, süzgeç, sıralama ve toplu seçim.
/// Geniş ve dar pencerede liste ağacın ayrı yerlerinde kurulur; eşik geçince
/// ekran yeniden kurulsa da durum burada kalır. Kilitte sıfırlanır.
final class VaultListMemory {
  new(VaultKind kind) : filter = LoginFilter(kind: kind);

  LoginFilter filter;

  /// Bu açılışta seçilen sıralama; ayara yazılana kadar ekranda bu görünür.
  LoginSort? sort;

  /// Toplu seçimdeki kayıtların kimlikleri.
  final Set<String> selected = {};

  /// ⋮ → Seç ile açılan seçim; hiç kayıt seçilmemişken de açık kalır.
  bool selecting = false;
}

final ProviderFamily<VaultListMemory, VaultKind> vaultListMemoryProvider =
    Provider.family<VaultListMemory, VaultKind>((ref, kind) {
      // Kasa kilitlenince (ya da yeniden açılınca) yeni ve boş durum.
      ref.watch(
        vaultControllerProvider.select<bool>((status) => status is VaultOpen),
      );
      return VaultListMemory(kind);
    });

class _VaultScreenState extends ConsumerState<VaultScreen> {
  late final VaultListMemory _memory = ref.read(
    vaultListMemoryProvider(widget.kind),
  );
  late final _search = TextEditingController(text: _memory.filter.query);
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();

  LoginFilter get _filter => _memory.filter;
  set _filter(LoginFilter value) => _memory.filter = value;

  LoginSort? get _sort => _memory.sort;
  set _sort(LoginSort? value) => _memory.sort = value;

  Set<String> get _selected => _memory.selected;

  /// Son çizimde görünen, süzülmüş kayıtlar. Seçim çubuğu bunlarla çalışır.
  List<VaultEntry> _visible = const [];

  bool get _selecting => _memory.selecting || _selected.isNotEmpty;

  /// Seçimi kapatır; seçilenler bırakılır.
  void _endSelection() {
    _selected.clear();
    _memory.selecting = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Başka sekmeye geçilince bu sekme görünmez ve zamanlayıcıları durur;
    // seçim bırakılır.
    if (!TickerMode.valuesOf(context).enabled) _endSelection();
  }

  void _toggle(String idHex) => setState(() {
    if (!_selected.remove(idHex)) _selected.add(idHex);
  });

  void _clearSelection() => setState(_endSelection);

  List<VaultEntry> get _selectedEntries => [
    for (final entry in _visible)
      if (_selected.contains(loginIdHex(entry.id))) entry,
  ];

  Future<void> _trashSelected() async {
    final l10n = AppLocalizations.of(context);
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final entries = _selectedEntries;
    final bulk = BulkVault(ref);
    setState(_endSelection);
    final int failed;
    try {
      failed = await bulk.moveToTrash(entries, DateTime.now().toUtc());
    } on VaultLockedException {
      return;
    }
    if (!rootContext.mounted) return;
    final moved = entries.length - failed;
    if (failed > 0) {
      showKkSnack(rootContext, l10n.bulkFailed(failed, entries.length));
      return;
    }
    showKkSnack(
      rootContext,
      l10n.bulkMovedToTrash(moved),
      action: KkSnackAction(
        label: l10n.loginUndo,
        onPressed: () =>
            unawaited(bulk.restore(entries).catchError((Object _) => 0)),
      ),
    );
  }

  Future<void> _moveSelected(List<String> folders) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final entries = _selectedEntries;
    final bulk = BulkVault(ref);
    // Yeni ad, seçilmeyen kayıtların (bütün türlerin) klasörleriyle eşlenir;
    // seçilenlerin kendi klasörü sayılmaz, yoksa "is" hiç "İs" yapılamazdı.
    final others = switch (ref.read(vaultEntriesProvider)) {
      VaultEntriesLoaded(:final entries) => foldersOfEntries(
        entries.where((entry) => !_selected.contains(loginIdHex(entry.id))),
      ),
      VaultEntriesLoading() || VaultEntriesFailed() => const <String>[],
    };
    final choice = await showFolderPicker(
      context,
      folders: folders,
      matchAgainst: others,
    );
    if (choice == null) return;
    // Pencere bu arada daralıp genişlediyse ekran yeniden kuruldu; seçim
    // ortak durumda, taşıma yine yapılır (denetleyiciler önceden alındı).
    if (mounted) {
      setState(_endSelection);
    } else {
      _endSelection();
    }
    try {
      final failed = await bulk.moveToFolder(entries, choice.folder);
      if (failed > 0) snack(l10n.bulkFailed(failed, entries.length));
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    }
  }

  PreferredSizeWidget _selectionBar(
    BuildContext context,
    AppLocalizations l10n,
    List<String> folders,
  ) {
    final theme = Theme.of(context);
    return AppBar(
      automaticallyImplyLeading: false,
      leading: IconButton(
        tooltip: l10n.selectionClose,
        icon: const Icon(Icons.close_rounded),
        onPressed: _clearSelection,
      ),
      title: Semantics(
        liveRegion: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            l10n.selectedCount(_selected.length),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: l10n.selectAll,
          icon: const Icon(Icons.select_all_rounded),
          onPressed: () => setState(
            () =>
                _selected.addAll(_visible.map((entry) => loginIdHex(entry.id))),
          ),
        ),
        IconButton(
          tooltip: l10n.moveToFolder,
          icon: const Icon(Icons.drive_file_move_outline),
          onPressed: () => unawaited(_moveSelected(folders)),
        ),
        IconButton(
          tooltip: l10n.loginMoveToTrash,
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () => unawaited(_trashSelected()),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onAction(_VaultAction action) {
    switch (action) {
      case _VaultAction.sortName:
        _setSort(LoginSort.name);
      case _VaultAction.sortRecent:
        _setSort(LoginSort.recentlyUpdated);
      case _VaultAction.folder:
        unawaited(_pickFolder());
      case _VaultAction.select:
        setState(() => _memory.selecting = true);
      case _VaultAction.report:
        unawaited(context.push(AppRoutes.vaultReport));
      case _VaultAction.trash:
        unawaited(context.push(AppRoutes.trashOf(widget.kind)));
    }
  }

  /// Klasör süzgecini alttan açılan listeden seçer. Ekranın üstünde çip
  /// sırası yok (proje sahibi, 2026-12-04).
  Future<void> _pickFolder() async {
    final folders = _folders;
    final current = _filter.folder;
    final l10n = AppLocalizations.of(context);
    final choice = await showKkSheet<String>(
      context,
      builder: (context) => KkSheetContent(
        title: l10n.vaultPickFolder,
        actions: const [],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final folder in folders)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(folder),
                trailing: folder == current
                    ? const Icon(Icons.check_rounded)
                    : null,
                selected: folder == current,
                onTap: () => Navigator.pop(context, folder),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _filter = _filter.copyWith(folder: choice));
  }

  /// Ekrandaki türün klasörleri; menüyü ve seçimi bunlar besler.
  List<String> _folders = const [];

  /// Seçim kasadaki ayara yazılır; kilitten sonra da kalır.
  void _setSort(LoginSort sort) {
    setState(() => _sort = sort);
    unawaited(
      ref
          .read(settingsControllerProvider.notifier)
          .setVaultSort(sort)
          .catchError((Object _) {}),
    );
  }

  /// Ctrl+F: liste başa döner, arama kutusu odaklanır.
  void _focusSearch() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _searchFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => DesktopCommandScope(
    commands: DesktopCommands(search: _focusSearch),
    child: _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kind = widget.kind;
    final state = ref.watch(vaultEntriesProvider);
    final loginsReady = ref.watch(
      loginsControllerProvider.select((state) => state is LoginsLoaded),
    );
    final savedSort = ref.watch(
      settingsControllerProvider.select((settings) => settings?.vaultSort),
    );
    // Ayar yazılınca yerel seçim bırakılır; üç sekme aynı ayarı izler.
    if (_sort != null && _sort == savedSort) _sort = null;
    _filter = _filter.copyWith(sort: _sort ?? savedSort ?? LoginSort.name);
    final view = state is VaultEntriesLoaded ? _prepare(state) : null;
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSelection();
      },
      child: KkScaffold(
        glow: KkGlass.of(context).glow,
        appBar: _selecting
            ? _selectionBar(context, l10n, view?.folders ?? const [])
            : kkAppBar(
                context,
                title: switch (kind) {
                  VaultKind.login => l10n.navPasswords,
                  VaultKind.card => l10n.navCards,
                  VaultKind.note => l10n.navNotes,
                },
                actions: [
                  KkBarSearchButton(
                    tooltip: l10n.vaultSearch,
                    scrollController: _scroll,
                    focusNode: _searchFocus,
                  ),
                  KkMenuButton<_VaultAction>(
                    tooltip: l10n.screenMore,
                    onSelected: _onAction,
                    items: [
                      KkMenuItem(
                        value: _VaultAction.sortName,
                        label: l10n.vaultSortName,
                        icon: Icons.sort_by_alpha_rounded,
                        checked: _filter.sort == LoginSort.name,
                      ),
                      KkMenuItem(
                        value: _VaultAction.sortRecent,
                        label: l10n.vaultSortRecent,
                        icon: Icons.history_rounded,
                        checked: _filter.sort == LoginSort.recentlyUpdated,
                      ),
                      if (view?.folders.isNotEmpty ?? false)
                        KkMenuItem(
                          value: _VaultAction.folder,
                          label: l10n.vaultPickFolder,
                          icon: Icons.folder_outlined,
                        ),
                      if (view?.visible.isNotEmpty ?? false)
                        KkMenuItem(
                          value: _VaultAction.select,
                          label: l10n.selectHint,
                          icon: Icons.checklist_rounded,
                        ),
                      if (kind == VaultKind.login)
                        KkMenuItem(
                          value: _VaultAction.report,
                          label: l10n.reportTitle,
                          icon: Icons.health_and_safety_outlined,
                          enabled: loginsReady,
                        ),
                      KkMenuItem(
                        value: _VaultAction.trash,
                        label: l10n.trashTitle,
                        icon: Icons.delete_outline_rounded,
                      ),
                    ],
                  ),
                ],
              ),
        body: switch (state) {
          VaultEntriesLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          VaultEntriesFailed() => KkLoadFailed(
            onRetry: () => retryVaultEntries(ref),
          ),
          VaultEntriesLoaded() => _loaded(context, l10n, state, view!),
        },
      ),
    );
  }

  /// Süzgeci kayıtlara uydurur ve görünen listeyi hesaplar. Görünmeyen
  /// kayıtlar seçimden düşer (arama daraldı, kayıt silindi).
  _VaultView _prepare(VaultEntriesLoaded state) {
    final kind = widget.kind;
    final ofKind = state.entries.where((entry) => entry.kind == kind);
    final active = ofKind.where((entry) => !entry.isTrashed);
    final folders = foldersOfEntries(ofKind);
    _folders = folders;
    // Klasör boşaldıysa süzgeç kalkar, bütün kayıtlar yeniden görünür.
    if (_filter.folder != null && !folders.contains(_filter.folder)) {
      _filter = _filter.copyWith(clearFolder: true);
    }
    final visible = filterEntries(state.indexed, _filter);
    _visible = visible;
    final visibleIds = {for (final entry in visible) loginIdHex(entry.id)};
    _selected.retainWhere(visibleIds.contains);
    return (count: active.length, folders: folders, visible: visible);
  }

  Widget _loaded(
    BuildContext context,
    AppLocalizations l10n,
    VaultEntriesLoaded state,
    _VaultView view,
  ) {
    final kind = widget.kind;
    final (:count, :folders, :visible) = view;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: SecretField(
            controller: _search,
            plain: PlainKeyboard.text,
            focusNode: _searchFocus,
            label: count == 0
                ? l10n.vaultSearch
                : switch (kind) {
                    VaultKind.login => l10n.vaultSearchCount(count),
                    VaultKind.card => l10n.cardsSearchCount(count),
                    VaultKind.note => l10n.notesSearchCount(count),
                  },
            obscure: false,
            search: true,
            textInputAction: TextInputAction.search,
            onChanged: (query) =>
                setState(() => _filter = _filter.copyWith(query: query)),
          ),
        ),
        // Yedek hatırlatması Ana sayfada, okunamayan kayıt uyarısı Kasa
        // özetinde.
        if (_filter.folder case final folder?)
          _FilterLine(
            key: VaultScreen.filterKey,
            label: folder,
            icon: Icons.folder_outlined,
            clearLabel: l10n.vaultClearFilter,
            onClear: () =>
                setState(() => _filter = _filter.copyWith(clearFolder: true)),
          ),
        const SizedBox(height: 8),
      ],
    );

    return KkItemsView<VaultEntry>(
      header: header,
      controller: _scroll,
      grouped: true,
      items: visible,
      keyOf: (entry) => switch (entry) {
        LoginEntry() => loginIdHex(entry.id),
        CardEntry() => 'card:${loginIdHex(entry.id)}',
        NoteEntry() => 'note:${loginIdHex(entry.id)}',
      },
      // Altta yüzen menü için boşluk.
      padding: EdgeInsets.fromLTRB(16, 4, 16, navClearance(context)),
      empty: count > 0
          ? Text(l10n.vaultNoResults, textAlign: TextAlign.center)
          : switch (kind) {
              VaultKind.login => const _EmptyVault(),
              VaultKind.card => Text(
                l10n.cardsEmpty,
                textAlign: TextAlign.center,
              ),
              VaultKind.note => Text(
                l10n.notesEmpty,
                textAlign: TextAlign.center,
              ),
            },
      itemBuilder: (context, entry, index) {
        final idHex = loginIdHex(entry.id);
        final selection = _selecting
            ? TileSelection(
                selected: _selected.contains(idHex),
                onToggle: () => _toggle(idHex),
              )
            : null;
        final onLongPress = _selecting ? null : () => _toggle(idHex);
        return switch (entry) {
          LoginEntry(:final item) => LoginTile(
            item: item,
            selection: selection,
            onLongPress: onLongPress,
          ),
          CardEntry(:final item) => CardTile(
            item: item,
            selection: selection,
            onLongPress: onLongPress,
          ),
          NoteEntry(:final item) => NoteTile(
            item: item,
            selection: selection,
            onLongPress: onLongPress,
          ),
        };
      },
    );
  }
}

typedef _VaultView = ({
  int count,
  List<String> folders,
  List<VaultEntry> visible,
});

/// Boş kasa: "+" ipucu ve başka uygulamadan ya da eski telefondan gelen
/// kullanıcı için iki kısayol.
class _EmptyVault extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.vaultEmpty, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.input_rounded),
              label: Text(l10n.loginImportTitle),
              onPressed: () => unawaited(pickLoginExport(context, ref)),
            ),
            TextButton.icon(
              icon: const Icon(Icons.settings_backup_restore_rounded),
              label: Text(l10n.restoreTitle),
              onPressed: () => unawaited(pickBackupToRestore(context, ref)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Etkin süzgeç: tek satır, simge, ad ve kaldırma düğmesi. Çip değil.
class _FilterLine extends StatelessWidget {
  const new({
    required this.label,
    required this.icon,
    required this.clearLabel,
    required this.onClear,
    super.key,
  });

  final String label;
  final IconData icon;
  final String clearLabel;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 6, 8, 0),
      child: Row(
        children: [
          Icon(icon, size: 18, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: clearLabel,
            onPressed: onClear,
            icon: Icon(Icons.close_rounded, size: 20, color: muted),
          ),
        ],
      ),
    );
  }
}

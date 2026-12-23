import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/kk_card.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/record_avatar.dart';
import 'package:keykey/core/platform/sensitive_clipboard.dart';
import 'package:keykey/features/autofill/application/app_site_check.dart';
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/application/autofill_matches.dart';
import 'package:keykey/features/autofill/application/autofill_otp.dart';
import 'package:keykey/features/autofill/domain/fill_warnings.dart';
import 'package:keykey/features/autofill/domain/login_matcher.dart';
import 'package:keykey/features/autofill/presentation/autofill_app.dart';
import 'package:keykey/features/autofill/presentation/autofill_block_link.dart';
import 'package:keykey/features/autofill/presentation/autofill_sheet_frame.dart';
import 'package:keykey/features/autofill/presentation/fill_confirm.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/recent_records_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Kasa açıldıktan sonra doldurulacak kaydın seçildiği ekran.
///
/// Eşleşen kayıtlar üstte, diğerleri altta. Arama bütün kayıtlarda yapılır.
class AutofillPickScreen extends ConsumerStatefulWidget {
  const new({required this.target, super.key});

  final AutofillTarget target;

  @override
  ConsumerState<AutofillPickScreen> createState() => _AutofillPickScreenState();
}

class _AutofillPickScreenState extends ConsumerState<AutofillPickScreen> {
  final _query = TextEditingController();
  bool _busy = false;

  /// Doğrudan doldurma bir kez denenir; eşleşmeler yeniden hesaplanınca
  /// ikinci kez doldurulmaz.
  bool _directChecked = false;

  /// Tek kesin eşleşme dolduruluyor; liste gösterilmez.
  bool _directFilling = false;

  /// Arama kutusu odakta: pencere uzar, bütün kayıtlar aranır.
  bool _searchFocused = false;

  /// Gösterilen uyarı; varken liste yerine bu çizilir.
  Widget? _confirming;

  /// Uyarıdan vazgeçer; geri tuşu bununla listeye döner.
  VoidCallback? _cancelConfirm;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      autofillMatchesProvider,
      (_, next) => _maybeFillDirectly(next),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Tek bir kesin eşleşme varsa ve hiçbir uyarı yoksa seçme penceresi
  /// açılmadan doldurur. Kural güvenlik tasarımı belgesinin "Akış"
  /// bölümünde.
  void _maybeFillDirectly(AsyncValue<LoginMatches> next) {
    if (_directChecked || next.isLoading) return;
    if (next case AsyncData(:final value)) {
      // Kayıtlar yüklenmeden hesaplanan eşleşme boştur; beklenir.
      if (ref.read(loginsControllerProvider) is! LoginsLoaded) return;
      _directChecked = true;
      final item = directFillCandidate(target: widget.target, matches: value);
      if (item == null || _busy) return;
      _busy = true;
      setState(() => _directFilling = true);
      unawaited(_fillDirectly(item, value));
    } else if (next is AsyncError) {
      _directChecked = true;
    }
  }

  /// Tek kesin eşleşmeyi doldurur. Beklenmedik bir hatada (örneğin bağlama
  /// `Exception` dışında bir şey fırlatırsa) ekran yükleniyor görünümünde
  /// kalmaz, liste gösterilir; hata yine bildirilir.
  Future<void> _fillDirectly(LoginItem item, LoginMatches matches) async {
    try {
      await _fill(await _bindIfVerifiedSite(item, matches));
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'KeyKey doldurma',
        ),
      );
    } finally {
      _busy = false;
      if (mounted && !ref.read(autofillDoneProvider)) {
        setState(() => _directFilling = false);
      }
    }
  }

  /// Şüpheli bir durum varsa önce uyarır ve onay ister, istenirse uygulamayı
  /// kayda bağlar, sonra doldurur.
  Future<void> _pick(LoginItem item, LoginMatches matches) async {
    if (_busy) return;
    _busy = true;
    try {
      final target = widget.target;
      final warnings = fillWarnings(
        target: target,
        item: item,
        matches: matches,
      );
      var chosen = item;
      if (warnings.isNotEmpty) {
        final answer = await _confirm(item, warnings);
        if (answer == null || !mounted) return;
        if (answer.bind && canBindApp(target: target, warnings: warnings)) {
          chosen = await _bindApp(item);
        }
      }
      chosen = await _bindIfVerifiedSite(chosen, matches, includeRelated: true);
      await _fill(chosen);
    } finally {
      _busy = false;
    }
  }

  /// Uyarıları listenin yerinde, aynı pencerede gösterir. Vazgeçilirse
  /// `null`, onaylanırsa uygulamanın kayda bağlanıp bağlanmayacağı.
  Future<({bool bind})?> _confirm(LoginItem item, Set<FillWarning> warnings) {
    final completer = Completer<({bool bind})?>();
    void finish(({bool bind})? answer) {
      _cancelConfirm = null;
      if (mounted) setState(() => _confirming = null);
      if (!completer.isCompleted) completer.complete(answer);
    }

    FocusManager.instance.primaryFocus?.unfocus();
    _cancelConfirm = () => finish(null);
    setState(
      () => _confirming = FillConfirmContent(
        target: widget.target,
        item: item,
        warnings: warnings,
        onCancel: () => finish(null),
        onConfirm: ({required bind}) => finish((bind: bind)),
      ),
    );
    return completer.future;
  }

  /// Kayıt uygulamanın doğrulanmış sitesiyle eşleştiyse uygulamayı ona
  /// bağlar; sonraki doldurmalar imzayla eşleşir, ağa çıkılmaz.
  /// [includeRelated] yalnızca kullanıcı listeden kendisi seçtiğinde açılır:
  /// kardeş alt alan ya da üst alan adı doğrudan doldurmada bağlanmaz.
  /// Bağlama yazılamazsa doldurma yine yapılır.
  Future<LoginItem> _bindIfVerifiedSite(
    LoginItem item,
    LoginMatches matches, {
    bool includeRelated = false,
  }) async {
    final kind = matches.kindOf(item);
    final allowed =
        kind == LoginMatchKind.verifiedSite ||
        (includeRelated && kind == LoginMatchKind.verifiedRelated);
    if (!allowed) return item;
    try {
      return await _bindApp(item);
    } on Exception {
      return item;
    }
  }

  /// Uygulamayı paket adı ve imza özetleriyle kayda ekler.
  Future<LoginItem> _bindApp(LoginItem item) {
    final target = widget.target;
    final app = LoginApp(
      packageName: target.packageName,
      certsSha256: target.certsSha256,
    );
    final apps = [
      for (final existing in item.content.apps)
        if (existing.packageName != app.packageName) existing,
      app,
    ];
    return ref
        .read(loginsControllerProvider.notifier)
        .update(item, item.content.copyWith(apps: apps));
  }

  /// Değerleri alır, kasayı kilitler ve forma verir. Kilit önce gelir:
  /// anahtarlar silindikten sonra yalnızca seçilen iki değer ve varsa 2FA
  /// kodu kalır. Kod, ekran kapanmadan önce panoya kopyalanır.
  Future<void> _fill(LoginItem item) async {
    final l10n = AppLocalizations.of(context);
    final name = item.content.name.trim();
    final notice = name.isEmpty
        ? l10n.autofillFilledNoticeUnnamed
        : l10n.autofillFilledNotice(name);
    final username = item.content.username;
    final password = item.content.password;
    // markDone ekranı bir sonraki karede kapatır; kapanmış ekranda `ref`
    // kullanılamaz. Sonradan gerekenler beklemeden önce alınır.
    final done = ref.read(autofillDoneProvider.notifier);
    final vault = ref.read(vaultControllerProvider.notifier);
    final clipboard = ref.read(sensitiveClipboardProvider);
    final bridge = ref.read(autofillBridgeProvider);
    // Seçilen kayıt kilitten önce son kullanılanlara yazılır.
    final recorded = markUsedBeforeLock(ref, item.id);
    final code = await _linkedOtpCode(item);
    await recorded;
    done.markDone();
    vault.lock();
    if (code != null) {
      try {
        await clipboard.copy(code);
      } on Exception {
        // Kopyalanamazsa doldurma yine yapılır.
      }
    }
    try {
      await bridge.fill(username: username, password: password, notice: notice);
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'KeyKey doldurma',
        ),
      );
      try {
        await bridge.cancel();
      } on Object catch (cancelError, cancelStack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: cancelError,
            stack: cancelStack,
            library: 'KeyKey doldurma',
          ),
        );
      }
    }
  }

  /// Ayar açıksa kayda bağlı TOTP hesabının güncel kodu. Hata doldurmayı
  /// engellemez.
  Future<String?> _linkedOtpCode(LoginItem item) =>
      ref.read(linkedOtpCodeProvider)(item.id);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(loginsControllerProvider);
    final matches = switch (ref.watch(autofillMatchesProvider)) {
      AsyncData(:final value) => value,
      // Eşleştirme başarısız olursa bütün kayıtlar eşleşmesiz gösterilir.
      AsyncError() => LoginMatches.empty,
      _ => null,
    };
    void cancel() => unawaited(ref.read(autofillBridgeProvider).cancel());
    final confirming = _confirming;
    final ready = !_directFilling && state is LoginsLoaded && matches != null;
    // Eşleşme yoksa ya da aranıyorsa bütün kayıtlar gösterilir; pencere uzar.
    final expanded =
        ready &&
        confirming == null &&
        (_searchFocused ||
            _query.text.trim().isNotEmpty ||
            matches.matches.isEmpty);
    // Uyarı açıkken geri tuşu yalnızca uyarıyı kapatır, listeye döner;
    // listedeyken pencere kapanır ve hiçbir şey doldurulmaz.
    return PopScope(
      canPop: confirming == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelConfirm?.call();
      },
      child: AutofillSheetFrame(
        onDismiss: cancel,
        expanded: expanded,
        child: switch (confirming) {
          final Widget confirm => confirm,
          null when ready => _picker(context, l10n, state, matches, cancel),
          null => Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Center(child: CircularProgressIndicator()),
                if (ref.watch(siteCheckInProgressProvider)) ...[
                  const SizedBox(height: 16),
                  Text(l10n.autofillVerifyingSite, textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
        },
      ),
    );
  }

  Widget _picker(
    BuildContext context,
    AppLocalizations l10n,
    LoginsLoaded state,
    LoginMatches matches,
    VoidCallback cancel,
  ) {
    final query = _query.text.trim();
    final searching = query.isNotEmpty;
    final showAll = _searchFocused || searching || matches.matches.isEmpty;
    final filtered = filterLogins(
      state.indexed,
      LoginFilter(query: _query.text),
    );
    final matched = [for (final m in matches.matches) m.item];
    final matchedIds = {for (final item in matched) _key(item)};
    final hits = {for (final item in filtered) _key(item)};
    // Aramada eşleşenler yine önce gelir, ama yalnızca aramaya uyanlar.
    final top = [
      for (final item in matched)
        if (!searching || hits.contains(_key(item))) item,
    ];
    final rest = showAll
        ? [
            for (final item in filtered)
              if (!matchedIds.contains(_key(item))) item,
          ]
        : const <LoginItem>[];
    final targetName = autofillTargetName(widget.target);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AutofillSheetHeader(
          title: l10n.autofillFor(targetName),
          info: matched.isEmpty
              ? null
              : l10n.autofillMatchCount(matched.length),
          onClose: cancel,
        ),
        Flexible(
          child: CustomScrollView(
            shrinkWrap: true,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    if (state.items.isEmpty)
                      SliverToBoxAdapter(child: _note(l10n.autofillEmpty))
                    else if (top.isEmpty && rest.isEmpty)
                      SliverToBoxAdapter(child: _note(l10n.vaultNoResults))
                    else ...[
                      if (!searching && matched.isEmpty)
                        SliverToBoxAdapter(
                          child: _note(l10n.autofillNoMatch(targetName)),
                        ),
                      if (top.isNotEmpty) ...[
                        if (showAll)
                          SliverToBoxAdapter(
                            child: _header(context, l10n.autofillMatching),
                          ),
                        KkGroupSliver(
                          margin: EdgeInsets.zero,
                          itemCount: top.length,
                          itemBuilder: (context, index) =>
                              _tile(top[index], matches),
                        ),
                      ],
                      if (rest.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: _header(
                            context,
                            top.isEmpty
                                ? l10n.autofillAllLogins
                                : l10n.autofillOtherLogins,
                          ),
                        ),
                        KkGroupSliver(
                          margin: EdgeInsets.zero,
                          itemCount: rest.length,
                          itemBuilder: (context, index) =>
                              _tile(rest[index], matches),
                        ),
                      ],
                    ],
                    // Listenin sonunda: büyük yazıda sabit alt kısım taşmasın.
                    SliverToBoxAdapter(
                      child: AutofillBlockLink(target: widget.target),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Focus(
            onFocusChange: (focused) =>
                setState(() => _searchFocused = focused),
            child: SecretField(
              controller: _query,
              label: l10n.autofillSearchOther,
              obscure: false,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
      ],
    );
  }

  static String _key(LoginItem item) => item.id.join(',');

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
    child: Text(text, textAlign: TextAlign.center),
  );

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  Widget _tile(LoginItem item, LoginMatches matches) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: KkCard(
      title: Text(item.content.name.isEmpty ? '—' : item.content.name),
      subtitle: item.content.username.isEmpty
          ? null
          : Text(item.content.username),
      leading: RecordAvatar(
        id: item.id,
        login: item.content,
        name: item.content.name,
      ),
      onTap: () => unawaited(_pick(item, matches)),
    ),
  );
}

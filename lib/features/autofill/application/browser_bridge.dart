import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:flutter/widgets.dart' show basicLocaleListResolution;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/platform/browser_link.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/features/autofill/application/autofill_matches.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/autofill/application/save_editor.dart';
import 'package:keykey/features/autofill/data/locked_site_index.dart';
import 'package:keykey/features/autofill/data/never_save_sites.dart';
import 'package:keykey/features/autofill/domain/browser_frame.dart';
import 'package:keykey/features/autofill/domain/login_matcher.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';
import 'package:keykey/features/lock/application/lock_clock.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

part 'browser_save_offers.dart';

/// Eklentiyle bağlantıların durumu: Ayarlar "bağlı" gösterir.
final class BrowserBridgeState {
  const new({
    this.available = false,
    this.connections = const {},
    this.extensionVersion,
  });

  /// Köprü başladı: kurulum dosyası sürümü ve köprü exe'si yerinde.
  final bool available;

  final Set<int> connections;

  /// Son `hello`'nun bildirdiği eklenti sürümü.
  final String? extensionVersion;

  bool get connected => connections.isNotEmpty;

  BrowserBridgeState copyWith({
    bool? available,
    Set<int>? connections,
    String? Function()? extensionVersion,
  }) => BrowserBridgeState(
    available: available ?? this.available,
    connections: connections ?? this.connections,
    extensionVersion: extensionVersion != null
        ? extensionVersion()
        : this.extensionVersion,
  );
}

/// Kısayol anında eklentinin bildirdiği odaklı kutu.
final class BrowserFocus {
  const new(this.frame, this.field);

  final BrowserFrame frame;
  final QuickFillField field;
}

/// Öneri listesindeki bir satırın geçici anahtarı: köken ve bağlantı başına,
/// [BrowserBridge.tokenLifetime] boyunca ya da kilide kadar geçerli; kayıt
/// kimliği eklentiye çıkmaz.
final class _Token {
  const new(this.connection, this.origin, this.itemId, this.issued);

  final int connection;
  final WebOrigin origin;
  final Uint8List itemId;
  final LockInstant issued;
}

final browserBridgeProvider =
    NotifierProvider<BrowserBridge, BrowserBridgeState>(BrowserBridge.new);

/// Zen eklentisinin Dart tarafı: mesajları yorumlar, kayıtları kökenle
/// eşleştirir ve parolayı yalnızca kullanıcının seçtiği kayıt için, yalnızca
/// isteyen çerçeveye gönderir. Tasarım: `resources/docs/
/// tarayici-eklentisi.md`, "Akış" ve "Öneri listesi".
final class BrowserBridge extends Notifier<BrowserBridgeState>
    with _SaveOffers {
  static const tokenLifetime = Duration(minutes: 2);

  /// Kilitliyken istenen kaydetme düzenlemesinin kasanın açılmasını
  /// beklediği süre.
  static const editLifetime = Duration(minutes: 5);
  static const contextTimeout = Duration(milliseconds: 400);
  static const fillTimeout = Duration(seconds: 3);

  /// Öneri listesinde en çok bu kadar kayıt.
  static const maxSuggestions = 20;

  /// Bekleyen anahtarların tavanı: sayfa odağı kutular arasında
  /// döndürse de bellek büyümez; en eskiler atılır.
  static const maxTokens = 200;

  final _tokens = <String, _Token>{};
  final _pending = <int, Completer<Map<String, Object?>>>{};
  final _random = Random.secure();
  int _nextId = 1;

  @override
  BrowserBridgeState build() {
    final link = ref.watch(browserLinkProvider);
    if (link == null) return const BrowserBridgeState();
    final subscriptions = [
      link.connections.listen(_onConnection),
      link.messages.listen((m) => unawaited(_onMessage(m.$1, m.$2))),
    ];
    ref
      ..onDispose(() {
        for (final s in subscriptions) {
          unawaited(s.cancel());
        }
        _failPending();
        _clearOffers();
      })
      ..listen(vaultControllerProvider, (previous, next) {
        // Kasa silindi (uzaktan silme) ya da yerine başkası geldi (geri
        // yükleme, senkrona katılma): eski kasanın site listesi kalmaz.
        if (next is VaultNotSetUp ||
            (next is VaultLocked &&
                _indexVault != null &&
                !listEquals(_indexVault, next.header.vaultId))) {
          _chain(_deleteIndex);
        }
        final open = next is VaultOpen;
        if ((previous is VaultOpen) == open) return;
        if (!open) _tokens.clear();
        if (open) _openPendingEdit();
        _broadcast({'type': 'vault', 'state': open ? 'open' : 'locked'});
      })
      // Kilitliyken öneriler: kayıtlar her yüklenişte ve değişince yazılır.
      ..listen(loginsControllerProvider, (_, next) {
        if (next is LoginsLoaded) _scheduleIndexWrite();
      })
      ..listen(
        desktopSettingsProvider.select((s) => s.value?.lockedSuggestions),
        (_, on) {
          if (on == false) {
            _chain(_deleteIndex);
          } else if (on == true) {
            _scheduleIndexWrite();
          }
        },
      );
    unawaited(
      link.api.start().then((ok) {
        if (!ref.mounted) return;
        state = state.copyWith(available: ok);
        // Açılışta: köprü yoksa (Store paketi), ayar kapalıysa ya da liste
        // bu kasanın değilse eski liste silinir.
        _chain(_cleanIndexAtStart);
        if (ok) _scheduleIndexWrite();
      }, onError: (Object _) {}),
    );
    return const BrowserBridgeState();
  }

  @override
  BrowserLink? get _link => ref.read(browserLinkProvider);

  /// Kilitliyken öneri listesi: köprü çalışıyorsa (Store paketinde
  /// çalışmaz) ve ayar açıksa.
  LockedSiteIndex? get _lockedIndex {
    if (!state.available) return null;
    final settings = ref.read(desktopSettingsProvider).value;
    // Eklenti hiç bağlanmadıysa liste yazılmaz: işe yaramadan diskte
    // durmasın.
    if (settings == null ||
        !settings.lockedSuggestions ||
        !settings.extensionSeen) {
      return null;
    }
    final file = ref.read(lockedSiteIndexFileProvider);
    final api = ref.read(desktopBridgeProvider)?.api;
    if (file == null || api == null) return null;
    return LockedSiteIndex(file, api);
  }

  /// Yazmalar sırayla: eski bir liste yenisinin üstüne yazılmasın.
  Future<void> _writeChain = Future.value();

  /// Son yazılan listenin kasası; kasa değişince liste silinir.
  Uint8List? _indexVault;

  void _scheduleIndexWrite() => _chain(_writeIndex);

  /// Bir adım hata verse de sonrakiler (ör. ayar kapanınca silme) çalışır.
  void _chain(Future<void> Function() step) {
    _writeChain = _writeChain
        .then((_) => step())
        .catchError((Object _) {}, test: (_) => true);
  }

  Future<void> _cleanIndexAtStart() async {
    if (!ref.mounted) return;
    final index = _lockedIndex;
    if (index == null) {
      await _deleteIndex();
      return;
    }
    final vault = ref.read(vaultControllerProvider);
    if (vault is VaultLocked &&
        await index.read(vault.header.vaultId) == null) {
      await _deleteIndex();
    } else if (vault is VaultNotSetUp) {
      await _deleteIndex();
    }
  }

  Future<void> _writeIndex() async {
    try {
      final index = _lockedIndex;
      if (index == null || !ref.mounted) return;
      final vault = ref.read(vaultControllerProvider);
      final logins = ref.read(loginsControllerProvider);
      if (vault is! VaultOpen || logins is! LoginsLoaded) return;
      await index.write(vault.session.header.vaultId, logins.items);
      _indexVault = vault.session.header.vaultId;
    } on Exception {
      // Liste yazılamazsa kilitliyken yalnızca "kilitli" satırı çıkar.
    }
  }

  Future<void> _deleteIndex() async {
    _indexVault = null;
    final file = ref.read(lockedSiteIndexFileProvider);
    final api = ref.read(desktopBridgeProvider)?.api;
    if (file == null || api == null) return;
    await LockedSiteIndex(file, api).delete();
  }

  void _onConnection((int, bool) event) {
    final (connection, open) = event;
    final connections = {...state.connections};
    if (open) {
      connections.add(connection);
    } else {
      connections.remove(connection);
      _tokens.removeWhere((_, t) => t.connection == connection);
      _forgetOffers(connection);
    }
    state = state.copyWith(connections: connections);
    if (open) {
      final vault = ref.read(vaultControllerProvider);
      _send(connection, {
        'type': 'vault',
        'state': vault is VaultOpen ? 'open' : 'locked',
      });
    }
  }

  Future<void> _onMessage(int connection, String raw) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, Object?> || decoded['v'] != 1) return;
    final id = decoded['id'];
    switch (decoded['type']) {
      case 'hello':
        final version = decoded['version'];
        state = state.copyWith(
          extensionVersion: () =>
              version is String && version.length <= 32 ? version : null,
        );
        await _rememberExtension();
      case 'suggest' when id is int:
        await _suggest(connection, id, decoded);
      case 'fill':
        await _fillFromList(connection, decoded);
      case 'choose':
        await _choose(connection, decoded);
      case 'offer' when id is int:
        await _offer(connection, id, decoded);
      case 'offerAction' when id is int:
        await _offerAction(connection, id, decoded);
      case 'offerDone':
        _offerDone(decoded['token']);
      case 'context' || 'filled' when id is int:
        _pending.remove(id)?.complete(decoded);
    }
  }

  /// Öneri listesi: kasa kilitliyse yalnızca `locked`; şifresiz sayfada
  /// liste yok; yoksa adresi eşleşen kayıtların adı ve kullanıcı adı.
  Future<void> _suggest(
    int connection,
    int id,
    Map<String, Object?> json,
  ) async {
    final origin = WebOrigin.parse(json['origin']);
    if (origin == null) {
      // Desteklenmeyen köken: liste beklemeden kapanır.
      _send(connection, {
        'id': id,
        'type': 'suggestions',
        'state': 'unsupported',
      });
      return;
    }
    if (!origin.isSecure) {
      _send(connection, {'id': id, 'type': 'suggestions', 'state': 'insecure'});
      return;
    }
    final vault = ref.read(vaultControllerProvider);
    if (vault is! VaultOpen) {
      // Kilitliyken: izin verildiyse site listesinden eşleşenler (ad ve
      // kullanıcı adı); seçilince kasa Hello ile açılıp doldurulur.
      final indexed = vault is VaultLocked
          ? await _lockedMatches(vault.header.vaultId, origin)
          : null;
      if (!ref.mounted) return;
      _send(connection, {
        'id': id,
        'type': 'suggestions',
        'state': 'locked',
        if (indexed != null && indexed.isNotEmpty)
          'items': _issue(connection, origin, indexed),
      });
      return;
    }
    final matches = await _matches(origin);
    if (matches == null || !ref.mounted) return;
    _send(connection, {
      'id': id,
      'type': 'suggestions',
      'state': 'open',
      'items': _issue(connection, origin, matches),
    });
  }

  /// [matches] için geçici anahtarlar: liste yalnızca anahtarı, adı ve
  /// kullanıcı adını görür.
  List<Map<String, Object?>> _issue(
    int connection,
    WebOrigin origin,
    List<LoginItem> matches,
  ) {
    final clock = ref.read(lockClockProvider);
    final now = clock.read();
    _tokens.removeWhere((_, t) => clock.hasPassed(t.issued, tokenLifetime));
    final items = <Map<String, Object?>>[];
    for (final item in matches.take(maxSuggestions)) {
      final token = _newToken();
      _tokens[token] = _Token(connection, origin, item.id, now);
      while (_tokens.length > maxTokens) {
        _tokens.remove(_tokens.keys.first);
      }
      items.add({
        'token': token,
        'name': item.content.name,
        'username': item.content.username,
      });
    }
    return items;
  }

  /// Listeden tıklanan kayıt: anahtar, köken ve eşleşme yeniden denetlenir.
  Future<void> _fillFromList(int connection, Map<String, Object?> json) async {
    final token = json['token'];
    final frame = BrowserFrame.fromMessage(connection, json);
    if (token is! String || frame == null) return;
    final entry = _tokens.remove(token);
    if (entry == null ||
        entry.connection != connection ||
        entry.origin != frame.origin ||
        ref.read(lockClockProvider).hasPassed(entry.issued, tokenLifetime)) {
      return;
    }
    // Tıklama Zen'de olduysa Zen öndedir; değilse istek kullanıcıdan
    // gelmemiştir (güvenlik bölümü, "Kimler bağlanabilir"). Kilitliyken
    // Hello'dan önce bakılır: Hello kapanınca odak Zen'e dönmeyebilir.
    final link = _link;
    if (link == null || !await link.api.isForeground(connection)) return;
    if (!ref.mounted) return;
    if (ref.read(vaultControllerProvider) is VaultLocked) {
      // Kilitliyken site listesinden seçildi: önce Hello; yoksa ya da
      // geçilmezse seçim penceresi ana parolayı bekler.
      final unlocked = await _unlockInPlace();
      if (!ref.mounted || unlocked == _InPlace.busy) return;
      if (unlocked != _InPlace.unlocked) {
        ref
            .read(quickFillControllerProvider.notifier)
            .openForFrame(
              frame,
              fieldFromMessage(json['field']),
              biometricTried: unlocked == _InPlace.failed,
            );
        return;
      }
    }
    final matches = await _matches(frame.origin);
    if (!ref.mounted) return;
    final item = matches
        ?.where((m) => listEquals(m.id, entry.itemId))
        .firstOrNull;
    if (item == null) return;
    final content = item.content;
    final result = await fill(frame, content, [
      if (content.username.isNotEmpty) QuickFillStep.username,
      if (content.password.isNotEmpty) QuickFillStep.password,
    ]);
    if (!ref.mounted || result != TypeResult.ok) return;
    await ref
        .read(quickFillControllerProvider.notifier)
        .rememberWebChoice(frame.origin, item.id);
  }

  /// "Başka bir kayıt seç", "KeyKey ile doldur" ve "açmak için tıkla":
  /// seçim penceresi bu çerçeve için açılır (kilitliyse önce kilit).
  Future<void> _choose(int connection, Map<String, Object?> json) async {
    final frame = BrowserFrame.fromMessage(connection, json);
    if (frame == null) return;
    final field = fieldFromMessage(json['field']);
    var biometricTried = false;
    if (ref.read(vaultControllerProvider) is VaultLocked) {
      // Kilitliyken yalnızca Windows Hello: KeyKey'in penceresi açılmaz,
      // kilit açılınca liste kendini yeniler (proje sahibi, 2026-12-08).
      // Hello yoksa ya da geçilmezse ana parola için pencere açılır.
      switch (await _unlockInPlace()) {
        case _InPlace.unavailable:
          break;
        case _InPlace.unlocked || _InPlace.busy:
          return;
        case _InPlace.failed:
          biometricTried = true;
      }
      if (!ref.mounted) return;
    }
    ref
        .read(quickFillControllerProvider.notifier)
        .openForFrame(frame, field, biometricTried: biometricTried);
  }

  /// Hello'yu pencere açmadan sorar. Açılan kasa kısayolun 2 dakikasıyla
  /// açık kalır; pencere gizli olduğundan sonra ayarına göre kilitlenir
  /// (AutoLockScope). Başka bir istek Hello'yu zaten sorduysa `busy`:
  /// ikinci Hello ya da pencere açılmaz.
  @override
  Future<_InPlace> _unlockInPlace() async {
    if (_unlocking) return _InPlace.busy;
    _unlocking = true;
    try {
      return await _askHello();
    } finally {
      _unlocking = false;
    }
  }

  Future<_InPlace> _askHello() async {
    final vault = ref.read(vaultControllerProvider.notifier);
    if (!await vault.isBiometricUsable()) return _InPlace.unavailable;
    if (!ref.mounted) return _InPlace.busy;
    switch (ref.read(vaultControllerProvider)) {
      case VaultOpen():
        return _InPlace.unlocked;
      case VaultLocked():
        break;
      default:
        return _InPlace.busy;
    }
    final grace = ref.read(quickFillGraceProvider.notifier)..start();
    try {
      final l10n = lookupAppLocalizations(
        basicLocaleListResolution(
          PlatformDispatcher.instance.locales,
          AppLocalizations.supportedLocales,
        ),
      );
      final outcome = await vault.unlockWithBiometric(
        BiometricTexts(
          title: l10n.biometricUnlockTitle,
          negativeButton: l10n.biometricUseMasterPassword,
        ),
      );
      if (outcome is BiometricSuccess) return _InPlace.unlocked;
    } on Exception {
      // Hello hatası: ana parola yolu.
    }
    if (ref.mounted && ref.read(vaultControllerProvider) is! VaultOpen) {
      grace.clear();
    }
    return _InPlace.failed;
  }

  bool _unlocking = false;

  /// Eklentinin bu bilgisayarda en az bir kez bağlandığı kaydedilir;
  /// kilitliyken site listesi ancak ondan sonra yazılır.
  Future<void> _rememberExtension() async {
    final settings = ref.read(desktopSettingsProvider).value;
    if (settings == null || settings.extensionSeen) return;
    await ref
        .read(desktopSettingsProvider.notifier)
        .change((s) => s.copyWith(extensionSeen: true));
    if (ref.mounted) _scheduleIndexWrite();
  }

  /// Kısayol tarayıcıdayken (Zen ya da Firefox): odaklı kutusu olan çerçeve.
  /// Birden çok tarayıcı bağlıysa yalnızca öndeki pencereye sorulur. Eklenti
  /// yoksa ya da [contextTimeout] içinde yanıt gelmezse `null` (tuşla
  /// yazılır).
  Future<BrowserFocus?> focusedFrame() async {
    final link = _link;
    for (final connection in state.connections) {
      if (link != null && !await link.api.isForeground(connection)) continue;
      final reply = await _request(connection, {
        'type': 'context',
      }, contextTimeout);
      if (reply == null || reply['found'] != true) continue;
      final frame = BrowserFrame.fromMessage(connection, reply);
      if (frame != null) {
        return BrowserFocus(frame, fieldFromMessage(reply['field']));
      }
    }
    return null;
  }

  /// Kaydı [frame]'e doldurur. Eklenti doldurmadan hemen önce sayfanın
  /// kökenini yeniden denetler; değiştiyse hiçbir şey doldurulmaz.
  Future<TypeResult> fill(
    BrowserFrame frame,
    LoginContent content,
    List<QuickFillStep> steps, {
    String text = '',
  }) async {
    final reply = await _request(frame.connection, {
      'type': 'fillNow',
      ...frame.toMessage(),
      if (steps.contains(QuickFillStep.username)) 'username': content.username,
      if (steps.contains(QuickFillStep.password)) 'password': content.password,
      // 2FA kodu (Alt+K): odaklı kutuya.
      if (steps.contains(QuickFillStep.text)) 'text': text,
    }, fillTimeout);
    return switch (reply?['result']) {
      'ok' => TypeResult.ok,
      _ => TypeResult.windowChanged,
    };
  }

  /// [origin] ile eşleşen, çöpte olmayan kayıtlar; önce tam alan adı.
  /// Kasa açık değilse ya da kayıtlar yüklenemezse `null`.
  @override
  Future<List<LoginItem>?> _matches(WebOrigin origin) async {
    final items = await _loadedLogins();
    if (items == null || !ref.mounted) return null;
    return await _rank(items, origin);
  }

  /// Kilitliyken site listesinden [origin] ile eşleşenler; liste kapalıysa,
  /// yoksa ya da başka kasanınsa `null`.
  Future<List<LoginItem>?> _lockedMatches(
    Uint8List vaultId,
    WebOrigin origin,
  ) async {
    final index = _lockedIndex;
    if (index == null) return null;
    final items = await index.read(vaultId);
    if (items == null || !ref.mounted) return null;
    return await _rank(items, origin);
  }

  /// [origin] ile eşleşenler; önce tam alan adı, sonra aynı site.
  Future<List<LoginItem>?> _rank(
    Iterable<LoginItem> items,
    WebOrigin origin,
  ) async {
    final PublicSuffixList suffixes;
    try {
      suffixes = await ref.read(publicSuffixListProvider.future);
    } on Exception {
      return null;
    }
    if (!ref.mounted) return null;
    final exact = <LoginItem>[];
    final site = <LoginItem>[];
    for (final item in items) {
      if (item.content.isTrashed) continue;
      switch (webMatchKind(item, origin.host, suffixes)) {
        case LoginMatchKind.exactHost:
          exact.add(item);
        case LoginMatchKind.sameSite:
          site.add(item);
        case _:
          break;
      }
    }
    int byName(LoginItem a, LoginItem b) =>
        a.content.name.toLowerCase().compareTo(b.content.name.toLowerCase());
    return [...exact..sort(byName), ...site..sort(byName)];
  }

  Future<Iterable<LoginItem>?> _loadedLogins() async {
    if (ref.read(vaultControllerProvider) is! VaultOpen) return null;
    final current = ref.read(loginsControllerProvider);
    if (current is LoginsLoaded) return current.items;
    final loaded = Completer<Iterable<LoginItem>?>();
    final subscription = ref.listen(loginsControllerProvider, (_, next) {
      if (next is LoginsLoaded && !loaded.isCompleted) {
        loaded.complete(next.items);
      }
    });
    try {
      return await loaded.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
    } finally {
      subscription.close();
    }
  }

  @override
  String _newToken() => base64Url
      .encode(List<int>.generate(16, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  Future<Map<String, Object?>?> _request(
    int connection,
    Map<String, Object?> message,
    Duration timeout,
  ) async {
    final id = _nextId++;
    final completer = Completer<Map<String, Object?>>();
    _pending[id] = completer;
    _send(connection, {'id': id, ...message});
    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      return null;
    } finally {
      _pending.remove(id);
    }
  }

  @override
  void _send(int connection, Map<String, Object?> message) {
    final link = _link;
    if (link == null) return;
    unawaited(link.api.send(connection, jsonEncode({'v': 1, ...message})));
  }

  void _broadcast(Map<String, Object?> message) {
    for (final connection in state.connections) {
      _send(connection, message);
    }
  }

  void _failPending() {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(TimeoutException('köprü kapandı'));
      }
    }
    _pending.clear();
  }
}

/// Hello'nun pencere açmadan sorulmasının sonucu.
enum _InPlace { unavailable, unlocked, failed, busy }

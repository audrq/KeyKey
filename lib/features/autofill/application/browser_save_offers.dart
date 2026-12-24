part of 'browser_bridge.dart';

/// Zen'de gönderilen bir formun şifresi (Faz 9): eklentiye yalnızca token
/// gider; şifre burada [BrowserBridge.tokenLifetime] boyunca, şerit
/// kapanana ya da kullanılana kadar durur. Kilit onu silmez: şerit açıkken
/// kasa kilitlenirse "Kaydet" Hello'yu sorar.
final class _SaveOffer {
  const new(
    this.connection,
    this.origin,
    this.site,
    this.username,
    this.password,
    this.issued, {
    this.oldPassword,
  });

  final int connection;
  final WebOrigin origin;

  /// Kayıtlı alan adı: "Bu sitede sorma" buna göre.
  final String site;
  final String username;
  final String password;
  final LockInstant issued;

  /// Şifre değiştirme formunda eski şifre: kullanıcı adı yoksa hangi
  /// kaydın güncelleneceğini o söyler.
  final String? oldPassword;
}

/// Kaydetme şeridinin KeyKey tarafı. Tasarım: `resources/docs/
/// sifre-kaydetme.md`, "KeyKey (Dart)" ve "Güvenlik".
mixin _SaveOffers on Notifier<BrowserBridgeState> {
  final _saveOffers = <String, _SaveOffer>{};

  /// Kasa kilitliyken istenen düzenleme ve isteğin anı: kasa açılınca
  /// kayıtla yeniden eşleştirilip kayıt ekranına geçer; açılmazsa
  /// [BrowserBridge.editLifetime] sonra düşer.
  (_SaveOffer, LockInstant)? _pendingEdit;

  /// En erken dolacak öneriye ya da bekleyen düzenlemeye kurulu; ikisi de
  /// boşken `null`.
  Timer? _expiryTimer;

  /// Zamanlayıcının beklediği en kısa ve en uzun süre. Alt sınır, saatin
  /// gerisinde kalan bir dönüşün sıkı döngüye girmesini önler; üst sınır,
  /// uykuda saymayan bir zamanlayıcının şifreyi uyanınca bekletmesini.
  static const _minExpiryWait = Duration(seconds: 1);
  static const _maxExpiryWait = Duration(seconds: 15);

  /// Şeritteki "Kaydet" Hello'yu sorup geçemediği an; kilit ekranı bir kez
  /// tüketir ([takeHelloJustTried]).
  LockInstant? _helloTried;

  /// Bu süreden eski işaret sayılmaz: pencere olayı hiç gelmediyse sonraki
  /// gerçek açılışta Hello yine sorulur.
  static const _helloTriedLifetime = Duration(seconds: 5);

  /// Bellekte şifresi duran önerilerin token'ları.
  @visibleForTesting
  Set<String> get heldOffers => {..._saveOffers.keys};

  /// Kasanın açılmasını bekleyen bir düzenleme var mı.
  @visibleForTesting
  bool get hasPendingEdit => _pendingEdit != null;

  // BrowserBridge'in verdikleri.
  BrowserLink? get _link;
  Future<_InPlace> _unlockInPlace();
  Future<List<LoginItem>?> _matches(WebOrigin origin);
  String _newToken();
  void _send(int connection, Map<String, Object?> message);

  /// Bekleyen önerilerin tavanı; en eskiler atılır.
  static const _maxOffers = 20;

  /// Sayfanın gönderdiği değerlerin üst sınırı.
  static const _maxLength = 1000;

  NeverSaveSites? get _neverSites => ref.read(neverSaveSitesProvider);

  Future<String?> _siteOf(WebOrigin origin) async {
    if (origin.isLocalhost) return origin.host;
    try {
      final suffixes = await ref.read(publicSuffixListProvider.future);
      return suffixes.registrableDomain(origin.host) ?? origin.host;
    } on Exception {
      return null;
    }
  }

  static LoginItem? _sameUser(Iterable<LoginItem> matches, String username) {
    final wanted = username.trim();
    for (final item in matches) {
      if (item.content.username.trim() == wanted) return item;
    }
    return null;
  }

  /// Önerinin güncelleyeceği kayıt; yoksa yeni kayıt. Kullanıcı adı varsa
  /// aynı kullanıcı adlı kayıt. Yoksa (yalnızca şifre soran formlar) eski
  /// şifreyi tutan kayıt, o da yoksa sitede tek kayıt varsa o.
  static LoginItem? _recordFor(
    List<LoginItem> matches,
    String username,
    String? oldPassword,
  ) {
    if (username.trim().isNotEmpty) return _sameUser(matches, username);
    if (oldPassword != null) {
      for (final item in matches) {
        if (item.content.password == oldPassword) return item;
      }
    }
    return matches.length == 1 ? matches.single : null;
  }

  /// Kasada zaten var mı: aynı kaydın şifresi aynıysa; kullanıcı adı
  /// yoksa sitedeki herhangi bir kaydın şifresi aynıysa (KeyKey'in
  /// doldurduğu şifreyle giriş).
  static bool _alreadySaved(
    List<LoginItem> matches,
    LoginItem? record,
    String username,
    String password,
  ) {
    if (record != null && record.content.password == password) return true;
    return username.trim().isEmpty &&
        matches.any((i) => i.content.password == password);
  }

  /// Hello az önce şeritten soruldu ve geçilmedi mi? Yanıt bir kez `true`.
  bool takeHelloJustTried() {
    final tried = _helloTried;
    _helloTried = null;
    return tried != null &&
        !ref.read(lockClockProvider).hasPassed(tried, _helloTriedLifetime);
  }

  /// Süresi dolanları siler ve zamanlayıcıyı kalanlara göre kurar.
  void _dropExpiredOffers() {
    final clock = ref.read(lockClockProvider);
    _saveOffers.removeWhere(
      (_, o) => clock.hasPassed(o.issued, BrowserBridge.tokenLifetime),
    );
    final pending = _pendingEdit;
    if (pending != null &&
        clock.hasPassed(pending.$2, BrowserBridge.editLifetime)) {
      _pendingEdit = null;
    }
    _scheduleExpiry();
  }

  /// Öneri olayı gelmese de şifre süresinden uzun bellekte kalmasın diye tek
  /// zamanlayıcı. Silme kararı yine [_dropExpiredOffers]'ta, kilit saatiyle:
  /// erken dönerse yalnızca yeniden kurulur. Liste her değiştiğinde çağrılır.
  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final now = ref.read(lockClockProvider).read();
    Duration left(LockInstant issued, Duration limit) {
      final wall = now.wall.difference(issued.wall);
      final monotonic = now.monotonic - issued.monotonic;
      return limit - (wall > monotonic ? wall : monotonic);
    }

    final pending = _pendingEdit;
    final waits = [
      for (final offer in _saveOffers.values)
        left(offer.issued, BrowserBridge.tokenLifetime),
      if (pending != null) left(pending.$2, BrowserBridge.editLifetime),
    ];
    if (waits.isEmpty) return;
    var wait = waits.reduce((a, b) => a < b ? a : b);
    if (wait < _minExpiryWait) wait = _minExpiryWait;
    if (wait > _maxExpiryWait) wait = _maxExpiryWait;
    _expiryTimer = Timer(wait, _dropExpiredOffers);
  }

  /// Bağlantı koptu: onun şeridi artık yok, şifreleri unutulur. Kullanıcının
  /// "Düzenle" dediği istek ([_pendingEdit]) kendi süresini bekler.
  void _forgetOffers(int connection) {
    _saveOffers.removeWhere((_, o) => o.connection == connection);
    _scheduleExpiry();
  }

  /// `offerDone`: şerit kapandı.
  void _offerDone(Object? token) {
    _saveOffers.remove(token);
    _scheduleExpiry();
  }

  /// Köprü kapanıyor.
  void _clearOffers() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _saveOffers.clear();
    _pendingEdit = null;
  }

  /// Kasa açıldı: bekleyen düzenleme süresi geçmediyse kayıt ekranına.
  void _openPendingEdit() {
    _dropExpiredOffers();
    final pending = _pendingEdit;
    _pendingEdit = null;
    _scheduleExpiry();
    if (pending != null) unawaited(_requestEdit(pending.$1));
  }

  /// `offer`: kasada aynısı varsa ya da sorulmayacaksa `skip`; yoksa
  /// `new`, `update` (kaydın adıyla) ya da kilitliyken `locked`.
  Future<void> _offer(int connection, int id, Map<String, Object?> json) async {
    void reply(String state, [Map<String, Object?> extra = const {}]) => _send(
      connection,
      {'id': id, 'type': 'offerState', 'state': state, ...extra},
    );
    final origin = WebOrigin.parse(json['origin']);
    final username = json['username'];
    final password = json['password'];
    final old = json['oldPassword'];
    final oldPassword =
        old is String && old.isNotEmpty && old.length <= _maxLength
        ? old
        : null;
    final settings = ref.read(desktopSettingsProvider).value;
    if (origin == null ||
        !origin.isSecure ||
        username is! String ||
        password is! String ||
        password.isEmpty ||
        password.length > _maxLength ||
        username.length > _maxLength ||
        (settings != null && !settings.offerSave)) {
      reply('skip');
      return;
    }
    final site = await _siteOf(origin);
    final never = await _neverSites?.read() ?? const <String>{};
    if (!ref.mounted) return;
    if (site == null || never.contains(site)) {
      reply('skip');
      return;
    }
    final String state;
    String? name;
    switch (ref.read(vaultControllerProvider)) {
      case VaultOpen():
        final matches = await _matches(origin);
        if (!ref.mounted) return;
        if (matches == null) {
          reply('skip');
          return;
        }
        final existing = _recordFor(matches, username, oldPassword);
        if (_alreadySaved(matches, existing, username, password)) {
          reply('skip');
          return;
        }
        state = existing == null ? 'new' : 'update';
        name = existing?.content.name;
      case VaultLocked():
        state = 'locked';
      default:
        reply('skip');
        return;
    }
    // Beklerken bağlantı koptuysa şifre tutulmaz.
    if (!this.state.connections.contains(connection)) return;
    final token = _newToken();
    _saveOffers[token] = _SaveOffer(
      connection,
      origin,
      site,
      username.trim(),
      password,
      ref.read(lockClockProvider).read(),
      oldPassword: oldPassword,
    );
    while (_saveOffers.length > _maxOffers) {
      _saveOffers.remove(_saveOffers.keys.first);
    }
    _dropExpiredOffers();
    reply(state, {'token': token, 'site': site, 'name': ?name});
  }

  /// Şeritteki gerçek bir tıklama: `save`, `edit`, `never`, `dismiss`.
  Future<void> _offerAction(
    int connection,
    int id,
    Map<String, Object?> json,
  ) async {
    void result(String value) =>
        _send(connection, {'id': id, 'type': 'offerResult', 'result': value});
    _dropExpiredOffers();
    final token = json['token'];
    final entry = token is String ? _saveOffers[token] : null;
    if (token is! String || entry == null || entry.connection != connection) {
      result('failed');
      return;
    }
    // Tıklama Zen'de olduysa Zen öndedir (Faz 8'in `fill` denetimi).
    final link = _link;
    if (link == null || !await link.api.isForeground(connection)) {
      if (ref.mounted) result('cancelled');
      return;
    }
    if (!ref.mounted) return;
    switch (json['action']) {
      case 'dismiss':
        _offerDone(token);
        result('cancelled');
      case 'never':
        _offerDone(token);
        await _neverSites?.add(entry.site);
        if (ref.mounted) result('cancelled');
      case 'edit':
        _offerDone(token);
        await _requestEdit(entry);
        if (ref.mounted) result('editing');
      case 'save':
        await _saveOffer(token, entry, result);
      default:
        result('failed');
    }
  }

  Future<void> _saveOffer(
    String token,
    _SaveOffer entry,
    void Function(String) result,
  ) async {
    if (ref.read(vaultControllerProvider) is VaultLocked) {
      final unlocked = await _unlockInPlace();
      if (!ref.mounted) return;
      if (unlocked == _InPlace.busy) {
        result('cancelled');
        return;
      }
      if (unlocked != _InPlace.unlocked) {
        // Hello yok ya da geçilmedi: kayıt ekranı açılır, kilit ekranı
        // ana parolayı ister.
        _offerDone(token);
        if (unlocked == _InPlace.failed) {
          _helloTried = ref.read(lockClockProvider).read();
        }
        await _requestEdit(entry);
        if (ref.mounted) result('editing');
        return;
      }
    }
    _offerDone(token);
    final matches = await _matches(entry.origin);
    if (!ref.mounted) return;
    if (matches == null) {
      result('failed');
      return;
    }
    final existing = _recordFor(matches, entry.username, entry.oldPassword);
    final logins = ref.read(loginsControllerProvider.notifier);
    try {
      if (_alreadySaved(matches, existing, entry.username, entry.password)) {
        result('same');
      } else if (existing == null) {
        await logins.add(_draftFor(entry));
        if (ref.mounted) result('saved');
      } else {
        // Eski parola kaydın geçmişine girer (LoginsController.update).
        await logins.update(
          existing,
          existing.content.copyWith(password: entry.password),
        );
        if (ref.mounted) result('updated');
      }
    } on Exception {
      if (ref.mounted) result('failed');
    }
  }

  /// Yeni kayıt: ad alan adı (`www.` olmadan), adres sayfanın kökeni.
  static LoginContent _draftFor(_SaveOffer entry) {
    final host = entry.origin.host;
    return LoginContent(
      name: host.startsWith('www.') ? host.substring(4) : host,
      username: entry.username,
      password: entry.password,
      urls: [entry.origin.serialized],
    );
  }

  /// Pencere öne gelir. Kasa açıksa kayıt ekranı taslakla açılır; kilitliyse
  /// kilit ekranı görünür, düzenleme kasa açılınca ([_openPendingEdit]):
  /// hangi kaydın güncelleneceği ancak o zaman bilinir.
  Future<void> _requestEdit(_SaveOffer entry) async {
    unawaited(ref.read(desktopBridgeProvider)?.api.showMainWindow());
    if (ref.read(vaultControllerProvider) is! VaultOpen) {
      _pendingEdit = (entry, ref.read(lockClockProvider).read());
      _scheduleExpiry();
      return;
    }
    _pendingEdit = null;
    _scheduleExpiry();
    final matches = await _matches(entry.origin);
    if (!ref.mounted || matches == null) return;
    final existing = _recordFor(matches, entry.username, entry.oldPassword);
    ref
        .read(saveEditorProvider.notifier)
        .request(
          existing == null
              ? SaveEditRequest(_draftFor(entry))
              : SaveEditRequest(
                  existing.content.copyWith(password: entry.password),
                  existingId: existing.id,
                ),
        );
  }
}

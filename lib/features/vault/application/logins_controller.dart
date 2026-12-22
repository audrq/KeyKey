import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

/// Çözülmüş kayıtların durumu.
sealed class LoginsState {
  const new();

  static const empty = LoginsLoading();
}

/// Kasa kilitli veya kayıtlar henüz çözülmedi. Bellekte kayıt yok.
final class LoginsLoading extends LoginsState {
  const new();
}

/// Kayıtlar depodan okunamadı (SQLite ya da giriş/çıkış hatası). Ekran
/// hatayı ve "yeniden dene"yi gösterir; bellekte kayıt yok.
final class LoginsFailed extends LoginsState {
  const new();
}

final class LoginsLoaded extends LoginsState {
  new({required List<LoginItem> items, required this.unreadableCount})
    : indexed = items.map(IndexedLogin.new).toList(growable: false);

  final List<IndexedLogin> indexed;
  final int unreadableCount;

  Iterable<LoginItem> get items => indexed.map((login) => login.item);

  List<LoginItem> get trashed =>
      items.where((item) => item.content.isTrashed).toList(growable: false);
}

/// Açık oturum için depoyu kurar. Testler ve `main` doldurur.
final loginRepositoryFactoryProvider =
    Provider<LoginRepository Function(VaultSession)>(
      (ref) => throw UnimplementedError('Kayıt deposu sağlanmadı.'),
    );

final loginsControllerProvider =
    NotifierProvider<LoginsController, LoginsState>(LoginsController.new);

/// Çözülmüş kayıtları tutar. Kasa kilitlenince hepsini bırakır.
class LoginsController extends Notifier<LoginsState> {
  LoginRepository? _repository;

  /// Her yeniden kurulumda artar. Kilitten önce başlamış bir yükleme sonradan
  /// biterse sonucu çöpe gider, kasa kilitliyken kayıtlar geri gelmez.
  int _generation = 0;

  /// Biten her yazmada artar. Okuma sürerken bir yazma biterse okunan liste
  /// o yazmayı kaçırmış olabilir; okuma baştan yapılır, yoksa yazma ekrandan
  /// silinir ve sonraki işlem eski kopyayı geri yazardı.
  int _writes = 0;

  @override
  LoginsState build() {
    _generation++;
    final vault = ref.read(vaultControllerProvider.notifier)
      ..addLockListener(_wipe);
    ref.onDispose(() {
      vault.removeLockListener(_wipe);
      // Süren yükleme atılmış denetleyiciye yazmasın; uygulama kapanırken
      // oturum kilit dinleyicisi çağrılmadan kapanabilir.
      _generation++;
    });

    final status = ref.watch(vaultControllerProvider);
    if (status is! VaultOpen) {
      _repository = null;
      return const LoginsLoading();
    }
    final repository = ref.read(loginRepositoryFactoryProvider)(status.session);
    _repository = repository;
    unawaited(_load(repository, _generation));
    return const LoginsLoading();
  }

  /// Kilit anında çözülmüş kayıtları bırakır, sonraki kareyi beklemez.
  void _wipe() {
    _generation++;
    _repository = null;
    state = const LoginsLoading();
  }

  Future<void> _load(LoginRepository repository, int generation) async {
    LoadedLogins loaded;
    List<LoginItem> kept;
    int writes;
    do {
      writes = _writes;
      try {
        loaded = await repository.loadAll();
        kept = await repository.purgeExpiredTrash(loaded.items);
      } on VaultLockedException {
        // Yükleme sürerken kilitlendi, anahtarlar artık yok.
        if (generation == _generation) rethrow;
        return;
      } on Exception {
        // Yeniden okumada eski liste görünür kalır; ilk yüklemede ekran
        // sonsuza dek "yükleniyor" kalmasın.
        if (generation == _generation && state is! LoginsLoaded) {
          state = const LoginsFailed();
        }
        return;
      }
      if (generation != _generation) return;
    } while (writes != _writes);
    state = LoginsLoaded(items: kept, unreadableCount: loaded.unreadableCount);
  }

  /// Yükleme başarısız olduysa yeniden dener.
  Future<void> retry() async {
    final repository = _repository;
    if (repository == null || state is! LoginsFailed) return;
    state = const LoginsLoading();
    try {
      await _load(repository, ++_generation);
    } on VaultLockedException {
      // Okuma sürerken kilitlendi; kilit ekranı zaten geliyor.
    }
  }

  /// Kasa açıkken kayıtları yeniden okur; örneğin arka plandayken doldurma
  /// ekranı bir parola eklemiş ya da değiştirmiş olabilir. Okuma sürerken
  /// eski liste görünür.
  Future<void> reload() async {
    final repository = _repository;
    if (repository == null) return;
    final loading = _load(repository, ++_generation);
    _reloading = loading;
    try {
      await loading;
    } on VaultLockedException {
      // Okuma sürerken kilitlendi; kilit ekranı zaten geliyor.
    } finally {
      if (identical(_reloading, loading)) _reloading = null;
    }
  }

  /// Sürmekte olan [reload]; bitince `null`.
  Future<void>? _reloading;

  LoginRepository get _openRepository {
    final repository = _repository;
    if (repository == null) throw const VaultLockedException();
    return repository;
  }

  Future<LoginItem> add(LoginContent content) async {
    final item = await _openRepository.add(content);
    _replaceItems((items) => [...items, item]);
    return item;
  }

  /// İçe aktarılan kayıtları sırayla ekler. Yarıda kilitlenirse o ana kadar
  /// yazılanlar kalır.
  Future<List<LoginItem>> addAll(List<LoginContent> contents) async {
    final repository = _openRepository;
    final added = <LoginItem>[];
    try {
      for (final content in contents) {
        added.add(await repository.add(content));
      }
    } finally {
      _replaceItems((items) => [...items, ...added]);
    }
    return added;
  }

  /// [edited] içeriğini kaydın veritabanındaki en son haline tek işlem
  /// içinde uygular; parola değiştiyse eskisi en son halin geçmişine
  /// eklenir. [item] düzenlemenin dayandığı kopyadır; dokunulmayan alanlar
  /// ve passkey'ler en son halden korunur. Sürmekte olan yeniden okuma
  /// beklenir, böylece biterken belleği eski halle değiştirmez.
  Future<LoginItem> update(LoginItem item, LoginContent edited) async {
    await _settled();
    final updated = await _openRepository.update(item, edited);
    _swap(updated);
    return updated;
  }

  /// Düzenleme formunun kaydı. Form açıkken ya da liste yenilenmeden önce
  /// kayıt değişmiş olabilir; dokunulmayan alanlar veritabanındaki en son
  /// satırdan tek işlem içinde korunur.
  Future<LoginItem> saveEdit(LoginItem original, LoginContent form) =>
      update(original, form);

  /// Sürmekte olan yeniden okumaların hepsini bekler; okuma sürerken yenisi
  /// başlarsa onu da.
  Future<void> _settled() async {
    for (
      var reloading = _reloading;
      reloading != null;
      reloading = _reloading
    ) {
      try {
        await reloading;
      } on Exception {
        // Okuma başarısızsa eldeki liste kullanılır.
      }
      if (identical(_reloading, reloading)) return;
    }
  }

  Future<void> setFavorite(LoginItem item, {required bool favorite}) =>
      _updateMetadata(item, (content) => content.copyWith(favorite: favorite));

  /// Çöp kutusuna taşır.
  Future<void> moveToTrash(LoginItem item, DateTime now) =>
      _updateMetadata(item, (content) => content.copyWith(trashedAt: now));

  /// Klasörü değiştirir; `null` klasörden çıkarır. Geçmişe dokunmaz.
  Future<void> moveToFolder(LoginItem item, String? folder) =>
      _updateMetadata(item, (content) => content.copyWith(folder: folder));

  /// Passkey ekler ya da siler (gerekirse uygulamayı da bağlar). Düzenleme
  /// passkey'lere dokunmadığı için ayrı yol; parola geçmişine dokunmaz.
  /// [change] kaydın en son haline uygulanır.
  Future<void> changePasskeys(
    LoginItem item,
    LoginContent Function(LoginContent) change,
  ) => _updateMetadata(item, change);

  Future<void> restore(LoginItem item) =>
      _updateMetadata(item, (content) => content.copyWith(trashedAt: null));

  /// Bağlı uygulamaların simgelerini kaydın en son haline ekler. Kayıt
  /// artık yoksa (silindi) yazmaz: arka plandaki bir iş silinen kaydı geri
  /// getirmesin.
  Future<void> attachAppIcons(
    LoginItem item,
    Map<String, Uint8List> icons,
  ) async {
    await _settled();
    final current = this.current(item);
    if (current == null) return;
    final updated = await _openRepository.attachAppIcons(current, icons);
    if (updated != null && this.current(updated) != null) _swap(updated);
  }

  /// Kaydın durumdaki en son hali; liste yüklü değilse ya da kayıt artık
  /// yoksa (kalıcı silindi) `null`.
  LoginItem? current(LoginItem item) {
    if (state case LoginsLoaded(:final items)) {
      for (final current in items) {
        if (_sameId(current, item)) return current;
      }
    }
    return null;
  }

  /// Kaydın durumdaki en son hali; yoksa verilen. Ekranın elindeki kopya
  /// eskimiş olabilir: arka planda bekleme süresinde doldurma ekranı kaydı
  /// değiştirmiş, dönüşte liste yeniden okunmuş olabilir.
  LoginItem latest(LoginItem item) {
    if (state case LoginsLoaded(:final items)) {
      for (final current in items) {
        if (_sameId(current, item)) return current;
      }
    }
    return item;
  }

  /// Yalnızca [change]'in dokunduğu alanı yazar; içeriğin geri kalanı
  /// kaydın veritabanındaki en son halinden gelir (senkron listeyi henüz
  /// yenilememiş olabilir).
  Future<void> _updateMetadata(
    LoginItem item,
    LoginContent Function(LoginContent) change,
  ) async {
    _swap(await _openRepository.changeMetadata(latest(item), change));
  }

  /// Geri al düğmesi için: kaydın en son halini kendi durumunda bulur.
  Future<void> restoreById(Uint8List id) async {
    final current = state;
    if (current is! LoginsLoaded) return;
    for (final item in current.items) {
      if (_sameIds(item.id, id) && item.content.isTrashed) {
        await restore(item);
        return;
      }
    }
  }

  Future<void> deletePermanently(LoginItem item) async {
    await _openRepository.deletePermanently(item);
    _replaceItems(
      (items) => items.where((other) => !_sameId(other, item)).toList(),
    );
  }

  /// Kayıt listede yoksa (form açıkken başka yerden silindi, yazma onu
  /// diske geri koydu) eklenir; yoksa kaydedilen kayıt görünmez kalırdı.
  void _swap(LoginItem updated) {
    _replaceItems(
      (items) => items.any((item) => _sameId(item, updated))
          ? [
              for (final item in items)
                if (_sameId(item, updated)) updated else item,
            ]
          : [...items, updated],
    );
  }

  void _replaceItems(List<LoginItem> Function(List<LoginItem>) change) {
    _writes++;
    final current = state;
    if (current is! LoginsLoaded) return;
    state = LoginsLoaded(
      items: change(current.items.toList()),
      unreadableCount: current.unreadableCount,
    );
  }

  static bool _sameId(LoginItem a, LoginItem b) => _sameIds(a.id, b.id);

  static bool _sameIds(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

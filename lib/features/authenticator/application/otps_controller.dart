import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otp_generator.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_parameters.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';

/// İstenen 2FA kaydı artık yok, örneğin bu sırada kalıcı olarak silindi.
final class OtpNotFoundException implements Exception {
  const new();

  @override
  String toString() => 'OtpNotFoundException: 2FA kaydı bulunamadı.';
}

/// Çözülmüş 2FA kayıtlarının durumu.
sealed class OtpsState {
  const new();
}

/// Kasa kilitli veya kayıtlar henüz çözülmedi. Bellekte kayıt yok.
final class OtpsLoading extends OtpsState {
  const new();
}

/// Hesaplar depodan okunamadı; ekran hatayı ve "yeniden dene"yi gösterir.
final class OtpsFailed extends OtpsState {
  const new();
}

final class OtpsLoaded extends OtpsState {
  const new({required this.items, required this.unreadableCount});

  final List<OtpItem> items;
  final int unreadableCount;

  List<OtpItem> get active =>
      items.where((item) => !item.content.isTrashed).toList(growable: false);

  List<OtpItem> get trashed =>
      items.where((item) => item.content.isTrashed).toList(growable: false);

  OtpItem? byId(Uint8List id) {
    for (final item in items) {
      if (listEquals(item.id, id)) return item;
    }
    return null;
  }
}

/// Açık oturum için depoyu kurar. Testler ve `main` doldurur.
final otpRepositoryFactoryProvider =
    Provider<OtpRepository Function(VaultSession)>(
      (ref) => throw UnimplementedError('2FA deposu sağlanmadı.'),
    );

final otpsControllerProvider = NotifierProvider<OtpsController, OtpsState>(
  OtpsController.new,
);

/// Çözülmüş 2FA kayıtlarını tutar. Kasa kilitlenince hepsini bırakır.
class OtpsController extends Notifier<OtpsState> {
  OtpRepository? _repository;

  /// Her yeniden kurulumda artar. Kilitten önce başlamış bir yükleme sonradan
  /// biterse sonucu çöpe gider, kasa kilitliyken kayıtlar geri gelmez.
  int _generation = 0;

  /// Biten her yazmada artar. Okuma sürerken bir yazma biterse okunan liste
  /// o yazmayı kaçırmış olabilir; okuma baştan yapılır, yoksa yazma ekrandan
  /// silinir ve sonraki işlem eski kopyayı geri yazardı.
  int _writes = 0;

  /// Değişiklikler sırayla yazılır. Yoksa iki hızlı dokunuş aynı HOTP
  /// sayacını okuyup aynı kodu iki kez gösterebilir, ya da eski bir kopyayla
  /// yapılan düzenleme ilerlemiş sayacı geri yazabilir.
  Future<void> _queue = Future.value();

  @override
  OtpsState build() {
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
      return const OtpsLoading();
    }
    final repository = ref.read(otpRepositoryFactoryProvider)(status.session);
    _repository = repository;
    unawaited(_load(repository, _generation));
    return const OtpsLoading();
  }

  /// Kilit anında çözülmüş kayıtları bırakır, sonraki kareyi beklemez.
  void _wipe() {
    _generation++;
    _repository = null;
    state = const OtpsLoading();
  }

  Future<void> _load(OtpRepository repository, int generation) async {
    LoadedOtps loaded;
    List<OtpItem> kept;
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
        if (generation == _generation && state is! OtpsLoaded) {
          state = const OtpsFailed();
        }
        return;
      }
      if (generation != _generation) return;
    } while (writes != _writes);
    state = OtpsLoaded(items: kept, unreadableCount: loaded.unreadableCount);
  }

  /// Yükleme başarısız olduysa yeniden dener.
  Future<void> retry() async {
    final repository = _repository;
    if (repository == null || state is! OtpsFailed) return;
    state = const OtpsLoading();
    try {
      await _load(repository, ++_generation);
    } on VaultLockedException {
      // Okuma sürerken kilitlendi; kilit ekranı zaten geliyor.
    }
  }

  OtpRepository get _openRepository {
    final repository = _repository;
    if (repository == null) throw const VaultLockedException();
    return repository;
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<OtpItem> add(OtpContent content) => _serial(() async {
    final item = await _openRepository.add(content);
    _replaceItems((items) => [...items, item]);
    return item;
  });

  /// İçe aktarılan hesapları sırayla ekler. Yarıda kilitlenirse o ana kadar
  /// yazılanlar kalır.
  Future<int> addAll(List<OtpContent> contents) =>
      _serial(() => _addAll(contents));

  Future<int> _addAll(List<OtpContent> contents) async {
    final repository = _openRepository;
    final added = <OtpItem>[];
    try {
      for (final content in contents) {
        added.add(await repository.add(content));
      }
    } finally {
      _replaceItems((items) => [...items, ...added]);
    }
    return added.length;
  }

  /// [action]'i 2FA yazma sırasını tutarak çalıştırır ve ona sıraya girmeyen
  /// bir `addAll` verir. Çağıran işlemi (transaction) [action] içinde açar:
  /// böylece kilit sırası her zaman kuyruk → işlem olur ve sıraya girmiş bir
  /// 2FA yazması işlemi beklemez.
  ///
  /// [action] içinde bu denetleyicinin başka genel metodu ([add], [update],
  /// [saveEdit], [nextHotpCode] vb.) çağrılmamalıdır; aynı kuyruğu bekleyip
  /// kendini kilitler.
  Future<T> runExclusive<T>(
    Future<T> Function(Future<int> Function(List<OtpContent>) addAll) action,
  ) => _serial(() => action(_addAll));

  /// [content], [item]'dan türetilmiş yeni içeriktir.
  ///
  /// [item] eskimiş olabilir; veritabanındaki en son satır tek işlem içinde
  /// okunur, dokunulmayan alanlar ve HOTP sayacı korunur.
  Future<OtpItem> update(OtpItem item, OtpContent content) => _serial(() async {
    final repository = _openRepository;
    _latest(item);
    final updated = await repository.update(item, content);
    _swap(updated);
    return updated;
  });

  /// Düzenleme formunun kaydı. Form açıkken ya da liste yenilenmeden önce
  /// senkron kaydı değiştirmiş olabilir; dokunulmayan alanlar, gizli anahtar
  /// ve HOTP sayacı veritabanındaki en son satırdan tek işlem içinde korunur.
  Future<OtpItem> saveEdit(OtpItem original, OtpContent form) =>
      _serial(() async {
        final repository = _openRepository;
        final current = _latest(original);
        final updated = await repository.changeLatest(
          current,
          (latest) => form.rebase(original: original.content, latest: latest),
        );
        _swap(updated);
        return updated;
      });

  /// Yalnızca düzenleme bilgisini değiştirir, veritabanındaki en son kayıt
  /// üzerinden (senkron listeyi henüz yenilememiş olabilir).
  Future<void> _updateLatest(
    OtpItem item,
    OtpContent Function(OtpContent) change,
  ) => _serial(() async {
    _swap(await _openRepository.changeLatest(_latest(item), change));
  });

  Future<void> setFavorite(OtpItem item, {required bool favorite}) =>
      _updateLatest(item, (content) => content.copyWith(favorite: favorite));

  /// Çöp kutusuna taşır.
  Future<void> moveToTrash(OtpItem item, DateTime now) =>
      _updateLatest(item, (content) => content.copyWith(trashedAt: now));

  Future<void> restore(OtpItem item) =>
      _updateLatest(item, (content) => content.copyWith(trashedAt: null));

  /// Geri al düğmesi için: kaydın en son halini kendi durumunda bulur.
  Future<void> restoreById(Uint8List id) async {
    final current = state;
    if (current is! OtpsLoaded) return;
    final item = current.byId(id);
    if (item != null && item.content.isTrashed) await restore(item);
  }

  Future<void> deletePermanently(OtpItem item) => _serial(() async {
    await _openRepository.deletePermanently(item);
    _replaceItems(
      (items) =>
          items.where((other) => !listEquals(other.id, item.id)).toList(),
    );
  });

  /// HOTP için yeni kod üretir.
  ///
  /// Sayaç önce artırılıp diske yazılır, kod ondan sonra döner. Böylece
  /// uygulama yarıda kapansa da aynı kod iki kez görünmez. Kod, kayıttaki
  /// eski sayaç değeriyle hesaplanır.
  Future<String> nextHotpCode(OtpItem item) => _serial(() async {
    // Sayaç veritabanındaki en son değerden ilerler: senkron başka cihazın
    // ilerlettiği sayacı yazdıysa aynı kod ikinci kez üretilmez.
    late OtpParameters used;
    final updated = await _openRepository.changeLatest(_latest(item), (
      content,
    ) {
      used = content.parameters;
      return content.copyWith(parameters: used.withNextCounter());
    });
    _swap(updated);
    return OtpGenerator.hotp(
      secret: used.secret,
      counter: used.counter!,
      algorithm: used.algorithm,
      digits: used.digits,
    );
  });

  /// Durumdaki en son kopya; liste yeniden okunurken verilen kopya döner.
  /// Liste yüklüyken kayıt artık yoksa (silindi) [OtpNotFoundException].
  OtpItem _latest(OtpItem item) {
    final current = state;
    if (current is! OtpsLoaded) return item;
    final latest = current.byId(item.id);
    if (latest == null) throw const OtpNotFoundException();
    return latest;
  }

  /// Kayıt listede yoksa (form açıkken başka yerden silindi, yazma onu diske
  /// geri koydu) eklenir; yoksa kaydedilen kayıt görünmez kalırdı.
  void _swap(OtpItem updated) {
    _replaceItems(
      (items) => items.any((item) => listEquals(item.id, updated.id))
          ? [
              for (final item in items)
                if (listEquals(item.id, updated.id)) updated else item,
            ]
          : [...items, updated],
    );
  }

  void _replaceItems(List<OtpItem> Function(List<OtpItem>) change) {
    _writes++;
    final current = state;
    if (current is! OtpsLoaded) return;
    state = OtpsLoaded(
      items: List.unmodifiable(change(current.items.toList())),
      unreadableCount: current.unreadableCount,
    );
  }
}

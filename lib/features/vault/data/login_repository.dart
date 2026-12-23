import 'dart:typed_data';

import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:sodium/sodium_sumo.dart';

/// Çözülmüş bir parola kaydı. Yalnızca kasa açıkken bellekte durur.
final class LoginItem {
  const new({
    required this.id,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
  });

  final Uint8List id;
  final LoginContent content;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Kayıtları yükleme sonucu.
final class LoadedLogins {
  const new({required this.items, required this.unreadableCount});

  final List<LoginItem> items;

  /// Açılamayan kayıt sayısı. Bunlara dokunulmaz, kullanıcıya bildirilir.
  final int unreadableCount;
}

/// Parola kayıtlarını şifreleyip saklar ve çözer.
///
/// Kasa kilitlenince [VaultSession] kullanılamaz hale gelir, bu yüzden her
/// işlem anahtarlara o anda ulaşır.
class LoginRepository {
  new({
    required this._store,
    required this._session,
    required this._sodium,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const recordType = 'login';

  /// Çöp kutusundaki kaydın kalıcı silinmeden önce bekleyeceği süre.
  static const trashRetention = Duration(days: 30);

  final VaultStore _store;
  final VaultSession _session;
  final SodiumSumo _sodium;
  final DateTime Function() _clock;

  /// Bütün parola kayıtlarını çözer. Açılamayan kayıt listeyi düşürmez.
  Future<LoadedLogins> loadAll() async {
    final stored = await _store.recordsOfType(recordType);
    final cipher = _session.records;
    final records = [
      for (final record in stored) (id: record.id, blob: record.blob),
    ];
    final contents = await cipher.decryptAll<LoginContent>(
      recordType,
      records,
      _parseLoginContent,
    );
    // İş sürerken kasa kilitlendiyse çözülen kayıtları döndürme.
    final _ = _session.records;
    final items = <LoginItem>[];
    var unreadable = 0;
    for (final (index, content) in contents.indexed) {
      if (content == null) {
        unreadable++;
        continue;
      }
      final record = stored[index];
      items.add(
        LoginItem(
          id: record.id,
          content: content,
          createdAt: record.createdAt,
          updatedAt: record.updatedAt,
        ),
      );
    }
    return LoadedLogins(items: items, unreadableCount: unreadable);
  }

  Future<LoginItem> add(LoginContent content) async {
    final now = _clock();
    final item = LoginItem(
      id: _sodium.randombytes.buf(RecordCipher.recordIdLength),
      content: content,
      createdAt: now,
      updatedAt: now,
    );
    await _write(item);
    return item;
  }

  /// [edited] içeriğini kaydın veritabanındaki en son haline tek işlem
  /// içinde uygular ve yazar. Parola değiştiyse eskisi en son halin
  /// geçmişine eklenir. [item] düzenlemenin dayandığı kopyadır; senkron bu
  /// arada başka cihazın değişikliğini yazdıysa dokunulmayan alanlar son
  /// halden korunur. Satır yoksa ya da açılamıyorsa [item] kullanılır.
  Future<LoginItem> update(LoginItem item, LoginContent edited) async {
    return await _store.transaction(() async {
      final stored = await _store.getRecord(item.id);
      final latest = switch (stored) {
        final stored? => _decrypt(_session.records, stored),
        null => null,
      };
      final base = latest ?? item;
      final content = latest == null
          ? edited
          : edited.rebase(original: item.content, latest: latest.content);
      final now = _clock();
      final updated = LoginItem(
        id: base.id,
        content: base.content.applyEdit(content, now),
        createdAt: base.createdAt,
        updatedAt: now,
      );
      await _write(updated);
      return updated;
    });
  }

  /// Geçmişe dokunmadan yalnızca düzenleme bilgisini değiştirir: favori,
  /// klasör veya çöp kutusu.
  Future<LoginItem> updateMetadata(LoginItem item, LoginContent content) async {
    final updated = LoginItem(
      id: item.id,
      content: content,
      createdAt: item.createdAt,
      updatedAt: _clock(),
    );
    await _write(updated);
    return updated;
  }

  /// [change]'i kaydın veritabanındaki en son haline uygular ve yazar
  /// (favori, klasör, çöp kutusu, passkey). [item] bellekteki kopyadır;
  /// senkron bu arada başka cihazın düzenlemesini yazdıysa değişiklik onun
  /// üstüne gelir, eski kopya yeni içeriği ezmez. Satır yoksa ya da
  /// açılamıyorsa [item] kullanılır.
  Future<LoginItem> changeMetadata(
    LoginItem item,
    LoginContent Function(LoginContent) change,
  ) async {
    return await _store.transaction(() async {
      final stored = await _store.getRecord(item.id);
      final base = switch (stored) {
        final stored? => _decrypt(_session.records, stored) ?? item,
        null => item,
      };
      return await updateMetadata(base, change(base.content));
    });
  }

  /// Bağlı uygulamaların simgelerini ekler (bkz. [LoginContent.withAppIcons]);
  /// değişen bir şey yoksa yazmaz ve `null` döndürür.
  ///
  /// Simge yalnızca görünüş içindir ve arka planda eklenir. Zaman yalnızca
  /// 1 ms ilerler: senkronda başka cihazda sonradan yapılmış gerçek bir
  /// düzenlemeyi ezmesin, ama öteki cihazlar simgeli sürümü alsın.
  ///
  /// Arka planda çalışır: [item] okunduktan sonra satır değiştiyse (ör.
  /// senkron başka cihazın düzenlemesini yazdı, liste henüz yenilenmedi)
  /// yazmaz ve `null` döner; bellekteki eski kopya yeni içeriği ezmesin.
  Future<LoginItem?> attachAppIcons(
    LoginItem item,
    Map<String, Uint8List> icons,
  ) async {
    final content = item.content.withAppIcons(icons);
    if (content == null) return null;
    final updated = LoginItem(
      id: item.id,
      content: content,
      createdAt: item.createdAt,
      updatedAt: item.updatedAt.add(const Duration(milliseconds: 1)),
    );
    return await _store.transaction(() async {
      final stored = await _store.getRecord(item.id);
      if (stored == null ||
          !stored.updatedAt.isAtSameMomentAs(item.updatedAt)) {
        return null;
      }
      await _write(updated);
      return updated;
    });
  }

  Future<void> deletePermanently(LoginItem item) =>
      _store.deleteRecord(item.id, deletedAt: _clock());

  /// Süresi dolmuş çöp kutusu kayıtlarını siler, kalanları döndürür.
  Future<List<LoginItem>> purgeExpiredTrash(List<LoginItem> items) async {
    final now = _clock();
    final kept = <LoginItem>[];
    for (final item in items) {
      final trashedAt = item.content.trashedAt;
      if (trashedAt != null && now.difference(trashedAt) >= trashRetention) {
        // Silme kaydı çöpe atılan sürümün zamanını taşır, şimdiyi değil:
        // uzun süre eşitlenmemiş bir telefonun süresi dolan çöpü, başka
        // telefonda sonradan çöpten çıkarılan ya da değişen kaydı silmesin.
        await _store.deleteRecord(item.id, deletedAt: item.updatedAt);
      } else {
        kept.add(item);
      }
    }
    return kept;
  }

  Future<void> _write(LoginItem item) async {
    final plain = item.content.toJsonBytes();
    try {
      final blob = _session.records.encrypt(
        recordId: item.id,
        type: recordType,
        plainText: plain,
      );
      await _store.putRecord(
        StoredRecord(
          id: item.id,
          type: recordType,
          blob: blob,
          createdAt: item.createdAt,
          updatedAt: item.updatedAt,
        ),
      );
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  static LoginItem? _decrypt(RecordCipher cipher, StoredRecord record) {
    final Uint8List plain;
    try {
      plain = cipher.decrypt(
        recordId: record.id,
        type: record.type,
        blob: record.blob,
      );
    } on CorruptedDataException {
      return null;
    }
    try {
      return LoginItem(
        id: record.id,
        content: LoginContent.fromJsonBytes(plain),
        createdAt: record.createdAt,
        updatedAt: record.updatedAt,
      );
    } on InvalidLoginContentException {
      return null;
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }
}

LoginContent? _parseLoginContent(int _, Uint8List plain) {
  try {
    return LoginContent.fromJsonBytes(plain);
  } on InvalidLoginContentException {
    return null;
  }
}

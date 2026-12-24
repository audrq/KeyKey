import 'dart:convert';
import 'dart:typed_data';

import 'package:keykey/features/backup/data/import/csv_reader.dart';
import 'package:keykey/features/passkey/domain/p256_key.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/card_number.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_passkey.dart';
import 'package:keykey/features/vault/data/note_content.dart';

/// Dosya tanınan bir parola dışa aktarma biçiminde değil.
final class UnknownLoginExportException implements Exception {
  const new();
}

/// Bitwarden'ın parola korumalı veya hesaba bağlı şifreli dışa aktarması.
final class EncryptedBitwardenExportException implements Exception {
  const new();
}

/// Desteklenen kaynaklar.
enum LoginExportSource {
  bitwardenJson,
  bitwardenCsv,
  chromeCsv,
  firefoxCsv,
  keepassxcCsv,
  keepassKdbx,
}

/// Başka bir uygulamadan okunan bir giriş kaydı.
final class ImportedLogin {
  const new({
    required this.name,
    this.username = '',
    this.password = '',
    this.urls = const [],
    this.notes = '',
    this.folder,
    this.favorite = false,
    this.fields = const [],
    this.totp,
    this.passkeys = const [],
  });

  final String name;
  final String username;
  final String password;
  final List<String> urls;
  final String notes;
  final String? folder;
  final bool favorite;
  final List<({String name, String value, bool hidden})> fields;

  /// `otpauth://` bağlantısı veya çıplak Base32 anahtar; yoksa `null`.
  final String? totp;

  /// Kayda bağlı P-256 passkey'ler; en çok [LoginContent.maxPasskeys].
  final List<LoginPasskey> passkeys;
}

/// Başka bir uygulamadan okunan kart.
final class ImportedCard {
  const new({required this.content, required this.adjusted});

  final CardContent content;

  /// Biçime uymayan bir değer alanından çıkarılıp kartın notuna yazıldı.
  final bool adjusted;
}

/// Biçime uymayan kart değerleri nota yazılırken başlarına konan etiketler.
/// Veri katmanı dil bilmez; ekran arayüz dilindekileri verir.
final class ImportLabels {
  const new({
    required this.cardNumber,
    required this.expiry,
    required this.securityCode,
  });

  static const english = ImportLabels(
    cardNumber: 'Card number',
    expiry: 'Expiry',
    securityCode: 'Security code',
  );

  final String cardNumber;
  final String expiry;
  final String securityCode;
}

/// Okunan dosyanın sonucu.
final class LoginExport {
  const new({
    required this.source,
    required this.logins,
    required this.skipped,
    this.cards = const [],
    this.notes = const [],
    this.withAttachments = 0,
    this.inRecycleBin = 0,
    this.skippedPasskeys = 0,
    this.withPasswordHistory = 0,
    this.withLinkedFields = 0,
  });

  final LoginExportSource source;
  final List<ImportedLogin> logins;
  final List<ImportedCard> cards;
  final List<NoteContent> notes;

  /// Desteklenmeyen (kimlik, SSH anahtarı) veya bozuk satırların sayısı.
  final int skipped;

  /// Eki olan ve ekleri alınmayan kayıtların sayısı (KeePass).
  final int withAttachments;

  /// Çöp kutusunda olduğu için alınmayan kayıtların sayısı (KeePass).
  final int inRecycleBin;

  /// P-256 olmadığı, bozuk olduğu ya da kayıt başına sınırı aştığı için
  /// alınmayan passkey'ler. Kaydın kendisi yine alınır.
  final int skippedPasskeys;

  /// Parola geçmişi olup geçmişi alınmayan kayıtların sayısı (Bitwarden).
  final int withPasswordHistory;

  /// Bağlı özel alanı olup alanları alınmayan kayıtların sayısı (Bitwarden).
  final int withLinkedFields;
}

/// Bitwarden (JSON, CSV), Chrome (CSV), Firefox (CSV) ve KeePassXC (CSV) dışa
/// aktarmalarını okur.
///
/// Dosyalar güvenilmeyen veri sayılır: bilinmeyen alanlar yok sayılır,
/// bozuk satır atlanır, yalnızca bu dosyadaki hata türleri fırlatılır.
/// Kurallar güvenlik tasarımı belgesinin "Parola içe aktarma" bölümünde.
abstract final class LoginExportReader {
  static const int maxBytes = 10 * 1024 * 1024;

  static LoginExport read(
    Uint8List bytes, {
    ImportLabels labels = ImportLabels.english,
  }) {
    if (bytes.length > maxBytes) throw const UnknownLoginExportException();
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw const UnknownLoginExportException();
    }
    final trimmed = text.replaceFirst('﻿', '').trimLeft();
    if (trimmed.startsWith('{')) return _bitwardenJson(trimmed, labels);
    final List<List<String>> rows;
    try {
      rows = CsvReader.read(text);
    } on CsvFormatException {
      throw const UnknownLoginExportException();
    }
    if (rows.isEmpty) throw const UnknownLoginExportException();
    final header = [for (final cell in rows.first) cell.trim().toLowerCase()];
    final columns = {for (final (i, name) in header.indexed) name: i};
    final body = rows.skip(1);
    if (columns.keys.toSet().containsAll(_bitwardenColumns)) {
      return _bitwardenCsv(body, header);
    }
    if (columns.keys.toSet().containsAll(_keepassColumns)) {
      return _rows(LoginExportSource.keepassxcCsv, body, header, _keepassRow);
    }
    if (columns.keys.toSet().containsAll(_firefoxColumns)) {
      return _rows(LoginExportSource.firefoxCsv, body, header, _firefoxRow);
    }
    if (columns.keys.toSet().containsAll(_chromeColumns)) {
      return _rows(LoginExportSource.chromeCsv, body, header, _chromeRow);
    }
    throw const UnknownLoginExportException();
  }

  static const _bitwardenColumns = {
    'type',
    'name',
    'login_uri',
    'login_username',
    'login_password',
  };
  // KeePassXC'in kendi dışa aktarması Group sütununu da yazar; eski
  // KeePassX dosyalarında olmayabilir.
  static const _keepassColumns = {'title', 'username', 'password', 'url'};
  static const _chromeColumns = {'name', 'url', 'username', 'password'};
  // Firefox kayıt adı yazmaz; ad adresten gelir. Başlıklar küçük harfe
  // çevrilmiş olarak karşılaştırılır.
  static const _firefoxColumns = {
    'url',
    'username',
    'password',
    'httprealm',
    'formactionorigin',
  };

  /// Satır işleyici: kayıt, atlanacaksa `null`.
  static LoginExport _rows(
    LoginExportSource source,
    Iterable<List<String>> rows,
    List<String> header,
    ImportedLogin? Function(Map<String, String> row) convert,
  ) {
    final logins = <ImportedLogin>[];
    var skipped = 0;
    for (final row in rows) {
      if (row.length != header.length) {
        skipped++;
        continue;
      }
      final login = convert({
        for (final (i, name) in header.indexed) name: row[i],
      });
      if (login == null) {
        skipped++;
      } else {
        logins.add(login);
      }
    }
    return LoginExport(source: source, logins: logins, skipped: skipped);
  }

  /// Bitwarden CSV'si yalnızca giriş ve not taşır; kart yazmaz.
  static LoginExport _bitwardenCsv(
    Iterable<List<String>> rows,
    List<String> header,
  ) {
    final logins = <ImportedLogin>[];
    final notes = <NoteContent>[];
    var skipped = 0;
    for (final row in rows) {
      if (row.length != header.length) {
        skipped++;
        continue;
      }
      final cells = {for (final (i, name) in header.indexed) name: row[i]};
      if (cells['type']!.trim().toLowerCase() == 'note') {
        final content = cleanNote(
          name: cells['name']!,
          text: cells['notes'] ?? '',
          fields: _bitwardenCsvFields(cells['fields'] ?? ''),
          folder: cells['folder'],
          favorite: (cells['favorite'] ?? '').trim() == '1',
        );
        if (content == null) {
          skipped++;
        } else {
          notes.add(content);
        }
        continue;
      }
      final login = _bitwardenRow(cells);
      if (login == null) {
        skipped++;
      } else {
        logins.add(login);
      }
    }
    return LoginExport(
      source: LoginExportSource.bitwardenCsv,
      logins: logins,
      notes: notes,
      skipped: skipped,
    );
  }

  static ImportedLogin? _bitwardenRow(Map<String, String> row) {
    return cleanLogin(
      name: row['name']!,
      username: row['login_username']!,
      password: row['login_password']!,
      urls: _splitUris(row['login_uri']!),
      notes: row['notes'] ?? '',
      folder: row['folder'],
      favorite: (row['favorite'] ?? '').trim() == '1',
      fields: _bitwardenCsvFields(row['fields'] ?? ''),
      totp: row['login_totp'],
    );
  }

  static ImportedLogin? _keepassRow(Map<String, String> row) => cleanLogin(
    name: row['title']!,
    username: row['username']!,
    password: row['password']!,
    urls: [row['url']!],
    notes: row['notes'] ?? '',
    folder: _keepassFolder(row['group'] ?? ''),
    totp: row['totp'],
  );

  static ImportedLogin? _chromeRow(Map<String, String> row) => cleanLogin(
    name: row['name']!,
    username: row['username']!,
    password: row['password']!,
    urls: [row['url']!],
    notes: row['note'] ?? '',
  );

  static ImportedLogin? _firefoxRow(Map<String, String> row) => cleanLogin(
    name: '',
    username: row['username']!,
    password: row['password']!,
    urls: [row['url']!],
  );

  static LoginExport _bitwardenJson(String text, ImportLabels labels) {
    final Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException {
      throw const UnknownLoginExportException();
    }
    if (root is! Map<String, Object?>) {
      throw const UnknownLoginExportException();
    }
    if (root['encrypted'] == true) {
      throw const EncryptedBitwardenExportException();
    }
    final items = root['items'];
    if (items is! List<Object?>) throw const UnknownLoginExportException();
    final folders = <String, String>{
      if (root['folders'] case final List<Object?> list)
        for (final folder in list)
          if (folder case {'id': final String id, 'name': final String name})
            id: name,
    };
    final logins = <ImportedLogin>[];
    final cards = <ImportedCard>[];
    final notes = <NoteContent>[];
    var skipped = 0;
    var skippedPasskeys = 0;
    var withPasswordHistory = 0;
    var withLinkedFields = 0;
    for (final item in items) {
      // Tür 1 giriş, 2 güvenli not, 3 kart; 4 kimlik ve 5 SSH anahtarı
      // desteklenmiyor.
      final record = switch (item) {
        {'type': 1} => _bitwardenItem(
          item,
          folders,
          onSkippedPasskeys: (count) => skippedPasskeys += count,
        ),
        final Map<String, Object?> map when map['type'] == 2 => _bitwardenNote(
          map,
          folders,
        ),
        final Map<String, Object?> map when map['type'] == 3 => _bitwardenCard(
          map,
          folders,
          labels,
        ),
        _ => null,
      };
      switch (record) {
        case final ImportedLogin login:
          logins.add(login);
        case final ImportedCard card:
          cards.add(card);
        case final NoteContent note:
          notes.add(note);
        default:
          skipped++;
      }
      if (record != null && item is Map<String, Object?>) {
        if (_hasPasswordHistory(item)) withPasswordHistory++;
        if (_hasLinkedFields(item)) withLinkedFields++;
      }
    }
    return LoginExport(
      source: LoginExportSource.bitwardenJson,
      logins: logins,
      cards: cards,
      notes: notes,
      skipped: skipped,
      skippedPasskeys: skippedPasskeys,
      withPasswordHistory: withPasswordHistory,
      withLinkedFields: withLinkedFields,
    );
  }

  static bool _hasPasswordHistory(Map<String, Object?> item) =>
      switch (item['passwordHistory']) {
        final List<Object?> history => history.isNotEmpty,
        _ => false,
      };

  /// Tür 3 bağlı özel alandır (standart bir alana bağlı); alınmaz.
  static bool _hasLinkedFields(Map<String, Object?> item) =>
      switch (item['fields']) {
        final List<Object?> fields => fields.any(
          (field) => field is Map<String, Object?> && field['type'] == 3,
        ),
        _ => false,
      };

  /// Özel alanlar: tür 0 metin, 1 gizli, 2 onay kutusu. Tür 3 bağlı alan
  /// değer taşımaz.
  static List<({String name, String value, bool hidden})> _bitwardenFields(
    Map<String, Object?> item,
  ) => [
    if (item['fields'] case final List<Object?> list)
      for (final field in list)
        if (field
            case {
              'name': final String? name,
              'value': final String? value,
              'type': final int type,
            }
            when type >= 0 && type <= 2)
          (name: name ?? '', value: value ?? '', hidden: type == 1),
  ];

  static String? _folderOf(Map<String, Object?> item, Map<String, String> ids) {
    final folderId = item['folderId'];
    return folderId is String ? ids[folderId] : null;
  }

  static NoteContent? _bitwardenNote(
    Map<String, Object?> item,
    Map<String, String> folders,
  ) => cleanNote(
    name: _text(item['name']),
    text: _text(item['notes']),
    fields: _bitwardenFields(item),
    folder: _folderOf(item, folders),
    favorite: item['favorite'] == true,
  );

  /// Biçime uyan değerler alanlarına girer; uymayanlar etiketiyle kartın
  /// notuna yazılır, hiçbiri atılmaz.
  static ImportedCard? _bitwardenCard(
    Map<String, Object?> item,
    Map<String, String> folders,
    ImportLabels labels,
  ) {
    final card = item['card'];
    if (card is! Map<String, Object?>) return null;
    final moved = <String>[];

    final rawNumber = _scalar(card['number']);
    final number = normalizeCardNumber(rawNumber) ?? '';
    if (number.isEmpty && rawNumber.isNotEmpty) {
      moved.add('${labels.cardNumber}: $rawNumber');
    }

    final month = _scalar(card['expMonth']);
    final year = _scalar(card['expYear']);
    CardExpiry? expiry;
    if (month.isNotEmpty || year.isNotEmpty) {
      expiry = _expiry(month, year);
      if (expiry == null) moved.add('${labels.expiry}: $month/$year');
    }

    var code = _scalar(card['code']);
    if (!CardContent.isValidSecurityCode(code)) {
      moved.add('${labels.securityCode}: $code');
      code = '';
    }

    var pin = '';
    final extra = <String>[];
    for (final field in _bitwardenFields(item)) {
      final value = field.value.trim();
      if (pin.isEmpty &&
          field.name.trim().toLowerCase() == 'pin' &&
          value.isNotEmpty &&
          CardContent.isValidPin(value)) {
        pin = value;
      } else {
        extra.add('${field.name}: ${field.value}');
      }
    }

    final name = _text(item['name']).trim();
    final cardholder = _scalar(card['cardholderName']);
    final notes = [
      _lines(_text(item['notes'])),
      ...extra,
      ...moved,
    ].where((line) => line.isNotEmpty).join('\n');
    if (name.isEmpty &&
        cardholder.isEmpty &&
        number.isEmpty &&
        expiry == null &&
        code.isEmpty &&
        pin.isEmpty &&
        notes.isEmpty) {
      return null;
    }
    final folder = _folderOf(item, folders)?.trim();
    return ImportedCard(
      content: CardContent(
        name: name,
        cardholder: cardholder,
        number: number,
        expiry: expiry,
        securityCode: code,
        pin: pin,
        notes: notes,
        favorite: item['favorite'] == true,
        folder: folder == null || folder.isEmpty ? null : folder,
      ),
      adjusted: moved.isNotEmpty,
    );
  }

  /// Kart değerleri metin ya da sayı olabiliyor (Bitwarden ay ve yılı sayı
  /// yazabiliyor, başka araçlar numarayı da). Hiçbir değer atılmaz: metne
  /// çevrilir. Numara, güvenlik kodu ya da tarih alanına uymazsa çağıran onu
  /// nota taşır; kart sahibinin biçim kuralı yoktur, metin olarak kalır. Tam
  /// sayı olmayan ya da çok büyük sayılar olduğu gibi yazılır, rakamları
  /// uydurulmaz.
  static String _scalar(Object? value) => switch (value) {
    null => '',
    final String text => text.trim(),
    final int number => '$number',
    final double number
        when number.isFinite &&
            number == number.truncateToDouble() &&
            number.abs() <= _maxExactDouble =>
      '${number.toInt()}',
    _ => jsonEncode(value),
  };

  /// 2^53: bundan büyük double tam sayıları kesin tutamaz.
  static const _maxExactDouble = 9007199254740992.0;

  static final _expiryPart = RegExp(r'^[0-9]{1,4}$');

  static CardExpiry? _expiry(String month, String year) {
    if (!_expiryPart.hasMatch(month) || !_expiryPart.hasMatch(year)) {
      return null;
    }
    final m = int.parse(month);
    var y = int.parse(year);
    if (year.length <= 2) y += 2000;
    if (m < 1 || m > 12 || y < CardExpiry.minYear || y > CardExpiry.maxYear) {
      return null;
    }
    return CardExpiry(month: m, year: y);
  }

  /// Windows'ta alınan dışa aktarmalarda satır sonları CRLF gelir.
  static String _lines(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  /// Notun metni ve sonuna eklenen özel alanları. Hiçbir şey yoksa ya da
  /// metin sınırı aşıyorsa `null`.
  static NoteContent? cleanNote({
    required String name,
    required String text,
    required List<({String name, String value, bool hidden})> fields,
    String? folder,
    bool favorite = false,
  }) {
    final body = [
      _lines(text),
      for (final field in fields) '${field.name}: ${field.value}',
    ].where((line) => line.isNotEmpty).join('\n');
    final cleanName = name.trim();
    if (cleanName.isEmpty && body.trim().isEmpty) return null;
    if (!NoteContent.fitsTextLimit(body)) return null;
    final cleanFolder = folder?.trim();
    return NoteContent(
      name: cleanName,
      text: body,
      folder: cleanFolder == null || cleanFolder.isEmpty ? null : cleanFolder,
      favorite: favorite,
    );
  }

  static ImportedLogin? _bitwardenItem(
    Object? item,
    Map<String, String> folders, {
    required void Function(int count) onSkippedPasskeys,
  }) {
    if (item is! Map<String, Object?> || item['type'] != 1) return null;
    final login = item['login'];
    if (login is! Map<String, Object?>) return null;
    final uris = <String>[
      if (login['uris'] case final List<Object?> list)
        for (final uri in list)
          if (uri case {'uri': final String value}) value,
    ];
    final fields = _bitwardenFields(item);
    final folderId = item['folderId'];
    final passkeys = <LoginPasskey>[];
    var skippedPasskeys = 0;
    if (login['fido2Credentials'] case final List<Object?> list) {
      for (final credential in list) {
        final passkey = _bitwardenPasskey(credential);
        if (passkey == null || passkeys.length >= LoginContent.maxPasskeys) {
          skippedPasskeys++;
        } else {
          passkeys.add(passkey);
        }
      }
    }
    if (skippedPasskeys > 0) onSkippedPasskeys(skippedPasskeys);
    return cleanLogin(
      name: _text(item['name']),
      username: _text(login['username']),
      password: _text(login['password']),
      urls: uris,
      notes: _text(item['notes']),
      folder: folderId is String ? folders[folderId] : null,
      favorite: item['favorite'] == true,
      fields: fields,
      totp: login['totp'] is String ? login['totp']! as String : null,
      passkeys: passkeys,
    );
  }

  /// Bitwarden'ın `fido2Credentials` öğesi. Kimlik GUID (Bitwarden'ın
  /// oluşturduğu) ya da `b64.` önekli base64url (içe aktarılmış) olur;
  /// anahtar base64url PKCS#8. Yalnızca ECDSA P-256 alınır; uymayan ya da
  /// bozuk öğe `null`.
  static LoginPasskey? _bitwardenPasskey(Object? credential) {
    if (credential is! Map<String, Object?>) return null;
    if (credential['keyType'] != 'public-key' ||
        credential['keyAlgorithm'] != 'ECDSA' ||
        credential['keyCurve'] != 'P-256') {
      return null;
    }
    try {
      final id = _bitwardenCredentialId(_text(credential['credentialId']));
      final key = _base64Any(_text(credential['keyValue']));
      if (id == null || key == null || !isP256Pkcs8(key)) return null;
      final handle = _text(credential['userHandle']);
      return LoginPasskey.tryNew(
        credentialId: id,
        rpId: _text(credential['rpId']),
        userHandle: handle.isEmpty
            ? Uint8List(0)
            : base64UrlDecodeNoPad(handle),
        userName: _text(credential['userName']),
        userDisplayName: _text(credential['userDisplayName']),
        privateKey: key,
        createdAt:
            DateTime.tryParse(_text(credential['creationDate']))?.toUtc() ??
            DateTime.now().toUtc(),
      );
    } on FormatException {
      return null;
    }
  }

  static final _guid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static Uint8List? _bitwardenCredentialId(String value) {
    if (value.startsWith('b64.')) {
      return base64UrlDecodeNoPad(value.substring(4));
    }
    if (!_guid.hasMatch(value)) return null;
    final hex = value.replaceAll('-', '');
    return Uint8List.fromList([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
  }

  /// Base64url ya da standart base64, dolgulu ya da dolgusuz.
  static Uint8List? _base64Any(String value) {
    final text = value.trim().replaceAll('-', '+').replaceAll('_', '/');
    if (text.isEmpty) return null;
    try {
      return base64.decode(base64.normalize(text.replaceAll('=', '')));
    } on FormatException {
      return null;
    }
  }

  /// Bitwarden `androidapp://`, Chrome `android://` yazıyor.
  static bool _isAppUri(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('androidapp://') || lower.startsWith('android://');
  }

  static String _text(Object? value) => value is String ? value : '';

  /// Ortak temizlik; KeePass okuyucusu da kullanır. Hiçbir bilgi yoksa satır
  /// atlanır.
  static ImportedLogin? cleanLogin({
    required String name,
    required String username,
    required String password,
    required List<String> urls,
    String notes = '',
    String? folder,
    bool favorite = false,
    List<({String name, String value, bool hidden})> fields = const [],
    String? totp,
    List<LoginPasskey> passkeys = const [],
  }) {
    // Uygulama adresleri alınmaz: KeyKey uygulamayı imzasıyla birlikte bağlar.
    final cleanUrls = [
      for (final url in urls)
        if (url.trim().isNotEmpty && !_isAppUri(url.trim())) url.trim(),
    ];
    final cleanTotp = totp?.trim();
    var cleanName = name.trim();
    if (cleanName.isEmpty) {
      cleanName = cleanUrls.isNotEmpty
          ? (Uri.tryParse(cleanUrls.first)?.host ?? '')
          : '';
    }
    if (cleanName.isEmpty) cleanName = username.trim();
    if (cleanName.isEmpty && passkeys.isNotEmpty) {
      cleanName = passkeys.first.rpId;
    }
    if (cleanName.isEmpty &&
        password.isEmpty &&
        cleanUrls.isEmpty &&
        (cleanTotp == null || cleanTotp.isEmpty) &&
        passkeys.isEmpty) {
      return null;
    }
    final cleanFolder = folder?.trim();
    return ImportedLogin(
      name: cleanName,
      username: username.trim(),
      password: password,
      urls: cleanUrls,
      // Windows'ta alınan dışa aktarmalarda notlar CRLF ile gelir.
      notes: notes.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
      folder: cleanFolder == null || cleanFolder.isEmpty ? null : cleanFolder,
      favorite: favorite,
      fields: fields,
      totp: cleanTotp == null || cleanTotp.isEmpty ? null : cleanTotp,
      passkeys: passkeys,
    );
  }

  /// Bitwarden CSV'de birden çok adres, alanın içinde ayrı bir CSV satırı
  /// olarak yazılır (Bitwarden'ın okuyucusu da böyle ayrıştırıyor).
  static List<String> _splitUris(String value) {
    try {
      final rows = CsvReader.read(value);
      return rows.isEmpty ? const [] : rows.first;
    } on CsvFormatException {
      return [value];
    }
  }

  /// Bitwarden CSV'deki özel alanlar: her satırda `ad: değer`, ayraç son
  /// `: `. Ayraçsız satır çok satırlı bir değerin devamıdır. KeyKey'in kendi
  /// CSV'si Bitwarden'ınkiyle aynı olduğu için ayrı okunamaz.
  static List<({String name, String value, bool hidden})> _bitwardenCsvFields(
    String value,
  ) {
    final fields = <({String name, String value, bool hidden})>[];
    // Açık alanın satırları burada birikir ve alan bitince bir kez yazılır;
    // her satırda değeri yeniden birleştirmek karesel sürüyordu.
    String? name;
    final text = StringBuffer();
    void close() {
      if (name case final open?) {
        fields.add((name: open, value: text.toString(), hidden: false));
      }
      text.clear();
    }

    for (final line in const LineSplitter().convert(value)) {
      final at = line.lastIndexOf(': ');
      if (at >= 0) {
        close();
        name = line.substring(0, at);
        text.write(line.substring(at + 2));
      } else if (name != null) {
        text
          ..write('\n')
          ..write(line);
      } else if (line.isNotEmpty) {
        name = '';
        text.write(line);
      }
    }
    close();
    return fields;
  }

  /// KeePassXC grubu `Root/E-posta` biçimindedir; kök grubun adı atılır.
  static String? _keepassFolder(String group) {
    final parts = group.split('/');
    if (parts.length <= 1) return null;
    return parts.skip(1).join('/');
  }
}

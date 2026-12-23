import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

void main() {
  var nextId = 0;

  LoginItem item(
    String name, {
    String username = '',
    String password = '',
    List<String> urls = const [],
    String notes = '',
    bool favorite = false,
    String? folder,
    DateTime? trashedAt,
    DateTime? updatedAt,
  }) {
    final id = Uint8List(16)..[0] = nextId++;
    return LoginItem(
      id: id,
      content: LoginContent(
        name: name,
        username: username,
        password: password,
        urls: urls,
        notes: notes,
        favorite: favorite,
        folder: folder,
        trashedAt: trashedAt,
      ),
      createdAt: DateTime.utc(2026),
      updatedAt: updatedAt ?? DateTime.utc(2026),
    );
  }

  List<String> names(List<LoginItem> items) =>
      items.map((item) => item.content.name).toList();

  List<IndexedLogin> index(List<LoginItem> items) =>
      items.map(IndexedLogin.new).toList();

  group('Türkçe arama', () {
    test('harfler sadeleşiyor', () {
      expect(foldForSearch('İSTANBUL'), 'istanbul');
      expect(foldForSearch('ışık'), 'isik');
      expect(foldForSearch('ŞİFRE'), 'sifre');
      expect(foldForSearch('Çiğdem Öztürk'), 'cigdem ozturk');
    });

    test('her iki yazımla da bulunuyor', () {
      final logins = index([item('İş Bankası'), item('Ziraat')]);

      for (final query in ['iş', 'is', 'İŞ', 'IS', 'bankası', 'bankasi']) {
        expect(names(filterLogins(logins, LoginFilter(query: query))), [
          'İş Bankası',
        ], reason: query);
      }
    });
  });

  group('arama', () {
    final logins = index([
      item(
        'Posta',
        username: 'ali@example.com',
        password: 'gizliparola',
        urls: const ['https://mail.example.com'],
        notes: 'gizlinot',
        folder: 'Kişisel',
      ),
      item('Banka', username: 'veli'),
    ]);

    List<String> search(String query) =>
        names(filterLogins(logins, LoginFilter(query: query)));

    test('ad, kullanıcı adı, adres ve klasörde arıyor', () {
      expect(search('posta'), ['Posta']);
      expect(search('veli'), ['Banka']);
      expect(search('mail.example'), ['Posta']);
      expect(search('kişisel'), ['Posta']);
    });

    test('parolada ve notta aramıyor', () {
      expect(search('gizliparola'), isEmpty);
      expect(search('gizlinot'), isEmpty);
    });

    test('bütün sözcükler eşleşmeli', () {
      expect(search('posta ali'), ['Posta']);
      expect(search('posta veli'), isEmpty);
    });

    test('boş arama hepsini gösteriyor', () {
      expect(search(''), hasLength(2));
      expect(search('   '), hasLength(2));
    });
  });

  group('süzme', () {
    final logins = index([
      item('A', favorite: true, folder: 'İş'),
      item('B', folder: 'İş'),
      item('C', favorite: true),
      item('Silinen', trashedAt: DateTime.utc(2026), favorite: true),
    ]);

    test('çöp kutusu listede görünmüyor', () {
      expect(names(filterLogins(logins, const LoginFilter())), ['A', 'B', 'C']);
    });

    test('favoriler', () {
      expect(
        names(filterLogins(logins, const LoginFilter(favoritesOnly: true))),
        ['A', 'C'],
      );
    });

    test('klasör', () {
      expect(names(filterLogins(logins, const LoginFilter(folder: 'İş'))), [
        'A',
        'B',
      ]);
    });

    test('hepsi birlikte uygulanıyor', () {
      expect(
        names(
          filterLogins(
            logins,
            const LoginFilter(favoritesOnly: true, folder: 'İş', query: 'a'),
          ),
        ),
        ['A'],
      );
    });
  });

  group('sıralama', () {
    test('ad sıralaması Türkçe harfleri doğru yere koyuyor', () {
      final sorted = sortLogins([
        item('Zeka'),
        item('Şifre'),
        item('İş'),
        item('ana'),
        item('Çanta'),
      ], LoginSort.name);

      expect(names(sorted), ['ana', 'Çanta', 'İş', 'Şifre', 'Zeka']);
    });

    test('son güncellenen önce', () {
      final sorted = sortLogins([
        item('Eski', updatedAt: DateTime.utc(2024)),
        item('Yeni', updatedAt: DateTime.utc(2026)),
        item('Orta', updatedAt: DateTime.utc(2025)),
      ], LoginSort.recentlyUpdated);

      expect(names(sorted), ['Yeni', 'Orta', 'Eski']);
    });
  });

  group('önbellek', () {
    test('aynı kayıtta arama metni yeniden hesaplanmıyor', () {
      final first = item('İş Posta');
      final a = IndexedLogin(first);
      final b = IndexedLogin(first);
      expect(identical(a.searchText, b.searchText), isTrue);

      final changed = LoginItem(
        id: first.id,
        content: const LoginContent(name: 'Banka'),
        createdAt: first.createdAt,
        updatedAt: first.updatedAt,
      );
      final c = IndexedLogin(changed);
      expect(identical(a.searchText, c.searchText), isFalse);
      expect(c.searchText, 'banka\n');
    });

    test('LoginsLoaded.indexed değişmeyen kaydın indeksini kullanıyor', () {
      final a = item('İş Posta');
      final b = item('Banka');
      final before = LoginsLoaded(items: [a, b], unreadableCount: 0);
      final changedB = LoginItem(
        id: b.id,
        content: const LoginContent(name: 'Yeni Banka'),
        createdAt: b.createdAt,
        updatedAt: b.updatedAt,
      );
      final after = LoginsLoaded(items: [a, changedB], unreadableCount: 0);

      expect(
        identical(before.indexed[0].searchText, after.indexed[0].searchText),
        isTrue,
      );
      expect(
        identical(before.indexed[1].searchText, after.indexed[1].searchText),
        isFalse,
      );
      expect(after.indexed[1].searchText, 'yeni banka\n');
    });

    test('süzme ve sıralama sonuçları önceki hesapla aynı', () {
      final items = [
        item(
          'İş Posta',
          username: 'ali@example.com',
          urls: const ['https://mail.example.com'],
          folder: 'Kişisel',
          favorite: true,
          updatedAt: DateTime.utc(2025),
        ),
        item(
          'Banka',
          username: 'veli',
          folder: 'İş',
          updatedAt: DateTime.utc(2024),
        ),
        item('Çarşı', favorite: true, updatedAt: DateTime.utc(2026)),
        item('Eski', trashedAt: DateTime.utc(2026)),
      ];
      final logins = index(items);

      List<String> reference(LoginFilter filter) {
        final words = foldForSearch(filter.query)
            .split(RegExp(r'\s+'))
            .where((word) => word.isNotEmpty)
            .toList();
        final matches = <LoginItem>[];
        for (final item in items) {
          final content = item.content;
          if (content.isTrashed) continue;
          if (filter.favoritesOnly && !content.favorite) continue;
          if (filter.folder != null && content.folder != filter.folder) {
            continue;
          }
          final text = foldForSearch(
            [
              content.name,
              content.username,
              ...content.urls,
              if (content.folder != null) content.folder!,
            ].join('\n'),
          );
          if (words.every(text.contains)) matches.add(item);
        }
        if (filter.sort == LoginSort.name) {
          matches.sort(
            (a, b) =>
                foldForSearch(a.content.name)
                    .compareTo(foldForSearch(b.content.name)),
          );
        } else {
          matches.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        }
        return names(matches);
      }

      for (final filter in const [
        LoginFilter(),
        LoginFilter(query: 'is'),
        LoginFilter(query: 'ali example'),
        LoginFilter(favoritesOnly: true),
        LoginFilter(folder: 'İş'),
        LoginFilter(query: 'i', sort: LoginSort.recentlyUpdated),
        LoginFilter(favoritesOnly: true, folder: 'Kişisel'),
      ]) {
        expect(
          names(filterLogins(logins, filter)),
          reference(filter),
          reason: '${filter.query}/${filter.sort}',
        );
      }
    });
  });

  test('1000 kayıtta arama 16 ms altında', () {
    final logins = index([
      for (var i = 0; i < 1000; i++)
        item(
          'Kayıt $i',
          username: 'kullanici$i@example.com',
          urls: ['https://site$i.example.com/giris'],
          folder: 'Klasör ${i % 10}',
        ),
    ]);

    final stopwatch = Stopwatch()..start();
    final results = filterLogins(
      logins,
      const LoginFilter(query: 'kayıt 99 example'),
    );
    stopwatch.stop();

    expect(results, isNotEmpty);
    expect(stopwatch.elapsedMilliseconds, lessThan(16));
  });
}

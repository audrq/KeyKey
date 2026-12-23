import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/vault/password_policy.dart';
import 'package:keykey/features/vault/application/password_report.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

import '../../support/fake_vault_service.dart';

class _CountingSet extends SetBase<String> {
  final _inner = <String>{};
  final queries = <String>[];

  @override
  bool add(String value) => _inner.add(value);

  @override
  bool contains(Object? element) {
    if (element is String) queries.add(element);
    return _inner.contains(element);
  }

  @override
  Iterator<String> get iterator => _inner.iterator;

  @override
  int get length => _inner.length;

  @override
  String? lookup(Object? element) => _inner.lookup(element);

  @override
  bool remove(Object? value) => _inner.remove(value);

  @override
  void clear() => _inner.clear();

  @override
  Set<String> toSet() => _inner.toSet();
}

void main() {
  var nextId = 1;
  LoginItem login(String name, String password, {bool trashed = false}) =>
      FakeLoginRepository.item(
        LoginContent(
          name: name,
          password: password,
          trashedAt: trashed ? DateTime.utc(2026, 11, 4) : null,
        ),
        id: nextId++,
      );

  List<String> names(Iterable<LoginItem> items) =>
      items.map((item) => item.content.name).toList();

  const strong = 'Vq7#kL2m!xR9pZ4wTe';
  const shared = 'Ortak-Uzun-Parola-8xQ!';

  test('kısa ve kolay tahmin edilen parolalar zayıf sayılıyor', () {
    final report = PasswordReport.fromLogins(
      [
        login('Sağlam', strong),
        login('Kısa', 'a1B2c3'),
        login('Yaygın', 'Password123!'),
        login('Futbol', 'galatasaray1905'),
      ],
      common: {'password'},
    );

    expect(names(report.weak.map((weak) => weak.item)), [
      'Futbol',
      'Kısa',
      'Yaygın',
    ]);
    expect(report.weak.map((weak) => weak.strength), [
      PasswordStrength.weak,
      PasswordStrength.tooShort,
      PasswordStrength.weak,
    ]);
    expect(report.reused, isEmpty);
  });

  test('aynı parolayı kullanan kayıtlar gruplanıyor, büyük grup önce', () {
    final report = PasswordReport.fromLogins([
      login('Posta', shared),
      login('Banka', 'Baska-Ortak-Parola-3zR'),
      login('Oyun', shared),
      login('Forum', shared),
      login('Kredi', 'Baska-Ortak-Parola-3zR'),
      login('Tek', strong),
    ]);

    expect(report.reused.map(names), [
      ['Forum', 'Oyun', 'Posta'],
      ['Banka', 'Kredi'],
    ]);
    expect(report.weak, isEmpty);
  });

  test('çöp kutusundakiler ve boş parolalar sayılmıyor', () {
    final report = PasswordReport.fromLogins([
      login('Posta', shared),
      login('Eski Posta', shared, trashed: true),
      login('Çöpte Zayıf', '123', trashed: true),
      login('Parolasız', ''),
      login('Parolasız 2', ''),
    ]);

    expect(report.isClean, isTrue);
  });

  test('Türkçe harfler ada göre doğru sıralanıyor', () {
    final report = PasswordReport.fromLogins([
      login('Zeka', 'kisa'),
      login('İş', 'kisa2'),
      login('Çarşı', 'kisa3'),
    ]);

    expect(names(report.weak.map((weak) => weak.item)), [
      'Çarşı',
      'İş',
      'Zeka',
    ]);
  });

  test('aynı common kümesiyle yalnızca değişen kayıt yeniden ölçülüyor', () {
    final first = login('Bir', 'vq7#kl2m!xr9pz4wte');
    final second = login('İki', 'wq8#kl3m!yr0pz5wuf');
    final common = _CountingSet();

    PasswordReport.fromLogins([first, second], common: common);
    expect(common.queries, isNotEmpty);
    common.queries.clear();

    PasswordReport.fromLogins([first, second], common: common);
    expect(common.queries, isEmpty);

    final changed = LoginItem(
      id: first.id,
      content: const LoginContent(name: 'Bir', password: 'zq9#kl4m!zs1pz6wvg'),
      createdAt: first.createdAt,
      updatedAt: first.updatedAt,
    );
    PasswordReport.fromLogins([changed, second], common: common);
    expect(common.queries.toSet(), contains('zq9#kl4m!zs1pz6wvg'));
    expect(common.queries, isNot(contains('vq7#kl2m!xr9pz4wte')));
    expect(common.queries, isNot(contains('wq8#kl3m!yr0pz5wuf')));

    final otherCommon = _CountingSet();
    PasswordReport.fromLogins([changed, second], common: otherCommon);
    expect(otherCommon.queries, isNotEmpty);
  });
}

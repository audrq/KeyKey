import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/autofill/data/quick_fill_choices.dart';
import 'package:keykey/features/autofill/domain/browser_frame.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../../support/fake_desktop_api.dart';
import '../../../support/fake_vault_service.dart';

LoginItem item(
  String name, {
  String username = 'furkan',
  String password = 'p',
}) => LoginItem(
  id: Uint8List.fromList(name.codeUnits),
  content: LoginContent(name: name, username: username, password: password),
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  group('stepsFor', () {
    test('iki alan dolu', () {
      expect(stepsFor(item('a').content, QuickFillAction.both), [
        QuickFillStep.username,
        QuickFillStep.tab,
        QuickFillStep.password,
      ]);
    });
    test('kullanıcı adı boş: yalnızca parola, Tab yok', () {
      expect(stepsFor(item('a', username: '').content, QuickFillAction.both), [
        QuickFillStep.password,
      ]);
    });
    test('ikisi boş: hiçbir şey', () {
      expect(
        stepsFor(
          item('a', username: '', password: '').content,
          QuickFillAction.both,
        ),
        isEmpty,
      );
    });
    test('Enter odaklı kutuya göre: parola kutusunda yalnızca parola', () {
      expect(
        stepsFor(
          item('a').content,
          QuickFillAction.both,
          field: QuickFillField.password,
        ),
        [QuickFillStep.password],
      );
    });
    test('Enter: yakında parola kutusu yoksa yalnızca kullanıcı adı', () {
      expect(
        stepsFor(
          item('a').content,
          QuickFillAction.both,
          field: QuickFillField.usernameOnly,
        ),
        [QuickFillStep.username],
      );
    });
    test('Enter: düz kutu ve parola kutusu birlikteyse ikisi', () {
      expect(
        stepsFor(
          item('a').content,
          QuickFillAction.both,
          field: QuickFillField.usernameAndPassword,
        ),
        [QuickFillStep.username, QuickFillStep.tab, QuickFillStep.password],
      );
    });
    test('Alt+U ve Alt+P kutu türünden etkilenmez', () {
      expect(
        stepsFor(
          item('a').content,
          QuickFillAction.username,
          field: QuickFillField.password,
        ),
        [QuickFillStep.username],
      );
      expect(
        stepsFor(
          item('a').content,
          QuickFillAction.password,
          field: QuickFillField.usernameOnly,
        ),
        [QuickFillStep.password],
      );
    });
    test('tek alan eylemleri', () {
      expect(stepsFor(item('a').content, QuickFillAction.username), [
        QuickFillStep.username,
      ]);
      expect(stepsFor(item('a').content, QuickFillAction.password), [
        QuickFillStep.password,
      ]);
      expect(
        stepsFor(item('a', password: '').content, QuickFillAction.password),
        isEmpty,
      );
    });
  });

  group('QuickFillController', () {
    late SodiumSumo sodium;
    late FakeVaultService service;
    late FakeDesktopApi api;
    late DesktopBridge bridge;
    late ProviderContainer container;
    late QuickFillChoices choices;

    setUpAll(() async {
      sodium = await SodiumSumoInit.init();
    });

    setUp(() {
      service = FakeVaultService(sodium);
      api = FakeDesktopApi();
      bridge = DesktopBridge(api, listen: false);
      final database = VaultDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      choices = QuickFillChoices(VaultStore(database), sodium);
      container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(
            VaultOpen(service.newSession()),
          ),
          loginRepositoryFactoryProvider.overrideWithValue(
            (_) => FakeLoginRepository(items: [item('Steam')]),
          ),
          desktopBridgeProvider.overrideWithValue(bridge),
          quickFillChoicesProvider.overrideWithValue(choices),
        ],
      );
      addTearDown(container.dispose);
      container.listen(quickFillControllerProvider, (_, _) {});
    });

    Future<void> hotkey([String exe = 'steam.exe']) async {
      bridge.onHotkey(
        QuickFillTargetInfo(
          exeName: exe,
          title: 'Steam',
          focusKnown: true,
          field: QuickFillField.unknown,
        ),
      );
      await pumpEventQueue();
    }

    /// Odaklı kutunun görünmediği bir hedefte kısayol.
    Future<void> blindHotkey(String exe) async {
      bridge.onHotkey(
        QuickFillTargetInfo(
          exeName: exe,
          title: 'Java',
          focusKnown: false,
          field: QuickFillField.unknown,
        ),
      );
      await pumpEventQueue();
    }

    QuickFillController controller() =>
        container.read(quickFillControllerProvider.notifier);
    QuickFillState state() => container.read(quickFillControllerProvider);

    test('kısayol kipi açar, Esc kapatır', () async {
      await hotkey();
      expect(
        container.read(quickFillControllerProvider),
        isA<QuickFillActive>(),
      );
      expect(api.calls, contains('enterQuickFill'));
      await container.read(quickFillControllerProvider.notifier).cancel();
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
      expect(api.calls.last, 'exitQuickFill');
    });

    test('"Hello az önce soruldu" seçim penceresiyle biter', () async {
      void open() => controller().openForFrame(
        BrowserFrame(
          connection: 1,
          tabId: 3,
          frameId: 0,
          origin: WebOrigin.parse('https://github.com')!,
        ),
        QuickFillField.password,
        biometricTried: true,
      );

      open();
      expect(controller().biometricJustTried, isTrue);
      await controller().cancel();
      expect(controller().biometricJustTried, isFalse);

      open();
      bridge.onQuickFillFocusLost();
      await pumpEventQueue();
      expect(controller().biometricJustTried, isFalse);
    });

    test('kip açıkken ikinci kısayol hedefi değiştirmez', () async {
      await hotkey();
      await hotkey('discord.exe');
      final state =
          container.read(quickFillControllerProvider) as QuickFillActive;
      expect(state.target.exeName, 'steam.exe');
      expect(api.calls.where((c) => c == 'enterQuickFill'), hasLength(1));
    });

    test('kip açıkken kasa kilitlenince kip kapanır', () async {
      await hotkey();
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
      expect(api.calls.last, 'exitQuickFill');
    });

    test('odak başka programa geçince kip kapanır', () async {
      await hotkey();
      bridge.onQuickFillFocusLost();
      await pumpEventQueue();
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
    });

    test('doldurma önce seçimi hatırlar, sonra yazar', () async {
      await hotkey();
      final steam = item('Steam');
      await container
          .read(quickFillControllerProvider.notifier)
          .fill(steam, QuickFillAction.both);
      final session =
          (container.read(vaultControllerProvider) as VaultOpen).session;
      expect(await choices.lastFor(session, 'steam.exe'), steam.id);
      expect(api.typed.single.username, 'furkan');
      expect(api.typed.single.steps, [
        QuickFillStep.username,
        QuickFillStep.tab,
        QuickFillStep.password,
      ]);
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
    });

    test('doldurma 2 dakikalık süreyi başlatır', () async {
      await hotkey();
      expect(container.read(quickFillGraceProvider.notifier).active, isFalse);
      await container
          .read(quickFillControllerProvider.notifier)
          .fill(item('Steam'), QuickFillAction.both);
      expect(container.read(quickFillGraceProvider.notifier).active, isTrue);
    });

    test('kilitliyken kısayol: kilit açılınca süre başlar', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await hotkey();
      expect(
        container.read(quickFillControllerProvider),
        isA<QuickFillActive>(),
      );
      expect(container.read(quickFillGraceProvider.notifier).active, isFalse);
      await container
          .read(vaultControllerProvider.notifier)
          .unlockWithPassword(FakeVaultService.correctPassword);
      await pumpEventQueue();
      expect(container.read(quickFillGraceProvider.notifier).active, isTrue);
    });

    test('kısayolsuz kilit açma süreyi başlatmaz', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await container
          .read(vaultControllerProvider.notifier)
          .unlockWithPassword(FakeVaultService.correctPassword);
      await pumpEventQueue();
      expect(container.read(quickFillGraceProvider.notifier).active, isFalse);
    });

    // Son inceleme (2026-12-07): Esc, kilit ve çift doldurma başlamış bir
    // doldurmayı geçersiz kılar.
    test('seçim hatırlanırken Esc: hiçbir şey yazılmaz', () async {
      await hotkey();
      final controller = container.read(quickFillControllerProvider.notifier);
      final fill = controller.fill(item('Steam'), QuickFillAction.both);
      await controller.cancel();
      await fill;
      expect(api.typed, isEmpty);
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
    });

    test('yazarken kilit: geç gelen hata pencereyi yeniden açmaz', () async {
      api.typeGate = Completer();
      await hotkey();
      final fill = container
          .read(quickFillControllerProvider.notifier)
          .fill(item('Steam'), QuickFillAction.both);
      await pumpEventQueue();
      expect(api.typed, hasLength(1));
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      expect(api.calls.last, 'exitQuickFill');
      api.typeGate!.complete(TypeResult.windowChanged);
      await fill;
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
      expect(api.calls.last, 'exitQuickFill');
    });

    test('yazma sürerken ikinci doldurma yok sayılır', () async {
      api.typeGate = Completer();
      await hotkey();
      final controller = container.read(quickFillControllerProvider.notifier);
      final first = controller.fill(item('Steam'), QuickFillAction.both);
      await pumpEventQueue();
      await controller.fill(item('Steam'), QuickFillAction.password);
      expect(api.typed, hasLength(1));
      api.typeGate!.complete(TypeResult.ok);
      await first;
    });

    test(
      'kademeli girişin parola sayfasında Enter yalnızca parolayı yazar',
      () async {
        bridge.onHotkey(
          QuickFillTargetInfo(
            exeName: 'steam.exe',
            title: 'Steam',
            focusKnown: true,
            field: QuickFillField.password,
          ),
        );
        await pumpEventQueue();
        await controller().fill(item('Steam'), QuickFillAction.both);
        expect(api.typed.single.steps, [QuickFillStep.password]);
      },
    );

    test('denetim karakterleri yazılmaz (Enter, Tab)', () async {
      await hotkey();
      final odd = item('Steam', username: 'furkan\n', password: 'a\tb\r\u007f');
      await container
          .read(quickFillControllerProvider.notifier)
          .fill(odd, QuickFillAction.both);
      expect(api.typed.single.username, 'furkan');
      expect(api.typed.single.password, 'ab');
    });

    test('pencere değişirse hata gösterilir', () async {
      api.typeResult = TypeResult.windowChanged;
      await hotkey();
      await container
          .read(quickFillControllerProvider.notifier)
          .fill(item('Steam'), QuickFillAction.both);
      final state = container.read(quickFillControllerProvider);
      expect(state, isA<QuickFillFailed>());
      expect((state as QuickFillFailed).reason, TypeResult.windowChanged);
      expect(api.calls.last, 'enterQuickFill');
    });
    group('kutu görünmüyor: ikinci basış', () {
      Future<void> arm() async {
        await blindHotkey('java.exe');
        await controller().fill(item('Steam'), QuickFillAction.both);
      }

      test('doldurma yazmaz, seçimi bekletir', () async {
        await arm();
        expect(api.typed, isEmpty);
        expect(state(), isA<QuickFillArmed>());
      });

      test('kullanıcının tıklaması pencereyi kapatır, seçim bekler', () async {
        await arm();
        bridge.onQuickFillFocusLost();
        await pumpEventQueue();
        expect(state(), isA<QuickFillArmed>());
        expect(api.calls.last, 'exitQuickFill');
      });

      test('aynı programda ikinci kısayol pencere açmadan yazar', () async {
        await arm();
        bridge.onQuickFillFocusLost();
        await pumpEventQueue();
        api.calls.clear();
        await blindHotkey('java.exe');
        expect(api.calls, ['type']);
        expect(api.typed.single.username, 'furkan');
        expect(state(), isA<QuickFillIdle>());
      });

      test(
        'başka programda ikinci kısayol yazmaz, seçim penceresi açılır',
        () async {
          await arm();
          bridge.onQuickFillFocusLost();
          await pumpEventQueue();
          await hotkey('discord.exe');
          expect(api.typed, isEmpty);
          expect(state(), isA<QuickFillActive>());
          expect((state() as QuickFillActive).target.exeName, 'discord.exe');
        },
      );

      test('1 dakika sonra seçim düşer', () {
        fakeAsync((async) {
          unawaited(arm());
          async.elapse(const Duration(milliseconds: 100));
          expect(state(), isA<QuickFillArmed>());
          async
            ..elapse(const Duration(minutes: 1, seconds: 1))
            ..flushMicrotasks();
          expect(state(), isA<QuickFillIdle>());
        });
      });

      test('kilit bekleyen seçimi siler', () async {
        await arm();
        container.read(vaultControllerProvider.notifier).lock();
        await pumpEventQueue();
        expect(state(), isA<QuickFillIdle>());
        await blindHotkey('java.exe');
        expect(api.typed, isEmpty);
        expect(state(), isA<QuickFillActive>());
      });

      test('Esc bekleyen seçimi siler', () async {
        await arm();
        await controller().cancel();
        expect(state(), isA<QuickFillIdle>());
      });

      test('ikinci basışta yazılamazsa hata gösterilir', () async {
        await arm();
        bridge.onQuickFillFocusLost();
        await pumpEventQueue();
        api.typeResult = TypeResult.windowChanged;
        await blindHotkey('java.exe');
        expect(state(), isA<QuickFillFailed>());
        expect(api.calls.last, 'enterQuickFill');
      });
    });
  });
}

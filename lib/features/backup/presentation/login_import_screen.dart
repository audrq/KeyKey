import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/platform/document_files.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/backup/application/login_import_plan.dart';
import 'package:keykey/features/backup/data/import/kdbx/kdbx_header.dart';
import 'package:keykey/features/backup/data/import/kdbx/kdbx_reader.dart';
import 'package:keykey/features/backup/data/import/login_import.dart';
import 'package:keykey/features/lock/application/external_activity_gate.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/application/vault_transaction.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/presentation/vault_entry_tiles.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Belge seçiciyle bir parola dışa aktarması seçtirir, okur ve içe aktarma
/// ekranını açar. Dosyanın baytları okunduktan sonra sıfırlanır.
Future<void> pickLoginExport(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final show = kkSnackFor(context);

  final files = ref.read(documentFilesProvider);
  // KeePass dosyaları eklerle 10 MiB'ı aşabilir; CSV ve JSON için sınır
  // aşağıda ayrıca denetlenir.
  final result = await ref
      .read(externalActivityGateProvider.notifier)
      .run(
        () =>
            files.open(mimeTypes: const ['*/*'], maxBytes: KdbxReader.maxBytes),
      );
  if (!context.mounted) {
    if (result case DocumentOpened(:final bytes)) {
      bytes.fillRange(0, bytes.length, 0);
    }
    return;
  }
  switch (result) {
    case DocumentOpenCancelled():
      return;
    case DocumentTooLarge():
      show(l10n.loginImportTooLarge);
    case DocumentOpenFailed():
      show(l10n.loginImportUnknown);
    case DocumentOpened(:final bytes) when KdbxHeader.isKdb(bytes):
      bytes.fillRange(0, bytes.length, 0);
      show(l10n.keepassOld);
    case DocumentOpened(:final bytes) when KdbxHeader.isKdbx(bytes):
      // Baytlar KeePass ekranına geçer; ekran kapanınca sıfırlar. Kasa
      // seçici dönerken kilitlendiyse yönlendirme ekranı hiç kurmaz: o
      // durumda baytları burası, kilit sırasında da kilit sıfırlar.
      void wipe() => bytes.fillRange(0, bytes.length, 0);
      if (ref.read(vaultControllerProvider) is! VaultOpen) {
        wipe();
        return;
      }
      final vault = ref.read(vaultControllerProvider.notifier)
        ..addLockListener(wipe);
      try {
        await context.push(AppRoutes.keepassOpen, extra: bytes);
      } finally {
        vault.removeLockListener(wipe);
      }
    case DocumentOpened(:final bytes)
        when bytes.length > LoginExportReader.maxBytes:
      bytes.fillRange(0, bytes.length, 0);
      show(l10n.loginImportTooLarge);
    case DocumentOpened(:final bytes):
      final LoginExport export;
      try {
        export = LoginExportReader.read(
          bytes,
          labels: ImportLabels(
            cardNumber: l10n.importLabelCardNumber,
            expiry: l10n.importLabelExpiry,
            securityCode: l10n.importLabelSecurityCode,
          ),
        );
      } on EncryptedBitwardenExportException {
        show(l10n.loginImportEncrypted);
        return;
      } on UnknownLoginExportException {
        show(l10n.loginImportUnknown);
        return;
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
      await context.push(AppRoutes.loginImport, extra: export);
  }
}

/// Dosyadan okunan parola, kart ve notları gösterir; kullanıcı seçtiklerini
/// ekler. Hiçbir şey onaydan önce kaydedilmez.
///
/// Kasada zaten olan kayıtlar seçilmemiş gelir ama istenirse seçilebilir.
class LoginImportScreen extends ConsumerStatefulWidget {
  const new({required this.export, super.key});

  final LoginExport export;

  @override
  ConsumerState<LoginImportScreen> createState() => _LoginImportScreenState();
}

/// Listedeki satırın sırası: önce parolalar, sonra kartlar, sonra notlar.
/// Seçim bu sıradaki konumu tutar.
class _LoginImportScreenState extends ConsumerState<LoginImportScreen> {
  LoginImportPlan? _plan;
  Set<int> _selected = {};
  bool _saving = false;

  List<T> _chosen<T>(List<T> items, int offset) => [
    for (final (index, item) in items.indexed)
      if (_selected.contains(offset + index)) item,
  ];

  Future<void> _save(LoginImportPlan plan) async {
    if (_saving || _selected.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    // İşlem sürerken ekran kapanırsa `ref` kullanılamaz; kapsayıcı,
    // denetleyiciler ve işlem işlevi işlemden önce alınır.
    final container = ProviderScope.containerOf(context, listen: false);
    final loginsController = container.read(loginsControllerProvider.notifier);
    final otpsController = container.read(otpsControllerProvider.notifier);
    final cardsController = container.read(cardsControllerProvider.notifier);
    final notesController = container.read(notesControllerProvider.notifier);
    final transaction = container.read(vaultTransactionProvider);
    final chosen = _chosen(plan.candidates, 0);
    final cards = _chosen(plan.cards, plan.candidates.length);
    final notes = _chosen(
      plan.notes,
      plan.candidates.length + plan.cards.length,
    );
    setState(() => _saving = true);
    try {
      // Passkey'leri eklenecek kayıt; önizleme açıkken çöpe gittiyse ya da
      // silindiyse aday yeni kayıt olarak eklenir, eski kopya geri yazılmaz.
      LoginItem? targetOf(LoginImportCandidate candidate) {
        final target = candidate.addPasskeysTo;
        if (target == null) return null;
        final current = loginsController.current(target);
        return current == null || current.content.isTrashed ? null : current;
      }

      // Hepsi tek işlemde: yarıda kalırsa hiçbiri kalmaz. Yoksa yeniden
      // denemede yazılmış girişler yinelenen çıkar, 2FA'ları eklenmezdi.
      final (List<LoginItem>, int) result;
      try {
        result = await otpsController.runExclusive(
          (addOtps) => transaction(() async {
            final targets = [
              for (final candidate in chosen) targetOf(candidate),
            ];
            final added = await loginsController.addAll([
              for (final (index, candidate) in chosen.indexed)
                if (targets[index] == null) candidate.content,
            ]);
            var updated = 0;
            for (final (index, candidate) in chosen.indexed) {
              final target = targets[index];
              if (target == null) continue;
              final next = withImportedPasskeys(
                target.content,
                candidate.newPasskeys,
              );
              if (identical(next, target.content)) continue;
              await loginsController.changePasskeys(
                target,
                (content) =>
                    withImportedPasskeys(content, candidate.newPasskeys),
              );
              updated++;
            }
            // 2FA hesapları eklenen ya da passkey'i eklenen kayıtlara bağlanır.
            final addedIds = added.map((item) => item.id).iterator;
            final otps = importedOtps(chosen, [
              for (final target in targets)
                target?.id ?? (addedIds..moveNext()).current,
            ]);
            if (otps.isNotEmpty) {
              await addOtps(otps);
            }
            if (cards.isNotEmpty) {
              await cardsController.addAll([
                for (final card in cards) card.content,
              ]);
            }
            if (notes.isNotEmpty) {
              await notesController.addAll([
                for (final note in notes) note.content,
              ]);
            }
            return (added, updated);
          }),
        );
      } on VaultLockedException {
        // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
        return;
      } on Object {
        // İşlem geri alındı; ekran kapandıysa da listeler diskteki hale döner.
        container
          ..invalidate(loginsControllerProvider)
          ..invalidate(otpsControllerProvider)
          ..invalidate(cardsControllerProvider)
          ..invalidate(notesControllerProvider);
        snack(l10n.loginSaveFailed);
        return;
      }
      final (added, updated) = result;
      final count = added.length + cards.length + notes.length;
      snack(
        updated == 0
            ? l10n.loginImportDone(count)
            : l10n.loginImportDoneWithPasskeys(count, updated),
      );
      if (!mounted) return;
      // Kayıt bitti; hatırlatma açıkken düğmede ilerleme halkası dönmesin.
      setState(() => _saving = false);
      // KeePass dosyası şifreli; yalnızca düz metin dışa aktarmalar için.
      if (plan.source != LoginExportSource.keepassKdbx) {
        await _remindToDelete(l10n);
      }
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remindToDelete(AppLocalizations l10n) => showKkSheet<void>(
    context,
    builder: (context) => KkSheetContent(
      title: l10n.loginImportDeleteTitle,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.loginImportDeleteOk),
        ),
      ],
      child: Text(l10n.loginImportDeleteBody),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final logins = ref.watch(loginsControllerProvider);
    final otps = ref.watch(otpsControllerProvider);
    final cards = ref.watch(cardsControllerProvider);
    final notes = ref.watch(notesControllerProvider);
    var plan = _plan;
    if (plan == null) {
      if (logins is! LoginsLoaded ||
          otps is! OtpsLoaded ||
          cards is! RecordsLoaded<CardContent> ||
          notes is! RecordsLoaded<NoteContent>) {
        return KkScaffold(
          appBar: kkAppBar(context, title: l10n.loginImportTitle),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      // Liste bir kez hazırlanır; kaydederken kasa değişse de seçim bozulmaz.
      plan = _plan = planLoginImport(
        widget.export,
        existingLogins: logins.items,
        existingOtps: otps.items,
        existingCards: cards.items,
        existingNotes: notes.items,
      );
      // Passkey'leri kasadaki kayda eklenecek aday yinelenen olsa da seçilir.
      final duplicates = [
        for (final candidate in plan.candidates)
          candidate.duplicate && candidate.addPasskeysTo == null,
        for (final candidate in plan.cards) candidate.duplicate,
        for (final candidate in plan.notes) candidate.duplicate,
      ];
      _selected = {
        for (final (index, duplicate) in duplicates.indexed)
          if (!duplicate) index,
      };
    }
    final ready = plan;
    return PopScope(
      canPop: !_saving,
      child: KkScaffold(
        appBar: kkAppBar(context, title: l10n.loginImportTitle),
        body: _list(l10n, ready),
        bottomNavigationBar: KkBottomAction(
          label: l10n.loginImportAdd(_selected.length),
          busy: _saving,
          onPressed: _selected.isEmpty ? null : () => _save(ready),
        ),
      ),
    );
  }

  List<_Row> _rows(AppLocalizations l10n, LoginImportPlan plan) {
    final now = DateTime.now();
    String join(List<String> parts) =>
        parts.where((part) => part.isNotEmpty).join(' · ');
    return [
      for (final candidate in plan.candidates)
        _Row(
          icon: Icons.key_rounded,
          title: candidate.content.name,
          subtitle: join([
            candidate.content.username,
            if (candidate.content.urls.isNotEmpty)
              _hostOf(candidate.content.urls.first),
            if (candidate.otp != null && !candidate.otpAlreadySaved)
              l10n.loginImportWithOtp,
            if (candidate.content.passkeys.isNotEmpty)
              l10n.loginImportWithPasskey,
            if (candidate.addPasskeysTo != null)
              l10n.loginImportAddsPasskeys
            else if (candidate.duplicate)
              l10n.loginImportDuplicate,
          ]),
        ),
      for (final candidate in plan.cards)
        _Row(
          icon: Icons.credit_card_rounded,
          title: cardTitle(candidate.content),
          subtitle: join([
            cardSummary(l10n, candidate.content, now),
            if (candidate.adjusted) l10n.importCardAdjusted,
            if (candidate.duplicate) l10n.loginImportDuplicate,
          ]),
        ),
      for (final candidate in plan.notes)
        _Row(
          icon: Icons.sticky_note_2_outlined,
          title: candidate.content.name.trim().isEmpty
              ? '—'
              : candidate.content.name,
          subtitle: join([if (candidate.duplicate) l10n.loginImportDuplicate]),
        ),
    ];
  }

  Widget _list(AppLocalizations l10n, LoginImportPlan plan) {
    final rows = _rows(l10n, plan);
    final hasDuplicates =
        plan.candidates.any((c) => c.duplicate && c.addPasskeysTo == null) ||
        plan.cards.any((c) => c.duplicate) ||
        plan.notes.any((c) => c.duplicate);
    final notices = [
      _Notice(
        icon: Icons.description_outlined,
        text: l10n.loginImportRead(plan.total, _sourceName(plan.source)),
      ),
      if (widget.export.inRecycleBin > 0)
        _Notice(
          icon: Icons.delete_outline,
          text: l10n.loginImportRecycleBin(widget.export.inRecycleBin),
        ),
      if (widget.export.withAttachments > 0)
        _Notice(
          icon: Icons.attach_file_rounded,
          text: l10n.loginImportAttachments(widget.export.withAttachments),
        ),
      if (widget.export.withPasswordHistory > 0)
        _Notice(
          icon: Icons.history_rounded,
          text: l10n.loginImportPasswordHistory(
            widget.export.withPasswordHistory,
          ),
        ),
      if (widget.export.withLinkedFields > 0)
        _Notice(
          icon: Icons.link_rounded,
          text: l10n.loginImportLinkedFields(widget.export.withLinkedFields),
        ),
      if (plan.skipped > 0)
        _Notice(
          icon: Icons.info_outline,
          text: l10n.loginImportSkipped(plan.skipped),
        ),
      if (plan.skippedOtps > 0)
        _Notice(
          icon: Icons.info_outline,
          text: l10n.loginImportSkippedOtps(plan.skippedOtps),
        ),
      if (plan.passkeys > 0)
        _Notice(
          icon: Icons.key_rounded,
          text: l10n.loginImportPasskeys(plan.passkeys),
        ),
      if (plan.skippedPasskeys > 0)
        _Notice(
          icon: Icons.info_outline,
          text: l10n.loginImportSkippedPasskeys(plan.skippedPasskeys),
        ),
      if (hasDuplicates)
        _Notice(
          icon: Icons.content_copy_outlined,
          text: l10n.loginImportDuplicatesNote,
        ),
    ];
    // Bilgi kartları listeyle birlikte kayar; büyük yazıda listeye yer kalsın.
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverList.list(children: notices),
              if (rows.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text(l10n.loginImportNothing)),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  sliver: SliverList.separated(
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return GlassSurface(
                        child: CheckboxListTile(
                          value: _selected.contains(index),
                          onChanged: _saving
                              ? null
                              : (checked) => setState(() {
                                  if (checked ?? false) {
                                    _selected.add(index);
                                  } else {
                                    _selected.remove(index);
                                  }
                                }),
                          secondary: Icon(
                            row.icon,
                            color: KkGlass.of(context).accent,
                          ),
                          title: Text(row.title),
                          subtitle: row.subtitle.isEmpty
                              ? null
                              : Text(row.subtitle),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

String _hostOf(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? url : host;
}

String _sourceName(LoginExportSource source) => switch (source) {
  LoginExportSource.bitwardenJson => 'Bitwarden (JSON)',
  LoginExportSource.bitwardenCsv => 'Bitwarden (CSV)',
  LoginExportSource.chromeCsv => 'Chrome (CSV)',
  LoginExportSource.firefoxCsv => 'Firefox (CSV)',
  LoginExportSource.keepassxcCsv => 'KeePassXC (CSV)',
  LoginExportSource.keepassKdbx => 'KeePass (KDBX)',
};

/// Önizleme listesinin bir satırı.
final class _Row {
  const new({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;
}

class _Notice extends StatelessWidget {
  const new({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: GlassSurface(
        child: ListTile(
          leading: Icon(icon, color: KkGlass.of(context).accent),
          title: Text(text),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/kk_card.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/kk_metrics.dart';
import 'package:keykey/app/ui/record_avatar.dart';
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/presentation/autofill_app.dart';
import 'package:keykey/features/autofill/presentation/autofill_block_link.dart';
import 'package:keykey/features/autofill/presentation/autofill_sheet_frame.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/application/recent_records_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/application/vault_entries.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/vault_record_repository.dart';
import 'package:keykey/features/vault/presentation/vault_entry_tiles.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Ödeme formuna doldurulacak kartın seçildiği ekran.
///
/// Kart bir siteye ya da uygulamaya bağlı olmadığı için eşleştirme yok:
/// çöp kutusunda olmayan bütün kartlar listelenir ve kart her zaman
/// listeden seçilir. Başlık kartın nereye gideceğini söyler. Kurallar
/// `resources/docs/kart-doldurma.md` belgesinde.
class AutofillCardPickScreen extends ConsumerStatefulWidget {
  const new({required this.target, super.key});

  final AutofillTarget target;

  @override
  ConsumerState<AutofillCardPickScreen> createState() =>
      _AutofillCardPickScreenState();
}

class _AutofillCardPickScreenState
    extends ConsumerState<AutofillCardPickScreen> {
  final _query = TextEditingController();
  bool _busy = false;

  /// Arama kutusu odakta: pencere uzar.
  bool _searchFocused = false;

  /// Şifresiz bağlantı uyarısı gösterilen kart; varken liste yerine uyarı
  /// çizilir.
  CardItem? _confirming;

  /// Adsız kart formunda hangi kutuya dokunulduğu sorulan kart; varken liste
  /// yerine soru çizilir.
  CardItem? _askingField;

  /// Birinci sorunun yanıtı; doluyken ikinci soru (öteki değerin kutusu)
  /// gösterilir.
  CardFieldChoice? _chosenField;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Sayfa güvenilen bir tarayıcıda `http` ile açılmış.
  bool get _insecure =>
      widget.target.isWeb && widget.target.webScheme?.toLowerCase() == 'http';

  void _pick(CardItem item) {
    if (_busy) return;
    if (_insecure) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _confirming = item);
      return;
    }
    if (widget.target.askCardField) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _askingField = item;
        _chosenField = null;
      });
      return;
    }
    unawaited(_fill(item));
  }

  void _confirmInsecure(CardItem item) {
    if (_busy) return;
    if (widget.target.askCardField) {
      setState(() {
        _confirming = null;
        _askingField = item;
        _chosenField = null;
      });
      return;
    }
    unawaited(_fill(item));
  }

  void _chooseFirstField(CardItem item, CardFieldChoice choice) {
    if (_busy) return;
    // Kart sahibi adı boş olan kartta ikinci soru sorulmaz (isim yok);
    // isim seçildiyse numara varsa ikinci soru sorulur.
    final hasOther = switch (choice) {
      CardFieldChoice.number => item.content.cardholder.trim().isNotEmpty,
      CardFieldChoice.holder => item.content.number.trim().isNotEmpty,
    };
    if (!hasOther) {
      unawaited(_fill(item, field: choice));
      return;
    }
    setState(() => _chosenField = choice);
  }

  /// Değerleri alır, kasayı kilitler ve forma verir. Kilit önce gelir:
  /// anahtarlar silindikten sonra yalnızca seçilen kartın değerleri kalır.
  Future<void> _fill(
    CardItem item, {
    CardFieldChoice? field,
    int? otherField,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final l10n = AppLocalizations.of(context);
      final name = item.content.displayName;
      final notice = name.isEmpty
          ? l10n.autofillCardFilledUnnamed
          : l10n.autofillFilledNotice(name);
      final card = AutofillCard.of(item.content);
      // markDone ekranı bir sonraki karede kapatır; kapanmış ekranda `ref`
      // kullanılamaz. Gerekenler önceden alınır.
      final bridge = ref.read(autofillBridgeProvider);
      final done = ref.read(autofillDoneProvider.notifier);
      final vault = ref.read(vaultControllerProvider.notifier);
      // Seçilen kart kilitten önce son kullanılanlara yazılır.
      await markUsedBeforeLock(ref, item.id);
      done.markDone();
      vault.lock();
      try {
        await bridge.fillCard(
          card: card,
          notice: notice,
          field: field,
          otherField: otherField,
        );
      } on Object catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'KeyKey doldurma',
          ),
        );
        try {
          await bridge.cancel();
        } on Object catch (cancelError, cancelStack) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: cancelError,
              stack: cancelStack,
              library: 'KeyKey doldurma',
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      } else {
        _busy = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(cardsControllerProvider);
    void cancel() {
      if (_busy) return;
      unawaited(ref.read(autofillBridgeProvider).cancel());
    }

    final confirming = _confirming;
    final asking = _askingField;
    final chosen = _chosenField;
    final showingPrompt = confirming != null || asking != null;
    final ready = state is RecordsLoaded<CardContent>;
    final expanded =
        ready &&
        !showingPrompt &&
        (_searchFocused || _query.text.trim().isNotEmpty);
    // Doldurma sürerken geri tuşu hiçbir şey yapmaz; ikinci sorudan birinci
    // soruya, birinci sorudan ya da uyarıdan listeye döner; listedeyken
    // pencere kapanır.
    return PopScope(
      canPop: !_busy && !showingPrompt,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) {
          setState(() {
            if (_chosenField != null) {
              _chosenField = null;
            } else {
              _confirming = null;
              _askingField = null;
            }
          });
        }
      },
      child: AutofillSheetFrame(
        onDismiss: cancel,
        expanded: expanded,
        child: switch (state) {
          _ when confirming != null => _InsecureCardConfirm(
            item: confirming,
            busy: _busy,
            onCancel: () {
              if (_busy) return;
              setState(() => _confirming = null);
            },
            onConfirm: () => _confirmInsecure(confirming),
          ),
          _ when asking != null && chosen != null => _CardOtherFieldAsk(
            chosen: chosen,
            fieldCount: widget.target.cardFieldCount,
            tappedField: widget.target.tappedCardField!,
            busy: _busy,
            onBack: () {
              if (_busy) return;
              setState(() => _chosenField = null);
            },
            onOnlyThis: () => unawaited(_fill(asking, field: chosen)),
            onChooseOther: (other) =>
                unawaited(_fill(asking, field: chosen, otherField: other)),
          ),
          _ when asking != null => _CardFieldAsk(
            item: asking,
            busy: _busy,
            onBack: () {
              if (_busy) return;
              setState(() {
                _askingField = null;
                _chosenField = null;
              });
            },
            onChoose: (choice) => _chooseFirstField(asking, choice),
          ),
          RecordsLoaded<CardContent>(:final items) => _picker(
            context,
            l10n,
            items,
            cancel,
          ),
          _ => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ),
    );
  }

  Widget _picker(
    BuildContext context,
    AppLocalizations l10n,
    List<CardItem> items,
    VoidCallback cancel,
  ) {
    // Arama ve sıralama kasa listesiyle aynı; numaraya ve güvenlik koduna
    // bakılmaz.
    final cards = [
      for (final entry in filterEntries([
        for (final item in items) IndexedEntry(CardEntry(item)),
      ], LoginFilter(query: _query.text)))
        if (entry case CardEntry(:final item)) item,
    ];
    final hasCards = items.any((item) => !item.content.isTrashed);
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AutofillSheetHeader(
          title: l10n.autofillCardFor(autofillTargetName(widget.target)),
          onClose: cancel,
        ),
        Flexible(
          child: CustomScrollView(
            shrinkWrap: true,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    if (!hasCards)
                      SliverToBoxAdapter(child: _note(l10n.autofillCardEmpty))
                    else if (cards.isEmpty)
                      SliverToBoxAdapter(child: _note(l10n.vaultNoResults))
                    else
                      KkGroupSliver(
                        margin: EdgeInsets.zero,
                        itemCount: cards.length,
                        itemBuilder: (context, index) =>
                            _tile(l10n, cards[index], now),
                      ),
                    // Listenin sonunda: büyük yazıda sabit alt kısım taşmasın.
                    SliverToBoxAdapter(
                      child: AutofillBlockLink(target: widget.target),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (hasCards)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Focus(
              onFocusChange: (focused) =>
                  setState(() => _searchFocused = focused),
              child: SecretField(
                controller: _query,
                label: l10n.autofillCardSearch,
                obscure: false,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
              ),
            ),
          )
        else
          const SizedBox(height: 16),
      ],
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
    child: Text(text, textAlign: TextAlign.center),
  );

  Widget _tile(AppLocalizations l10n, CardItem item, DateTime now) {
    final content = item.content;
    final summary = cardSummary(l10n, content, now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: KkCard(
        title: Text(cardTitle(content)),
        subtitle: summary.isEmpty ? null : Text(summary),
        leading: RecordAvatar(
          id: item.id,
          login: null,
          name: content.name,
          icon: Icons.credit_card_rounded,
        ),
        onTap: () => _pick(item),
      ),
    );
  }
}

/// Şifresiz (`http`) sayfaya kart doldurmadan önceki uyarı. Listenin
/// yerinde, aynı pencerede gösterilir.
class _InsecureCardConfirm extends StatelessWidget {
  const new({
    required this.item,
    required this.busy,
    required this.onCancel,
    required this.onConfirm,
  });

  final CardItem item;
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.autofillWarnTitle,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.autofillWarnInsecureCard),
              const SizedBox(height: 12),
              Text(
                l10n.autofillWarnCard(cardTitle(item.content)),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: busy ? null : onCancel,
                child: Text(l10n.autofillCancel),
              ),
              FilledButton(
                onPressed: busy ? null : onConfirm,
                child: Text(l10n.autofillFillAnyway),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Adsız kart formunda doldurmadan önce dokunulan kutunun türünü sorar.
/// Listenin yerinde, aynı pencerede gösterilir.
class _CardFieldAsk extends StatelessWidget {
  const new({
    required this.item,
    required this.busy,
    required this.onBack,
    required this.onChoose,
  });

  final CardItem item;
  final bool busy;
  final VoidCallback onBack;
  final ValueChanged<CardFieldChoice> onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final hasHolder = item.content.cardholder.trim().isNotEmpty;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(
              children: [
                const Icon(Icons.credit_card_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.autofillCardFieldTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.autofillCardFieldBody),
                const SizedBox(height: 12),
                Text(
                  l10n.autofillWarnCard(cardTitle(item.content)),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => onChoose(CardFieldChoice.number),
                  child: Text(l10n.autofillCardFieldNumber),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: !busy && hasHolder
                      ? () => onChoose(CardFieldChoice.holder)
                      : null,
                  child: Text(l10n.autofillCardFieldHolder),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: busy ? null : onBack,
                    child: Text(l10n.addBack),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Adsız kart formunda ikinci soru: birinci sorunun ardından öteki değerin
/// (kart üzerindeki isim ya da kart numarası) hangi geniş kutuya yazılacağını
/// yukarıdan aşağıya form çizimiyle sorar.
class _CardOtherFieldAsk extends StatelessWidget {
  const new({
    required this.chosen,
    required this.fieldCount,
    required this.tappedField,
    required this.busy,
    required this.onBack,
    required this.onOnlyThis,
    required this.onChooseOther,
  });

  final CardFieldChoice chosen;
  final int fieldCount;
  final int tappedField;
  final bool busy;
  final VoidCallback onBack;
  final VoidCallback onOnlyThis;
  final ValueChanged<int> onChooseOther;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final glass = KkGlass.of(context);
    final title = switch (chosen) {
      CardFieldChoice.number => l10n.autofillCardOtherHolderTitle,
      CardFieldChoice.holder => l10n.autofillCardOtherNumberTitle,
    };
    final chosenLabel = switch (chosen) {
      CardFieldChoice.number => l10n.autofillCardFieldNumber,
      CardFieldChoice.holder => l10n.autofillCardFieldHolder,
    };
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                const Icon(Icons.credit_card_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              l10n.autofillCardOtherBody,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: glass.fill,
                borderRadius: BorderRadius.circular(KkMetrics.tileRadius),
                border: Border.all(color: glass.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < fieldCount; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      if (i == tappedField)
                        _TappedFieldBox(
                          label: chosenLabel,
                          semanticLabel: l10n
                              .autofillCardOtherBoxSelectedSemantic(
                                i + 1,
                                fieldCount,
                                chosenLabel,
                              ),
                        )
                      else
                        _SelectableFieldBox(
                          label: l10n.autofillCardOtherBox(i + 1),
                          semanticLabel: l10n.autofillCardOtherBoxSemantic(
                            i + 1,
                            fieldCount,
                          ),
                          busy: busy,
                          onTap: () => onChooseOther(i),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton(
                  onPressed: busy ? null : onOnlyThis,
                  child: Text(l10n.autofillCardOtherOnlyThis),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: busy ? null : onBack,
                    child: Text(l10n.addBack),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Form çiziminde kullanıcının dokunduğu, dolu/pasif gösterilen kutu.
class _TappedFieldBox extends StatelessWidget {
  const new({required this.label, required this.semanticLabel});

  final String label;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glass = KkGlass.of(context);
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: glass.surface2,
            borderRadius: BorderRadius.circular(KkMetrics.fieldRadius),
            border: Border.all(color: glass.hairline),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: KkMetrics.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Form çiziminde öteki değer için dokunulabilen geniş kutu düğmesi.
class _SelectableFieldBox extends StatelessWidget {
  const new({
    required this.label,
    required this.semanticLabel,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glass = KkGlass.of(context);
    final radius = BorderRadius.circular(KkMetrics.fieldRadius);
    final foreground = busy
        ? theme.colorScheme.onSurface.withValues(alpha: 0.38)
        : theme.colorScheme.onSurface;
    final borderColor = busy ? glass.hairline : theme.colorScheme.outline;
    return Semantics(
      button: true,
      enabled: !busy,
      container: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: glass.fill,
          borderRadius: radius,
          border: Border.all(color: borderColor),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: busy ? null : onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: KkMetrics.minTouch),
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: busy
                            ? foreground
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

# Beyaz pencere: ekran kartı sıfırlanınca kurtarma (1.26.1)

## Neden

Proje sahibinin bilgisayarında 1.25.0 beyaz kaldı (2026-12-27). Pencere yanıt veriyor, boyutlar tutarlı, büyütünce yeni alan siyah. Windows, KeyKey açıkken Intel sürücüsünün sıfırlandığını kaydetmiş (LiveKernelEvent 141, `igdkmd64.sys`, 2026-12-24 23:43). Belirti [flutter#198615](https://github.com/flutter/flutter/issues/198615) ile aynı: ANGLE'ın D3D11 aygıtı kopuyor (`EGL_CONTEXT_LOST`), Flutter motoru bağlamı yeniden kurmuyor. KeyKey sürecinin içinden doğrudan kayıt yok. 1.26.0'daki `NudgeSurface` yalnızca takılan boyutlandırmayı çözer.

## Kararlar

- **Fark etme:** `NudgeSurface`'in ölçümü (yeni boyutun karesi 90 ms içinde geldi mi). `SetNextFrameCallback` kullanılmaz: başarısız karede de çalışıyor (`rasterizer.cc`). Ayrı bir D3D11 aygıtıyla yoklama kullanılmaz: yalnızca sürecin kendi aygıtı kopabiliyor ([flutter#198127](https://github.com/flutter/flutter/issues/198127)).
- **Ne zaman bakılır:** pencere gösterilince, öne gelince, ekran düzeni değişince, uykudan ve oturum kilidinden dönünce; yalnızca pencere görünürken. Oturum kilitliyken ve ekran kapalıyken yoklama yapılmaz. Uzak masaüstünde yoklama yapılır ama KeyKey kendini yeniden başlatmaz.
- **Ne zaman ölü sayılır:** pencere görünürken en az 10 saniyeye yayılan en az 20 deneme üst üste karesiz kalırsa. Başarılı bir deneme ya da iki deneme arasında 2 saniyeyi aşan ara sayacı sıfırlar.
- **Kurtarma:** süreç yeniden başlar. Motoru aynı süreçte yeniden kurmak seçilmedi: Dart'taki kasa durumu ve açık anahtarlar yarım kalabilir, ölü ANGLE'ın yıkımı çökebilir.
- **Güvenlik:** kasa kilitli açılır; yeni sürece kasadan hiçbir şey geçmez, diske yazılmaz. Eski süreç bitmeden yenisi veritabanını açmaz.
- **Döngü koruması:** 10 dakikada en çok 2 yeniden başlatma, sonra yerel Windows iletisi.

## Görevler

- [x] Fark etme ve yeniden başlatma (`windows/runner/`).
- [x] Windows deneme derlemeleri.
- [ ] `flutter analyze`, `flutter test`.
- [x] Bağımsız inceleme; kilit ve tek örnek için güvenlik incelemesi.
- [x] Intel kartı yeniden başlatınca 1.26.0'da çizim geri gelmedi, 1.26.1 kendini 11 saniyede yeniden başlattı ([ölçümler](../docs/gelistirme-notlari.md)).
- [x] Belgeler ve sürüm notları.
- [ ] 1.26.1 yayını (GitHub, Microsoft Store).

## Kapsam dışı

Flutter motorunu değiştirmek; kaydedilmemiş formu kurtarmak; ekran kartı sürücüsünün kendisi.

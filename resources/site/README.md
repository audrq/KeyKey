# audrqq.com/keykey

KeyKey'in tanıtım, indirme, yenilikler ve yasal metin sitesi (Astro 7, statik çıktı, `https://audrqq.com/keykey/` altında yayımlanır).

## Çalıştırma

```sh
npm install
npm run dev
```

`npm run dev` ve `npm run build` önce `araclar/kurucu.mjs` betiğini çalıştırır: son Windows kurucusunu GitHub yayından `public/indir/` içine indirir, SHA-256 özetini doğrular, `src/veri/surum.json`, `public/indir/surum.json` (Windows uygulamasının okuduğu 4 alanlı sürüm bilgisi) ve `public/_redirects` dosyalarını yazar. Doğru dosya zaten varsa yeniden indirmez.

## Derleme ve yerel deneme

Astro çıktısı `dist/keykey/` altına yazılır; derleme sonunda `_headers` ve `_redirects` Cloudflare Workers için `dist/` köküne taşınır. `404.html` dosyası `dist/keykey/404.html` altındadır. `robots.txt` bu projede tutulmaz (alan kökünün işidir).

```sh
npm run build
npx wrangler dev
```

## Yayın

Cloudflare Workers statik dosya barındırma (`wrangler.jsonc`, `audrqq.com/keykey` ve `audrqq.com/keykey/*` yolları):

```sh
npm run build
npx wrangler deploy
```

Paylaşım görsellerini (`public/paylasim-tr.png`, `public/paylasim-en.png`) yeniden üretmek için:

```sh
npm run og
```

## Klasörler

- `gizlilik.md`, `kosullar.md`, `privacy.md`, `terms.md` — yasal metinlerin tek kaynağı (uygulama testleri bu yolları okur; yerleri değişmez)
- `araclar/` — Windows kurucusunu doğrulayıp `surum.json` ve `_redirects` üreten `kurucu.mjs`, OG görseli üreten `og.mjs`
- `public/` — simgeler, özel imleçler, `_headers`, `sitemap.xml` ve paylaşım görselleri
- `src/assets/` — optimize edilen ekran görüntüleri ve kasa kapısı çizimi (`kapi.webp`)
- `src/bilesenler/` — sayfa kabuğu, ana sayfa, yasal belge ve yenilikler bileşenleri
- `src/hareket/` — şifreli metin duvarı ve kasa/platform etkileşimleri
- `src/icerik/` — Türkçe/İngilizce metinler, yenilikler ve Markdown okuyucu
- `src/pages/` — tüm yollar (`/keykey/`, `/keykey/en/`, `/keykey/gizlilik/`, `/keykey/kosullar/`, `/keykey/privacy/`, `/keykey/terms/`, `/keykey/yenilikler/`, `/keykey/en/whats-new/`, `/keykey/404.html`)
- `src/stil/` — site ve afiş stilleri

# keykey.audrqq.com

KeyKey'in tanıtım, indirme, yenilikler ve yasal metin sitesi (Astro 7, statik çıktı).

## Çalıştırma

```sh
npm install
npm run dev
```

`npm run dev` ve `npm run build` önce `araclar/kurucu.mjs` betiğini çalıştırır: son Windows kurucusunu GitHub yayından `public/indir/` içine indirir, SHA-256 özetini doğrular, `src/veri/surum.json` ve `public/_redirects` dosyalarını yazar. Doğru dosya zaten varsa yeniden indirmez.

## Yayın

Cloudflare Workers statik dosya barındırma (`wrangler.jsonc`, özel alan adı `keykey.audrqq.com`):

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
- `araclar/` — Windows kurucusunu doğrulayıp çeken `kurucu.mjs` ve OG görseli üreten `og.mjs`
- `public/` — simgeler, özel imleçler, `_headers`, `robots.txt`, `sitemap.xml` ve paylaşım görselleri
- `src/assets/` — optimize edilen ekran görüntüleri
- `src/bilesenler/` — sayfa kabuğu, ana sayfa, yasal belge ve yenilikler bileşenleri
- `src/hareket/` — şifreli metin duvarı ve kasa/platform etkileşimleri
- `src/icerik/` — Türkçe/İngilizce metinler, yenilikler ve Markdown okuyucu
- `src/pages/` — tüm yollar (`/`, `/en/`, `/gizlilik/`, `/kosullar/`, `/privacy/`, `/terms/`, `/yenilikler/`, `/en/whats-new/`, `/404`)
- `src/stil/` — site ve afiş stilleri

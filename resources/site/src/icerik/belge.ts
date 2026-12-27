import { Marked, type Tokens } from 'marked';
import { siteYolu, type Dil } from './site';
import gizlilikHam from '../../gizlilik.md?raw';
import privacyHam from '../../privacy.md?raw';
import kosullarHam from '../../kosullar.md?raw';
import termsHam from '../../terms.md?raw';

const HAM_BELGELER = {
  'gizlilik.md': gizlilikHam,
  'privacy.md': privacyHam,
  'kosullar.md': kosullarHam,
  'terms.md': termsHam,
} as const;

export interface BaslikOge {
  duzey: 2 | 3;
  metin: string;
  id: string;
}

export interface BelgeVerisi {
  baslik: string;
  dil: Dil;
  yol: string;
  digerYol: string;
  html: string;
  icindekiler: BaslikOge[];
}

const MD_BAG_HARITA: Record<string, string> = {
  'gizlilik.md': siteYolu('/gizlilik/'),
  'privacy.md': siteYolu('/privacy/'),
  'kosullar.md': siteYolu('/kosullar/'),
  'terms.md': siteYolu('/terms/'),
};

function slugla(metin: string, dil: Dil): string {
  return metin
    .trim()
    .toLocaleLowerCase(dil === 'tr' ? 'tr-TR' : 'en-US')
    .replace(/<[^>]+>/g, '')
    .replace(/[^\p{L}\p{N}\s-]/gu, '')
    .replace(/\s+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '');
}

function frontMatterAyir(ham: string): { meta: Record<string, string>; govde: string } {
  const eslesme = /^---\r?\n([\s\S]*?)\r?\n---\r?\n([\s\S]*)$/.exec(ham);
  if (!eslesme) return { meta: {}, govde: ham };
  const meta: Record<string, string> = {};
  for (const satir of eslesme[1].split(/\r?\n/)) {
    const i = satir.indexOf(':');
    if (i === -1) continue;
    meta[satir.slice(0, i).trim()] = satir.slice(i + 1).trim();
  }
  return { meta, govde: eslesme[2] };
}

function bagDuzelt(href: string): string {
  const [dosya, capa] = href.split('#');
  const eslesen = MD_BAG_HARITA[dosya];
  if (!eslesen) return href;
  return capa ? `${eslesen}#${capa}` : eslesen;
}

export function belgeOku(dosyaAdi: 'gizlilik.md' | 'privacy.md' | 'kosullar.md' | 'terms.md'): BelgeVerisi {
  const ham = HAM_BELGELER[dosyaAdi];
  const { meta, govde } = frontMatterAyir(ham);
  const dil: Dil = meta.lang === 'en' ? 'en' : 'tr';
  const icindekiler: BaslikOge[] = [];
  const kullanilanId = new Map<string, number>();

  const benzersizId = (hamMetin: string) => {
    const temel = slugla(hamMetin, dil) || 'bolum';
    const adet = kullanilanId.get(temel) ?? 0;
    kullanilanId.set(temel, adet + 1);
    return adet === 0 ? temel : `${temel}-${adet}`;
  };

  // İlk # başlığı sayfanın H1'i olarak gövdeden çıkarılır, üst başlıkta gösterilir.
  const govdeH1siz = govde.replace(/^\s*#\s+[^\r\n]+\r?\n+/, '');

  const marked = new Marked({ gfm: true, breaks: false });
  marked.use({
    renderer: {
      heading(this, token: Tokens.Heading) {
        const ic = this.parser.parseInline(token.tokens);
        const duzMetin = token.text.replace(/`([^`]+)`/g, '$1').replace(/\*+/g, '').trim();
        const id = benzersizId(duzMetin);
        if (token.depth === 2 || token.depth === 3) {
          icindekiler.push({ duzey: token.depth, metin: duzMetin, id });
        }
        return `<h${token.depth} id="${id}">${ic}</h${token.depth}>\n`;
      },
      link(this, token: Tokens.Link) {
        const ic = this.parser.parseInline(token.tokens);
        const hedef = bagDuzelt(token.href);
        const baslikAttr = token.title ? ` title="${token.title.replace(/"/g, '&quot;')}"` : '';
        const dis = /^https?:\/\//i.test(hedef);
        const relAttr = dis ? ' rel="noopener noreferrer"' : '';
        return `<a href="${hedef}"${baslikAttr}${relAttr}>${ic}</a>`;
      },
      table(this, token: Tokens.Table) {
        const bas = token.header
          .map((h) => `<th>${this.parser.parseInline(h.tokens)}</th>`)
          .join('');
        const satirlar = token.rows
          .map(
            (r) =>
              `<tr>${r.map((c) => `<td>${this.parser.parseInline(c.tokens)}</td>`).join('')}</tr>`,
          )
          .join('');
        return `<div class="tablo-sar"><table><thead><tr>${bas}</tr></thead><tbody>${satirlar}</tbody></table></div>\n`;
      },
    },
  });

  const html = marked.parse(govdeH1siz) as string;

  return {
    baslik: meta.title || dosyaAdi,
    dil,
    yol: siteYolu(meta.permalink || `/${dosyaAdi.replace(/\.md$/, '')}/`),
    digerYol: siteYolu(meta.other || (dil === 'tr' ? '/en/' : '/')),
    html,
    icindekiler,
  };
}

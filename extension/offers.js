// Arka planda bekleyen kaydetme önerileri (Faz 9): sekme başına en çok bir
// öneri. Şifre yalnızca KeyKey'e sorulana kadar burada durur; KeyKey token
// verince silinir. node --test ile de yüklenir (extension/test).
// Tasarım: resources/docs/sifre-kaydetme.md, "Şeridi ne zaman göstermek".
'use strict';

(function (root) {
  const OFFER_LIFETIME_MS = 2 * 60 * 1000;
  const USERNAME_LIFETIME_MS = 5 * 60 * 1000;

  function hostOf(origin) {
    try {
      return new URL(origin).hostname;
    } catch (_) {
      return null;
    }
  }

  function isSecure(origin) {
    try {
      const url = new URL(origin);
      if (url.protocol === 'https:') return true;
      return url.protocol === 'http:' && (url.hostname === 'localhost' || url.hostname === '127.0.0.1');
    } catch (_) {
      return false;
    }
  }

  function onSite(origin, site) {
    const host = hostOf(origin);
    return !!host && !!site && (host === site || host.endsWith('.' + site));
  }

  function createOffers() {
    /** sekme → { origin, username, password?, token?, site?, state?, name?, at, hops } */
    const offers = new Map();
    /** sekme → { origin, username, at } (kademeli girişin e-posta adımı) */
    const usernames = new Map();

    return {
      rememberUsername(tabId, origin, username, now) {
        if (typeof username === 'string' && username) usernames.set(tabId, { origin, username, at: now });
      },

      /**
       * Yeni öneri. http (localhost dışında) için null. Yanıt: KeyKey'e
       * gidecek istek, oluşan kayıt (`accept` için) ve yerini aldığı
       * önerinin tokenı (`offerDone` için).
       */
      capture(tabId, origin, data, now) {
        if (!isSecure(origin)) return null;
        let username = typeof data.username === 'string' ? data.username : '';
        if (!username) {
          const step = usernames.get(tabId);
          if (step && step.origin === origin && now - step.at <= USERNAME_LIFETIME_MS) username = step.username;
        }
        const previous = offers.get(tabId);
        const entry = { origin, username, password: data.password, at: now, hops: 0 };
        offers.set(tabId, entry);
        const request = { origin, username, password: data.password };
        if (typeof data.oldPassword === 'string' && data.oldPassword) request.oldPassword = data.oldPassword;
        return {
          replaced: previous && previous.token ? previous.token : null,
          request,
          entry,
        };
      },

      /**
       * KeyKey'in yanıtı: `skip` ya da yanıtsızsa öneri düşer. [entry]
       * yanıtın ait olduğu kayıttır (`capture`); yerini yenisi aldıysa ya
       * da düştüyse null döner ve sekmenin önerisine dokunulmaz.
       */
      accept(tabId, entry, reply) {
        if (!entry || offers.get(tabId) !== entry) return null;
        delete entry.password;
        if (!reply || typeof reply.token !== 'string' || !reply.state || reply.state === 'skip') {
          offers.delete(tabId);
          return null;
        }
        entry.token = reply.token;
        entry.state = reply.state;
        entry.site = typeof reply.site === 'string' ? reply.site : hostOf(entry.origin);
        entry.name = typeof reply.name === 'string' ? reply.name : null;
        return entry;
      },

      get(tabId) {
        return offers.get(tabId) || null;
      },

      /**
       * Sekmede yeni sayfa: sitedeyse `keep`, sitenin dışına ilk geçişte
       * `away`, ikincisinde öneri düşer (`drop`).
       */
      pageReady(tabId, origin) {
        const entry = offers.get(tabId);
        if (!entry) return 'none';
        if (onSite(origin, entry.site || hostOf(entry.origin))) return 'keep';
        entry.hops += 1;
        if (entry.hops < 2) return 'away';
        offers.delete(tabId);
        return 'drop';
      },

      /** Süresi dolan önerileri siler; tokenlarını verir. */
      expire(now) {
        const dropped = [];
        for (const [tabId, entry] of offers) {
          if (now - entry.at > OFFER_LIFETIME_MS) {
            offers.delete(tabId);
            if (entry.token) dropped.push(entry.token);
          }
        }
        for (const [tabId, step] of usernames) {
          if (now - step.at > USERNAME_LIFETIME_MS) usernames.delete(tabId);
        }
        return dropped;
      },

      /** Sekme kapandı ya da şerit kapandı: tokenı verir. */
      remove(tabId) {
        const entry = offers.get(tabId);
        offers.delete(tabId);
        usernames.delete(tabId);
        return entry && entry.token ? entry.token : null;
      },
    };
  }

  const api = { createOffers, onSite, OFFER_LIFETIME_MS, USERNAME_LIFETIME_MS };
  if (typeof module === 'object' && module.exports) {
    module.exports = api;
  } else {
    root.KeyKeyOffers = api;
  }
})(typeof globalThis === 'object' ? globalThis : this);

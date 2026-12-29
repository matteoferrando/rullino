# Mettere in linea il sito

Il sito va su **`https://rullino.matteoferrando.com`**, servito da Cloudflare, dove la zona `matteoferrando.com` c'è già.

**Il sito è in linea dal 29 dicembre 2026**, pubblicato dal Mac con Wrangler (strada A, più sotto). Le pagine stanno in `Sito/pubblico/` e la configurazione in `Sito/wrangler.jsonc`: per aggiornarlo si cambia lì e si ripete `npx wrangler deploy`.

Controllato subito dopo la pubblicazione, con i comandi della sezione «Controlli dopo la pubblicazione»:

- 200 sulle sei pagine, su `robots.txt` e `sitemap.xml`, con politica dei contenuti, `nosniff`, `referrer-policy: no-referrer`, permessi spenti e HSTS;
- 307 da `/privacy.html` a `/privacy`, 301 da `/support` a `/en/support` e da `/it` alla home;
- 404 per gli indirizzi sbagliati (anche sotto `/en/`) e per `/_headers`, `/_redirects`, `/wrangler.jsonc`;
- immagini con cache di un anno; nessun `set-cookie` in nessuna risposta.

**Resta una cosa, nel pannello di Cloudflare:** `http://rullino.matteoferrando.com` risponde senza rimandare a `https://`. Chi ha già visitato il sito viene portato su `https` dal browser (c'è HSTS), ma il rimando vero si accende nella zona: **SSL/TLS › Edge Certificates › Always Use HTTPS**. Vale per tutta la zona `matteoferrando.com`, quindi lo decide chi la gestisce; in alternativa, una regola di rimando solo per questo indirizzo (**Rules › Redirect Rules**).

## Che cosa consiglia Cloudflare oggi

Letto sulla documentazione di Cloudflare il 29 dicembre 2026.

- **Workers con file statici, non Pages.** La pagina di Pages apre così: «For new static sites and full-stack applications, start with Cloudflare Workers». Un sito fatto di soli file è un Worker senza codice, con una cartella di file statici.
- **Dominio personale («Custom Domain»).** «Custom Domains allow you to connect your Worker to a domain or subdomain, without having to make changes to your DNS settings or perform any certificate management.» Cloudflare crea da sé il record DNS e il certificato. Due condizioni: la zona deve essere attiva su Cloudflare, e «You cannot create a Custom Domain on a hostname with an existing CNAME DNS record».
- **Wrangler, non il nuovo `cf`.** Cloudflare ha un nuovo strumento a riga di comando, `cf`, e lo indica per i progetti nuovi. Però la sua configurazione non ha un campo per indicare una cartella di file scritti a mano («`cloudflare.config.ts` does not have an `assets.directory` field»): la prende da uno strumento di costruzione, che qui non c'è. La guida di Cloudflare per un sito statico senza framework usa ancora `npx wrangler deploy`, ed è quello che è stato preparato.
- **Intestazioni e rimandi** stanno in due file dentro la cartella del sito, `_headers` e `_redirects`: Cloudflare li legge e non li serve come pagine.
- **Indirizzi puliti.** Con l'impostazione di fabbrica (`auto-trailing-slash`) `privacy.html` risponde su `/privacy`, e chi chiede `/privacy.html` viene rimandato lì con un 307. Per questo nella scheda dell'App Store e nella mappa del sito ci sono gli indirizzi senza `.html`. I collegamenti dentro le pagine tengono invece il nome del file, così il sito si sfoglia anche aprendolo dal disco: in linea costano un rimando in più, che non si nota.
- **Lingua.** `_redirects` non sa leggere la lingua del browser («Redirect by country or language» non è tra le cose che fa). La home è in italiano, l'inglese sta sotto `/en/`; alla lingua giusta ci pensano i motori di ricerca, tramite `hreflang`, e il collegamento in alto a destra.

## Che cosa c'è in `Sito/`

| File | A che serve |
| --- | --- |
| `wrangler.jsonc` | Nome del Worker (`rullino-sito`), cartella da caricare (`pubblico`), pagina 404, dominio personale, niente indirizzo su `workers.dev` |
| `pubblico/_headers` | Politica dei contenuti (nessuno script, nessuna risorsa di altri siti), `nosniff`, nessun referrer, permessi spenti, HSTS; cache di un anno per `img/` |
| `pubblico/_redirects` | Pochi indirizzi che qualcuno può scrivere a mano (`/it`, `/support`, …) |
| `pubblico/404.html`, `pubblico/en/404.html` | La pagina per gli indirizzi sbagliati, nelle due lingue: Cloudflare serve la più vicina |
| `pubblico/robots.txt`, `pubblico/sitemap.xml` | Per i motori di ricerca, con le due lingue collegate |

## Prima di pubblicare

1. Nel pannello di Cloudflare, zona `matteoferrando.com`, pagina **DNS**: non deve esserci già un record di nome `rullino`. Se c'è, va capito che cos'è e tolto, altrimenti il dominio personale non si crea.
2. Decidere se aggiungere un indirizzo email alla pagina di assistenza (vedi `it.md`, «Indirizzi»).
3. Provare il sito in locale, come lo servirebbe Cloudflare, senza pubblicare niente e senza accedere a nessun conto:

   ```sh
   cd Sito
   npx wrangler dev
   ```

   Si apre su `http://localhost:8787`, con intestazioni, rimandi e pagina 404 veri.

   Questa prova è stata fatta il 29 dicembre 2026 con Wrangler 4.177.0 sul commit `36818a2`, e ha dato i risultati della tabella più sotto: 200 sulle sei pagine con le intestazioni di sicurezza, 307 da `/privacy.html` a `/privacy`, 301 dai rimandi di `_redirects`, pagina 404 italiana e inglese a ogni profondità, cache di un anno sulle immagini, 404 per `/_headers`, `/_redirects` e per i file fuori da `pubblico`. Aperte in un browser, le pagine non hanno fatto richieste ad altri siti, non hanno messo cookie e non hanno dato errori in console (a parte il 404 delle pagine 404, che è voluto). Restano da vedere soltanto sul sito vero: il certificato, il rimando da `http` a `https`, la riga `X-Robots-Tag` per gli indirizzi `workers.dev` e l'eventuale cookie di Cloudflare.

## Pubblicare

Tre strade. Danno lo stesso risultato.

### A. Dal Mac, con Wrangler

```sh
cd Sito
npx wrangler login
npx wrangler deploy --dry-run
npx wrangler deploy
```

`login` apre il browser e chiede a te di approvare. `deploy --dry-run` mostra che cosa caricherebbe senza caricare. `deploy` crea il Worker `rullino-sito`, carica `pubblico/`, collega `rullino.matteoferrando.com`, crea il record DNS e il certificato. Il certificato può volerci qualche minuto.

### B. Dal repository, a ogni push

Nel pannello: **Workers & Pages › Create application › GitHub**, si sceglie `matteoferrando/rullino` e si imposta:

| Voce | Valore |
| --- | --- |
| Nome del progetto | `rullino-sito` (deve essere uguale a `name` in `wrangler.jsonc`, altrimenti la costruzione fallisce: lo dice Cloudflare) |
| Root directory | `Sito` |
| Build command | vuoto |
| Deploy command | `npx wrangler deploy` |
| Ramo di produzione | `main` |
| Build watch paths | `Sito/*`, così un push che tocca solo l'app non ripubblica il sito |

Da lì in poi ogni push su `main` che cambia `Sito/` aggiorna il sito da solo. Serve dare all'app GitHub di Cloudflare l'accesso al repository.

### C. Dalla sessione di Claude, con il connettore di Cloudflare

Quando il connettore è collegato. Qualunque strumento usi, vanno rispettate le stesse cose scritte in `wrangler.jsonc`: si carica **soltanto** `Sito/pubblico/`, pagina 404 attiva (`not_found_handling: 404-page`), indirizzi puliti (`html_handling: auto-trailing-slash`), dominio personale `rullino.matteoferrando.com`, niente indirizzo pubblico su `workers.dev`.

**Consiglio:** la prima volta A o C, perché si vede subito che cosa succede; poi B, se si vuole che il sito si aggiorni da solo.

## Controlli dopo la pubblicazione

```sh
curl -sI https://rullino.matteoferrando.com/
curl -sI https://rullino.matteoferrando.com/privacy
curl -sI https://rullino.matteoferrando.com/privacy.html
curl -sI https://rullino.matteoferrando.com/en/support
curl -sI https://rullino.matteoferrando.com/img/v1/macchina.jpg
curl -sI https://rullino.matteoferrando.com/pagina-che-non-esiste
curl -sI https://rullino.matteoferrando.com/en/pagina-che-non-esiste
curl -sI https://rullino.matteoferrando.com/support
curl -sI http://rullino.matteoferrando.com/
```

| Che cosa | Deve risultare |
| --- | --- |
| `/`, `/privacy`, `/assistenza`, `/en/`, `/en/privacy`, `/en/support` | 200, con `content-security-policy`, `x-content-type-options: nosniff`, `referrer-policy: no-referrer`, `permissions-policy` |
| `/privacy.html` | 307 verso `/privacy` |
| `/img/v1/macchina.jpg` | 200, `cache-control: public, max-age=31536000, immutable` |
| `/pagina-che-non-esiste` | 404, con la pagina italiana; sotto `/en/` quella inglese |
| `/support` | 301 verso `/en/support` |
| `http://…` | rimando a `https://` (se manca: nella zona, **SSL/TLS › Edge Certificates › Always Use HTTPS**) |
| `/robots.txt`, `/sitemap.xml` | 200 |
| **Nessun `set-cookie`** in nessuna risposta | vedi sotto |
| Nel browser, strumenti di sviluppo, scheda Rete | solo richieste a `rullino.matteoferrando.com`; nessun errore in console |

Poi si incolla l'indirizzo in un messaggio per vedere l'anteprima del collegamento (titolo, descrizione, copertina).

### Perché il sito possa dire «niente raccolta di dati»

L'informativa dice che le pagine non usano cookie, script né contatori, e che Cloudflare, come ogni servizio che ospita un sito, vede le richieste e può mettere un cookie tecnico quando deve capire se una richiesta è automatica. Perché resti vero:

- **Web Analytics** di Cloudflare: lasciarlo spento per questo indirizzo. Aggiunge uno script alle pagine. La politica dei contenuti lo bloccherebbe comunque, ma è meglio non accenderlo.
- Lo stesso vale per le altre funzioni che aggiungono script alle pagine (Rocket Loader, Zaraz): spente.
- Se nelle risposte compare `set-cookie: __cf_bm`, viene dalle protezioni contro i bot attive sulla zona. È il «cookie tecnico» di cui parla l'informativa: si può lasciare, oppure si spegne quella protezione per questo indirizzo.

## Aggiornare il sito

1. Si cambiano i file in `Sito/pubblico/`.
2. Si controlla l'impaginazione a 375, 430 e 1280 punti, in chiaro e in scuro:

   ```sh
   swift Support/Scheda/strumenti/fotografa.swift giro Sito/pubblico /tmp/rullino-sito/giro
   ```

3. Commit, e poi di nuovo `npx wrangler deploy` (strada A) oppure il solo push (strada B).

Le immagini hanno una cache di un anno: **non si sostituiscono sul posto**. Schermate nuove vanno in una cartella nuova (`img/v2/`), e si aggiornano i percorsi nelle pagine.

Se una pubblicazione esce male, Cloudflare conserva le versioni precedenti del Worker: dal pannello si rimette in servizio quella di prima.

## Dopo

Con il sito in linea si mettono i tre indirizzi nella scheda su App Store Connect (`it.md` e `en.md`, «Indirizzi»).

# Il sito di Rullino Fotografico

Sei pagine ferme, in italiano e in inglese, per `https://rullino.matteoferrando.com`. Scritte a mano: niente framework, niente script, niente caratteri o immagini presi da altri siti. Come si mette in linea sta in `Support/Scheda/Pubblicazione-sito.md`.

## Che cosa c'è

```
Sito/
  wrangler.jsonc        la configurazione per Cloudflare
  copertina/            da dove nasce l'immagine delle anteprime dei collegamenti
  pubblico/             quello che viene pubblicato, e nient'altro
    index.html          la home
    assistenza.html     domande frequenti e come scrivere
    privacy.html        l'informativa
    404.html            l'indirizzo sbagliato
    en/                 le stesse quattro pagine in inglese (index, support, privacy, 404)
    stile.css           l'unico foglio di stile
    img/v1/             schermate, icona e copertina; en/ per quelle in inglese
    _headers, _redirects, robots.txt, sitemap.xml
```

## Regole

- **Niente da fuori.** Nessuno script, nessun contatore, nessun carattere o immagine caricati da altri siti. La politica dei contenuti in `_headers` lo impone, e l'informativa lo promette.
- **Nessuna marca.** Niente nomi di fotocamere, ottiche o pellicole di terzi in titoli, testi, descrizioni e immagini. Le schermate vengono da giri fatti con `NEUTRAL=1` (`Tools/prova giro sito-it NEUTRAL=1` e `Tools/prova giro sito-en NEUTRAL=1 LANG=en`).
- **La privacy va insieme a `PRIVACY.md`.** Le due pagine ripetono quel testo e aggiungono un riquadro sul sito stesso. Se cambia uno, cambiano gli altri.
- **Le due lingue vanno insieme.** Ogni pagina ha la sua gemella, e nell'intestazione ognuna dichiara l'altra (`hreflang`). Aggiungendo una pagina si aggiornano anche `sitemap.xml` e, se serve, `_redirects`.
- **Le immagini non si sostituiscono sul posto.** Hanno una cache di un anno: quelle nuove vanno in `img/v2/`.
- **I collegamenti tra le pagine tengono il nome del file** (`privacy.html`), così il sito si sfoglia anche dal disco. Fanno eccezione le pagine 404, che partono dalla radice (`/stile.css`) perché Cloudflare le serve a qualunque profondità.

## I caratteri

Il sito non distribuisce file di caratteri. Usa quelli dell'app dove il sistema li ha già (Futura, American Typewriter, DIN Condensed: iPhone, iPad, Mac), chiamandoli con `local()`, e altrove i più vicini che ogni sistema ha di suo. Chi guarda il sito da Windows o da Android vede quindi caratteri diversi: stessa impaginazione, meno carattere. Per averli uguali ovunque bisogna aggiungere al sito file con licenza libera; è una scelta da fare, perché i caratteri dell'app non sono liberi.

## Controllare

```sh
swift Support/Scheda/strumenti/fotografa.swift giro Sito/pubblico /tmp/rullino-sito/giro
```

Fotografa ogni pagina a 375, 430 e 1280 punti, in chiaro e in scuro, con il motore di Safari, e dice se qualcosa esce dai bordi o se un'immagine non si carica. Le pagine 404 si guardano con il sito servito (`cd Sito && npx wrangler dev`).

## Rifare la copertina

```sh
swift Support/Scheda/strumenti/fotografa.swift Sito/copertina/it.html /tmp/rullino-sito/copertina-it.png 1200 630 pixel
sips -s format jpeg -s formatOptions 86 /tmp/rullino-sito/copertina-it.png --out Sito/pubblico/img/v1/copertina.jpg
```

Lo stesso con `en.html` e `img/v1/en/copertina.jpg`.

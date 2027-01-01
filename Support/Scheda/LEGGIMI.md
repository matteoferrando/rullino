# Scheda dell'App Store

Tutto quello che serve per compilare la scheda di Rullino Fotografico su App Store Connect e mandarla in revisione. Qui si prepara soltanto: **su App Store Connect non è stato cambiato niente**.

**Stato al 30 dicembre 2026:** testi, questionari, note per la revisione e schermate sono pronti per la versione **1.1**, in italiano e in inglese; la build da scegliere è la **1.1 (20)**, già su TestFlight.

**Approvata.** La versione 1.1 (20) è stata mandata in revisione il 30 dicembre 2026 ed è sull'App Store: <https://apps.apple.com/app/rullino-fotografico/id6853329496> (ID Apple 6853329496). Il sito e il README ora portano lì.

La base di quanto già deciso resta `Support/AppStore.md` (nome, sottotitoli, parole chiave, descrizioni, elenco delle build). Questi file la completano; dove ritoccano un testo lo dicono.

| File | Che cosa contiene |
| --- | --- |
| `it.md` | I campi della scheda in italiano, pronti da incollare, con il conto dei caratteri |
| `en.md` | Gli stessi campi in inglese |
| `questionari.md` | Categoria, classificazione per età, etichetta della privacy, crittografia, diritti sui contenuti, stato di commerciante per l'Unione europea, prezzo, copyright, indirizzi |
| `revisione.md` | Le note per chi revisiona, in inglese, e che cosa fare se i nomi veri vengono contestati |
| `schermate.md` | Quali schermate, in che ordine, con che didascalie e in che misure |
| `schermate/` | Il modello per comporre le schermate con la didascalia; in `schermate/uscita/`, che sta solo sul Mac, le 40 immagini pronte da caricare (10 per lingua, in due misure) |
| `anteprima/` | Le dieci tavole di ogni lingua in piccolo, per guardarle anche dal telefono |
| `Pubblicazione-sito.md` | Come si mette in linea il sito su Cloudflare, passo per passo, e che cosa controllare dopo |
| `strumenti/fotografa.swift` | Lo strumento che fotografa una pagina HTML con WebKit: controlla il sito e compone le schermate |

## Le regole che valgono per tutti i campi

- **Nessun nome di marca** in nome, sottotitolo, parole chiave, testo promozionale, schermate e anteprime. I nomi veri stanno solo dentro l'app.
- **Nessun riferimento al prezzo** in nome, sottotitolo e schermate: la linea guida 2.3.7 dice che nome, sottotitolo, schermate e anteprime «should not include prices, terms, or descriptions that are not specific to the metadata type». Che è gratis lo dicono il prezzo e la descrizione.
- Niente «replica», «identica», «ufficiale», «originale» riferiti a un prodotto di altri.
- Le schermate si fanno con «Nomi descrittivi» acceso.

## L'ordine del lavoro

1. ~~Mettere in linea il sito~~ **Fatto il 29 dicembre 2026:** il sito risponde su `rullino.matteoferrando.com` (vedi `Pubblicazione-sito.md`, con i controlli fatti e l'unica cosa rimasta nel pannello di Cloudflare). Apple apre gli indirizzi di assistenza e privacy durante la revisione: ora si possono mettere quelli del sito.
2. **Stato di commerciante (DSA)**: va dichiarato una volta per l'account, prima del primo invio. È una dichiarazione tua: vedi `questionari.md`.
3. **Informazioni sull'app**: nome, sottotitolo, categoria, diritti sui contenuti, classificazione per età (`it.md`, `en.md`, `questionari.md`).
4. **Privacy dell'app**: indirizzo dell'informativa ed etichetta «Dati non raccolti» (`questionari.md`).
5. **Prezzo e disponibilità**: gratis, tutti i paesi.
6. **Versione 1.1** (la prima sullo Store si chiama così: le 1.0 sono rimaste prove su TestFlight; se App Store Connect ha già una «1.0» in preparazione, il numero si cambia nella pagina della versione): schermate, testo promozionale, descrizione, parole chiave, indirizzi, copyright, per ognuna delle due lingue.
7. **Informazioni per la revisione**: i tuoi recapiti e le note di `revisione.md`. Nessun accesso di prova: l'app non ha account.
8. **Scegliere la build 1.1 (20)** (le precedenti compaiono in grigio: erano caricate per i soli test interni), poi «Aggiungi per la revisione» e «Invia per la revisione».

Che cosa resta tuo e non sta in questi file: i recapiti per la revisione (nome, telefono, email), il nome del titolare nella riga del copyright, la dichiarazione sullo stato di commerciante.

## Da dove vengono i numeri

Misure delle schermate, limiti dei campi, voci dei questionari e definizioni sono stati letti sulle pagine di Apple il **29 dicembre 2026**, non citati a memoria:

- Screenshot specifications: `developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications`
- Platform version information e App and compliance information (limiti dei campi): `…/reference/app-information/platform-version-information`, `…/reference/app-information/app-and-compliance-information`
- Age ratings values and definitions: `…/reference/app-information/age-ratings-values-and-definitions`
- App privacy e «App Privacy Details»: `…/reference/app-information/app-privacy`, `developer.apple.com/app-store/app-privacy-details/`
- Export compliance documentation for encryption: `…/reference/app-information/export-compliance-documentation-for-encryption`
- Manage European Union Digital Services Act trader requirements: `…/manage-compliance-information/`
- Declare regulated medical device status, Overview of Accessibility Nutrition Labels, Submit an app
- App Review Guidelines (2.3.3, 2.3.7, 5.2.1): `developer.apple.com/app-store/review/guidelines/`

Apple cambia queste pagine spesso. Prima di caricare le schermate conviene riaprire la prima.

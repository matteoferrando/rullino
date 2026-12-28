# Scheda App Store

Testi pronti da incollare in App Store Connect. Regola fissa: **nessun nome di marca** in nome, sottotitolo e parole chiave; i nomi veri compaiono solo dentro l'app, dove servono a dire che cosa si imita.

## Identità

| Campo | Valore |
| --- | --- |
| Nome | Rullino Fotografico |
| Bundle ID | app.rullino.pellicola |
| SKU | rullino |
| Lingua principale | Italiano |
| Categoria | Foto e video |
| Nome sotto l'icona | Rullino |
| URL dell'informativa sulla privacy | https://github.com/matteoferrando/rullino/blob/main/PRIVACY.md |
| URL di supporto | https://github.com/matteoferrando/rullino/issues |

## Risposte ai questionari

- **Privacy dell'app**: «Dati non raccolti». L'app non ha chiamate di rete, account, pubblicità né analisi.
- **Crittografia**: nessuna crittografia non esente (già dichiarato nell'app).
- **Classificazione per età**: nessun contenuto sensibile, quindi la fascia più bassa.
- **Contenuti di terzi**: i nomi di marca sono usati solo per identificare l'attrezzatura imitata (vedi le note per la revisione).

## Da fare a mano

- Schermate per lo Store (iPhone 6,9"): attenzione, nelle immagini i nomi di marca sono più esposti che dentro l'app.
- Prezzo e disponibilità.
- Dati di contatto per la revisione (nome, telefono, email): sono tuoi, non stanno in questo file.
- Riga del copyright.

## Italiano

**Sottotitolo** (28): `Fotocamera analogica vintage`

**Parole chiave** (95): `pellicola,reflex,telemetro,istantanea,35mm,grana,retro,filtri,sviluppo,provini,bianco,nero,foto`

**Descrizione**

Non è un filtro: è un corredo.

Scegli il corpo macchina, monta l'ottica, carica la pellicola, avvita un filtro davanti alla lente. Poi scatta, carica, e a rullino finito decidi come svilupparlo.

IL CORREDO
Più di 150 macchine tra reflex, telemetro, compatte, mezzo formato, biottiche, medio e grande formato, istantanee e usa e getta. Più di 300 ottiche, quasi 100 pellicole a colori, in bianco e nero e per diapositive.

L'ESPOSIZIONE
Ogni macchina ha i modi che aveva davvero: tutta manuale, priorità di diaframma, priorità di tempi, programma. Esposimetro ad ago, a LED o a cristalli liquidi.

LA CAMERA OSCURA
Rivelatori diversi, sviluppo tirato o trattenuto, sviluppo incrociato, viraggi. Se vuoi, le fotografie si vedono solo a rullino finito, come una volta.

LA MECCANICA
Leva di carica, contapose, rumore dell'otturatore e del motore, vibrazioni sotto le dita.

I PROVINI
Ogni rullino resta in archivio come foglio di provini a contatto.

Nessun account, nessuna pubblicità: le fotografie restano sul telefono.

Le rese sono ricostruzioni fatte a occhio, un omaggio alla fotografia chimica e non una misura di laboratorio.

I nomi di fotocamere, ottiche, pellicole e prodotti chimici sono marchi dei rispettivi proprietari e sono usati soltanto per indicare l'attrezzatura che l'app imita. Rullino Fotografico è un progetto indipendente, non affiliato a quei produttori, né approvato o sponsorizzato da loro.

## English

**Subtitle** (28): `Analog film camera simulator`

**Keywords** (99): `35mm,retro,vintage,grain,slr,rangefinder,instant,darkroom,lens,filter,develop,roll,photo,disposable`

**Description**

Not a filter: a camera bag.

Pick a camera body, mount a lens, load a roll, screw a filter on the front. Shoot, wind on, and when the roll is finished decide how to develop it.

More than 150 cameras, more than 300 lenses and almost 100 colour, black-and-white and slide films. Each camera has the exposure modes it really had. A darkroom with different developers, push and pull, cross-processing and toning. Wind lever, frame counter, shutter sounds. Every roll is kept as a contact sheet.

No account, no ads: your photographs stay on your phone.

The looks are hand-tuned reconstructions, a tribute to chemical photography rather than a laboratory measurement.

Camera, lens, film and chemistry names are trademarks of their respective owners and are used only to identify the equipment the app imitates. Rullino Fotografico is an independent project, not affiliated with, endorsed or sponsored by those manufacturers.

## Note per la revisione (App Review)

Rullino Fotografico is a film photography simulator. It needs the camera to take photographs and, only when the user asks, permission to add the developed photographs to the photo library. It has no account, no network calls, no purchases and no tracking.

The app lists historical cameras, lenses and films by their real names. The names are used nominatively, only to identify which equipment each simulation imitates. The app contains no manufacturer logos, artwork or product photographs: every camera is drawn with generic controls and the brand is shown as plain text in the app's own typeface. A trademark notice is always available in the app under Corredo > Note > Marchi, and is repeated in the description. The app is not affiliated with, endorsed or sponsored by any of those manufacturers, and no brand name is used in the app name, subtitle or keywords.

## Build caricate

Il numero di build si passa al comando di archivio (`CURRENT_PROJECT_VERSION=N`), senza toccare il progetto.

| Build | Che cosa cambia |
|---|---|
| 1.0 (1) | Prima build su TestFlight. |
| 1.0 (2) | Leva di carica e rotella rifatte (seguono il dito, basta un tocco), scatto che non può più restare bloccato, copia in Foto completa, rullino ricordato al riavvio, usa e getta con la loro pellicola e 27 pose, datario spento di fabbrica. |

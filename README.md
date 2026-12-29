# Rullino Fotografico

Una fotocamera a pellicola per iPhone. Non si sceglie un filtro: si prepara un corredo — corpo macchina, ottica, pellicola, filtri davanti alla lente — si decide come sviluppare, si scatta e si carica.

<p>
  <img src="docs/reflex.jpg" width="24%" alt="Una reflex manuale con il mirino, le ghiere e il dorso">
  <img src="docs/istantanea.jpg" width="24%" alt="Una istantanea">
  <img src="docs/corredo.jpg" width="24%" alt="Il catalogo delle macchine">
  <img src="docs/provini.jpg" width="24%" alt="I provini a contatto">
</p>

## Che cosa c'è dentro

- **Il corredo**: 155 macchine (reflex, telemetro, compatte, mezzo formato, biottiche, medio e grande formato, istantanee, usa e getta, giocattolo), 328 ottiche su 39 innesti, 96 pellicole, 36 filtri da avvitare, 18 rivelatori.
- **L'esposizione di ogni macchina**: manuale, priorità di diaframma, priorità di tempi o programma, secondo quello che la macchina vera sapeva fare. Esposimetro ad ago, a LED o a cristalli liquidi.
- **La camera oscura**: rivelatore, tiraggio in più o in meno, sviluppo incrociato, salto della sbianca, viraggi. Se vuoi, le fotografie si vedono solo a rullino finito.
- **La meccanica**: leva di carica, rotella, châssis per le lastre, contapose, rumori di otturatore e motore, vibrazioni. Le macchine col motore avanzano da sole, le usa e getta hanno la loro pellicola e 27 pose.
- **I provini**: ogni rullino resta in archivio come foglio di provini a contatto.

## Com'è fatta

App nativa: SwiftUI per l'interfaccia, AVFoundation per la ripresa, Metal per il motore che ricostruisce la resa di ottica, pellicola e sviluppo. Nessuna dipendenza esterna, nessun dato lascia il telefono.

| Cartella | Contenuto |
| --- | --- |
| `App/Core/Engine` | Il motore: curve della pellicola, grana, alone, resa dell'ottica, shader Metal |
| `App/Core/Catalog` | Il catalogo in codice: pellicole, filtri, rivelatori, formati |
| `App/Core/Resources` | Macchine, ottiche e innesti (JSON) |
| `App/Core/Sound` | I rumori della meccanica, sintetizzati |
| `App/Camera` | Fotocamera del telefono e mirino |
| `App/Model` | Stato dell'app, archivio dei rullini, camera oscura |
| `App/UI` | Schermata di ripresa, corredo, provini |
| `Tools/render` | Lo stesso motore da riga di comando, per provare una resa su un file |

## Compilare

Serve Xcode con l'SDK di iOS 17 o successivo.

```sh
open Rullino.xcodeproj          # scegli il tuo team in Signing & Capabilities, poi Run su un iPhone
swift build                     # solo il motore e gli strumenti, su Mac
swift run rullino-render --in foto.jpg --out provino.png --films id,id
```

La build di prova per Mac (Catalyst, configurazione Debug) sa fotografare da sola le proprie schermate: basta avviarla con `RULLINO_SNAPSHOTS=<cartella>` e `RULLINO_DEMO_IMAGE=<immagine>`.

La stessa build sa anche provarsi da sola: avviata con `RULLINO_SELFTEST=<file>` e `RULLINO_DEMO_IMAGE=<immagine>` passa in rassegna tutto il catalogo (ogni fotocamera con ogni sua ottica, ogni pellicola con i suoi sviluppi, ogni filtro, ogni modo di esposizione), scatta una fotografia vera con ogni macchina, finisce un rullino e scrive nel file che cosa non torna.

## Quello che non è

Le rese sono ricostruzioni tarate a mano, non misure di laboratorio; i tempi di sviluppo sono indicativi. La profondità di campo resta quella del telefono, i tempi lenti non danno il mosso, non c'è il flash. Lo sviluppo si sceglie prima di scattare e vale posa per posa: il negativo non viene conservato, quindi una fotografia non si può ristampare in un altro modo. Anche i rumori sono ricostruiti, non registrati dalle macchine vere.

## Marchi e immagini

I nomi di macchine, ottiche, pellicole e prodotti chimici appartengono ai rispettivi proprietari e sono usati solo per indicare che cosa si vuole imitare. Rullino Fotografico non è affiliata ad alcuno di questi marchi né approvata da loro.

Le immagini di prova in `Tools/samples` vengono dalla Kodak Lossless True Color Image Suite (`kodim*.png`, rilasciate da Kodak per uso libero) e dalla raccolta di scikit-image (`astronaut.png`, NASA, pubblico dominio; `coffee.png`, CC0).

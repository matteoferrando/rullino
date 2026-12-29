# Rullino Fotografico

Una fotocamera a pellicola per iPhone. Non si sceglie un filtro: si prepara un corredo — corpo macchina, ottica, pellicola, filtri davanti alla lente — si scatta, si carica, e a rullino finito si decide come svilupparlo.

Gratuita, tutta e per sempre: niente acquisti, niente abbonamenti, niente pubblicità, niente raccolta di dati. In italiano e in inglese.

<p>
  <img src="docs/reflex.jpg" width="24%" alt="Una reflex manuale con il mirino, le ghiere e il dorso">
  <img src="docs/istantanea.jpg" width="24%" alt="Una istantanea">
  <img src="docs/corredo.jpg" width="24%" alt="I corredi già pronti">
  <img src="docs/provini.jpg" width="24%" alt="I provini a contatto">
</p>

## Che cosa c'è dentro

- **Il corredo**: 155 macchine (reflex, telemetro, compatte, mezzo formato, biottiche, medio e grande formato, istantanee, usa e getta, giocattolo), 328 ottiche su 39 innesti, 96 pellicole, 36 filtri da avvitare, 18 rivelatori.
- **L'esposizione di ogni macchina**: manuale, priorità di diaframma, priorità di tempi o programma, secondo quello che la macchina vera sapeva fare. Esposimetro ad ago, a LED o a cristalli liquidi.
- **I corredi**: otto già pronti per cominciare (reportage, strada, vacanze, ritratto, paesaggio, istantanea, notte, festa) e quelli che ti salvi tu, con macchina, ottica, pellicola, filtri e sviluppo.
- **Il negativo**: ogni posa resta in archivio com'è uscita dall'ottica. Il rullino si può sviluppare tutto insieme alla fine, scegliendo allora il bagno, e una fotografia si può ristampare con un'altra carta, un altro viraggio, più chiara o più scura.
- **La camera oscura**: rivelatore, tiraggio in più o in meno, sviluppo incrociato, salto della sbianca, gradazione della carta, viraggi.
- **Il laboratorio**, se lo vuoi: il rullino finito torna dopo dieci minuti, un'ora o la mattina dopo, con un avviso. Spento, le fotografie le hai subito.
- **Lo scatto**: flash sulle macchine che l'avevano (col loro tempo di sincro), autoscatto, doppia esposizione, posa B e tempi lunghi con il mosso vero. Si scatta anche con i tasti del volume.
- **Lo sfocato**: lo sfondo si sfoca quanto lo sfocherebbe quell'ottica a quel diaframma su quel formato.
- **La meccanica**: leva di carica, rotella, châssis per le lastre, contapose, rumori di otturatore e motore, vibrazioni. Le macchine col motore avanzano da sole, le usa e getta hanno la loro pellicola e 27 pose.
- **I provini**: ogni rullino resta in archivio come foglio di provini a contatto, che si può condividere come immagine; ogni fotografia si può mandare anche con la scheda dei dati di scatto.
- **La copia su iCloud**: fotografie, negativi e archivio vengono copiati nella cartella dell'app sul tuo iCloud Drive. La copia nella libreria Foto resta spenta finché non la accendi.
- **I nomi**: quelli veri, oppure «nomi descrittivi» senza marche (Reflex 1982 B, Negativo colore 400 A), oppure quelli che dai tu tenendo premuto su una scheda.

## Com'è fatta

App nativa: SwiftUI per l'interfaccia, AVFoundation per la ripresa, Metal per il motore che ricostruisce la resa di ottica, pellicola e sviluppo, Vision per riconoscere il soggetto. Nessuna dipendenza esterna, nessun server: i dati restano sul telefono e, se lo vuoi, nel tuo iCloud.

| Cartella | Contenuto |
| --- | --- |
| `App/Core/Engine` | Il motore: curve della pellicola, grana, alone, resa dell'ottica, shader Metal |
| `App/Core/Catalog` | Il catalogo in codice: pellicole, filtri, rivelatori, formati |
| `App/Core/Resources` | Macchine, ottiche e innesti (JSON) |
| `App/Core/Sound` | I rumori della meccanica, sintetizzati |
| `App/Camera` | Fotocamera del telefono e mirino |
| `App/Model` | Stato dell'app, archivio dei rullini e dei negativi, camera oscura, corredi, copia su iCloud |
| `App/UI` | Schermata di ripresa, corredo, provini |
| `App/Support` | Lingua (`en.json`), nomi, laboratorio, autotest, schermate |
| `Tools/render` | Lo stesso motore da riga di comando, per provare una resa su un file |

## Compilare

Serve Xcode con l'SDK di iOS 17 o successivo.

```sh
open Rullino.xcodeproj          # scegli il tuo team in Signing & Capabilities, poi Run su un iPhone
swift build                     # solo il motore e gli strumenti, su Mac
swift run rullino-render --in foto.jpg --out provino.png --films id,id
```

La build di prova per Mac (Catalyst, configurazione Debug) sa fotografare da sola le proprie schermate: basta avviarla con `RULLINO_SNAPSHOTS=<cartella>` e `RULLINO_DEMO_IMAGE=<immagine>`.

La stessa build sa anche provarsi da sola: avviata con `RULLINO_SELFTEST=<file>` e `RULLINO_DEMO_IMAGE=<immagine>` passa in rassegna tutto il catalogo (ogni fotocamera con ogni sua ottica, ogni pellicola con i suoi sviluppi, ogni filtro, ogni modo di esposizione), scatta una fotografia vera con ogni macchina, finisce e sviluppa un rullino, ristampa, prova i corredi e i nomi, e scrive nel file che cosa non torna.

Altre variabili della build di prova: `RULLINO_LANG=en` per l'inglese (alla fine elenca anche le scritte rimaste senza traduzione), `RULLINO_NEUTRAL=1` per i nomi descrittivi, `RULLINO_SNAPSHOT_SIZE=375x667` per un telefono piccolo.

L'impostazione di compilazione `RULLINO_NOMI_NEUTRI=YES` produce un'app che non mostra nessuna marca, in nessun punto.

La copia su iCloud chiede il contenitore `iCloud.app.rullino.pellicola`: compilando con un altro identificativo va cambiato in `Support/Rullino.entitlements` e in `Support/Info.plist`.

## Quello che non è

Le rese sono ricostruzioni tarate a mano, non misure di laboratorio; i tempi di sviluppo sono indicativi. Lo sfocato dello sfondo si ricostruisce riconoscendo il soggetto, non misurando le distanze: ogni tanto sbaglia un bordo. Il mosso c'è solo dal secondo in su e in posa B. Il flash è quello del telefono, e solo sulle macchine che ne avevano uno. Il «negativo» è la posa com'è uscita dall'ottica, prima dello sviluppo: non un file grezzo del sensore. Anche i rumori sono ricostruiti, non registrati dalle macchine vere.

## Marchi e immagini

I nomi di macchine, ottiche, pellicole e prodotti chimici appartengono ai rispettivi proprietari e sono usati solo per indicare che cosa si vuole imitare. Rullino Fotografico non è affiliata ad alcuno di questi marchi né approvata da loro.

Le immagini di prova in `Tools/samples` vengono dalla Kodak Lossless True Color Image Suite (`kodim*.png`, rilasciate da Kodak per uso libero) e dalla raccolta di scikit-image (`astronaut.png`, NASA, pubblico dominio; `coffee.png`, CC0).

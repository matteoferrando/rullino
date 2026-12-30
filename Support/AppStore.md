# Scheda App Store

Testi pronti da incollare in App Store Connect. Regola fissa: **nessun nome di marca** in nome, sottotitolo e parole chiave; i nomi veri compaiono solo dentro l'app, dove servono a dire che cosa si imita.

## Identità

| Campo | Valore |
| --- | --- |
| Nome | Rullino Fotografico |
| Bundle ID | app.rullino.pellicola |
| SKU | rullino |
| Lingua principale | Italiano (seconda lingua: inglese) |
| Prezzo | Gratis, in tutti i paesi. Nessun acquisto in-app, nessun abbonamento, nessuna pubblicità: per sempre |
| Categoria | Foto e video |
| Nome sotto l'icona | Rullino |
| URL dell'informativa sulla privacy | https://rullino.matteoferrando.com/privacy (in inglese `/en/privacy`) |
| URL di supporto | https://rullino.matteoferrando.com/assistenza (in inglese `/en/support`) |

## Risposte ai questionari

- **Privacy dell'app**: «Dati non raccolti». L'app non ha server, account, pubblicità né analisi. La copia su iCloud va nel contenitore privato dell'utente, che lo sviluppatore non può leggere: per Apple non è «raccolta».
- **Crittografia**: nessuna crittografia non esente (già dichiarato nell'app).
- **Classificazione per età**: nessun contenuto sensibile, quindi la fascia più bassa.
- **Contenuti di terzi**: sì, riferimenti a prodotti di terzi, usati solo come testo per identificare l'attrezzatura imitata (vedi le note per la revisione).
- **Acquisti in-app**: nessuno.

## Da fare a mano

- Schermate per lo Store: pronte, dieci per lingua in due misure, **senza marche**. Vedi `Support/Scheda/schermate.md`.
- Prezzo e disponibilità: Gratis, tutti i paesi.
- iCloud: il contenitore `iCloud.app.rullino.pellicola` lo crea Xcode da solo alla prima archiviazione con firma automatica.
- Dati di contatto per la revisione (nome, telefono, email): sono tuoi, non stanno in questo file.
- Riga del copyright.

## Italiano

**Sottotitolo** (28): `Fotocamera analogica vintage`

**Parole chiave** (95): `pellicola,reflex,telemetro,istantanea,35mm,grana,retro,filtri,sviluppo,provini,bianco,nero,foto`

**Descrizione**

Non è un filtro: è un corredo.

Scegli il corpo macchina, monta l'ottica, carica la pellicola, avvita un filtro davanti alla lente. Poi scatta, carica, e a rullino finito decidi come svilupparlo.

GRATIS, PER SEMPRE
Nessun acquisto, nessun abbonamento, nessuna pubblicità, nessun account.

IL CORREDO
Più di 150 macchine tra reflex, telemetro, compatte, mezzo formato, biottiche, medio e grande formato, istantanee e usa e getta. Più di 300 ottiche, quasi 100 pellicole a colori, in bianco e nero e per diapositive.

L'ESPOSIZIONE
Ogni macchina ha i modi che aveva davvero: tutta manuale, priorità di diaframma, priorità di tempi, programma. Esposimetro ad ago, a LED o a cristalli liquidi.

I CORREDI
Otto corredi già pronti per cominciare, dal reportage in bianco e nero all'istantanea, e quelli che ti salvi tu.

IL NEGATIVO E LA CAMERA OSCURA
Ogni posa resta in archivio come negativo. Sviluppi il rullino tutto insieme alla fine: rivelatori diversi, sviluppo tirato o trattenuto, sviluppo incrociato. Poi ristampi quando vuoi, con un'altra carta, un altro viraggio, più chiaro o più scuro.

IL LABORATORIO
Se vuoi l'attesa vera, il rullino torna dopo dieci minuti, un'ora o la mattina dopo. Se non la vuoi, la spegni e le fotografie le hai subito.

LO SCATTO
Flash, autoscatto, doppia esposizione, posa B. Lo sfondo si sfoca quanto lo sfocherebbe quell'ottica a quel diaframma.

LA MECCANICA
Leva di carica, contapose, rumore dell'otturatore e del motore, vibrazioni sotto le dita.

I PROVINI
Ogni rullino resta in archivio come foglio di provini a contatto, da condividere intero o una fotografia alla volta, anche con i dati di scatto.

Le fotografie restano sul telefono e, se lo vuoi, in copia sul tuo iCloud.

Le rese sono ricostruzioni fatte a occhio, un omaggio alla fotografia chimica e non una misura di laboratorio.

I nomi di fotocamere, ottiche, pellicole e prodotti chimici sono marchi dei rispettivi proprietari e sono usati soltanto per indicare l'attrezzatura che l'app imita. Rullino Fotografico è un progetto indipendente, non affiliato a quei produttori, né approvato o sponsorizzato da loro.

## English

**Subtitle** (28): `Analog film camera simulator`

**Keywords** (99): `35mm,retro,vintage,grain,slr,rangefinder,instant,darkroom,lens,filter,develop,roll,photo,disposable`

**Description**

Not a filter: a camera bag.

Pick a camera body, mount a lens, load a roll, screw a filter on the front. Shoot, wind on, and when the roll is finished decide how to develop it.

FREE, FOREVER
No purchases, no subscriptions, no ads, no account.

THE GEAR
More than 150 cameras, more than 300 lenses and almost 100 colour, black-and-white and slide films. Each camera has the exposure modes it really had. Eight ready-made kits to start from, and the ones you save yourself.

THE NEGATIVE AND THE DARKROOM
Every frame is kept as a negative. Develop the whole roll at the end: different developers, push and pull, cross-processing. Then reprint whenever you like, on another paper grade, with another toning, lighter or darker.

THE LAB
If you want the real wait, the roll comes back after ten minutes, an hour or the next morning. If you don't, switch it off and get your photographs right away.

THE SHOT
Flash, self-timer, double exposure, bulb. The background blurs as much as that lens would blur it at that aperture.

Wind lever, frame counter, shutter sounds. Every roll is kept as a contact sheet you can share, whole or one photograph at a time, with its shooting data.

Your photographs stay on your phone and, if you like, in a copy on your own iCloud.

The looks are hand-tuned reconstructions, a tribute to chemical photography rather than a laboratory measurement.

Camera, lens, film and chemistry names are trademarks of their respective owners and are used only to identify the equipment the app imitates. Rullino Fotografico is an independent project, not affiliated with, endorsed or sponsored by those manufacturers.

## Note per la revisione (App Review)

Rullino Fotografico is a film photography simulator. It is free, with no purchases, subscriptions, ads, account or tracking.

Permissions. Camera: to take photographs. Photo library (add only): only when the user asks to save a developed photograph. Notifications: only if the user turns on the optional "lab wait", to say that a roll is ready; they are local notifications. iCloud: the app copies the user's photographs to its own folder in the user's iCloud Drive as a backup; it can be switched off in Gear > Notes > Archive. The app has no server of its own.

Lock Screen. The app includes a Locked Camera Capture extension and a control (iOS 18 and later). Add the "Rullino" control to the Lock Screen, to Control Center or to the Action button, or choose Rullino in the Camera Control settings: it opens the same camera screen with the kit last used in the app. On the Lock Screen only the camera is available; the photographs stay undeveloped in the session folder and the app collects and develops them the next time it is opened. Nothing of the user's library is shown while the phone is locked.

Depth. On iPhones with LiDAR the app reads the depth map delivered with the photo, only to compute background blur on the device; it is not stored.

How to try it. On first launch choose any ready-made kit, tap the red button to shoot and drag the wind lever (or tap it) to advance. Tap the contact-sheet icon at the bottom left to see the photographs. In Gear > Notes > Develop you can switch off "Develop only when the roll is finished" and "Lab wait" to see every photograph at once.

Names of equipment. The app lists historical cameras, lenses and films by their real names. The names are plain text, used only to identify which equipment each simulation refers to. The app contains no manufacturer logos, artwork, packaging colours or product photographs: every camera is drawn with generic controls, and film labels use the app's own palette by film type. A trademark notice is always available in the app under Gear > Notes > Trademarks and is repeated in the description. The app is not affiliated with, endorsed or sponsored by any of those manufacturers, and no brand name is used in the app name, subtitle, keywords or screenshots.

The app can also show all its gear without any brand (Gear > Notes > Names > "Descriptive names"), and users can give their own names to the pieces of their gear by pressing and holding a card; the app supplies no list of names. If any specific name is a concern, please tell us which one and we will remove it.

## Build caricate

Il numero di build si passa al comando di archivio (`CURRENT_PROJECT_VERSION=N`), senza toccare il progetto.

| Build | Che cosa cambia |
|---|---|
| 1.0 (1) | Prima build su TestFlight. |
| 1.0 (2) | Leva di carica e rotella rifatte (seguono il dito, basta un tocco), scatto che non può più restare bloccato, copia in Foto completa, rullino ricordato al riavvio, usa e getta con la loro pellicola e 27 pose, datario spento di fabbrica. |
| 1.0 (3) | Negativi conservati, sviluppo a rullino finito, ristampa, attesa del laboratorio (si spegne), flash, autoscatto, doppia esposizione, posa B, tasti del volume, sfocato dell'ottica, corredi pronti e personali, condivisione di provini e schede, copia su iCloud (copia in Foto spenta di fabbrica), inglese, nomi descrittivi e nomi a scelta, etichette con i colori dell'app. |
| 1.0 (4) | Lampeggiatore a slitta sulle macchine senza flash incorporato (col tempo di sincro di ciascuna), sfocato dalle distanze misurate col LiDAR, macchina sulla schermata di blocco, nel Centro di Controllo, sul tasto Azione e sul Controllo fotocamera (due estensioni nuove, iOS 18), spiegazione nelle Note. |
| 1.0 (5) | Ottiche e zoom del telefono: ogni ottica chiede alla fotocamera lo zoom vero fino al fotogramma (mirino nitido, fotografia dal sensore e non da un ritaglio), campo letto dal formato in uso e dalla calibrazione dei fotogrammi, un 24 mm resta sull'obiettivo principale e un 100 mm va sul tele; sulle schede delle ottiche c'è lo zoom del telefono corrispondente. Note › Diagnostica: rapporto tecnico che resta sul telefono e si manda solo a mano. Il mirino rallenta quando il telefono scalda. Catalogo tutto in JSON con controllo di coerenza e test. |
| 1.0 (6) | Ottiche zoom e compatte zoom: 28 zoom veri nel catalogo (ghiera della focale sul barilotto, a scatti sulle ottiche a tre focali) e sei compatte zoom col bilanciere W/T; il telefono segue la focale scelta, la luminosità cambia lungo la corsa come sull'ottica vera, e ogni fotografia ricorda la focale a cui è stata scattata. Nel Corredo gli zoom hanno il loro gruppo. |
| 1.0 (7) | Fuoco a mano (nelle Note, spento di fabbrica): ghiera delle distanze sulle macchine senza autofocus, stigmometro e microprismi nelle reflex, doppia immagine nelle telemetro, vetro smerigliato su pozzetti e banchi ottici; l'errore di fuoco finisce sulla fotografia |
| 1.0 (8) | Tempi veri e latitudine di posa (nelle Note, spenti di fabbrica): il telefono espone per il tempo scelto sulla ghiera; lo scatto arriva alla pellicola con la luce vera delle alte luci e il negativo la conserva. Date nella lingua dell'app. Provati solo sul Mac: sul telefono vanno ancora verificati. |
| 1.0 (9) | Flash, autoscatto e doppia esposizione ridisegnati come pezzi del corpo: slitta col lampeggiatore, levetta sul quadrante, cursore. Bersagli più grandi per il dito. |
| 1.0 (10) | Macchina in orizzontale: girando il telefono i comandi si ridispongono attorno al mirino largo (calotta e accessori su un fianco, carica, scatto e pellicola sull'altro), stigmometro e pozzetto seguono la macchina. Interruttore nelle Note, acceso di fabbrica. Provata sul Mac; tocco e mirino dal vivo a telefono girato da provare sul telefono. |
| 1.0 (11) | Ghiere sul Controllo fotocamera (iPhone col tasto, iOS 18): sfiorando il tasto si girano diaframma, tempi, correzione, focale e distanza, le stesse ghiere della macchina a schermo, nei due sensi. Interruttore nelle Note, acceso di fabbrica. Provata sul Mac nella logica; il tasto vero è da provare sul telefono. |
| 1.0 (12) | Banco di ristampa: pagina intera col provino che si aggiorna, foglio e ingrandimento (la grana cresce ingrandendo), ritaglio col marginatore, mascherature e bruciature col dito. Provini: matita rossa (segno e appunto per posa, filtro delle sole segnate), taglio segnato sul provino. Visore: stampa sul piano con l'etichetta, diapositive nel telaietto sul piano luminoso, lentino tenendo il dito fermo. Da condividere: scheda in piedi, scheda col bordo della pellicola, diapositiva nel telaietto, dittico del mezzo formato. Provata sul Mac; dito sul provino, due dita per ingrandire, lentino e tastiera dell'appunto sono da provare sul telefono. |
| 1.0 (13) | Catalogo illustrato: ogni macchina ha la sua sagoma, disegnata a partire dai dati (diciassette forme, niente loghi); pellicole, ottiche e filtri mostrano un campione stampato dal motore su una tavola di prova disegnata in codice; toccandolo si apre il foglio di prova, con due particolari ingranditi e il confronto tenendo premuto; in camera oscura il provino della scheda resta in vista accanto a quello di norma. Provato sul Mac: sul telefono restano da provare il «tieni premuto» e lo scorrimento delle liste, ora che le righe non sono più pulsanti. |
| 1.0 (14) | I gesti della pellicola: cambiando rullino si vede riavvolgere e caricare (135, 120, cartuccia, pacco di istantanee, chassis), chiedendo lo sviluppo la tank o la busta del laboratorio; figure da libretto, un tocco le salta, si spengono dalle Note e con Riduci movimento non compaiono. I rumori della propria macchina: scatto e carica da un file audio, uno per macchina, restano sul telefono. Icona con le varianti scura e colorata. Autotest: 54.678 controlli, 0 difetti. Non provati su un telefono: tempi e suoni delle figure, la scelta del file audio e l'ascolto delle registrazioni. |
| 1.0 (15) | Il contapose fuori dall'app: widget per Home e schermata di blocco con la calotta e l'etichetta della macchina in mano; il tagliando del laboratorio come attività in corso sulla schermata di blocco |
| 1.0 (16) | Usabilità: nelle Note ogni interruttore ha due righe e un «come funziona» a richiesta, un indice porta alle sezioni, «Fuori dall'app» spiega a voci comando, widget e tagliando; gli avvisi restano il tempo di leggerli; sul banco di ristampa gli attrezzi si chiamano «schiarisci», «scurisci», «gomma»; il visore dice le prime volte del lentino; l'equivalente 35mm scritto per esteso; scelte più chiare a rullino finito. Autotest: 57.160 controlli, 0 difetti |
| 1.0 (17) | Accessibilità: zone di tocco di almeno 44 punti sui pulsanti piccoli, più contrasto sulle scritte chiare, testi da leggere che seguono «Testo più grande» fino a un terzo in più |
| 1.0 (18) | Fuoco a mano rifatto: ghiera delle distanze continua con la scala della profondità di campo, telemetro vero col sensore delle distanze (LiDAR) dove c'è, scala della lente che si tara da sé (l'infinito non sta a fine corsa), scarto continuo con la sua incertezza, fuoco che resta a chi ricompone, autofocus del telefono al centro e non sui volti, stigmometro e telemetro più leggibili |
| 1.1 (19) | Il numero di versione passa a 1.1: è quello con cui l'app va sullo Store (le 1.0 restano prove su TestFlight). Sui provini, nel visore e nelle schede da condividere la diluizione dello sviluppo ora è tradotta anche in inglese |
| 1.1 (20) | Riviste una per una le figure accanto alle impostazioni. Il filtro seppia è un vetro bruno che scalda davvero tutta la scena (e dice che sul bianco e nero non colora); i disegni dei vetri hanno colore e densità veri: R72 quasi nero, digradanti scuri in alto, cross screen con le loro incisioni, diffusori lattiginosi, vaselina sul bordo. I raggi dei cross screen nascono solo dalle luci vere. Una pellicola infrarossa senza filtro è quasi una pancromatica e l'effetto cresce con giallo, arancio e rosso; l'R72 su una pellicola normale lascia il fotogramma quasi nero. Nei filtri una riga avverte quando un gruppo è nato per l'altro tipo di pellicola. Tavola di prova ritoccata, tavole dello Store rifatte. Autotest: 58.258 controlli, 0 difetti. È la prima caricata senza l'opzione «solo test interni» (`testFlightInternalTestingOnly`, tolta da `Support/ExportOptions.plist`): le build fino alla 19 l'avevano e per questo in App Store Connect non si possono scegliere per lo Store |

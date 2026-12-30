# Questionari e dichiarazioni

Le risposte da dare su App Store Connect, con il motivo di ognuna. Le voci sono quelle che Apple elenca oggi (lette il 29 dicembre 2026).

## Categoria

| Campo | Risposta |
| --- | --- |
| Primaria | **Foto e video** (Photo & Video) |
| Secondaria | facoltativa. Consiglio **Intrattenimento**: l'app è anche un gioco di gesti (caricare, aspettare il laboratorio), e una seconda categoria la fa comparire in un elenco in più. Si può lasciare vuota senza danno. |

Non scegliere la categoria Bambini e non segnare «Made for Kids»: l'app non è fatta per loro, anche se non contiene niente che li riguardi.

## Classificazione per età

Tutte le voci del questionario hanno risposta **No** o **Nessuno**. Il risultato atteso è **4+**, la fascia più bassa (le fasce di oggi sono 4+, 9+, 13+, 16+, 18+).

| Gruppo | Voce | Risposta | Perché |
| --- | --- | --- | --- |
| Controlli nell'app | Controlli parentali | No | non ce ne sono |
| | Verifica dell'età | No | non ce n'è |
| Capacità | Accesso libero al web | No | l'app non apre pagine web al suo interno |
| | Contenuti generati dagli utenti | No | le fotografie non vengono distribuite dall'app: escono solo dal foglio di condivisione del telefono, verso dove decide chi le ha fatte |
| | Social media | No | |
| | Messaggi e chat | No | |
| | Posizione condivisa | No | l'app non usa la posizione |
| | Pubblicità | No | |
| Temi maturi | Volgarità o umorismo crudo | Nessuno | |
| | Temi horror o di paura | Nessuno | |
| | Alcol, tabacco, droghe | Nessuno | |
| | Incontri e relazioni | Nessuno | |
| Medicina e benessere | Informazioni mediche o di cura | Nessuno | |
| | Salute e benessere | Nessuno | |
| Sessualità o nudo | tutte e tre le voci | Nessuno | |
| Violenza | tutte e quattro le voci, armi comprese | Nessuno | |
| Giochi di fortuna | Gioco d'azzardo, anche simulato | Nessuno | |
| | Gare | Nessuno | |
| | Scatole a sorpresa | Nessuno | |

## Privacy dell'app

Alla domanda «raccogliete dati da questa app?» la risposta è **No**. L'etichetta sulla pagina sarà **«Dati non raccolti»** (Data Not Collected).

Regge perché Apple definisce così la raccolta:

- «“Collect” refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time.»
- «Data that is processed only on device is not “collected” and does not need to be disclosed in your answers.»

Nell'app:

- fotografie, negativi, preferenze e diario tecnico restano sul telefono;
- la copia su iCloud va nel contenitore privato dell'utente, col suo account: chi ha fatto l'app non la può leggere, quindi non è un dato che «noi o i nostri partner» possiamo raggiungere;
- le distanze del LiDAR (allo scatto per lo sfocato; in diretta, col fuoco a mano acceso, per l'aiuto nel mirino) e il riconoscimento del soggetto si usano sul telefono e non si conservano;
- non ci sono server, account, pubblicità, strumenti di analisi né librerie di terzi;
- il rapporto di diagnostica lo manda, se vuole, l'utente, con il foglio di condivisione, a chi decide lui.

Se un giorno si aggiunge un servizio in rete (per esempio una raccolta di rapporti di diagnostica su un server), questa risposta va rifatta **prima** di pubblicare quella versione, e con lei `PRIVACY.md` e la pagina del sito.

| Campo | Valore |
| --- | --- |
| URL dell'informativa sulla privacy | vedi `it.md` e `en.md` |
| URL per le scelte sulla privacy (facoltativo) | lasciare vuoto: non c'è niente da scegliere o da cancellare su un server |

## Crittografia ed esportazione

L'app usa solo la crittografia del sistema operativo. Per Apple è il caso «Your app uses encryption limited to that within the Apple operating system», per cui «No documentation required in App Store Connect».

È già dichiarato nell'app (`ITSAppUsesNonExemptEncryption` a `NO` nell'Info.plist): App Store Connect non dovrebbe chiederlo a ogni build. Se lo chiede: «Nessuno degli algoritmi elencati».

## Diritti sui contenuti

`Support/AppStore.md` ha già deciso: **sì**, l'app contiene riferimenti a prodotti di terzi, usati solo come testo per dire quale attrezzatura si imita.

Una cosa da sapere prima di confermare. La domanda di Apple riguarda i contenuti di altri (testi, immagini, musica, video), e l'opzione «sì» fa dichiarare di avere i diritti necessari. L'app non contiene immagini, loghi, testi o suoni di terzi: contiene nomi, usati in modo descrittivo, che è l'uso per cui un permesso non serve. Si può sostenere tanto il «sì» (più prudente, già scelto) quanto il «no» (più aderente alla lettera della domanda). È una dichiarazione tua: leggi la formulazione che compare e, nel dubbio, tieni il «sì» e lascia che le note per la revisione spieghino il resto.

## Stato di commerciante per l'Unione europea (DSA)

Va dichiarato una volta per l'account: in App Store Connect, **Business › Accordi › Conformità › Digital Services Act**. Se non è ancora stato fatto, App Store Connect lo chiede al primo invio di un'app nuova: meglio arrivarci con la risposta pronta.

- **«Non è un account di commerciante»**: non si inserisce nessun recapito. Chi guarda la pagina dell'app in Europa viene avvisato che i diritti che vengono dalle leggi a tutela dei consumatori non si applicano ai contratti con questo sviluppatore.
- **«È un account di commerciante»**: Apple verifica e **pubblica sulla pagina dell'app** indirizzo (o casella postale), telefono ed email. Per chi è iscritto come persona fisica sono i suoi.

Apple non decide al posto tuo. Tra i criteri che elenca: se l'app produce ricavi, se fai pubblicità o promozione verso i consumatori, se hai una partita IVA, se sviluppi l'app nell'ambito del tuo mestiere. E scrive: «if you're a hobbyist and you developed your app with no intention of commercializing it, you may not be considered a trader».

Rullino Fotografico è gratuita, senza acquisti e senza pubblicità. Se la sviluppi fuori dalla tua attività professionale, la risposta coerente è **non commerciante**; se invece la leghi a una tua attività (uno studio, una partita IVA che la promuove), no. È una valutazione legale che spetta a te: nel dubbio, un parere prima di dichiarare.

## Prezzo e disponibilità

| Campo | Risposta |
| --- | --- |
| Prezzo | Gratis (0,00) |
| Paesi | tutti |
| Preordine | no |
| Acquisti in-app, abbonamenti | nessuno |
| Categoria fiscale | quella di fabbrica (App Store software): senza ricavi non cambia niente |
| Mac con chip Apple | **togliere la spunta, se c'è**: Apple offre le app per iPhone anche sul Mac App Store, a meno che la disponibilità non venga cambiata. L'app è fatta per stare in mano e per le fotocamere del telefono: su un Mac arriverebbero solo recensioni di chi non può usarla |
| Apple Vision Pro | togliere la spunta, se c'è, per lo stesso motivo |

## Dichiarazioni che non riguardano l'app

- **Dispositivo medico regolamentato**: Apple lo chiede alle app in Salute e fitness o Medicina, o che dichiarano informazioni mediche «frequenti». Non è il nostro caso; se la domanda compare, **No**.
- **Etichette di accessibilità** (Accessibility Nutrition Labels): oggi sono facoltative; Apple ha scritto che col tempo diventeranno obbligatorie. Consiglio di **non dichiararle adesso**. La verifica di accessibilità è stata fatta sul Mac (build 17): zone di tocco di almeno 44 punti sui pulsanti piccoli, contrasto delle scritte chiare, testi da leggere che seguono «Testo più grande» fino a un terzo in più, figure che spariscono con «Riduci movimento», etichette VoiceOver su comandi, ghiere e voci del catalogo. Ma due cose mancano per dichiarare: VoiceOver non è stato provato su un telefono vero, schermata per schermata; e «Testo più grande» vale per catalogo, Note, schede e avvisi, non per le incisioni della macchina, che restano della loro misura (Apple chiede che cresca tutto il testo). La prima che si potrà dichiarare, dopo una prova sul telefono, è «Riduci movimento».
- **Accordo di licenza**: quello standard di Apple.
- **Rilascio della versione**: consiglio «manuale», così la data la scegli tu dopo l'approvazione.

## Riga del copyright

Vedi `it.md`: anno e nome del titolare, senza ©.

## Recapiti per la revisione

Nome, cognome, telefono ed email di chi Apple può contattare. Sono tuoi e si inseriscono solo su App Store Connect: non stanno in nessun file del progetto, che è pubblico. Accesso di prova: non serve, l'app non ha account.

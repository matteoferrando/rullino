# Piano delle schermate

## Che cosa chiede Apple oggi

Letto sulla pagina «Screenshot specifications» il 29 dicembre 2026.

- Almeno una schermata, al massimo **10** per misura di schermo; formati `.jpeg`, `.jpg`, `.png`; **niente trasparenza**.
- Misura richiesta: «iPhone: At least one screenshot for iPhone with Dynamic Island (medium display)».
- «If your app's user interface is consistent across multiple device sizes and localizations, you only need to provide screenshots for the highest required resolution. App Store Connect automatically scales them down for smaller device sizes.»
- iPad: solo se l'app è anche per iPad. Rullino è solo per iPhone: niente.

| Schermo | Telefoni | Verticale, in pixel | Nota di Apple |
| --- | --- | --- | --- |
| Dynamic Island, grande | Air, 18/17/16 Pro Max, 16 Plus, 15 Pro Max, 15 Plus, 14 Pro Max | **1320 × 2868**, 1290 × 2796, 1260 × 2736 | se manca, si usano ridotte quelle del Face ID grande |
| Dynamic Island, medio | 18 Pro, 17 Pro, 17, 16 Pro, 16, 15 Pro, 15, 14 Pro | **1206 × 2622**, 1179 × 2556 | è la misura richiesta |
| Face ID, grande | | 1284 × 2778, 1242 × 2688 | richiesta se mancano quelle del Dynamic Island grande |
| Face ID, medio | | 1170 × 2532, 1125 × 2436, 1080 × 2340 | |
| iPhone Duo, schermo esterno | | 1398 × 2034 | vedi sotto |
| iPhone Duo, schermo interno | | 2007 × 2853 | vedi sotto |

Le note della tabella si rimandano l'una all'altra e non dicono tutte la stessa cosa della frase in cima. Per non dipendere da come le legge App Store Connect quel giorno, **si caricano due serie per lingua**:

1. **1320 × 2868** (Dynamic Island grande, i 6,9 pollici);
2. **1206 × 2622** (Dynamic Island medio, i 6,3 pollici: la misura richiesta).

Le proporzioni sono quasi uguali (0,4603 e 0,4600), quindi è la stessa tavola resa due volte: un comando in più, nessun lavoro in più. Tutte le altre misure le ricava App Store Connect.

**iPhone Duo.** Apple scrive: «Starting in April 2027, screenshots will be required for any app using the iOS 27.1 SDK or later», e che con quelle schermate la pagina mostra il distintivo «made for iPhone Duo». Oggi non servono. Serviranno quando l'app verrà compilata con quell'SDK: prima va provata l'interfaccia sullo schermo interno, che ha tutt'altra proporzione (0,70), e solo dopo si fanno le tavole. È un lavoro sull'app, non sulla scheda.

**Anteprime video.** Facoltative. Non sono in programma.

## Le dieci tavole

Ogni tavola è una schermata vera dell'app dentro la sagoma di un telefono, con sopra la didascalia: un titolo in carattere da manifesto e una riga a macchina, su carta o su nero, alternati. La linea guida 2.3.3 chiede schermate che mostrino l'app in uso e ammette il testo sovrapposto.

Nei risultati della ricerca si vedono le prime tre: per questo vengono prima lo scatto, le macchine e le pellicole. Dieci è il massimo che Apple accetta.

| N. | Schermata dell'app (giro › nome) | Fondo | Titolo | Riga sotto |
| --- | --- | --- | --- | --- |
| 1 | la macchina pronta allo scatto (`scheda-it` › `01-reflex-manuale`) | carta | Si scatta come a pellicola | Tempi, diaframmi, esposimetro, leva di carica. |
| 2 | Corredo › Macchine (`03-corredo-macchine`) | nero | Più di 150 macchine | Reflex, telemetro, biottiche, istantanee, usa e getta. |
| 3 | Corredo › Pellicole (`05-corredo-pellicole`) | carta | Quasi 100 pellicole | Negativo colore, diapositiva, bianco e nero. |
| 4 | Corredo › Ottiche (`04-corredo-ottiche`) | nero | L'ottica fa l'ottica | Inquadra e sfoca quanto la sua focale e il suo diaframma. |
| 5 | un'istantanea (`13-istantanea`) | carta | Ogni macchina è un'altra | Cambia il mirino, cambiano i comandi, cambia la resa. |
| 6 | i corredi pronti (`51-corredi`) | nero | Otto corredi già pronti | Macchina, ottica e pellicola scelte insieme. E i tuoi. |
| 7 | il fuoco a mano (`scheda-it-f` › `93-fuoco-reflex-profondita`) | carta | A fuoco a mano, se vuoi | Ghiera delle distanze, stigmometro, profondità di campo. |
| 8 | Corredo › Sviluppo (`07-sviluppo-colore`) | nero | Sviluppa come vuoi | Rivelatori, tiraggio, sviluppo incrociato. |
| 9 | i provini (`scheda-it-p` › `16-provini`) | carta | I provini a contatto | Ogni rullino resta in archivio, da segnare a matita rossa. |
| 10 | la ristampa (`scheda-it-p` › `18-ristampa`) | nero | Ristampa quando vuoi | Un'altra carta, un altro viraggio, mascherature, ritaglio. |

In inglese:

| N. | Title | Line below |
| --- | --- | --- |
| 1 | Shoot it like film | Speeds, apertures, light meter, wind lever. |
| 2 | Over 150 cameras | SLRs, rangefinders, instant, twin-lens, disposable. |
| 3 | Nearly 100 films | Color negative, slide, black and white. |
| 4 | The lens acts like the lens | It frames and blurs like its focal length and aperture. |
| 5 | Every camera is different | A new finder, new controls, a new look. |
| 6 | Eight kits, ready to go | Camera, lens and film chosen together. And your own. |
| 7 | Focus by hand | If you like: distance ring, split image, depth of field. |
| 8 | Develop your way | Developers, push and pull, cross-processing. |
| 9 | Contact sheets | Every roll stays in the archive, to mark in red pencil. |
| 10 | Reprint any time | Another paper, another toning, dodging, cropping. |

I titoli inglesi sono scelti anche per come vanno a capo: «Eight ready-made kits» e «Focus by hand, if you like» si spezzavano male.

### Che cosa non deve comparire

- **Marche.** Le schermate si fanno con i nomi descrittivi (giro con `NEUTRAL=1`). Prima di caricare, guardare ogni tavola ingrandita: nomi di macchine, ottiche e pellicole, la scritta sul bordo dei provini, le etichette dei rullini.
- **Prezzi.** Niente «gratis» nelle didascalie (linea guida 2.3.7).
- **Fotografie di cui non si è sicuri.** I giri usano come scena un'immagine di prova (il pappagallo, una delle immagini di prova Kodak che circolano da decenni come liberamente utilizzabili), la stessa in ogni schermata: è stato deciso di tenerla. Chi vuole togliersi ogni dubbio mette una fotografia sua: il giro la prende con `RULLINO_SCENA=/percorso/assoluto/foto.png` davanti al comando.

## Come si producono

Due passi. Il primo lo fa chi cura l'app, perché costruisce e avvia l'app nel simulatore; il secondo è un comando che non tocca l'app.

**1. Le schermate senza marche**, a 402 × 874 punti e densità tripla: escono da 1206 × 2622 pixel, più grandi del telefono dentro la tavola, quindi niente ingrandimenti. Tre giri per lingua: quello generale, quello dei provini da solo (così l'ultima fotografia è nitida e non resta quella sfocata apposta del giro del fuoco) e quello del fuoco a mano con la scena ritagliata, perché al centro del mirino ci sia il becco e non lo sfondo: lì lo stigmometro si vede.

```sh
Tools/prova giro scheda-it NEUTRAL=1 SIZE=402x874 SCALE=3 ONLY=reflex,corredo,macchine,nuovi
Tools/prova giro scheda-it-p NEUTRAL=1 SIZE=402x874 SCALE=3 ONLY=provini
sips -c 512 342 --cropOffset 0 269 Tools/samples/kodim23.png --out .build/scena-fuoco.png
RULLINO_SCENA="$PWD/.build/scena-fuoco.png" Tools/prova giro scheda-it-f NEUTRAL=1 SIZE=402x874 SCALE=3 ONLY=fuoco
```

Per l'inglese gli stessi tre, con `LANG=en` e i nomi `scheda-en`, `scheda-en-p`, `scheda-en-f`.

**2. Le tavole**, due misure per lingua:

```sh
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/it.html Support/Scheda/schermate/uscita/it-1320 1320 2868
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/it.html Support/Scheda/schermate/uscita/it-1206 1206 2622
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/en.html Support/Scheda/schermate/uscita/en-1320 1320 2868
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/en.html Support/Scheda/schermate/uscita/en-1206 1206 2622
```

Escono `01.png` … `10.png` in ogni cartella, in pixel esatti e senza trasparenza; lo strumento stampa la misura di ognuna e si ferma se manca un'immagine. Le didascalie si cambiano in `schermate/it.html` e `schermate/en.html`; l'aspetto in `schermate/tavole.css`. La cartella `uscita/` non entra nel repository: pesa 140 MB.

Con dieci tavole WebKit butta via le immagini già decodificate di quelle fuori vista, e qualche telefono usciva nero: ora lo strumento, arrivato su una tavola, ne decodifica di nuovo l'immagine prima di fotografarla. Dopo ogni serie conviene comunque guardare il peso dei file: una tavola nera pesa la metà delle altre.

Lo strumento usa WebKit e i caratteri del Mac (Futura, American Typewriter, DIN): le tavole escono con la stessa tipografia dell'app.

### Lo stato di oggi

Le quattro serie sono state rifatte il 30 dicembre 2026 dalla versione 1.1 (20), dopo la revisione dei campioni di resa (le tavole 3, 4 e 8 li mostrano), e stanno in `Support/Scheda/schermate/uscita/` sul Mac: 40 immagini, 10 per lingua e per misura, guardate una per una (nessuna marca, nessun prezzo, nessuna scritta tagliata, nessuna trasparenza, nessun telefono nero). Sono pronte da caricare. Un'anteprima a bassa definizione di tutte e dieci, per lingua, sta in `Support/Scheda/anteprima/`.

| Cartella | Dove si caricano in App Store Connect |
| --- | --- |
| `uscita/it-1320`, `uscita/en-1320` | Schermate › iPhone, schermo da 6,9" |
| `uscita/it-1206`, `uscita/en-1206` | Schermate › iPhone, schermo da 6,3" |

## L'alternativa

Schermate prese dal telefono, senza didascalia: con «Nomi descrittivi» acceso (Corredo › Note › Nomi), premendo insieme il tasto laterale e il volume su. Sono valide, ma dicono meno: chi scorre i risultati vede un'interfaccia e non sa che cosa sta guardando. Consiglio le tavole.

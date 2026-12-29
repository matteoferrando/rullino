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

## Le sette tavole

Ogni tavola è una schermata vera dell'app dentro la sagoma di un telefono, con sopra la didascalia: un titolo in carattere da manifesto e una riga a macchina, su carta o su nero, alternati. La linea guida 2.3.3 chiede schermate che mostrino l'app in uso e ammette il testo sovrapposto.

Nei risultati della ricerca si vedono le prime tre: per questo vengono prima lo scatto, le macchine e le pellicole.

| N. | Schermata dell'app (nome nel giro) | Fondo | Titolo | Riga sotto |
| --- | --- | --- | --- | --- |
| 1 | la macchina pronta allo scatto (`01-reflex-manuale`) | carta | Si scatta come a pellicola | Tempi, diaframmi, esposimetro, leva di carica. |
| 2 | Corredo › Macchine (`03-corredo-macchine`) | nero | Più di 150 macchine | Reflex, telemetro, biottiche, istantanee, usa e getta. |
| 3 | Corredo › Pellicole (`05-corredo-pellicole`) | carta | Quasi 100 pellicole | Negativo colore, diapositiva, bianco e nero. |
| 4 | Corredo › Ottiche (`04-corredo-ottiche`) | nero | L'ottica fa l'ottica | Inquadra e sfoca quanto la sua focale e il suo diaframma. |
| 5 | Corredo › Sviluppo (`07-sviluppo-colore`) | carta | Sviluppa come vuoi | Rivelatori, tiraggio, sviluppo incrociato. |
| 6 | i provini (`16-provini`) | nero | I provini a contatto | Ogni rullino resta in archivio, posa per posa. |
| 7 | la ristampa (`18-ristampa`) | carta | Ristampa quando vuoi | Il negativo resta: un'altra carta, un altro viraggio. |

In inglese:

| N. | Title | Line below |
| --- | --- | --- |
| 1 | Shoot it like film | Speeds, apertures, light meter, wind lever. |
| 2 | Over 150 cameras | SLRs, rangefinders, twin-lens, instant, disposable. |
| 3 | Nearly 100 films | Color negative, slide, black and white. |
| 4 | The lens acts like the lens | It frames and blurs like its focal length and aperture. |
| 5 | Develop your way | Developers, push and pull, cross-processing. |
| 6 | Contact sheets | Every roll stays in the archive, frame by frame. |
| 7 | Reprint any time | The negative stays: another paper, another toning. |

Restano tre posti liberi. Candidate, se si vuole arrivare a dieci: un'altra macchina molto diversa (`12-biottica` o `13-istantanea`: «Ogni macchina è un'altra macchina»), i corredi pronti (`50-primo-avvio-corredi`), uno zoom (`80`–`87`, quando quel lavoro è chiuso).

### Che cosa non deve comparire

- **Marche.** Le schermate si fanno con i nomi descrittivi (giro con `NEUTRAL=1`). Prima di caricare, guardare ogni tavola ingrandita: nomi di macchine, ottiche e pellicole, la scritta sul bordo dei provini, le etichette dei rullini.
- **Prezzi.** Niente «gratis» nelle didascalie (linea guida 2.3.7).
- **Fotografie di cui non si è sicuri.** I giri usano come scena un'immagine di prova (il pappagallo), la stessa in ogni schermata. Per la scheda ci vogliono fotografie tue, e diverse da una tavola all'altra: sono la prima cosa che si guarda, ed è certo che siano tue. Serve che il giro accetti una scena a scelta: è una richiesta per chi cura l'app.

Due cose viste nei giri senza marche, da far sapere a chi cura l'app: nelle schede delle pellicole resta la sigla del trattamento a colori, che nasce come nome di un prodotto; e nel giro in inglese le date dei provini escono in italiano («29 dic 2026»).

## Come si producono

Due passi. Il primo lo fa chi cura l'app, perché costruisce e avvia l'app nel simulatore; il secondo è un comando che non tocca l'app.

**1. Le schermate senza marche**, a 402 × 874 punti e densità tripla: escono da 1206 × 2622 pixel, più grandi del telefono dentro la tavola, quindi niente ingrandimenti.

```sh
Tools/prova giro scheda-it NEUTRAL=1 SIZE=402x874 SCALE=3
Tools/prova giro scheda-en NEUTRAL=1 LANG=en SIZE=402x874 SCALE=3
```

**2. Le tavole**, due misure per lingua:

```sh
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/it.html Support/Scheda/schermate/uscita/it-1320 1320 2868
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/it.html Support/Scheda/schermate/uscita/it-1206 1206 2622
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/en.html Support/Scheda/schermate/uscita/en-1320 1320 2868
swift Support/Scheda/strumenti/fotografa.swift tavole Support/Scheda/schermate/en.html Support/Scheda/schermate/uscita/en-1206 1206 2622
```

Escono `01.png` … `07.png` in ogni cartella, in pixel esatti e senza trasparenza; lo strumento stampa la misura di ognuna e si ferma se manca un'immagine. Le didascalie si cambiano in `schermate/it.html` e `schermate/en.html`; l'aspetto in `schermate/tavole.css`. La cartella `uscita/` non entra nel repository.

Lo strumento usa WebKit e i caratteri del Mac (Futura, American Typewriter, DIN): le tavole escono con la stessa tipografia dell'app.

### Lo stato di oggi

Le quattro serie sono state prodotte il 29 dicembre 2026 e stanno in `Support/Scheda/schermate/uscita/` sul Mac: 28 immagini, 7 per lingua e per misura, controllate una per una (nessuna marca, nessuna scritta tagliata, nessuna trasparenza). Sono pronte da caricare, ma hanno tutte la scena di prova: prima di caricarle conviene rifare i giri con fotografie tue e ripetere i quattro comandi.

## L'alternativa

Schermate prese dal telefono, senza didascalia: con «Nomi descrittivi» acceso (Corredo › Note › Nomi), premendo insieme il tasto laterale e il volume su. Sono valide, ma dicono meno: chi scorre i risultati vede un'interfaccia e non sa che cosa sta guardando. Consiglio le tavole.

# Note per la revisione

Vanno nel campo «Note» delle informazioni per la revisione, in inglese. Il campo tiene 4000 byte; queste ne usano 3386. Sono le note di `Support/AppStore.md` messe in ordine, con tre ritocchi: come provare l'app viene per primo, dice che di fabbrica le fotografie sono pronte subito (è così dalla build 3), e la pagina delle impostazioni si chiama «Development», come nell'app, non «Develop».

Accesso di prova: nessuno, l'app non ha account. Allegati: nessuno.

```
Rullino Fotografico is a film photography simulator. It is free, with no purchases, subscriptions, ads, account or tracking. No sign-in is needed.

HOW TO TRY IT
The app needs a real iPhone: the Simulator has no camera. On first launch choose any ready-made kit. Tap the red button to shoot, then drag the wind lever (or just tap it) to advance the film. Tap the contact-sheet icon at the bottom left to see the photographs. By default every photograph is ready as soon as it is taken. Gear > Notes > Development has two optional switches, both off by default: "Develop only when the roll is finished" and "Lab wait". "Lab wait" delays the photographs by ten minutes or more, so please leave it off while reviewing.

PERMISSIONS
Camera: to take photographs. Photo library (add only): only when the user asks to save a developed photograph. Notifications: only if the user turns on "Lab wait", to say that a roll is ready; they are local notifications. iCloud: the app copies the user's photographs to its own folder in the user's iCloud Drive as a backup; it can be switched off in Gear > Notes > Archive. The app has no server of its own and collects no data.

LOCK SCREEN
The app includes a Locked Camera Capture extension and a control (iOS 18 and later). Add the "Rullino" control to the Lock Screen, to Control Center or to the Action button, or choose Rullino in the Camera Control settings: it opens the same camera screen with the kit last used in the app. On the Lock Screen only the camera is available; the photographs stay undeveloped in the session folder and the app collects and develops them the next time it is opened. Nothing of the user's library is shown while the phone is locked.

DEPTH
On iPhones with LiDAR the app reads the depth map delivered with the photo, only to compute background blur on the device. With the optional "Manual focus" switch on, it also reads the live depth at the center of the frame, as a rangefinder for the focusing aid in the viewfinder. Depth is never stored or sent anywhere.

WIDGET AND LIVE ACTIVITY
A widget shows the frame counter of the loaded roll. If "Lab wait" is on, a Live Activity shows when the roll will be ready. Both only receive names, numbers and colors from the app.

OPTIONAL SWITCHES
Gear > Notes > "The old way" holds switches that are off by default: manual focus, true shutter speeds, exposure latitude. The app is fully usable without them.

NAMES OF EQUIPMENT
The app lists historical cameras, lenses and films by their real names. The names are plain text, used only to identify which equipment each simulation refers to. The app contains no manufacturer logos, artwork, packaging colors or product photographs: every camera is drawn with generic controls, and film labels use the app's own palette by film type. A trademark notice is always available in the app under Gear > Notes > Trademarks and is repeated in the description. The app is not affiliated with, endorsed or sponsored by any of those manufacturers, and no brand name is used in the app name, subtitle, keywords or screenshots.

The app can also show all its gear without any brand (Gear > Notes > Names > "Descriptive names"), and users can give their own names to the pieces of their gear by touching and holding a card; the app supplies no list of names. If any specific name is a concern, please tell us which one and we will remove it.
```

## Perché i nomi veri, e come sono usati

È un uso che dice a che cosa ci si riferisce: «questa simulazione imita quella macchina». Per reggerlo, nella scheda e nell'app valgono queste regole, tutte già rispettate:

- i nomi sono testo e basta: nessun logo, nessuna grafica, nessuna fotografia di prodotto, nessun colore di confezione (le etichette delle pellicole usano la tavolozza dell'app, per tipo di pellicola);
- le macchine sono disegnate con comandi generici;
- l'avviso sui marchi è sempre raggiungibile nell'app (Corredo › Note › Marchi) ed è ripetuto in fondo alla descrizione;
- nessuna marca in nome, sottotitolo, parole chiave, testo promozionale e schermate;
- mai «replica», «identica», «ufficiale».

Le linee guida che un revisore può citare sono la 5.2.1 («Don't use protected third-party material such as trademarks, copyrighted works, or patented ideas in your app without permission»), la 4.1 sulle imitazioni e la 2.3.7 sui metadati.

## Se i nomi vengono contestati

1. **Chiedere quali.** Rispondere nel Centro risoluzioni, in inglese, breve: l'uso è solo descrittivo, non ci sono loghi né grafiche, l'app si può già mostrare senza marche; e chiedere quali nomi o quali schermate sono il problema. Non affermare di avere permessi o licenze: non ci sono, e non servono a quest'uso.
2. **Togliere solo quelli**, se la risposta indica nomi precisi, e rimandare la stessa versione. Oggi l'interruttore è tutto o niente: toglierne una parte sola è un lavoro piccolo, da fare se serve.
3. **Piano B**, se la contestazione è generale: una build senza nessun nome di terzi. È già pronta e non richiede di toccare il codice: lo stesso comando di archivio delle altre build, con in più `RULLINO_NOMI_NEUTRI=YES`. In quella build il corredo è descritto per quello che è («Reflex 1982 B», «Negativo colore 400 A»), l'interruttore dei nomi sparisce, e chi vuole può sempre dare i suoi nomi ai pezzi tenendo premuto su una scheda. L'app non fornisce elenchi di nomi e non ne pubblichiamo.
   Con quella build la descrizione perde l'ultimo paragrafo, quello sui marchi, e nelle note per la revisione la sezione «Names of equipment» si riduce a una riga, che la funzione dei nomi la dichiara e non la nasconde: `The app shows its gear without any brand. Users can give their own names to the pieces of their gear; the app supplies no list of names.`

Una risposta pronta per il punto 1:

```
Thank you for the review. The equipment names in the app are plain text, used only to say which historical camera, lens or film each simulation refers to. The app contains no logos, artwork, packaging or product photographs of any manufacturer, and states in Gear > Notes > Trademarks and in its description that it is independent and not affiliated with them. Could you tell us which specific names or screens are a concern? We will remove them. The app can also show its whole catalog without any brand (Gear > Notes > Names > "Descriptive names").
```

Il ragionamento completo sui marchi sta in `Riservato/Marchi.md`, che resta fuori dal repository.

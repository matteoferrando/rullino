import Accelerate
import AVFoundation
import simd
import CoreGraphics
import ImageIO
import UIKit

/// Uno scatto così come esce dal telefono, prima dello sviluppo.
struct CapturedPhoto {
    /// File HEIC/JPEG della fotocamera (nil in modalità dimostrativa).
    var data: Data?
    /// Immagine già decodificata (modalità dimostrativa).
    var image: CGImage?
    /// Rotazione oraria, in gradi, da applicare all'immagine verticale per raddrizzarla.
    var extraRotation: Int
    /// Tangente di metà campo sul lato lungo dell'obiettivo del telefono usato.
    var tanHalfLong: Double
    /// Le distanze misurate dal telefono al momento dello scatto, dove c'è un sensore che le misura.
    var depth: DepthMap? = nil
    /// Lo zoom che la fotocamera aveva già applicato: `tanHalfLong` è il campo che ne resta.
    var zoom: Double = 1
    /// Tempi veri: di quanti stop lo scatto è arrivato più scuro del dovuto, perché la sensibilità non bastava.
    var lift: Double = 0
}

enum CameraError: LocalizedError {
    case notReady, noData
    case capture(String)
    var errorDescription: String? {
        switch self {
        case .notReady: return "La fotocamera non è pronta."
        case .noData: return "Lo scatto non ha prodotto un'immagine."
        case .capture(let m): return m
        }
    }
}

/// Gestisce la fotocamera del telefono: sceglie l'obiettivo fisico più adatto all'ottica simulata,
/// fornisce i fotogrammi per il mirino, misura la luce e scatta.
final class CameraController: NSObject, ObservableObject {
    enum Status: Equatable { case starting, running, denied, demo, failed(String) }

    @Published private(set) var status: Status = .starting
    /// Campo (tangente di metà angolo sul lato lungo) di ogni obiettivo posteriore del telefono, dal più ampio.
    @Published private(set) var moduleTans: [Double] = []
    /// Campo che il telefono sta consegnando adesso: quello dell'obiettivo in uso, già stretto dallo zoom.
    @Published private(set) var tanHalfLong: Double = 17.31 / 26
    /// Zoom applicato all'obiettivo in uso (1 = campo pieno).
    @Published private(set) var zoom: Double = 1
    /// Campo pieno dell'obiettivo principale: quello che l'app Fotocamera chiama 1×.
    @Published private(set) var mainTan: Double = 17.31 / 26
    /// Rotazione oraria che raddrizza l'immagine verticale: 0 col telefono dritto, 90/180/270 se è girato.
    @Published private(set) var extraRotation: Int = 0
    /// Il telefono ha un sensore che misura le distanze (LiDAR).
    @Published private(set) var canMeasureDepth = false
    /// Il telefono ha il tasto Controllo fotocamera, e ci si possono portare le ghiere (da iOS 18).
    @Published private(set) var controlsSupported = false

    /// Chiamata sulla coda video a ogni fotogramma (già ruotato in verticale), con il campo di quel fotogramma.
    var onFrame: ((CVPixelBuffer, Double) -> Void)?
    /// Chiamata sulla coda video qualche volta al secondo con l'EV della scena riferito a ISO 100.
    var onMeter: ((Double) -> Void)?
    /// Chiamata sulla coda video qualche volta al secondo con la distanza a cui il telefono ha messo a fuoco,
    /// in diottrie (1/m), e con quanto può sbagliarla. Vuota se questo obiettivo non sa dirla.
    var onFocus: ((Double?, Double) -> Void)?
    /// Chiamata sulla coda principale quando una ghiera viene girata dal Controllo fotocamera:
    /// quale, su che tacca, e il valore inciso su quella tacca.
    var onControl: ((ControlRing.Kind, Int, Double) -> Void)?
    /// Immagine fissa usata quando non c'è una fotocamera (simulatore).
    private(set) var demoImage: CGImage?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "rullino.sessione")
    private let videoQueue = DispatchQueue(label: "rullino.video", qos: .userInteractive)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()

    private final class Module {
        let device: AVCaptureDevice
        /// Campo pieno (zoom 1): tangente di metà angolo sul lato lungo. Si corregge quando lo si misura.
        var tan: Double
        /// Lo stesso obiettivo visto insieme al sensore di profondità, se il telefono ce l'ha.
        var twin: AVCaptureDevice?
        /// Lato lungo, in pixel, della fotografia più grande che sa dare.
        let photoLong: Double
        init(device: AVCaptureDevice, tan: Double, photoLong: Double) {
            self.device = device; self.tan = tan; self.photoLong = photoLong
        }
    }
    /// Che cosa regge la gemella con la profondità: lo si impara la prima volta che la si collega.
    private struct TwinFacts {
        var tan: Double
        var limits: PhoneZoom.Limits
        var depth: PhoneZoom.Depth
    }
    private var twinFacts: [String: TwinFacts] = [:]
    /// Gemelle che non si sono lasciate collegare: non si riprova a ogni cambio d'ottica.
    private var twinFailed = Set<String>()
    private var modules: [Module] = []
    private var active: Module?
    /// La fotocamera davvero collegata: quella del modulo, oppure la sua gemella con la profondità.
    private var current: AVCaptureDevice?
    /// Lo scatto in corso porta con sé la mappa delle distanze.
    private var depthOn = false
    /// La profondità ha già fatto fallire uno scatto su questo telefono: non la si chiede più.
    private var depthBroken = false
    /// Il punto toccato per mettere a fuoco (0…1 nel fotogramma verticale, origine in alto a sinistra).
    /// Vuoto quando il telefono mette a fuoco da solo.
    private var focusPoint: CGPoint?
    /// Il fuoco si mette a mano sulla ghiera dell'app: il telefono resta in autofocus continuo al centro
    /// e fa da telemetro. Toccare il mirino sposta soltanto la lettura della luce.
    private var byHand = false
    /// La scala delle distanze della lente di ciascun obiettivo: dove cade l'infinito si impara dall'uso. Sotto `focusLock`.
    private var lensScales: [String: LensScale] = [:]
    /// L'ultima lettura della lente, per il diario: obiettivo, posizione, infinito, distanza minima. Sotto `focusLock`.
    private var lensSeen: (name: String, position: Double, infinity: Double, near: Double, count: Int, sensed: Double?)?
    private let focusLock = NSLock()
    /// Dove stava la lente alla lettura di prima, quante letture non sono ancora salvate, e l'infinito già scritto nel diario.
    /// Solo sulla coda video.
    private var lastLens = -1.0
    private var unsavedLens = 0
    private var notedInfinity: [String: Int] = [:]
    /// Il sensore delle distanze in diretta: col fuoco a mano fa da telemetro vero, senza passare dalla lente.
    private let depthOutput = AVCaptureDepthDataOutput()
    private let depthQueue = DispatchQueue(label: "rullino.distanze", qos: .userInitiated)
    /// Il sensore sta mandando le sue mappe in diretta. Solo sulla coda di sessione.
    private var depthLive = false
    /// Su questo telefono le mappe in diretta non si lasciano collegare: non si riprova. Solo sulla coda di sessione.
    private var depthLiveRefused = false
    /// L'ultima distanza che il sensore ha visto al centro, in diottrie, e quando. Sotto `focusLock`.
    private var sensed: (diopters: Double, at: CFAbsoluteTime)?
    /// Mappe arrivate dal sensore, e se se n'è già preso nota nel diario. Solo sulla coda delle distanze.
    private var depthFrames = 0
    private var depthNoted = false
    #if DEBUG
    /// Nelle prove: lo scatto successivo fotografa questa scena invece di quella dimostrativa (serve per la luce oltre il bianco).
    var debugScene: CGImage?
    #endif
    /// Tempi veri: da quando il telefono sta esponendo col tempo scelto per uno scatto (vuoto = espone da solo). Solo sulla coda della sessione.
    private var customSince: Date?
    private var byHandWanted = false
    /// Si vogliono le distanze misurate (lo dice AppState, prima ancora che la sessione parta).
    private var wantsDepth = false
    private var input: AVCaptureDeviceInput?
    /// Le ghiere sul Controllo fotocamera (un `ControlDeck`, che esiste solo da iOS 18). Solo sulla coda della sessione.
    private var controlDeck: AnyObject?
    /// Le ghiere chieste dall'app, anche prima che la sessione sia pronta. Solo sulla coda della sessione.
    private var controlRings: [ControlRing] = []
    /// Le ultime ghiere chieste: per non ripetere la stessa richiesta. Solo sulla coda principale.
    private var shownControls: [ControlRing] = []
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    private var delegates: [Int64: PhotoDelegate] = [:]
    private var frameCount = 0
    private var configured = false
    private var wantedTan: Double?
    /// Zoom a cui il fotogramma riempirebbe il campo dell'obiettivo scelto (riferito al campo pubblicato).
    private var wantedFit: Double = 1
    /// Lo zoom è uscito dagli intervalli in cui il telefono misura le distanze: per ora lo scatto ne fa a meno.
    private var depthSuspended = false

    // Il campo di adesso, letto dalla coda video e scritto da quella di sessione.
    private let fieldLock = NSLock()
    private var liveBase: Double = 17.31 / 26
    private var liveZoom: Double = 1
    private var liveDevice = ""
    /// Il campo dell'ultimo fotogramma, quando il fotogramma stesso lo ha saputo dire (segue anche il fuoco).
    private var liveSeen: Double?
    private var zoomSetAt = CFAbsoluteTimeGetCurrent()
    /// Campo pieno misurato dai fotogrammi stessi, per fotocamera.
    private var learned: [String: (tan: Double, count: Int)] = [:]
    /// Si è visto che la misura dei fotogrammi segue lo zoom.
    private var intrinsicsFollowZoom = false
    private var oddIntrinsics = 0

    // Nella scena di prova lo zoom si può simulare, per verificare i conti senza telefono.
    private var demoZoomOn = ProcessInfo.processInfo.environment["RULLINO_DEMO_ZOOM"] != nil
    private var demoPicked: Double?
    /// Scena di prova: di quanto vanno raddrizzati gli scatti (nelle prove il telefono si può «girare»).
    private var demoExtra = 0
    private var demoFit: Double = 1
    private var demoShared: CGImage?

    /// Una posa lunga in corso: i fotogrammi del mirino si sommano uno sull'altro, come la luce sulla pellicola.
    private final class LongExposure {
        var sum: [Float] = []
        var scratch: [Float] = []
        var width = 0, height = 0, rowBytes = 0
        var frames = 0
    }
    /// Si tocca solo dalla coda video.
    private var long: LongExposure?

    // MARK: - Avvio

    func start() {
        #if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
        startDemo()
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureAndRun() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                if ok { self.sessionQueue.async { self.configureAndRun() } } else { self.publish(.denied) }
            }
        default:
            publish(.denied)
        }
        #endif
    }

    func stop() {
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func resume() {
        sessionQueue.async { if self.configured, !self.session.isRunning { self.session.startRunning() } }
    }

    private func publish(_ s: Status) {
        DispatchQueue.main.async { self.status = s }
    }

    // MARK: - Controllo fotocamera

    /// Le ghiere da tenere sul Controllo fotocamera. Va chiamata dalla coda principale.
    /// - Parameter answering: la mossa del dito sul tasto di cui l'app sta dando conto.
    func setControls(_ rings: [ControlRing], answering: (kind: ControlRing.Kind, index: Int)? = nil) {
        guard answering != nil || rings != shownControls else { return }
        shownControls = rings
        sessionQueue.async {
            self.controlRings = rings
            if #available(iOS 18.0, *), let deck = self.controlDeck as? ControlDeck { deck.set(rings, answering: answering) }
        }
    }

    @available(iOS 18.0, *)
    private func installControls() {
        guard session.supportsControls, session.maxControlsCount > 0 else {
            Diario.shared.fact("controllo fotocamera", "questo telefono non ce l'ha")
            return
        }
        let deck = ControlDeck(session: session, queue: sessionQueue) { [weak self] kind, index, value in
            DispatchQueue.main.async { self?.onControl?(kind, index, value) }
        }
        controlDeck = deck
        DispatchQueue.main.async { self.controlsSupported = true }
        deck.set(controlRings, answering: nil)
    }

    #if DEBUG
    /// Nelle prove: le ghiere che in questo momento starebbero sul tasto.
    var debugControls: [ControlRing] { shownControls }

    /// Nelle prove: il dito gira una ghiera dal tasto.
    func debugTurnControl(_ kind: ControlRing.Kind, index: Int) {
        guard let ring = shownControls.first(where: { $0.kind == kind }), ring.values.indices.contains(index) else { return }
        onControl?(kind, index, ring.values[index])
    }
    #endif

    private func startDemo() {
        demoImage = Self.loadDemoImage()
        DispatchQueue.main.async {
            self.moduleTans = [17.31 / 13, 17.31 / 26, 17.31 / 77]
            self.tanHalfLong = 17.31 / 26
            self.mainTan = 17.31 / 26
            self.canMeasureDepth = ProcessInfo.processInfo.environment["RULLINO_DEMO_DEPTH"] != nil
            self.controlsSupported = ProcessInfo.processInfo.environment["RULLINO_DEMO_CONTROLS"] != nil
            self.status = .demo
        }
    }

    /// Nel simulatore: l'immagine indicata da RULLINO_DEMO_IMAGE, altrimenti una scena di prova disegnata.
    /// - Parameter quarter: nelle prove, il telefono girato di un quarto di giro (+1 = cima a sinistra, −1 = cima a destra).
    private static func loadDemoImage(quarter: Int = 0) -> CGImage? {
        guard let scene = demoScene() else { return nil }
        // la si porta a 3:4 verticale, come un fotogramma della fotocamera
        let w = scene.width, h = scene.height
        let side = min(w, h * 3 / 4)
        guard quarter != 0 else {
            let rect = CGRect(x: (w - side) / 2, y: (h - side * 4 / 3) / 2, width: side, height: side * 4 / 3)
            return scene.cropping(to: rect) ?? scene
        }
        // telefono girato: il sensore guarda la scena per il lungo, alla stessa scala…
        let long = min(w, side * 4 / 3), short = long * 3 / 4
        let rect = CGRect(x: (w - long) / 2, y: (h - short) / 2, width: long, height: short)
        // …e la consegna comunque come un fotogramma in piedi, con il mondo coricato dentro
        return Darkroom.rotate(scene.cropping(to: rect) ?? scene, clockwise: quarter > 0 ? 90 : 270)
    }

    private static func demoScene() -> CGImage? {
        if let path = ProcessInfo.processInfo.environment["RULLINO_DEMO_IMAGE"],
           let img = UIImage(contentsOfFile: path)?.cgImage {
            return img
        }
        let size = CGSize(width: 1200, height: 1600)
        let renderer = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        let image = renderer.image { ctx in
            let c = ctx.cgContext
            let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [UIColor(red: 0.30, green: 0.52, blue: 0.86, alpha: 1).cgColor,
                                          UIColor(red: 0.86, green: 0.90, blue: 0.95, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: 900), options: [])
            UIColor(red: 0.36, green: 0.50, blue: 0.24, alpha: 1).setFill()
            c.fill(CGRect(x: 0, y: 900, width: 1200, height: 700))
            UIColor(red: 0.99, green: 0.97, blue: 0.90, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 820, y: 140, width: 150, height: 150))
            let patches: [UIColor] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .white, .gray, .black]
            for (i, p) in patches.enumerated() {
                p.setFill()
                c.fill(CGRect(x: 60 + (i % 5) * 220, y: 1050 + (i / 5) * 240, width: 180, height: 200))
            }
            UIColor(red: 0.80, green: 0.62, blue: 0.50, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 420, y: 480, width: 360, height: 460))
        }
        return image.cgImage
    }

    private func configureAndRun() {
        guard !configured else {
            if !session.isRunning { session.startRunning() }
            return
        }
        let found = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
            mediaType: .video, position: .back).devices
        modules = found.map { d in
            // campo pieno del sensore: il massimo tra i formati 4:3
            var fov: Float = 0
            for f in d.formats {
                let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                guard abs(Double(dim.width) / Double(dim.height) - 4.0 / 3.0) < 0.02 else { continue }
                let corrected = f.geometricDistortionCorrectedVideoFieldOfView
                fov = max(fov, corrected > 0 ? corrected : f.videoFieldOfView)
            }
            if fov <= 0 { fov = d.activeFormat.videoFieldOfView }
            let long = d.formats.flatMap(\.supportedMaxPhotoDimensions).map { Double(max($0.width, $0.height)) }.max() ?? 4032
            Diario.shared.fact("obiettivo · \(Self.name(d))", String(format: "campo più ampio fra i formati 4:3 %.2f° · foto fino a %.0f px", fov, long))
            return Module(device: d, tan: tan(Double(fov) * .pi / 360), photoLong: long)
        }.sorted { $0.tan > $1.tan }

        guard !modules.isEmpty else {
            startDemo()
            return
        }
        // il LiDAR lavora insieme al grandangolare principale: è la stessa fotocamera, con in più le distanze
        if let lidar = AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .video, position: .back),
           let i = modules.firstIndex(where: { $0.device.deviceType == .builtInWideAngleCamera }) {
            modules[i].twin = lidar
            DispatchQueue.main.async { self.canMeasureDepth = true }
        }

        session.beginConfiguration()
        session.sessionPreset = .photo
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        photoOutput.maxPhotoQualityPrioritization = .balanced
        session.commitConfiguration()

        publishModules()

        let first = pick(wantedTan) ?? modules.first { $0.device.deviceType == .builtInWideAngleCamera } ?? modules[0]
        activate(first)
        if #available(iOS 18.0, *) { installControls() }
        configured = true
        session.startRunning()
        publish(session.isRunning ? .running : .failed("La fotocamera non si è avviata."))

        NotificationCenter.default.addObserver(self, selector: #selector(subjectChanged),
                                               name: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil)
    }

    private func pick(_ tan: Double?) -> Module? {
        guard let tan else { return nil }
        return modules.min { abs($0.tan - tan) < abs($1.tan - tan) }
    }

    private func publishModules() {
        let tans = modules.map(\.tan)
        let main = modules.first { $0.device.deviceType == .builtInWideAngleCamera }?.tan ?? tans.first ?? 17.31 / 26
        DispatchQueue.main.async {
            if self.moduleTans != tans { self.moduleTans = tans }
            if self.mainTan != main { self.mainTan = main }
        }
    }

    /// Passa all'obiettivo del telefono con il campo indicato (uno dei valori di `moduleTans`) e lo stringe
    /// sull'inquadratura dell'ottica.
    /// - Parameter fit: lo zoom a cui il fotogramma riempirebbe tutto il campo di quell'obiettivo.
    func use(tan: Double, fit: Double = 1) {
        if demoImage != nil {
            demoPicked = tan
            demoFit = fit
            demoApply()
            return
        }
        sessionQueue.async {
            self.wantedTan = tan
            self.wantedFit = max(1, fit)
            guard self.configured, let m = self.pick(tan) else { return }
            if m.device != self.active?.device || self.twinSuits(m) != self.depthOn {
                self.activate(m)
            } else {
                self.applyZoom()
            }
        }
    }

    /// Accende o spegne la misura delle distanze (serve allo sfocato dell'ottica).
    func measureDepth(_ on: Bool) {
        sessionQueue.async {
            guard self.wantsDepth != on else { return }
            self.wantsDepth = on
            guard self.configured, let m = self.active, m.twin != nil else { return }
            if self.twinSuits(m) != self.depthOn { self.activate(m) }
        }
    }

    // MARK: - Campo e zoom

    private static func name(_ d: AVCaptureDevice) -> String {
        switch d.deviceType {
        case .builtInUltraWideCamera: return "ultragrandangolare"
        case .builtInWideAngleCamera: return "principale"
        case .builtInTelephotoCamera: return "tele"
        case .builtInLiDARDepthCamera: return "principale con LiDAR"
        default: return "altro"
        }
    }

    /// Il campo che il telefono dichiara per il formato in uso (zoom 1). Vuoto se non lo dichiara per un 4:3.
    private func declaredTan(of d: AVCaptureDevice) -> Double? {
        let f = d.activeFormat
        let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        guard dim.height > 0, abs(Double(dim.width) / Double(dim.height) - 4.0 / 3.0) < 0.02 else { return nil }
        var fov = f.videoFieldOfView
        if d.isGeometricDistortionCorrectionSupported, d.isGeometricDistortionCorrectionEnabled {
            let corrected = f.geometricDistortionCorrectedVideoFieldOfView
            if corrected > 0 { fov = corrected }
        }
        guard fov > 1, fov < 170 else { return nil }
        return tan(Double(fov) * .pi / 360)
    }

    private func limits(of d: AVCaptureDevice) -> PhoneZoom.Limits {
        let f = d.activeFormat
        let long = f.supportedMaxPhotoDimensions.map { Double(max($0.width, $0.height)) }.max() ?? 4032
        return PhoneZoom.Limits(min: Double(d.minAvailableVideoZoomFactor), max: Double(d.maxAvailableVideoZoomFactor),
                                natives: f.secondaryNativeResolutionZoomFactors.map { Double($0) }, photoLong: long)
    }

    private func depthLimits(of d: AVCaptureDevice) -> PhoneZoom.Depth {
        if #available(iOS 17.2, macCatalyst 17.2, *) {
            let f = d.activeFormat
            let ranges = f.supportedVideoZoomRangesForDepthDataDelivery.map { Double($0.lowerBound)...Double($0.upperBound) }
            return PhoneZoom.Depth(ranges: ranges, outside: f.zoomFactorsOutsideOfVideoZoomRangesForDepthDeliverySupported)
        }
        // prima di iOS 17.2 non lo si può sapere: con le distanze accese lo zoom resta dov'è
        let z = Double(d.videoZoomFactor)
        return PhoneZoom.Depth(ranges: [z...z], outside: false)
    }

    /// Il campo pieno della fotocamera collegata: misurato dai fotogrammi se c'è, altrimenti dichiarato.
    private func knownTan(of d: AVCaptureDevice, module m: Module) -> Double {
        fieldLock.lock()
        let measured = learned[d.uniqueID]
        fieldLock.unlock()
        if let measured, measured.count >= 20 { return measured.tan }
        if d.uniqueID == m.device.uniqueID { return m.tan }
        return twinFacts[d.uniqueID]?.tan ?? declaredTan(of: d) ?? m.tan
    }

    /// Con le distanze accese quest'ottica verrebbe ancora abbastanza nitida?
    private func twinSuits(_ m: Module) -> Bool {
        guard wantsDepth, !depthBroken, let twin = m.twin, !twinFailed.contains(twin.uniqueID) else { return false }
        guard let facts = twinFacts[twin.uniqueID] else { return true }
        let plan = PhoneZoom.plan(fit: wantedFit * facts.tan / m.tan, limits: facts.limits, depth: facts.depth, plainPhotoLong: m.photoLong)
        return plan.depth != .leave
    }

    /// Stringe il campo della fotocamera collegata sull'inquadratura dell'ottica scelta. Dalla coda di sessione.
    private func applyZoom() {
        guard let d = current, let m = active else { return }
        let base = knownTan(of: d, module: m)
        let fit = max(1, wantedFit * base / m.tan)
        let reach = limits(of: d)
        let depth = depthOn ? depthLimits(of: d) : nil
        let plan = PhoneZoom.plan(fit: fit, limits: reach, depth: depth, plainPhotoLong: m.photoLong)
        let wanted = CGFloat(plan.zoom)
        if abs(d.videoZoomFactor - wanted) > 0.004, (try? d.lockForConfiguration()) != nil {
            if let refused = RLTentare({ d.videoZoomFactor = wanted }) {
                Diario.shared.note("zoom \(String(format: "%.2f", plan.zoom)) rifiutato da \(Self.name(d)): \(refused)")
            }
            d.unlockForConfiguration()
        }
        depthSuspended = depthOn && plan.depth == .suspended
        let applied = max(1, Double(d.videoZoomFactor))
        fieldLock.lock()
        liveBase = base
        liveZoom = applied
        liveDevice = d.uniqueID
        liveSeen = nil
        zoomSetAt = CFAbsoluteTimeGetCurrent()
        fieldLock.unlock()
        let tan = base / applied
        DispatchQueue.main.async {
            if self.tanHalfLong != tan { self.tanHalfLong = tan }
            if self.zoom != applied { self.zoom = applied }
        }
        let dim = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
        var text = String(format: "%@ · formato %d×%d · campo pieno %.2f° · zoom %.2f (voluto %.2f, pieno a %.2f) · limiti %.1f…%.1f",
                          Self.name(d), dim.width, dim.height, atan(base) * 360 / .pi, applied, plan.zoom, fit, reach.min, reach.max)
        text += " · nativi \(reach.natives) · ingrandisce da \(String(format: "%.2f", Double(d.activeFormat.videoZoomFactorUpscaleThreshold)))"
        text += " · foto fino a \(Int(reach.photoLong)) px"
        if let depth { text += " · distanze \(depth.ranges.map { String(format: "%.1f…%.1f", $0.lowerBound, $0.upperBound) }) fuori \(depth.outside ? "sì" : "no") → \(plan.depth)" }
        Diario.shared.fact("fotocamera in uso", text)
    }

    /// La misura dei fotogrammi ha corretto il campo di una fotocamera: lo si rimette in conto. Dalla coda di sessione.
    private func recalibrate(_ id: String) {
        fieldLock.lock()
        let measured = learned[id]?.tan
        fieldLock.unlock()
        guard let measured else { return }
        if let m = modules.first(where: { $0.device.uniqueID == id }), abs(measured / m.tan - 1) > 0.004 {
            m.tan = measured
            publishModules()
        }
        if current?.uniqueID == id { applyZoom() }
    }

    private func field() -> (tan: Double, zoom: Double) {
        fieldLock.lock()
        defer { fieldLock.unlock() }
        return (liveSeen ?? liveBase / liveZoom, liveZoom)
    }

    /// Il campo di un fotogramma letto dalla sua matrice di calibrazione, dove il telefono la consegna.
    private static func intrinsicTan(_ sb: CMSampleBuffer, _ pb: CVPixelBuffer) -> Double? {
        guard let data = CMGetAttachment(sb, key: kCMSampleBufferAttachmentKey_CameraIntrinsicMatrix, attachmentModeOut: nil) as? Data,
              data.count >= MemoryLayout<matrix_float3x3>.size else { return nil }
        let m = data.withUnsafeBytes { $0.loadUnaligned(as: matrix_float3x3.self) }
        let fx = Double(m.columns.0.x), fy = Double(m.columns.1.y)
        guard fx.isFinite, fy.isFinite, fx > 10, fy > 10, abs(fx / fy - 1) < 0.05 else { return nil }
        let long = Double(max(CVPixelBufferGetWidth(pb), CVPixelBufferGetHeight(pb)))
        return long / (fx + fy)
    }

    /// Il campo del fotogramma appena arrivato. Dalla coda video.
    private func fieldTan(_ sb: CMSampleBuffer, _ pb: CVPixelBuffer) -> Double {
        fieldLock.lock()
        let base = liveBase, z = liveZoom, id = liveDevice
        let settled = CFAbsoluteTimeGetCurrent() - zoomSetAt > 0.4
        let trusted = intrinsicsFollowZoom
        fieldLock.unlock()
        let expected = base / z
        guard let seen = Self.intrinsicTan(sb, pb) else { return expected }
        if settled {
            // la misura corregge il campo dichiarato solo se gli somiglia: altrimenti parla d'altro
            guard seen > expected * 0.94, seen < expected * 1.06 else {
                oddIntrinsics += 1
                if oddIntrinsics == 30 {
                    Diario.shared.fact("campo misurato · discorde", String(format: "fotogramma %.2f° contro %.2f° attesi (zoom %.2f)",
                                                                           atan(seen) * 360 / .pi, atan(expected) * 360 / .pi, z))
                }
                return expected
            }
            fieldLock.lock()
            // solo se nel frattempo non è cambiato nulla
            if liveDevice == id, liveZoom == z { liveSeen = seen }
            fieldLock.unlock()
            learn(id, seen * z, zoom: z)
            return seen
        }
        // mentre lo zoom cambia, il fotogramma dice da sé quanto è stretto (se si è visto che lo sa dire)
        if trusted, seen > expected * 0.2, seen < base * 1.1 { return seen }
        return expected
    }

    private func learn(_ id: String, _ base: Double, zoom: Double) {
        fieldLock.lock()
        var e = learned[id] ?? (tan: base, count: 0)
        e.tan = e.count == 0 ? base : e.tan * 0.92 + base * 0.08
        e.count += 1
        learned[id] = e
        if zoom > 1.15 { intrinsicsFollowZoom = true }
        let ready = e.count == 20 || e.count % 600 == 0
        let drift = abs(e.tan / liveBase - 1)
        fieldLock.unlock()
        guard ready else { return }
        let who = modules.first { $0.device.uniqueID == id }.map { Self.name($0.device) } ?? "principale con LiDAR"
        Diario.shared.fact("campo misurato · \(who)", String(format: "%.2f° a zoom 1 (da %d fotogrammi)", atan(e.tan) * 360 / .pi, e.count))
        if drift > 0.008 { sessionQueue.async { self.recalibrate(id) } }
    }

    // MARK: Scena di prova

    /// La scena di prova così come la consegnerebbe il telefono con lo zoom di adesso.
    var demoFrame: CGImage? {
        fieldLock.lock()
        defer { fieldLock.unlock() }
        return demoShared ?? demoImage
    }

    private func demoApply() {
        guard let image = demoImage else { return }
        let base = 17.31 / 26
        var z = 1.0
        if demoZoomOn {
            // la scena di prova è una sola, a 26 mm: lo zoom si riferisce a quella
            let fit = max(1, demoFit * base / (demoPicked ?? base))
            z = PhoneZoom.plan(fit: fit, limits: PhoneZoom.Limits(min: 1, max: 16, natives: [2], photoLong: 4032)).zoom
        }
        var frame = image
        if z > 1.001 {
            let w = Double(image.width) / z, h = Double(image.height) / z
            let rect = CGRect(x: ((Double(image.width) - w) / 2).rounded(), y: ((Double(image.height) - h) / 2).rounded(),
                              width: w.rounded(), height: h.rounded())
            frame = image.cropping(to: rect) ?? image
            // il ritaglio arrotonda ai pixel: lo zoom vero è quello che ne esce
            z = Double(image.height) / Double(frame.height)
        }
        fieldLock.lock()
        liveBase = base
        liveZoom = z
        demoShared = frame
        fieldLock.unlock()
        let tan = base / z
        if tanHalfLong != tan { tanHalfLong = tan }
        if zoom != z { zoom = z }
    }

    #if DEBUG
    /// Nelle prove: accende o spegne lo zoom simulato della scena di prova.
    func debugSimulateZoom(_ on: Bool) {
        demoZoomOn = on
        demoApply()
    }

    /// Nelle prove: il telefono girato di un quarto di giro (+1 = cima a sinistra, −1 = cima a destra, 0 = in piedi).
    /// La scena arriva come la consegnerebbe il telefono, e gli scatti portano l'angolo che li raddrizza.
    func debugTurn(_ quarter: Int) {
        guard demoImage != nil else { return }
        demoImage = Self.loadDemoImage(quarter: quarter)
        demoExtra = quarter > 0 ? 270 : quarter < 0 ? 90 : 0
        extraRotation = demoExtra
        demoApply()
    }
    #endif

    private func activate(_ m: Module) {
        // prima la gemella con la profondità, se serve, se il telefono la regge e se non costa troppo dettaglio;
        // altrimenti la fotocamera semplice
        var connected = false
        if twinSuits(m), let twin = m.twin {
            if connect(twin, depth: true) {
                active = m
                connected = true
                if twinFacts[twin.uniqueID] == nil {
                    twinFacts[twin.uniqueID] = TwinFacts(tan: declaredTan(of: twin) ?? m.tan, limits: limits(of: twin), depth: depthLimits(of: twin))
                    // ora che si sa che cosa regge, si ricontrolla
                    if !twinSuits(m) { connected = false }
                }
            } else {
                Diario.shared.note("la fotocamera con le distanze non si collega: si resta su quella semplice")
                twinFailed.insert(twin.uniqueID)
            }
        }
        if !connected {
            if connect(m.device, depth: false) {
                active = m
                // il campo vero è quello del formato in uso, non il più ampio fra quelli possibili
                if let declared = declaredTan(of: m.device), abs(declared / m.tan - 1) > 0.003 {
                    Diario.shared.note(String(format: "%@: campo del formato in uso %.2f° (prima %.2f°)", Self.name(m.device),
                                              atan(declared) * 360 / .pi, atan(m.tan) * 360 / .pi))
                    m.tan = declared
                    publishModules()
                }
            } else if let previous = active {
                // non si è riusciti a cambiare: si torna a quella di prima
                _ = connect(previous.device, depth: false)
            }
        }

        if let d = current {
            // senza il permesso di configurarla, la fotocamera si lascia com'è: toccarla lo stesso farebbe chiudere l'app
            if (try? d.lockForConfiguration()) != nil {
                if d.activeFormat.supportedColorSpaces.contains(.sRGB) { d.activeColorSpace = .sRGB }
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                d.isSubjectAreaChangeMonitoringEnabled = false
                // cambiato obiettivo, il telemetro va puntato di nuovo
                if byHand { aimRangefinder(d) }
                d.unlockForConfiguration()
            }
            if let big = d.activeFormat.supportedMaxPhotoDimensions.max(by: { $0.width < $1.width }) {
                _ = RLTentare { self.photoOutput.maxPhotoDimensions = big }
            }
            let coordinator = AVCaptureDevice.RotationCoordinator(device: d, previewLayer: nil)
            rotation = coordinator
            rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { [weak self] c, _ in
                let extra = (Int(c.videoRotationAngleForHorizonLevelCapture.rounded()) - 90 + 360) % 360
                DispatchQueue.main.async { self?.extraRotation = extra }
            }
        }
        // i fotogrammi arrivano sempre verticali: il mirino è una finestra, il telefono si può girare
        for output in [videoOutput, photoOutput] as [AVCaptureOutput] {
            if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        }
        applyZoom()
    }

    // MARK: - Fuoco

    /// Mette a fuoco ed espone sul punto indicato (coordinate 0…1 del fotogramma verticale, origine in alto a sinistra).
    func focus(at p: CGPoint) {
        sessionQueue.async {
            guard let d = self.current else { return }
            self.focusPoint = self.byHand ? nil : p
            // il sensore è orizzontale: il fotogramma verticale è ruotato di 90° in senso orario
            let poi = CGPoint(x: p.y, y: 1 - p.x)
            guard (try? d.lockForConfiguration()) != nil else { return }
            if !self.byHand, d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.autoFocus) {
                d.focusPointOfInterest = poi
                d.focusMode = .autoFocus
            }
            if d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposurePointOfInterest = poi
                d.exposureMode = .continuousAutoExposure
            }
            d.isSubjectAreaChangeMonitoringEnabled = true
            d.unlockForConfiguration()
        }
    }

    /// Il fuoco si mette a mano (o di nuovo da solo). Chiamata dal filo principale, anche spesso.
    func setManualFocus(_ on: Bool) {
        guard on != byHandWanted else { return }
        byHandWanted = on
        sessionQueue.async {
            self.byHand = on
            guard let d = self.current, (try? d.lockForConfiguration()) != nil else { return }
            self.aimRangefinder(d)
            d.unlockForConfiguration()
        }
    }

    /// Col fuoco a mano il telefono fa da telemetro: deve guardare al centro, dove sta l'aiuto di messa a fuoco,
    /// e non andare a cercarsi un volto altrove. Dalla coda di sessione, con la fotocamera già bloccata per configurarla.
    private func aimRangefinder(_ d: AVCaptureDevice) {
        let on = byHand
        if #available(iOS 15.4, macCatalyst 15.4, *) {
            _ = RLTentare {
                d.automaticallyAdjustsFaceDrivenAutoFocusEnabled = !on
                if on { d.isFaceDrivenAutoFocusEnabled = false }
            }
        }
        if on {
            focusPoint = nil
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5) }
        }
        // la scelta sui volti vale dalla prossima volta che si dice al telefono come mettere a fuoco: glielo si ridice
        if on || focusPoint == nil, d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
    }

    @objc private func subjectChanged() {
        sessionQueue.async {
            guard let d = self.current, (try? d.lockForConfiguration()) != nil else { return }
            let centre = CGPoint(x: 0.5, y: 0.5)
            self.focusPoint = nil
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = centre }
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = centre }
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            d.isSubjectAreaChangeMonitoringEnabled = false
            d.unlockForConfiguration()
        }
    }

    // MARK: - Scatto

    /// Il telefono ha un flash da far scattare.
    var hasFlash: Bool { demoImage != nil || current?.hasFlash == true }

    // MARK: Posa lunga

    /// L'otturatore si apre e resta aperto: da qui i fotogrammi si sommano. L'esposizione del telefono resta ferma,
    /// così le luci che si muovono lasciano la scia invece di essere corrette.
    func beginLongExposure() {
        guard demoImage == nil else { return }
        sessionQueue.async {
            if let d = self.current, (try? d.lockForConfiguration()) != nil {
                if d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
                d.unlockForConfiguration()
            }
        }
        videoQueue.async { self.long = LongExposure() }
    }

    /// L'otturatore si chiude: la media dei fotogrammi raccolti è lo scatto.
    func endLongExposure() async throws -> CapturedPhoto {
        if demoImage != nil {
            let f = field()
            return CapturedPhoto(data: nil, image: demoFrame, extraRotation: demoExtra, tanHalfLong: f.tan, zoom: f.zoom)
        }
        let image: CGImage? = await withCheckedContinuation { cont in
            videoQueue.async {
                let l = self.long
                self.long = nil
                cont.resume(returning: l.flatMap(Self.image(from:)))
            }
        }
        let extra = (Int((rotation?.videoRotationAngleForHorizonLevelCapture ?? 90).rounded()) - 90 + 360) % 360
        let f = field()
        sessionQueue.async {
            if let d = self.current, (try? d.lockForConfiguration()) != nil {
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                d.unlockForConfiguration()
            }
        }
        guard let image else { throw CameraError.noData }
        return CapturedPhoto(data: nil, image: image, extraRotation: extra, tanHalfLong: f.tan, zoom: f.zoom)
    }

    /// Aggiunge un fotogramma alla posa lunga. La luce si somma in lineare: qui con la curva approssimata v².
    private func accumulate(_ pb: CVPixelBuffer, into l: LongExposure) {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb), row = CVPixelBufferGetBytesPerRow(pb)
        let count = row * h
        if l.sum.isEmpty {
            l.width = w; l.height = h; l.rowBytes = row
            l.sum = [Float](repeating: 0, count: count)
            l.scratch = [Float](repeating: 0, count: count)
        }
        guard l.width == w, l.height == h, l.rowBytes == row else { return }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let n = vDSP_Length(count)
        l.scratch.withUnsafeMutableBufferPointer { s in
            l.sum.withUnsafeMutableBufferPointer { sum in
                vDSP_vfltu8(bytes, 1, s.baseAddress!, 1, n)
                vDSP_vsq(s.baseAddress!, 1, s.baseAddress!, 1, n)
                vDSP_vadd(s.baseAddress!, 1, sum.baseAddress!, 1, sum.baseAddress!, 1, n)
            }
        }
        l.frames += 1
    }

    private static func image(from l: LongExposure) -> CGImage? {
        guard l.frames > 0, !l.sum.isEmpty else { return nil }
        let count = l.sum.count
        var mean = [Float](repeating: 0, count: count)
        var k = 1 / Float(l.frames)
        var n = Int32(count)
        vDSP_vsmul(l.sum, 1, &k, &mean, 1, vDSP_Length(count))
        vvsqrtf(&mean, mean, &n)
        var lo: Float = 0, hi: Float = 255
        vDSP_vclip(mean, 1, &lo, &hi, &mean, 1, vDSP_Length(count))
        var bytes = [UInt8](repeating: 0, count: count)
        vDSP_vfixru8(mean, 1, &bytes, 1, vDSP_Length(count))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        return CGImage(width: l.width, height: l.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: l.rowBytes, space: space,
                       bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // MARK: Tempi veri

    /// Regola il telefono sul tempo scelto, pareggiando con la sensibilità, e aspetta che sia così. Da chiamare sulla coda della sessione.
    /// - Returns: quello che si è potuto fare, oppure nil se si scatta come sempre.
    private func holdShutter(_ seconds: Double, on d: AVCaptureDevice) -> TrueShutter.Plan? {
        guard d.isExposureModeSupported(.custom) else {
            Diario.shared.note("tempi veri: questo obiettivo non li permette")
            return nil
        }
        let f = d.activeFormat
        guard let plan = TrueShutter.plan(wanted: seconds, nowDuration: CMTimeGetSeconds(d.exposureDuration), nowISO: Double(d.iso),
                                          offset: Double(d.exposureTargetOffset),
                                          minDuration: CMTimeGetSeconds(f.minExposureDuration), maxDuration: CMTimeGetSeconds(f.maxExposureDuration),
                                          minISO: Double(f.minISO), maxISO: Double(f.maxISO)),
              (try? d.lockForConfiguration()) != nil else { return nil }
        let set = DispatchSemaphore(value: 0)
        let refused = RLTentare {
            d.setExposureModeCustom(duration: CMTime(seconds: plan.duration, preferredTimescale: 1_000_000), iso: Float(plan.iso)) { _ in set.signal() }
        }
        d.unlockForConfiguration()
        if let refused {
            Diario.shared.note("tempi veri rifiutati: \(refused)")
            releaseShutter(force: true)
            return nil
        }
        customSince = Date()
        // lo scatto parte quando il telefono espone davvero così; se non lo conferma in tempo si scatta lo stesso
        let late = set.wait(timeout: .now() + 0.4) == .timedOut
        Diario.shared.note(String(format: "tempi veri: chiesto 1/%.0f, il telefono espone 1/%.0f a %.0f ISO, da recuperare %.1f stop%@",
                                  1 / seconds, 1 / plan.duration, plan.iso, plan.lift, late ? " (conferma in ritardo)" : ""))
        return plan
    }

    /// Finito lo scatto il telefono torna a esporre da solo. Da chiamare sulla coda della sessione.
    /// - Parameter olderThan: lascia stare una regolazione più recente di così (è quella di uno scatto che sta partendo).
    private func releaseShutter(force: Bool = false, olderThan: TimeInterval = 0) {
        guard force || customSince.map({ Date().timeIntervalSince($0) >= olderThan }) == true else { return }
        customSince = nil
        guard let d = current, (try? d.lockForConfiguration()) != nil else { return }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        d.unlockForConfiguration()
    }

    /// - Parameter detail: quanto il fotogramma verrà ancora ritagliato dopo lo zoom: decide quanto grande chiedere la fotografia.
    /// - Parameter flash: fa scattare il lampo del telefono, dove c'è.
    /// - Parameter shutter: tempi veri: il telefono espone per questo tempo, in secondi. Vuoto = sceglie lui.
    func capture(detail: Double, quiet: Bool = false, flash: Bool = false, shutter: Double? = nil) async throws -> CapturedPhoto {
        if demoImage != nil {
            let f = field()
            var photo = CapturedPhoto(data: nil, image: demoFrame, extraRotation: demoExtra, tanHalfLong: f.tan, zoom: f.zoom)
            #if DEBUG
            if let debugScene { photo.image = debugScene }
            if ProcessInfo.processInfo.environment["RULLINO_DEMO_DEPTH"] != nil, wantsDepthDemo { photo.depth = DepthMap.demo() }
            #endif
            return photo
        }
        return try await withCheckedThrowingContinuation { cont in
            sessionQueue.async {
                guard self.configured, self.session.isRunning, let m = self.active, let device = self.current else {
                    cont.resume(throwing: CameraError.notReady)
                    return
                }
                // il campo dello scatto è quello che la fotocamera sta consegnando adesso, zoom compreso
                var field = self.field()
                let extra = (Int((self.rotation?.videoRotationAngleForHorizonLevelCapture ?? 90).rounded()) - 90 + 360) % 360
                let focus = self.focusPoint
                var lift = 0.0
                if let shutter, !flash { lift = self.holdShutter(shutter, on: device)?.lift ?? 0 }

                /// Prepara e fa partire lo scatto. Restituisce il motivo, se AVFoundation lo rifiuta.
                func fire(depth: Bool) -> String? {
                    let settings: AVCapturePhotoSettings
                    if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                        settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                    } else {
                        settings = AVCapturePhotoSettings()
                    }
                    let id = settings.uniqueID
                    let taken = lift
                    let delegate = PhotoDelegate(depth: depth, focus: focus) { [weak self] result in
                        self?.sessionQueue.async {
                            self?.delegates[id] = nil
                            self?.releaseShutter()
                        }
                        switch result {
                        case .success(let shot):
                            cont.resume(returning: CapturedPhoto(data: shot.data, image: nil, extraRotation: extra, tanHalfLong: field.tan,
                                                                 depth: shot.depth, zoom: field.zoom, lift: taken))
                        case .failure(let e):
                            cont.resume(throwing: e)
                        }
                    }
                    // l'otturatore si è chiuso: il telefono può tornare a esporre da solo, senza aspettare che la fotografia sia pronta
                    delegate.captured = { [weak self] in self?.sessionQueue.async { self?.releaseShutter() } }
                    let refused = RLTentare {
                        // coi tempi veri serve una posa sola: più pose fuse insieme cancellerebbero il mosso che si è voluto
                        settings.photoQualityPrioritization = self.customSince != nil ? .speed : .balanced
                        settings.flashMode = flash && self.photoOutput.supportedFlashModes.contains(.on) ? .on : .off
                        // il «clic» di sistema si può togliere solo dove iOS lo consente (non in Giappone o in Corea)
                        if quiet, #available(iOS 18.0, macCatalyst 18.0, *), self.photoOutput.isShutterSoundSuppressionSupported {
                            settings.isShutterSoundSuppressionEnabled = true
                        }
                        // mai più grande di quanto l'uscita, così com'è configurata adesso, sa dare
                        let limit = self.photoOutput.maxPhotoDimensions
                        let device = self.current ?? device
                        let dims = device.activeFormat.supportedMaxPhotoDimensions
                            .filter { $0.width <= limit.width && $0.height <= limit.height }
                            .sorted { $0.width < $1.width }
                        // la più piccola che dà al fotogramma i pixel veri che servono alla stampa
                        let long = PhoneZoom.photoLong(options: dims.map { Double(max($0.width, $0.height)) }, zoom: field.zoom, residual: detail,
                                                       natives: device.activeFormat.secondaryNativeResolutionZoomFactors.map { Double($0) })
                        if let chosen = dims.first(where: { Double(max($0.width, $0.height)) == long }) ?? dims.last {
                            settings.maxPhotoDimensions = chosen
                        }
                        if depth {
                            settings.isDepthDataDeliveryEnabled = true
                            settings.isDepthDataFiltered = true
                            settings.embedsDepthDataInPhoto = false
                        }
                        self.delegates[id] = delegate
                        self.photoOutput.capturePhoto(with: settings, delegate: delegate)
                    }
                    if refused != nil { self.delegates[id] = nil }
                    return refused
                }

                if self.depthOn, !self.depthBroken, !self.depthSuspended, self.photoOutput.isDepthDataDeliveryEnabled {
                    if fire(depth: true) == nil { return }
                    // questo telefono non regge lo scatto con la profondità: da qui in poi se ne fa a meno
                    Diario.shared.note("scatto con le distanze rifiutato: da qui in poi se ne fa a meno")
                    self.depthBroken = true
                    self.activate(m)
                    // la fotocamera è cambiata: campo e zoom sono i suoi, e il tempo va chiesto di nuovo
                    field = self.field()
                    self.customSince = nil
                    if let shutter, !flash, let again = self.current { lift = self.holdShutter(shutter, on: again)?.lift ?? 0 }
                }
                if let reason = fire(depth: false) {
                    self.releaseShutter(force: true)
                    Diario.shared.note("scatto rifiutato: \(reason)")
                    cont.resume(throwing: CameraError.capture(reason))
                }
            }
        }
    }

    #if DEBUG
    /// Nelle prove la profondità finta segue l'interruttore, come quella vera.
    private var wantsDepthDemo: Bool { sessionQueue.sync { wantsDepth } }
    #endif

    /// Collega una fotocamera alla sessione al posto di quella che c'era.
    /// - Returns: false se non si è potuto, e in quel caso la sessione resta senza ingresso.
    private func connect(_ device: AVCaptureDevice, depth: Bool) -> Bool {
        guard let newInput = try? AVCaptureDeviceInput(device: device) else { return false }
        var ok = false
        var depthReady = false
        let failure = RLTentare {
            self.session.beginConfiguration()
            // la profondità si spegne prima di staccare la fotocamera che la dava
            if self.depthLive {
                self.session.removeOutput(self.depthOutput)
                self.depthLive = false
            }
            if self.photoOutput.isDepthDataDeliveryEnabled { self.photoOutput.isDepthDataDeliveryEnabled = false }
            if let old = self.input { self.session.removeInput(old) }
            self.input = nil
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.input = newInput
                ok = true
                if depth, self.photoOutput.isDepthDataDeliverySupported {
                    self.photoOutput.isDepthDataDeliveryEnabled = true
                    depthReady = true
                    // le stesse distanze, in diretta, per il telemetro: se non si può se ne fa a meno
                    if !self.depthLiveRefused {
                        let refused = RLTentare {
                            guard self.session.canAddOutput(self.depthOutput) else { return }
                            self.session.addOutput(self.depthOutput)
                            self.depthOutput.isFilteringEnabled = false
                            self.depthOutput.alwaysDiscardsLateDepthData = true
                            self.depthOutput.setDelegate(self, callbackQueue: self.depthQueue)
                            self.depthLive = true
                        }
                        if let refused {
                            self.depthLiveRefused = true
                            self.depthLive = false
                            Diario.shared.note("le distanze in diretta non si collegano: \(refused)")
                        }
                    }
                }
                // ogni fotogramma porta con sé il proprio campo, dove il telefono lo sa dire
                if let c = self.videoOutput.connection(with: .video), c.isCameraIntrinsicMatrixDeliverySupported {
                    _ = RLTentare { c.isCameraIntrinsicMatrixDeliveryEnabled = true }
                }
            }
            self.session.commitConfiguration()
        }
        if let failure {
            Diario.shared.note("collegamento a \(Self.name(device))\(depth ? " con le distanze" : "") rifiutato: \(failure)")
            // la configurazione è rimasta a metà: la si chiude, e della profondità non ci si fida più
            _ = RLTentare { self.session.commitConfiguration() }
            if depth { depthBroken = true }
            ok = false
        }
        // chiesta la profondità e non avuta: questa fotocamera non serve
        if ok, depth, !depthReady { ok = false }
        current = ok ? device : nil
        depthOn = ok && depthReady
        if !depthOn { depthLive = false }
        focusLock.lock()
        sensed = nil
        focusLock.unlock()
        Diario.shared.fact("telemetro", depthLive ? "sensore delle distanze in diretta" : "posizione della lente")
        return ok
    }
}

extension CameraController: AVCaptureDepthDataOutputDelegate {
    /// Una mappa delle distanze in diretta: se ne legge soltanto il centro, dove guarda l'aiuto di messa a fuoco.
    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData, timestamp: CMTime,
                         connection: AVCaptureConnection) {
        depthFrames += 1
        // qualche volta al secondo basta
        guard depthFrames % 3 == 0 else { return }
        var seen: Double?
        // servono metri veri: la profondità «relativa» delle fotocamere doppie non lo è
        if depthData.depthDataAccuracy == .absolute {
            let data = depthData.depthDataType == kCVPixelFormatType_DisparityFloat32
                ? depthData : depthData.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32)
            let map = data.depthDataMap
            if CVPixelBufferGetPixelFormatType(map) == kCVPixelFormatType_DisparityFloat32 {
                CVPixelBufferLockBaseAddress(map, .readOnly)
                let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
                if w >= 16, h >= 16, let base = CVPixelBufferGetBaseAddress(map) {
                    let stride = CVPixelBufferGetBytesPerRow(map)
                    // il centro è il centro comunque sia girato il telefono
                    let half = max(2, Int(Double(min(w, h)) * 0.06))
                    var window: [Float] = []
                    window.reserveCapacity((2 * half + 1) * (2 * half + 1))
                    for y in (h / 2 - half)...(h / 2 + half) {
                        let row = base.advanced(by: y * stride).assumingMemoryBound(to: Float32.self)
                        for x in (w / 2 - half)...(w / 2 + half) { window.append(row[x]) }
                    }
                    seen = ManualFocus.sensed(window)
                }
                CVPixelBufferUnlockBaseAddress(map, .readOnly)
            }
        }
        focusLock.lock()
        sensed = seen.map { ($0, CFAbsoluteTimeGetCurrent()) }
        focusLock.unlock()
        if !depthNoted {
            depthNoted = true
            let map = depthData.depthDataMap
            Diario.shared.fact("distanze in diretta", "mappa \(CVPixelBufferGetWidth(map))×\(CVPixelBufferGetHeight(map)), "
                               + (depthData.depthDataAccuracy == .absolute ? "metri veri" : "solo relative: non servono"))
        }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if let long { accumulate(pb, into: long) }
        onFrame?(pb, fieldTan(sampleBuffer, pb))
        frameCount += 1
        // rete di sicurezza dei tempi veri: se uno scatto non ha rimesso l'esposizione automatica, la si rimette qui
        if frameCount % 45 == 0 { sessionQueue.async { self.releaseShutter(olderThan: 4) } }
        if frameCount % 6 == 0, let d = current {
            let t = CMTimeGetSeconds(d.exposureDuration)
            let n = Double(d.lensAperture)
            let iso = Double(d.iso)
            if t > 0, n > 0, iso > 0 {
                // quanto l'automatismo del telefono è ancora lontano dal suo obiettivo
                let offset = Double(d.exposureTargetOffset)
                onMeter?(log2(n * n / t) - log2(iso / 100) + (offset.isFinite ? offset : 0))
            }
        }
        if frameCount % 3 == 0, let d = current { readFocus(d) }
    }

    /// Legge dove si è fermata la lente del telefono. Serve sempre a imparare dove cade l'infinito sulla sua corsa;
    /// col fuoco a mano serve anche da telemetro. Dalla coda video.
    private func readFocus(_ d: AVCaptureDevice) {
        // il sensore delle distanze, quando c'è, misura quello che sta al centro senza passare dalla lente
        focusLock.lock()
        let fresh = sensed.flatMap { CFAbsoluteTimeGetCurrent() - $0.at < 0.7 ? $0.diopters : nil }
        focusLock.unlock()
        if let fresh { onFocus?(fresh, ManualFocus.sensorTolerance(fresh)) }
        let near = Double(d.minimumFocusDistance) / 1000
        // un obiettivo a fuoco fisso, o che non dichiara la sua distanza minima, non sa dire niente
        guard near > 0, d.isFocusModeSupported(.continuousAutoFocus) else {
            if fresh == nil { onFocus?(nil, ManualFocus.tolerance(minimumFocus: 0)) }
            return
        }
        // mentre la lente si muove la distanza non è ancora quella: si aspetta che si fermi
        guard !d.isAdjustingFocus else {
            lastLens = -1
            return
        }
        let p = Double(d.lensPosition)
        let still = abs(p - lastLens) < 0.004
        lastLens = p
        // al buio l'autofocus si ferma dove capita: quelle letture non insegnano niente
        let lit = d.exposureTargetOffset > -1.5
        let key = Self.scaleKey(d)
        focusLock.lock()
        var scale = lensScales[key] ?? Self.storedScale(key)
        if still, lit {
            scale.observe(p)
            unsavedLens += 1
        }
        lensScales[key] = scale
        let infinity = scale.infinity
        let count = Int(scale.total)
        lensSeen = (key, p, infinity, near, count, fresh)
        focusLock.unlock()
        if unsavedLens >= 300 {
            unsavedLens = 0
            Self.store(scale, key)
        }
        let rounded = Int((infinity * 100).rounded())
        if notedInfinity[key] != rounded, count >= 120 || notedInfinity[key] == nil {
            notedInfinity[key] = rounded
            Diario.shared.fact("scala del fuoco · \(key)", String(format: "infinito a %.2f della corsa della lente (%d letture) · distanza minima %.2f m",
                                                                  infinity, count, near))
        }
        if fresh == nil {
            onFocus?(LensScale.diopters(position: p, minimumFocus: near, infinity: infinity), ManualFocus.tolerance(minimumFocus: near))
        }
    }

    /// La gemella con il LiDAR è lo stesso obiettivo principale: la lente è una sola.
    private static func scaleKey(_ d: AVCaptureDevice) -> String {
        d.deviceType == .builtInLiDARDepthCamera ? "principale" : name(d)
    }

    private static func storedScale(_ key: String) -> LensScale {
        guard let data = UserDefaults.standard.data(forKey: "fuoco.scala." + key),
              let scale = try? JSONDecoder().decode(LensScale.self, from: data) else { return LensScale() }
        return scale
    }

    private static func store(_ scale: LensScale, _ key: String) {
        if let data = try? JSONEncoder().encode(scale) { UserDefaults.standard.set(data, forKey: "fuoco.scala." + key) }
    }

    /// Quello che il telefono sa del suo fuoco in questo momento, per il diario.
    var focusReport: String? {
        focusLock.lock()
        defer { focusLock.unlock() }
        guard let s = lensSeen else { return nil }
        let lens = LensScale.diopters(position: s.position, minimumFocus: s.near, infinity: s.infinity)
        var text = String(format: "%@, lente a %.3f (%@ m), infinito a %.2f (%d letture), minima %.2f m", s.name, s.position,
                          ManualFocus.reading(ManualFocus.meters(lens)), s.infinity, s.count, s.near)
        if let d = s.sensed { text += ", sensore " + ManualFocus.reading(ManualFocus.meters(d)) + " m" }
        return text
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    struct Shot {
        var data: Data
        var depth: DepthMap?
    }
    private let done: (Result<Shot, Error>) -> Void
    /// Lo scatto porta con sé la mappa delle distanze.
    private let depth: Bool
    /// Il punto toccato per mettere a fuoco, se ce n'è uno.
    private let focus: CGPoint?
    private var finished = false
    /// Chiamata quando l'esposizione è stata fatta, prima che la fotografia sia pronta.
    var captured: (() -> Void)?

    init(depth: Bool, focus: CGPoint?, done: @escaping (Result<Shot, Error>) -> Void) {
        self.depth = depth
        self.focus = focus
        self.done = done
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard !finished else { return }
        finished = true
        if let error {
            done(.failure(CameraError.capture(error.localizedDescription)))
        } else if let data = photo.fileDataRepresentation() {
            done(.success(Shot(data: data, depth: depth ? DepthMap(photo: photo, chosen: focus) : nil)))
        } else {
            done(.failure(CameraError.noData))
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        captured?()
        captured = nil
    }

    /// Se lo scatto fallisce prima di produrre un'immagine, il primo metodo non arriva mai: si chiude qui.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        guard !finished else { return }
        finished = true
        done(.failure(error.map { CameraError.capture($0.localizedDescription) } ?? CameraError.noData))
    }
}

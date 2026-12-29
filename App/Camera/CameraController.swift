import Accelerate
import AVFoundation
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
    /// Campo dell'obiettivo in uso.
    @Published private(set) var tanHalfLong: Double = 17.31 / 26
    /// Rotazione oraria che raddrizza l'immagine verticale: 0 col telefono dritto, 90/180/270 se è girato.
    @Published private(set) var extraRotation: Int = 0
    /// Il telefono ha un sensore che misura le distanze (LiDAR).
    @Published private(set) var canMeasureDepth = false

    /// Chiamata sulla coda video a ogni fotogramma (già ruotato in verticale).
    var onFrame: ((CVPixelBuffer) -> Void)?
    /// Chiamata sulla coda video qualche volta al secondo con l'EV della scena riferito a ISO 100.
    var onMeter: ((Double) -> Void)?
    /// Immagine fissa usata quando non c'è una fotocamera (simulatore).
    private(set) var demoImage: CGImage?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "rullino.sessione")
    private let videoQueue = DispatchQueue(label: "rullino.video", qos: .userInteractive)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()

    private struct Module {
        let device: AVCaptureDevice
        let tan: Double
        /// Lo stesso obiettivo visto insieme al sensore di profondità, se il telefono ce l'ha.
        var twin: AVCaptureDevice? = nil
    }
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
    /// Si vogliono le distanze misurate (lo dice AppState, prima ancora che la sessione parta).
    private var wantsDepth = false
    private var input: AVCaptureDeviceInput?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    private var delegates: [Int64: PhotoDelegate] = [:]
    private var frameCount = 0
    private var configured = false
    private var wantedTan: Double?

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

    private func startDemo() {
        demoImage = Self.loadDemoImage()
        DispatchQueue.main.async {
            self.moduleTans = [17.31 / 13, 17.31 / 26, 17.31 / 77]
            self.tanHalfLong = 17.31 / 26
            self.canMeasureDepth = ProcessInfo.processInfo.environment["RULLINO_DEMO_DEPTH"] != nil
            self.status = .demo
        }
    }

    /// Nel simulatore: l'immagine indicata da RULLINO_DEMO_IMAGE, altrimenti una scena di prova disegnata.
    private static func loadDemoImage() -> CGImage? {
        if let path = ProcessInfo.processInfo.environment["RULLINO_DEMO_IMAGE"],
           let img = UIImage(contentsOfFile: path)?.cgImage {
            // la si porta a 3:4 verticale, come un fotogramma della fotocamera
            let w = img.width, h = img.height
            let side = min(w, h * 3 / 4)
            let rect = CGRect(x: (w - side) / 2, y: (h - side * 4 / 3) / 2, width: side, height: side * 4 / 3)
            return img.cropping(to: rect) ?? img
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
            return Module(device: d, tan: tan(Double(fov) * .pi / 360))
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

        let tans = modules.map(\.tan)
        DispatchQueue.main.async { self.moduleTans = tans }

        let first = pick(wantedTan) ?? modules.first { $0.device.deviceType == .builtInWideAngleCamera } ?? modules[0]
        activate(first)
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

    /// Passa all'obiettivo del telefono con il campo indicato (uno dei valori di `moduleTans`).
    func use(tan: Double) {
        sessionQueue.async {
            self.wantedTan = tan
            guard self.configured, let m = self.pick(tan), m.device != self.active?.device else { return }
            self.activate(m)
        }
    }

    /// Accende o spegne la misura delle distanze (serve allo sfocato dell'ottica).
    func measureDepth(_ on: Bool) {
        sessionQueue.async {
            guard self.wantsDepth != on else { return }
            self.wantsDepth = on
            guard self.configured, let m = self.active, m.twin != nil else { return }
            self.activate(m)
        }
    }

    private func activate(_ m: Module) {
        // prima la gemella con la profondità, se serve e se il telefono la regge; altrimenti la fotocamera semplice
        if wantsDepth, !depthBroken, let twin = m.twin, connect(twin, depth: true) {
            active = m
        } else if connect(m.device, depth: false) {
            active = m
        } else if let previous = active {
            // non si è riusciti a cambiare: si torna a quella di prima
            _ = connect(previous.device, depth: false)
        }

        if let d = current {
            // senza il permesso di configurarla, la fotocamera si lascia com'è: toccarla lo stesso farebbe chiudere l'app
            if (try? d.lockForConfiguration()) != nil {
                if d.activeFormat.supportedColorSpaces.contains(.sRGB) { d.activeColorSpace = .sRGB }
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                d.isSubjectAreaChangeMonitoringEnabled = false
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
        let tan = active?.tan ?? m.tan
        DispatchQueue.main.async { self.tanHalfLong = tan }
    }

    // MARK: - Fuoco

    /// Mette a fuoco ed espone sul punto indicato (coordinate 0…1 del fotogramma verticale, origine in alto a sinistra).
    func focus(at p: CGPoint) {
        sessionQueue.async {
            guard let d = self.current else { return }
            self.focusPoint = p
            // il sensore è orizzontale: il fotogramma verticale è ruotato di 90° in senso orario
            let poi = CGPoint(x: p.y, y: 1 - p.x)
            guard (try? d.lockForConfiguration()) != nil else { return }
            if d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.autoFocus) {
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
        if let demo = demoImage {
            return CapturedPhoto(data: nil, image: demo, extraRotation: 0, tanHalfLong: 17.31 / 26)
        }
        let image: CGImage? = await withCheckedContinuation { cont in
            videoQueue.async {
                let l = self.long
                self.long = nil
                cont.resume(returning: l.flatMap(Self.image(from:)))
            }
        }
        let extra = (Int((rotation?.videoRotationAngleForHorizonLevelCapture ?? 90).rounded()) - 90 + 360) % 360
        let tan = active?.tan ?? tanHalfLong
        sessionQueue.async {
            if let d = self.current, (try? d.lockForConfiguration()) != nil {
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                d.unlockForConfiguration()
            }
        }
        guard let image else { throw CameraError.noData }
        return CapturedPhoto(data: nil, image: image, extraRotation: extra, tanHalfLong: tan)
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

    /// - Parameter detail: quante volte il fotogramma verrà ingrandito dal ritaglio; oltre 1,4 si chiede la massima risoluzione.
    /// - Parameter flash: fa scattare il lampo del telefono, dove c'è.
    func capture(detail: Double, quiet: Bool = false, flash: Bool = false) async throws -> CapturedPhoto {
        if let demo = demoImage {
            var photo = CapturedPhoto(data: nil, image: demo, extraRotation: 0, tanHalfLong: 17.31 / 26)
            #if DEBUG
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
                let extra = (Int((self.rotation?.videoRotationAngleForHorizonLevelCapture ?? 90).rounded()) - 90 + 360) % 360
                let focus = self.focusPoint

                /// Prepara e fa partire lo scatto. Restituisce il motivo, se AVFoundation lo rifiuta.
                func fire(depth: Bool) -> String? {
                    let settings: AVCapturePhotoSettings
                    if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                        settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                    } else {
                        settings = AVCapturePhotoSettings()
                    }
                    let id = settings.uniqueID
                    let delegate = PhotoDelegate(depth: depth, focus: focus) { [weak self] result in
                        self?.sessionQueue.async { self?.delegates[id] = nil }
                        switch result {
                        case .success(let shot):
                            cont.resume(returning: CapturedPhoto(data: shot.data, image: nil, extraRotation: extra, tanHalfLong: m.tan,
                                                                 depth: shot.depth))
                        case .failure(let e):
                            cont.resume(throwing: e)
                        }
                    }
                    let refused = RLTentare {
                        settings.photoQualityPrioritization = .balanced
                        settings.flashMode = flash && self.photoOutput.supportedFlashModes.contains(.on) ? .on : .off
                        // il «clic» di sistema si può togliere solo dove iOS lo consente (non in Giappone o in Corea)
                        if quiet, #available(iOS 18.0, macCatalyst 18.0, *), self.photoOutput.isShutterSoundSuppressionSupported {
                            settings.isShutterSoundSuppressionEnabled = true
                        }
                        // mai più grande di quanto l'uscita, così com'è configurata adesso, sa dare
                        let limit = self.photoOutput.maxPhotoDimensions
                        let dims = device.activeFormat.supportedMaxPhotoDimensions
                            .filter { $0.width <= limit.width && $0.height <= limit.height }
                            .sorted { $0.width < $1.width }
                        if let chosen = detail > 1.4 ? dims.last : (dims.first { $0.width >= 3800 } ?? dims.last) {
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

                if self.depthOn, !self.depthBroken, self.photoOutput.isDepthDataDeliveryEnabled {
                    if fire(depth: true) == nil { return }
                    // questo telefono non regge lo scatto con la profondità: da qui in poi se ne fa a meno
                    self.depthBroken = true
                    self.activate(m)
                }
                if let reason = fire(depth: false) {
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
                }
            }
            self.session.commitConfiguration()
        }
        if failure != nil {
            // la configurazione è rimasta a metà: la si chiude, e della profondità non ci si fida più
            _ = RLTentare { self.session.commitConfiguration() }
            if depth { depthBroken = true }
            ok = false
        }
        // chiesta la profondità e non avuta: questa fotocamera non serve
        if ok, depth, !depthReady { ok = false }
        current = ok ? device : nil
        depthOn = ok && depthReady
        return ok
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if let long { accumulate(pb, into: long) }
        onFrame?(pb)
        frameCount += 1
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

    /// Se lo scatto fallisce prima di produrre un'immagine, il primo metodo non arriva mai: si chiude qui.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        guard !finished else { return }
        finished = true
        done(.failure(error.map { CameraError.capture($0.localizedDescription) } ?? CameraError.noData))
    }
}

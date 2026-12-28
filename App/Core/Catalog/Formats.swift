import Foundation

/// Geometria del fotogramma. Misure in millimetri: `w` è il lato lungo.
public struct FilmFormat: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let size: String
    public let w: Double
    public let h: Double
    public let frames: Int

    public var diagonal: Double { (w * w + h * h).squareRoot() }
    /// Rapporto lato lungo / lato corto.
    public var aspect: Double { w / h }
    /// Focale equivalente 35mm di una focale reale su questo formato.
    public func equivFocal(_ focal: Double) -> Double { focal * 43.27 / diagonal }
}

public enum Formats {
    public static let all: [FilmFormat] = [
        .init(id: "135", name: "35mm", size: "24×36", w: 36, h: 24, frames: 36),
        .init(id: "135-half", name: "Mezzo formato", size: "18×24", w: 24, h: 18, frames: 72),
        .init(id: "135-pano", name: "Panoramico 35mm", size: "24×65", w: 65, h: 24, frames: 21),
        .init(id: "645", name: "6×4,5", size: "56×41,5", w: 56, h: 41.5, frames: 15),
        .init(id: "66", name: "6×6", size: "56×56", w: 56, h: 56, frames: 12),
        .init(id: "67", name: "6×7", size: "56×69,5", w: 69.5, h: 56, frames: 10),
        .init(id: "69", name: "6×9", size: "56×84", w: 84, h: 56, frames: 8),
        .init(id: "612", name: "6×12", size: "56×112", w: 112, h: 56, frames: 6),
        .init(id: "617", name: "6×17", size: "56×168", w: 168, h: 56, frames: 4),
        .init(id: "4x5", name: "Grande formato 4×5", size: "96×120", w: 120, h: 96, frames: 2),
        .init(id: "8x10", name: "Grande formato 8×10", size: "194×245", w: 245, h: 194, frames: 2),
        .init(id: "110", name: "110 Pocket", size: "13×17", w: 17, h: 13, frames: 24),
        .init(id: "polaroid", name: "Polaroid", size: "79×79", w: 79, h: 79, frames: 8),
        .init(id: "instax-mini", name: "Instax Mini", size: "46×62", w: 62, h: 46, frames: 10),
        .init(id: "instax-square", name: "Instax Square", size: "62×62", w: 62, h: 62, frames: 10),
        .init(id: "instax-wide", name: "Instax Wide", size: "62×99", w: 99, h: 62, frames: 10),
        .init(id: "pack", name: "Pack film", size: "73×95", w: 95, h: 73, frames: 10),
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func get(_ id: String) -> FilmFormat { byID[id] ?? all[0] }
}

/// Tipi fisici di pellicola: ciò che si carica nella fotocamera.
public enum FilmTypes {
    public static let names: [String: String] = [
        "135": "Rullino 35mm",
        "120": "Rullo 120",
        "4x5": "Pellicola piana 4×5",
        "8x10": "Pellicola piana 8×10",
        "110": "Cartuccia 110",
        "sx70": "Polaroid SX‑70",
        "600": "Polaroid 600",
        "itype": "Polaroid i‑Type",
        "instax-mini": "Instax Mini",
        "instax-square": "Instax Square",
        "instax-wide": "Instax Wide",
        "pack": "Pack film a strappo",
    ]
    public static func name(_ id: String) -> String { names[id] ?? id }
}

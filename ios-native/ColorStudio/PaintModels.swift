import SwiftUI

enum PaintMaterial: String, Codable, CaseIterable, Identifiable {
    case pencil = "Pencil", crayon = "Crayon", pastel = "Pastel", watercolor = "Watercolor", oil = "Oil", acrylic = "Acrylic"
    case charcoal = "Charcoal", chalk = "Chalk", gouache = "Gouache", marker = "Marker", ink = "Ink", spray = "Spray", sponge = "Sponge"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .pencil: "pencil"; case .crayon: "pencil.tip"; case .pastel: "highlighter"; case .watercolor: "drop.fill"; case .oil: "paintbrush.pointed.fill"; case .acrylic: "paintbrush.fill"; case .charcoal: "pencil.tip.crop.circle"; case .chalk: "pencil.tip"; case .gouache: "paintbrush"; case .marker: "highlighter"; case .ink: "pencil.tip.crop.circle.fill"; case .spray: "sprinkler.and.droplets"; case .sponge: "square.dotted" }
    }
    var variants: [String] {
        switch self {
        case .pencil: ["Soft Graphite", "Fine Point", "Broad Shade", "Colour Pencil", "Sharp Colour Pencil"]
        case .crayon: ["Wax Stick", "Soft Wax", "Wide Crayon"]
        case .pastel: ["Soft Pastel", "Chalk", "Broad Pastel", "Oil Pastel", "Square Pastel"]
        case .watercolor: ["Round Wash", "Dry Brush", "Fine Detail", "High Pigment", "Calligraphy Wash", "Flowing Wash", "Speckled Wash"]
        case .oil: ["Round Bristle", "Palette Knife", "Fine Bristle", "Thick Oil", "Thin Oil", "Rich Oil", "Rough Knife"]
        case .acrylic: ["Flat Brush", "Dry Acrylic", "Detail Brush"]
        case .charcoal: ["Vine Charcoal", "Compressed Charcoal", "Charcoal Edge"]
        case .chalk: ["Soft Chalk", "Chalk Edge", "Broad Chalk"]
        case .gouache: ["Opaque Round", "Flat Gouache", "Dry Gouache"]
        case .marker: ["Round Marker", "Chisel Marker", "Fine Marker"]
        case .ink: ["Dip Pen", "Calligraphy Pen", "Ink Brush"]
        case .spray: ["Soft Airbrush", "Fine Mist", "Speckled Spray"]
        case .sponge: ["Soft Sponge", "Stipple Sponge", "Coarse Sponge"]
        }
    }
}
enum PaperKind: String, Codable, CaseIterable, Identifiable {
    case smooth = "Smooth", watercolor = "Watercolor", canvas = "Canvas", kraft = "Kraft"
    case board = "Board", wave = "Wave Paper", graph = "Graph Paper", rawCanvas = "Raw Canvas"
    case weave = "Woven Paper", hemp = "Hemp Pattern", circles = "Circle Pattern", overlappingCircles = "Overlapping Circles"
    case sugar = "Sugar Paper", dotted = "Dot Grid", squared = "Square Grid", heavyCanvas = "Heavy Canvas"
    case roughCanvas = "Rough Canvas", lined = "Lined Paper", lightBrown = "Light Brown", isometric = "Isometric Grid"
    // Printed ink is a visual paper design, never a height/absorbency map.
    var hasPrintedPattern:Bool {
        switch self {
        case .graph,.squared,.lined,.dotted,.isometric,.wave,.hemp,.circles,.overlappingCircles: return true
        default: return false
        }
    }
    var id: String { rawValue }
    var base: UIColor {
        switch self {
        case .kraft: return UIColor(red:0.85,green:0.75,blue:0.59,alpha:1)
        case .lightBrown: return UIColor(red:0.94,green:0.87,blue:0.75,alpha:1)
        case .board: return UIColor(red:0.86,green:0.83,blue:0.76,alpha:1)
        case .rawCanvas: return UIColor(red:0.91,green:0.88,blue:0.78,alpha:1)
        case .sugar: return UIColor(red:0.88,green:0.91,blue:0.94,alpha:1)
        default: return .white
        }
    }
}
struct PaintLayer: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = "My Colors"
    var png: Data?
    var paperRenderingVersion: Int?
    var replayBase: Data?
    var strokes: [PaintStroke]?
    var visible = true
    var locked = false
    var opacity = 1.0
}
struct SavedPalette: Codable, Identifiable {
    var id = UUID()
    var name: String
    var colors: [PhotoColor]
}
struct StudioPreferences: Codable {
    var fingerDrawing = true
    var stayInside = true
    var leftHanded = false
    var defaultDifficulty = 2
    var sounds = false
    var brushSoundsEnabled: Bool?
}
struct PageExportOptions {
    var outlinesOnly = false
    var includePaper = true
    var includeNumbers = false
    var transparent = false
    var includeTexture = true
}

// Original procedural surface: stable in canvas coordinates, so pigment catches
// the same ridges on successive strokes instead of shimmering random noise.
extension PaperKind {
    func tooth(x: CGFloat, y: CGFloat) -> CGFloat {
        let ix = Int(floor(x)) & 127, iy = Int(floor(y)) & 127
        if let heights=Self.sourceHeights[self] { return CGFloat(heights[iy*128+ix])/255 }
        let h = ((ix &* 374761393) &+ (iy &* 668265263)) & 0xffff
        let grain = CGFloat(h) / 65535
        let px = CGFloat(ix), py = CGFloat(iy)
        func line(_ value:CGFloat, period:CGFloat, thickness:CGFloat = 0.8)->CGFloat { abs(value-period*(value/period).rounded()) < thickness ? 0.25 : 0.92 }
        switch self {
        case .smooth: return 0.88 + grain * 0.12
        case .canvas: return 0.25 + 0.35 * abs(sin(px * .pi / 4)) + 0.30 * abs(sin(py * .pi / 4)) + grain * 0.1
        case .watercolor: return 0.15 + 0.45 * grain + 0.4 * abs(sin(px * .pi / 16) * cos(py * .pi / 16))
        case .kraft, .lightBrown: return 0.25 + 0.45 * grain + 0.3 * abs(sin(px * .pi / 32 + py * .pi / 2))
        case .board: return 0.65 + grain*0.22 + 0.1*abs(sin(py * .pi / 16))
        case .rawCanvas: return 0.16 + 0.35*abs(sin(px * .pi / 8)) + 0.35*abs(sin(py * .pi / 8)) + grain*0.14
        case .weave: return 0.25 + 0.35*abs(sin((px+py) * .pi / 8)) + 0.25*abs(sin((px-py) * .pi / 8)) + grain*0.15
        case .heavyCanvas: return 0.12 + 0.4*abs(sin(px * .pi / 8)) + 0.32*abs(sin(py * .pi / 8)) + grain*0.16
        case .roughCanvas: return 0.12 + 0.4*abs(sin(px * .pi / 4)) + 0.25*abs(sin(py * .pi / 8)) + grain*0.23
        case .sugar: return 0.2 + 0.7*grain + 0.1*abs(sin(px * .pi / 16))
        case .graph: return min(line(px,period:8,thickness:0.55),line(py,period:8,thickness:0.55))
        case .squared: return min(line(px,period:32),line(py,period:32))
        case .lined: return line(py,period:16)
        case .dotted:
            let dx = px-16*(px/16).rounded(), dy = py-16*(py/16).rounded()
            return hypot(dx,dy) < 1.3 ? 0.2 : 0.95
        case .isometric: return min(line(py,period:16),min(line(px*0.866+py*0.5,period:16),line(px*0.866-py*0.5,period:16)))
        case .circles:
            let dx = px-32*(px/32).rounded(), dy = py-32*(py/32).rounded()
            return abs(hypot(dx,dy)-11)<0.8 ? 0.2 : 0.95
        case .overlappingCircles:
            let dx = px-32*(px/32).rounded(), dy = py-32*(py/32).rounded()
            let dx2 = px-16-32*((px-16)/32).rounded(), dy2 = py-16-32*((py-16)/32).rounded()
            return min(abs(hypot(dx,dy)-16),abs(hypot(dx2,dy2)-16))<0.8 ? 0.2 : 0.95
        case .wave:
            let dx = px-32*(px/32).rounded(), dy = py.truncatingRemainder(dividingBy:16)
            return line(hypot(dx,dy),period:5,thickness:0.6)
        case .hemp: return min(line(px,period:32),min(line(px+py*1.732,period:32),line(px-py*1.732,period:32)))

        }
    }
}

extension PaintMaterial {
    func preferredWidth(for variant:Int) -> Double {
        let widths: [Double]
        switch self {
        case .pencil: widths = [26,9,58,24,8]
        case .crayon: widths = [32,38,64]
        case .pastel: widths = [32,38,64,38,54]
        case .watercolor: widths = [54,42,12,46,38,62,56]
        case .oil: widths = [40,58,14,60,30,44,66]
        case .acrylic: widths = [40,48,12]
        case .charcoal: widths = [24,48,12]
        case .chalk: widths = [30,14,60]
        case .gouache: widths = [40,56,46]
        case .marker: widths = [24,42,8]
        case .ink: widths = [8,32,24]
        case .spray: widths = [70,42,90]
        case .sponge: widths = [64,46,80]
        }
        return widths[min(widths.count-1,max(0,variant))]
    }
    func strokeDescription(for variant:Int) -> String {
        let captions: [String]
        switch self {
        case .pencil: captions = ["Soft textured line", "Precise narrow point", "Broad side shading", "Layered colored lead", "Fine colored lead"]
        case .crayon: captions = ["Grain-catching wax", "Denser wax coverage", "Wide wax marks"]
        case .pastel: captions = ["Powdery pigment", "Chalky coverage", "Broad soft marks", "Rich waxy pigment", "Flat-edged pastel"]
        case .watercolor: captions = ["Translucent wash", "Broken dry edges", "Small watery marks", "Concentrated wash", "Wide calligraphic wash", "Soft flowing color", "Granulated water marks"]
        case .oil: captions = ["Bristle ridges", "Broad knife edge", "Fine bristle marks", "Heavy raised color", "Thin oil glaze", "Dense loaded bristles", "Rough knife ridges"]
        case .acrylic: captions = ["Opaque flat color", "Broken bristle marks", "Controlled details"]
        case .charcoal: captions = ["Light dusty charcoal", "Dense powder marks", "Sharp charcoal edge"]
        case .chalk: captions = ["Soft dry powder", "Narrow chalk line", "Broad dusty stroke"]
        case .gouache: captions = ["Matte opaque paint", "Broad matte coverage", "Dry matte texture"]
        case .marker: captions = ["Even translucent ink", "Broad chisel edge", "Fine marker line"]
        case .ink: captions = ["Crisp pointed line", "Calligraphic edge", "Flowing ink stroke"]
        case .spray: captions = ["Soft sprayed gradient", "Fine scattered droplets", "Large scattered speckles"]
        case .sponge: captions = ["Soft porous texture", "Dotted sponge pigment", "Coarse irregular texture"]
        }
        return captions[min(captions.count-1,max(0,variant))]
    }
}

extension PaperKind {
    var surfaceDescription: String {
        switch self {
        case .smooth: return "Fine, even surface"
        case .watercolor: return "Pitted absorbent grain"
        case .canvas: return "Crosswoven fabric"
        case .kraft: return "Warm fibrous paper"
        case .board: return "Firm, softly textured board"
        case .wave: return "Layered repeating waves"
        case .graph: return "Fine engineering grid"
        case .rawCanvas: return "Natural unprimed weave"
        case .weave: return "Diagonal woven fibers"
        case .hemp: return "Geometric star pattern"
        case .circles: return "Spaced circular pattern"
        case .overlappingCircles: return "Interlocking circular arcs"
        case .sugar: return "Soft colored tooth"
        case .dotted: return "Evenly spaced guide dots"
        case .squared: return "Large square guide grid"
        case .heavyCanvas: return "Deep coarse weave"
        case .roughCanvas: return "Irregular rough fabric"
        case .lined: return "Horizontal guide lines"
        case .lightBrown: return "Light warm paper fibers"
        case .isometric: return "Three-direction drawing grid"
        }
    }
}

// User-provided Art Set package paper resources for the private prototype.
extension PaperKind {
    var sourcePaperName:String {
        switch self {
        case .smooth: "normal"; case .watercolor: "waterColourRough"; case .canvas: "canvas"; case .kraft: "brown"
        case .board: "board"; case .wave: "seigaiha"; case .graph: "graph"; case .rawCanvas: "rawCanvas"
        case .weave: "weave"; case .hemp: "asanoha"; case .circles: "circles"; case .overlappingCircles: "shippo"
        case .sugar: "sugar"; case .dotted: "dotted"; case .squared: "squared"; case .heavyCanvas: "canvasHeavy"
        case .roughCanvas: "roughCanvas"; case .lined: "lined"; case .lightBrown: "light_brown"; case .isometric: "isometric"
        }
    }
    var sourcePaper:UIImage? { Self.sourceImages[self] }
    private static let sourceImages:[PaperKind:UIImage] = Dictionary(uniqueKeysWithValues:allCases.compactMap { kind in
        guard let url=Bundle.main.url(forResource:"paper_"+kind.sourcePaperName,withExtension:"png",subdirectory:"ArtSetPapers"), let image=UIImage(contentsOfFile:url.path) else { return nil }
        return (kind,image)
    })
}

extension PaperKind {
    static let sourceHeights:[PaperKind:[UInt8]] = {
        var result:[PaperKind:[UInt8]] = [:]
        for kind in allCases {
        guard let image=(kind.hasPrintedPattern ? PaperKind.smooth : kind).sourcePaper?.cgImage else { continue }
        var pixels=[UInt8](repeating:255,count:128*128*4)
        pixels.withUnsafeMutableBytes { bytes in
            let c=CGContext(data:bytes.baseAddress,width:128,height:128,bitsPerComponent:8,bytesPerRow:512,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(UIColor.white.cgColor);c.fill(CGRect(x:0,y:0,width:128,height:128))
            c.draw(image,in:CGRect(x:0,y:0,width:128,height:128))
        }
        var values=[UInt8](); values.reserveCapacity(16384)
        for i in 0..<16384 { let offset=i*4; let red=Int(pixels[offset]); let green=Int(pixels[offset+1]); let blue=Int(pixels[offset+2]); values.append(UInt8((red+green+blue)/3)) }
        let low=Int(values.min() ?? 0), high=Int(values.max() ?? 255)
        let subtle=kind.hasPrintedPattern || kind == .smooth
        let heights=values.map { UInt8(max(0,min(255,(Int($0)-low)*(subtle ? 75 : 230)/max(1,high-low)+(subtle ? 180 : 25)))) }
        result[kind]=heights
        }
        return result
    }()
}

// New strokes retain input independently of their cached paper-dependent bitmap.
struct PaintDab: Codable, Hashable { var x:Double; var y:Double; var pressure:Double; var tilt:Double; var time:Double }
struct PaintStroke: Codable, Hashable {
    var material:PaintMaterial; var variant:Int; var sourceID:String?; var tool:String
    var color:[Double]; var width:Double; var opacity:Double; var water:Double; var load:Double
    var region:Int?; var seed:UInt64; var dabs:[PaintDab]=[]; var settlingFrames=0
}

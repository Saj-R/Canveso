import UIKit
import PencilKit

enum ArtworkRenderer {
    static let size = CGSize(width: 1200, height: 1600)
    static let rect = CGRect(origin: .zero, size: size)
    static func render(_ art: Artwork, options: PageExportOptions, allowReference: Bool = true, outputSize:CGSize? = nil) -> UIImage {
        let size=art.canvasSize,rect=art.canvasRect,outputSize=outputSize ?? art.canvasSize
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = !options.transparent
        return UIGraphicsImageRenderer(size: outputSize, format: format).image { renderer in
            let c = renderer.cgContext
            c.scaleBy(x:outputSize.width/size.width,y:outputSize.height/size.height)
            if !options.transparent {
                (options.includePaper && !options.outlinesOnly ? ((art.paperKind ?? .smooth).sourcePaper == nil ? (art.paperKind ?? .smooth).base : UIColor.white) : UIColor.white).setFill(); c.fill(rect)
            }
            if !options.outlinesOnly {
                if options.includePaper && options.includeTexture && (art.paperKind ?? .smooth).hasPrintedPattern { drawPaper(art.paperKind ?? .smooth, strength:art.paperStrength ?? 0.35, context:c) }
                if allowReference && (art.referenceVisible ?? (art.outline == nil)), let data = art.reference, let image = UIImage(data: data) { image.draw(in: StudioStore.fit(image.size, in: rect)) }
                if let map = art.regionMap, let fills = art.regionFills { drawFills(map: map, fills: fills, context: c,size:size) }
                if let layers = art.layers {
                    for layer in layers where layer.visible {
                        if let data = layer.png, let image = UIImage(data: data) { image.draw(in: rect, blendMode: .normal, alpha: layer.opacity) }
                    }
                } else if let drawing = try? PKDrawing(data: art.drawing) { drawing.image(from: rect, scale: 1).draw(in: rect) }
                if options.includePaper && options.includeTexture && !(art.paperKind ?? .smooth).hasPrintedPattern { drawPaper(art.paperKind ?? .smooth, strength: art.paperStrength ?? 0.35, context: c) }
            }
            if (options.outlinesOnly || (art.outlineVisible ?? true)), let data = art.outline, let image = UIImage(data: data) { image.draw(in: rect, blendMode: .multiply, alpha: 1) }
            if options.includeNumbers, let map = art.regionMap { drawNumbers(map: map, context: c, palette: art.photoColors ?? [],size:size) }
        }
    }
    static func drawFills(map: RegionMap, fills: [Int: PhotoColor], context c: CGContext,size:CGSize = size) {
        guard map.width > 0, map.height > 0, map.labels.count == map.width * map.height else { return }
        let map=map.paintCoverage()
        let sx = size.width / CGFloat(map.width), sy = size.height / CGFloat(map.height)
        c.saveGState(); c.setShouldAntialias(false)
        var paths: [Int: CGMutablePath] = [:]
        for y in 0..<map.height {
            var x = 0
            while x < map.width {
                let id = map.labels[y * map.width + x]; var end = x + 1
                while end < map.width && map.labels[y * map.width + end] == id { end += 1 }
                if fills[id] != nil {
                    if paths[id] == nil { paths[id] = CGMutablePath() }
                    paths[id]?.addRect(CGRect(x: CGFloat(x)*sx, y: CGFloat(y)*sy, width: CGFloat(end-x)*sx, height: sy))
                }
                x = end
            }
        }
        for (id,path) in paths { if let color = fills[id] { c.setFillColor(UIColor(color.color).cgColor); c.addPath(path); c.fillPath() } }
        c.restoreGState()
    }
    static func drawNumbers(map: RegionMap, context: CGContext, palette: [PhotoColor],size:CGSize = size) {
        guard map.width > 0, map.height > 0, map.labels.count == map.width * map.height else { return }
        let sx = size.width / CGFloat(map.width), sy = size.height / CGFloat(map.height)
        for region in map.regions where region.area >= 28 && region.colorIndex >= 0 && region.colorIndex < palette.count {
            let label = "\(region.colorIndex + 1)" as NSString
            let font = UIFont.systemFont(ofSize: 15, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.darkGray, .backgroundColor: UIColor.white.withAlphaComponent(0.85)]
            let s = label.size(withAttributes: attributes)
            label.draw(at: CGPoint(x: (CGFloat(region.anchorX)+0.5)*sx-s.width/2, y: (CGFloat(region.anchorY)+0.5)*sy-s.height/2), withAttributes: attributes)
        }
    }
    private static let paperTiles: [PaperKind: CGImage] = {
        var tiles: [PaperKind: CGImage] = [:]
        for kind in PaperKind.allCases where kind != .smooth {
            let f = UIGraphicsImageRendererFormat(); f.scale = 1
            tiles[kind] = UIGraphicsImageRenderer(size: CGSize(width:128,height:128), format:f).image { output in
                for y in 0..<128 { for x in 0..<128 {
                    let tooth = kind.tooth(x:CGFloat(x),y:CGFloat(y))
                    output.cgContext.setFillColor(UIColor(white:0,alpha:(1-tooth)*0.25).cgColor)
                    output.cgContext.fill(CGRect(x:x,y:y,width:1,height:1))
                } }
            }.cgImage
        }
        return tiles
    }()
    static func drawPaper(_ kind: PaperKind, strength: Double, context c: CGContext) {
        if let tile=kind.sourcePaper?.cgImage {
            c.saveGState(); c.setBlendMode(.multiply); c.setAlpha(max(0.25,strength))
            c.draw(tile,in:CGRect(x:0,y:0,width:128,height:128),byTiling:true)
            c.restoreGState(); return
        }
        guard kind != .smooth, strength > 0 else { return }
        guard let tile = paperTiles[kind] else { return }
        c.saveGState(); c.setAlpha(strength); c.setBlendMode(.multiply)
        c.draw(tile, in:CGRect(x:0,y:0,width:128,height:128), byTiling:true)
        c.restoreGState()
    }

}
@MainActor extension StudioStore {
    func exportBook(_ book: ColoringBook, letter: Bool, cover: Bool, outlinesOnly: Bool = true, numbers: Bool = false, texture: Bool = false) throws -> URL {
        try Self.renderBook(book,artworks:library.artworks,letter:letter,cover:cover,outlinesOnly:outlinesOnly,numbers:numbers,texture:texture)
    }
    func exportBookAsync(_ book:ColoringBook,letter:Bool,cover:Bool,outlinesOnly:Bool,numbers:Bool) async throws -> URL {
        let artworks=library.artworks
        return try await Task.detached(priority:.userInitiated) {
            try Self.renderBook(book,artworks:artworks,letter:letter,cover:cover,outlinesOnly:outlinesOnly,numbers:numbers,texture:false)
        }.value
    }
    nonisolated private static func renderBook(_ book:ColoringBook,artworks:[Artwork],letter:Bool,cover:Bool,outlinesOnly:Bool,numbers:Bool,texture:Bool) throws -> URL {
        let size = letter ? CGSize(width: 612, height: 792) : CGSize(width: 595.28, height: 841.89)
        let rect = CGRect(origin: .zero, size: size)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("ColorStudio-\(UUID().uuidString).pdf")
        try UIGraphicsPDFRenderer(bounds: rect).writePDF(to: output) { context in
            if cover {
                context.beginPage()
                let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center
                (book.title as NSString).draw(in: CGRect(x: 36, y: 65, width: size.width-72, height: 110), withAttributes: [.font: UIFont.systemFont(ofSize: 32, weight: .semibold), .paragraphStyle: paragraph])
                if let author = book.author, !author.isEmpty { ("by \(author)" as NSString).draw(in: CGRect(x: 36, y: 170, width: size.width-72, height: 35), withAttributes: [.font: UIFont.italicSystemFont(ofSize: 17), .paragraphStyle: paragraph]) }
                if let id = book.coverArtworkID ?? book.pages.first, let art = artworks.first(where: { $0.id == id }) {
                    let image = ArtworkRenderer.render(art, options: PageExportOptions(outlinesOnly: outlinesOnly, includePaper: texture))
                    image.draw(in: Self.fit(image.size, in: CGRect(x: 45, y: 225, width: size.width-90, height: size.height-280)))
                }
            }
            for (number, id) in book.pages.enumerated() {
                guard let art = artworks.first(where: { $0.id == id }) else { continue }
                context.beginPage()
                // Free drawings have no outline layer; preserve their strokes in a book.
                let options = PageExportOptions(outlinesOnly: outlinesOnly && art.outline != nil, includePaper: texture, includeNumbers: numbers)
                let image = ArtworkRenderer.render(art, options: options, allowReference: !outlinesOnly)
                let area = CGRect(x:36,y:36,width:size.width-72,height:size.height-(numbers ? 130 : 84))
                image.draw(in: Self.fit(image.size, in: area))
                if numbers, let palette = art.photoColors {
                    let columns = 9, step: CGFloat = (size.width-72)/9
                    for (index, color) in palette.enumerated() {
                        let x = 36+CGFloat(index % columns)*step, y = size.height-88+CGFloat(index/columns)*23
                        UIColor(color.color).setFill(); UIBezierPath(roundedRect:CGRect(x:x,y:y,width:14,height:14),cornerRadius:3).fill()
                        ("\(index+1)" as NSString).draw(at:CGPoint(x:x+18,y:y),withAttributes:[.font:UIFont.systemFont(ofSize:10),.foregroundColor:UIColor.black])
                    }
                }
                ("\(number+1)" as NSString).draw(at: CGPoint(x: size.width/2-5, y: size.height-30), withAttributes: [.font: UIFont.systemFont(ofSize: 10)])
            }
        }
        return output
    }
}

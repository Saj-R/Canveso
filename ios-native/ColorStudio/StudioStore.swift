import SwiftUI
import PencilKit

struct Artwork: Codable, Identifiable, Hashable {
    var id = UUID()
    var title = "Untitled Artwork"
    var modified = Date()
    var drawing = Data()
    var reference: Data?
    var photoColors: [PhotoColor]?
    var layers: [PaintLayer]?
    var outline: Data?
    var regionMap: RegionMap?
    var difficulty: Int?
    var numbersEnabled: Bool?
    var referenceVisible: Bool?
    var outlineVisible: Bool?
    var paperKind: PaperKind?
    var paperStrength: Double?
    var selectedLayerID: UUID?
    var regionFills: [Int: PhotoColor]?
    var isDraft: Bool?
    var templateID: Int?
    var sourceKind: String?
    var canvasWidth:Int?
    var canvasHeight:Int?
    var canvasSize:CGSize {CGSize(width:canvasWidth ?? 1200,height:canvasHeight ?? 1600)}
    var canvasRect:CGRect {CGRect(origin:.zero,size:canvasSize)}

}
struct ColoringBook: Codable, Identifiable {
    var id = UUID()
    var title = "My Coloring Book"
    var pages: [UUID] = []
    var templateBookID: Int?
    var author: String?
    var coverArtworkID: UUID?

}
struct Library: Codable {
    var artworks: [Artwork] = []
    var books: [ColoringBook] = []
    var palettes: [SavedPalette]?
    var preferences: StudioPreferences?

}
@MainActor final class StudioStore: ObservableObject {
    @Published var library = Library()
    @Published var error: String?
    private let folder: URL
    private var loadFailed = false
    private var persisted: [UUID: Artwork] = [:]
    private let thumbnails = NSCache<NSString, UIImage>()
    private struct Index: Codable {
        var version = 1
        var artworkIDs: [UUID]
        var books: [ColoringBook]
        var palettes: [SavedPalette]?
        var preferences: StudioPreferences?
    }
    init(directory: URL? = nil) {
        folder = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let indexURL = folder.appendingPathComponent("Library.json")
        do {
            if FileManager.default.fileExists(atPath: indexURL.path) {
                let index = try JSONDecoder().decode(Index.self, from: Data(contentsOf: indexURL))
                guard index.version == 1 else { throw CocoaError(.fileReadCorruptFile) }
                library.books = index.books; library.palettes = index.palettes; library.preferences = index.preferences
                library.artworks = try index.artworkIDs.map { id in try JSONDecoder().decode(Artwork.self, from: Data(contentsOf: folder.appendingPathComponent("Artworks/\(id.uuidString).json"))) }
                persisted = Dictionary(uniqueKeysWithValues: library.artworks.map { ($0.id,$0) })
            } else {
                let legacy = folder.appendingPathComponent("ColorStudio.json")
                if FileManager.default.fileExists(atPath: legacy.path) { library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: legacy)) }
            }
        } catch { self.error = "Your saved library could not be opened. It has not been overwritten."; loadFailed = true }
        // Recover converted photos hidden by the old draft-only gallery rule.
        if !loadFailed {
            var recovered = false
            for i in library.artworks.indices where library.artworks[i].isDraft == true {
                let art = library.artworks[i]
                if art.templateID == nil && art.outline != nil &&
                    ["openai-personal-development", "offline-segmentation"].contains(art.sourceKind ?? "") && !art.title.hasSuffix(" Copy") {
                    library.artworks[i].isDraft = false; recovered = true
                }
            }
            if recovered { save() }
        }
        thumbnails.countLimit = 40
    }
    @discardableResult func save() -> Bool {
        guard !loadFailed else { self.error = "Saving is disabled because the existing library could not be read. Your original files are unchanged."; return false }
        do {
            let directory = folder.appendingPathComponent("Artworks", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for art in library.artworks where persisted[art.id] != art {
                try JSONEncoder().encode(art).write(to: directory.appendingPathComponent("\(art.id.uuidString).json"), options: .atomic)
                persisted[art.id] = art
            }
            let index = Index(artworkIDs: library.artworks.map(\.id), books: library.books, palettes: library.palettes, preferences: library.preferences)
            try JSONEncoder().encode(index).write(to: folder.appendingPathComponent("Library.json"), options: .atomic)
            return true
        } catch { self.error = "We couldn't save your changes. Please check available storage."; return false }
    }
    func thumbnail(for art: Artwork) -> UIImage {
        let key = "\(art.id)-\(art.modified.timeIntervalSince1970)" as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        let thumbnail = ArtworkRenderer.render(art, options:PageExportOptions(), outputSize:StudioStore.fit(art.canvasSize,in:CGRect(x:0,y:0,width:240,height:320)).size)
        thumbnails.setObject(thumbnail, forKey: key); return thumbnail
    }
    func create(reference: Data? = nil, size:CGSize = ArtworkRenderer.size) -> UUID {
        var art = Artwork(); art.isDraft=true; art.canvasWidth=Int(size.width);art.canvasHeight=Int(size.height); art.layers = [PaintLayer()]; art.title = "Artwork \(library.artworks.count + 1)"; art.reference = reference
        if let reference,let image=UIImage(data:reference) {let fit=StudioStore.fit(image.size,in:CGRect(x:0,y:0,width:1600,height:1600)).size;art.canvasWidth=max(2,Int(fit.width)/2*2);art.canvasHeight=max(2,Int(fit.height)/2*2);art.photoColors = PhotoPalette.fromImageData(reference) }
        library.artworks.insert(art, at: 0); save(); return art.id
    }
    @discardableResult func retainConvertedPhoto(_ original: Artwork) -> Bool {
        var art = original
        art.isDraft = false
        if let i = library.artworks.firstIndex(where: { $0.id == art.id }) {
            library.artworks[i] = art
        } else {
            library.artworks.insert(art, at: 0)
        }
        return save()
    }
    func progress(for template:Int,title:String)->Artwork? {
        library.artworks.filter { $0.templateID==template || ($0.templateID==nil && $0.title==title) }.max { $0.modified < $1.modified }
    }
    @discardableResult func duplicate(_ original:Artwork)->UUID {
        var art=original;art.id=UUID();art.title += " Copy";art.templateID=nil;art.isDraft=true;art.modified=Date()
        library.artworks.insert(art,at:0);save();return art.id
    }
    @discardableResult func duplicateBook(_ original:ColoringBook)->UUID {
        var book=original;book.id=UUID();book.title += " Copy";book.templateBookID=nil
        var mapping:[UUID:UUID]=[:]
        for id in original.pages {if let art=library.artworks.first(where:{$0.id==id}) {mapping[id]=duplicate(art)}}
        book.pages=original.pages.compactMap {mapping[$0]};book.coverArtworkID=original.coverArtworkID.flatMap {mapping[$0]}
        library.books.append(book);save();return book.id
    }
    func resize(_ id:UUID,to size:CGSize) {
        guard var art=library.artworks.first(where:{$0.id==id}) else {return}
        let old=art.canvasSize,fit=Self.fit(old,in:CGRect(origin:.zero,size:size))
        func resized(_ bytes:Data?,opaque:Bool=false)->Data? {
            guard let bytes,let image=UIImage(data:bytes) else {return nil}
            let f=UIGraphicsImageRendererFormat();f.scale=1;f.opaque=opaque
            return UIGraphicsImageRenderer(size:size,format:f).image {out in
                if opaque {UIColor.white.setFill();out.fill(CGRect(origin:.zero,size:size))};image.draw(in:fit)
            }.pngData()
        }
        art.outline=resized(art.outline,opaque:true);art.reference=resized(art.reference)
        if let layers=art.layers {art.layers=layers.map {layer in var result=layer;result.png=resized(layer.png);result.replayBase=result.png;result.strokes=[];return result}}
        if let map=art.regionMap {
            let scale=min(1,1200/max(size.width,size.height)),w=Int(size.width*scale),h=Int(size.height*scale)
            var labels=[Int](repeating:-1,count:w*h)
            for y in 0..<h {for x in 0..<w {
                let point=CGPoint(x:(CGFloat(x)+0.5)/scale,y:(CGFloat(y)+0.5)/scale)
                if fit.contains(point) {let xx=min(map.width-1,max(0,Int((point.x-fit.minX)/fit.width*CGFloat(map.width)))),yy=min(map.height-1,max(0,Int((point.y-fit.minY)/fit.height*CGFloat(map.height))));labels[y*w+x]=map.labels[yy*map.width+xx]}
            }}
            var regions=map.regions
            for i in regions.indices {regions[i].anchorX=Int((fit.minX+CGFloat(regions[i].anchorX)/CGFloat(map.width)*fit.width)*scale);regions[i].anchorY=Int((fit.minY+CGFloat(regions[i].anchorY)/CGFloat(map.height)*fit.height)*scale)}
            art.regionMap=RegionMap(width:w,height:h,labels:labels,regions:regions)
        }
        art.canvasWidth=Int(size.width);art.canvasHeight=Int(size.height);art.isDraft=false;art.modified=Date();_ = update(art)
    }
    func update(_ artwork: Artwork) -> Bool {
        guard let i = library.artworks.firstIndex(where: { $0.id == artwork.id }) else { return false }
        library.artworks[i] = artwork; return save()
    }
    @discardableResult func deleteArtwork(_ id:UUID)->Bool {
        guard library.artworks.contains(where: { $0.id == id }) else { return false }
        let original=library
        library.artworks.removeAll { $0.id == id }
        for index in library.books.indices {
            library.books[index].pages.removeAll { $0 == id }
            if library.books[index].coverArtworkID == id { library.books[index].coverArtworkID=nil }
        }
        guard save() else { library=original;return false }
        persisted.removeValue(forKey:id);thumbnails.removeAllObjects()
        return true
    }
    @discardableResult func deleteBook(_ id:UUID)->Bool {
        guard library.books.contains(where: { $0.id == id }) else { return false }
        let original=library.books
        library.books.removeAll { $0.id == id }
        guard save() else { library.books=original;return false }
        return true
    }
    @discardableResult func removePage(bookID:UUID,at offset:Int,expected:UUID)->Bool {
        guard let i=library.books.firstIndex(where: { $0.id == bookID }),library.books[i].pages.indices.contains(offset),library.books[i].pages[offset] == expected else { return false }
        let original=library.books[i]
        library.books[i].pages.remove(at:offset)
        guard save() else { library.books[i]=original;return false }
        return true
    }
    func image(for art: Artwork, includeReference: Bool = true) -> UIImage {
        ArtworkRenderer.render(art, options: PageExportOptions(), allowReference: includeReference)
    }
    nonisolated static func fit(_ size: CGSize, in rect: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let factor = min(rect.width / size.width, rect.height / size.height)
        let s = CGSize(width: size.width * factor, height: size.height * factor)
        return CGRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height)
    }
}

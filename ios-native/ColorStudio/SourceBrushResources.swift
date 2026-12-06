import UIKit

/// Source images from the user's Art Set package. Preset selection is a documented
/// adaptation; source renderer dynamics and enum semantics have not been recovered.
enum SourceBrushResources {
    private static var presets:[String:ArtSetBrushMapping.Entry] = [:]
    private static var masks:[String:CGImage] = [:]
    private static var samples:[String:[Float]] = [:]
    static func luminance(_ name:String)->[Float]? {
        if let value=samples[name] { return value }
        guard let url=Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"ArtSetBrushes"),let image=UIImage(contentsOfFile:url.path)?.cgImage else { return nil }
        var rgba=[UInt8](repeating:0,count:128*128*4)
        rgba.withUnsafeMutableBytes { bytes in
            let c=CGContext(data:bytes.baseAddress,width:128,height:128,bitsPerComponent:8,bytesPerRow:512,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(image,in:CGRect(x:0,y:0,width:128,height:128))
        }
        var values=[Float]();values.reserveCapacity(16384)
        for i in 0..<16384 { let offset=i*4; let r=Float(rgba[offset]);let g=Float(rgba[offset+1]);let b=Float(rgba[offset+2]);values.append((r+g+b)/765.0) }
        samples[name]=values;return values
    }
    static func preset(_ material:PaintMaterial,_ variant:Int)->ArtSetBrushMapping.Entry {
        let key="\(material.rawValue):\(variant)"
        if let cached=presets[key] { return cached }
        let entry=ArtSetBrushMapping.entry(material,variant:variant);presets[key]=entry;return entry
    }
    static func mask(_ material:PaintMaterial,_ variant:Int)->CGImage? {
        let preset=preset(material,variant)
        let name=preset.shape
        if let image=masks[name] { return image }
        guard let values=luminance(name) else { return nil }
        var pixels=[UInt8](repeating:0,count:65536)
        for i in 0..<16384 { let a=UInt8(max(0,min(255,values[i]*255)));for channel in 0..<4 {pixels[i*4+channel]=a} }
        guard let provider=CGDataProvider(data:Data(pixels) as CFData),let image=CGImage(width:128,height:128,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:512,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else {return nil}
        masks[name]=image;return image
    }
    static func coverage(_ values:[Float],_ u:Double,_ v:Double)->Float {
        let x=(u+1)*63.5,y=(v+1)*63.5
        guard x>=0,y>=0,x<127,y<127 else {return 0}
        let ix=Int(x),iy=Int(y),fx=Float(x-Double(ix)),fy=Float(y-Double(iy))
        let top=values[iy*128+ix]*(1-fx)+values[iy*128+ix+1]*fx
        let bottom=values[(iy+1)*128+ix]*(1-fx)+values[(iy+1)*128+ix+1]*fx
        return top*(1-fy)+bottom*fy
    }
}


/// Every archived preset is retained, including old/test variants. The source
/// shape/surface references are exact; the consumer below is our rendering adapter.
struct ImportedBrush: Codable, Identifiable {
    struct Renderer:Codable {
        var shape:String; var surface:String; var kind:String
        var sourceGroup:String?;var useCustomColour:Bool?
        var spread:Double?;var amount:Double?;var pointSize:Double?
    }
    var id:String; var name:String; var material:String; var renderers:[Renderer]
    var family:PaintMaterial { PaintMaterial(rawValue:material) ?? .ink }
    private static var rendererCache:[String:[Renderer]]=[:]
    var availableRenderers:[Renderer] {
        if let cached=Self.rendererCache[id] {return cached}
        let valid=renderers.filter { !$0.shape.isEmpty && SourceBrushResources.luminance($0.shape) != nil }
        // Auxiliary custom-colour passes are not ordinary pigment masks.
        let pigment=valid.filter {$0.useCustomColour != true && ($0.sourceGroup == nil || $0.sourceGroup == "a")}
        let available=pigment.isEmpty ? Array(valid.prefix(1)) : pigment
        Self.rendererCache[id]=available;return available
    }
    var primary:Renderer? { availableRenderers.first(where:{$0.kind == "ContactBrushRenderer"}) ?? availableRenderers.first }
    var waterRenderer:Renderer? {renderers.first(where:{$0.kind == "WaterBrushRenderer"})}
    static let all:[ImportedBrush] = {
        guard let url=Bundle.main.url(forResource:"CompleteCatalog",withExtension:"json",subdirectory:"ArtSetBrushes"),let data=try? Data(contentsOf:url) else { return [] }
        do {return try JSONDecoder().decode([ImportedBrush].self,from:data)}
        catch {print("SOURCE CATALOG ERROR: \(error)");return []}
    }()
    /// Small, deliberately distinct library; archived IDs remain resolvable for
    /// saved stroke replay, but are not loaded into the visible brush browser.
    static let curated:[ImportedBrush] = {
        let names:Set<String>=["Colour Pencil","Graphite Pencil","Mech Pencil","Sketching Pencil","Colour Pencil Sharp","Wax Crayon","Big Wash","Water Colour Round","Watercolor Fine","Watercolor Speckled","Watercolor High Pigment","Oil Paint","Oil Paint Flat","Oil Paint Lumpy","Big Oil","Palette Knife","Soft Pastel","Square Pastel","Oil Pastel","Pastel Patterned","Big Pastel","Spray","Dot Spray","Air Brush Heavy","Spikey Splatter"]
        return all.filter {names.contains($0.name)}
    }()
    static let byID=Dictionary(uniqueKeysWithValues:all.map { ($0.id,$0) })
    private static var previews:[String:UIImage]=[:]
    func preview()->UIImage {
        if let cached=Self.previews[id] { return cached }
        let format=UIGraphicsImageRendererFormat();format.scale=2
        let natural=NaturalMediaSurface(size:CGSize(width:280,height:60))
        let shape=primary.flatMap {SourceBrushResources.luminance($0.shape)}
        let image=UIGraphicsImageRenderer(size:CGSize(width:280,height:60),format:format).image { output in
            let c=output.cgContext
            // Transparent pigment mask: tinting changes only hue, preserving grain.
            for step in 0..<110 {
                let t=CGFloat(step)/109
                let pressure=0.25+0.75*pow(sin(.pi*t),0.55)
                let diameter:CGFloat=(family == .pencil || family == .ink ? 11:38)*pressure
                let x=14+t*252,y=30+sin(t * .pi * 2)*9
                c.saveGState();c.translateBy(x:x,y:y)
                c.rotate(by:atan(cos(t * .pi * 2)*18 * .pi/252))
                if family != .watercolor && family != .oil {
                    PigmentTips.textured(family,variant:0,rect:CGRect(x:-diameter/2,y:-diameter/2,width:diameter,height:diameter),color:.black,alpha:0.45,paper:.smooth,strength:0.35,pressure:pressure,context:c,sourceBrush:self)
                }
                c.restoreGState()
                if family == .watercolor || family == .oil {
                    let oil=family == .oil
                    if let (patch,area)=natural.dab(x:Double(x),y:Double(y),radius:Double(diameter/2),angle:0,r:0,g:0,b:0,load:oil ? 0.8:0.95,water:oil ? 0.35:0.65,pressure:Float(pressure),oil:oil,knife:oil && name.localizedCaseInsensitiveContains("knife"),time:Double(step)/60,grain:{_,_ in 0.7},shape:shape.map {values in {u,v in SourceBrushResources.coverage(values,u,v)}}) {
                        c.saveGState();c.clip(to:area);c.clear(area);UIImage(cgImage:patch).draw(in:area);c.restoreGState()
                    }
                }
            }
        }
        Self.previews[id]=image;return image
    }
    func drawSource(in c:CGContext,rect:CGRect,color:UIColor,alpha:CGFloat) {
        let layers=availableRenderers
        for (index,renderer) in layers.enumerated() {
            guard let mask=SourceBrushResources.imageMask(renderer.shape) else {continue}
            c.saveGState();c.clip(to:rect,mask:mask)
            let weight=alpha/(index == 0 ? 1 : CGFloat(layers.count+1))
            // Surface grain modulates deposition; it is not another opaque colour pass.
            if renderer.surface != "surface_none",let grain=SourceBrushResources.imageMask(renderer.surface) {
                c.setFillColor(color.withAlphaComponent(weight*0.18).cgColor);c.fill(rect)
                c.clip(to:rect,mask:grain);c.setFillColor(color.withAlphaComponent(weight*0.82).cgColor);c.fill(rect)
            } else { c.setFillColor(color.withAlphaComponent(weight).cgColor);c.fill(rect) }
            c.restoreGState()
        }
    }
}
extension SourceBrushResources {
    static func imageMask(_ name:String)->CGImage? {
        if let image=masks[name] {return image}
        guard let values=luminance(name) else {return nil}
        var pixels=[UInt8](repeating:0,count:65536)
        for i in 0..<16384 {let a=UInt8(max(0,min(255,values[i]*255)));for c in 0..<4 {pixels[i*4+c]=a}}
        guard let provider=CGDataProvider(data:Data(pixels) as CFData),let image=CGImage(width:128,height:128,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:512,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else {return nil}
        masks[name]=image;return image
    }
}

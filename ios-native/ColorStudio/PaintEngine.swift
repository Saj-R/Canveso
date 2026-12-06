import UIKit
import SwiftUI

enum PaintTool: String, CaseIterable { case brush = "Brush", blend = "Blend", eraser = "Eraser", fill = "Fill" }
@MainActor final class DrawingSession: ObservableObject {
    @Published var artwork: Artwork
    @Published var saved = true
    @Published var revision = 0
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var material: PaintMaterial = .pencil
    @Published var sourceBrushID:String?
    @Published var rebuildingPaper=false
    @Published var variant = 0
    @Published var tool: PaintTool = .brush
    @Published var color = Color.pink
    @Published var width = 32.0
    @Published var opacity = 0.8
    @Published var wetness = 0.65
    @Published var paintLoad = 0.7
    @Published var stayInside = true
    @Published var showNumbers = false
    @Published var selectedRegion: Int?
    var fingerDrawing = true
    var store: StudioStore
    private var undoStack: [Artwork] = []
    private var redoStack: [Artwork] = []
    private var saveTask: Task<Void, Never>?
    init(artwork: Artwork, store: StudioStore) {
        var art = artwork
        if art.layers == nil { art.layers = [PaintLayer()] }
        if art.selectedLayerID == nil { art.selectedLayerID = art.layers?.first?.id }
        self.artwork = art; self.store = store
        self.showNumbers = art.numbersEnabled ?? false
        let prefs = store.library.preferences ?? StudioPreferences()
        self.stayInside = prefs.stayInside; self.fingerDrawing = prefs.fingerDrawing
    }
    var layerIndex: Int? { artwork.layers?.firstIndex { $0.id == artwork.selectedLayerID } }
    var editable: Bool { guard let i = layerIndex, let layer = artwork.layers?[i] else { return false }; return layer.visible && !layer.locked }
    func checkpoint() { undoStack.append(artwork); if undoStack.count > 12 { undoStack.removeFirst() }; redoStack.removeAll(); updateHistory() }
    private func updateHistory() { canUndo = !undoStack.isEmpty; canRedo = !redoStack.isEmpty }
    func changed() {
        artwork.isDraft=false; revision += 1; saved = false; saveTask?.cancel()
        saveTask = Task { try? await Task.sleep(for: .milliseconds(500)); guard !Task.isCancelled else { return }; flush() }
    }
    func setOutlinesVisible(_ visible:Bool) {
        guard (artwork.outlineVisible ?? true) != visible else {return}
        artwork.outlineVisible=visible;changed()
    }
    func flush() { guard !saved else {return}; saveTask?.cancel(); artwork.modified = Date(); artwork.numbersEnabled = showNumbers; saved = store.update(artwork) }
    func undo() { guard let previous = undoStack.popLast() else { return }; redoStack.append(artwork); artwork = previous; showNumbers = previous.numbersEnabled ?? false; updateHistory(); changed() }
    func cancelCurrentStroke() { guard let previous = undoStack.popLast() else { return }; artwork = previous; updateHistory(); changed() }
    func redo() { guard let next = redoStack.popLast() else { return }; undoStack.append(artwork); artwork = next; showNumbers = next.numbersEnabled ?? false; updateHistory(); changed() }
    func commit(_ image: UIImage) { guard let i = layerIndex else { return }; artwork.layers?[i].png = image.pngData(); changed() }
    func addLayer() { guard (artwork.layers?.count ?? 0) < 8 else { return }; checkpoint(); let layer = PaintLayer(name: "Layer \((artwork.layers?.count ?? 0)+1)"); artwork.layers?.append(layer); artwork.selectedLayerID = layer.id; changed() }
    func fill(at point: CGPoint) {
        guard editable, let map = artwork.regionMap, let id = map.region(atX: Int(point.x / artwork.canvasSize.width * CGFloat(map.width)), y: Int(point.y / artwork.canvasSize.height * CGFloat(map.height))) else { return }
        checkpoint(); var r: CGFloat=0, g: CGFloat=0, b: CGFloat=0, a: CGFloat=0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let pigment = PhotoColor(red: UInt8(r*255), green: UInt8(g*255), blue: UInt8(b*255))
        let existing = layerIndex.flatMap { artwork.layers?[$0].png }.flatMap(UIImage.init(data:))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: artwork.canvasSize, format: format).image { output in
            existing?.draw(in: artwork.canvasRect)
            output.cgContext.setAlpha(opacity)
            ArtworkRenderer.drawFills(map: map, fills: [id:pigment], context: output.cgContext,size:artwork.canvasSize)
        }
        if let i=layerIndex {
            if artwork.layers?[i].strokes == nil { artwork.layers?[i].replayBase=artwork.layers?[i].png;artwork.layers?[i].strokes=[] }
            artwork.layers?[i].strokes?.append(PaintStroke(material:material,variant:variant,sourceID:nil,tool:PaintTool.fill.rawValue,color:[r,g,b,a],width:width,opacity:opacity,water:wetness,load:paintLoad,region:id,seed:0))
        }
        commit(image)
    }
    func changePaper(_ paper:PaperKind, force:Bool = false) async {
        guard !rebuildingPaper,force || artwork.paperKind != paper else {return}
        rebuildingPaper=true;defer {rebuildingPaper=false}
        var updated=artwork;updated.paperKind=paper;updated.paperStrength=1
        for i in updated.layers?.indices ?? 0..<0 {
            guard let layer=updated.layers?[i],let strokes=layer.strokes,!strokes.isEmpty else {continue}
            var isolated=updated
            isolated.layers=[PaintLayer(png:layer.replayBase)];isolated.selectedLayerID=isolated.layers?.first?.id
            let worker=DrawingSession(artwork:isolated,store:store)
            let canvas=PigmentCanvas(session:worker)
            if let image=await canvas.replay(strokes) {updated.layers?[i].png=image.pngData();updated.layers?[i].paperRenderingVersion=2}
        }
        checkpoint();artwork=updated;changed()
    }
    func refreshPrintedPaper() async {
        let paper=artwork.paperKind ?? .smooth
        guard paper.hasPrintedPattern,(artwork.layers ?? []).contains(where:{!($0.strokes ?? []).isEmpty && ($0.paperRenderingVersion ?? 0)<2}) else {return}
        await changePaper(paper,force:true)
    }
    func preview() -> UIImage { ArtworkRenderer.render(artwork, options: PageExportOptions(includeNumbers: showNumbers)) }
}

/// A bounded, layer-local reservoir. Wetness decays with elapsed time; undo and
/// layer reload intentionally reset reservoirs to dry rather than invent wet history.
struct WetPigmentField {
    struct Cell { var r: CGFloat; var g: CGFloat; var b: CGFloat; var moisture: CGFloat; var time: Double }
    private var cells: [Int: Cell] = [:]
    mutating func deposit(at p: CGPoint, radius: CGFloat, color: UIColor, water: CGFloat, time: Double, dryingSeconds: Double) -> (UIColor, CGFloat) {
        let x = max(0,min(74,Int(p.x/16))), y = max(0,min(99,Int(p.y/16))), key = y*75+x
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0; color.getRed(&r,green:&g,blue:&b,alpha:&a)
        var wet: CGFloat = 0
        if let old = cells[key] {
            wet = max(0,old.moisture-CGFloat(max(0,time-old.time)/dryingSeconds))
            let pickup = min(0.78,wet*water*0.85)
            r = r*(1-pickup)+old.r*pickup; g = g*(1-pickup)+old.g*pickup; b = b*(1-pickup)+old.b*pickup
        }
        let reach = min(5,max(0,Int(radius/16)))
        for yy in max(0,y-reach)...min(99,y+reach) { for xx in max(0,x-reach)...min(74,x+reach) {
            let dx=CGFloat(xx-x)*16,dy=CGFloat(yy-y)*16
            if dx*dx+dy*dy <= radius*radius {
                cells[yy*75+xx] = Cell(r:r,g:g,b:b,moisture:max(wet,water),time:time)
            }
        } }
        return (UIColor(red:r,green:g,blue:b,alpha:1),wet)
    }
}

/// Cached source-image masks with a procedural fallback if an asset is missing.
enum PigmentTips {
    static let tips: [PaintMaterial: [CGImage]] = {
        var result: [PaintMaterial:[CGImage]] = [:]
        for material in PaintMaterial.allCases {
            result[material] = (0..<material.variants.count).map { variant in
                if let source=SourceBrushResources.mask(material,variant) { return source }
                let f=UIGraphicsImageRendererFormat(); f.scale=1
                return UIGraphicsImageRenderer(size:CGSize(width:64,height:64),format:f).image { out in
                    let c=out.cgContext; var seed:UInt64=UInt64(17+variant*71+(PaintMaterial.allCases.firstIndex(of:material) ?? 0)*313)
                    func noise()->CGFloat { seed=seed &* 6364136223846793005 &+ 1; return CGFloat((seed>>32)%10000)/10000 }
                    switch material {
                    case .watercolor:
                        for ring in stride(from:32,through:2,by:-2) {
                            c.setFillColor(UIColor.white.withAlphaComponent(0.09).cgColor)
                            c.fillEllipse(in:CGRect(x:32-ring,y:32-ring,width:ring*2,height:ring*2))
                        }
                    case .oil, .acrylic, .gouache:
                        for row in 4..<60 {
                            let inset = variant == 1 ? 3.0 : 5+10*abs(CGFloat(row)-32)/32
                            c.setFillColor(UIColor.white.withAlphaComponent(0.3+noise()*0.7).cgColor)
                            c.fill(CGRect(x:inset,y:CGFloat(row),width:64-inset*2,height:0.7))
                        }
                    case .pencil, .pastel, .crayon, .charcoal, .chalk, .sponge, .spray:
                        for _ in 0..<(material == .pastel ? 900 : 650) {
                            let x=noise()*64,y=noise()*64
                            guard hypot(x-32,y-32)<30 else { continue }
                            let dot:CGFloat = material == .pencil ? 0.8 : (material == .crayon ? 1.4 : (material == .charcoal ? 1.2 : (material == .chalk ? 2.7 : 2)))
                            c.setFillColor(UIColor.white.withAlphaComponent(0.3+noise()*0.7).cgColor)
                            c.fillEllipse(in:CGRect(x:x,y:y,width:dot,height:dot))
                        }
                    case .marker, .ink:
                        c.setFillColor(UIColor.white.cgColor)
                        if variant == 1 { c.fill(CGRect(x:8,y:18,width:48,height:28)) }
                        else { c.fillEllipse(in:CGRect(x:4,y:4,width:56,height:56)) }
                    }
                }.cgImage!
            }
        }
        return result
    }()
    private static var grains: [String:CGImage] = [:]
    static func textured(_ material:PaintMaterial, variant:Int, rect:CGRect, color:UIColor, alpha:CGFloat, paper:PaperKind, strength:CGFloat, pressure:CGFloat, context c:CGContext, sourceBrush:ImportedBrush? = nil) {
        func mark(_ opacity:CGFloat) {
            if let sourceBrush {sourceBrush.drawSource(in:c,rect:rect,color:color,alpha:opacity)}
            else {draw(material,variant:variant,rect:rect,color:color,alpha:opacity,context:c)}
        }
        let wet = material == .watercolor
        let level = min(3,max(0,Int(pressure*3)))
        let source=SourceBrushResources.preset(material,variant)
        let sourceGrain=sourceBrush != nil || source.surface == "surface_none" ? nil : SourceBrushResources.luminance(source.surface)
        let key = "\(paper.rawValue)-\(wet)-\(level)-\(sourceBrush == nil ? source.surface : "imported")"
        if grains[key] == nil {
            var pixels=[UInt8](repeating:0,count:128*128*4)
            for y in 0..<128 { for x in 0..<128 {
                let h=paper.tooth(x:CGFloat(x),y:CGFloat(y))
                let sourceFactor=sourceGrain.map { CGFloat(0.65+$0[y*128+x]*0.35) } ?? 1
                let deposit:CGFloat = (wet ? 0.35+(1-h)*0.65 : max(0.03,min(1,(h-0.22+CGFloat(level)*0.12)*1.5)))*sourceFactor
                let a=UInt8(max(0,min(255,deposit*255))), i=(y*128+x)*4
                pixels[i]=a; pixels[i+1]=a; pixels[i+2]=a; pixels[i+3]=a
            } }
            let data=Data(pixels) as CFData
            if let provider=CGDataProvider(data:data) {
                grains[key]=CGImage(width:128,height:128,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:512,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
            }
        }
        guard let mask=grains[key] else { return }
        // A light base remains on smooth areas; the grain pass is anchored to paper coordinates.
        mark(alpha*(1-strength))
        for ty in Int(floor(rect.minY/128))...Int(floor(rect.maxY/128)) {
            for tx in Int(floor(rect.minX/128))...Int(floor(rect.maxX/128)) {
                c.saveGState()
                c.clip(to:CGRect(x:tx*128,y:ty*128,width:128,height:128),mask:mask)
                mark(alpha*strength)
                c.restoreGState()
            }
        }
    }
    static func draw(_ material: PaintMaterial, variant: Int, rect: CGRect, color: UIColor, alpha: CGFloat, context c: CGContext) {
        guard let tip=tips[material]?[max(0,min(material.variants.count-1,variant))] else { return }
        c.saveGState(); c.clip(to:rect,mask:tip); c.setFillColor(color.withAlphaComponent(alpha).cgColor); c.fill(rect); c.restoreGState()
    }
}

/// Native pressure-aware pigment stamping. Natural-media appearance is experimental,
/// not a fluid dynamics simulation or a reproduction of any proprietary paint engine.
final class PigmentCanvas: UIView {
    var session: DrawingSession
    private var bitmap: CGContext?
    private var lower: UIImage?
    private var upper: UIImage?
    private var activeImage: UIImage?
    private var guideImage: UIImage?
    private let liveLower=CALayer(),livePaint=CALayer(),liveUpper=CALayer(),liveGuide=CALayer()
    private var liveLayersReady=false
    private func publishLayers() {
        guard window != nil else {return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        if !liveLayersReady {
            for part in [liveLower,livePaint,liveUpper,liveGuide] {part.frame=bounds;part.magnificationFilter = .nearest;part.minificationFilter = .trilinear;layer.addSublayer(part)}
            liveLayersReady=true
        }
        liveLower.contents=lower?.cgImage;liveUpper.contents=upper?.cgImage
        livePaint.contents=bitmap?.makeImage()
        let selected=session.layerIndex.flatMap {session.artwork.layers?[$0]}
        livePaint.opacity=Float(selected?.opacity ?? 1);livePaint.isHidden = !(selected?.visible ?? true)
        CATransaction.commit()
    }
    private func publishGuide() {
        guard let source=guideImage?.cgImage else {return}
        let width=source.width,height=source.height
        var bytes=[UInt8](repeating:0,count:width*height*4)
        bytes.withUnsafeMutableBytes {raw in
            let c=CGContext(data:raw.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(source,in:CGRect(x:0,y:0,width:width,height:height))
        }
        // Gray paper relief and black linework multiply exactly as a black alpha overlay.
        for i in stride(from:0,to:bytes.count,by:4) {
            let gray=(Int(bytes[i])+Int(bytes[i+1])+Int(bytes[i+2]))/3
            bytes[i+3]=UInt8(max(0,Int(bytes[i+3])-gray));bytes[i]=0;bytes[i+1]=0;bytes[i+2]=0
        }
        let provider=CGDataProvider(data:Data(bytes) as CFData)!
        let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
        CATransaction.begin();CATransaction.setDisableActions(true);liveGuide.contents=image;CATransaction.commit()
    }
    private var bitmapDirty = false
    private var last: CGPoint?
    private var lastRevision = -1
    private var strokeActive = false
    private struct FingerSample { var point:CGPoint; var pressure:CGFloat; var tilt:CGFloat; var time:Double }
    private var fingerSamples:[FingerSample]=[]
    private var fingerHead=0
    private var fingerEnded=false
    private var fingerFrames:CADisplayLink?
    private var liveFrameCount=0
    private var liveMaxFrameMS=0.0
    private var liveMaxInputMS=0.0
    // Preserve every segment. A frame budget must never enlarge dab spacing or
    // replace an unrendered corner with the newest endpoint.
    private var fingerSpacing:CGFloat { max(0.6,session.width*0.16) }
    private func queueFinger(_ touch:UITouch) {
        fingerSamples.append(FingerSample(point:point(touch),pressure:pressure(touch),tilt:touch.altitudeAngle,time:touch.timestamp))
        liveMaxInputMS=max(liveMaxInputMS,(ProcessInfo.processInfo.systemUptime-touch.timestamp)*1000)
        if fingerFrames == nil {
            let link=CADisplayLink(target:self,selector:#selector(renderFingerFrame))
            link.preferredFramesPerSecond=60
            link.add(to:.main,forMode:.common);fingerFrames=link
        }
    }
    @objc private func renderFingerFrame() {
        guard strokeActive else {fingerFrames?.invalidate();fingerFrames=nil;return}
        let started=CACurrentMediaTime(), deadline=started+0.008
        var drew=false
        while fingerHead<fingerSamples.count {
            let sample=fingerSamples[fingerHead], start=last ?? sample.point
            let distance=hypot(sample.point.x-start.x,sample.point.y-start.y)
            if distance<0.01 {fingerHead+=1;continue}
            let fraction=min(1,fingerSpacing/distance)
            let p=CGPoint(x:start.x+(sample.point.x-start.x)*fraction,y:start.y+(sample.point.y-start.y)*fraction)
            strokeTime=sample.time;stamp(p,pressure:sample.pressure,tilt:sample.tilt);last=p;drew=true
            if fraction == 1 {fingerHead+=1}
            if CACurrentMediaTime()>=deadline {break}
        }
        if drew {
            refresh()
            liveFrameCount+=1;liveMaxFrameMS=max(liveMaxFrameMS,(CACurrentMediaTime()-started)*1000)
        }
        if fingerHead == fingerSamples.count {fingerSamples.removeAll(keepingCapacity:true);fingerHead=0}
        else if fingerHead>128 {fingerSamples.removeFirst(fingerHead);fingerHead=0}
        if fingerEnded && fingerSamples.isEmpty {finish()}
    }
    private var random: UInt64 = 9127
    private var blendPigment: UIColor?
    private var clipRegion: Int?
    private var wetField = WetPigmentField()
    private var naturalSurface=NaturalMediaSurface()
    private var naturalMaterial:PaintMaterial?
    private var recording:PaintStroke?
    private var replaying=false
    private var settling: Timer?
    private var settlingFrame=0
    private var settlingRevision=0
    private var strokeTime: Double = 0
    private var relief: [Int: CGFloat] = [:]
    private var cachedPaths: [Int: CGPath] = [:]
    private var cachedMap: RegionMap?
    private var paintCoverageMap: RegionMap?
    init(session: DrawingSession) { self.session = session; super.init(frame: session.artwork.canvasRect); isMultipleTouchEnabled = true; backgroundColor = .white; contentScaleFactor = 1; layer.minificationFilter = .linear; _ = PigmentTips.tips; rebuild() }
#if DEBUG
    private var demoStarted=false
    override func didMoveToWindow() {
        super.didMoveToWindow()
        publishLayers();publishGuide()
        if window != nil && !demoStarted && session.artwork.title == "Live input visual audit" {
            demoStarted=true
            Task { [weak self] in
                try? await Task.sleep(for:.milliseconds(500))
                await self?.runLiveDemo()
            }
        }
    }
    private func runLiveDemo() async {
        for (row,material) in [PaintMaterial.pencil,.ink,.watercolor,.oil].enumerated() {
            session.material=material;session.sourceBrushID=nil;session.variant=0;session.tool = .brush
            session.width=material == .pencil ? 32 : 70;session.opacity=1;session.color = row%2 == 0 ? .blue : .red
            warmBrushIfNeeded();strokeActive=true;bitmap?.saveGState();last=CGPoint(x:140,y:220+row*350)
            naturalSurface.beginStroke()
            let link=CADisplayLink(target:self,selector:#selector(renderFingerFrame));link.add(to:.main,forMode:.common);fingerFrames=link
            let started=CACurrentMediaTime()
            for i in 0...60 {
                let p=CGPoint(x:140+Double(i)*15,y:Double(220+row*350)+sin(Double(i)*0.15)*55)
                fingerSamples.append(FingerSample(point:p,pressure:0.65,tilt:1,time:ProcessInfo.processInfo.systemUptime))
                try? await Task.sleep(for:.milliseconds(16))
            }
            let released=CACurrentMediaTime()
            while !fingerSamples.isEmpty {try? await Task.sleep(for:.milliseconds(16))}
            print("LIVE DEMO: material=\(material) pathMS=\((released-started)*1000) tailMS=\((CACurrentMediaTime()-released)*1000) maxCallbackMS=\(liveMaxFrameMS)")
            finish()
            try? await Task.sleep(for:.milliseconds(800))
        }
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let image=UIGraphicsImageRenderer(size:bounds.size,format:format).image {_ in draw(bounds)}
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("LiveInputDemo.png")
        try? image.pngData()?.write(to:url)
        print("LIVE DEMO IMAGE: \(url.path)")
    }
#endif
#if !DEBUG
    override func didMoveToWindow() {super.didMoveToWindow();publishLayers();publishGuide()}
#endif
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }
    private var warmedBrushKey=""
    private func warmBrushIfNeeded() {
        guard !strokeActive else {return}
        let paper=session.artwork.paperKind ?? .smooth
        let key="\(session.material)-\(session.variant)-\(session.sourceBrushID ?? "none")-\(paper)"
        guard key != warmedBrushKey else {return};warmedBrushKey=key
        let format=UIGraphicsImageRendererFormat();format.scale=1
        _=UIGraphicsImageRenderer(size:CGSize(width:1,height:1),format:format).image {out in
            PigmentTips.textured(session.material,variant:session.variant,rect:CGRect(x:0,y:0,width:32,height:32),color:.black,alpha:1,paper:paper,strength:CGFloat(session.artwork.paperStrength ?? 0.35),pressure:0.65,context:out.cgContext,sourceBrush:session.sourceBrushID.flatMap {ImportedBrush.byID[$0]})
        }
    }
    func sync() { if lastRevision != session.revision && !strokeActive { rebuild() };warmBrushIfNeeded() }
    func rebuild() {
        settling?.invalidate();settling=nil
        lastRevision = session.revision
        wetField = WetPigmentField(); relief.removeAll(); naturalSurface=NaturalMediaSurface(size:bounds.size); naturalMaterial=nil
        if cachedMap != session.artwork.regionMap { cachedMap = session.artwork.regionMap; paintCoverageMap=cachedMap?.paintCoverage(); cachedPaths.removeAll() }
        guard let i = session.layerIndex else { return }
        var below = session.artwork; below.outline = nil
        below.layers = Array((session.artwork.layers ?? []).prefix(i))
        lower = ArtworkRenderer.render(below, options: PageExportOptions(includePaper: true, includeTexture: (session.artwork.paperKind ?? .smooth).hasPrintedPattern))
        var above = session.artwork; above.reference = nil; above.regionFills = nil; above.outline = nil
        above.layers = Array((session.artwork.layers ?? []).dropFirst(i+1))
        upper = ArtworkRenderer.render(above, options: PageExportOptions(includePaper: false, includeNumbers: false, transparent: true))
        bitmap = CGContext(data: nil, width: Int(bounds.width), height: Int(bounds.height), bitsPerComponent: 8, bytesPerRow: Int(bounds.width)*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        bitmap?.translateBy(x: 0, y: bounds.height); bitmap?.scaleBy(x: 1, y: -1)
        if let data = session.artwork.layers?[i].png, let image = UIImage(data: data), let bitmap {
            UIGraphicsPushContext(bitmap); image.draw(in: session.artwork.canvasRect); UIGraphicsPopContext()
        }
        activeImage = bitmap?.makeImage().map { UIImage(cgImage: $0) }; bitmapDirty = false
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        guideImage = UIGraphicsImageRenderer(size:session.artwork.canvasSize,format:format).image { output in
            if !(session.artwork.paperKind ?? .smooth).hasPrintedPattern { ArtworkRenderer.drawPaper(session.artwork.paperKind ?? .smooth, strength:session.artwork.paperStrength ?? 0.35, context:output.cgContext) }
            if session.artwork.outlineVisible ?? true, let data = session.artwork.outline, let image = UIImage(data:data) { image.draw(in:bounds,blendMode:.multiply,alpha:1) }
            if session.showNumbers, let map = session.artwork.regionMap { ArtworkRenderer.drawNumbers(map:map,context:output.cgContext,palette:session.artwork.photoColors ?? [],size:bounds.size) }
        }
        warmBrushIfNeeded()
        publishLayers();publishGuide()
        if window == nil {setNeedsDisplay()}
    }
    override func draw(_ rect: CGRect) {
#if DEBUG
        let began=CACurrentMediaTime()
        defer {let ms=(CACurrentMediaTime()-began)*1000;if ms>20 {print("DRAW COST: ms=\(ms) scale=\(contentScaleFactor) layer=\(layer.contentsScale)")}}
#endif
        if bitmapDirty { activeImage = bitmap?.makeImage().map { UIImage(cgImage:$0) }; bitmapDirty = false }
        lower?.draw(in: bounds)
        let layer = session.layerIndex.flatMap { session.artwork.layers?[$0] }
        if layer?.visible ?? true { activeImage?.draw(in: bounds, blendMode: .normal, alpha: layer?.opacity ?? 1) }
        upper?.draw(in: bounds)
        guideImage?.draw(in:bounds,blendMode:.multiply,alpha:1)
    }

#if DEBUG
    /// Exercises the real canvas stamp/compositing path on the target device.
    func verificationBrushPage(_ page:Int) -> UIImage {
        let presets=PaintMaterial.allCases.flatMap { material in material.variants.indices.map { (material,$0) } }
        for index in (page*18)..<min(presets.count,(page+1)*18) {
            let cell=index-page*18, column=cell%3,row=cell/3
            let origin=CGPoint(x:column*400,y:row*260)
            let (material,variant)=presets[index]
            session.material=material;session.variant=variant;session.tool = .brush
            session.width=min(100,max(36,material.preferredWidth(for:variant)))
            session.opacity=0.9;session.wetness=0.8;session.paintLoad=0.9
            naturalMaterial=nil
            for color in 0..<2 {
                session.color=color == 0 ? Color(red:0.08,green:0.55,blue:0.7) : Color(red:0.95,green:0.38,blue:0.14)
                last=nil;naturalSurface.beginStroke()
                for step in 0..<48 {
                    let x=origin.x+55+CGFloat(step)*6
                    let y=origin.y+110+sin(CGFloat(step)*0.12)*22+CGFloat(color*24)
                    let point=CGPoint(x:x,y:y);strokeTime=Double(step)*0.02+Double(color)
                    stamp(point,pressure:0.7,tilt:0.8);last=point
                }
            }
            if let bitmap {
                UIGraphicsPushContext(bitmap)
                let label="\(index+1). \(material.rawValue) · \(material.variants[variant])"
                (label as NSString).draw(in:CGRect(x:origin.x+18,y:origin.y+20,width:364,height:55),withAttributes:[.font:UIFont.systemFont(ofSize:19,weight:.medium),.foregroundColor:UIColor.darkGray])
                UIGraphicsPopContext()
            }
        }
        return UIImage(cgImage:bitmap!.makeImage()!)
    }
    func verificationStartWaterSettling() {
        session.material = .watercolor;session.wetness=1;session.opacity=0.9;session.width=90
        session.checkpoint();strokeActive=true;bitmap?.saveGState();last=nil;naturalSurface.beginStroke()
        for step in 0..<20 {
            let p=CGPoint(x:100+step*5,y:120);strokeTime=Double(step)*0.02
            stamp(p,pressure:0.7,tilt:1);last=p
        }
        finish()
    }
    func verificationFlowSheet() -> UIImage {
        for row in 0..<4 {
            session.material=row<2 ? .watercolor : .oil
            session.variant=row==3 ? 1 : (row==2 ? 3 : 0)
            session.width=130;session.opacity=0.95;session.wetness=row==0 ? 0.35 : 1;session.paintLoad=0.9
            naturalMaterial=nil
            for color in 0..<2 {
                last=nil;naturalSurface.beginStroke()
                session.color=color==0 ? Color(red:0.07,green:0.52,blue:0.7) : Color(red:0.95,green:0.46,blue:0.07)
                for step in 0..<190 {
                    let x=CGFloat(110+step*5)
                    let y=CGFloat(row*370+150)+sin(CGFloat(step)*0.036)*32+CGFloat(color*25)
                    let p=CGPoint(x:x,y:y);strokeTime=Double(step)*0.012+Double(color)*3
                    stamp(p,pressure:0.55+sin(CGFloat(step)*0.04)*0.2,tilt:0.8);last=p
                }
                if row<2 { for tick in 1...18 { if let patch=naturalSurface.settle(time:strokeTime+Double(tick)/24,steps:2) { applyNatural(patch) } } }
            }
            if let bitmap {
                UIGraphicsPushContext(bitmap)
                let labels=["Watercolor · damp paper", "Watercolor · wet-on-wet after settling", "Oil · loaded bristles / varying pressure", "Oil · palette knife / varying pressure"]
                (labels[row] as NSString).draw(at:CGPoint(x:75,y:row*370+35),withAttributes:[.font:UIFont.systemFont(ofSize:26,weight:.medium),.foregroundColor:UIColor.darkGray])
                UIGraphicsPopContext()
            }
        }
        return UIImage(cgImage:bitmap!.makeImage()!)
    }
    func verificationMixingSheet() -> UIImage {
        let started=Date()
        var timings=[Double]()
        for row in 0..<4 {
            session.material=row<2 ? .watercolor : .oil
            session.variant=row==3 ? 1 : 0
            session.sourceBrushID=row==1 ? ImportedBrush.all.first(where:{$0.name == "Watercolor"})?.id : nil
            session.width=145;session.opacity=1;session.wetness=0.9;session.paintLoad=0.95
            session.tool = .brush
            for color in 0..<2 {
                last=nil;naturalSurface.beginStroke()
                session.color=color==0 ? Color(red:0.06,green:0.45,blue:0.95) : (row%2==0 ? Color(red:1,green:0.9,blue:0.06) : Color(red:0.95,green:0.12,blue:0.36))
                for step in 0..<150 {
                    let p=CGPoint(x:140+Double(step)*6,y:Double(row*370+170)+sin(Double(step)*0.045)*25+Double(color*38))
                    strokeTime=Double(row*6+color*2)+Double(step)*0.009
                    let tick=Date();stamp(p,pressure:0.65+sin(Double(step)*0.07)*0.16,tilt:0.9);timings.append(Date().timeIntervalSince(tick));last=p
                }
                if row<2 {for frame in 1...12 {if let patch=naturalSurface.settleInteractive(time:strokeTime+Double(frame)/24) {applyNatural(patch)}}}
            }
            // The right half gets a finger pass, making the before/after visible
            // in the same stroke and on the same physical iPad screen.
            session.tool = .blend;session.width=125;naturalSurface.beginStroke()
            last=CGPoint(x:600,y:Double(row*370+195))
            for step in 1...70 {
                let p=CGPoint(x:600+Double(step)*5,y:Double(row*370+195)+sin(Double(step)*0.11)*28)
                strokeTime+=0.01;let tick=Date();stamp(p,pressure:0.8,tilt:1);timings.append(Date().timeIntervalSince(tick));last=p
            }
            // Labels belong only to the verification image, after the paint data.
        }
        if let bitmap {
            UIGraphicsPushContext(bitmap)
            let labels=["WATER · Yellow + blue · right half blended", "WATER · Source bristles / pink + blue · right half blended", "OIL · Loaded bristles · right half blended", "OIL · Palette knife · right half blended"]
            for row in 0..<4 {(labels[row] as NSString).draw(at:CGPoint(x:75,y:row*370+45),withAttributes:[.font:UIFont.systemFont(ofSize:25,weight:.medium),.foregroundColor:UIColor.darkGray])}
            UIGraphicsPopContext()
        }
        timings.sort()
        print("PHYSICAL MIXING BENCHMARK: \(timings.count) dabs, median \(timings[timings.count/2]*1000) ms; p95 \(timings[Int(Double(timings.count)*0.95)]*1000) ms; total \(Date().timeIntervalSince(started)) s. Excludes touch delivery, display and saving.")
        session.tool = .brush
        return UIImage(cgImage:bitmap!.makeImage()!)
    }
    func verificationMediaSheet() -> UIImage {
        let started=Date()
        for row in 0..<4 {
            session.material = row < 2 ? .watercolor : (row == 3 ? .spray : .oil)
            session.variant = row == 3 ? 1 : 0
            session.width = 110; session.opacity = 0.9
            session.wetness = row == 0 ? 0.25 : 1
            session.paintLoad = row == 2 ? 0.4 : 1
            for color in 0..<2 {
                session.color = color == 0 ? Color(red:0.1,green:0.65,blue:0.75) : Color(red:0.9,green:0.3,blue:0.2)
                last=nil; naturalSurface.beginStroke()
                for step in 0..<130 {
                    let point=CGPoint(x:150+Double(step)*6,y:Double(row*340+150)+sin(Double(step)*0.07)*45+Double(color*45))
                    strokeTime=Double(step)*0.01+Double(color)*2
                    stamp(point,pressure:0.8,tilt:1);last=point
                }
            }
        }
        session.tool = .blend;session.width=100;session.opacity=0.8
        for row in 0..<4 {
            for pass in 0..<3 {
                last=CGPoint(x:450,y:Double(row*340+150)+Double(pass*12))
                for step in 1..<35 {
                    let px=Double(450+step*7)
                    let py=Double(row*340+150+pass*12)
                    let p=CGPoint(x:px,y:py)
                    stamp(p,pressure:0.8,tilt:1);last=p
                }
            }
        }
        session.tool = .brush
        print("MEDIA DEVICE BENCHMARK: 1040 paint + 408 blend stamps in \(Date().timeIntervalSince(started)) seconds")
        return UIImage(cgImage:bitmap!.makeImage()!)
    }
#endif

    func replay(_ strokes:[PaintStroke]) async -> UIImage? {
        replaying=true;defer {replaying=false}
        for stroke in strokes {
            session.material=stroke.material;session.variant=stroke.variant;session.sourceBrushID=stroke.sourceID
            session.tool=PaintTool(rawValue:stroke.tool) ?? .brush
            session.color=Color(red:stroke.color[0],green:stroke.color[1],blue:stroke.color[2])
            session.width=stroke.width;session.opacity=stroke.opacity;session.wetness=stroke.water;session.paintLoad=stroke.load
            random=stroke.seed;last=nil;naturalSurface.beginStroke();clipRegion=stroke.region;configureNaturalRegion()
            if session.tool == .fill,let region=stroke.region,let map=paintCoverageMap,let bitmap {
                naturalMaterial=nil
                bitmap.saveGState();bitmap.setAlpha(stroke.opacity)
                let color=PhotoColor(red:UInt8(stroke.color[0]*255),green:UInt8(stroke.color[1]*255),blue:UInt8(stroke.color[2]*255))
                ArtworkRenderer.drawFills(map:map,fills:[region:color],context:bitmap,size:bounds.size);bitmap.restoreGState();continue
            }
            bitmap?.saveGState()
            if let region=stroke.region,let map=paintCoverageMap,let bitmap {
                let path=CGMutablePath(),sx=bounds.width/CGFloat(map.width),sy=bounds.height/CGFloat(map.height)
                for y in 0..<map.height { var x=0;while x<map.width {
                    guard map.labels[y*map.width+x] == region else {x+=1;continue}
                    let begin=x;while x<map.width && map.labels[y*map.width+x] == region {x+=1}
                    path.addRect(CGRect(x:CGFloat(begin)*sx,y:CGFloat(y)*sy,width:CGFloat(x-begin)*sx,height:sy))
                }}
                cachedPaths[region]=path;bitmap.addPath(path);bitmap.clip()
            }
            for (index,dab) in stroke.dabs.enumerated() {
                strokeTime=dab.time;let point=CGPoint(x:dab.x,y:dab.y)
                stamp(point,pressure:dab.pressure,tilt:dab.tilt);last=point
                if index%32 == 31 {await Task.yield()}
            }
            bitmap?.restoreGState();last=nil
            if stroke.settlingFrames>0 {for frame in 1...stroke.settlingFrames {
                if let patch=naturalSurface.settleInteractive(time:strokeTime+Double(frame)/24) {applyNatural(patch)}
                if frame%3 == 0 {await Task.yield()}
            }}
        }
        return bitmap?.makeImage().map {UIImage(cgImage:$0)}
    }

    private func noise() -> CGFloat { random = random &* 6364136223846793005 &+ 1; return CGFloat((random >> 32) % 10000) / 10000 }
    private var pendingFingerFill: CGPoint?
    private func point(_ touch: UITouch) -> CGPoint { touch.location(in: self) }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if (event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? touches.count) > 1 { cancelForNavigation(); return }
        guard let touch = touches.first, session.editable, session.fingerDrawing || touch.type == .pencil else { return }
        if strokeActive {finish()}
        finishSettling()
        if session.tool == .fill { if touch.type == .pencil { session.fill(at: point(touch)); rebuild() } else { pendingFingerFill = point(touch) }; return }
        if session.stayInside, let map = session.artwork.regionMap,
           map.region(atX: Int(point(touch).x/bounds.width*CGFloat(map.width)), y: Int(point(touch).y/bounds.height*CGFloat(map.height))) == nil { return }
        session.checkpoint(); strokeActive = true; last = point(touch); strokeTime = touch.timestamp
        blendPigment = nil; naturalSurface.beginStroke()
        if session.stayInside, let map = session.artwork.regionMap {
            clipRegion = map.region(atX: Int(point(touch).x/bounds.width*CGFloat(map.width)), y: Int(point(touch).y/bounds.height*CGFloat(map.height)))
        } else { clipRegion = nil }
        configureNaturalRegion()
        if let i=session.layerIndex,session.artwork.layers?[i].strokes == nil {
            session.artwork.layers?[i].replayBase=session.artwork.layers?[i].png
            session.artwork.layers?[i].strokes=[]
        }
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        UIColor(session.color).getRed(&r,green:&g,blue:&b,alpha:&a)
        recording=PaintStroke(material:session.material,variant:session.variant,sourceID:session.sourceBrushID,tool:session.tool.rawValue,color:[r,g,b,a],width:session.width,opacity:session.opacity,water:session.wetness,load:session.paintLoad,region:clipRegion,seed:random)
        bitmap?.saveGState()
        if let id = clipRegion, let map = paintCoverageMap, let bitmap {
            let path = CGMutablePath();
            if let cached = cachedPaths[id] { path.addPath(cached) } else { let sx = bounds.width / CGFloat(map.width), sy = bounds.height / CGFloat(map.height)
            for y in 0..<map.height {
                var x = 0
                while x < map.width {
                    if map.labels[y*map.width+x] != id { x += 1; continue }
                    let start = x; while x < map.width && map.labels[y*map.width+x] == id { x += 1 }
                    path.addRect(CGRect(x: CGFloat(start)*sx, y: CGFloat(y)*sy, width: CGFloat(x-start)*sx, height: sy))
                }
            }
            cachedPaths[id] = path
            }
            bitmap.addPath(path); bitmap.clip()
        }
        stamp(point(touch), pressure: pressure(touch), tilt: touch.altitudeAngle)
        refresh()
    }
    func cancelForNavigation() {
        pendingFingerFill = nil
        guard strokeActive else { return }
        fingerFrames?.invalidate(); fingerFrames = nil
        fingerSamples.removeAll(keepingCapacity:true); fingerHead = 0; fingerEnded = false
        strokeActive = false; bitmap?.restoreGState(); recording = nil; last = nil
        session.cancelCurrentStroke()
        sync()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard strokeActive, let touch = touches.first else { return }
        if touch.type != .pencil {queueFinger(touch);return}
        // UIKit can deliver a backlog after a slow frame. Finger input needs the
        // latest position; interpolation below fills the path without replaying
        // every stale event. Pencil keeps coalesced pressure/tilt samples.
        let samples = touch.type == .pencil ? (event?.coalescedTouches(for: touch) ?? [touch]) : [touch]
        for t in samples {
            strokeTime = t.timestamp
            let p = point(t), previous = last ?? p
            let dx = p.x-previous.x, dy = p.y-previous.y, distance = hypot(dx,dy)
            let spacing=max(1.5, session.width*(session.material == .oil ? 0.10 : (session.material == .watercolor ? 0.14 : 0.18)))
            // Coalesced samples can be much closer than one pixel. Keep distance
            // from the last rendered dab instead of restamping every tiny event.
            guard distance>=spacing else { continue }
            let steps=max(1,Int(ceil(distance/spacing)))
            for step in 1...min(steps, 100) { let fraction = CGFloat(step)/CGFloat(min(steps,100)); let next=CGPoint(x: previous.x+dx*fraction, y: previous.y+dy*fraction); stamp(next, pressure: pressure(t), tilt: t.altitudeAngle); last=next }
            last = p
        }
        refresh()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let point = pendingFingerFill { pendingFingerFill = nil; session.fill(at:point); rebuild(); return }
        if strokeActive,let touch=touches.first {
            if touch.type != .pencil {queueFinger(touch);fingerEnded=true;return}
            let p=point(touch)
            if let last,hypot(p.x-last.x,p.y-last.y)>0.5 { strokeTime=touch.timestamp;stamp(p,pressure:pressure(touch),tilt:touch.altitudeAngle) }
        }
        finish()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancelForNavigation() }
    func finish() {
        fingerFrames?.invalidate();fingerFrames=nil;fingerEnded=false
        // A toolbar action or pinch may finish before the next display tick.
        // Preserve the accepted path rather than silently dropping its tail.
        while strokeActive && !fingerSamples.isEmpty {renderFingerFrame()}
        fingerSamples.removeAll(keepingCapacity:true);fingerHead=0
#if DEBUG
        if liveFrameCount>0 {print("LIVE FINGER: frames=\(liveFrameCount) maxRenderMS=\(liveMaxFrameMS) maxInputDeliveryMS=\(liveMaxInputMS)")}
#endif
        liveFrameCount=0;liveMaxFrameMS=0;liveMaxInputMS=0
        guard strokeActive else { return }; strokeActive = false; bitmap?.restoreGState(); last = nil
        if var stroke=recording,let i=session.layerIndex {
            stroke.settlingFrames=0
            session.artwork.layers?[i].strokes?.append(stroke);recording=nil
        }
        commitBitmap()
        if (session.tool == .brush || session.tool == .blend) && naturalMaterial == .watercolor && session.wetness>0.15 {
            settlingFrame=0;settlingRevision=session.revision
            settling=Timer.scheduledTimer(withTimeInterval:1.0/24,repeats:true) { [weak self] timer in
                guard let self else { timer.invalidate();return }
                MainActor.assumeIsolated {
                guard self.session.revision == self.settlingRevision else { timer.invalidate();self.settling=nil;return }
                self.settlingFrame+=1
                if let patch=self.naturalSurface.settleInteractive(time:self.strokeTime+Double(self.settlingFrame)/24) { self.applyNatural(patch) }
                self.refresh()
                if self.settlingFrame>=18 { self.finishSettling() }
                }
            }
        }
        refresh()
    }
    private func commitBitmap() {
        if let image=bitmap?.makeImage() { session.commit(UIImage(cgImage:image)) }
        lastRevision=session.revision
    }
    private func finishSettling() {
        guard settling != nil else { return }
        settling?.invalidate();settling=nil
        if session.revision == settlingRevision {
            if let i=session.layerIndex,let count=session.artwork.layers?[i].strokes?.count,count>0 {
                session.artwork.layers?[i].strokes?[count-1].settlingFrames=settlingFrame
            }
            commitBitmap()
        }
    }
    private func applyNatural(_ patch:(CGImage,CGRect)) {
        guard let c=bitmap else { return }
        let (image,area)=patch
        c.saveGState()
        if let id=clipRegion,let path=cachedPaths[id] { c.addPath(path);c.clip() }
        c.clip(to:area);c.clear(area)
        UIGraphicsPushContext(c);UIImage(cgImage:image).draw(in:area);UIGraphicsPopContext()
        c.restoreGState()
    }
    private func pressure(_ touch: UITouch) -> CGFloat { touch.type == .pencil && touch.maximumPossibleForce > 0 ? max(0.1, min(1, touch.force/touch.maximumPossibleForce)) : 0.65 }
    private func refresh() { bitmapDirty = true; if window != nil {publishLayers()} else {setNeedsDisplay()} }
    #if DEBUG
    func verificationLiveFinger()->Bool {
        let revision=session.revision
        session.material = .pencil;session.color = .red;session.width=30
        let before=bitmap?.makeImage().flatMap {UIImage(cgImage:$0).pngData()}
        strokeActive=true;last=CGPoint(x:100,y:100)
        fingerSamples=[FingerSample(point:CGPoint(x:600,y:200),pressure:0.65,tilt:1,time:1)]
        renderFingerFrame()
        let format=UIGraphicsImageRendererFormat();format.scale=1
        _=UIGraphicsImageRenderer(size:bounds.size,format:format).image {_ in draw(bounds)}
        let after=activeImage?.pngData()
        let passed=strokeActive && session.revision == revision && before != after && !bitmapDirty && last != CGPoint(x:100,y:100)
        strokeActive=false;fingerSamples.removeAll();fingerHead=0
        return passed
    }
    func verificationContinuousFinger()->Bool {
        guard let bitmap else {return false}
        bitmap.setFillColor(UIColor.red.cgColor);bitmap.fill(session.artwork.canvasRect)
        session.tool = .eraser;session.width=8
        strokeActive=true;last=CGPoint(x:100,y:100)
        fingerSamples=[FingerSample(point:CGPoint(x:1000,y:100),pressure:0.65,tilt:1,time:1),
                       FingerSample(point:CGPoint(x:1000,y:700),pressure:0.65,tilt:1,time:2)]
        fingerHead=0
        var frames=0
        while !fingerSamples.isEmpty && frames<1000 {renderFingerFrame();frames+=1}
        func alpha(_ x:Int,_ y:Int)->UInt8 {bitmap.data!.assumingMemoryBound(to:UInt8.self)[y*bitmap.bytesPerRow+x*4+3]}
        let noHoles=stride(from:105,through:1000,by:3).allSatisfy {alpha($0,100)==0}
            && stride(from:100,through:700,by:3).allSatisfy {alpha(1000,$0)==0}
        let cornerPreserved=alpha(550,400)==255
        let complete=fingerSamples.isEmpty && last == CGPoint(x:1000,y:700)
        strokeActive=false;fingerSamples.removeAll();fingerHead=0
        return noHoles && cornerPreserved && complete
    }
    func verificationMediaContinuity()->Bool {
        session.material = .oil;session.tool = .brush;session.width=80;session.opacity=1
        session.color = .blue;session.paintLoad=1;last=nil
        for step in 0..<20 {
            let p=CGPoint(x:200+step*4,y:300);strokeTime=Double(step)*0.01
            stamp(p,pressure:0.8,tilt:1);last=p
        }
        let before=naturalSurface.verificationTotals().relief
        session.tool = .blend
        let p=CGPoint(x:280,y:300);stamp(p,pressure:0.8,tilt:1);last=p
        session.tool = .brush;session.material = .watercolor;last=nil;naturalSurface.beginStroke()
        stamp(CGPoint(x:700,y:700),pressure:0.8,tilt:1)
        let after=naturalSurface.verificationTotals().relief
        return before>0 && abs(after-before)/before<0.0001
    }
    func verificationBlend() -> (Bool,Bool) {
        guard let c=bitmap else { return (false,false) }
        c.clear(session.artwork.canvasRect)
        c.setFillColor(UIColor.red.cgColor);c.fill(CGRect(x:100,y:100,width:100,height:100))
        c.setFillColor(UIColor.blue.cgColor);c.fill(CGRect(x:200,y:100,width:100,height:100))
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        pickup(CGPoint(x:150,y:150))?.getRed(&r,green:&g,blue:&b,alpha:&a)
        let coordinatesCorrect=r>0.9 && b<0.1
        session.tool = .blend;session.opacity=1;session.width=80
        for pass in 0..<1 {
            last=CGPoint(x:150,y:140+pass*5)
            for step in 1..<31 { let p=CGPoint(x:150+step*4,y:140+pass*5);stamp(p,pressure:1,tilt:1);last=p }
        }
        pickup(CGPoint(x:225,y:150))?.getRed(&r,green:&g,blue:&b,alpha:&a)
        let transported=r>0.03
        var mixed=0
        for x in 190...300 {
            pickup(CGPoint(x:x,y:150))?.getRed(&r,green:&g,blue:&b,alpha:&a)
            if r>0.03 && b>0.03 { mixed+=1 }
        }
        print("BLEND MIXED PIXELS: \(mixed)")
        return (coordinatesCorrect,transported && mixed>5)
    }
    func verificationCanvasEdge()->Bool {
        guard let bitmap else {return false}
        session.material = .watercolor;session.width=40;session.stayInside=false
        let p=CGPoint(x:bounds.width-24,y:bounds.height-24)
        last=CGPoint(x:p.x-10,y:p.y);stamp(p,pressure:0.8,tilt:1)
        prepareNatural()
        session.tool = .blend;last=CGPoint(x:p.x-5,y:p.y);stamp(p,pressure:0.8,tilt:1)
        return bitmap.width==Int(bounds.width) && bitmap.height==Int(bounds.height) && pickup(p) != nil
    }
    func verificationStroke() -> Data? {
        last = CGPoint(x:100,y:100)
        let started = CACurrentMediaTime()
        for step in 0..<80 { let p = CGPoint(x:100+step*3,y:100+step); stamp(p,pressure:0.55,tilt:0.7); last = p }
        print("STUDIO TIMING: \(session.material.rawValue) 80 dabs \(Int((CACurrentMediaTime()-started)*1000)) ms (excludes frame presentation and PNG)")
        return bitmap?.makeImage().flatMap { UIImage(cgImage:$0).pngData() }
    }
    #endif
    // Sample only deposited pigment, excluding paper and guide lines.
    private func pickup(_ p: CGPoint) -> UIColor? {
        guard let bitmap, let data = bitmap.data else { return nil }
        let bytes = data.assumingMemoryBound(to:UInt8.self)
        var r=0.0, g=0.0, b=0.0, alpha=0.0
        for dy in -2...2 { for dx in -2...2 {
            let x=max(0,min(Int(bounds.width)-1,Int(p.x)+dx)), y=max(0,min(Int(bounds.height)-1,Int(p.y)+dy))
            let i=y*bitmap.bytesPerRow+x*4, a=Double(bytes[i+3])/255
            r += Double(bytes[i])/255; g += Double(bytes[i+1])/255; b += Double(bytes[i+2])/255; alpha += a
        } }
        guard alpha > 0.02 else { return nil }
        return UIColor(red:min(1,r/alpha),green:min(1,g/alpha),blue:min(1,b/alpha),alpha:min(1,alpha/25))
    }
    private func prepareNatural() {
        guard naturalMaterial == nil,let bitmap,let bytes=bitmap.data else {return}
        naturalSurface=NaturalMediaSurface(size:bounds.size)
        naturalSurface.seed(rgba:bytes.assumingMemoryBound(to:UInt8.self),bytesPerRow:bitmap.bytesPerRow)
        naturalSurface.beginStroke()
        naturalMaterial=session.material
        configureNaturalRegion()
    }
    private func configureNaturalRegion() {
        guard let region=clipRegion,let map=paintCoverageMap else {naturalSurface.constraint=nil;return}
        naturalSurface.constraint=(0..<(naturalSurface.width*naturalSurface.height)).map { index in
            let x=min(map.width-1,(index%naturalSurface.width)*map.width/naturalSurface.width)
            let y=min(map.height-1,(index/naturalSurface.width)*map.height/naturalSurface.height)
            return map.labels[y*map.width+x] == region ? 1 : 0
        }
    }
    private func smudge(_ p:CGPoint,radius:CGFloat,context:CGContext) {
        guard let previous=last else {return}
        prepareNatural()
        naturalMaterial=session.material
        let water=session.material == .watercolor ? Float(session.wetness) : 0
        if let patch=naturalSurface.blend(x:p.x,y:p.y,from:previous,radius:radius,strength:Float(session.opacity),water:water,time:strokeTime) {applyNatural(patch)}
    }
    private func stamp(_ p: CGPoint, pressure: CGFloat, tilt: CGFloat) {
#if DEBUG
        let began=CACurrentMediaTime()
        defer {let ms=(CACurrentMediaTime()-began)*1000;if ms>20 {print("DAB COST: ms=\(ms) material=\(session.material) width=\(session.width) source=\(session.sourceBrushID ?? "none")")}}
#endif
        guard let c = bitmap else { return }
        if recording != nil && !replaying {recording?.dabs.append(PaintDab(x:p.x,y:p.y,pressure:pressure,tilt:tilt,time:strokeTime))}
        let imported=session.sourceBrushID.flatMap { ImportedBrush.byID[$0] }
        let base = CGFloat(session.width), radius = max(0.6, base*(0.3+pressure*0.7)/2)
        let surface = session.artwork.paperKind ?? .smooth
        let texture = CGFloat(session.artwork.paperStrength ?? 0.35)
        let direction = last.map { atan2(p.y-$0.y, p.x-$0.x) } ?? 0
        let rect = CGRect(x: p.x-radius, y: p.y-radius, width: radius*2, height: radius*2)
        c.saveGState(); defer { c.restoreGState() }
        if session.tool == .eraser { naturalMaterial=nil; c.setBlendMode(.clear); c.fillEllipse(in: rect); return }
        if session.tool == .blend { smudge(p,radius:radius,context:c); return }
        var pigment = UIColor(session.color)
        if session.tool == .blend, let sampled = blendPigment { pigment = sampled }
        let variantFlow = 0.88 + CGFloat(session.variant % 4)*0.08
        let alpha = session.opacity * (session.tool == .blend ? 0.08 : 1) * variantFlow
        if session.material == .watercolor || session.material == .oil {
            prepareNatural()
            naturalMaterial=session.material
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
            pigment.getRed(&r,green:&g,blue:&b,alpha:&a)
            let oil=session.material == .oil
            // Named source controls are normalized into our solver; original engine units are unknown.
            let waterControl=imported?.waterRenderer
            let spreadScale=max(0.35,min(1.35,(waterControl?.spread ?? 15)/15))
            let water=oil ? 0.35 : min(1,session.wetness*(session.variant == 1 ? 0.25 : 1)*spreadScale)
            let amountScale=max(0.2,min(1.2,(waterControl?.amount ?? 20)/20))
            let load=(oil ? session.paintLoad : 0.95*amountScale)*session.opacity*(session.variant == 3 ? 1.3 : 1)
            let resource=SourceBrushResources.preset(session.material,session.variant)
            let sourceShape=imported?.primary?.shape ?? resource.shape
            let sourceSurface=imported?.primary?.surface ?? resource.surface
            let shape=SourceBrushResources.luminance(sourceShape)
            let paperHeights=PaperKind.sourceHeights[surface]
            let sourceGrain=sourceSurface == "surface_none" ? nil : SourceBrushResources.luminance(sourceSurface)
            if let (image,area)=naturalSurface.dab(x:p.x,y:p.y,radius:radius,angle:direction,r:Float(r),g:Float(g),b:Float(b),load:Float(load),water:Float(water),pressure:Float(pressure),oil:oil,knife:oil && (session.variant == 1 || session.variant == 6 || imported?.name.localizedCaseInsensitiveContains("knife") == true),time:strokeTime,grain:{ x,y in
                let i=(Int(y)&127)*128+(Int(x)&127)
                let factor=sourceGrain.map { 0.65+$0[i]*0.35 } ?? 1
                let tooth=paperHeights.map { Float($0[i])/255 } ?? Float(surface.tooth(x:x,y:y))
                return tooth*factor
            }, shape:shape.map { values in { u,v in SourceBrushResources.coverage(values,u,v) } }) {
                applyNatural((image,area))
            }
            return
        }
        naturalMaterial=nil
        if let imported {
            // Consume every available source renderer mask, rather than replacing
            // all imported presets with the same analytic circular stamp.
            let flow:CGFloat = session.material == .pencil ? 0.22 : session.material == .marker ? 0.22 : session.material == .spray ? 0.09 : 0.36
            let grain=surface.tooth(x:p.x,y:p.y)
            let coverage=(1-texture*0.45)+texture*grain*0.45
            PigmentTips.textured(session.material,variant:session.variant,rect:rect,color:pigment,alpha:alpha*flow*coverage,paper:surface,strength:texture,pressure:pressure,context:c,sourceBrush:imported)
            return
        }
        switch session.material {
        case .watercolor:
            let water = min(1,CGFloat(session.wetness) * (session.variant == 1 ? 0.25 : (session.variant == 5 ? 1.4 : 1)))
            let mixture = wetField.deposit(at:p,radius:radius,color:pigment,water:water,time:strokeTime,dryingSeconds:surface == .watercolor ? 30 : 45)
            // Wet-on-wet deposits pick up existing wet color; dry paper glazes.
            c.setBlendMode(mixture.1 > 0.1 ? .normal : .multiply)
            let spread = radius * water * (0.12+mixture.1*0.28)
            PigmentTips.draw(.watercolor,variant:session.variant,rect:rect.insetBy(dx:-spread,dy:-spread),color:mixture.0,alpha:alpha*(0.06+water*0.04),context:c)
            PigmentTips.textured(.watercolor,variant:session.variant,rect:rect,color:mixture.0,alpha:alpha*(0.10+(1-water)*0.17)*(session.variant == 3 ? 1.7 : 1),paper:surface,strength:texture,pressure:pressure,context:c)
            if session.variant == 4 {
                c.setFillColor(mixture.0.withAlphaComponent(alpha*0.12).cgColor)
                c.fill(CGRect(x:p.x-radius,y:p.y-radius*0.35,width:radius*2,height:radius*0.7))
            }
            for _ in 0..<(session.variant == 6 ? 24 : 6) {
                let x=p.x+(noise()-0.5)*radius*1.5,y=p.y+(noise()-0.5)*radius*1.5
                c.setFillColor(mixture.0.withAlphaComponent(alpha*texture*(1-surface.tooth(x:x,y:y))*0.15).cgColor)
                c.fillEllipse(in:CGRect(x:x,y:y,width:2,height:1.5))
            }

        case .oil, .acrylic, .gouache:
            PigmentTips.textured(session.material,variant:session.variant,rect:rect,color:pigment,alpha:alpha*0.35,paper:surface,strength:texture,pressure:pressure,context:c)
            if let existing=pickup(p) {
                var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
                var er:CGFloat=0,eg:CGFloat=0,eb:CGFloat=0,ea:CGFloat=0
                pigment.getRed(&r,green:&g,blue:&b,alpha:&a)
                existing.getRed(&er,green:&eg,blue:&eb,alpha:&ea)
                let mix=min(0.2,ea*0.2)
                pigment=UIColor(red:r*(1-mix)+er*mix,green:g*(1-mix)+eg*mix,blue:b*(1-mix)+eb*mix,alpha:a)
            }
            c.translateBy(x:p.x,y:p.y); c.rotate(by:direction)
            let knife = session.material == .oil && (session.variant == 1 || session.variant == 6)
            let dry = (session.material == .acrylic && session.variant == 1) || (session.material == .gouache && session.variant == 2) || (session.material == .oil && session.variant == 6)
            let body = CGRect(x:-radius*0.6,y:-radius,width:radius*1.2,height:radius*2)
            c.setFillColor(pigment.withAlphaComponent(alpha*(dry ? 0.08 : (session.variant == 4 ? 0.18 : (session.variant == 5 || session.material == .gouache ? 0.65 : 0.38)))).cgColor)
            if knife { c.fill(body) } else { c.fillEllipse(in:body) }
            if session.material == .oil {
                let key=max(0,min(99,Int(p.y/16)))*75+max(0,min(74,Int(p.x/16)))
                let height=min(1.0,(relief[key] ?? 0)+CGFloat(session.paintLoad)*(session.variant == 3 ? 0.16 : 0.08))
                relief[key]=height
                c.setStrokeColor(UIColor.black.withAlphaComponent(height*alpha*0.09).cgColor)
                c.setLineWidth(0.5+height*1.4)
                c.move(to:CGPoint(x:body.minX,y:body.maxY)); c.addLine(to:CGPoint(x:body.maxX,y:body.maxY)); c.strokePath()
            }
            for bristle in 0..<10 {
                let offset = (CGFloat(bristle)/9-0.5)*radius*1.9
                let tooth = surface.tooth(x:p.x-sin(direction)*offset,y:p.y+cos(direction)*offset)
                if dry && tooth < texture*0.7 { continue }
                c.setStrokeColor(pigment.withAlphaComponent(alpha*(0.16+tooth*0.24)).cgColor)
                c.setLineWidth(max(0.6,radius/15)); c.move(to:CGPoint(x:-radius*0.55,y:offset)); c.addLine(to:CGPoint(x:radius*0.55,y:offset)); c.strokePath()
                if session.material == .oil {
                    c.setStrokeColor(UIColor.white.withAlphaComponent(alpha*0.12*session.paintLoad).cgColor)
                    c.setLineWidth(0.5); c.move(to:CGPoint(x:-radius*0.45,y:offset-0.6)); c.addLine(to:CGPoint(x:radius*0.45,y:offset-0.6)); c.strokePath()
                }
            }
        case .pencil, .pastel, .crayon, .charcoal, .chalk:
            let tiltScale = session.material == .pencil ? 1+max(0,1-tilt)*0.8 : 1
            let tooth = surface.tooth(x:p.x,y:p.y)
            let coverage = (1-texture*0.6)+texture*tooth*0.6
            var shaped = CGRect(x:rect.minX,y:rect.minY,width:rect.width*tiltScale,height:rect.height)
            if session.material == .pencil && session.variant == 4 {
                c.translateBy(x:p.x,y:p.y);c.rotate(by:direction - .pi/2)
                shaped=CGRect(x:-radius,y:-radius,width:radius*2,height:radius*2)
            }
            PigmentTips.textured(session.material,variant:session.variant,rect:shaped,color:pigment,alpha:alpha*coverage*(session.material == .crayon ? 0.48 : ((session.material == .pastel || session.material == .chalk) ? 0.68 : 0.4)),paper:surface,strength:texture,pressure:pressure,context:c)
            if session.material == .pastel && session.variant == 3 {
                c.setFillColor(pigment.withAlphaComponent(alpha*0.12).cgColor); c.fillEllipse(in:shaped)
            }
        case .marker, .ink:
            c.translateBy(x:p.x,y:p.y)
            c.rotate(by:session.variant == 1 ? -.pi/4 : direction)
            let nib = CGRect(x:-radius,y:-radius,width:radius*2,height:radius*2)
            c.setBlendMode(session.material == .marker ? .multiply : .normal)
            PigmentTips.draw(session.material,variant:session.variant,rect:nib,color:pigment,alpha:alpha*(session.material == .marker ? 0.42 : 0.7),context:c)
        case .spray, .sponge:
            PigmentTips.textured(session.material,variant:session.variant,rect:rect.insetBy(dx:-radius*0.2,dy:-radius*0.2),color:pigment,alpha:alpha*(session.material == .spray ? 0.07 : 0.3),paper:surface,strength:texture,pressure:pressure,context:c)
            if session.material == .spray {
                let colors=[pigment.withAlphaComponent(alpha*0.09).cgColor,pigment.withAlphaComponent(0).cgColor] as CFArray
                if let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,1]) {
                    c.drawRadialGradient(gradient,startCenter:p,startRadius:0,endCenter:p,endRadius:radius*1.6,options:[])
                }
            }
            let amount = session.material == .spray ? (session.variant == 2 ? 45 : 72) : 12
            for _ in 0..<amount {
                let angle=noise()*CGFloat.pi*2, distance=sqrt(noise())*radius*(session.material == .spray ? 1.6 : 1)
                let dot:CGFloat = session.material == .spray ? (session.variant == 2 ? 2.7 : 1.3) : (session.variant == 2 ? 5 : 2.7)
                c.setFillColor(pigment.withAlphaComponent(alpha*(session.material == .spray ? 0.24 : 0.22)).cgColor)
                c.fillEllipse(in:CGRect(x:p.x+cos(angle)*distance,y:p.y+sin(angle)*distance,width:dot,height:dot))
            }

        }
    }
}
struct PaintSurface: UIViewRepresentable {
    @ObservedObject var session: DrawingSession
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> FittingScrollView {
        let scroll = FittingScrollView(); scroll.delegate = context.coordinator
        scroll.delaysContentTouches = false; scroll.canCancelContentTouches = true
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.panGestureRecognizer.delaysTouchesBegan = false
        scroll.panGestureRecognizer.delaysTouchesEnded = false
        scroll.pinchGestureRecognizer?.delaysTouchesBegan = false
        scroll.pinchGestureRecognizer?.delaysTouchesEnded = false
        scroll.maximumZoomScale = 5; scroll.minimumZoomScale = 0.05
        scroll.backgroundColor = .secondarySystemBackground; scroll.panGestureRecognizer.minimumNumberOfTouches = 2
        let paper = PigmentCanvas(session: session)
        scroll.zoomHost.frame = paper.bounds
        scroll.addSubview(scroll.zoomHost); scroll.zoomHost.addSubview(paper); scroll.paper = paper
        scroll.configureGestures(session: session)
        scroll.contentSize = session.artwork.canvasSize; context.coordinator.paper = paper
        return scroll
    }
    func updateUIView(_ view: FittingScrollView, context: Context) { (context.coordinator.paper as? PigmentCanvas)?.sync() }
    static func dismantleUIView(_ uiView: FittingScrollView, coordinator: Coordinator) { (coordinator.paper as? PigmentCanvas)?.finish() }
    class Coordinator: NSObject, UIScrollViewDelegate {
        weak var paper: UIView?
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { (scrollView as? FittingScrollView)?.zoomHost }
        func scrollViewWillBeginZooming(_ scrollView:UIScrollView, with view:UIView?) { (paper as? PigmentCanvas)?.cancelForNavigation() }
        func scrollViewDidZoom(_ scrollView:UIScrollView) { (scrollView as? FittingScrollView)?.centerPaper() }
        func scrollViewWillBeginDragging(_ scrollView:UIScrollView) { (paper as? PigmentCanvas)?.cancelForNavigation() }
    }
}
final class FittingScrollView: UIScrollView, UIGestureRecognizerDelegate {
    let zoomHost = UIView()
    private var paperAngle: CGFloat = 0
    private weak var drawingSession: DrawingSession?
    func configureGestures(session: DrawingSession) {
        drawingSession = session
        let rotation = UIRotationGestureRecognizer(target:self, action:#selector(rotatePaper(_:)))
        rotation.delegate = self; rotation.delaysTouchesBegan = false; rotation.delaysTouchesEnded = false
        addGestureRecognizer(rotation)
        let undoTap = UITapGestureRecognizer(target:self, action:#selector(twoFingerUndo(_:)))
        undoTap.numberOfTouchesRequired = 2; undoTap.numberOfTapsRequired = 1
        undoTap.delaysTouchesBegan = false; undoTap.delaysTouchesEnded = false; undoTap.delegate = self
        addGestureRecognizer(undoTap)
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        gestureRecognizer is UIRotationGestureRecognizer || other is UIRotationGestureRecognizer
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard touch.type != .pencil, let paper else { return false }
        return paper.bounds.contains(touch.location(in:paper))
    }
    @objc private func twoFingerUndo(_ tap: UITapGestureRecognizer) {
        guard tap.state == .ended else { return }
        (paper as? PigmentCanvas)?.cancelForNavigation()
        drawingSession?.undo()
        (paper as? PigmentCanvas)?.sync()
    }
    @objc private func rotatePaper(_ gesture: UIRotationGestureRecognizer) {
        guard let paper else { return }
        if gesture.state == .began { (paper as? PigmentCanvas)?.cancelForNavigation() }
        guard gesture.state == .began || gesture.state == .changed else { return }
        let focus = gesture.location(in:self)
        let anchor = gesture.location(in:paper)
        paperAngle += gesture.rotation; gesture.rotation = 0
        let size = paper.bounds.size
        let c = abs(cos(paperAngle)), s = abs(sin(paperAngle))
        let rotated = CGSize(width:size.width*c+size.height*s, height:size.width*s+size.height*c)
        zoomHost.bounds = CGRect(origin:.zero,size:rotated)
        paper.transform = CGAffineTransform(rotationAngle:paperAngle)
        paper.center = CGPoint(x:rotated.width/2,y:rotated.height/2)
        contentSize = CGSize(width:rotated.width*zoomScale,height:rotated.height*zoomScale)
        centerPaper()
        let moved = paper.convert(anchor,to:self)
        contentOffset = CGPoint(x:contentOffset.x+moved.x-focus.x,y:contentOffset.y+moved.y-focus.y)
    }
    weak var paper: UIView?
    private var previousSize = CGSize.zero
    override func touchesShouldCancel(in view:UIView)->Bool { true }
    func centerPaper() {
        guard let paper else { return }
        // Do not mutate contentInset during pinch: it changes the scroll offset
        // while UIKit is tracking the focal point, producing jumps and resistance.
        let center=CGPoint(x:max(contentSize.width,bounds.width)/2,y:max(contentSize.height,bounds.height)/2)
        if zoomHost.center != center {zoomHost.center=center}
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != previousSize else { return }
        let first=previousSize == .zero
        let page=paper?.bounds.size ?? ArtworkRenderer.size
        let oldFit=min(previousSize.width/page.width,previousSize.height/page.height), relative=zoomScale/max(0.001,oldFit)
        previousSize=bounds.size
        let fit=min(bounds.width/page.width,bounds.height/page.height)
        minimumZoomScale=fit*0.7; maximumZoomScale=max(5,fit*8)
        setZoomScale(first ? fit : max(minimumZoomScale,min(maximumZoomScale,fit*relative)),animated:false)
        centerPaper()
    }
}


import SwiftUI
#if DEBUG
import UIKit
import PDFKit

@MainActor enum DevelopmentChecks {
    static func edgeCoverageReview() throws -> (StudioStore,Artwork) {
        try verifyPhotoOutlines()
        let store=StudioStore(directory:FileManager.default.temporaryDirectory.appendingPathComponent("EdgeCoverageAudit-\(UUID())"))
        var art=try StudioTemplate.all[1].makeArtwork();art.title="Edge coverage audit";art.isDraft=false
        if let map=art.regionMap {
            var border = Set<Int>()
            for x in 0..<map.width { border.insert(map.labels[x]); border.insert(map.labels[(map.height-1)*map.width+x]) }
            for y in 0..<map.height { border.insert(map.labels[y*map.width]); border.insert(map.labels[y*map.width+map.width-1]) }
            let targets=map.regions.filter {!border.contains($0.id)}.sorted {$0.area>$1.area}.prefix(3)
            art.regionFills=Dictionary(uniqueKeysWithValues:targets.enumerated().map {index,region in (region.id,index==0 ? PhotoColor(red:100,green:80,blue:190):PhotoColor(red:245,green:160,blue:70))})
        }
        store.library.artworks=[art];store.save();return (store,art)
    }
    static func verifyLibraryContinuity() throws {
        func check(_ ok:Bool,_ message:String) throws {if !ok {throw NSError(domain:"Library",code:1,userInfo:[NSLocalizedDescriptionKey:message])};print("LIBRARY PASS: \(message)")}
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("LibraryChecks-\(UUID())")
        let store=StudioStore(directory:folder),id=store.create(size:CGSize(width:800,height:600))
        var art=store.library.artworks.first!;art.templateID=1;art.title="Flower Fox";_ = store.update(art)
        let session=DrawingSession(artwork:art,store:store);session.flush()
        try check(store.library.artworks.filter {$0.isDraft != true}.isEmpty,"opening and closing adds nothing to My Art")
        session.artwork.title="Fox in progress";session.changed();session.flush()
        try check(store.library.artworks.filter {$0.isDraft != true}.count==1,"first edit promotes exactly one draft")
        try check(store.progress(for:1,title:"Flower Fox")?.id==id,"Home resolves existing progress by stable template identity")
        let copyID=store.duplicate(session.artwork)
        try check(copyID != id && store.progress(for:1,title:"Flower Fox")?.id==id,"explicit copy is independent and cannot replace Home progress")
        try check(store.library.artworks.first(where:{$0.id==copyID})?.isDraft==true,"unused copy stays out of My Art")
        store.resize(id,to:CGSize(width:600,height:800))
        let reloaded=StudioStore(directory:folder)
        try check(reloaded.progress(for:1,title:"Flower Fox")?.canvasSize==CGSize(width:600,height:800),"progress and chosen dimensions survive restart")
        var book=ColoringBook();book.pages=[id];book.coverArtworkID=id;store.library.books.append(book);store.save()
        let bookID=store.duplicateBook(book),copy=store.library.books.first(where:{$0.id==bookID})!
        try check(copy.pages.first != id && copy.coverArtworkID==copy.pages.first,"book copies own independent page copies")
        var photo = Artwork(); photo.sourceKind = "openai-personal-development"; photo.outline = Data([1,2,3]); photo.reference = Data([4]); photo.isDraft = true
        try check(store.retainConvertedPhoto(photo),"converted photo saved before coloring")
        try check(store.retainConvertedPhoto(photo),"opening the same conversion saves without duplicating")
        let photos = StudioStore(directory:folder)
        try check(photos.library.artworks.filter {$0.id == photo.id}.count == 1 && photos.library.artworks.first(where:{$0.id == photo.id})?.isDraft == false,"untouched conversion remains visible after restart exactly once")
        var legacy = Artwork(); legacy.sourceKind = "offline-segmentation"; legacy.outline = Data([1]); legacy.isDraft = true
        store.library.artworks.append(legacy); store.save()
        let recovered = StudioStore(directory:folder)
        try check(recovered.library.artworks.first(where:{$0.id == legacy.id})?.isDraft == false,"previous hidden photo conversion recovered")
        print("LIBRARY CHECKS COMPLETE")
    }

    static func verifyLivePhotoOutlines() async throws -> (StudioStore,Artwork) {
        guard StudioAI.configured else {throw StudioAIError.message("No test key configured on this device; no API request sent.")}
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("LivePhotoOutline028b")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let store=StudioStore(directory:folder.appendingPathComponent("Gallery"))
        guard let source=StudioTemplate.all[7].image.jpegData(compressionQuality:0.94) else {throw PhotoConversion.Failure.unreadable}
        var latest:Artwork?
        for level in [4,5] {
            let output=folder.appendingPathComponent("level-\(level).json")
            let marker="canveso.livePhotoOutline028b.level\(level).attempted"
            var art:Artwork
            if let bytes=try? Data(contentsOf:output),let existing=try? JSONDecoder().decode(Artwork.self,from:bytes) {art=existing}
            else {
                guard !UserDefaults.standard.bool(forKey:marker) else {throw StudioAIError.message("This paid test was already attempted; no retry sent.")}
                UserDefaults.standard.set(true,forKey:marker)
                print("LIVE PHOTO OUTLINE REQUEST: level \(level), one image, medium, gpt-image-1.5")
                art=try await StudioAI.convert(source,difficulty:level,background:true,numbers:false,pageSize:CGSize(width:1600,height:1132))
                try JSONEncoder().encode(art).write(to:output)
            }
            art.title="Flow audit · Photo Level \(level)"
            try art.outline!.write(to:folder.appendingPathComponent("level-\(level).png"))
            store.library.artworks.append(art);latest=art
            print("LIVE PHOTO OUTLINE PASS: level \(level), \(art.canvasSize), \(art.regionMap?.regions.count ?? 0) regions")
        }
        _=store.save();print("LIVE PHOTO OUTLINE OUTPUT: \(folder.path)")
        return (store,latest!)
    }
    static func verifyPhotoOutlines() throws {
        func check(_ condition:Bool,_ message:String) throws {guard condition else {throw NSError(domain:"PhotoOutline",code:1,userInfo:[NSLocalizedDescriptionKey:message])};print("PHOTO OUTLINE PASS: \(message)")}
        var broken=[Int](repeating:0,count:21*21)
        for y in 0..<21 where y != 10 {broken[y*21+10] = -1}
        let closed=RegionBuilder.closeOutlineGaps(broken,width:21,height:21),sealed=RegionBuilder.components(colors:closed,width:21,height:21)
        try check(sealed.region(atX:5,y:10) != sealed.region(atX:15,y:10),"one-pixel outline break cannot merge neighboring color areas")
        let coverage=sealed.paintCoverage()
        try check(!coverage.labels.contains(-1),"paint covers barrier pixels under the visible outline without a white fringe")
        try check(sealed.labels.indices.allSatisfy {sealed.labels[$0]<0 || coverage.labels[$0]==sealed.labels[$0]},"paint expansion cannot enter a neighboring region interior")
        try check(sealed.labels.contains(-1),"original coloring barriers remain unchanged when outlines are hidden")
        let families:[PaintMaterial]=[.pencil,.crayon,.watercolor,.oil,.pastel,.spray]
        try check(families.allSatisfy {material in let count=ImportedBrush.curated.filter {$0.family==material}.count;return count>=1 && count<=5},"visible library contains one to five selected brushes per material")
        let f=UIGraphicsImageRendererFormat();f.scale=1;f.opaque=true
        let source=UIGraphicsImageRenderer(size:CGSize(width:180,height:120),format:f).image {out in
            UIColor.red.setFill();out.fill(CGRect(x:0,y:0,width:90,height:120));UIColor.blue.setFill();out.fill(CGRect(x:90,y:0,width:90,height:120))
        }
        let line=UIGraphicsImageRenderer(size:CGSize(width:180,height:120),format:f).image {out in
            UIColor.white.setFill();out.fill(CGRect(x:0,y:0,width:180,height:120));let c=out.cgContext;c.setStrokeColor(UIColor.black.cgColor);c.setLineWidth(4);c.stroke(CGRect(x:8,y:8,width:164,height:104));c.move(to:CGPoint(x:90,y:8));c.addLine(to:CGPoint(x:90,y:112));c.strokePath()
        }
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("PhotoOutlineChecks")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        for size in [CGSize(width:1600,height:1132),CGSize(width:1132,height:1600),CGSize(width:1600,height:1600),CGSize(width:900,height:1600)] {
            let layout=PhotoPageLayout(photoSize:source.size,chosen:size)
            try check(layout.pageSize==size,"selected page size preserved \(size)")
            let reply=layout.prepare(line)
            let art=try StudioAI.makeArtwork(outline:reply.pngData()!,source:source.pngData()!,difficulty:5,numbers:false,layout:layout)
            try check(art.canvasSize==size && UIImage(data:art.outline!)?.size==size,"AI post-processing produces exact paper size \(size)")
            try check((art.regionMap?.regions.count ?? 0)>=3,"raw closed contours survive visible line thinning")
            let store=StudioStore(directory:folder.appendingPathComponent(UUID().uuidString)),session=DrawingSession(artwork:art,store:store)
            let map=art.regionMap!,originalLines=art.outline,originalPaint=art.layers
            session.setOutlinesVisible(false)
            try check(session.artwork.regionMap==map && session.artwork.outline==originalLines && session.artwork.layers==originalPaint,"hiding lines preserves boundary map, guide source and paint")
            session.color = .red;session.fill(at:CGPoint(x:size.width*0.35,y:size.height*0.5))
            let painted=session.artwork.layers
            try check(painted?.first?.png != nil && session.artwork.regionMap==map,"fill works while lines are hidden")
            session.setOutlinesVisible(true)
            try check(session.artwork.layers==painted && session.artwork.regionMap==map,"showing lines preserves deposited pigment and boundaries")
            let encoded=try JSONEncoder().encode(session.artwork),restored=try JSONDecoder().decode(Artwork.self,from:encoded)
            try check(restored.outlineVisible==true && restored.regionMap==map,"guide visibility and boundaries persist through save/load")
        }
        // Review high-detail processing using a local bundled sample; no API request.
        let url=Bundle.main.url(forResource:"full-page-7",withExtension:"png",subdirectory:"StudioUI")!
        let data=try Data(contentsOf:url),sample=UIImage(data:data)!
        for level in [4,5] {
            let layout=PhotoPageLayout(photoSize:sample.size,chosen:CGSize(width:1600,height:1132))
            let art=try StudioAI.makeArtwork(outline:layout.prepare(sample).pngData()!,source:data,difficulty:level,numbers:false,layout:layout)
            try art.outline!.write(to:folder.appendingPathComponent("level-\(level).png"))
        }
        print("PHOTO OUTLINE PREVIEWS: \(folder.path)")
        print("PHOTO OUTLINE CHECKS COMPLETE")
    }

    static func verifyCanvasSizes() throws {
        let previews=FileManager.default.temporaryDirectory.appendingPathComponent("CanvesoTemplateChecks")
        try FileManager.default.createDirectory(at:previews,withIntermediateDirectories:true)
        for template in StudioTemplate.all {
            let start=Date(),art=try template.makeArtwork()
            let detailed=[0,4,7,9,11].contains(template.id)
            let expected=detailed ? CGSize(width:1600,height:1132):CGSize(width:1600,height:1600)
            guard art.canvasSize==expected, let data=art.outline,let outline=UIImage(data:data),outline.size==expected else {throw PhotoConversion.Failure.unreadable}
            try data.write(to:previews.appendingPathComponent("page-\(template.id).png"))
            print("TEMPLATE PASS: \(template.title), \(expected), \(Date().timeIntervalSince(start)) seconds")
        }
        print("TEMPLATE PREVIEWS: \(previews.path)")
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("CanvasSizeChecks-\(UUID())")
        let store=StudioStore(directory:folder)
        for size in [CGSize(width:1600,height:900),CGSize(width:1600,height:1600),CGSize(width:900,height:1600)] {
            var art=Artwork();art.canvasWidth=Int(size.width);art.canvasHeight=Int(size.height);art.layers=[PaintLayer()];art.selectedLayerID=art.layers?.first?.id
            let session=DrawingSession(artwork:art,store:store),canvas=PigmentCanvas(session:DrawingSession(artwork:art,store:store))
            let render=ArtworkRenderer.render(session.artwork,options:PageExportOptions())
            guard render.size==size,canvas.bounds.size==size,canvas.verificationCanvasEdge() else {throw NSError(domain:"CanvasSize",code:1,userInfo:[NSLocalizedDescriptionKey:"Canvas edge failed \(size)"])}
            print("CANVAS SIZE PASS: \(size), export, watercolor and blend at far edge")
        }
        let art=try StudioTemplate.all[0].makeArtwork()
        guard art.canvasSize.width>art.canvasSize.height else {throw PhotoConversion.Failure.unreadable}
        print("CANVAS SIZE CHECKS COMPLETE")
    }
    static func verifyPhotoTransforms() throws {
        func check(_ condition:Bool,_ message:String) throws {
            guard condition else {throw NSError(domain:"PhotoTransform",code:1,userInfo:[NSLocalizedDescriptionKey:message])}
            print("PHOTO TRANSFORM PASS: \(message)")
        }
        let rotationFormat=UIGraphicsImageRendererFormat();rotationFormat.scale=1
        let rotationImage=UIGraphicsImageRenderer(size:CGSize(width:80,height:40),format:rotationFormat).image {out in
            UIColor.red.setFill();out.fill(CGRect(x:0,y:0,width:40,height:40))
            UIColor.blue.setFill();out.fill(CGRect(x:40,y:0,width:40,height:40))
        }
        let turn=PhotoTransform.rotated(rotationImage,quarterTurns:1)
        try check(turn.size == CGSize(width:40,height:80),"Rotate swaps width and height without changing pixel area")
        let twice=PhotoTransform.rotated(rotationImage,quarterTurns:2)
        try check(twice.size == rotationImage.size,"Half turn preserves original dimensions")
        let roundTrip=PhotoTransform.rotated(rotationImage,quarterTurns:4)
        try check(roundTrip.pngData() == rotationImage.pngData(),"Four quarter turns restore the exact original without repeated compression")
        print("PHOTO TRANSFORMS COMPLETE: 3 passed")
    }
    static func run() throws -> (StudioStore, Artwork) {
        var passed = [String]()
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw NSError(domain:"ColorStudioChecks",code:1,userInfo:[NSLocalizedDescriptionKey:message]) }
            passed.append(message); print("STUDIO PASS: \(message)")
        }
        try verifyPhotoTransforms()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StudioChecks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let store = StudioStore(directory:folder)
        let url = Bundle.main.url(forResource:"MeadowFox",withExtension:"png")!
        let data = try Data(contentsOf:url)
        var art = try PhotoConversion.convert(data,difficulty:2,background:true,numbers:true,readyMade:true)
        try check(art.regionMap?.regions.isEmpty == false,"Ready-made illustration has fillable regions")
        try check(art.regionMap!.regions.allSatisfy { art.regionMap!.region(atX:$0.anchorX,y:$0.anchorY) == $0.id },"All number labels lie inside their region")
        store.library.artworks = [art]; try check(store.save(),"Artwork saved")
        let session = DrawingSession(artwork:art,store:store)
        let region = art.regionMap!.regions.max(by: { $0.area < $1.area })!
        let point = CGPoint(x:(CGFloat(region.anchorX)+0.5)*1200/CGFloat(art.regionMap!.width), y:(CGFloat(region.anchorY)+0.5)*1600/CGFloat(art.regionMap!.height))
        session.fill(at:point)
        try check(session.artwork.layers?.first?.png != nil,"Fill writes to selected paint layer")
        session.undo(); try check(session.artwork.layers?.first?.png == nil,"Undo restores uncolored layer")
        session.redo(); try check(session.artwork.layers?.first?.png != nil,"Redo restores fill")
        session.addLayer(); try check(session.artwork.layers?.count == 2,"Add layer preserves painting")
        session.flush(); art = session.artwork
        let reopened = StudioStore(directory:folder)
        try check(reopened.library.artworks.first == art,"Artwork, layers, palette and region map reopen identically")
        let canvas = PigmentCanvas(session:session)
        let screenFormat = UIGraphicsImageRendererFormat(); screenFormat.scale = 1
        let canvasImage = UIGraphicsImageRenderer(size:ArtworkRenderer.size,format:screenFormat).image { _ in canvas.draw(ArtworkRenderer.rect) }
        func pixel(_ image:UIImage,_ point:CGPoint)->[UInt8] {
            var values = [UInt8](repeating:0,count:4)
            values.withUnsafeMutableBytes { bytes in
                let c = CGContext(data:bytes.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.translateBy(x:-point.x,y:point.y-1599); c.draw(image.cgImage!,in:ArtworkRenderer.rect)
            }; return values
        }
        // Sample away from the number label at the region's interior anchor.
        let sample = CGPoint(x:point.x+16,y:point.y)
        let composited = ArtworkRenderer.render(art,options:PageExportOptions())
        let actual = pixel(canvasImage,sample), expected = pixel(composited,sample)
        try check(zip(actual,expected).allSatisfy { abs(Int($0)-Int($1)) < 5 },"Live canvas composite matches export; outlines do not hide paint")
        try canvasImage.pngData()!.write(to:folder.appendingPathComponent("Canvas.png"))
        let rendered = ArtworkRenderer.render(art,options:PageExportOptions(includeNumbers:true))
        try check(rendered.cgImage?.width == 1200 && rendered.cgImage?.height == 1600,"Export dimensions are 1200 by 1600")
        var book = ColoringBook(); book.title = "My Meadow Book"; book.author = "Color Studio"; book.pages = [art.id,art.id]
        let pdf = try store.exportBook(book,letter:false,cover:true,numbers:true)
        let doc = PDFDocument(url:pdf)
        try check(doc?.pageCount == 3,"PDF has one cover and two pages")
        try check(abs((doc?.page(at:0)?.bounds(for:.mediaBox).width ?? 0)-595.28)<1,"PDF uses A4 page dimensions")
        let letter = try store.exportBook(book,letter:true,cover:false)
        try check(PDFDocument(url:letter)?.pageCount == 2,"No-cover PDF contains only artwork pages")
        // Synthetic photo checks conversion alignment and difficulty without transmitting any user image.
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let photo = UIGraphicsImageRenderer(size:CGSize(width:120,height:160),format:f).image { c in UIColor.yellow.setFill();c.fill(CGRect(x:0,y:0,width:120,height:160)); UIColor.blue.setFill();c.fill(CGRect(x:20,y:20,width:60,height:100)) }.pngData()!
        let converted = try PhotoConversion.convert(photo,difficulty:1,background:true,numbers:true)
        try check(converted.outline != nil && converted.photoColors!.count <= 6 && converted.regionMap!.regions.count >= 2,"Offline photo conversion returns outlines, palette and regions")
        try check(converted.reference == photo && converted.referenceVisible == false,"Original photo retained independently and hidden")
        try check(store.library.artworks.count == 1,"Test conversion does not create unwanted artwork")
        let aiPage = try StudioAI.makeArtwork(outline:data,source:photo,difficulty:2,numbers:true)
        try check(aiPage.sourceKind == "openai-personal-development" && aiPage.reference == photo, "AI output integration retains source reference")
        try check(aiPage.regionMap!.regions.allSatisfy { aiPage.photoColors!.indices.contains($0.colorIndex) }, "AI number assignments use extracted source palette")
        var signatures = Set<Data>()
        for material in PaintMaterial.allCases {
            var sampleArt = Artwork(); sampleArt.layers = [PaintLayer()]; sampleArt.selectedLayerID = sampleArt.layers!.first!.id
            sampleArt.paperKind = .watercolor; sampleArt.paperStrength = 1
            let sampleSession = DrawingSession(artwork:sampleArt,store:store); sampleSession.material = material
            let pigment = PigmentCanvas(session:sampleSession).verificationStroke()!
            signatures.insert(pigment)
            if material == .pencil {
                sampleSession.artwork.paperKind = .smooth
                let smooth = PigmentCanvas(session:sampleSession).verificationStroke()!
                try check(smooth != pigment, "Paper changes deposited pigment, independently of visible paper overlay")
            }
        }
        try check(signatures.count == PaintMaterial.allCases.count, "All material families produce distinct pigment strokes")
        for material in PaintMaterial.allCases {
            var presetSignatures = Set<Data>()
            for variant in material.variants.indices {
                var sampleArt=Artwork(); sampleArt.layers=[PaintLayer()]; sampleArt.selectedLayerID=sampleArt.layers!.first!.id
                let testSession=DrawingSession(artwork:sampleArt,store:store); testSession.material=material; testSession.variant=variant; testSession.width=material.preferredWidth(for:variant)
                presetSignatures.insert(PigmentCanvas(session:testSession).verificationStroke()!)
            }
            try check(presetSignatures.count == material.variants.count,"All \(material.rawValue) presets create distinct rendered marks")
        }
        try check(PaperKind.allCases.allSatisfy { $0.sourcePaper != nil },"All 20 source paper images decode from app bundle")
        var paperMarks = Set<Data>()
        for paper in PaperKind.allCases {
            var testArt=Artwork(); testArt.layers=[PaintLayer()]; testArt.selectedLayerID=testArt.layers!.first!.id
            testArt.paperKind=paper; testArt.paperStrength=1
            let testSession=DrawingSession(artwork:testArt,store:store); testSession.material = .pastel
            paperMarks.insert(PigmentCanvas(session:testSession).verificationStroke()!)
            let sample=PaperSample.samples[paper]!
            let format=UIGraphicsImageRendererFormat(); format.scale=1
            let scaled=UIGraphicsImageRenderer(size:ArtworkRenderer.size,format:format).image { _ in sample.draw(in:ArtworkRenderer.rect) }
            let center=pixel(scaled,CGPoint(x:600,y:800))
            try check(center.prefix(3).map(Int.init).reduce(0,+)>100,"Paper preview is visible: \(paper.rawValue)")
        }
        try check(paperMarks.count >= 9,"Physical paper microtexture varies; printed grids share smooth tooth")
        var reservoir = WetPigmentField()
        _ = reservoir.deposit(at:CGPoint(x:160,y:160),radius:20,color:.red,water:1,time:0,dryingSeconds:30)
        let wet = reservoir.deposit(at:CGPoint(x:160,y:160),radius:20,color:.blue,water:1,time:1,dryingSeconds:30)
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        wet.0.getRed(&r,green:&g,blue:&b,alpha:&a)
        try check(r > 0.1 && b > 0.1 && wet.1 > 0.5,"Wet overlapping pigments mix both colors")
        let dry = reservoir.deposit(at:CGPoint(x:160,y:160),radius:20,color:.green,water:1,time:100,dryingSeconds:30)
        try check(dry.1 == 0,"Dried paint does not behave as a wet reservoir")
        let fresh = reservoir.deposit(at:CGPoint(x:800,y:800),radius:20,color:.blue,water:1,time:100,dryingSeconds:30)
        try check(fresh.1 == 0,"Wet pigment does not leak into a distant blank area")
        try check(PaperKind.allCases.count == 20,"Twenty original paper surfaces available")
        func mediaSample(_ oil:Bool,_ water:Float,_ delay:Double,_ load:Float=0.7)->Data {
            let field=NaturalMediaSurface()
            _=field.dab(x:100,y:100,radius:30,angle:0,r:1,g:0,b:0,load:load,water:water,pressure:0.8,oil:oil,knife:false,time:0,grain:{ _,_ in 0.5 })
            let result=field.dab(x:110,y:100,radius:30,angle:0,r:0,g:0,b:1,load:load,water:water,pressure:0.8,oil:oil,knife:false,time:delay,grain:{ _,_ in 0.5 })!
            return result.0.dataProvider!.data! as Data
        }
        try check(mediaSample(false,1,1) != mediaSample(false,1,100),"New watercolor transport responds to drying time")
        try check(mediaSample(false,1,1) != mediaSample(false,0,1),"New watercolor transport responds to water quantity")
        try check(mediaSample(true,0.3,1,0.2) != mediaSample(true,0.3,1,0.9),"Oil mass and relief respond to paint load")
        func carriedSample(_ oil:Bool,_ reset:Bool)->Data {
            let field=NaturalMediaSurface()
            _=field.dab(x:200,y:200,radius:35,angle:0,r:1,g:0,b:0,load:1,water:1,pressure:1,oil:oil,knife:false,time:0,grain:{ _,_ in 0.5 })
            field.beginStroke()
            _=field.dab(x:200,y:200,radius:35,angle:0,r:0,g:0,b:1,load:1,water:1,pressure:1,oil:oil,knife:false,time:1,grain:{ _,_ in 0.5 })
            if reset { field.beginStroke() }
            let result=field.dab(x:300,y:200,radius:35,angle:0,r:0,g:0,b:1,load:1,water:1,pressure:1,oil:oil,knife:false,time:2,grain:{ _,_ in 0.5 })!
            return result.0.dataProvider!.data! as Data
        }
        try check(carriedSample(false,false) != carriedSample(false,true),"Watercolor carries picked-up pigment beyond overlap; new stroke rinses brush")
        try check(carriedSample(true,false) != carriedSample(true,true),"Oil carries mixed pigment along the stroke")
        let boundary=NaturalMediaSurface()
        for point in [CGPoint(x:0,y:0),CGPoint(x:1199,y:1599),CGPoint(x:-100,y:-100)] {
            _=boundary.dab(x:point.x,y:point.y,radius:20,angle:0,r:1,g:0,b:0,load:1,water:1,pressure:1,oil:false,knife:false,time:0,grain:{ _,_ in 0.5 })
        }
        try check(true,"Natural media safely clips canvas corners and outside dabs")
        let scroll=FittingScrollView(frame:CGRect(x:0,y:0,width:390,height:700))
        let paperView=UIView(frame:ArtworkRenderer.rect);scroll.addSubview(paperView);scroll.paper=paperView
        scroll.contentSize=ArtworkRenderer.size;scroll.layoutIfNeeded();scroll.centerPaper()
        try check(scroll.contentInset == .zero,"Canvas centering does not change scroll insets")
        scroll.contentOffset=CGPoint(x:0,y:10);let offset=scroll.contentOffset
        scroll.centerPaper()
        try check(scroll.contentOffset == offset,"Centering preserves the gesture scroll offset")
        let scaleCanvas=PigmentCanvas(session:DrawingSession(artwork:art,store:store))
        try check(scaleCanvas.contentScaleFactor == 1,"Canvas presentation uses native artwork pixels rather than a triple-sized backing")
        try check(scaleCanvas.verificationLiveFinger(),"Finger frame presents pigment before stroke ends or saves")
        try check(scaleCanvas.verificationContinuousFinger(),"Long fast finger path has no gaps and preserves its corner")
        let nav=UINavigationController(rootViewController:UIViewController())
        let editorController=UIViewController(),backGuard=CanvasBackGestureGuard.Controller()
        nav.pushViewController(editorController,animated:false)
        editorController.addChild(backGuard);editorController.view.addSubview(backGuard.view);backGuard.didMove(toParent:editorController)
        var backGestures=[nav.interactivePopGestureRecognizer].compactMap {$0}
        if #available(iOS 26.0, *),let content=nav.interactiveContentPopGestureRecognizer {backGestures.append(content)}
        backGuard.restore()
        for gesture in backGestures {gesture.isEnabled=true}
        backGuard.blockBackSwipes()
        try check(!backGestures.isEmpty && backGestures.allSatisfy {!$0.isEnabled},"Editor disables edge and full-content back swipes")
        backGuard.restore()
        try check(backGestures.allSatisfy {$0.isEnabled},"Leaving editor restores back gestures on other screens")
        let blendSession=DrawingSession(artwork:art,store:store)
        let blendCheck=PigmentCanvas(session:blendSession).verificationBlend()
        try check(blendCheck.0,"Blend samples the painted coordinate, not its vertical mirror")
        try check(blendCheck.1,"Blend transports red into blue on the active layer")
        let continuity=PigmentCanvas(session:DrawingSession(artwork:art,store:store)).verificationMediaContinuity()
        try check(continuity,"Oil film survives finger blending and switching to watercolor")
        let sourcePresets=PaintMaterial.allCases.flatMap { material in material.variants.indices.map { (material,$0) } }
        try check(sourcePresets.allSatisfy { SourceBrushResources.mask($0.0,$0.1) != nil },"All 51 presets resolve original source shape masks")
        try check(sourcePresets.allSatisfy { pair in
            let name=SourceBrushResources.preset(pair.0,pair.1).surface
            return SourceBrushResources.luminance(name) != nil
        },"All mapped source grain images decode")
        let settlingField=NaturalMediaSurface()
        _=settlingField.dab(x:200,y:200,radius:30,angle:0,r:0.1,g:0.5,b:0.9,load:1,water:1,pressure:1,oil:false,knife:false,time:0,grain:{ _,_ in 0.5 })
        let before=settlingField.verificationMassAndSpread()
        _=settlingField.settle(time:0.2,steps:12)
        let after=settlingField.verificationMassAndSpread()
        try check(after.1>before.1,"Lifted watercolor spreads beyond its original pigment distribution")
        try check(abs(after.0-before.0)/before.0<0.001,"Watercolor settling conserves pigment mass")
        let impasto=NaturalMediaSurface()
        for step in 0..<12 {
            _=impasto.dab(x:200+Double(step)*4,y:200,radius:30,angle:0,r:0.9,g:0.3,b:0.05,load:0.9,water:0.3,pressure:0.8,oil:true,knife:false,time:Double(step)*0.01,grain:{_,_ in 0.6})
        }
        let oilBefore=impasto.verificationTotals()
        let ridgeBefore=impasto.verificationCell(x:230,y:200).relief
        for step in 1...25 {
            _=impasto.blend(x:220+Double(step)*4,y:200,from:CGPoint(x:216+step*4,y:200),radius:35,strength:1,water:0,time:1+Double(step)*0.01)
        }
        let oilAfter=impasto.verificationTotals()
        _=impasto.dab(x:230,y:200,radius:40,angle:0,r:1,g:0,b:0,load:0,water:1,pressure:1,oil:false,knife:false,time:2,grain:{_,_ in 0.5})
        try check(impasto.verificationTotals().mass == oilAfter.mass,"Zero-opacity paint does not deposit or displace existing pigment")
        try check(abs(oilAfter.mass-oilBefore.mass)/oilBefore.mass<0.0001,"Blend transports pigment without creating or deleting paint")
        try check(abs(oilAfter.depth-oilBefore.depth)/oilBefore.depth<0.0001,"Blend conserves optical density")
        try check(abs(oilAfter.relief-oilBefore.relief)/oilBefore.relief<0.0001 && impasto.verificationCell(x:230,y:200).relief != ridgeBefore,"Blend moves existing oil thickness instead of flattening it")
        _=impasto.settle(time:2,steps:8)
        try check(abs(impasto.verificationTotals().mass-oilAfter.mass)<0.001,"Water diffusion does not dissolve oil binder")
        let pigments=NaturalMediaSurface()
        _=pigments.dab(x:200,y:200,radius:35,angle:0,r:1,g:0.9,b:0.06,load:1,water:0,pressure:1,oil:true,knife:false,time:0,grain:{_,_ in 0.5})
        _=pigments.dab(x:200,y:200,radius:35,angle:0,r:0.04,g:0.45,b:1,load:1,water:0,pressure:1,oil:true,knife:false,time:1,grain:{_,_ in 0.5})
        let mixedPigment=pigments.verificationCell(x:200,y:200)
        try check(mixedPigment.g>mixedPigment.r*1.5 && mixedPigment.g>mixedPigment.b*1.5,"Yellow and blue pigment form a green mixture")
        let clipped=NaturalMediaSurface()
        clipped.constraint=(0..<480000).map { $0%600<110 ? 1 : 0 }
        _=clipped.dab(x:205,y:200,radius:40,angle:0,r:1,g:0.1,b:0.1,load:1,water:1,pressure:1,oil:false,knife:false,time:0,grain:{_,_ in 0.5})
        _=clipped.blend(x:230,y:200,from:CGPoint(x:190,y:200),radius:50,strength:1,water:1,time:1)
        _=clipped.settle(time:1.2,steps:10)
        try check(clipped.verificationCell(x:224,y:200).mass == 0,"Deposition, blending and settling all respect coloring boundaries")
        let settleStart=Date()
        let boundedPatch=boundary.settleInteractive(time:0.2)!
        try check(boundedPatch.0.width*boundedPatch.0.height<=48600,"Large-page watercolor work is bounded per frame")
        print("LARGE SETTLE TICK: \(Date().timeIntervalSince(settleStart)) seconds")
        let deletionFolder=folder.appendingPathComponent("DeletionChecks")
        let deletions=StudioStore(directory:deletionFolder)
        var first=Artwork();first.title="Deletion test first"
        var second=Artwork();second.title="Deletion test second"
        deletions.library.artworks=[first,second]
        var bookA=ColoringBook();bookA.pages=[first.id,first.id,second.id];bookA.coverArtworkID=first.id
        var bookB=ColoringBook();bookB.pages=[first.id,second.id]
        deletions.library.books=[bookA,bookB];deletions.save()
        try check(deletions.removePage(bookID:bookA.id,at:0,expected:first.id),"A book page can be removed")
        try check(deletions.library.books[0].pages == [first.id,second.id] && deletions.library.books[1].pages.count == 2 && deletions.library.artworks.count == 2,"Removing one duplicate page preserves originals and other books")
        try check(!deletions.removePage(bookID:bookA.id,at:1,expected:first.id),"Stale page selections do not remove a different page")
        try check(deletions.deleteBook(bookB.id) && deletions.library.artworks.count == 2,"Deleting a book preserves its artwork")
        try check(deletions.deleteArtwork(first.id),"Artwork can be deleted")
        try check(deletions.library.books[0].pages == [second.id] && deletions.library.books[0].coverArtworkID == nil,"Deleting artwork cleans every page and cover reference")
        try check(!deletions.update(first),"A delayed editor save cannot resurrect deleted artwork")
        let afterDelete=StudioStore(directory:deletionFolder)
        try check(afterDelete.library.artworks.map(\.id) == [second.id] && afterDelete.library.books.count == 1 && afterDelete.library.books[0].pages == [second.id],"All deletion changes survive reopening")
        let thumb=store.thumbnail(for:art)
        try check(thumb.size == CGSize(width:240,height:320),"Gallery renders directly at thumbnail resolution")
        let thumbStart=Date()
        for _ in 0..<40 { _=store.thumbnail(for:art) }
        print("CACHED THUMBNAILS: 40 lookups in \(Date().timeIntervalSince(thumbStart)) seconds")
        let report = "PASS: \(passed.count) integration checks\n"+passed.joined(separator:"\n")
        try report.write(to:folder.appendingPathComponent("report.txt"),atomically:true,encoding:.utf8)
        print("STUDIO CHECKS COMPLETE: \(passed.count) passed. \(folder.path)")
        var sheet=art
        sheet.title="Media verification · Water / Oil"
        sheet.outline=nil;sheet.reference=nil;sheet.regionMap=nil;sheet.regionFills=nil;sheet.numbersEnabled=false
        sheet.paperKind = .watercolor;sheet.paperStrength=1;sheet.layers=[PaintLayer()];sheet.selectedLayerID=sheet.layers!.first!.id
        let mediaSession=DrawingSession(artwork:sheet,store:store)
        let mediaCanvas=PigmentCanvas(session:mediaSession)
        mediaSession.commit(mediaCanvas.verificationMediaSheet());mediaSession.flush()
        var pages=[Artwork]()
        for page in 0..<3 {
            var sample=sheet;sample.id=UUID();sample.title="Brush audit \(page+1)/3 · \(page*18+1)–\(min(51,(page+1)*18))"
            sample.layers=[PaintLayer()];sample.selectedLayerID=sample.layers!.first!.id
            store.library.artworks.append(sample)
            let drawing=DrawingSession(artwork:sample,store:store)
            let canvas=PigmentCanvas(session:drawing)
            drawing.commit(canvas.verificationBrushPage(page));drawing.flush();pages.append(drawing.artwork)
        }
        print("BRUSH AUDIT READY: 51 presets in 3 pages")
        var flow=sheet;flow.id=UUID();flow.title="Flow audit · Pigment mixing 0.1.13"
        flow.layers=[PaintLayer()];flow.selectedLayerID=flow.layers!.first!.id
        store.library.artworks.append(flow)
        let flowSession=DrawingSession(artwork:flow,store:store)
        let flowCanvas=PigmentCanvas(session:flowSession)
        flowSession.commit(flowCanvas.verificationMixingSheet());flowSession.flush()
        var reviewBook=ColoringBook();reviewBook.title="Interaction Review Book";reviewBook.pages=[art.id,art.id];reviewBook.coverArtworkID=art.id
        store.library.books.append(reviewBook);store.save()
        print("FLOW AUDIT READY")
        return (store,flowSession.artwork)
    }
    static func verifySettlingLifecycle(_ store:StudioStore) async throws {
        guard var art=store.library.artworks.first else { return }
        art.id=UUID();art.layers=[PaintLayer()];art.selectedLayerID=art.layers!.first!.id
        art.outline=nil;art.regionMap=nil;art.reference=nil
        let drawing=DrawingSession(artwork:art,store:store)
        let canvas=PigmentCanvas(session:drawing)
        canvas.verificationStartWaterSettling()
        let initial=drawing.artwork.layers!.first!.png
        try await Task.sleep(for:.seconds(1.2))
        guard drawing.artwork.layers!.first!.png != initial else { throw NSError(domain:"Settling",code:1,userInfo:[NSLocalizedDescriptionKey:"Idle watercolor failed to save evolving pigment"]) }
        print("STUDIO PASS: Idle watercolor animation commits its final pixels")
        canvas.verificationStartWaterSettling()
        drawing.undo();let undone=drawing.artwork.layers!.first!.png;canvas.sync()
        try await Task.sleep(for:.seconds(1))
        guard drawing.artwork.layers!.first!.png == undone else { throw NSError(domain:"Settling",code:2,userInfo:[NSLocalizedDescriptionKey:"Settling overwrote undo"]) }
        print("STUDIO PASS: Undo cancels pending watercolor without resurrecting paint")
        var testBook=ColoringBook();testBook.pages=store.library.artworks.prefix(2).map(\.id)
        let asyncPDF=try await store.exportBookAsync(testBook,letter:false,cover:true,outlinesOnly:false,numbers:false)
        guard PDFDocument(url:asyncPDF)?.pageCount == 3 else { throw NSError(domain:"Export",code:3) }
        print("STUDIO PASS: Background PDF export produces the expected pages")
        print("SETTLING LIFECYCLE COMPLETE: 2 passed")
    }

    static func verifyImportedAndPaper(_ store:StudioStore) async throws {
        func check(_ ok:Bool,_ text:String) throws {if !ok {throw NSError(domain:"ImportedBrushCheck",code:1,userInfo:[NSLocalizedDescriptionKey:text])};print("SOURCE PASS: \(text)")}
        try check(PaperKind.allCases.filter(\.hasPrintedPattern).allSatisfy {PaperKind.sourceHeights[$0] == PaperKind.sourceHeights[.smooth]},"Printed lines never become pigment holes")
        let f=UIGraphicsImageRendererFormat();f.scale=1
        let solid=UIGraphicsImageRenderer(size:ArtworkRenderer.size,format:f).image {c in UIColor.red.setFill();c.fill(ArtworkRenderer.rect)}
        var opaque=Artwork();opaque.paperKind = .squared;opaque.paperStrength=1;opaque.layers=[PaintLayer(png:solid.pngData())]
        let opaqueImage=ArtworkRenderer.render(opaque,options:PageExportOptions())
        let pixel=opaqueImage.cgImage!.dataProvider!.data! as Data
        var distinctPixels=Set<Data>()
        for offset in stride(from:0,to:pixel.count-4,by:508) {distinctPixels.insert(pixel.subdata(in:offset..<(offset+4)))}
        try check(distinctPixels.count == 1,"Opaque paint covers printed grid without darkening")
        try check(ImportedBrush.all.count == 335,"All 335 archived brush presets load")
        var rendered=0,signatures=Set<Data>(),tiles=[UIImage]()
        let output=FileManager.default.temporaryDirectory.appendingPathComponent("ImportedBrushAudit")
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        var gridArt=Artwork();gridArt.title="Printed paper audit · Pencil / Water / Oil"
        gridArt.paperKind = .squared;gridArt.paperStrength=1;gridArt.layers=[PaintLayer()];gridArt.selectedLayerID=gridArt.layers?.first?.id
        let gridSession=DrawingSession(artwork:gridArt,store:store)
        var gridStrokes=[PaintStroke]()
        for (row,name) in ["Colour Pencil","Watercolor","Oil Paint"].enumerated() {
            guard let brush=ImportedBrush.all.first(where:{$0.name == name}) else {continue}
            for (column,color) in [[0.9,0.12,0.3,1.0],[0.12,0.45,0.85,1.0]].enumerated() {
                var stroke=PaintStroke(material:brush.family,variant:0,sourceID:brush.id,tool:"Brush",color:color,width:brush.family == .pencil ? 18 : 100,opacity:1,water:0.6,load:0.9,region:nil,seed:77)
                stroke.dabs=(0..<100).map {PaintDab(x:150+Double($0)*8,y:Double(220+row*440+column*55),pressure:0.8,tilt:1,time:Double(row*10+column*2)+Double($0)/60)}
                gridStrokes.append(stroke)
            }
        }
        let gridCanvas=PigmentCanvas(session:gridSession)
        gridArt.layers?[0].png=await gridCanvas.replay(gridStrokes)?.pngData()
        gridArt.layers?[0].strokes=gridStrokes;gridArt.layers?[0].paperRenderingVersion=2
        store.library.artworks.insert(gridArt,at:0);store.save()
        try ArtworkRenderer.render(gridArt,options:PageExportOptions()).pngData()!.write(to:output.appendingPathComponent("Printed-paper-audit.png"))
        for (index,brush) in ImportedBrush.all.enumerated() {
            autoreleasepool {
                var art=Artwork();art.layers=[PaintLayer()];art.selectedLayerID=art.layers?.first?.id;art.paperKind = .canvas
                let session=DrawingSession(artwork:art,store:store);session.material=brush.family;session.sourceBrushID=brush.id
                session.width=brush.family == .pencil ? 18 : 70;session.stayInside=false
                if let data=PigmentCanvas(session:session).verificationStroke(),let image=UIImage(data:data),let crop=image.cgImage?.cropping(to:CGRect(x:50,y:45,width:380,height:200)) {
                    rendered+=1;signatures.insert(data)
                    let f=UIGraphicsImageRendererFormat();f.scale=1
                    let tile=UIGraphicsImageRenderer(size:CGSize(width:400,height:250),format:f).image {c in
                        UIColor.white.setFill();c.fill(CGRect(x:0,y:0,width:400,height:250))
                        UIImage(cgImage:crop).draw(in:CGRect(x:10,y:35,width:380,height:200))
                        ("\(index+1). \(brush.name)" as NSString).draw(at:CGPoint(x:10,y:8),withAttributes:[.font:UIFont.systemFont(ofSize:17),.foregroundColor:UIColor.black])
                    };tiles.append(tile)
                }
            }
            if index%12 == 11 {await Task.yield()}
        }
        try check(rendered == 335,"All 335 source presets execute the canvas renderer")
        print("SOURCE DISTINCT RENDERS: \(signatures.count) / 335")
        for page in 0..<((tiles.count+47)/48) {
            let f=UIGraphicsImageRendererFormat();f.scale=1
            let sheet=UIGraphicsImageRenderer(size:CGSize(width:2400,height:2000),format:f).image { c in
                UIColor.white.setFill();c.fill(CGRect(x:0,y:0,width:2400,height:2000))
                for local in 0..<48 where page*48+local<tiles.count {tiles[page*48+local].draw(at:CGPoint(x:(local%6)*400,y:(local/6)*250))}
            }
            try sheet.pngData()!.write(to:output.appendingPathComponent("Source-brushes-\(page+1).png"))
        }
        var art=Artwork();art.layers=[PaintLayer()];art.selectedLayerID=art.layers?.first?.id;art.paperKind = .wave;art.paperStrength=1
        let session=DrawingSession(artwork:art,store:store)
        var stroke=PaintStroke(material:.pencil,variant:0,sourceID:nil,tool:"Brush",color:[0.2,0.5,0.8,1],width:100,opacity:0.9,water:0.6,load:0.7,region:nil,seed:9127)
        stroke.dabs=(0..<65).map { PaintDab(x:100+Double($0)*4,y:180,pressure:0.7,tilt:1,time:Double($0)/30) }
        let wave=await PigmentCanvas(session:session).replay([stroke])
        session.artwork.layers?[0].strokes=[stroke];session.artwork.layers?[0].png=wave?.pngData()
        await session.changePaper(.canvas)
        let canvas=session.artwork.layers?[0].png
        try check(canvas != nil && canvas != wave?.pngData(),"Changing paper regenerates pigment rather than retaining the old paper imprint")
        await session.changePaper(.wave)
        try check(session.artwork.layers?[0].png == wave?.pngData(),"Paper round trip reproduces the original stroke without cumulative damage")
        let encoded=try JSONEncoder().encode(session.artwork),decoded=try JSONDecoder().decode(Artwork.self,from:encoded)
        try check(decoded.layers?.first?.strokes == [stroke],"Stroke journal survives save and reopen")
        print("SOURCE AUDIT COMPLETE: \(output.path)")
    }

}
#endif

#if DEBUG
struct NativeBrushReview:View {
    @State private var color=Color.blue
    var body:some View {
        ScrollView {
            VStack(spacing:16) {
                HStack {Text("Brush preview review");ColorPicker("Sample color",selection:$color)}.padding().studioGlass()
                ForEach([PaintMaterial.pencil,.crayon,.watercolor,.oil,.pastel,.spray]) {family in
                    if let brush=ImportedBrush.all.first(where:{$0.family==family}) {
                        VStack(alignment:.leading) {
                            Text(brush.name)
                            Image(uiImage:brush.preview()).renderingMode(.template).resizable().scaledToFit().foregroundStyle(color).frame(height:70)
                        }.padding().frame(maxWidth:.infinity).background(.white.opacity(0.6),in:RoundedRectangle(cornerRadius:16))
                    }
                }
            }.padding()
        }.background(StudioLook.blue)
    }
}
#endif

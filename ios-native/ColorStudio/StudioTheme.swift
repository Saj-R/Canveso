import SwiftUI
import CoreImage

// Reference art is sliced into cached individual assets; controls and labels remain native.
enum StudioLook {
    static let ink = Color(red:0.035,green:0.055,blue:0.30)
    static let blue = Color(red:0.75,green:0.87,blue:0.99)
    static let cream = Color(red:1,green:0.97,blue:0.92)
    static func font(_ size:CGFloat) -> Font { .system(size:size,weight:.heavy,design:.rounded) }
    static let images = NSCache<NSString,UIImage>()
    static func crop(_ file:String,_ rect:CGRect) -> UIImage {
        let key="\(file)-\(rect)" as NSString
        if let image=images.object(forKey:key) {return image}
        guard let url=Bundle.main.url(forResource:file,withExtension:"png",subdirectory:"StudioUI"),let image=UIImage(contentsOfFile:url.path),let cg=image.cgImage else {return UIImage()}
        let scale=CGFloat(cg.width)/1448
        guard let cut=cg.cropping(to:CGRect(x:rect.minX*scale,y:rect.minY*scale,width:rect.width*scale,height:rect.height*scale)) else {return UIImage()}
        let result=UIImage(cgImage:cut);images.setObject(result,forKey:key);return result
    }
    static func icon(_ name:String)->UIImage {
        let names=["Home","My Art","Color Book","Help","Blank Canvas","Take a Photo","Upload a Photo","Brush","Smudge","Eraser","Layers","Paper"]
        if let index=names.firstIndex(of:name),let url=Bundle.main.url(forResource:"icons",withExtension:"png",subdirectory:"StudioUI"),let cg=UIImage(contentsOfFile:url.path)?.cgImage {
            let key="icon-\(index)" as NSString
            if let cached=images.object(forKey:key) {return cached}
            let w=CGFloat(cg.width)/3,h=CGFloat(cg.height)/4
            if let cut=cg.cropping(to:CGRect(x:CGFloat(index%3)*w,y:CGFloat(index/3)*h,width:w,height:h)) {let image=UIImage(cgImage:cut);images.setObject(image,forKey:key);return image}
        }
        let editor:[String:CGRect] = ["Brush":CGRect(x:91,y:116,width:77,height:57),"Smudge":CGRect(x:234,y:116,width:63,height:57),"Eraser":CGRect(x:384,y:116,width:63,height:57),"Layers":CGRect(x:785,y:115,width:76,height:58),"Paper":CGRect(x:921,y:114,width:69,height:61),"Pencil":CGRect(x:1071,y:179,width:156,height:76),"Crayon":CGRect(x:1251,y:181,width:165,height:73),"Watercolor":CGRect(x:1072,y:316,width:158,height:75),"Oil":CGRect(x:1250,y:318,width:164,height:72),"Pastel":CGRect(x:1074,y:455,width:154,height:76),"Spray":CGRect(x:1253,y:453,width:160,height:81)]
        return crop("editor",editor[name] ?? CGRect(x:91,y:116,width:77,height:57))
    }
}
struct StudioRaised:ButtonStyle {
    var selected=false
    var color:Color=StudioLook.cream
    func makeBody(configuration:Configuration)->some View {
        configuration.label.foregroundStyle(StudioLook.ink)
            .padding(.vertical,10).padding(.horizontal,12)
            .studioGlass(cornerRadius:21,tint:selected ? .yellow:color,interactive:true)
            .scaleEffect(configuration.isPressed ? 0.96:1)
            .animation(.easeOut(duration:0.10),value:configuration.isPressed)
    }
}
struct StudioArtIcon:View {
    var name:String
    var body:some View {Image(uiImage:StudioLook.icon(name)).resizable().scaledToFit().scaleEffect(1.3).accessibilityHidden(true)}
}
struct StudioCoin:View {
    var value:String
    var body:some View {
        HStack(spacing:5) {Image(systemName:"circle.inset.filled").foregroundStyle(.orange).overlay(Image(systemName:"sparkle").font(.system(size:8)).foregroundStyle(.yellow));Text(value).font(StudioLook.font(16))}.foregroundStyle(StudioLook.ink)
    }
}
struct StudioFilter:View {
    var name:String
    var selected:Bool
    var action:()->Void
    var body:some View {Button(action:action) {Text(name).font(StudioLook.font(14)).padding(.horizontal,16).padding(.vertical,9).background(selected ? Color.yellow.opacity(0.8):Color.white.opacity(0.55),in:Capsule())}.buttonStyle(.plain).foregroundStyle(StudioLook.ink)}
}
struct StudioTemplate:Identifiable {
    let id:Int
    let title:String
    let category:String
    let paper:PaperKind
    let rect:CGRect
    var image:UIImage {
        if id<6 {return StudioLook.crop("home",rect)}
        return sheetImage("more-art",index:id-6) ?? UIImage()
    }
    private func sheetImage(_ name:String,index:Int,rows:Int=3)->UIImage? {
        let key="sheet-\(name)-\(index)-\(rows)" as NSString
        if let image=StudioLook.images.object(forKey:key) {return image}
        guard let url=Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"StudioUI"),let cg=UIImage(contentsOfFile:url.path)?.cgImage else {return nil}
        let w=CGFloat(cg.width)/2,h=CGFloat(cg.height)/CGFloat(rows)
        guard let cut=cg.cropping(to:CGRect(x:CGFloat(index%2)*w,y:CGFloat(index/2)*h,width:w,height:h)) else {return nil}
        let inset=(name.hasPrefix("matching-") ? 4:(name == "detailed-pages" ? 2:0));let clean=cut.cropping(to:CGRect(x:inset,y:inset,width:cut.width-inset*2,height:cut.height-inset*2)) ?? cut
        let image=UIImage(cgImage:clean);StudioLook.images.setObject(image,forKey:key);return image
    }
    func makeArtwork() throws -> Artwork {
        let detailed=[0,4,7,9,11].contains(id)
        guard let rawSource=sheetImage(id<6 ? "matching-home-outlines":"matching-more-outlines",index:id%6) else {throw PhotoConversion.Failure.unreadable}
        let standalone=detailed ? "full-page-\(id)":(id==8 ? "matching-dinosaur":(id==10 ? "matching-snowman":""))
        let source:UIImage
        if !standalone.isEmpty, let url=Bundle.main.url(forResource:standalone,withExtension:"png",subdirectory:"StudioUI"), let loaded=UIImage(contentsOfFile:url.path) {source=loaded} else {source=rawSource}
        let size=detailed ? CGSize(width:1600,height:1132):CGSize(width:1600,height:1600)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let normalized=UIGraphicsImageRenderer(size:size,format:format).image {out in
            UIColor.white.setFill();out.fill(CGRect(origin:.zero,size:size))
            source.draw(in:detailed ? CGRect(origin:.zero,size:size):StudioStore.fit(source.size,in:CGRect(origin:.zero,size:size)))
        }
        guard let data=normalized.pngData() else {throw PhotoConversion.Failure.unreadable}
        var art=try PhotoConversion.convert(data,difficulty:detailed ? 5:2,background:true,numbers:false,readyMade:true)
        art.outline=TemplateLineArt.render(detailed ? normalized:source,size:size,lineWidth:detailed ? 0.85:1.5).pngData()
        art.title=title;art.paperKind=paper
        if let colors=image.pngData() {let palette=PhotoPalette.fromImageData(colors,maximumColors:8);if !palette.isEmpty {art.photoColors=palette; if var map=art.regionMap {for i in map.regions.indices {map.regions[i].colorIndex %= palette.count};art.regionMap=map}}}
        return art
    }

    static let all:[StudioTemplate] = [
        .init(id:0,title:"Mountain Lake",category:"Nature",paper:.watercolor,rect:CGRect(x:302,y:444,width:310,height:173)),
        .init(id:1,title:"Flower Fox",category:"Animals",paper:.canvas,rect:CGRect(x:665,y:444,width:300,height:173)),
        .init(id:2,title:"Snowy Cottage",category:"Holidays",paper:.smooth,rect:CGRect(x:1023,y:444,width:310,height:173)),
        .init(id:3,title:"Halloween Friends",category:"Holidays",paper:.smooth,rect:CGRect(x:302,y:737,width:310,height:176)),
        .init(id:4,title:"Tropical Parrot",category:"Animals",paper:.watercolor,rect:CGRect(x:666,y:737,width:300,height:176)),
        .init(id:5,title:"Ocean Turtle",category:"Animals",paper:.canvas,rect:CGRect(x:1023,y:737,width:310,height:176)),
        .init(id:6,title:"Rainbow Butterfly",category:"Animals",paper:.smooth,rect:.zero),
        .init(id:7,title:"Sunflower Garden",category:"Nature",paper:.watercolor,rect:.zero),
        .init(id:8,title:"Little Dinosaur",category:"Animals",paper:.canvas,rect:.zero),
        .init(id:9,title:"Coastal Lighthouse",category:"Nature",paper:.watercolor,rect:.zero),
        .init(id:10,title:"Festive Snowman",category:"Holidays",paper:.smooth,rect:.zero),
        .init(id:11,title:"Red Panda",category:"Animals",paper:.watercolor,rect:.zero)]
}

struct StudioPress:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        configuration.label.offset(y:configuration.isPressed ? 3:0).scaleEffect(configuration.isPressed ? 0.95:1)
            .opacity(configuration.isPressed ? 0.85:1).animation(.easeOut(duration:0.10),value:configuration.isPressed)
    }
}

/// Normalize bundled line art to an intentional paper format, then redraw its
/// centerlines at a consistent document-pixel weight without cropping subjects.
enum TemplateLineArt {
    static func render(_ source:UIImage,size:CGSize,lineWidth:CGFloat)->UIImage {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let fitted=UIGraphicsImageRenderer(size:size,format:format).image {out in
            UIColor.white.setFill();out.fill(CGRect(origin:.zero,size:size))
            source.draw(in:StudioStore.fit(source.size,in:CGRect(origin:.zero,size:size)))
        }
        guard let cg=fitted.cgImage else {return fitted}
        if lineWidth>=1.5 {
            let input=CIImage(cgImage:cg)
            if let filter=CIFilter(name:"CIMorphologyMaximum") {
                filter.setValue(input,forKey:kCIInputImageKey);filter.setValue(1.25,forKey:kCIInputRadiusKey)
                if let output=filter.outputImage,let clean=CIContext().createCGImage(output,from:input.extent) {return UIImage(cgImage:clean)}
            }
            return fitted
        }
        let w=cg.width,h=cg.height
        var pixels=[UInt8](repeating:255,count:w*h)
        let worked=pixels.withUnsafeMutableBytes {buffer -> Bool in
            guard let context=CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else {return false}
            context.draw(cg,in:CGRect(x:0,y:0,width:w,height:h));return true
        }
        guard worked else {return fitted}
        var ink=pixels.map { $0<180 ? UInt8(1):UInt8(0) }
        let candidates=(w+1..<w*(h-1)-1).filter {ink[$0] == 1 && $0%w>0 && $0%w<w-1}
        // Zhang-Suen preserves junctions and closed contours while removing
        // variable raster stroke thickness. Only ink pixels are inspected.
        for _ in 0..<32 {
            var removed=0
            for pass in 0..<2 {
                var erase=[Int]()
                for p in candidates where ink[p] == 1 {
                    let a=Int(ink[p-w]),b=Int(ink[p-w+1]),c=Int(ink[p+1]),d=Int(ink[p+w+1]),e=Int(ink[p+w]),f=Int(ink[p+w-1]),g=Int(ink[p-1]),j=Int(ink[p-w-1])
                    let n=a+b+c+d+e+f+g+j
                    guard n>=2 && n<=6 else {continue}
                    let ring=[a,b,c,d,e,f,g,j,a]
                    var changes=0
                    for i in 0..<8 where ring[i]==0 && ring[i+1]==1 {changes += 1}
                    guard changes==1 else {continue}
                    if pass==0 ? (a*c*e==0 && c*e*g==0):(a*c*g==0 && a*e*g==0) {erase.append(p)}
                }
                for p in erase {ink[p]=0};removed += erase.count
            }
            if removed==0 {break}
        }
        return UIGraphicsImageRenderer(size:size,format:format).image {out in
            UIColor.white.setFill();out.fill(CGRect(origin:.zero,size:size))
            let c=out.cgContext;c.setStrokeColor(UIColor.black.cgColor);c.setFillColor(UIColor.black.cgColor)
            c.setLineWidth(lineWidth);c.setLineCap(.round);c.setLineJoin(.round)
            var segments=0
            for p in candidates where ink[p] == 1 {
                let x=p%w,y=p/w,point=CGPoint(x:CGFloat(x)+0.5,y:CGFloat(y)+0.5)
                var connected=false
                for offset in [1,w-1,w,w+1] where ink[p+offset] == 1 {
                    let q=p+offset
                    guard abs(q%w-x)<=1 else {continue}
                    c.move(to:point);c.addLine(to:CGPoint(x:CGFloat(q%w)+0.5,y:CGFloat(q/w)+0.5));connected=true;segments += 1
                    if segments>=512 {c.strokePath();segments=0}
                }
                if !connected && ink[p-1]+ink[p-w-1]+ink[p-w]+ink[p-w+1]==0 {c.strokePath();segments=0;c.fillEllipse(in:CGRect(x:point.x-lineWidth/2,y:point.y-lineWidth/2,width:lineWidth,height:lineWidth))}
            }
            c.strokePath()
        }
    }
}


/// Camera plus a half-painted/half-outline scene explains photo conversion.
struct PhotoConversionActionIcon:View {
    var body:some View {
        Group {
            if let url=Bundle.main.url(forResource:"photo-conversion-action-gold",withExtension:"png",subdirectory:"StudioUI"),let image=UIImage(contentsOfFile:url.path) {
                Image(uiImage:image).resizable().scaledToFit().scaleEffect(1.3)
            }
        }.accessibilityHidden(true)
    }
}

// Payment previews never grant an entitlement or alter conversion balances.
struct StudioMembershipBadge: View {
    @State private var showingPlans = false
    var body: some View {
        Button { showingPlans = true } label: {
            HStack(spacing:3) {
                Image("PayCuteStar").resizable().scaledToFit().scaleEffect(1.6).frame(width:21,height:23)
                Text("Free").font(.system(size:12,weight:.semibold,design:.rounded)).lineLimit(1).fixedSize()
            }.frame(width:66,height:24).fixedSize()
        }.buttonStyle(StudioRaised(selected:true)).foregroundStyle(StudioLook.ink)
            .accessibilityLabel("Free plan. View Plus plans")
            .fullScreenCover(isPresented: $showingPlans) { StudioPayments() }
    }
}

struct StudioPayments: View {
    @Environment(\.dismiss) private var dismiss
    @State private var coins=false
    @State private var yearly=false
    @State private var pack=25
    @State private var notice=false
    private let ink=StudioLook.ink
    private var price:String {pack==10 ? "$4.99":pack==25 ? "$9.99":"$19.99"}
    private func font(_ n:CGFloat,_ weight:Font.Weight = .regular)->Font {.system(size:n,weight:weight,design:.rounded)}
    var body:some View {
        GeometryReader {geo in
            let pad=geo.size.width>700
            let design=CGSize(width:pad ? 1448:899,height:pad ? 1086:1750)
            let scale=min(geo.size.width/design.width,geo.size.height/design.height)
            ZStack {
                Image("PaySky").resizable().scaledToFill().ignoresSafeArea()
                stage(pad:pad).frame(width:design.width,height:design.height)
                    .scaleEffect(scale,anchor:.topLeading)
                    .frame(width:design.width*scale,height:design.height*scale,alignment:.topLeading)
            }.frame(width:geo.size.width,height:geo.size.height).clipped()
        }.background(StudioLook.blue.ignoresSafeArea()).foregroundStyle(ink).preferredColorScheme(.light)
            .alert("Payment preview",isPresented:$notice) {Button("OK",role:.cancel){}} message:{Text("Purchases are not enabled yet. No payment was taken and your plan and balance have not changed. Apple purchases, restoration and policy pages will be connected before launch.")}
    }
    @ViewBuilder private func stage(pad:Bool)->some View {
        ZStack(alignment:.topLeading) {
            RoundedRectangle(cornerRadius:pad ? 46:48)
                .fill(LinearGradient(colors:[Color(red:1,green:0.976,blue:0.94),Color(red:0.995,green:0.96,blue:0.91)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .frame(width:pad ? 1368:851,height:pad ? 780:1275)
                .offset(x:pad ? 40:24,y:pad ? 190:290)
            header(pad:pad)
            if coins {coinContent(pad:pad)} else {planContent(pad:pad)}
        }.frame(width:pad ? 1448:899,height:pad ? 1086:1750,alignment:.topLeading)
    }
    private func art(_ name:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->some View {
        Image(name).resizable().scaledToFit().frame(width:w,height:h).offset(x:x,y:y).accessibilityHidden(true)
    }
    private func text(_ value:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ size:CGFloat,_ weight:Font.Weight = .regular,center:Bool=false)->some View {
        Text(value).font(font(size,weight)).lineSpacing(3).multilineTextAlignment(center ? .center:.leading)
            .frame(width:w,height:h,alignment:center ? .center:.leading).offset(x:x,y:y)
    }
    private func header(pad:Bool)->some View {
        ZStack(alignment:.topLeading) {
            art("PayPlusLogo",pad ? 40:28,pad ? 32:38,pad ? 195:190,pad ? 140:155)
            text(coins ? "Add coins":"More room to create",pad ? 260:235,pad ? 54:70,pad ? 900:535,55,pad ? 37:34,.medium)
            text(coins ? "Turn more photos into coloring pages.":"Turn your photos into coloring pages.",pad ? 260:235,pad ? 112:126,pad ? 900:510,65,pad ? 25:23)
            Button {dismiss()} label: {Image(systemName:"xmark").font(font(pad ? 35:38,.semibold)).frame(width:pad ? 64:70,height:pad ? 64:70)
                .background(LinearGradient(colors:[.white,Color(red:0.97,green:0.95,blue:1)],startPoint:.top,endPoint:.bottom),in:Circle()).overlay(Circle().stroke(.white,lineWidth:2)).shadow(color:.gray.opacity(0.3),radius:3,y:5)}
                .buttonStyle(StudioPress()).offset(x:pad ? 1310:795,y:pad ? 74:99).accessibilityLabel("Close plans")
        }
    }
    private func planContent(pad:Bool)->some View {
        ZStack(alignment:.topLeading) {
            planCard(annual:false,pad:pad).offset(x:pad ? 200:70,y:pad ? 230:328)
            planCard(annual:true,pad:pad).offset(x:pad ? 744:70,y:pad ? 230:520)
            VStack(alignment:.leading,spacing:pad ? 7:17) {
                compactBenefit("PayCoin","1 coin = 1 successful photo conversion",pad:pad)
                compactBenefit("PayBook","Premium coloring pages & books",pad:pad)
                compactBenefit("PayPrinter","Create books & printable PDFs",pad:pad)
                compactBenefit("PayStack","Unused coins stay in your balance",pad:pad)
            }.padding(pad ? 18:24).frame(width:pad ? 1040:759,alignment:.leading)
                .background(Color(red:0.94,green:0.94,blue:0.95),in:RoundedRectangle(cornerRadius:24))
                .offset(x:pad ? 204:70,y:pad ? 425:730)
            actionStack(pad:pad,isCoins:false).offset(x:pad ? 484:190,y:pad ? 675:1110)
            text(yearly ? "$79.99 per year. Auto-renews. Cancel anytime in Settings.":"$7.99 per month. Auto-renews. Cancel anytime in Settings.",pad ? 264:70,pad ? 900:1465,pad ? 920:759,45,pad ? 20:21,center:true)
            footer(pad:pad,y:pad ? 1008:1620)
        }
    }
    private func compactBenefit(_ image:String,_ title:String,pad:Bool)->some View {
        HStack(spacing:pad ? 15:20) {
            Image(image).resizable().scaledToFit().frame(width:pad ? 39:58,height:pad ? 35:48)
            Text(title).font(font(pad ? 23:26)).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func actionStack(pad:Bool,isCoins:Bool)->some View {
        let w:CGFloat=pad ? 480:519,h:CGFloat=pad ? 55:78
        return VStack(spacing:pad ? 14:20) {
            goldButton(isCoins ? "Buy \(pack) coins · \(price)":"Continue with \(yearly ? "Yearly":"Monthly")",width:w,height:h) {notice=true}
            Button {coins.toggle()} label:{
                Text(isCoins ? "View Plus plans":"Buy coins instead").font(font(pad ? 24:29,.medium)).foregroundStyle(.white)
                    .frame(width:w,height:h)
                    .background(LinearGradient(colors:[Color(red:0.68,green:0.33,blue:1),Color(red:0.43,green:0.13,blue:0.8)],startPoint:.top,endPoint:.bottom),in:Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.8),lineWidth:2))
            }.buttonStyle(StudioPress())
            outlineButton("Keep drawing without a plan",width:w,height:h) {dismiss()}
        }
    }
    private func planCard(annual:Bool,pad:Bool)->some View {
        let selected=annual==yearly
        let width:CGFloat=pad ? 504:759,height:CGFloat=pad ? 155:168
        return Button {yearly=annual} label:{
            ZStack(alignment:.topLeading) {
                RoundedRectangle(cornerRadius:34).fill(.white.opacity(0.05)).overlay(RoundedRectangle(cornerRadius:34).stroke(selected ? Color.purple:Color.gray.opacity(0.4),lineWidth:selected ? 2.5:2))
                Image(annual ? "PayYearly":"PayMonthly").resizable().scaledToFit().frame(width:pad ? 100:116,height:pad ? 116:124).offset(x:pad ? 17:24,y:20)
                VStack(alignment:.leading,spacing:annual ? 3:8) {
                    Text(annual ? "Yearly":"Monthly").font(font(pad ? 27:33,.medium))
                    Text(annual ? "$79.99 / year":"$7.99 / month").font(font(pad ? 27:33,.medium))
                    if annual {Text("$6.67 / month, billed yearly").font(font(pad ? 19:24))}
                    HStack(spacing:10) {Image("PayCoin").resizable().scaledToFit().frame(width:pad ? 24:28,height:pad ? 24:28);Text("20 coins every month").font(font(pad ? 20:25))}
                }.offset(x:pad ? 132:160,y:pad ? 17:17)
                Image(systemName:selected ? "largecircle.fill.circle":"circle").font(.system(size:32,weight:.ultraLight)).foregroundStyle(selected ? Color.purple:Color.gray.opacity(0.6)).offset(x:width-55,y:24)
                if annual {Text("Save 17%").font(font(pad ? 20:24,.medium)).foregroundStyle(.purple).padding(.horizontal,22).padding(.vertical,8).background(Color(red:0.9,green:0.77,blue:1),in:Capsule()).offset(x:width-195,y:-21)}
            }.frame(width:width,height:height)
        }.buttonStyle(StudioPress()).accessibilityAddTraits(selected ? .isSelected:[])
    }
    private func benefit(_ image:String,_ title:String,x:CGFloat,y:CGFloat,width:CGFloat)->some View {
        HStack(spacing:24) {Image(image).resizable().scaledToFit().frame(width:105,height:85);Text(title).font(font(28)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)}
            .frame(width:width,height:90,alignment:.leading).offset(x:x,y:y)
    }
    private func goldButton(_ title:String,width:CGFloat,height:CGFloat,action:@escaping()->Void)->some View {
        Button(action:action) {Text(title).font(font(height<65 ? 24:29,.medium)).frame(width:width,height:height)
            .background(LinearGradient(stops:[.init(color:Color(red:1,green:0.94,blue:0.25),location:0),.init(color:Color(red:1,green:0.78,blue:0),location:0.5),.init(color:Color(red:1,green:0.68,blue:0.01),location:1)],startPoint:.top,endPoint:.bottom),in:Capsule())
            .overlay(Capsule().stroke(.white,lineWidth:6)).overlay(Capsule().stroke(Color.orange,lineWidth:1).padding(5)).shadow(color:.gray.opacity(0.35),radius:3,y:6)}.buttonStyle(StudioPress())
    }
    private func outlineButton(_ title:String,width:CGFloat,height:CGFloat,action:@escaping()->Void)->some View {
        Button(action:action) {Text(title).font(font(height<65 ? 23:28,.medium)).frame(width:width,height:height).overlay(Capsule().stroke(ink,lineWidth:2.5))}.buttonStyle(StudioPress())
    }
    private func footer(pad:Bool,y:CGFloat)->some View {
        HStack(spacing:pad ? 34:35) {
            Button("Restore Purchases") {notice=true};Text("·");Button("Terms") {notice=true};Text("·");Button("Privacy") {notice=true}
        }.font(font(pad ? 19:21)).foregroundStyle(Color(red:0.13,green:0.17,blue:0.53)).frame(width:pad ? 800:740,height:40).offset(x:pad ? 324:80,y:y)
    }
    private func coinContent(pad:Bool)->some View {
        ZStack(alignment:.topLeading) {
            HStack(spacing:12) {Image("PayCoin").resizable().scaledToFit().frame(width:42,height:42);Text("— coins").font(font(25,.medium))}
                .padding(.horizontal,22).padding(.vertical,4).background(Color.purple.opacity(0.09),in:Capsule()).overlay(Capsule().stroke(.purple.opacity(0.35),lineWidth:2))
                .offset(x:pad ? 620:335,y:pad ? 210:305).accessibilityLabel("Coin balance not active yet")
            ForEach(Array([10,25,55].enumerated()),id:\.element) {index,value in
                packCard(value,pad:pad).offset(x:pad ? CGFloat(220+index*344):70,y:pad ? 280:CGFloat(390+index*154))
            }
            VStack(alignment:.leading,spacing:pad ? 10:18) {
                compactBenefit("PayCoin","1 coin = 1 successful photo conversion",pad:pad)
                compactBenefit("PayBook","One-time purchase · No subscription",pad:pad)
                compactBenefit("PayStack","Coins never expire",pad:pad)
            }.padding(22).frame(width:pad ? 1000:759,alignment:.leading)
                .background(Color(red:0.94,green:0.94,blue:0.95),in:RoundedRectangle(cornerRadius:24))
                .offset(x:pad ? 224:70,y:pad ? 500:900)
            actionStack(pad:pad,isCoins:true).offset(x:pad ? 484:190,y:pad ? 690:1150)
            text("Purchases are not enabled yet.",pad ? 400:130,pad ? 913:1480,pad ? 648:639,40,pad ? 20:22,center:true)
            footer(pad:pad,y:pad ? 1008:1620)
        }
    }
    private func packCard(_ value:Int,pad:Bool)->some View {
        let selected=pack==value
        return Button {pack=value} label:{
            ZStack(alignment:.topLeading) {
                RoundedRectangle(cornerRadius:34).fill(selected ? Color.purple.opacity(0.04):.clear).overlay(RoundedRectangle(cornerRadius:34).stroke(selected ? Color.purple:Color.gray.opacity(0.4),lineWidth:selected ? 2.5:2))
                Image("PayPack\(value)").resizable().scaledToFit().frame(width:pad ? 118:120,height:pad ? 90:100).offset(x:pad ? 91:28,y:pad ? 18:16)
                Text("\(value) coins").font(font(pad ? 28:32,.medium)).offset(x:pad ? 92:180,y:pad ? 111:43)
                Text(value==10 ? "$4.99":value==25 ? "$9.99":"$19.99").font(font(pad ? 28:32)).offset(x:pad ? 105:486,y:pad ? 155:43)
                Image(systemName:selected ? "largecircle.fill.circle":"circle").font(.system(size:43,weight:.ultraLight)).foregroundStyle(selected ? Color.purple:Color.gray.opacity(0.6)).offset(x:pad ? 255:680,y:pad ? 18:43)
            }.frame(width:pad ? 320:759,height:pad ? 205:132)
        }.buttonStyle(StudioPress()).accessibilityAddTraits(selected ? .isSelected:[])
    }
}

/// Catalog preview only. Never implies a purchased entitlement.
struct StudioContentLock: View {
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: "lock.fill")
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(Color(red: 0.52, green: 0.22, blue: 0.85))
                .shadow(color: .white, radius: 1, y: 1)
            Text("Plus").font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(StudioLook.ink)
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.95), lineWidth: 2))
        .shadow(color: .purple.opacity(0.18), radius: 7, y: 3)
        .accessibilityLabel("Plus content. View plans to unlock")
        .allowsHitTesting(false)
    }
}

/// Native glass belongs to navigation/controls, never to the artwork itself.
private struct StudioGlassSurface: ViewModifier {
    var cornerRadius:CGFloat
    var tint:Color
    var interactive:Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder func body(content:Content)->some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            content.glassEffect(.regular.tint(tint.opacity(0.24)).interactive(interactive),in:RoundedRectangle(cornerRadius:cornerRadius))
        } else {
            content.background(reduceTransparency ? tint : tint.opacity(0.82),in:RoundedRectangle(cornerRadius:cornerRadius))
                .background(.regularMaterial,in:RoundedRectangle(cornerRadius:cornerRadius))
                .overlay(RoundedRectangle(cornerRadius:cornerRadius).stroke(.white.opacity(0.6),lineWidth:1))
        }
    }
}
extension View {
    func studioGlass(cornerRadius:CGFloat=22,tint:Color=StudioLook.cream,interactive:Bool=false)->some View {
        modifier(StudioGlassSurface(cornerRadius:cornerRadius,tint:tint,interactive:interactive))
    }
}

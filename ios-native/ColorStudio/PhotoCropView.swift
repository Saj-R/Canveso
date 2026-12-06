import SwiftUI

enum PhotoTransform {
    static func rotated(_ image:UIImage,quarterTurns:Int)->UIImage {
        let turns=((quarterTurns%4)+4)%4
        guard turns != 0 else {return image}
        let size=turns%2 == 0 ? image.size : CGSize(width:image.size.height,height:image.size.width)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        return UIGraphicsImageRenderer(size:size,format:format).image {output in
            let c=output.cgContext
            c.translateBy(x:size.width/2,y:size.height/2)
            c.rotate(by:CGFloat(turns)*(.pi/2))
            image.draw(in:CGRect(x:-image.size.width/2,y:-image.size.height/2,width:image.size.width,height:image.size.height))
        }
    }
}

struct PhotoCropView:View {
    let image:UIImage
    var cropped:(Data)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var shape="Original"
    @State private var zoom=1.0
    @State private var offset=CGSize.zero
    @State private var dragOrigin=CGSize.zero
    @State private var pinchOrigin=1.0
    @State private var pinching=false
    private var ratio:CGFloat {
        switch shape {case "Portrait":return 0.75;case "Square":return 1;case "Landscape":return 4/3
        default:return image.size.width/max(1,image.size.height)}
    }
    var body:some View {
        NavigationStack {
            GeometryReader {geometry in
                let availableHeight=max(80,geometry.size.height-260)
                let width=max(40,min(geometry.size.width-40,availableHeight*ratio))
                let height=width/ratio
                ScrollView { VStack(spacing:16) {
                    Text("Only the photo inside the frame will be kept.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
                    ZStack {
                        Color.white
                        Image(uiImage:image).resizable()
                            .frame(width:image.size.width*scale(width,height),height:image.size.height*scale(width,height)).offset(offset)
                    }.frame(width:width,height:height).clipped()
                        .overlay {
                            ZStack {
                                Rectangle().stroke(.white,lineWidth:2)
                                Path {p in
                                    for i in 1...2 {
                                        let x=width*CGFloat(i)/3,y=height*CGFloat(i)/3
                                        p.move(to:CGPoint(x:x,y:0));p.addLine(to:CGPoint(x:x,y:height))
                                        p.move(to:CGPoint(x:0,y:y));p.addLine(to:CGPoint(x:width,y:y))
                                    }
                                }.stroke(.white.opacity(0.55),lineWidth:0.7)
                            }.allowsHitTesting(false)
                        }
                        .contentShape(Rectangle())
                        .gesture(DragGesture().onChanged {value in
                            offset=limited(CGSize(width:dragOrigin.width+value.translation.width,height:dragOrigin.height+value.translation.height),width,height)
                        }.onEnded {_ in dragOrigin=offset})
                        .simultaneousGesture(MagnificationGesture().onChanged {value in
                            if !pinching {pinchOrigin=zoom;pinching=true}
                            zoom=min(3,max(1,pinchOrigin*value))
                        }.onEnded {_ in pinchOrigin=zoom;pinching=false})
                    Text("Drag to position · Pinch to zoom").font(.caption).foregroundStyle(.secondary)
                    Picker("Crop shape",selection:$shape) {
                        ForEach(["Original","Portrait","Square","Landscape"],id:\.self) {Text($0).tag($0)}
                    }.pickerStyle(.segmented).padding(.horizontal)
                    HStack {
                        Text("Zoom").font(.caption)
                        Slider(value:$zoom,in:1...3).accessibilityLabel("Crop zoom")
                        Button("Reset") {reset()}.buttonStyle(.borderless)
                    }.padding(.horizontal)
                    Button {finish(width,height)} label: {Text("Apply Crop").frame(maxWidth:.infinity,minHeight:36)}
                        .buttonStyle(.borderedProminent).padding(.horizontal)
                    Spacer(minLength:0)
                }.padding(.top,12).frame(maxWidth:.infinity)
                    .onChange(of:shape) {_,_ in reset()}
                    .onChange(of:zoom) {_,_ in offset=limited(offset,width,height);dragOrigin=offset;if !pinching {pinchOrigin=zoom}}
                }
            }
            .navigationTitle("Crop Photo").navigationBarTitleDisplayMode(.inline)
            .toolbar {ToolbarItem(placement:.cancellationAction) {Button("Cancel") {dismiss()}}}
        }
    }
    private func reset() {zoom=1;pinchOrigin=1;offset = .zero;dragOrigin = .zero}
    private func scale(_ width:CGFloat,_ height:CGFloat)->CGFloat {max(width/image.size.width,height/image.size.height)*zoom}
    private func limited(_ proposed:CGSize,_ width:CGFloat,_ height:CGFloat)->CGSize {
        let s=scale(width,height),maxX=max(0,(image.size.width*s-width)/2),maxY=max(0,(image.size.height*s-height)/2)
        return CGSize(width:min(maxX,max(-maxX,proposed.width)),height:min(maxY,max(-maxY,proposed.height)))
    }
    private func finish(_ width:CGFloat,_ height:CGFloat) {
        let output=CGSize(width:1200,height:1200/ratio),factor=1200/width,s=scale(width,height)*factor
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let result=UIGraphicsImageRenderer(size:output,format:format).image {c in
            UIColor.white.setFill();c.fill(CGRect(origin:.zero,size:output))
            image.draw(in:CGRect(x:(output.width-image.size.width*s)/2+offset.width*factor,y:(output.height-image.size.height*s)/2+offset.height*factor,width:image.size.width*s,height:image.size.height*s))
        }
        if let data=result.jpegData(compressionQuality:0.95) {cropped(data)}
        dismiss()
    }
}

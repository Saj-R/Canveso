import SwiftUI
import PhotosUI

struct NewArtworkView: View {
    @EnvironmentObject var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    var initialMode:String = ""
    var opened: (UUID) -> Void
    @State private var photoPicker=false
    @State private var newCanvas=false
    @State private var didStart=false
    @State private var photo: PhotosPickerItem?
    @State private var data: Data?
    @State private var camera = false
    @State private var originalPhoto:Data?
    @State private var rotationBase:Data?
    @State private var quarterTurns=0
    @State private var difficulty = 2
    @State private var background = true
    @State private var numbers = false
    @State private var busy = false
    @State private var result: Artwork?
    @State private var issue: String?
    @State private var showCrop = false
    @State private var useAI = false
    @State private var confirmAI = false
    @State private var aiSetup = false
    @State private var liveOutline:UIImage?
    @State private var previewBusy=false
    private var previewKey:String {"\(data?.hashValue ?? 0)-\(difficulty)-\(pageFormat)"}
    @State private var pageFormat="Photo size"
    private let pageFormats=["Photo size","A4 Portrait","A4 Landscape","Square","Instagram Post","Story"]
    private var chosenPageSize:CGSize? {
        switch pageFormat {
        case "A4 Portrait":CGSize(width:1132,height:1600)
        case "A4 Landscape":CGSize(width:1600,height:1132)
        case "Square":CGSize(width:1600,height:1600)
        case "Instagram Post":CGSize(width:1280,height:1600)
        case "Story":CGSize(width:900,height:1600)
        default:nil
        }
    }
    private func creationCardLabel(_ title:String,caption:String,tint:Color)->some View {
        HStack(spacing:18) {StudioArtIcon(name:title).frame(width:72,height:64);VStack(alignment:.leading,spacing:5) {Text(title).font(StudioLook.font(18));Text(caption).font(.subheadline)};Spacer();Image(systemName:"chevron.right").font(.headline)}
            .padding(16).background(StudioLook.cream,in:RoundedRectangle(cornerRadius:22))
            .overlay(RoundedRectangle(cornerRadius:22).fill(tint).allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius:22).stroke(.white,lineWidth:2))
            .shadow(color:.blue.opacity(0.15),radius:2,y:4)
    }
    private func creationCard(_ title:String,caption:String,tint:Color,action:@escaping()->Void)->some View {
        Button(action:action) {creationCardLabel(title,caption:caption,tint:tint)}.buttonStyle(StudioPress())
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("AI photo conversion") {
                    Button("AI Setup — Add API Key",systemImage:"key.fill") {aiSetup=true}
                }
                if let result {
                    Section("Your coloring page") {
                        Label(result.sourceKind == "openai-personal-development" ? "Created with AI" : "Offline preview",systemImage:result.sourceKind == "openai-personal-development" ? "sparkles" : "iphone").font(.subheadline)
                        Image(uiImage: ArtworkRenderer.render(result, options: PageExportOptions(includeNumbers: numbers))).resizable().scaledToFit().frame(maxHeight: 350) }
                    Button("Start Coloring") { insert(result) }.buttonStyle(.borderedProminent)
                    Button("Adjust Photo") { self.result = nil }
                } else if let data, let image = UIImage(data: data) {
                    photoReview(image)
                    Section("2. Coloring Options") {
                        if useAI {Picker("Page size",selection:$pageFormat) {ForEach(pageFormats,id:\.self) {Text($0).tag($0)}}}
                        Picker("Difficulty", selection: $difficulty) { ForEach(1...5, id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.segmented)
                        Text(["Very simple children’s drawing · Large closed areas", "Simple children’s drawing · A few more details", "Faithful to your photo · Fewer details, connected outlines", "Faithful to your photo · Rich detail, thin connected outlines", "Faithful to your photo · Intricate detail, finest connected outlines"][max(0,min(4,difficulty-1))]).font(.caption)
                        VStack(alignment:.leading,spacing:8) {
                            HStack {Text("Outline preview").font(.headline);Spacer();if previewBusy {ProgressView().controlSize(.small)}}
                            if let liveOutline {Image(uiImage:liveOutline).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:260).opacity(previewBusy ? 0.5:1)}
                            else if !previewBusy {Text("Preview unavailable. Your photo can still be converted.").font(.caption).foregroundStyle(.secondary)}
                            Text("Approximate edge preview only. The generated illustration follows your selected difficulty.").font(.caption).foregroundStyle(.secondary)
                        }.accessibilityElement(children:.contain).accessibilityLabel("Difficulty outline preview")
                        Toggle("Keep background", isOn: $background)
                        Toggle("Color by number", isOn: $numbers)
                        #if DEBUG
                        Picker("Conversion method",selection:$useAI) {
                            Text("AI · Preserve Photo").tag(true)
                            Text("Offline · Color Regions").tag(false)
                        }
                        if !useAI {Text("Offline mode traces color patches and can create noisy boundaries. Choose AI to simplify recognizable objects.").font(.caption).foregroundStyle(.secondary)}
                        if useAI { Text("Sends this photo to OpenAI using your personal API credits. Suggested number colors are approximate; review the result before saving.").font(.caption) }
                        #endif
                    }
                    Section {
                        Button("Create Coloring Page") { if useAI { confirmAI = true } else { convert(data) } }.buttonStyle(.borderedProminent)
                        Button("Use as Drawing Reference") { let id = store.create(reference: data); dismiss(); opened(id) }
                    } footer: { Text(useAI ? "AI may take a few minutes. Do not close the app while it is working." : "Offline preview uses color regions, not AI. Fine details and background removal may need adjustment. Your photo stays on this device.") }
                } else {
                    Section {
                        VStack(alignment:.leading,spacing:16) {
                            Text("Let’s make something colorful!").font(StudioLook.font(23))
                            Text("Start fresh, or turn a photo into your next coloring adventure.").font(.subheadline)
                            creationCard("Blank Canvas",caption:"A fresh page for your imagination",tint:.orange.opacity(0.2)) {newCanvas=true}
                            creationCard("Take a Photo",caption:"Snap it. Turn it into outlines. Color it!",tint:.pink.opacity(0.2)) {camera=true}
                                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                            Button {photoPicker=true} label: {creationCardLabel("Upload a Photo",caption:"Make a favorite photo your own",tint:.green.opacity(0.2))}.buttonStyle(StudioPress())
                        }.foregroundStyle(StudioLook.ink).padding(.vertical,12)
                    }.listRowBackground(Color.clear)
                    Section("Ready to color") {
                        Button {template()} label: {
                            HStack(spacing:16) {Image(uiImage:StudioTemplate.all[1].image).resizable().scaledToFit().frame(width:95,height:80);VStack(alignment:.leading) {Text("Try a coloring page").font(StudioLook.font(17));Text("Pick your colors and have fun!").font(.subheadline)}}.foregroundStyle(StudioLook.ink)
                        }.buttonStyle(StudioPress())
                    }.listRowBackground(StudioLook.cream)

                }
                if let issue { Text(issue).foregroundStyle(.red) }
            }
            .scrollContentBackground(.hidden).background(StudioLook.blue)
            .sheet(isPresented:$newCanvas) {NewCanvasView {size in let id=store.create(size:size);dismiss();opened(id)}}
            .sheet(isPresented:$aiSetup,onDismiss:{
#if DEBUG
                useAI=StudioAI.configured
#endif
            }) {StudioSettings()}
            .task(id:previewKey) {
                guard let bytes=data,result == nil else {liveOutline=nil;previewBusy=false;return}
                previewBusy=true
                do {try await Task.sleep(for:.milliseconds(180))} catch {return}
                let level=difficulty,size=chosenPageSize
                let image=await LiveOutlinePreviewWorker.shared.render(bytes,difficulty:level,pageSize:size)
                guard !Task.isCancelled else {return}
                liveOutline=image;previewBusy=false
            }
            .disabled(busy)
            .overlay { if busy { ProgressView("Preparing your page…").padding(25).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20)) } }
            .navigationTitle("New Artwork").navigationBarTitleDisplayMode(.inline).toolbar { Button("Cancel") { dismiss() }.disabled(busy) }
            .confirmationDialog("Send this photo to OpenAI?", isPresented:$confirmAI, titleVisibility:.visible) {
                Button("Send Photo & Use API Credits") { if let data { convertAI(data) } }
                Button("Cancel", role:.cancel) { }
            } message: { Text("One image conversion will be requested. It uses your API balance; no automatic retry is sent. Your photo leaves this device only if you continue.") }
            .onAppear {
                difficulty = store.library.preferences?.defaultDifficulty ?? 2
                #if DEBUG
                if initialMode == "preview-review",data == nil {receivePhoto(StudioTemplate.all[7].image.pngData())}
#endif
                if !didStart {
                    didStart=true
                    if initialMode == "camera",UIImagePickerController.isSourceTypeAvailable(.camera) {camera=true}
                    if initialMode == "photo" {photoPicker=true}
                }
#if DEBUG
                useAI=StudioAI.configured
#endif
            }
            .sheet(isPresented:$showCrop) { if let data, let image = UIImage(data:data) { PhotoCropView(image:image) {self.data=$0;rotationBase=$0;quarterTurns=0} } }
            .photosPicker(isPresented:$photoPicker,selection:$photo,matching:.images)
            .sheet(isPresented:$camera) { CameraCapture {image in receivePhoto(normalized(image));camera=false} }
            .onChange(of:photo) { _, item in
                guard let item else { return }; busy = true
                Task { defer { busy = false; photo = nil }; do { guard let bytes = try await item.loadTransferable(type:Data.self), let image = UIImage(data:bytes) else { issue = "This photo could not be opened."; return }; receivePhoto(normalized(image)) } catch { issue = "We couldn't open this photo. Please try again." } }
            }
        }.presentationDetents([.large])
    }
    @ViewBuilder private func photoReview(_ image:UIImage)->some View {
                    Section("1. Review & Adjust") {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 280)
                        HStack {
                            Button {rotate(image)} label: {Label("Rotate 90°",systemImage:"rotate.right").frame(maxWidth:.infinity,minHeight:36)}
                                .buttonStyle(.bordered).accessibilityHint("Turns the complete photo without cropping")
                            Button {showCrop=true} label: {Label("Crop Photo",systemImage:"crop").frame(maxWidth:.infinity,minHeight:36)}
                                .buttonStyle(.bordered).accessibilityHint("Opens a separate crop editor")
                        }
                        Text("Rotate keeps the whole photo. Crop removes only the area outside your chosen frame.").font(.caption).foregroundStyle(.secondary)
                        if data != originalPhoto, originalPhoto != nil {
                            Button("Restore Original",systemImage:"arrow.counterclockwise") {data=originalPhoto;rotationBase=originalPhoto;quarterTurns=0}.buttonStyle(.borderless)
                        }
                        Button("Choose a Different Photo") {data=nil;originalPhoto=nil;rotationBase=nil;quarterTurns=0}.buttonStyle(.borderless)
                    }
    }
    private func normalized(_ image: UIImage) -> Data? {
        let size = StudioStore.fit(image.size,in:CGRect(x:0,y:0,width:1600,height:1600)).size
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size:size,format:f).image { _ in image.draw(in:CGRect(origin:.zero,size:size)) }.jpegData(compressionQuality:0.92)
    }
    private func receivePhoto(_ bytes:Data?) {
        data=bytes;originalPhoto=bytes;rotationBase=bytes;quarterTurns=0
    }
    private func rotate(_ image:UIImage) {
        if rotationBase == nil {rotationBase=data}
        guard let base=rotationBase,let original=UIImage(data:base) else {return}
        quarterTurns=(quarterTurns+1)%4
        data=quarterTurns == 0 ? base : PhotoTransform.rotated(original,quarterTurns:quarterTurns).pngData()
    }
    private func convert(_ bytes:Data, template:Bool = false, title:String = "Meadow Fox") {
        busy = true; issue = nil
        let level = difficulty, keep = background, useNumbers = numbers
        Task {
            do { let art = try await Task.detached(priority:.userInitiated) { try PhotoConversion.convert(bytes,difficulty:level,background:keep,numbers:useNumbers,readyMade:template) }.value; if template { result = art; result?.title = title }
                else { retainPhotoResult(art) } }
            catch { issue = "We couldn't prepare this page. Try a different photo." }
            busy = false
        }
    }
    private func convertAI(_ bytes:Data) {
        #if DEBUG
        busy = true; issue = nil
        Task {
            defer { busy = false }
            do { let art = try await StudioAI.convert(bytes,difficulty:difficulty,background:background,numbers:numbers,pageSize:chosenPageSize); retainPhotoResult(art) }
            catch { issue = error.localizedDescription }
        }
        #endif
    }
    private func template() {
        guard let url = Bundle.main.url(forResource:"MeadowFox",withExtension:"png"), let bytes = try? Data(contentsOf:url) else { issue = "This template could not be opened."; return }; convert(bytes,template:true)
    }
    private func retainPhotoResult(_ original: Artwork) {
        var art = original; art.isDraft = false
        result = art
        if !store.retainConvertedPhoto(art) { issue = store.error }
    }
    private func insert(_ original:Artwork) {
        if store.library.artworks.contains(where: { $0.id == original.id }) {
            if store.save() { dismiss(); opened(original.id) }
        } else {
            var art=original;art.isDraft=true;store.library.artworks.insert(art,at:0)
            if store.save() { dismiss(); opened(art.id) }
        }
    }
}
struct CameraCapture: UIViewControllerRepresentable {
    var captured:(UIImage)->Void
    @Environment(\.dismiss) private var dismiss
    func makeCoordinator()->Coordinator { Coordinator(self) }
    func makeUIViewController(context:Context)->UIImagePickerController { let c = UIImagePickerController(); c.sourceType = .camera; c.delegate = context.coordinator; return c }
    func updateUIViewController(_ uiViewController:UIImagePickerController,context:Context) {}
    final class Coordinator:NSObject,UIImagePickerControllerDelegate,UINavigationControllerDelegate {
        var parent:CameraCapture
        init(_ parent:CameraCapture){ self.parent = parent }
        func imagePickerController(_ picker:UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]) { if let image = info[.originalImage] as? UIImage { parent.captured(image) }; parent.dismiss() }
        func imagePickerControllerDidCancel(_ picker:UIImagePickerController){ parent.dismiss() }
    }
}

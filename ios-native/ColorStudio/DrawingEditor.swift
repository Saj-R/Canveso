import SwiftUI

struct DrawingEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject var session: DrawingSession
    @State private var brushSearch=""
    @State private var sidebarMode="Brushes"
    @State private var sidebarVisible=true
    @State private var deletingArtwork=false
    @State private var exporting=false
    @State private var shareAfterDismiss=false
    @State private var panel: String?
    @State private var exportURL: URL?
    @State private var sharing = false
    @State private var outlines = false
    @State private var numbers = false
    @State private var texture = true
    @State private var floatingReference = false
    var body: some View {
        GeometryReader {geometry in
            let wide=geometry.size.width>700 && geometry.size.height>500
            VStack(spacing:10) {
                HStack(spacing:wide ? 12:5) {
                    Button {dismiss()} label:{Image(systemName:"arrow.left").font(.title3).frame(width:22,height:22)}.buttonStyle(StudioRaised(color:.blue.opacity(0.55))).accessibilityLabel("Back to Gallery")
                    if wide {Button {withAnimation(.easeInOut(duration:0.2)) {sidebarVisible.toggle()}} label:{Image(systemName:"sidebar.right").font(.title3)}.buttonStyle(StudioRaised()).accessibilityLabel(sidebarVisible ? "Hide tool sidebar":"Show tool sidebar")}
                    Spacer(minLength:0)
                    StudioMembershipBadge()
                    Button {panel="Artwork"} label:{HStack(spacing:8) {Text(session.artwork.title).font(StudioLook.font(wide ? 21:15)).lineLimit(1).minimumScaleFactor(0.65);Image(systemName:session.saved ? "checkmark.circle.fill":"ellipsis.circle").foregroundStyle(.green)}}.buttonStyle(StudioRaised())
                    Button {panel="Help"} label:{Image(systemName:"questionmark").font(.title3)}.buttonStyle(StudioRaised(color:.blue.opacity(0.55))).accessibilityLabel("Drawing help")
                    Button {panel="Artwork"} label:{Label("Export",systemImage:"square.and.arrow.up").font(StudioLook.font(wide ? 20:13))}.buttonStyle(StudioRaised(selected:true))
                }
                HStack(alignment:.top,spacing:14) {
                    VStack(spacing:10) {
                        toolBar(wide:wide)
                        PaintSurface(session:session)
                            .clipShape(RoundedRectangle(cornerRadius:15))
                            .overlay(alignment:.topLeading) {
                                if floatingReference,let data=session.artwork.reference,let image=UIImage(data:data) {
                                    VStack {Button("Close reference") {floatingReference=false};Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:140)}.padding(10).frame(width:170).background(StudioLook.cream,in:RoundedRectangle(cornerRadius:14)).padding(10)
                                }
                            }
                        colorTray
                    }.frame(minWidth:0,maxWidth:.infinity)
                    if wide && sidebarVisible {mediaSidebar.frame(width:280).clipped()}
                }
            }.padding(wide ? 18:10)
        }.background(StudioLook.blue.ignoresSafeArea())
        .foregroundStyle(StudioLook.ink).preferredColorScheme(.light)
        .toolbar(.hidden,for:.navigationBar)
        .background(CanvasBackGestureGuard().frame(width:0,height:0))
        .disabled(session.rebuildingPaper)
        .overlay { if session.rebuildingPaper { ProgressView("Updating paper…").padding(24).background(.regularMaterial,in:RoundedRectangle(cornerRadius:16)) } }

        .sheet(item: Binding(get: { panel.map(EditorPanel.init) }, set: { panel = $0?.id }),onDismiss: { if shareAfterDismiss {shareAfterDismiss=false;sharing=true} }) { item in
            NavigationStack {
                panelContent(item.id).foregroundStyle(StudioLook.ink).navigationTitle(item.id).toolbar { Button("Done") { panel = nil } }
            }.presentationDetents(item.id=="Brushes" ? [.large]:[.medium,.large])
        }
        .sheet(isPresented: $sharing) { if let exportURL { ShareSheet(items: [exportURL]) } }
        .task { await session.refreshPrintedPaper() }
        .sensoryFeedback(.selection,trigger:session.color)
        .onDisappear { session.flush() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { session.flush() } }
    }
    private var activeToolPanel:String { panel ?? (sidebarVisible ? sidebarMode : "") }
    private var brushPreviewColor:Color {
        let color=UIColor(session.color)
        var h:CGFloat=0,s:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        color.getHue(&h,saturation:&s,brightness:&b,alpha:&a)
        return Color(uiColor:UIColor(hue:h,saturation:s,brightness:min(b,0.72),alpha:1))
    }
    private func toolBar(wide:Bool)->some View {
        HStack(spacing:wide ? 15:3) {
            toolButton("Brush",selected:activeToolPanel == "Brushes",wide:wide) {session.tool = .brush;openTool("Brushes",wide:wide)}
            toolButton("Smudge",selected:activeToolPanel == "Smudge",wide:wide) {session.tool = .blend;openTool("Smudge",wide:wide)}
            toolButton("Eraser",selected:activeToolPanel == "Eraser",wide:wide) {session.tool = .eraser;openTool("Eraser",wide:wide)}
            symbolTool("Undo","arrow.uturn.backward",wide:wide) {session.undo()}.disabled(!session.canUndo)
            symbolTool("Redo","arrow.uturn.forward",wide:wide) {session.redo()}.disabled(!session.canRedo)
            toolButton("Layers",selected:activeToolPanel == "Layers",wide:wide) {openTool("Layers",wide:wide)}
            toolButton("Paper",selected:activeToolPanel == "Paper",wide:wide) {openTool("Paper",wide:wide)}
        }.padding(8).studioGlass(cornerRadius:21)
    }
    private func toolButton(_ title:String,selected:Bool=false,wide:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {VStack(spacing:3) {StudioArtIcon(name:title).frame(width:wide ? 43:26,height:wide ? 39:26);Text(title).font(StudioLook.font(wide ? 13:9))}.frame(maxWidth:.infinity,minHeight:44).padding(4).background(selected ? Color.purple.opacity(0.18):.clear,in:RoundedRectangle(cornerRadius:13))}.buttonStyle(StudioPress()).accessibilityLabel(title)
    }
    private func symbolTool(_ title:String,_ symbol:String,wide:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {VStack(spacing:3) {Image(systemName:symbol).font(.system(size:wide ? 29:22,weight:.bold)).frame(height:wide ? 39:26);Text(title).font(StudioLook.font(wide ? 13:9))}.frame(maxWidth:.infinity,minHeight:44)}.buttonStyle(StudioPress()).accessibilityLabel(title)
    }
    private var colorTray:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:10) {
                Button {panel="Palettes"} label:{Image(systemName:"paintpalette.fill").frame(width:44,height:44)}.accessibilityLabel("Saved palettes")
                ColorPicker("Color",selection:$session.color,supportsOpacity:false).labelsHidden().frame(width:44,height:44)
                ForEach(Array((session.artwork.photoColors ?? PhotoConversion.studioColors).prefix(12).enumerated()),id:\.offset) {index,swatch in
                    Button {session.color=swatch.color} label:{ZStack {Circle().fill(.white).shadow(color:.blue.opacity(0.2),radius:1,y:3);Circle().fill(swatch.color.gradient).padding(5).overlay(Circle().stroke(.white.opacity(0.8),lineWidth:2).padding(7));if session.showNumbers {Text("\(index+1)").font(StudioLook.font(14)).foregroundStyle(.black).padding(3).background(.white.opacity(0.85),in:Circle())}}.frame(width:45,height:45)}.buttonStyle(StudioPress()).accessibilityLabel("Color \(index+1)")
                }
            }.padding(10)
        }.studioGlass(cornerRadius:22)
    }
    private var brushSliders:some View {
        VStack(spacing:12) {
            HStack {Text("Size").font(StudioLook.font(13));Slider(value:$session.width,in:2...140)}
            HStack {Text("Opacity").font(StudioLook.font(13));Slider(value:$session.opacity,in:0.05...1)}
            if session.tool == .brush && session.material == .watercolor {HStack {Text("Water").font(StudioLook.font(13));Slider(value:$session.wetness,in:0...1)}}
            if session.tool == .brush && (session.material == .oil || session.material == .acrylic) {HStack {Text("Paint load").font(StudioLook.font(13));Slider(value:$session.paintLoad,in:0...1)}}
        }
    }
    private func moveLayer(_ index:Int,by delta:Int) {
        guard let count=session.artwork.layers?.count,(0..<count).contains(index+delta) else {return}
        session.checkpoint();session.artwork.layers?.swapAt(index,index+delta);session.changed()
    }
    private func removeLayer(_ index:Int) {
        guard (session.artwork.layers?.count ?? 0)>1 else {return}
        session.checkpoint();let removed=session.artwork.layers?.remove(at:index)
        if removed?.id==session.artwork.selectedLayerID {session.artwork.selectedLayerID=session.artwork.layers?.last?.id}
        session.changed()
    }
    private func openTool(_ name:String,wide:Bool) {
        sidebarMode=name;sidebarVisible=true
        if !wide {panel=name}
    }
    private var mediaSidebar:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {Text(sidebarMode).font(StudioLook.font(25));Spacer();if sidebarMode=="Layers" {Button {session.addLayer()} label:{Image(systemName:"plus").font(.title2)}.disabled((session.artwork.layers?.count ?? 0)>=8).accessibilityLabel("Add Layer")}}.padding(.horizontal,16).padding(.top,16)
            if sidebarMode=="Brushes" {brushBrowser}
            else if sidebarMode=="Smudge" || sidebarMode=="Eraser" {toolSliders.padding(16);Spacer()}
            else {panelContent(sidebarMode)}
        }.frame(width:280).studioGlass(cornerRadius:24)
    }
    private var toolSliders:some View {
        VStack(spacing:16) {
            HStack {Text("Size");Slider(value:$session.width,in:2...140)}
            HStack {Text("Opacity");Slider(value:$session.opacity,in:0.05...1)}
        }.font(StudioLook.font(13))
    }
    private var brushBrowser:some View {
        VStack(spacing:12) {
            HStack {Image(systemName:"magnifyingglass");TextField("Find a brush",text:$brushSearch).textInputAutocapitalization(.never).autocorrectionDisabled()}
                .padding(10).background(.white,in:RoundedRectangle(cornerRadius:12))
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
                ForEach([PaintMaterial.pencil,.crayon,.watercolor,.oil,.pastel,.spray]) {material in
                    Button {session.material=material;session.variant=0;session.sourceBrushID=ImportedBrush.curated.first(where:{$0.family==material})?.id;session.tool = .brush} label:{
                        VStack(spacing:4) {StudioArtIcon(name:material.rawValue).frame(width:90,height:48).clipped();Text(material.rawValue).font(StudioLook.font(13)).lineLimit(1).minimumScaleFactor(0.7)}
                            .frame(maxWidth:.infinity).padding(.vertical,8)
                            .background(session.material==material ? Color.purple.opacity(0.2):.white,in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(StudioPress())
                }
            }
            brushSliders
            Button("Fill an area",systemImage:"drop.fill") {session.tool = .fill}.disabled(session.artwork.regionMap == nil)
            ScrollView {
                LazyVStack(spacing:10) {
                    ForEach(ImportedBrush.curated.filter {brushSearch.isEmpty ? $0.family==session.material : $0.name.localizedCaseInsensitiveContains(brushSearch)}) {brush in
                        Button {
                            session.material=brush.family;session.variant=0;session.sourceBrushID=brush.id;session.tool = .brush
                        } label:{VStack(alignment:.leading,spacing:4) {
                            HStack {Text(brush.name).font(StudioLook.font(12));Spacer();if session.sourceBrushID==brush.id {Image(systemName:"checkmark.circle.fill")}}
                            Image(uiImage:brush.preview()).renderingMode(.template).resizable().scaledToFit().foregroundStyle(brushPreviewColor).frame(maxWidth:.infinity).frame(height:56)
                        }.padding(10).frame(maxWidth:.infinity).background(session.sourceBrushID==brush.id ? Color.purple.opacity(0.12):Color.white.opacity(0.45),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(StudioPress())
                    }
                }
            }.frame(minHeight:80)
        }.padding(.horizontal,14).padding(.bottom,14)
    }
    @ViewBuilder private func panelContent(_ name: String) -> some View {
        switch name {
        case "Help":
            Form {Text("Choose a brush for its material. Smudge mixes existing paint, while Eraser removes it.");Text("Pinch to zoom, twist two fingers to rotate, or drag with two fingers to move. Tap with two fingers to undo. Use the back arrow to return to your artwork.");Toggle("Color by number",isOn:$session.showNumbers).onChange(of:session.showNumbers) {_,value in session.artwork.numbersEnabled=value;session.changed()};Toggle("Stay inside boundaries",isOn:$session.stayInside)}
        case "Brushes":
            brushBrowser.background(StudioLook.cream)
        case "Smudge", "Eraser":
            VStack {toolSliders.padding(24);Spacer()}.background(StudioLook.cream)
        case "Layers":
            List {
                ForEach(Array((session.artwork.layers ?? []).enumerated()),id:\.element.id) {index,layer in
                    VStack(alignment:.leading,spacing:12) {
                        HStack(spacing:8) {
                            Button {session.artwork.selectedLayerID=layer.id;session.changed()} label:{
                                HStack {Image(systemName:session.artwork.selectedLayerID==layer.id ? "checkmark.circle.fill":"circle");Text(layer.name).font(StudioLook.font(13)).lineLimit(1)}
                            }
                            Spacer(minLength:0)
                            Image(systemName:"line.3.horizontal").foregroundStyle(.secondary).padding(6)
                                .draggable(layer.id.uuidString).accessibilityLabel("Drag to reorder layer")
                        }
                        HStack {
                            Button {mutateLayer(index) {$0.visible.toggle()}} label:{Image(systemName:layer.visible ? "eye":"eye.slash")}.accessibilityLabel("Toggle layer visibility")
                            Button {mutateLayer(index) {$0.locked.toggle()}} label:{Image(systemName:layer.locked ? "lock.fill":"lock.open")}.accessibilityLabel("Toggle layer lock")
                            Slider(value:Binding(get:{session.artwork.layers?[index].opacity ?? 1},set:{session.artwork.layers?[index].opacity=$0;session.changed()}),in:0...1).accessibilityLabel("Layer opacity")
                        }
                    }.padding(.vertical,8).buttonStyle(.borderless)
                        .listRowBackground(session.artwork.selectedLayerID==layer.id ? Color.purple.opacity(0.12):.white)
                        .swipeActions(allowsFullSwipe:false) {Button("Delete",systemImage:"trash",role:.destructive) {removeLayer(index)}.tint(.red).disabled((session.artwork.layers?.count ?? 0)<=1)}
                        .dropDestination(for:String.self) {items,_ in
                            guard let id=items.first.flatMap(UUID.init(uuidString:)),let from=session.artwork.layers?.firstIndex(where:{$0.id==id}),from != index else {return false}
                            session.checkpoint();session.artwork.layers?.move(fromOffsets:IndexSet(integer:from),toOffset:index>from ? index+1:index);session.changed();return true
                        }
                }
                Section("Guides") {
                    if session.artwork.outline != nil {
                        VStack(alignment:.leading,spacing:8) {
                            Toggle("Show Outlines",isOn:Binding(get:{session.artwork.outlineVisible ?? true},set:{session.setOutlinesVisible($0)}))
                                .accessibilityHint("Hides only the lines. Coloring boundaries stay active.")
                            Text("Hide the lines to view your painting. Your colors and area boundaries stay unchanged.").font(.caption).foregroundStyle(.secondary)
                            if session.artwork.regionMap != nil {Toggle("Stay inside boundaries",isOn:$session.stayInside)}
                        }.padding(.vertical,6)
                    }
                    if session.artwork.reference != nil {Toggle("Reference",isOn:Binding(get:{session.artwork.referenceVisible ?? false},set:{session.artwork.referenceVisible=$0;session.changed()}))}
                }
            }.listStyle(.insetGrouped).contentMargins(.horizontal,8).scrollContentBackground(.hidden)
                .toolbar {Button {session.addLayer()} label:{Image(systemName:"plus")}.accessibilityLabel("Add Layer")}
        case "Paper":
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    HStack { Text("Texture strength"); Spacer(); Text("\(Int((session.artwork.paperStrength ?? 0.35)*100))%").monospacedDigit().foregroundStyle(.secondary) }
                    Slider(value: Binding(get: { session.artwork.paperStrength ?? 0.35 }, set: { session.artwork.paperStrength = $0; session.changed() }), in: 0...1) { Text("Texture strength") }
                    Text("Choose a surface").font(.headline)
                    Text("The grain changes how new strokes catch on the page. Your existing paint is preserved.").font(.caption).foregroundStyle(.secondary)
                    LazyVStack(spacing:14) {
                        ForEach(PaperKind.allCases) { paper in
                            Button {
                                guard session.artwork.paperKind != paper else { return }
                                Task { await session.changePaper(paper) }
                            } label: {
                                VStack(alignment:.leading,spacing:8) {
                                    PaperSample(kind:paper).frame(height:92).clipped()
                                        .overlay(alignment:.topTrailing) { if (session.artwork.paperKind ?? .smooth) == paper { Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white,Color.accentColor).padding(8) } }
                                    Text(paper.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text(paper.surfaceDescription).font(.caption2).foregroundStyle(.secondary).frame(minHeight:28,alignment:.topLeading)
                                }.padding(10).background(Color(.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:14))
                                    .overlay { RoundedRectangle(cornerRadius:14).stroke((session.artwork.paperKind ?? .smooth) == paper ? Color.accentColor : .clear,lineWidth:2) }
                            }.buttonStyle(StudioPress()).accessibilityLabel("\(paper.rawValue), \(paper.surfaceDescription)").accessibilityAddTraits((session.artwork.paperKind ?? .smooth) == paper ? .isSelected : [])
                        }
                    }

                }.padding()
            }.background(Color(.systemGroupedBackground))
        case "Palettes":
            List {
                if let colors = session.artwork.photoColors {
                    Section("Photo Colors") { paletteRow(colors); Button("Save Photo Colors") { if session.store.library.palettes == nil { session.store.library.palettes = [] }; session.store.library.palettes?.append(SavedPalette(name: session.artwork.title, colors: colors)); session.store.save() } }
                }
                ForEach(session.store.library.palettes ?? []) { palette in Section(palette.name) { paletteRow(palette.colors) } }
                Section("Studio Colors") { paletteRow(PhotoConversion.studioColors) }
            }
        default:
            Form {
                TextField("Artwork title", text: $session.artwork.title).onChange(of: session.artwork.title) { _, _ in session.changed() }
                if session.artwork.regionMap != nil {
                    Toggle("Stay inside boundaries", isOn: $session.stayInside)
                    Toggle("Color by number", isOn: $session.showNumbers).onChange(of: session.showNumbers) { _, _ in session.changed() }
                }
                if session.artwork.reference != nil { Toggle("Floating photo reference", isOn:$floatingReference) }
                Section("Export") {
                    Toggle("Outlines only", isOn: $outlines).disabled(session.artwork.outline == nil)
                    Toggle("Include numbers", isOn: $numbers).disabled(session.artwork.regionMap == nil)
                    Toggle("Include paper texture", isOn: $texture)
                    Button("Share PNG", systemImage: "square.and.arrow.up") { export() }.disabled(exporting)
                    if exporting { ProgressView("Preparing image…") }
                }
                Section("Coloring Books") {
                    Button("Create a book with this artwork") { session.flush(); var book = ColoringBook(); book.pages = [session.artwork.id]; session.store.library.books.append(book); session.store.save(); panel = nil }
                    ForEach(session.store.library.books) { book in Button("Add to \(book.title)") { session.flush(); if let i = session.store.library.books.firstIndex(where: { $0.id == book.id }) { session.store.library.books[i].pages.append(session.artwork.id); session.store.save(); panel = nil } } }
                }
                Section {
                    Button("Delete Artwork",systemImage:"trash",role:.destructive) { deletingArtwork=true }.tint(.red).foregroundStyle(.red)
                }
            }.alert("Delete artwork?",isPresented:$deletingArtwork) {
                Button("Cancel",role:.cancel) {}
                Button("Delete",role:.destructive) {
                    if session.store.deleteArtwork(session.artwork.id) { panel=nil;dismiss() }
                }.tint(.red).foregroundStyle(.red)
            } message: { Text("This removes it from the gallery and every book that uses it.") }
        }
    }
    private func mutateLayer(_ i: Int, action: (inout PaintLayer) -> Void) { session.checkpoint(); if session.artwork.layers != nil { action(&session.artwork.layers![i]) }; session.changed() }
    private func paletteRow(_ colors: [PhotoColor]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))]) { ForEach(Array(colors.enumerated()), id: \.offset) { _, color in Button { session.color = color.color; panel = nil } label: { Circle().fill(color.color).frame(width: 36, height: 36).frame(height: 44) }.accessibilityLabel(color.hex) } }
    }
    private func export() {
        guard !exporting else { return };exporting=true
        session.flush()
        let art=session.artwork
        let options=PageExportOptions(outlinesOnly:outlines,includePaper:texture,includeNumbers:numbers)
        Task {
            defer { exporting=false }
            do {
                let url=try await Task.detached(priority:.userInitiated) {
                    let image=ArtworkRenderer.render(art,options:options)
                    guard let data=image.pngData() else { throw CocoaError(.fileWriteUnknown) }
                    let url=FileManager.default.temporaryDirectory.appendingPathComponent("Artwork-\(UUID().uuidString).png")
                    try data.write(to:url);return url
                }.value
                exportURL=url
                if panel == nil { sharing=true } else { shareAfterDismiss=true;panel=nil }
            } catch { session.store.error="We couldn't export this artwork." }
        }
    }

}
private struct EditorIconButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.foregroundStyle(.tint)
            .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
            .opacity(!isEnabled ? 0.3 : configuration.isPressed ? 0.45 : 1)
    }
}
private struct EditorPanel: Identifiable { var id: String }
// Original procedural library illustrations, not extracted third-party images.
struct ToolPortrait: View {
    var material: PaintMaterial
    var variant: Int
    var body: some View {
        Canvas { c, size in
            let sx = size.width/80, sy = size.height/36
            c.scaleBy(x:sx,y:sy)
            let hue: Color = material == .watercolor ? .teal : material == .oil ? .brown : material == .charcoal ? .gray : material == .chalk ? .mint : material == .acrylic || material == .gouache ? .indigo : .orange
            func polygon(_ points:[CGPoint])->Path { Path { p in p.addLines(points); p.closeSubpath() } }
            if material == .pencil {
                c.fill(Path(roundedRect:CGRect(x:2,y:13,width:54,height:10),cornerRadius:2),with:.color(hue))
                c.fill(Path(CGRect(x:4,y:14,width:50,height:2)),with:.color(.white.opacity(0.35)))
                c.fill(polygon([CGPoint(x:56,y:13),CGPoint(x:76,y:18),CGPoint(x:56,y:23)]),with:.color(Color(red:0.81,green:0.64,blue:0.43)))
                c.fill(polygon([CGPoint(x:68,y:16),CGPoint(x:76,y:18),CGPoint(x:68,y:20)]),with:.color(.black.opacity(0.8)))
            } else if material == .crayon || material == .pastel || material == .charcoal || material == .chalk {
                let thick: CGFloat = variant == 2 ? 16 : 12
                c.fill(Path(roundedRect:CGRect(x:7,y:18-thick/2,width:58,height:thick),cornerRadius:material == .crayon ? 4 : 1),with:.color(hue.opacity(0.85)))
                c.fill(Path(CGRect(x:18,y:18-thick/2,width:30,height:thick)),with:.color(material == .crayon ? .white.opacity(0.5) : .white.opacity(0.12)))
                for x in stride(from:22,through:43,by:5) { c.fill(Path(CGRect(x:x,y:14,width:1,height:8)),with:.color(hue.opacity(0.5))) }
                c.fill(polygon([CGPoint(x:65,y:18-thick/2),CGPoint(x:74,y:18),CGPoint(x:65,y:18+thick/2)]),with:.color(hue))
            } else if material == .marker || material == .ink {
                c.fill(Path(roundedRect:CGRect(x:4,y:12,width:49,height:13),cornerRadius:4),with:.color(material == .ink ? .black.opacity(0.85) : hue))
                c.fill(Path(CGRect(x:12,y:14,width:32,height:3)),with:.color(.white.opacity(0.35)))
                let tip = variant == 1 ? polygon([CGPoint(x:53,y:12),CGPoint(x:69,y:12),CGPoint(x:65,y:25),CGPoint(x:53,y:25)]) : polygon([CGPoint(x:53,y:13),CGPoint(x:74,y:18),CGPoint(x:53,y:24)])
                c.fill(tip,with:.color(.black.opacity(0.7)))
            } else if material == .spray {
                c.fill(Path(roundedRect:CGRect(x:9,y:5,width:27,height:28),cornerRadius:5),with:.linearGradient(Gradient(colors:[.gray,.white,.gray]),startPoint:CGPoint(x:9,y:0),endPoint:CGPoint(x:36,y:0)))
                c.fill(Path(roundedRect:CGRect(x:15,y:1,width:15,height:6),cornerRadius:2),with:.color(.gray))
                c.fill(Path(CGRect(x:12,y:14,width:21,height:10)),with:.color(hue))
                for j in 0..<18 { c.fill(Path(ellipseIn:CGRect(x:CGFloat(40+(j*7)%34),y:CGFloat(7+(j*11)%23),width:1.5,height:1.5)),with:.color(hue.opacity(0.55))) }
            } else if material == .sponge {
                c.fill(Path(roundedRect:CGRect(x:10,y:6,width:57,height:25),cornerRadius:8),with:.color(Color(red:0.87,green:0.69,blue:0.29)))
                for j in 0..<26 { c.fill(Path(ellipseIn:CGRect(x:CGFloat(14+(j*13)%47),y:CGFloat(10+(j*7)%15),width:2.5,height:2)),with:.color(.brown.opacity(0.45))) }
            } else {
                c.fill(Path(roundedRect:CGRect(x:2,y:15,width:40,height:7),cornerRadius:3.5),with:.linearGradient(Gradient(colors:[hue,.black.opacity(0.8)]),startPoint:CGPoint(x:0,y:14),endPoint:CGPoint(x:0,y:23)))
                c.fill(Path(roundedRect:CGRect(x:39,y:12,width:16,height:13),cornerRadius:2),with:.linearGradient(Gradient(colors:[.gray,.white,.gray]),startPoint:CGPoint(x:0,y:12),endPoint:CGPoint(x:0,y:25)))
                let knife = material == .oil && (variant == 1 || variant == 6)
                let flat = material == .acrylic || material == .gouache || variant == 1 || (material == .watercolor && variant == 4)
                let tip = knife ? polygon([CGPoint(x:55,y:13),CGPoint(x:75,y:8),CGPoint(x:72,y:28),CGPoint(x:55,y:24)]) : flat ? Path(roundedRect:CGRect(x:54,y:10,width:20,height:17),cornerRadius:2) : Path { p in p.move(to:CGPoint(x:54,y:12)); p.addQuadCurve(to:CGPoint(x:77,y:18),control:CGPoint(x:68,y:8)); p.addQuadCurve(to:CGPoint(x:54,y:25),control:CGPoint(x:68,y:29)); p.closeSubpath() }
                c.fill(tip,with:.linearGradient(Gradient(colors:knife ? [.gray,.white,.gray] : [Color(red:0.48,green:0.27,blue:0.12),Color(red:0.82,green:0.65,blue:0.35)]),startPoint:CGPoint(x:54,y:12),endPoint:CGPoint(x:75,y:25)))
                if !knife { for y in stride(from:14,through:23,by:2) { var line = Path(); line.move(to:CGPoint(x:55,y:y)); line.addLine(to:CGPoint(x:69,y:y)); c.stroke(line,with:.color(.black.opacity(0.18)),lineWidth:0.5) } }
            }
        }.accessibilityHidden(true)
    }
}
struct PaperSample: View {
    var kind: PaperKind
    static let samples: [PaperKind:UIImage] = {
        var result:[PaperKind:UIImage] = [:]
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        for kind in PaperKind.allCases {
            result[kind] = UIGraphicsImageRenderer(size:CGSize(width:180,height:110),format:f).image { out in
                (kind.sourcePaper == nil ? kind.base : UIColor.white).setFill(); out.fill(CGRect(x:0,y:0,width:180,height:110))
                if let source=kind.sourcePaper { source.draw(in:CGRect(x:0,y:0,width:180,height:110)); return }
                for y in 0..<110 { for x in 0..<180 {
                    let h = kind.tooth(x:CGFloat(x),y:CGFloat(y))
                    out.cgContext.setBlendMode(.normal); out.cgContext.setFillColor(UIColor(white:0,alpha:(1-h)*0.32).cgColor); out.cgContext.fill(CGRect(x:x,y:y,width:1,height:1))
                } }
            }
        }
        return result
    }()
    var body: some View { Image(uiImage:Self.samples[kind] ?? UIImage()).renderingMode(.original).resizable().scaledToFill().clipped().clipShape(RoundedRectangle(cornerRadius:8)).accessibilityHidden(true) }
}
struct BrushSwatch: View {
    var material: PaintMaterial
    var variant = 0
    var body: some View {
        Canvas { context, size in
            let hue = Color(red:0.18,green:0.42,blue:0.75)
            for i in 0..<48 {
                let x = 3+CGFloat(i)*(size.width-12)/48, y = size.height/2+sin(CGFloat(i)*0.13)*4
                let radius: CGFloat = variant == 2 ? 2.5 : material == .pencil ? 3 : 7
                switch material {
                case .pencil, .crayon, .pastel, .charcoal, .chalk:
                    for j in 0..<9 {
                        let hash = CGFloat((i*43+j*29)%101)/100
                        let dy = (hash-0.5)*radius*2
                        let dot: CGFloat = material == .pastel ? 1.5 : 0.8
                        context.fill(Path(ellipseIn:CGRect(x:x+CGFloat(j%3),y:y+dy,width:dot,height:dot)),with:.color(hue.opacity(material == .crayon ? 0.5 : 0.35)))
                    }
                case .watercolor:
                    context.fill(Path(ellipseIn:CGRect(x:x,y:y-radius,width:radius*2,height:radius*2)),with:.color(hue.opacity(variant == 1 ? 0.09 : 0.055)))
                    if i%4 == 0 { context.fill(Path(ellipseIn:CGRect(x:x+2,y:y+2,width:1,height:1)),with:.color(hue.opacity(0.25))) }
                case .oil, .acrylic, .gouache:
                    let rect = CGRect(x:x,y:y-radius,width:5,height:radius*2)
                    context.fill(Path(roundedRect:rect,cornerRadius:variant == 1 ? 0 : 2),with:.color(hue.opacity(0.65)))
                    var ridge = Path(); ridge.move(to:CGPoint(x:x,y:y-radius+2)); ridge.addLine(to:CGPoint(x:x+4,y:y-radius+2))
                    context.stroke(ridge,with:.color(.white.opacity(material == .oil ? 0.35 : 0.12)),lineWidth:0.8)
                case .marker, .ink:
                    let width: CGFloat = variant == 1 ? 8 : variant == 2 ? 2 : 4
                    context.fill(Path(roundedRect:CGRect(x:x,y:y-width,width:5,height:width*2),cornerRadius:variant == 1 ? 0 : 2),with:.color(hue.opacity(material == .ink ? 0.85 : 0.22)))
                case .spray, .sponge:
                    for j in 0..<10 {
                        let dx = CGFloat((i*19+j*31)%17)-8, dy = CGFloat((i*37+j*13)%23)-11
                        let dot: CGFloat = material == .sponge ? 2.2 : variant == 2 ? 1.8 : 0.8
                        context.fill(Path(ellipseIn:CGRect(x:x+dx,y:y+dy,width:dot,height:dot)),with:.color(hue.opacity(material == .sponge ? 0.3 : 0.18)))
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}
struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}


// Local to the editor: iOS 26 has both edge and full-content back gestures.
// Restore their previous states when leaving; other screens keep normal navigation.
struct CanvasBackGestureGuard:UIViewControllerRepresentable {
    func makeUIViewController(context:Context)->Controller {Controller()}
    func updateUIViewController(_ controller:Controller,context:Context) {controller.blockBackSwipes()}
    static func dismantleUIViewController(_ controller:Controller,coordinator:()) {controller.restore()}
    final class Controller:UIViewController {
        private var saved:[(UIGestureRecognizer,Bool)]=[]
        override func viewWillAppear(_ animated:Bool) {super.viewWillAppear(animated);blockBackSwipes()}
        override func viewDidAppear(_ animated:Bool) {super.viewDidAppear(animated);blockBackSwipes()}
        override func viewDidLayoutSubviews() {super.viewDidLayoutSubviews();blockBackSwipes()}
        override func viewDidDisappear(_ animated:Bool) {super.viewDidDisappear(animated);restore()}
        func blockBackSwipes() {
            guard let nav=navigationController else {return}
            var gestures=[nav.interactivePopGestureRecognizer].compactMap {$0}
            if #available(iOS 26.0, *),let content=nav.interactiveContentPopGestureRecognizer {gestures.append(content)}
            for gesture in gestures {
                if !saved.contains(where:{$0.0 === gesture}) {saved.append((gesture,gesture.isEnabled))}
                gesture.isEnabled=false
            }
        }
        func restore() {for (gesture,enabled) in saved {gesture.isEnabled=enabled};saved.removeAll()}
    }
}

private struct CanvasNavigationGuard:ViewModifier {
    let onBack:()->Void
    func body(content:Content)->some View {
        content.background(CanvasBackGestureGuard().frame(width:0,height:0))
            .navigationBarBackButtonHidden(true)
            .toolbar {ToolbarItem(placement:.topBarLeading) {
                Button(action:onBack) {Image(systemName:"chevron.left")}.accessibilityLabel("Back to Gallery")
            }}
    }
}

import SwiftUI
import PhotosUI

@main struct ColorStudioApp: App {
    @StateObject private var store = StudioStore()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).tint(.blue)
                .alert("Color Studio", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                    Button("OK") { store.error = nil }
                } message: { Text(store.error ?? "") }
        }
    }
}
struct StudioHome: View {
    @EnvironmentObject var store:StudioStore
    @State private var path:[UUID]=[]
    @State private var tab="Home"
    @State private var filter="All"
    @State private var settings=false
    @State private var help=false
    @State private var newArtwork=false
    @State private var newCanvas=false
    @State private var startMode=""
    @State private var busy=false
    @State private var deletingArtwork:Artwork?
    @State private var deletingBook:ColoringBook?
    @State private var bookID:UUID?
    @State private var coinInfo=false
    @State private var optionShareURL:URL?
    @State private var optionSharing=false
    @State private var resizingIDs:[UUID]=[]
    @State private var resizing=false
    private let tabs=["Home","My Art","Color Book","Help"]
    var body:some View {
        NavigationStack(path:$path) {
            GeometryReader {geo in
                let wide=geo.size.width>700 && geo.size.height>500
                HStack(alignment:.top,spacing:wide ? 28:0) {
                    if wide {navigation(wide:true).frame(width:118).padding(.top,66)}
                    VStack(spacing:18) {
                        header(wide:wide)
                        if tab == "Home" {
                            creation(wide:wide)
                            Text("Pick something to color").font(StudioLook.font(wide ? 21:18)).frame(maxWidth:.infinity,alignment:.leading)
                            filters(["All","Popular","Nature","Animals","Holidays"])
                            ScrollView {templateLibrary(wide:wide).padding(.bottom,24)}
                        } else {
                            ScrollView {
                                if tab == "Color Book" {bookLibrary(wide:wide)}
                                else {myArt(wide:wide)}
                            }
                        }
                    }
                }.padding(.horizontal,wide ? 32:16).padding(.top,12)
                    .safeAreaInset(edge:.bottom,spacing:0) {if !wide {navigation(wide:false).padding(.horizontal,12).padding(.top,8).padding(.bottom,6)}}
            }.background(StudioLook.blue.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar)
                .navigationDestination(for:UUID.self) {id in if let art=store.library.artworks.first(where:{$0.id==id}) {DrawingEditor(session:DrawingSession(artwork:art,store:store))}}
                .sheet(isPresented:$newCanvas) {NewCanvasView {size in path.append(store.create(size:size))}}
                .sheet(isPresented:$newArtwork) {NewArtworkView(initialMode:startMode) {path.append($0)}}
                .sheet(isPresented:$optionSharing) {if let url=optionShareURL {ShareSheet(items:[url])}}
                .sheet(isPresented:$resizing) {NewCanvasView(heading:"Change Size",actionTitle:"Apply Size") {size in for id in resizingIDs {store.resize(id,to:size)}}}
                .sheet(isPresented:$settings) {StudioSettings()}
                .sheet(isPresented:$help) {NavigationStack {ScrollView {VStack(alignment:.leading,spacing:22) {Text("Make something colorful").font(StudioLook.font(25));Text("Start with a blank canvas, take a photo, or choose a coloring page.");Label("Pick a brush to change the material.",systemImage:"paintbrush");Label("Smudge mixes the colors already on your page.",systemImage:"hand.draw");Label("Paper changes your drawing surface.",systemImage:"square");Label("Pinch to zoom. Use two fingers to move.",systemImage:"hand.pinch");Text("Your work saves automatically. Open a book to arrange pages and export a printable PDF.")}.padding(24)}.background(StudioLook.blue).toolbar {Button("Done") {help=false}}}}
                .sheet(item:Binding(get:{bookID.map(BookRoute.init)},set:{bookID=$0?.id})) {route in NavigationStack {BookEditor(id:route.id).toolbar {ToolbarItem(placement:.topBarLeading) {Button("Done") {bookID=nil}}}}}
                .fullScreenCover(isPresented:$coinInfo) {StudioPayments()}
                .alert("Delete artwork?",isPresented:Binding(get:{deletingArtwork != nil},set:{if !$0 {deletingArtwork=nil}})) {Button("Cancel",role:.cancel){};Button("Delete",role:.destructive) {if let art=deletingArtwork {store.deleteArtwork(art.id)};deletingArtwork=nil}} message:{Text("This removes the artwork from the gallery and its books.")}
                .alert("Delete book?",isPresented:Binding(get:{deletingBook != nil},set:{if !$0 {deletingBook=nil}})) {Button("Cancel",role:.cancel){};Button("Delete",role:.destructive) {if let book=deletingBook {store.deleteBook(book.id)};deletingBook=nil}} message:{Text("Your original artwork stays in My Art.")}
                .overlay {if busy {ProgressView("Preparing your page…").padding(24).background(StudioLook.cream,in:RoundedRectangle(cornerRadius:20))}}
        }.preferredColorScheme(.light)
    }
    private struct BookRoute:Identifiable {let id:UUID}
    @ViewBuilder private func navigation(wide:Bool)->some View {
        if wide {
            VStack(spacing:22) {
                ForEach(tabs,id:\.self) {name in
                    Button {selectTab(name)} label:{navigationLabel(name,wide:true).frame(maxWidth:.infinity).frame(height:89)}
                        .buttonStyle(StudioRaised(selected:tab==name))
                }
            }
        } else {
            HStack(spacing:3) {
                ForEach(tabs,id:\.self) {name in
                    Button {selectTab(name)} label:{navigationLabel(name,wide:false)
                        .frame(maxWidth:.infinity).frame(height:62)
                        .background {
                            if tab==name {
                                RoundedRectangle(cornerRadius:22).fill(LinearGradient(colors:[Color(red:1,green:0.93,blue:0.36),Color(red:1,green:0.69,blue:0.06)],startPoint:.top,endPoint:.bottom))
                                    .overlay(RoundedRectangle(cornerRadius:22).stroke(.white,lineWidth:2))
                                    .shadow(color:.orange.opacity(0.25),radius:1,y:3)
                            }
                        }}.buttonStyle(StudioPress())
                }
            }.padding(5)
                .studioGlass(cornerRadius:28)
                .overlay(RoundedRectangle(cornerRadius:28).stroke(.white,lineWidth:2))
                .shadow(color:.blue.opacity(0.25),radius:3,y:4)
        }
    }
    private func selectTab(_ name:String) {
        if name=="Help" {help=true} else {tab=name;filter="All"}
    }
    private func navigationLabel(_ name:String,wide:Bool)->some View {
        VStack(spacing:3) {
            StudioArtIcon(name:name).frame(height:wide ? 58:37)
            Text(name).font(StudioLook.font(wide ? 16:11)).multilineTextAlignment(.center).lineLimit(2)
        }.foregroundStyle(StudioLook.ink).contentShape(Rectangle())
    }
    private func header(wide:Bool)->some View {
        HStack(spacing:12) {
            if tab=="Color Book" {Button {coinInfo=true} label:{Label("Create a Book",systemImage:"lock.fill").font(StudioLook.font(wide ? 19:14))}.buttonStyle(StudioRaised(selected:true))}
            Spacer(minLength:0)
            Button {coinInfo=true} label:{StudioCoin(value:"—")}.buttonStyle(StudioRaised()).accessibilityLabel("Conversion coins, not active")
            StudioMembershipBadge()
            Button {settings=true} label:{Image(systemName:"gearshape.fill").font(.system(size:21)).frame(width:24,height:24)}.buttonStyle(StudioRaised()).accessibilityLabel("Settings")
        }.padding(.bottom,4)
    }
    private func actionCard(_ title:String,_ subtitle:String,_ color:Color,wide:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {
            HStack(spacing:10) {
                if !wide && title=="Blank Canvas" {Spacer(minLength:0)}
                Group {
                    if title=="Take a Photo" {PhotoConversionActionIcon()}
                    else {StudioArtIcon(name:title)}
                }.frame(width:wide ? 66:54,height:wide ? 70:55)
                VStack(alignment:.leading,spacing:5) {
                    Text(title).font(StudioLook.font(wide ? 19:15)).lineLimit(2).minimumScaleFactor(0.85)
                    Text(subtitle).font(.system(size:wide ? 14:11,design:.rounded)).lineLimit(2).minimumScaleFactor(0.8)
                }
                if wide || title=="Blank Canvas" {Spacer(minLength:0)}
            }.frame(maxWidth:.infinity).frame(height:wide ? 80:64)
        }.buttonStyle(StudioRaised(color:color))
    }
    @ViewBuilder private func creation(wide:Bool)->some View {
        if wide {
            HStack(spacing:20) {
                actionCard("Blank Canvas","Start fresh with an empty canvas.",StudioLook.cream,wide:true) {newCanvas=true}
                actionCard("Take a Photo","Turn a real scene into art.",Color(red:1,green:0.9,blue:0.88),wide:true) {startMode="camera";newArtwork=true}
                actionCard("Upload a Photo","Choose a photo and color it your way.",Color(red:0.89,green:1,blue:0.92),wide:true) {startMode="photo";newArtwork=true}
            }
        } else {
            VStack(spacing:14) {
                actionCard("Blank Canvas","Start fresh with an empty canvas.",StudioLook.cream,wide:false) {newCanvas=true}
                HStack(spacing:14) {
                    actionCard("Take a Photo","Use your camera",Color(red:1,green:0.9,blue:0.88),wide:false) {startMode="camera";newArtwork=true}
                    actionCard("Upload a Photo","Choose a photo",Color(red:0.89,green:1,blue:0.92),wide:false) {startMode="photo";newArtwork=true}
                }
            }
        }
    }
    private func filters(_ values:[String])->some View {
        ScrollView(.horizontal,showsIndicators:false) {HStack(spacing:10) {ForEach(values,id:\.self) {name in StudioFilter(name:name,selected:filter==name) {filter=name}}}}
    }
    private func templateLocked(_ item:StudioTemplate)->Bool {item.id >= 6 && store.progress(for:item.id,title:item.title)==nil}
    private func bookLocked(_ i:Int)->Bool {i >= 2 && !store.library.books.contains(where:{$0.templateBookID==i || ($0.templateBookID==nil && $0.title==bookTitles[i])})}
    private func templateLibrary(wide:Bool)->some View {
        VStack(alignment:.leading,spacing:18) {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:18),count:wide ? 3:2),spacing:20) {
                ForEach(StudioTemplate.all.filter {filter=="All" || filter=="Popular" || $0.category==filter}) {item in
                    GeometryReader {card in
                        Button {prepare(item)} label:{VStack(alignment:.leading,spacing:7) {
                            Image(uiImage:item.image).resizable().scaledToFit().frame(width:max(0,card.size.width-20),height:wide ? 165:105).blur(radius:templateLocked(item) ? 2:0).clipped().clipShape(RoundedRectangle(cornerRadius:10)).overlay {if templateLocked(item) {StudioContentLock()}}
                            Text(item.title).font(StudioLook.font(wide ? 18:14)).lineLimit(1).minimumScaleFactor(0.8)
                            HStack {Text(item.paper.rawValue).font(.system(size:wide ? 12:10,design:.rounded)).lineLimit(1);Spacer(minLength:2);if templateLocked(item) {Text("Plus").font(StudioLook.font(12)).foregroundStyle(.purple)} else {StudioCoin(value:"0")}}
                        }.padding(10).frame(width:card.size.width,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:16)).foregroundStyle(StudioLook.ink)}.buttonStyle(StudioPress()).contextMenu {templateOptions(item)}
                    }.frame(height:wide ? 235:172)

                }
            }
        }
    }
    private func myArt(wide:Bool)->some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {Text("My Art").font(StudioLook.font(29));Spacer();Button {startMode="";newArtwork=true} label:{Image(systemName:"plus")}.buttonStyle(StudioRaised(selected:true))}
            if store.library.artworks.filter({$0.isDraft != true}).isEmpty {Text("Your artwork will appear here. Start a canvas or choose something to color.").padding(24)}
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:18),count:wide ? 3:2),spacing:20) {ForEach(store.library.artworks.filter {$0.isDraft != true}) {art in
                Button {path.append(art.id)} label:{VStack(alignment:.leading) {Image(uiImage:store.thumbnail(for:art)).resizable().scaledToFit().frame(height:180).frame(maxWidth:.infinity);Text(art.title).font(StudioLook.font(15)).lineLimit(1)}.padding(12).background(.white,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(StudioPress()).contextMenu {artOptions(art)}
                    .overlay(alignment:.topTrailing) {Menu {artOptions(art)} label:{Image(systemName:"ellipsis.circle.fill").font(.title2).padding(8)}.accessibilityLabel("Artwork options")}
            }}
        }.foregroundStyle(StudioLook.ink)
    }
    private let bookTitles=["Watercolor Wonders","Forest Friends","Christmas Magic","Spooky & Sweet","Ocean Adventures","My Little Garden"]
    private func bookLibrary(wide:Bool)->some View {
        VStack(alignment:.leading,spacing:20) {
            Text("Coloring Books").font(StudioLook.font(wide ? 36:28))
            filters(["All","Nature","Animals","Holidays","My Books"])
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:20),count:wide ? 3:2),spacing:24) {
                if filter != "My Books" {ForEach(0..<6) {i in
                    if filter=="All" || (filter=="Nature" && [0,5].contains(i)) || (filter=="Animals" && [1,4].contains(i)) || (filter=="Holidays" && [2,3].contains(i)) {
                        Button {prepareBook(i)} label:{VStack(spacing:7) {
                            Text(bookTitles[i]).font(StudioLook.font(wide ? 21:15)).multilineTextAlignment(.center).lineLimit(2).frame(height:wide ? 50:38)
                            Text("2 pages").font(.system(size:12,design:.rounded))
                            if bookLocked(i) {Text("Plus").font(StudioLook.font(13)).foregroundStyle(.purple)} else {StudioCoin(value:"0")}
                            GeometryReader {picture in Image(uiImage:StudioTemplate.all[[0,1,2,3,5,4][i]].image).resizable().scaledToFit().frame(width:picture.size.width,height:wide ? 200:135).clipped().clipShape(RoundedRectangle(cornerRadius:10))}.frame(height:wide ? 200:135).blur(radius:bookLocked(i) ? 2:0).overlay {if bookLocked(i) {StudioContentLock()}}
                        }.padding(12).background(RoundedRectangle(cornerRadius:18).fill(StudioLook.cream).shadow(color:.black.opacity(0.12),radius:2,y:4)).overlay(alignment:.leading) {RoundedRectangle(cornerRadius:5).fill([Color.purple,.green,.red,.purple,.blue,.mint][i].opacity(0.5)).frame(width:7).padding(.vertical,10)}.overlay(RoundedRectangle(cornerRadius:18).stroke(.white,lineWidth:2))}.buttonStyle(StudioPress()).accessibilityLabel(bookLocked(i) ? "\(bookTitles[i]), Plus content. View plans" : "Open \(bookTitles[i]), 0 coins").contextMenu {ForEach(["Duplicate","Change Size","Print","Share","Export Image","Export PDF"],id:\.self) {action in Button(action) {prepareBook(i,action:action)}};if let book=store.library.books.first(where:{$0.templateBookID==i || ($0.templateBookID==nil && $0.title==bookTitles[i])}) {Button("Delete Book",systemImage:"trash",role:.destructive) {deletingBook=book}}}
                    }
                }}
                ForEach(store.library.books) {book in
                    Button {bookID=book.id} label:{VStack(spacing:12) {if let id=book.coverArtworkID ?? book.pages.first,let art=store.library.artworks.first(where:{$0.id==id}) {Image(uiImage:store.thumbnail(for:art)).resizable().scaledToFit().frame(height:130)} else {StudioArtIcon(name:"Color Book").frame(height:100)};Text(book.title).font(StudioLook.font(17));Text("\(book.pages.count) pages").font(.caption)}.frame(maxWidth:.infinity).padding(16).background(StudioLook.cream,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(StudioPress()).contextMenu {bookOptions(book)}
                }
            }
        }.padding(wide ? 24:14).foregroundStyle(StudioLook.ink).background(StudioLook.cream,in:RoundedRectangle(cornerRadius:25))
    }
    @ViewBuilder private func templateOptions(_ item:StudioTemplate)->some View {
        Button("Continue",systemImage:"paintbrush") {prepare(item)}
        Button("Duplicate",systemImage:"plus.square.on.square") {templateAction(item,"duplicate")}
        Button("Change Size",systemImage:"arrow.up.left.and.arrow.down.right") {templateAction(item,"resize")}
        Button("Print",systemImage:"printer") {templateAction(item,"print")}
        Button("Share",systemImage:"square.and.arrow.up") {templateAction(item,"image")}
        Button("Export Image",systemImage:"photo") {templateAction(item,"image")}
        Button("Export PDF",systemImage:"doc") {templateAction(item,"pdf")}
        if let art=store.progress(for:item.id,title:item.title) {Button("Delete Artwork",systemImage:"trash",role:.destructive) {deletingArtwork=art}}
    }
    @ViewBuilder private func artOptions(_ art:Artwork)->some View {
        Button("Duplicate",systemImage:"plus.square.on.square") {path.append(store.duplicate(art))}
        Button("Change Size",systemImage:"arrow.up.left.and.arrow.down.right") {resizingIDs=[art.id];resizing=true}
        Button("Print",systemImage:"printer") {exportArt(art,kind:"print")}
        Button("Share",systemImage:"square.and.arrow.up") {exportArt(art,kind:"image")}
        Button("Export Image",systemImage:"photo") {exportArt(art,kind:"image")}
        Button("Export PDF",systemImage:"doc") {exportArt(art,kind:"pdf")}
        Button("Delete Artwork",systemImage:"trash",role:.destructive) {deletingArtwork=art}
    }
    @ViewBuilder private func bookOptions(_ book:ColoringBook)->some View {
        Button("Duplicate",systemImage:"plus.square.on.square") {bookID=store.duplicateBook(book)}
        Button("Change Size",systemImage:"arrow.up.left.and.arrow.down.right") {resizingIDs=book.pages;resizing=true}
        Button("Print",systemImage:"printer") {exportBookOption(book,kind:"print")}
        Button("Share",systemImage:"square.and.arrow.up") {exportBookOption(book,kind:"pdf")}
        Button("Export Cover Image",systemImage:"photo") {if let id=book.coverArtworkID ?? book.pages.first,let art=store.library.artworks.first(where:{$0.id==id}) {exportArt(art,kind:"image")}}
        Button("Export PDF",systemImage:"doc") {exportBookOption(book,kind:"pdf")}
        Button("Delete Book",systemImage:"trash",role:.destructive) {deletingBook=book}
    }
    private func presentExport(_ url:URL,printNow:Bool) {
        if printNow {
            let controller=UIPrintInteractionController.shared;controller.printingItem=url
            if let view=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).flatMap({$0.windows}).first(where:{$0.isKeyWindow})?.rootViewController?.view {controller.present(from:CGRect(x:view.bounds.midX,y:view.bounds.midY,width:1,height:1),in:view,animated:true)}
        } else {optionShareURL=url;optionSharing=true}
    }
    private func exportArt(_ art:Artwork,kind:String) {
        guard !busy else {return};busy=true
        Task {defer {busy=false};do {
            let url=try await Task.detached(priority:.userInitiated) {
                let image=ArtworkRenderer.render(art,options:PageExportOptions())
                let url=FileManager.default.temporaryDirectory.appendingPathComponent("Artwork-\(UUID()).\(kind == "image" ? "png":"pdf")")
                if kind=="image" {guard let data=image.pngData() else {throw CocoaError(.fileWriteUnknown)};try data.write(to:url)}
                else {try UIGraphicsPDFRenderer(bounds:art.canvasRect).writePDF(to:url) {context in context.beginPage();image.draw(in:art.canvasRect)}}
                return url
            }.value
            presentExport(url,printNow:kind=="print")
        } catch {store.error="We couldn't export this artwork."}}
    }
    private func exportBookOption(_ book:ColoringBook,kind:String) {
        guard !busy else {return};busy=true
        Task {defer {busy=false};do {let url=try await store.exportBookAsync(book,letter:false,cover:true,outlinesOnly:false,numbers:false);presentExport(url,printNow:kind=="print")} catch {store.error="We couldn't export this book."}}
    }
    private func templateAction(_ item:StudioTemplate,_ action:String) {
        guard !templateLocked(item) else {coinInfo=true;return}
        if let art=store.progress(for:item.id,title:item.title) {performTemplateAction(art,action);return}
        guard !busy else {return};busy=true
        Task {do {var art=try await Task.detached(priority:.userInitiated) {try item.makeArtwork()}.value;art.title=item.title;art.templateID=item.id;art.isDraft=true;store.library.artworks.insert(art,at:0);store.save();busy=false;performTemplateAction(art,action)} catch {busy=false;store.error="We couldn't prepare this page."}}
    }
    private func performTemplateAction(_ art:Artwork,_ action:String) {
        if action=="duplicate" {path.append(store.duplicate(art))}
        else if action=="resize" {resizingIDs=[art.id];resizing=true}
        else {exportArt(art,kind:action)}
    }
    private func prepare(_ item:StudioTemplate) {
        guard !templateLocked(item) else {coinInfo=true;return}
        if let art=store.progress(for:item.id,title:item.title) {path.append(art.id);return}
        guard !busy else {return};busy=true
        Task {defer {busy=false};do {var art=try await Task.detached(priority:.userInitiated) {try item.makeArtwork()}.value;art.title=item.title;art.paperKind=item.paper;art.templateID=item.id;art.isDraft=true;store.library.artworks.insert(art,at:0);store.save();path.append(art.id)} catch {store.error="We couldn't prepare this coloring page."}}
    }
    private func prepareBook(_ i:Int,action:String?=nil) {
        guard !bookLocked(i) else {coinInfo=true;return}
        if let book=store.library.books.first(where:{$0.templateBookID==i || ($0.templateBookID==nil && $0.title==bookTitles[i])}) {performBookAction(book,action);return}
        guard !busy else {return};busy=true
        let items=[StudioTemplate.all[[0,1,2,3,5,4][i]],StudioTemplate.all[(i+1)%6]]
        Task {defer {busy=false};do {
            var pages:[Artwork]=[]
            for item in items {
                var art=try await Task.detached(priority:.userInitiated) {try item.makeArtwork()}.value
                art.title=item.title;art.paperKind=item.paper;art.isDraft=true;pages.append(art)
            }
            guard pages.count==2 else {throw CocoaError(.fileReadCorruptFile)}
            store.library.artworks.insert(contentsOf:pages,at:0)
            var book=ColoringBook();book.templateBookID=i;book.title=bookTitles[i];book.pages=pages.map(\.id);book.coverArtworkID=pages.first?.id
            store.library.books.append(book);store.save();busy=false;performBookAction(book,action)
        } catch {store.error="We couldn't prepare the book."}}
    }

    private func performBookAction(_ book:ColoringBook,_ action:String?) {
        switch action {
        case "Duplicate":bookID=store.duplicateBook(book)
        case "Change Size":resizingIDs=book.pages;resizing=true
        case "Print":exportBookOption(book,kind:"print")
        case "Export Image":if let id=book.coverArtworkID ?? book.pages.first,let art=store.library.artworks.first(where:{$0.id==id}) {exportArt(art,kind:"image")}
        case "Share","Export PDF":exportBookOption(book,kind:"pdf")
        default:bookID=book.id
        }
    }
}

struct BooksView: View {
    @EnvironmentObject var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    @State private var preparing = false
    @State private var deletingBook: ColoringBook?
    var body: some View {
        NavigationStack {
            List {
                Section("Ready-made books") {
                    Button("Nature Moments · 2 pages", systemImage: "leaf") { makeNatureBook() }.disabled(preparing)
                    if preparing { ProgressView("Preparing pages…") }
                }
                if store.library.books.isEmpty { ContentUnavailableView("Make your first book", systemImage: "book.closed", description: Text("Collect your artwork, arrange the pages, and export a PDF.")) }
                ForEach(store.library.books) { book in
                    NavigationLink { BookEditor(id: book.id) } label: {
                        Label { VStack(alignment: .leading) { Text(book.title); Text("\(book.pages.count) pages").font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: "book.closed") }
                    }
                    .swipeActions(allowsFullSwipe:false) { Button("Delete",systemImage:"trash",role:.destructive) { deletingBook=book }.tint(.red).foregroundStyle(.red) }
                    .contextMenu { Button("Delete Book",systemImage:"trash",role:.destructive) { deletingBook=book }.tint(.red).foregroundStyle(.red) }
                }
            }.alert("Delete book?",isPresented:Binding(get:{deletingBook != nil},set:{if !$0 {deletingBook=nil}})) {
                Button("Cancel",role:.cancel) { deletingBook=nil }
                Button("Delete",role:.destructive) { if let book=deletingBook { store.deleteBook(book.id) };deletingBook=nil }.tint(.red).foregroundStyle(.red)
            } message: { Text("Your original artwork stays in the gallery.") }
            .navigationTitle("Coloring Books").toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("New Book", systemImage: "plus") { store.library.books.append(ColoringBook()); store.save() } }
            }
        }
    }

    private func makeNatureBook() {
        guard let url = Bundle.main.url(forResource:"MeadowFox",withExtension:"png"), let fox = try? Data(contentsOf:url) else { store.error = "The template could not be opened."; return }
        preparing = true
        let garden = StudioTemplates.garden()
        Task {
            defer { preparing = false }
            do {
                let pages = try await Task.detached(priority:.userInitiated) { () -> [Artwork] in
                    var first = try PhotoConversion.convert(fox,difficulty:2,background:true,numbers:false,readyMade:true)
                    var second = try PhotoConversion.convert(garden,difficulty:2,background:true,numbers:false,readyMade:true)
                    first.title = "Meadow Fox"; second.title = "Sunny Garden"; return [first,second]
                }.value
                var book = ColoringBook(); book.title = "Nature Moments"; book.pages = pages.map(\.id)
                store.library.artworks.insert(contentsOf:pages,at:0); store.library.books.append(book); store.save()
            } catch { store.error = "We couldn't prepare this book." }
        }
    }
}

struct BookEditor: View {
    @EnvironmentObject var store: StudioStore
    var id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var deletingBook=false
    @State private var removingPage:(offset:Int,id:UUID)?
    @State private var exporting=false
    @State private var letter = false
    @State private var cover = true
    @State private var addPages = false
    @State private var outlines = true
    @State private var numbers = false
    @State private var exportURL: URL?
    @State private var sharing = false
    private var index: Int? { store.library.books.firstIndex { $0.id == id } }
    var body: some View {
        Group {
            if let index {
                List {
                    Section("Cover") { TextField("Book title", text: $store.library.books[index].title).onSubmit { store.save() }; TextField("Author", text: Binding(get: { store.library.books[index].author ?? "" }, set: { store.library.books[index].author = $0 }))
                        Picker("Cover artwork", selection: Binding(get: { store.library.books[index].coverArtworkID }, set: { store.library.books[index].coverArtworkID = $0 })) { Text("Automatic").tag(Optional<UUID>.none); ForEach(store.library.artworks) { Text($0.title).tag(Optional($0.id)) } }
                        Toggle("Include cover", isOn: $cover) }
                    Section("Pages — drag to reorder") {
                        ForEach(Array(store.library.books[index].pages.enumerated()), id: \.offset) { offset, artID in
                            if let art = store.library.artworks.first(where: { $0.id == artID }) {
                                HStack { NavigationLink {DrawingEditor(session:DrawingSession(artwork:art,store:store))} label:{Image(uiImage: store.thumbnail(for: art)).resizable().scaledToFit().frame(width: 45, height: 60); Text(art.title)};Spacer()
                                    Button(role:.destructive) { removingPage=(offset,artID) } label: { Image(systemName:"trash").frame(width:44,height:44) }.tint(.red).foregroundStyle(.red).buttonStyle(.borderless).accessibilityLabel("Remove page \(offset+1)")
                                }
                            }
                        }
                        .onMove { source, destination in store.library.books[index].pages.move(fromOffsets: source, toOffset: destination); store.save() }
                        .onDelete { offsets in if let offset=offsets.first { removingPage=(offset,store.library.books[index].pages[offset]) } }
                        Button("Add Pages", systemImage: "plus") { addPages = true }
                    }
                    Section("Export") {
                        Picker("Paper size", selection: $letter) { Text("A4").tag(false); Text("US Letter").tag(true) }
                        Toggle("Outlines only", isOn: $outlines)
                        Toggle("Include color numbers", isOn: $numbers)
                        Text("Includes print margins and page numbers. Free drawings without an outline layer keep their strokes.").font(.caption).foregroundStyle(.secondary)
                        Button("Export PDF", systemImage: "square.and.arrow.up") {
                            guard !exporting else { return };exporting=true
                            let book=store.library.books[index];store.save()
                            Task {
                                defer { exporting=false }
                                do { exportURL=try await store.exportBookAsync(book,letter:letter,cover:cover,outlinesOnly:outlines,numbers:numbers);sharing=true }
                                catch { store.error="We couldn't create this PDF." }
                            }
                        }.disabled(exporting || store.library.books[index].pages.isEmpty)
                        if exporting { ProgressView("Preparing PDF…") }
                    }
                    Section {
                        Button("Delete Book",systemImage:"trash",role:.destructive) { deletingBook=true }.tint(.red).foregroundStyle(.red)
                    }
                }.toolbar {ToolbarItem(placement:.topBarTrailing) {StudioMembershipBadge()}; ToolbarItem(placement:.topBarTrailing) {EditButton()} }.navigationTitle("Book Builder")
                .sheet(isPresented: $addPages) {
                    NavigationStack {
                        List(store.library.artworks) { art in
                            Button { store.library.books[index].pages.append(art.id); store.save(); addPages = false } label: { Text(art.title) }
                        }.navigationTitle("Add a Page").toolbar { Button("Done") { addPages = false } }
                    }
                }
                .onDisappear { store.save() }
            }
        }.alert("Delete book?",isPresented:$deletingBook) {
            Button("Cancel",role:.cancel) {}
            Button("Delete",role:.destructive) { if store.deleteBook(id) { dismiss() } }.tint(.red).foregroundStyle(.red)
        } message: { Text("Your original artwork stays in the gallery.") }
        .confirmationDialog("Remove this page?",isPresented:Binding(get:{removingPage != nil},set:{if !$0 {removingPage=nil}}),titleVisibility:.visible) {
            Button("Remove Page",role:.destructive) { if let page=removingPage { store.removePage(bookID:id,at:page.offset,expected:page.id) };removingPage=nil }.tint(.red).foregroundStyle(.red)
            Button("Cancel",role:.cancel) { removingPage=nil }
        } message: { Text("The original artwork stays in your gallery and other books.") }
        .sheet(isPresented: $sharing) { if let exportURL { ShareSheet(items: [exportURL]) } }
    }
}

struct RootView: View {
    @State private var verificationStore: StudioStore?
    @State private var verificationArt: Artwork?
    @State private var verificationError: String?
    private var normalContent:some View {
        Group {
            if let testStore=verificationStore,let art=verificationArt {
                if art.title.hasPrefix("Flow audit") || art.title == "Live input visual audit" || art.title == "Edge coverage audit" {NavigationStack {DrawingEditor(session:DrawingSession(artwork:art,store:testStore))}.environmentObject(testStore)}
                else {StudioHome().environmentObject(testStore)}
            } else if let verificationError {Text(verificationError)}
            else {StudioHome()}
        }
    }
    var body:some View {
        Group {
#if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--native-preview-review") {NewArtworkView(initialMode:"preview-review",opened:{_ in})}
            else if ProcessInfo.processInfo.arguments.contains("--native-brush-review") {NativeBrushReview()}
            else {normalContent}
#else
            normalContent
#endif
        }.task {
#if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--edge-coverage-review") {do {let result=try DevelopmentChecks.edgeCoverageReview();verificationStore=result.0;verificationArt=result.1} catch {verificationError=error.localizedDescription};return}
            if ProcessInfo.processInfo.arguments.contains("--library-checks") {do {try DevelopmentChecks.verifyLibraryContinuity()} catch {verificationError=error.localizedDescription};return}
            if ProcessInfo.processInfo.arguments.contains("--photo-outline-checks") {do {try DevelopmentChecks.verifyPhotoOutlines()} catch {verificationError=error.localizedDescription};return}
            if ProcessInfo.processInfo.arguments.contains("--live-photo-outline-review") {do {let (s,a)=try await DevelopmentChecks.verifyLivePhotoOutlines();verificationStore=s;verificationArt=a} catch {verificationError=error.localizedDescription;print("LIVE PHOTO OUTLINE FAILED: \(error)")};return}
            if ProcessInfo.processInfo.arguments.contains("--photo-transform-checks") {
                do {try DevelopmentChecks.verifyPhotoTransforms()}
                catch {verificationError=error.localizedDescription;print("PHOTO TRANSFORMS FAILED: \(error)")}
                return
            }
            if ProcessInfo.processInfo.arguments.contains("--live-input-demo"),verificationStore == nil {
                let folder=FileManager.default.temporaryDirectory.appendingPathComponent("LiveInputDemo")
                let isolated=StudioStore(directory:folder)
                var art=Artwork();art.title="Live input visual audit";art.paperKind = .smooth
                let drawing=DrawingSession(artwork:art,store:isolated)
                isolated.library.artworks=[drawing.artwork]
                verificationStore=isolated;verificationArt=drawing.artwork
            }
            if ProcessInfo.processInfo.arguments.contains("--verify-and-show-template"), verificationStore == nil {
                do {
                    let result = try DevelopmentChecks.run(); verificationStore = result.0; verificationArt = result.1
                    if !ProcessInfo.processInfo.arguments.contains("--input-checks-only") {
                    try await DevelopmentChecks.verifyImportedAndPaper(result.0)
                    try await DevelopmentChecks.verifySettlingLifecycle(result.0)
                    }
                    verificationArt=result.0.library.artworks.first(where:{$0.title.hasPrefix("Flow audit")}) ?? result.1
                    let pages=[result.1]
                    var page=0
                    while !Task.isCancelled && pages.count>1 {
                        try await Task.sleep(for:.seconds(25))
                        page=(page+1)%pages.count;verificationArt=pages[page]
                    }
                }
                catch { verificationError = "Verification failed: \(error.localizedDescription)"; print("STUDIO CHECKS FAILED: \(error)") }
            }
#endif
        }
    }
}

struct NewCanvasView:View {
    var heading="New Canvas"
    var actionTitle="Create Canvas"
    @Environment(\.dismiss) private var dismiss
    var opened:(CGSize)->Void
    @State private var width=1200
    @State private var height=1600
    private let presets:[(String,Int,Int)]=[("Portrait",1200,1600),("Landscape",1600,1200),("Square · 1:1",1400,1400),("Instagram Post · 4:5",1280,1600),("Story · 9:16",900,1600),("A4 Portrait",1132,1600),("A4 Landscape",1600,1132),("Letter Portrait",1236,1600),("Letter Landscape",1600,1236),("Wide 16:9",1600,900),("Tall 9:16",900,1600),("Photo 3:2",1600,1066),("Photo 2:3",1066,1600)]
    var body:some View {
        NavigationStack {
            Form {
                Section("Choose a canvas") {
                    ForEach(presets.indices,id:\.self) {i in
                        Button {width=presets[i].1;height=presets[i].2} label:{HStack {Text(presets[i].0);Spacer();Text("\(presets[i].1) × \(presets[i].2)").font(.caption);if width==presets[i].1 && height==presets[i].2 {Image(systemName:"checkmark")}}}
                    }
                }
                Section("Custom size · pixels") {
                    HStack {Text("Width");TextField("Width",value:$width,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)}
                    HStack {Text("Height");TextField("Height",value:$height,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)}
                    Button("Rotate canvas",systemImage:"rotate.right") {swap(&width,&height)}
                    Text("320–2048 pixels per side").font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle(heading).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement:.confirmationAction) {
                        Button {
                            let size=CGSize(width:max(320,min(2048,width))/2*2,height:max(320,min(2048,height))/2*2)
                            dismiss();opened(size)
                        } label: {
                            Image(systemName:"checkmark")
                                .font(.system(size:17,weight:.medium))
                                .foregroundStyle(.tint)
                                .frame(minWidth:44,minHeight:44)
                        }
                        .accessibilityLabel(actionTitle)
                    }
                }
        }.preferredColorScheme(.light)
    }
}

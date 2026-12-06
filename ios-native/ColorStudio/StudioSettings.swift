import SwiftUI
struct StudioSettings: View {
    @EnvironmentObject var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                #if DEBUG
                AIConnectionSettings()
                #else
                Section("Photo conversion") {Text("AI conversion is not configured in this build.")}
                #endif
                Section("Drawing") {
                    Toggle("Draw with finger", isOn: Binding(get: { store.library.preferences?.fingerDrawing ?? true }, set: { update { $0.fingerDrawing = $1 }($0) }))
                    Toggle("Stay inside boundaries by default", isOn: Binding(get: { store.library.preferences?.stayInside ?? true }, set: { update { $0.stayInside = $1 }($0) }))
                    Picker("Default difficulty", selection: Binding(get: { store.library.preferences?.defaultDifficulty ?? 2 }, set: { value in var p = store.library.preferences ?? StudioPreferences(); p.defaultDifficulty = value; store.library.preferences = p; store.save() })) { ForEach(1...5,id:\.self) { Text("\($0)").tag($0) } }
                    Text("Apple Pencil pressure and tilt work on compatible iPads. On iPhone, use your finger or a capacitive stylus.").font(.caption)
                }
                Section("Membership") {
                    StudioMembershipBadge()
                    Text("Subscriptions and conversion credits are not active in this development build.")
                    Text("Drawing, templates and offline conversion are available without credits. No purchase will be charged here.").font(.caption).foregroundStyle(.secondary)
                }
                Section("About this build") {
                    Text("Canveso · 0.2.13")
                    Text("Original experimental brushes: pencil, crayon, pastel, watercolor, oil and acrylic. Their appearance is not a full physical paint simulation.").font(.caption)
                    Text("Artwork is saved on this device. Export important work before deleting the app.").font(.caption)
                }
            }.navigationTitle("Settings").toolbar { Button("Done") { dismiss() } }
        }
    }
    private func update(_ change: @escaping (inout StudioPreferences, Bool) -> Void) -> (Bool) -> Void {
        { value in var p = store.library.preferences ?? StudioPreferences(); change(&p,value); store.library.preferences = p; store.save() }
    }
}

#if DEBUG
private struct AIConnectionSettings:View {
    @State private var key=""
    @State private var saved=StudioAI.configured
    @State private var editing=false
    @State private var error:String?
    @State private var confirmingRemoval=false
    var body:some View {
        Section {
            HStack(spacing:12) {
                Image(systemName:saved ? "checkmark.shield.fill" : "sparkles")
                    .font(.title2).foregroundStyle(saved ? Color.green : Color.blue)
                VStack(alignment:.leading,spacing:4) {
                    Text("AI Photo Conversion").font(.headline)
                    Text(saved ? "API key saved on this device" : "Add an API key to get started")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }.padding(.vertical,8)
            if saved && !editing {
                Button("Change API Key",systemImage:"key") {editing=true;error=nil}
            }
        } header: {Text("Photo conversion")}
        if !saved || editing {
            Section {
                VStack(alignment:.leading,spacing:12) {
                    Text(saved ? "New API Key" : "API Key").font(.subheadline.bold())
                    SecureField("Paste the complete key (sk-…)",text:$key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("OpenAI API key")
                    HStack(spacing:16) {
                        PasteButton(payloadType:String.self) {values in
                            key=values.first?.trimmingCharacters(in:.whitespacesAndNewlines) ?? "";error=nil
                        }.labelStyle(.titleAndIcon).buttonBorderShape(.roundedRectangle)
                        if !key.isEmpty {Button("Clear",systemImage:"xmark.circle") {key="";error=nil}.foregroundStyle(.secondary)}
                        Spacer(minLength:0)
                    }
                    Button {
                        do {try StudioAI.saveKey(key);key="";saved=true;editing=false;error=nil}
                        catch {self.error=error.localizedDescription}
                    } label: {Label("Save API Key",systemImage:"lock.shield").frame(maxWidth:.infinity)}
                    .buttonStyle(.borderedProminent).disabled(key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    if let error {Label(error,systemImage:"exclamationmark.circle").font(.footnote).foregroundStyle(.red)}
                    if saved {Button("Cancel") {key="";editing=false;error=nil}.frame(maxWidth:.infinity)}
                }.padding(.vertical,8)
            } footer: {Text("Use the secret key, not the Tracking ID. The saved key is never displayed.")}
        }
        Section {
            Label("Keys are stored only in this device’s Keychain",systemImage:"lock.fill").font(.footnote)
            Text("AI conversion sends your selected photo to OpenAI and uses your API balance. Offline conversion stays on your device.")
                .font(.footnote).foregroundStyle(.secondary)
        } header: {Text("Privacy & usage")}
        if saved {
            Section {
                Button("Remove API Key",systemImage:"trash",role:.destructive) {confirmingRemoval=true}
                    .tint(.red).foregroundStyle(.red)
            } footer: {Text("Removes the key from this device. Your artwork stays saved.")}
            .confirmationDialog("Remove the API key from this device?",isPresented:$confirmingRemoval,titleVisibility:.visible) {
                Button("Remove API Key",role:.destructive) {StudioAI.removeKey();saved=false;key="";editing=false;error=nil}
                Button("Cancel",role:.cancel) {}
            }
        }
    }
}
#endif

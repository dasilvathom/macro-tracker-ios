#if canImport(FoundationModels)
import FoundationModels
#endif
import ImageIO
import PhotosUI
import SwiftUI

/// Le formulaire « Ajouter un aliment », que la lecture d'étiquette peut remplir.
@MainActor
final class FoodDraft: ObservableObject {
    @Published var name = ""
    @Published var values: [MacroKey: String] = [:]
    @Published var saveAsPreset = false

    // Étiquette lue
    @Published private(set) var label: LabelResult?
    @Published private(set) var labelName = ""
    @Published var quantity = "" { didSet { fill() } }
    @Published private(set) var usesPortion = false
    @Published private(set) var reading = false
    @Published private(set) var message: String?
    @Published private(set) var messageIsWarning = false

    func binding(_ k: MacroKey) -> Binding<String> {
        Binding(get: { self.values[k] ?? "" }, set: { self.values[k] = $0 })
    }

    var macros: Macros {
        var m = Macros()
        for k in MacroKey.allCases { m[k] = Format.roundToHalf(Format.number(values[k] ?? "") ?? 0) }
        return m
    }

    func reset() {
        name = ""
        values = [:]
        saveAsPreset = false
        label = nil
        message = nil
    }

    func setUsesPortion(_ on: Bool) {
        usesPortion = on
        quantity = on ? "1" : "100"  // en changeant d'unité, on repart d'une quantité logique
    }

    func read(_ data: Data?) async {
        let typed = label == nil ? name.trimmingCharacters(in: .whitespaces) : ""
        label = nil
        reading = true
        message = "Lecture de l'étiquette…"
        messageIsWarning = false
        defer { reading = false }

        let result: Result<LabelResult?, Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try await LabelPhoto.read(data)) } catch { return .failure(error) }
        }.value

        switch result {
        case .failure:
            message = "Lecture de la photo impossible."
            messageIsWarning = true
        case .success(nil):
            message = "Je n'ai pas trouvé de valeurs. Reprends la photo plus près et bien droite." + LabelPhoto.hint
            messageIsWarning = true
        case .success(let found?):
            labelName = typed.isEmpty ? "Aliment (étiquette)" : typed
            label = found
            setUsesPortion(found.portion != nil)
            let partial = found.per100.foundCount < LabelValues.main.count
            var text = partial ? "Lu en partie : vérifie et complète les valeurs avant d'ajouter." : "Étiquette lue : vérifie les valeurs avant d'ajouter."
            if found.convertedFromPortion, let p = found.portion { text += " Valeurs lues pour 1 \(p.name), recalculées pour 100 g." }
            if partial { text += LabelPhoto.hint }
            message = text
            messageIsWarning = partial
        }
    }

    private func fill() {
        guard let label else { return }
        let q = Format.number(quantity) ?? 0
        var grams = q
        var suffix = "\(Format.value(q)) g"
        if usesPortion, let p = label.portion {
            grams = q * p.grams
            suffix = "\(Format.value(q)) \(p.name)\(q > 1 && !p.name.hasSuffix("s") ? "s" : "") (\(Format.value(grams)) g)"
        }
        name = "\(labelName) \(suffix)"
        let m = label.macros(grams: grams)
        for k in MacroKey.allCases { values[k] = m[k].map { Format.value($0) } ?? "" }
    }
}

enum LabelPhoto {
    struct Unreadable: Error {}

    /// Conseil ajouté à une lecture incomplète quand Apple Intelligence, qui relit la photo, est désactivé sur cet iPhone.
    static var hint: String {
        #if canImport(FoundationModels)
        if #available(iOS 27, *), SystemLanguageModel.default.availability == .unavailable(.appleIntelligenceNotEnabled) {
            return " Pour une meilleure lecture, active Apple Intelligence dans Réglages."
        }
        #endif
        return ""
    }

    /// Ouvre la photo (JPEG, HEIC…) avec son orientation et lit l'étiquette.
    static func read(_ data: Data?) async throws -> LabelResult? {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Unreadable() }
        let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let raw = (info?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        return try await LabelVision.read(image, orientation: CGImagePropertyOrientation(rawValue: raw) ?? .up)
    }
}

struct LabelCard: View {
    @ObservedObject var draft: FoodDraft
    @State private var choosing = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var picked: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Lire une étiquette")
            Card {
                Button {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) { choosing = true } else { showLibrary = true }
                } label: {
                    Label("Photo de l'étiquette", systemImage: "camera").frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft.reading)
                .confirmationDialog("Photo de l'étiquette", isPresented: $choosing) {
                    Button("Prendre une photo") { showCamera = true }
                    Button("Choisir une photo") { showLibrary = true }
                }

                if let m = draft.message {
                    HStack(spacing: 8) {
                        if draft.reading { ProgressView() }
                        Text(m).font(.footnote).foregroundStyle(draft.messageIsWarning ? Theme.red : .secondary)
                    }
                }
                if let l = draft.label { result(l) }
            }
        }
        .photosPicker(isPresented: $showLibrary, selection: $picked, matching: .images)
        .onChange(of: picked) { item in
            guard let item else { return }
            picked = nil
            Task { await draft.read(try? await item.loadTransferable(type: Data.self)) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView { image in
                showCamera = false
                if let image { Task { await draft.read(image.jpegData(compressionQuality: 0.95)) } }
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder private func result(_ l: LabelResult) -> some View {
        Divider()
        HStack {
            Text(draft.labelName).font(.subheadline.weight(.semibold))
            Spacer()
            Button("Vider") { draft.reset() }
        }
        let p = l.per100
        Text("Pour 100 g : \(Format.optional(p.kcal, digits: 0)) kcal · \(Format.optional(p.prot)) g P · \(Format.optional(p.gluc)) g G · \(Format.optional(p.lip)) g L · \(Format.optional(p.fibr)) g fibres")
            .font(.caption).foregroundStyle(.secondary)
        HStack(alignment: .bottom) {
            LabeledField(label: "Quantité mangée", text: $draft.quantity)
            Picker("Unité", selection: Binding(get: { draft.usesPortion }, set: { draft.setUsesPortion($0) })) {
                Text("grammes").tag(false)
                if let portion = l.portion { Text("\(portion.name) (\(Format.value(portion.grams)) g)").tag(true) }
            }
            .frame(minHeight: 44)
        }
        Text("Le formulaire ci-dessous est rempli pour cette quantité.").font(.caption).foregroundStyle(.secondary)
    }
}

/// L'appareil photo d'iOS.
struct CameraView: UIViewControllerRepresentable {
    let onDone: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDone) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onDone: (UIImage?) -> Void
        init(_ onDone: @escaping (UIImage?) -> Void) { self.onDone = onDone }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onDone(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onDone(nil) }
    }
}

struct AddFoodCard: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var draft: FoodDraft
    let focus: FocusState<FoodField?>.Binding

    private var name: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Ajouter un aliment")
            Card {
                LabeledField(label: "Nom de l'aliment", text: $draft.name, decimal: false, placeholder: "ex : Poulet grillé 150 g", focus: focus, field: .name)
                    .submitLabel(.next)
                    .onSubmit { focus.wrappedValue = .macro(.kcal) }
                HStack(spacing: 8) { field(.kcal, "Kcal"); field(.prot, "Prot. (g)"); field(.gluc, "Gluc. (g)") }
                HStack(alignment: .bottom, spacing: 8) {
                    field(.lip, "Lip. (g)")
                    field(.fibr, "Fibres (g)")
                    Button(action: add) { Text("Ajouter").lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: 30) }
                        .buttonStyle(.borderedProminent)
                        .disabled(name.isEmpty)
                }
                Toggle("Enregistrer aussi comme raccourci", isOn: $draft.saveAsPreset).font(.footnote)
            }
        }
    }

    private func field(_ k: MacroKey, _ label: String) -> some View {
        LabeledField(label: label, text: draft.binding(k), focus: focus, field: .macro(k))
    }

    private func add() {
        let macros = draft.macros
        store.update {
            $0.add(name: name, macros: macros)
            if draft.saveAsPreset { $0.addPreset(Preset(name: name, macros: macros)) }
        }
        draft.reset()
        UIApplication.shared.endEditing()
    }
}

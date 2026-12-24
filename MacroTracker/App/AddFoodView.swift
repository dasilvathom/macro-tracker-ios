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
    @Published var labelName = "" { didSet { if label != nil { name = fullName } } }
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

    /// Abandonne l'étiquette lue. Ce qui a été tapé à la main, sans étiquette, est gardé.
    func clearLabel() {
        if label != nil { reset() } else if !reading { message = nil }
    }

    /// Quantité de l'étiquette, en grammes.
    var grams: Double {
        let q = Format.number(quantity) ?? 0
        guard usesPortion, let p = label?.portion else { return q }
        return q * p.grams
    }

    /// « 150 g » ou « 2 pots (250 g) ».
    var quantityText: String {
        let q = Format.number(quantity) ?? 0
        guard usesPortion, let p = label?.portion else { return "\(Format.value(q)) g" }
        return "\(Format.value(q)) \(p.name)\(q > 1 && !p.name.hasSuffix("s") ? "s" : "") (\(Format.value(grams)) g)"
    }

    private var fullName: String { "\(labelName.trimmingCharacters(in: .whitespaces)) \(quantityText)" }

    /// Boutons − et + : 10 g, ou une demi-portion.
    func step(_ direction: Double) {
        let q = (Format.number(quantity) ?? 0) + direction * (usesPortion ? 0.5 : 10)
        quantity = Format.value(max(q, usesPortion ? 0.5 : 1))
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
        name = fullName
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

/// Ajouter un aliment : photo d'étiquette, raccourci ou saisie à la main.
struct AddFoodView: View {
    @ObservedObject var draft: FoodDraft
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: FoodField?
    @State private var choosing = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var picked: PhotosPickerItem?

    private var name: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var showsLabel: Binding<Bool> {
        Binding(get: { draft.label != nil }, set: { if !$0 { draft.clearLabel() } })
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ScreenHeader(title: "Ajouter") { RoundButton(symbol: "xmark", label: "Fermer") { dismiss() } }
                        photo
                        CardTitle("Raccourcis").padding(.top, 8).padding(.leading, 4)
                        presets { scroll.scrollTo("main", anchor: .top) }
                        form.id("main")
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.interactively)
                // Sinon, sur un petit iPhone, la barre du clavier couvre le champ
                .onChange(of: focus) { f in if f != nil { withAnimation { scroll.scrollTo("main", anchor: .top) } } }
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    // Passer au champ suivant le fait défiler au-dessus du clavier
                    if let next = focus?.next { Button("Suivant") { focus = next } }
                    Spacer()
                    Button("OK") { UIApplication.shared.endEditing() }
                }
            }
            .navigationDestination(isPresented: showsLabel) { LabelView(draft: draft) { add() } }
        }
        .foregroundStyle(Theme.ink)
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

    // MARK: Photo

    @ViewBuilder private var photo: some View {
        Button {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { choosing = true } else { showLibrary = true }
        } label: {
            Label("Photo de l'étiquette", systemImage: "camera")
        }
        .buttonStyle(WideButton(height: 72))
        .disabled(draft.reading)
        .confirmationDialog("Photo de l'étiquette", isPresented: $choosing) {
            Button("Prendre une photo") { showCamera = true }
            Button("Choisir une photo") { showLibrary = true }
        }
        if let m = draft.message, draft.label == nil {
            HStack(spacing: 8) {
                if draft.reading { ProgressView() }
                Text(m).font(.subheadline).foregroundStyle(draft.messageIsWarning ? Theme.bad : Theme.secondary)
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: Raccourcis

    private func presets(showForm: @escaping () -> Void) -> some View {
        let named = store.journal.settings.presets.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
            ForEach(named) { p in
                Button {
                    store.update { $0.add(name: p.name, macros: p.macros) }
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(p.name).font(.body.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 22)
                        MacroSplit(macros: p.macros, height: 7)
                        HStack {
                            Text("\(p.macros.kcal.shown) kcal").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
                            Spacer()
                            Image(systemName: "plus").font(.subheadline.weight(.bold)).foregroundStyle(Theme.text(.kcal))
                        }
                    }
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(p.name)
                .accessibilityValue("\(p.macros.kcal.shown) kcal")
            }
            Button {
                draft.saveAsPreset = true
                withAnimation { showForm() }
                focus = .name
            } label: {
                Label("Nouveau", systemImage: "plus").font(.callout.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 88, maxHeight: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.base, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nouveau raccourci")
        }
    }

    // MARK: À la main

    private var form: some View {
        Card {
            CardTitle("À la main")
            VStack(alignment: .leading, spacing: 6) {
                Text("Nom de l'aliment").font(.footnote.weight(.bold)).foregroundStyle(Theme.secondary).accessibilityHidden(true)
                TextField("ex : Poulet grillé 150 g", text: $draft.name)
                    .focused($focus, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focus = .macro(.kcal) }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("Nom de l'aliment")
            }
            HStack(spacing: 6) {
                ForEach(MacroKey.allCases) { MacroField(key: $0, text: draft.binding($0), focus: $focus) }
            }
            Toggle("Garder comme raccourci", isOn: $draft.saveAsPreset).font(.callout.weight(.semibold)).tint(Theme.switchOn)
            Button("Ajouter", action: add).buttonStyle(.wideAdd).disabled(name.isEmpty)
        }
    }

    private func add() {
        let macros = draft.macros
        store.update {
            $0.add(name: name, macros: macros)
            if draft.saveAsPreset { $0.addPreset(Preset(name: name, macros: macros)) }
        }
        draft.reset()
        UIApplication.shared.endEditing()
        dismiss()
    }
}

/// Étiquette lue : quantité, valeurs à vérifier, et ce que la journée devient avec cet aliment.
struct LabelView: View {
    @ObservedObject var draft: FoodDraft
    let onAdd: () -> Void
    @EnvironmentObject private var store: Store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let m = draft.message {
                    Text(m).font(.subheadline).foregroundStyle(draft.messageIsWarning ? Theme.bad : Theme.secondary).padding(.horizontal, 4)
                }
                quantity
                values
                after
                Button("Ajouter \(draft.macros.kcal.shown) kcal", action: onAdd).buttonStyle(.wideAdd)
                    .disabled(draft.labelName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Étiquette lue")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .keyboardDone()
        .foregroundStyle(Theme.ink)
    }

    private var quantity: some View {
        Card {
            TextRow(label: "Nom de l'aliment", text: $draft.labelName)
            if let p = draft.label?.portion {
                ChoiceBar(choices: [(false, "grammes"), (true, "\(p.name) (\(Format.value(p.grams)) g)")], selected: draft.usesPortion) { draft.setUsesPortion($0) }
            }
            HStack {
                RoundButton(symbol: "minus", label: "Moins", background: Theme.background, size: 56) { draft.step(-1) }
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    TextField("0", text: $draft.quantity)
                        .keyboardType(.decimalPad).multilineTextAlignment(.center)
                        .font(.figure(size: 56))
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityLabel("Quantité mangée")
                    if !draft.usesPortion { Text("g").font(.title3.weight(.semibold)).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 4)
                RoundButton(symbol: "plus", label: "Plus", background: Theme.background, size: 56) { draft.step(1) }
            }
            ChoiceBar(choices: (draft.usesPortion ? ["1", "2", "3"] : ["100", "150", "200"]).map { ($0, draft.usesPortion ? $0 : "\($0) g") },
                      selected: draft.quantity) { draft.quantity = $0 }
        }
    }

    private var values: some View {
        Card {
            CardTitle("Pour \(draft.quantityText)")
            HStack(spacing: 6) {
                ForEach(MacroKey.allCases) { MacroField(key: $0, text: draft.binding($0)) }
            }
            if let p = draft.label?.per100 {
                Note("Pour 100 g : \(Format.optional(p.kcal, digits: 0)) kcal · \(Format.optional(p.prot)) g P · \(Format.optional(p.gluc)) g G · \(Format.optional(p.lip)) g L · \(Format.optional(p.fibr)) g fibres")
            }
            Toggle("Garder comme raccourci", isOn: $draft.saveAsPreset).font(.callout.weight(.semibold)).tint(Theme.switchOn)
        }
    }

    private var after: some View {
        let journal = store.journal, food = draft.macros
        return Card(spacing: 13) {
            HStack(alignment: .firstTextBaseline) {
                CardTitle("Après ajout")
                Spacer()
                Text("hachuré : cet aliment").font(.footnote).foregroundStyle(Theme.secondary)
            }
            ForEach(MacroKey.allCases) { AfterBar(key: $0, eaten: journal.totals[$0], added: food[$0], target: journal.targets[$0]) }
        }
    }
}

/// Barre d'une valeur avant et après l'ajout. Un trait marque l'objectif s'il est dépassé.
struct AfterBar: View {
    let key: MacroKey
    let eaten: Double
    let added: Double
    let target: Double

    var body: some View {
        let total = eaten + added, over = total > target, gap = abs(total - target)
        let top = max(total, target, 1)
        VStack(spacing: 5) {
            HStack {
                Text(key.name).font(.callout.weight(.bold)).foregroundStyle(Theme.text(key))
                Spacer()
                if over {
                    StatePill(text: "+\(gap.shown)", good: Theme.overIsGood(key))
                } else {
                    Text("reste \(gap.shown)").font(.subheadline.weight(.medium)).foregroundStyle(Theme.secondary)
                }
            }
            .frame(minHeight: 24)
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Theme.tint(key)
                    HStack(spacing: 0) {
                        Theme.fill(key).frame(width: w * eaten / top)
                        ZStack {
                            Theme.card
                            Stripes().stroke(Theme.fill(key), lineWidth: 3)
                        }
                        .frame(width: w * added / top).clipped()
                    }
                    if over { Theme.ink.frame(width: 2).offset(x: min(w * target / top, w - 2)) }
                }
            }
            .frame(height: 16)
            .clipShape(Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(key.name) après ajout")
        .accessibilityValue("\(total.shown) sur \(target.shown)")
    }
}

/// Hachures en diagonale.
struct Stripes: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x = -rect.height
        while x < rect.width {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += 7
        }
        return p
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

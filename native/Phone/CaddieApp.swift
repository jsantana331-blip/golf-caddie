import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class PilotModel: ObservableObject {
    @Published var store = RoundStore()
    @Published var error = ""
    private var storeURL: URL?
    let courses: [Course]

    init() {
        do {
            guard let directory = Bundle.main.resourceURL?.appendingPathComponent("courses") else {
                throw RoundError.invalidScorecard
            }
            courses = try Course.load(from: directory)
        } catch {
            courses = []
            self.error = "Course library unavailable. \(error.localizedDescription)"
        }
        do {
            guard let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                throw CocoaError(.fileNoSuchFile)
            }
            let url = directory.appendingPathComponent("Caddie/scorecards.json")
            store = try RoundStore.load(from: url)
            storeURL = url
        } catch {
            self.error = "Saved rounds could not be read. The original file is preserved. \(error.localizedDescription)"
        }
    }

    @discardableResult
    func update(_ edit: (inout RoundStore) throws -> Void) -> Bool {
        do {
            guard let storeURL else { throw CocoaError(.fileWriteNoPermission) }
            var next = store
            try edit(&next)
            try next.save(to: storeURL)
            store = next
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

@main
@MainActor
struct CaddieApp: App {
    var body: some Scene {
        WindowGroup { PilotView().tint(Color(red: 0.12, green: 0.35, blue: 0.27)) }
    }
}

@MainActor
struct PilotView: View {
    private enum Field: Hashable { case score, putts, penalties, yards, target, question, club, minimum, maximum }
    @FocusState private var focusedField: Field?
    @StateObject private var model = PilotModel()
    @StateObject private var voice = PhoneTurn()
    @AppStorage("restrictedPlay") private var restricted = false
    @State private var courseID = ""
    @State private var teeID = ""
    @State private var viewedHole: Int?
    @State private var score = ""
    @State private var putts = ""
    @State private var penalties = ""
    @State private var yards = ""
    @State private var target = ""
    @State private var lie: ShotLie?
    @State private var club = ""
    @State private var carryMin = ""
    @State private var carryMax = ""
    @State private var reply = ""
    @State private var finishing = false
    @State private var pickingBackup = false
    @State private var pendingImport: Data?
    @State private var importMessage = ""
    @State private var confirmingImport = false

    private var course: Course? { model.courses.first { $0.id == courseID } }
    private var tee: Tee? { course?.tees.first { $0.id == teeID && $0.playable != false } }

    var body: some View {
        NavigationStack {
            Form {
                if let round = model.store.active {
                    if !restricted, let prior = model.store.priorPractice(for: round), let plan = prior.practicePlan {
                        Section("Practice focus from last round") {
                            Text(plan.title).accessibilityIdentifier("next-round-practice-focus")
                            if let attempt = prior.practiceAttempt {
                                Text("Last drill: \(attempt.successes)/\(plan.repetitions) successes")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let viewedHole, let hole = round.config.holes.first(where: { $0.n == viewedHole }) {
                        play(round, hole: hole)
                        advice
                    } else {
                        Section("In progress") {
                            LabeledContent(round.config.course, value: "\(round.config.tee) tees")
                            Button("Resume Hole \(round.activeHole)") { viewHole(round.activeHole) }
                        }
                    }
                } else {
                    setup
                    if let prior = model.store.latestPracticeRound {
                        PracticeSection(round: prior, store: model.store) { successes in
                            model.update { try $0.recordPractice(roundID: prior.id, successes: successes) }
                        }.id(prior.id)
                    }
                }
                bag
                Section("Round history") {
                    if model.store.history.isEmpty { Text("No saved rounds").foregroundStyle(.secondary) }
                    ForEach(model.store.history) { round in
                        NavigationLink {
                            List {
                                PracticeSection(round: round, store: model.store) { successes in
                                    model.update { try $0.recordPractice(roundID: round.id, successes: successes) }
                                }
                                ForEach(round.config.holes) { hole in
                                    let result = round.results[hole.n]
                                    VStack(alignment: .leading) {
                                        Text("Hole \(hole.n) · Par \(hole.par) · Score \(label(result?.score))")
                                        Text("Putts \(label(result?.putts)) · Penalties \(label(result?.penalties))")
                                            .foregroundStyle(.secondary)
                                        if let tee = result?.tee { Text("Tee: \(tee)") }
                                        if let gir = result?.gir { Text(gir ? "Green in regulation" : "Missed green in regulation") }
                                        if let note = result?.note, !note.isEmpty { Text(note) }
                                    }
                                }
                            }
                            .navigationTitle(round.config.course)
                        } label: {
                            VStack(alignment: .leading) {
                                Text("\(round.config.course) · \(round.config.tee)")
                                Text(total(round)).foregroundStyle(.secondary)
                                Text(round.played < round.config.holes.count ? "Partial round" : "Complete round")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button("Import PWA scorecards") { pickingBackup = true }
                }
                Section {
                    Toggle("Restricted play", isOn: $restricted)
                        .onChange(of: restricted) { _, enabled in
                            voice.publishCapability(enabled ? .restricted : .coaching)
                            if enabled { voice.cancel(); reply = "" }
                        }
                }
            }
            .navigationTitle("Caddie")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done editing") { focusedField = nil }
                }
            }
            .alert("Caddie", isPresented: Binding(get: { !model.error.isEmpty },
                set: { if !$0 { model.error = "" } })) {
                    Button("OK") { model.error = "" }
                } message: { Text(model.error) }
            .confirmationDialog("Finish and save this scorecard?", isPresented: $finishing, titleVisibility: .visible) {
                Button("Save scorecard") {
                    if model.update({ try $0.finish() }) {
                        viewedHole = nil
                        resetShot()
                    }
                }
            } message: { Text("Unscored holes will stay blank.") }
            .fileImporter(isPresented: $pickingBackup, allowedContentTypes: [.json], onCompletion: prepareImport)
            .confirmationDialog("Import scorecards?", isPresented: $confirmingImport, titleVisibility: .visible) {
                Button("Import scorecards") { commitImport() }
                Button("Cancel", role: .cancel) { pendingImport = nil }
            } message: { Text(importMessage) }
            .onAppear {
                voice.answerWatch = watchAnswer
                voice.publishCapability(restricted ? .restricted : .coaching)
            }
            .onDisappear { voice.answerWatch = nil; voice.cancel() }
            .onChange(of: viewedHole) { _, _ in voice.answerWatch = watchAnswer }
            .onChange(of: target) { _, _ in voice.answerWatch = watchAnswer }
        }
    }

    private var setup: some View {
        Section("Start a round") {
            Picker("Course", selection: $courseID) {
                Text("Choose").tag("")
                ForEach(model.courses) { Text($0.course).tag($0.id) }
            }.accessibilityIdentifier("course-picker").onChange(of: courseID) { _, _ in teeID = "" }
            if let course {
                Picker("Tee", selection: $teeID) {
                    Text("Choose").tag("")
                    ForEach(course.tees.filter { $0.playable != false }) { tee in Text(tee.name).tag(tee.id) }
                }.accessibilityIdentifier("tee-picker")
            }
            Button("Start round") {
                guard let course, let tee else { return }
                if model.update({ try $0.start(course, tee: tee) }), let round = model.store.active {
                    viewHole(round.activeHole)
                }
            }.disabled(tee == nil)
        }
    }

    private func play(_ round: Round, hole: Hole) -> some View {
        Section {
            LabeledContent("Playing", value: "Hole \(round.activeHole)")
            LabeledContent("Hole \(hole.n)", value: "Par \(hole.par) · \(hole.yards) yd")
            if let hazard = hole.verifiedHazard { Text(hazard) }
            LabeledContent("Round", value: total(round))
            TextField("Strokes (blank if unscored)", text: $score).keyboardType(.numberPad).focused($focusedField, equals: .score)
            TextField("Putts (optional)", text: $putts).keyboardType(.numberPad).focused($focusedField, equals: .putts)
            TextField("Penalties (optional)", text: $penalties).keyboardType(.numberPad).focused($focusedField, equals: .penalties)
            Button("Save score", action: saveScore)
            if let saved = round.results[hole.n] {
                Text("Saved: \(label(saved.score)) strokes · \(label(saved.putts)) putts · \(label(saved.penalties)) penalties")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Previous hole") { viewHole(hole.n - 1) }.disabled(hole.n == 1)
                Spacer()
                Button("Next hole") {
                    if hole.n != round.activeHole || model.update({ $0.advance(from: hole.n) }) {
                        viewHole(hole.n + 1)
                    }
                }.disabled(hole.n == 18)
            }.buttonStyle(.borderless)
            Button("Finish round") { finishing = true }
        } header: {
            Text(round.config.course)
        }
    }

    private var advice: some View {
        Section("Simulated shot advice") {
            if restricted {
                Text("Live advice is off in restricted play.")
            } else {
                Text("Enter confirmed shot facts on iPhone before asking on either device.")
                TextField("Required carry in yards", text: $yards).keyboardType(.numberPad).focused($focusedField, equals: .yards)
                Picker("Lie", selection: $lie) {
                    Text("Unknown").tag(nil as ShotLie?)
                    ForEach(ShotLie.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Optional($0)) }
                }.accessibilityIdentifier("lie-picker")
                TextField("Confirmed clear target", text: $target).focused($focusedField, equals: .target)
                TextField("Question, e.g. What club should I hit?", text: $voice.transcript)
                    .focused($focusedField, equals: .question)
                Button(voice.listening ? "Stop recording" : "Record question") {
                    if voice.listening { voice.stop() } else { voice.start() }
                }.disabled(voice.requesting)
                Button("Cancel audio") { voice.cancel() }
                Button("Ask Caddie") {
                    voice.stop()
                    reply = watchAnswer(voice.transcript)
                    voice.speak(reply)
                }.disabled(voice.requesting || voice.listening)
                if !reply.isEmpty { Text(reply) }
                if !voice.status.isEmpty { Text(voice.status).foregroundStyle(.secondary) }
            }
        }
    }

    private var bag: some View {
        Section("Bag carry ranges") {
            ForEach(model.store.bag.clubs) { item in
                if let range = model.store.bag.carryRanges.first(where: { $0.clubID == item.id }) {
                    LabeledContent(item.name, value: "\(range.minimumYards)–\(range.maximumYards) yd")
                        .swipeActions {
                            Button("Remove", role: .destructive) { model.update { $0.removeClub(item.id) } }
                        }
                }
            }
            TextField("Club name", text: $club).focused($focusedField, equals: .club)
            TextField("Measured minimum carry", text: $carryMin).keyboardType(.numberPad).focused($focusedField, equals: .minimum)
            TextField("Measured maximum carry", text: $carryMax).keyboardType(.numberPad).focused($focusedField, equals: .maximum)
            Button("Save carry range") {
                guard let minimum = Int(carryMin), let maximum = Int(carryMax) else {
                    model.error = RoundError.invalidCarry.localizedDescription
                    return
                }
                if model.update({ try $0.recordCarry(clubName: club, minimum: minimum, maximum: maximum) }) {
                    club = ""
                    carryMin = ""
                    carryMax = ""
                }
            }
        }
    }

    private func viewHole(_ n: Int) {
        if viewedHole != n { resetShot() }
        viewedHole = n
        let result = model.store.active?.results[n]
        score = result?.score.map(String.init) ?? ""
        putts = result?.putts.map(String.init) ?? ""
        penalties = result?.penalties.map(String.init) ?? ""
    }

    private func resetShot() {
        voice.cancel()
        voice.transcript = ""
        reply = ""
        yards = ""
        target = ""
        lie = nil
    }

    private func label(_ value: Int?) -> String { value.map(String.init) ?? "—" }

    private func total(_ round: Round) -> String {
        guard round.played > 0 else { return "No scores recorded" }
        let relative = round.relative == 0 ? "E" : (round.relative > 0 ? "+\(round.relative)" : "\(round.relative)")
        return "\(round.strokes) strokes · \(relative) · \(round.played)/\(round.config.holes.count) holes"
    }

    private func saveScore() {
        guard let viewedHole, let round = model.store.active else { return }
        guard [score, putts, penalties].allSatisfy({ $0.isEmpty || Int($0) != nil }) else {
            model.error = "Enter whole numbers or clear the field."
            return
        }
        var result = round.results[viewedHole] ?? HoleResult()
        result.score = Int(score)
        result.putts = Int(putts)
        result.penalties = Int(penalties)
        if model.update({ try $0.record(result, on: viewedHole) }) { focusedField = nil }
    }

    private func watchAnswer(_ question: String) -> String {
        guard !restricted else { return AdviceOutput.restricted.spokenText }
        guard let round = model.store.active, viewedHole == round.activeHole,
              let hole = round.config.holes.first(where: { $0.n == round.activeHole }) else {
            return "Open the active hole on iPhone and confirm the shot."
        }
        let words = question.lowercased().split(whereSeparator: { !$0.isLetter })
        guard words.contains("club") || words.contains("hit") else {
            return "Simulated advice. Ask which club to hit."
        }
        let bag = model.store.bag
        let input = AdviceInput(activeHole: hole, confirmedCarryYards: Int(yards), lie: lie,
            confirmedTarget: target, clubs: bag.clubs, carryRanges: bag.carryRanges, misses: [], weather: nil, photo: nil)
        let service = AdviceService(provider: SimulatedAdviceProvider())
        return "Simulated advice. " + service.advice(for: input, capability: restricted ? .restricted : .coaching).spokenText
    }

    private func prepareImport(_ selection: Result<URL, Error>) {
        do {
            let url = try selection.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: 20_000_001) ?? Data()
            let preview = try model.store.preparingImport(data).preview
            importMessage = "\(preview.added) new, \(preview.duplicates) duplicate."
            if preview.activeConflict { importMessage += " Finish the current round and import again to recover the other active round." }
            guard preview.added > 0 else { model.error = importMessage; return }
            pendingImport = data
            confirmingImport = true
        } catch { model.error = error.localizedDescription }
    }

    private func commitImport() {
        guard let data = pendingImport else { return }
        defer { pendingImport = nil }
        model.update { $0 = try $0.preparingImport(data).store }
    }
}

@MainActor
private struct PracticeSection: View {
    let round: Round
    let store: RoundStore
    let save: (Int) -> Bool
    @State private var successes = 0

    var body: some View {
        if let plan = round.practicePlan {
            Section("Practice plan") {
                Text(plan.title).font(.headline)
                Text(plan.drill)
                Text(plan.criterion)
                if let baseline = plan.baseline {
                    LabeledContent(plan.metric, value: baseline.summary)
                } else {
                    Text("Record putts on scored holes to establish a baseline.").foregroundStyle(.secondary)
                }
                if let attempt = round.practiceAttempt {
                    LabeledContent("Last completed drill", value: "\(attempt.successes)/\(plan.repetitions)")
                }
                Stepper("Successful attempts: \(successes)", value: $successes, in: 0...plan.repetitions)
                Button("Log completed drill") { _ = save(successes) }
            }
        }
        if let prior = store.priorPractice(for: round), let plan = prior.practicePlan,
           let current = PracticePlan.evidence(for: round, focus: plan.focus) {
            Section("Practice follow-through") {
                Text(plan.metric)
                LabeledContent("Earlier round", value: plan.baseline?.summary ?? "No record")
                LabeledContent("This round", value: current.summary)
            }
        }
    }
}

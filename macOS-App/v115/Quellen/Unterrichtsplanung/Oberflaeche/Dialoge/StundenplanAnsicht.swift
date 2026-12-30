// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

// Der Eintrag „Stundenplan“ im Blatt ⌘K (3.0.0, E2265): die Wahl des Plans, das Wochenraster, die Regel für A- und B-Wochen und die
// Zeiten der Stunden, dazu die Unterblätter „Wiederkehrendes Vorhaben“ und „Neuer Plan“. Eine Wahl im Menü einer Zelle gilt
// sofort, als ein Schritt.

// ── Wortlaute und Beschriftungen, rein und damit prüfbar ──────────────────

enum Stundenplantext {
    static let ausserhalb = "außerhalb des Zeitrasters"
    static let ohneUhrzeit = "ohne Uhrzeit"
    static let uhrzeitWarnung = "Die Uhrzeit bitte als hh:mm eingeben, etwa 07:45."
    static let tagWarnung = "Das Datum bitte als TT.MM.JJJJ eingeben, etwa 01.02.2027."
    static let freieZeit = "Ohne Beginn und Ende steht im Stundenplan „ohne Uhrzeit“. Das Blatt „Heute“ zeigt den Eintrag dann nicht."
    static let erlaeuterung = "Der Stundenplan nennt regelmäßig wiederkehrende Vorhaben (z. B. Unterricht) je Wochentag. "
        + "Das Blatt „Heute“ zeigt danach den Tag. Der Vorhaben-Dialog und das Untermenü „Wochentag“ der Kachel heben die Unterrichtstage der "
        + "jeweiligen Woche hervor. Bestehende Vorhaben bleiben bei einer Änderung hier unverändert."

    /// Unter dem Raster: was die Maus an einem Eintrag tut (E2305).
    static let bedienhinweis = "Einträge lassen sich per Doppelklick bearbeiten und durch Ziehen und Ablegen verschieben. "
        + "Ein Rechtsklick zeigt weitere Optionen."

    static let endeWarnung = "Das Ende liegt nicht nach dem Beginn."

    private static let ohneSchultag = "Die Planung hat keinen ersten Schultag. Die Schulwochen zählen darum ab der ersten Woche mit "
        + "einem Vorhaben, und A- und B-Wochen können sich verschieben. Der Tag lässt sich unter „Einstellungen …“ (⌘,) festlegen."

    /// Im Kasten „A- und B-Wochen“, nur bei „nach Schulwoche“ ohne ersten Schultag (E2347): Dann verschiebt
    /// ein Vorhaben in einer früheren Woche die Zählung um die Wochen dazwischen (`Planung.schulwochen`).
    static func schulwochenhinweis(in planung: Planung) -> String? {
        planung.stundenplan.wechsel.regel == .schulwoche && planung.ersterSchultag == nil ? ohneSchultag : nil
    }

    static func stunde(_ nummer: Int) -> String { "\(nummer). Stunde" }

    static func endeWarnung(_ nummer: Int) -> String { "Das Ende der \(nummer). Stunde liegt nicht nach ihrem Beginn." }

    static func woche(_ wahl: Stundenplan.Wochenwahl) -> String {
        switch wahl {
        case .jede: "jede Woche"
        case .a: "A-Woche"
        case .b: "B-Woche"
        }
    }

    static func regel(_ wahl: Stundenplan.Wechselregel) -> String {
        switch wahl {
        case .keine: "keine"
        case .fortlaufend: "fortlaufend"
        case .kalenderwoche: "nach Kalenderwoche"
        case .schulwoche: "nach Schulwoche"
        }
    }

    /// Im Kasten „A- und B-Wochen“: was die laufende Woche ist (E2326). `nil`, wo sie weder A noch B ist: ohne Regel, nach
    /// Schulwoche gezählt in vollen Ferienwochen und vor Schulbeginn, dazu außerhalb der Planung. Dann steht dort nichts.
    static func dieseWoche(_ heute: Tag, in planung: Planung) -> String? {
        guard heute.liegtImZeitraum(start: planung.start, wochen: planung.wochen), let art = planung.wochenart(heute) else { return nil }
        return "Diese Woche ist eine \(woche(art))."
    }

    /// Ein Plan mit seinem ersten Tag: „ab 10.08.2026“.
    static func plan(_ plan: Stundenplan.Plan, in planung: Planung) -> String { "ab \(planung.beginn(plan).deutsch)" }

    /// Ein Plan in der Wahl „Plan“. Gilt er an keinem Tag der Planung, steht das dabei (E2372).
    static func planwahl(_ plan: Stundenplan.Plan, in planung: Planung) -> String {
        Self.plan(plan, in: planung) + (planung.giltNie(plan) ? " (gilt an keinem Tag)" : "")
    }

    /// Im Unterblatt „Neuer Plan“: womit der neue beginnt.
    static func planvorlage(ab tag: Tag, in planung: Planung) -> String {
        let bisher = planung.stundenplan.plaene[planung.stundenplan.stelle(am: tag)]
        let anfang = "Der neue Plan beginnt als Kopie des Plans \(plan(bisher, in: planung))"
        return anfang + (planung.beginn(bisher) < tag ? ", der bis zum Vortag gilt." : ".")
    }

    static func hindernis(_ grund: Stundenplan.Planhindernis) -> String {
        switch grund {
        case .voll: "Mehr als \(Stundenplan.maxPlaene) Pläne sind nicht vorgesehen."
        case .ausserhalb: "Der Tag liegt außerhalb des Planungszeitraums."
        case .vergeben: "Ab diesem Tag gilt schon ein Plan."
        }
    }

    /// Die erste Zeile eines Eintrags im Raster: „K6a · Biologie“, bei Wechselwochen mit der Woche davor.
    static func titel(_ eintrag: Stundenplan.Eintrag, in planung: Planung) -> String {
        let name = planung.klasse(eintrag.klasseId)?.beschriftung ?? ""
        return switch eintrag.woche {
        case .jede: name
        case .a: "A: " + name
        case .b: "B: " + name
        }
    }

    /// Die zweite Zeile: die Uhrzeit, wo keine Stunde des Rasters sie nennt, und der Raum. Leer, wenn beides fehlt.
    static func zusatz(_ eintrag: Stundenplan.Eintrag) -> String {
        let zeit = switch eintrag.lage {
        case .stunde: ""
        case .zeit(let beginn, let ende): "\(beginn.text)–\(ende.text)"
        case .ohneUhrzeit: ohneUhrzeit
        }
        return [zeit, eintrag.raum].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Eine Zeile des Rasters: „1. Stunde, 07:45 bis 08:30“ oder „außerhalb des Zeitrasters“.
    static func rasterzeile(_ stunde: Int?, in plan: Stundenplan) -> String {
        guard let nummer = stunde else { return ausserhalb }
        let zeiten = plan.stunden.indices.contains(nummer - 1) ? plan.stunden[nummer - 1] : nil
        return Self.stunde(nummer) + (zeiten.map { ", \($0.beginn.text) bis \($0.ende.text)" } ?? "")
    }

    /// Wo eine Zelle liegt: „Dienstag, 1. Stunde, 07:45 bis 08:30“ oder „Dienstag, außerhalb des Zeitrasters“.
    static func ort(_ tag: Wochentag, stunde: Int?, in plan: Stundenplan) -> String {
        "\(tag.lang), \(rasterzeile(stunde, in: plan))"
    }

    /// Was VoiceOver und die Hilfe an einem Eintrag nennen: Wochentag, Stunde, Klasse, Raum und Woche (B13).
    static func bedienung(_ eintrag: Stundenplan.Eintrag, stunde: Int?, in planung: Planung) -> String {
        var teile = [ort(eintrag.tag, stunde: stunde, in: planung.stundenplan)]
        switch eintrag.lage {
        case .stunde: break
        case .zeit(let beginn, let ende): teile.append("\(beginn.text) bis \(ende.text)")
        case .ohneUhrzeit: teile.append(ohneUhrzeit)
        }
        teile.append(planung.klasse(eintrag.klasseId)?.beschriftung ?? "")
        if !eintrag.raum.isEmpty { teile.append("Raum \(eintrag.raum)") }
        if eintrag.woche != .jede { teile.append(woche(eintrag.woche)) }
        return teile.joined(separator: ", ")
    }

    /// Eine Zelle ohne Eintrag.
    static func leer(_ tag: Wochentag, stunde: Int?, in plan: Stundenplan) -> String {
        ort(tag, stunde: stunde, in: plan) + ", nichts eingetragen"
    }
}

// ── Die Seite ─────────────────────────────────────────────────────────────

/// Welchen Plan die Seite zeigt, genannt nach seinem ersten Tag (`nil`: von Anfang an): Seine Stelle verschöbe sich mit jedem Plan
/// davor.
struct Planwahl: Hashable {
    let ab: Tag?
}

/// Der Eintrag „Stundenplan“ samt seinem Formular.
struct Stundenplanform: View {
    let planung: Planung
    @Binding var gewaehlt: Planwahl?
    /// Gilt ab dem Druck auf „Stunde hinzufügen“, bis die Seite ihre neue Höhe hat.
    @State private var neueStunde = false

    var body: some View {
        Seitenform { Stundenplanseite(planung: planung, gewaehlt: $gewaehlt, vorNeuerStunde: { neueStunde = true }) }
            .modifier(Mitrollen(waechst: $neueStunde))
    }
}

/// Rollt das Formular um so viel weiter, wie es höher wird, einmal, wenn `waechst` gilt. Eine Stunde mehr verlängert die Seite über den
/// Knöpfen des Zeitrasters, im Wochenraster und im Kasten: So bleibt „Stunde hinzufügen“ unter dem Mauszeiger (E2371).
struct Mitrollen: ViewModifier {
    @Binding var waechst: Bool

    private struct Lage: Equatable {
        let oben: CGFloat
        let hoehe: CGFloat
    }

    @State private var stelle = ScrollPosition()

    func body(content: Content) -> some View {
        content
            .scrollPosition($stelle)
            .onScrollGeometryChange(for: Lage.self) { Lage(oben: $0.contentOffset.y, hoehe: $0.contentSize.height) } action: { vorher, neu in
                guard waechst, neu.hoehe != vorher.hoehe else { return }
                waechst = false
                stelle.scrollTo(y: vorher.oben + neu.hoehe - vorher.hoehe)
            }
    }
}

/// Der Inhalt des Eintrags „Stundenplan“: drei Kästen für das gruppierte `Form` des Blatts.
struct Stundenplanseite: View {
    let planung: Planung
    /// Liegt im Blatt, nicht hier: Die Seite entsteht bei jedem Wechsel der Leiste neu (E2346). `nil`: der Plan, der heute gilt.
    @Binding private var gewaehlt: Planwahl?
    private let heute: Tag
    private let vorNeuerStunde: @MainActor () -> Void

    @Environment(Planungsspeicher.self) private var speicher

    init(planung: Planung, gewaehlt: Binding<Planwahl?>, heute: Tag = .heute, vorNeuerStunde: @escaping @MainActor () -> Void = {}) {
        self.planung = planung
        _gewaehlt = gewaehlt
        self.heute = heute
        self.vorNeuerStunde = vorNeuerStunde
    }

    private var plaene: [Stundenplan.Plan] { planung.stundenplan.plaene }

    /// Der gezeigte und bearbeitete Plan.
    private func stelle(in plan: Stundenplan) -> Int {
        gewaehlt.flatMap { wahl in plan.plaene.firstIndex { $0.ab == wahl.ab } } ?? plan.stelle(am: heute)
    }

    var body: some View {
        let stelle = stelle(in: planung.stundenplan)
        Section {
            if !planung.klassen.isEmpty { planwahl(stelle) }
            if planung.klassen.isEmpty {
                Text("Noch keine Klasse und kein Kurs angelegt.")
                    .foregroundStyle(.secondary)
            } else {
                Stundenplanraster(planung: planung, stelle: stelle)
                Erlaeuterung(Stundenplantext.bedienhinweis)
            }
            Erlaeuterung(Stundenplantext.erlaeuterung)
        }
        .onChange(of: planung.stundenplan) { vorher, neu in
            gewaehlt = Planwahl(ab: neu.zuZeigen(nach: vorher, gezeigt: vorher.plaene[self.stelle(in: vorher)].ab))
        }
        Section {
            Wechselwahl(wechsel: planung.stundenplan.wechsel, hinweis: Stundenplantext.schulwochenhinweis(in: planung),
                        dieseWoche: Stundenplantext.dieseWoche(heute, in: planung))
        }
        Section {
            Unterrichtsstundenliste(stunden: planung.stundenplan.stunden, vorNeuerStunde: vorNeuerStunde)
        } header: {
            Text("Zeitraster")
        }
    }

    /// Welchen Plan das Raster zeigt, dazu die beiden Knöpfe (E2274).
    @ViewBuilder
    private func planwahl(_ stelle: Int) -> some View {
        Picker("Plan", selection: Binding(get: { Planwahl(ab: plaene[stelle].ab) }, set: { gewaehlt = $0 })) {
            ForEach(plaene, id: \.ab) { Text(Stundenplantext.planwahl($0, in: planung)).tag(Planwahl(ab: $0.ab)) }
        }
        HStack(spacing: 8) {
            Button(action: speicher.blattknopf {
                Schreibende.abschliessen()
                speicher.neuenPlanOeffnen()
            }) {
                Label("Neuer Plan …", systemImage: Zeichen.plus)
            }
            .disabled(plaene.count >= Stundenplan.maxPlaene)
            Button {
                Schreibende.abschliessen()
                speicher.planLoeschen(stelle)
            } label: {
                Label("Plan löschen", systemImage: Zeichen.minus)
            }
            .disabled(plaene.count == 1)
        }
    }
}

// ── Das Wochenraster ──────────────────────────────────────────────────────

extension UTType {
    /// Eigener Typ, damit eine Zelle nur Einträge des Stundenplans annimmt, wie `vorhabenverweis` in der `Info.plist` angemeldet.
    static let stundenplaneintrag = UTType(exportedAs: "org.3ducation.unterrichtsplanung.stundenplaneintrag")
}

private enum Rastermass {
    static let zeilenkopf: CGFloat = 84
    static let zeile: CGFloat = 40
}

/// Montag bis Freitag nebeneinander, je Stunde eine Zeile, zuletzt „außerhalb des Zeitrasters“.
private struct Stundenplanraster: View {
    let planung: Planung
    let stelle: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: Rastermass.zeilenkopf, height: 1)
                ForEach(Wochentag.allCases) { tag in
                    Text(tag.kurz)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4)
            .accessibilityHidden(true)

            ForEach(planung.stundenplan.stunden.indices, id: \.self) { zeile(stunde: $0 + 1) }
            zeile(stunde: nil)
        }
        .overlay(alignment: .bottom) { Self.linie.frame(height: 1) }
    }

    private static var linie: some View { Rectangle().fill(Color(nsColor: .separatorColor)) }

    private func zeile(stunde: Int?) -> some View {
        HStack(alignment: .top, spacing: 0) {
            zeilenkopf(stunde)
                .padding(.vertical, 6)
                .frame(width: Rastermass.zeilenkopf, alignment: .leading)
                // Jede Zelle nennt ihre Stunde selbst.
                .accessibilityHidden(true)
            ForEach(Wochentag.allCases) { tag in
                Stundenplanzelle(planung: planung, stelle: stelle, tag: tag, stunde: stunde)
                    .frame(maxWidth: .infinity, minHeight: Rastermass.zeile, maxHeight: .infinity)
                    .overlay(alignment: .leading) { Self.linie.frame(width: 1) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { Self.linie.frame(height: 1) }
        .overlay(alignment: .trailing) { Self.linie.frame(width: 1) }
    }

    @ViewBuilder
    private func zeilenkopf(_ stunde: Int?) -> some View {
        if let nummer = stunde {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(nummer).").fontWeight(.semibold)
                // Wie in der Zelle: Beim Entfernen einer Stunde kann ihre Zeile noch einmal gezeichnet werden (G110-31).
                if planung.stundenplan.stunden.indices.contains(nummer - 1) {
                    Text(planung.stundenplan.stunden[nummer - 1].beginn.text)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text(Stundenplantext.ausserhalb)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Nimmt in einer Zelle den gezogenen Eintrag an (E2304), mit AppKit statt `onDrop` (E2308): SwiftUI verlangt beim Ablegen immer die
/// Schlussanimation von macOS (`animatesToDestination`), nennt ihr aber kein Ziel. Das Bild stand dadurch nach dem Loslassen rund
/// eine Drittelsekunde über dem Raster, und erst danach erschien die Kachel an ihrem Platz.
private struct Ablageziel: NSViewRepresentable {
    @Binding var ueberfahren: Bool
    let ablegen: () -> Bool

    func makeNSView(context: Context) -> Ablagezielansicht { Ablagezielansicht() }

    func updateNSView(_ ansicht: Ablagezielansicht, context: Context) {
        ansicht.ueberfahren = { ueberfahren = $0 }
        ansicht.ablegen = ablegen
    }
}

/// Liegt hinter dem Inhalt der Zelle und bekommt nur, was gezogen wird. Klicks gehen an ihr vorbei.
final class Ablagezielansicht: NSView {
    private static let eintrag = NSPasteboard.PasteboardType(UTType.stundenplaneintrag.identifier)
    var ueberfahren: (Bool) -> Void = { _ in }
    var ablegen: () -> Bool = { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([Self.eintrag])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("nicht aus einer Datei geladen") }

    override func hitTest(_ punkt: NSPoint) -> NSView? { nil }

    /// „Bewegen“, sonst stünde am Zeiger ein Plus. „Kopieren“ nur, wo die Quelle „Bewegen“ nicht anbietet.
    private func art(_ zug: any NSDraggingInfo) -> NSDragOperation {
        guard zug.draggingPasteboard.availableType(from: [Self.eintrag]) != nil else { return [] }
        return zug.draggingSourceOperationMask.contains(.move) ? .move : zug.draggingSourceOperationMask.intersection(.copy)
    }

    override func draggingEntered(_ zug: any NSDraggingInfo) -> NSDragOperation {
        let art = art(zug)
        ueberfahren(!art.isEmpty)
        return art
    }

    override func draggingUpdated(_ zug: any NSDraggingInfo) -> NSDragOperation { art(zug) }

    override func draggingExited(_ zug: (any NSDraggingInfo)?) { ueberfahren(false) }

    override func draggingEnded(_ zug: any NSDraggingInfo) { ueberfahren(false) }

    override func performDragOperation(_ zug: any NSDraggingInfo) -> Bool {
        ueberfahren(false)
        return ablegen()
    }
}

/// Eine Zelle: leer ein Menü mit den Klassen und Kursen, sonst die Einträge untereinander. Leer oder nicht nimmt sie einen
/// gezogenen Eintrag an (E2304).
private struct Stundenplanzelle: View {
    let planung: Planung
    let stelle: Int
    let tag: Wochentag
    /// Die Stunde des Rasters, gezählt ab 1. `nil`: außerhalb des Zeitrasters.
    let stunde: Int?

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false
    @State private var ablageziel = false

    private var eintraege: [Stundenplan.Eintrag] {
        planung.stundenplan.zelle(plan: stelle, tag: tag, stunde: stunde)
    }

    var body: some View {
        inhalt
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(ablageziel ? Color.accentColor.opacity(0.15) : Color.clear)
            .contentShape(.rect)
            .background(Ablageziel(ueberfahren: $ablageziel) {
                guard let eintrag = speicher.gezogeneUnterrichtsstunde else { return false }
                speicher.gezogeneUnterrichtsstunde = nil
                return speicher.unterrichtsstundeVerschieben(eintrag, nach: tag, stunde: stunde, plan: stelle)
            })
    }

    @ViewBuilder
    private var inhalt: some View {
        if eintraege.isEmpty {
            Menu { klassenwahl } label: {
                Image(systemName: Zeichen.plus)
                    .foregroundStyle(.secondary)
                    .opacity(ueberfahren ? 1 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ueberfahren ? Color(nsColor: .quaternaryLabelColor).opacity(0.4) : .clear)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .onHover { ueberfahren = $0 }
            .help(hilfe)
            .accessibilityLabel(Stundenplantext.leer(tag, stunde: stunde, in: planung.stundenplan))
        } else {
            VStack(spacing: 3) {
                ForEach(eintraege, id: \.platz) { eintrag in
                    Stundenplaneintrag(planung: planung, stelle: stelle, eintrag: eintrag, stunde: stunde) { klassenwahl }
                }
                Spacer(minLength: 0)
            }
            .padding(3)
        }
    }

    private var hilfe: String {
        "Wiederkehrendes Vorhaben eintragen: \(Stundenplantext.ort(tag, stunde: stunde, in: planung.stundenplan))"
    }

    /// Alle Zeilen der Planung in ihrer Folge, die Sonderzeilen zuletzt. Was in der Zelle schon steht, ist abgeblendet.
    private var klassenwahl: some View {
        ForEach(planung.klassen) { klasse in
            Button(klasse.beschriftung) {
                Schreibende.abschliessen()
                speicher.unterrichtsstundeEintragen(klasse: klasse.id, tag: tag,
                                                    lage: stunde.map(Stundenplan.Lage.stunde) ?? .ohneUhrzeit, plan: stelle)
            }
            .disabled(eintraege.contains { $0.klasseId == klasse.id && $0.woche == .jede && ($0.hatZeit == (stunde != nil)) })
        }
    }

}

/// Ein Eintrag in seiner Zelle. Wie an einer Kachel der Planungsübersicht öffnet ihn ein Doppelklick, ein Rechtsklick zeigt das
/// Menü (E2303). Gezogen kommt er in eine andere Zelle (E2304). Tastatur und VoiceOver öffnen das Menü am Eintrag selbst.
private struct Stundenplaneintrag<Klassenwahl: View>: View {
    let planung: Planung
    let stelle: Int
    let eintrag: Stundenplan.Eintrag
    let stunde: Int?
    @ViewBuilder let klassenwahl: Klassenwahl

    @Environment(Planungsspeicher.self) private var speicher

    var body: some View {
        let bedienung = Stundenplantext.bedienung(eintrag, stunde: stunde, in: planung)
        Menu { befehle } label: {
            Eintragsbild(planung: planung, eintrag: eintrag)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .help(bedienung)
        .accessibilityLabel(bedienung)
        // Für die Maus liegt eine Fläche darüber: Das Menü ginge schon beim ersten Klick auf und nähme den zweiten.
        .overlay {
            GeometryReader { flaeche in
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(count: 2, perform: bearbeiten)
                    // Mit eigenem Bild: Die Fläche selbst ist durchsichtig.
                    .onDrag(ziehen) {
                        Eintragsbild(planung: planung, eintrag: eintrag)
                            .frame(width: flaeche.size.width)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // Nur innerhalb der App: Außerhalb wäre der Eintrag eine leere Datei.
                    .dragConfiguration(DragConfiguration(operationsWithinApp: .init(allowCopy: true, allowMove: true),
                                                         operationsOutsideApp: .init(allowCopy: false)))
                    .contextMenu { befehle }
                    .help(bedienung)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var befehle: some View {
        Button("Bearbeiten …", action: bearbeiten)
        Menu("Weiteres wiederkehrendes Vorhaben") { klassenwahl }
        Divider()
        Button("Wiederkehrendes Vorhaben entfernen", role: .destructive) {
            Schreibende.abschliessen()
            speicher.unterrichtsstundeEntfernen(eintrag, plan: stelle)
        }
    }

    /// Beim Anfassen: den Eintrag merken. Die Ablage trägt nur den Typ, an dem die Zellen ihn erkennen.
    private func ziehen() -> NSItemProvider {
        speicher.gezogeneUnterrichtsstunde = eintrag
        let geber = NSItemProvider()
        geber.registerDataRepresentation(for: .stundenplaneintrag) { fertig in
            fertig(Data(), nil)
            return nil
        }
        return geber
    }

    /// Eine getippte Uhrzeit gilt zuerst, wie vor jedem Schritt der Seite: Ein Kontextmenü lässt dem Feld die Schreibmarke (F109-05).
    private func bearbeiten() {
        speicher.blattknopf {
            Schreibende.abschliessen()
            speicher.unterrichtsstundeFuer = Unterrichtsstundenwahl(eintrag: eintrag, plan: stelle)
        }()
    }
}

/// Wie ein Eintrag aussieht: im Raster und beim Ziehen unter dem Zeiger.
private struct Eintragsbild: View {
    let planung: Planung
    let eintrag: Stundenplan.Eintrag

    var body: some View {
        let ton = Farbwelt.ton(planung.klasse(eintrag.klasseId)?.farbe ?? 0)
        let zusatz = Stundenplantext.zusatz(eintrag)
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Kursfarben.farbe(ton))
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                // „K6a · Geographie“ passt nicht in eine Zeile der Spalte.
                Text(Stundenplantext.titel(eintrag, in: planung))
                    .fontWeight(.medium)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !zusatz.isEmpty {
                    // „07:15–07:40, Garten“ ebenso (E2355).
                    Text(zusatz)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .font(.subheadline)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 4)
        .background(Kursfarben.flaeche(ton), in: .rect(cornerRadius: 5))
    }
}

// ── A- und B-Wochen ───────────────────────────────────────────────────────

/// Wie A- und B-Wochen wechseln, dazu die eine Angabe, die die Regel braucht. Es gilt für die ganze Planung, jede Wahl sofort.
private struct Wechselwahl: View {
    let wechsel: Stundenplan.Wechsel
    /// Ohne ersten Schultag, sonst `nil`.
    let hinweis: String?
    /// „Diese Woche ist eine B-Woche.“, `nil`, wo es nichts zu sagen gibt.
    let dieseWoche: String?

    @Environment(Planungsspeicher.self) private var speicher

    var body: some View {
        Picker("A- und B-Wochen", selection: Binding(get: { wechsel.regel }, set: { speicher.wechselregelWaehlen($0) })) {
            ForEach(Stundenplan.Wechselregel.allCases, id: \.self) { Text(Stundenplantext.regel($0)).tag($0) }
        }
        switch wechsel {
        case .keiner:
            EmptyView()
        case .fortlaufend(let ersteAWoche):
            LabeledContent("Erste A-Woche") {
                HStack(spacing: 8) {
                    // Wie „Erste Woche des Schuljahres“: Das Feld springt auf den Montag, die Pfeiltasten gehen je eine Woche.
                    Datumsfeld(tag: Binding(get: { ersteAWoche }, set: { speicher.ersteAWocheSetzen($0) }), schritt: 7)
                    Text("Montag")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        case .kalenderwoche(let aUngerade), .schulwoche(let aUngerade):
            Picker("A-Woche ist", selection: Binding(get: { aUngerade }, set: { speicher.aWocheWaehlen(ungerade: $0) })) {
                Text("ungerade").tag(true)
                Text("gerade").tag(false)
            }
        }
        if let hinweis { Erlaeuterung(hinweis) }
        if let dieseWoche { Erlaeuterung(dieseWoche) }
    }
}

// ── Die Zeiten der Stunden ────────────────────────────────────────────────

/// Der Kasten „Zeitraster“: je Stunde Beginn und Ende. Jede Uhrzeit ist ein eigener Schritt.
private struct Unterrichtsstundenliste: View {
    let stunden: [Stundenplan.Stunde]
    let vorNeuerStunde: @MainActor () -> Void

    @Environment(Planungsspeicher.self) private var speicher

    var body: some View {
        if stunden.isEmpty {
            Text("Noch keine Stunde angelegt.")
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: Stundenzeile.abstand) {
                    Color.clear.frame(width: Stundenzeile.name, height: 1)
                    Spaltenkopf(titel: "Beginn").frame(width: Stundenzeile.feld, alignment: .leading)
                    Spaltenkopf(titel: "Ende").frame(width: Stundenzeile.feld, alignment: .leading)
                }
                .accessibilityHidden(true)
                ForEach(stunden.indices, id: \.self) { stelle in
                    if stunden.indices.contains(stelle) { Stundenzeile(nummer: stelle + 1, stunde: stunden[stelle]) }
                }
            }
        }
        HStack(spacing: 8) {
            Button {
                // Der Vorschlag folgt der letzten Stunde, auch einer eben getippten Uhrzeit.
                Schreibende.abschliessen()
                vorNeuerStunde()
                speicher.rasterstundeHinzufuegen()
            } label: {
                Label("Stunde hinzufügen", systemImage: Zeichen.plus)
            }
            .disabled(stunden.count >= Stundenplan.maxStunden)
            Button {
                // Ihr Unterricht bleibt mit seiner Uhrzeit stehen, auch mit einer eben getippten.
                Schreibende.abschliessen()
                speicher.letzteRasterstundeEntfernen()
            } label: {
                Label("Letzte Stunde entfernen", systemImage: Zeichen.minus)
            }
            .disabled(stunden.isEmpty)
        }
    }
}

private struct Stundenzeile: View {
    let nummer: Int
    let stunde: Stundenplan.Stunde

    static let abstand: CGFloat = 8
    static let name: CGFloat = 76
    static let feld: CGFloat = 76

    @Environment(Planungsspeicher.self) private var speicher
    @State private var beginnUnlesbar = false
    @State private var endeUnlesbar = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Self.abstand) {
                Text(Stundenplantext.stunde(nummer))
                    .frame(width: Self.name, alignment: .leading)
                Uhrzeitfeld(bezeichnung: "Beginn der \(nummer). Stunde", zeit: stunde.beginn, unlesbar: $beginnUnlesbar) {
                    speicher.stundenzeitSetzen(nummer, beginn: $0)
                }
                .frame(width: Self.feld)
                Uhrzeitfeld(bezeichnung: "Ende der \(nummer). Stunde", zeit: stunde.ende, unlesbar: $endeUnlesbar) {
                    speicher.stundenzeitSetzen(nummer, ende: $0)
                }
                .frame(width: Self.feld)
            }
            if beginnUnlesbar || endeUnlesbar {
                Erlaeuterung(Stundenplantext.uhrzeitWarnung, warnung: true)
            } else if stunde.ende <= stunde.beginn {
                Erlaeuterung(Stundenplantext.endeWarnung(nummer), warnung: true)
            }
        }
    }
}

/// Ein Feld mit einer Uhrzeit, die beim Verlassen gilt. Lässt sich die Eingabe nicht lesen, bleibt der bisherige Wert, die
/// Eingabe steht weiter im Feld, und `unlesbar` meldet es.
private struct Uhrzeitfeld: View {
    let bezeichnung: String
    let zeit: Uhrzeit
    @Binding var unlesbar: Bool
    let setzen: @MainActor (Uhrzeit) -> Void

    @State private var text = ""
    @State private var schreibmarke = false

    var body: some View {
        Tabellenfeld(hinweis: "hh:mm", text: $text, beimVerlassen: uebernehmen, schreibmarke: $schreibmarke)
            .monospacedDigit()
            .onSubmit(uebernehmen)
            // Solange getippt wird, bei `Schreibende` angemeldet: ⎋, ⌘Q und „Fertig“ ohne Maus übernehmen zuerst. Eine unlesbare
            // Uhrzeit in einem verlassenen Feld ist nichts Offenes mehr, sonst hielte sie ⌘Z auf der Seite an (F109-01).
            .offeneEingabe(schreibmarke && text != zeit.text) { uebernehmen() }
            .accessibilityLabel(bezeichnung)
            .onAppear { text = zeit.text }
            .onChange(of: zeit) { _, neu in
                text = neu.text
                unlesbar = false
            }
            .onChange(of: text) { _, neu in if Uhrzeit(eingabe: neu) != nil { unlesbar = false } }
    }

    private func uebernehmen() {
        guard let neu = Uhrzeit(eingabe: text) else {
            unlesbar = true
            return
        }
        unlesbar = false
        text = neu.text
        if neu != zeit { setzen(neu) }
    }
}

// ── Das Unterblatt „Wiederkehrendes Vorhaben“ ────────────────────────────────────

/// Klasse, Wochentag, Stunde, Woche, Raum und außerhalb des Zeitrasters Beginn und Ende. Mit Wochentag und Stunde kommt ein Eintrag auch
/// ohne Maus in eine andere Zelle (E2351), nach den Regeln des Ziehens (E2304). Das Blatt arbeitet auf einer Kopie: Erst
/// „Übernehmen“ schreibt, in einem Schritt. ⌘Q fragt wie bei „Neue Mitteilung“.
struct UnterrichtsstundeBlatt: View {
    static let breite: CGFloat = 460

    let wahl: Unterrichtsstundenwahl

    @Environment(\.dismiss) private var schliessen
    @Environment(Planungsspeicher.self) private var speicher
    @State private var klasseId: String
    @State private var tag: Wochentag
    /// Die Stunde des Rasters; `nil` außerhalb, dann stehen hier Beginn und Ende.
    @State private var stunde: Int?
    @State private var woche: Stundenplan.Wochenwahl
    @State private var raum: String
    @State private var beginn: String
    @State private var ende: String

    init(wahl: Unterrichtsstundenwahl) {
        self.wahl = wahl
        _klasseId = State(initialValue: wahl.eintrag.klasseId)
        _tag = State(initialValue: wahl.eintrag.tag)
        _stunde = State(initialValue: Self.stunde(wahl.eintrag))
        _woche = State(initialValue: wahl.eintrag.woche)
        _raum = State(initialValue: wahl.eintrag.raum)
        if case .zeit(let beginn, let ende) = wahl.eintrag.lage {
            _beginn = State(initialValue: beginn.text)
            _ende = State(initialValue: ende.text)
        } else {
            _beginn = State(initialValue: "")
            _ende = State(initialValue: "")
        }
    }

    private static func stunde(_ eintrag: Stundenplan.Eintrag) -> Int? {
        if case .stunde(let nummer) = eintrag.lage { nummer } else { nil }
    }

    /// Steht „Stunde“ im Blatt? Ohne Zeitraster gäbe es nichts zu wählen.
    private var mitStunde: Bool { speicher.planung?.stundenplan.stunden.isEmpty == false }

    /// Steht „Woche“ im Blatt? Nur mit A- und B-Wochen (E2264), und wo der Eintrag schon eine davon trägt.
    private var mitWoche: Bool { speicher.planung?.stundenplan.wechsel != .keiner || wahl.eintrag.woche != .jede }

    /// Die Lage nach den Feldern; `nil`, solange sich eine Uhrzeit nicht lesen lässt.
    private var lage: Stundenplan.Lage? {
        stunde.map(Stundenplan.Lage.stunde) ?? Self.freieLage(beginn: beginn, ende: ende)
    }

    /// Beide leer: „ohne Uhrzeit“. Beide lesbar: die freie Zeit. Sonst `nil`.
    nonisolated static func freieLage(beginn: String, ende: String) -> Stundenplan.Lage? {
        if [beginn, ende].allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { return .ohneUhrzeit }
        guard let von = Uhrzeit(eingabe: beginn), let bis = Uhrzeit(eingabe: ende) else { return nil }
        return .zeit(beginn: von, ende: bis)
    }

    private var hoehe: CGFloat {
        (stunde == nil ? 446 : 310) + (mitStunde ? 40 : 0) + (mitWoche ? 40 : 0)
    }

    var body: some View {
        Dialograhmen(titel: "Wiederkehrendes Vorhaben",
                     // Wo der Eintrag beim Öffnen stand.
                     unterzeile: speicher.planung.map {
                         Stundenplantext.ort(wahl.eintrag.tag, stunde: Self.stunde(wahl.eintrag), in: $0.stundenplan)
                     },
                     breite: Self.breite, hoehe: hoehe, meldungsblatt: .klassen) {
            Section {
                Picker("Klasse/Kurs", selection: $klasseId) {
                    ForEach(speicher.planung?.klassen ?? []) { Text($0.beschriftung).tag($0.id) }
                }
                Picker("Wochentag", selection: $tag) {
                    ForEach(Wochentag.allCases) { Text($0.lang).tag($0) }
                }
                if mitStunde, let plan = speicher.planung?.stundenplan {
                    Picker("Stunde", selection: $stunde) {
                        ForEach(plan.stunden.indices.map { Int?.some($0 + 1) } + [nil], id: \.self) {
                            Text(Stundenplantext.rasterzeile($0, in: plan)).tag($0)
                        }
                    }
                }
                if mitWoche {
                    Picker("Woche", selection: $woche) {
                        ForEach(Stundenplan.Wochenwahl.allCases, id: \.self) { Text(Stundenplantext.woche($0)).tag($0) }
                    }
                }
                LabeledContent("Raum") {
                    TextField("Raum", text: $raum, prompt: Text("etwa 204"))
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                }
                if stunde == nil {
                    uhrzeit("Beginn", $beginn)
                    uhrzeit("Ende", $ende)
                    // Eine Zeile am Ende, die wechselt: die Warnung, sonst die Erläuterung (E1122).
                    if lage == nil {
                        Erlaeuterung(Stundenplantext.uhrzeitWarnung, warnung: true)
                    } else if case .zeit(let von, let bis) = lage, bis <= von {
                        Erlaeuterung(Stundenplantext.endeWarnung, warnung: true)
                    } else {
                        Erlaeuterung(Stundenplantext.freieZeit)
                    }
                }
            }
        } fuss: {
            Fussluecke()
            Button("Abbrechen") { schliessen() }
                .keyboardShortcut(.cancelAction)
            Button("Übernehmen", action: speicher.blattknopf(uebernehmen))
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(lage == nil)
        }
        .rueckfrageAmBogen(speicher)
    }

    private func uhrzeit(_ titel: String, _ text: Binding<String>) -> some View {
        LabeledContent(titel) {
            TextField(titel, text: text, prompt: Text("hh:mm"))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }

    private func uebernehmen() {
        guard let lage else { return }
        var neu = wahl.eintrag
        neu.klasseId = klasseId
        neu.tag = tag
        neu.woche = woche
        neu.raum = raum
        neu.lage = lage
        if speicher.unterrichtsstundeAendern(wahl.eintrag, zu: neu, plan: wahl.plan) { schliessen() }
    }
}

// ── Das Unterblatt „Neuer Plan“ ───────────────────────────────────────────

/// Ab wann der neue Plan gilt. Erst „Anlegen“ schreibt, in einem Schritt. ⌘Q fragt wie bei „Neue Mitteilung“.
struct NeuerPlanBlatt: View {
    @Environment(\.dismiss) private var schliessen
    @Environment(Planungsspeicher.self) private var speicher
    @State private var ab: Tag
    @State private var unlesbar = false

    init(vorschlag: Tag) { _ab = State(initialValue: vorschlag) }

    var body: some View {
        let hindernis = speicher.planung?.planhindernis(ab: ab)
        Dialograhmen(titel: "Neuer Plan", unterzeile: "Stundenplan", breite: UnterrichtsstundeBlatt.breite, hoehe: 250,
                     meldungsblatt: .klassen) {
            Section {
                LabeledContent("Gilt ab") { Datumsfeld(tag: $ab, unlesbar: $unlesbar) }
                // Eine Zeile, die wechselt: die Warnung, sonst die Erläuterung (E1122).
                if unlesbar {
                    Erlaeuterung(Stundenplantext.tagWarnung, warnung: true)
                } else if let hindernis {
                    Erlaeuterung(Stundenplantext.hindernis(hindernis), warnung: true)
                } else if let planung = speicher.planung {
                    Erlaeuterung(Stundenplantext.planvorlage(ab: ab, in: planung))
                }
            }
        } fuss: {
            Fussluecke()
            Button("Abbrechen") { schliessen() }
                .keyboardShortcut(.cancelAction)
            Button("Anlegen", action: speicher.blattknopf(anlegen))
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
        .rueckfrageAmBogen(speicher)
    }

    /// Ein getippter Tag gilt auch beim Druck ohne Maus. Lässt er sich nicht lesen oder dort kein Plan beginnen, bleibt das Blatt mit
    /// der Warnung. Gesperrt ist der Knopf nie: Ein eben berichtigter Tag kommt erst mit ihm an (R-BU5-02).
    private func anlegen() {
        Schreibende.abschliessen()
        guard !unlesbar else { return }
        if speicher.planAnlegen(ab: ab) { schliessen() }
    }
}

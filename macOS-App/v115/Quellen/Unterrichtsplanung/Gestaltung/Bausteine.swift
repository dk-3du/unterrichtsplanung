// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

enum Zeichen {
    static let raster = "square.grid.3x2"
    static let plus = "plus"
    static let minus = "minus"
    static let export = "square.and.arrow.up"
    static let einfuhr = "square.and.arrow.down"
    static let ordner = "folder"
    static let kursdatei = "tablecells.badge.ellipsis"
    static let kursdateiGesetzt = "tablecells"
    static let curriculum = "book"
    static let curriculumGesetzt = "book.closed.fill"
    /// Die Leistungsdokumentation (E662): ein Bogen mit Balken — frei neben
    /// Verwaltungsdatei (`tablecells`), Curriculum (`book`), Sitzplan (`chair`)
    /// und Prüfung (`pencil.and.list.clipboard`) — entschieden: E770.
    static let leistungsdokumentation = "chart.bar.doc.horizontal"
    static let leistungsdokumentationGesetzt = "chart.bar.doc.horizontal.fill"
    static let datei = "doc"
    /// Klassen/Kurse und Fächer (⌘K): der Doktorhut — seit v97 getauscht mit „Lernende“ (E1274).
    static let klassen = "graduationcap"
    /// Die Lernenden (⌘L) und eine noch nicht gebundene Lerngruppe an der Zeile: zwei Personen — bis v96 das Zeichen
    /// von „Klassen/Kurse“, seit v97 der Knopf „Lernende“ der Werkzeugleiste (E1258, E1274).
    static let lernende = "person.2"
    /// Der Stundenplan in ⌘K (3.0.0): Tage mit Uhrzeit.
    static let stundenplan = "calendar.badge.clock"
    /// Eine an die Zeile gebundene Lerngruppe (v80).
    static let lerngruppe = "person.2.fill"
    /// Ein Tisch des Sitzplans, der einer Person zugeordnet ist (E284).
    static let person = "person.fill"
    static let darstellung = "circle.lefthalf.filled"
    static let neuePlanung = "square.and.pencil"
    static let einstellungen = "gearshape"
    static let stift = "pencil"
    static let muell = "trash"
    static let haken = "checkmark"
    static let hoch = "arrow.up"
    static let runter = "arrow.down"
    static let ferien = "beach.umbrella"
    static let kalender = "calendar"
    static let kopie = "doc.on.doc"
    static let neu = "arrow.clockwise"
    static let tastatur = "keyboard"
    static let verweis = "link"
    static let auswaerts = "arrow.up.forward"
    static let warnung = "exclamationmark.triangle"
    static let hinweis = "info.circle"
    static let pruefung = "pencil.and.list.clipboard"
    /// Der Ranzen — eindeutig schulisch, nicht mit Prüfung, Datei oder Ordner
    /// zu verwechseln (E17, 12.09.2026).
    static let hausaufgabe = "backpack.fill"
    /// Der Stuhl — wörtlich und frei neben Raster (`square.grid.3x2`) und
    /// Verwaltungsdatei (`tablecells`) (E36, 12.09.2026).
    static let sitzplan = "chair"
    static let sitzplanGesetzt = "chair.fill"
    /// Die drei Stände eines Rücklaufs (E272).
    static let standOffen = "circle"
    static let standErledigt = "checkmark.circle.fill"
    static let standAbgelehnt = "xmark.circle.fill"
    static let tagesliste = "checklist"
    static let schloss = "lock"
    static let schlossOffen = "lock.open"
    static let schluessel = "key"
    static let drucker = "printer"
    static let touchID = "touchid"
}

/// Ein mehrzeiliges Textfeld in der Form, die alle Dialoge nutzen.
///
/// **Warum nicht `TextEditor`:** Der beschneidet in der ersten Zeile alles über
/// der Versalhöhe („UBUNG Ol Ahnlich“). Aus SwiftUI heraus nicht zu beheben —
/// es geht nur über `textContainerInset` der `NSTextView` darunter.
struct Textfeld: View {
    @Binding var text: String
    var mindesthoehe: CGFloat = 90
    /// Für die Sprachausgabe.
    var beschriftung: String?
    /// Eine Liste von Namen: keine Korrektur, keine Prüfung, keine Vorschläge —
    /// sonst schreibt macOS den Zeilenanfang groß, „van der Berg“ wird
    /// „Van der Berg“ (B73).
    var namen = false

    var body: some View {
        Textansicht(text: $text, beschriftung: beschriftung, namen: namen)
            .frame(minHeight: mindesthoehe)
            .padding(6)
            .background(.quinary, in: .rect(cornerRadius: 8))
    }
}

/// Die eingebettete `NSTextView` hinter `Textfeld`.
private struct Textansicht: NSViewRepresentable {
    @Binding var text: String
    var beschriftung: String?
    var namen: Bool

    func makeNSView(context: Context) -> NSScrollView {
        let rollbereich = NSTextView.scrollableTextView()
        rollbereich.drawsBackground = false
        rollbereich.hasVerticalScroller = true
        rollbereich.autohidesScrollers = true

        guard let feld = rollbereich.documentView as? NSTextView else { return rollbereich }
        feld.delegate = context.coordinator
        feld.string = text
        feld.font = .preferredFont(forTextStyle: .body)
        feld.textColor = .labelColor
        feld.drawsBackground = false
        feld.allowsUndo = true
        feld.isRichText = false
        feld.usesFontPanel = false
        // Keine Ersetzungen — die Texte wandern in JSON und auf andere Geräte.
        feld.isAutomaticQuoteSubstitutionEnabled = false
        feld.isAutomaticDashSubstitutionEnabled = false
        feld.isAutomaticTextReplacementEnabled = false
        feld.isContinuousSpellCheckingEnabled = !namen
        if namen {
            feld.isAutomaticSpellingCorrectionEnabled = false
            feld.isGrammarCheckingEnabled = false
            feld.isAutomaticTextCompletionEnabled = false
            feld.inlinePredictionType = .no
        }
        feld.textContainerInset = NSSize(width: 0, height: 3)
        if let beschriftung { feld.setAccessibilityLabel(beschriftung) }
        return rollbereich
    }

    func updateNSView(_ rollbereich: NSScrollView, context: Context) {
        guard let feld = rollbereich.documentView as? NSTextView else { return }
        // Jede Zuweisung setzt die Schreibmarke ans Ende.
        if feld.string != text {
            // Was davor getippt war, gehört zum alten Text: ⌘Z legte sonst Stücke davon in den neuen, etwa verworfene Namen
            // (G110-28). Geleert wird nur der Verlauf dieses Felds, die übrigen Felder am Fenster behalten ihren.
            feld.breakUndoCoalescing()
            feld.string = text
            if let inhalt = feld.textStorage { feld.undoManager?.removeAllActions(withTarget: inhalt) }
        }
        if let beschriftung { feld.setAccessibilityLabel(beschriftung) }
    }

    func makeCoordinator() -> Koordinator { Koordinator(text: $text) }

    @MainActor
    final class Koordinator: NSObject, NSTextViewDelegate {
        private let text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ nachricht: Notification) {
            guard let feld = nachricht.object as? NSTextView else { return }
            text.wrappedValue = feld.string
        }
    }
}

/// Ein Knopf, der erst beim Überfahren erscheint — beim Tabben aber ebenso.
/// Ihn nur beim Überfahren zu bauen nähme ihn aus der Tabulatorreihenfolge.
struct Einblendknopf<Inhalt: View>: View {
    let sichtbar: Bool
    let handlung: () -> Void
    @ViewBuilder let inhalt: Inhalt

    @FocusState private var fokussiert: Bool

    var body: some View {
        Button(action: handlung) { inhalt }
            .buttonStyle(.plain)
            .focused($fokussiert)
            .opacity(sichtbar || fokussiert ? 1 : 0)
            // Einen durchsichtigen Knopf nimmt SwiftUI den Bedienungshilfen weg (gemessen am 29.12.2026, G110-34).
            .accessibilityHidden(false)
    }
}

/// Ein Eingabefeld in einer Tabellenzeile: eigene Fläche je Feld, Beschriftung
/// einmal als `Spaltenkopf` — im gruppierten `Form` stoßen sonst Wert und
/// nächste Beschriftung aneinander.
struct Tabellenfeld: View {
    let hinweis: String
    @Binding var text: String
    /// Von außen nicht zu beobachten: `.focused(…)` auf diese Ansicht erreicht
    /// das `TextField` darin nicht mehr.
    var beimVerlassen: (() -> Void)?
    /// Aus demselben Grund: ob die Schreibmarke im Feld steht.
    var schreibmarke: Binding<Bool>?

    @State private var ueberfahren = false
    @FocusState private var fokussiert: Bool
    /// Wie im `Datumsfeld`: Geht das Feld mit seiner Seite eines Blatts mit Leiste, gilt es als verlassen (R-BG5c-01,
    /// R-BG5d-01) — etwa ein umbenanntes Fach in ⌘K vor dem Wechsel auf „Klassen/Kurse“.
    @Environment(\.seitenwechsel) private var seitenwechsel
    @State private var wechselstand: Int?

    var body: some View {
        TextField(text: $text, prompt: Text(hinweis)) { Text(hinweis) }
            .textFieldStyle(.plain)
            .labelsHidden()
            .focused($fokussiert)
            .onChange(of: fokussiert) { _, hat in
                schreibmarke?.wrappedValue = hat
                if !hat { beimVerlassen?() }
            }
            .onAppear { wechselstand = seitenwechsel?.stand }
            .onDisappear { if let seitenwechsel, seitenwechsel.stand != wechselstand { beimVerlassen?() } }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .background(Systemfarben.feldflaeche, in: .rect(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(fokussiert ? Color.accentColor
                                             : Systemfarben.feldkante.opacity(ueberfahren ? 1 : 0.55),
                                  lineWidth: fokussiert ? 2 : 1)
            }
            .onHover { ueberfahren = $0 }
            .animation(.easeOut(duration: 0.12), value: ueberfahren)
    }
}

struct Spaltenkopf: View {
    let titel: String

    var body: some View {
        Text(titel)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
    }
}

struct Farbpunkt: View {
    let ton: Farbton
    var groesse: CGFloat = 10

    var body: some View {
        Circle()
            .fill(Kursfarben.farbe(ton))
            .frame(width: groesse, height: groesse)
    }
}

/// Der Durchgeführt-Haken als Knopf — **ein** Stand, **ein** Bild: gefüllter
/// grüner Kreis mit Häkchen bzw. leerer Kreis. Gemeinsam für die Tagesliste
/// und die Übernahme-Matrix; die AppKit-Fassung an der Kachel bleibt aus
/// Notwendigkeit eigenständig (`Kachelansicht`).
struct Hakenknopf: View {
    var aktiv: Bool
    var breite: CGFloat = 22
    var hilfe: String
    var kennzeichnung: String
    var wirken: () -> Void

    var body: some View {
        Button(action: wirken) {
            Image(systemName: aktiv ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(aktiv ? Color.green : Color.secondary)
                .frame(width: breite)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(hilfe)
        .accessibilityLabel(kennzeichnung)
        .accessibilityValue(aktiv ? "ja" : "nein")
        .accessibilityAddTraits(aktiv ? [.isSelected] : [])
    }
}

/// „dringlich“ in der Farbe des Kachelrahmens — als `Text`, damit es sich per
/// Interpolation einsetzen lässt. Gemeinsam für Tagesliste und Ausdruck.
enum Dringlichkeitsmarke {
    static var text: Text { Text("dringlich").foregroundStyle(Systemfarben.dringend) }
}

/// Die Korrektur: das Rot der Prüfung — der Bezug —, aber gestrichelt und
/// umrandet statt gefüllt — der Unterschied, der auch ohne Farbe trägt.
enum Korrekturmarke {
    static let wort = "Korrektur"
    static var text: Text { Text(wort).foregroundStyle(Systemfarben.pruefung) }
    /// Strich und Lücke des Rahmens, in Punkt.
    static let strichelung: [CGFloat] = [5, 3]
}

/// Die Vorbereitung (v93, E1074, E1078): im Stil der Korrektur — gestrichelt und umrandet —, im eigenen Blau.
/// Der Strich ist der der Korrektur (`Korrekturmarke.strichelung`).
enum Vorbereitungsmarke {
    static let wort = "Vorbereitung"
    static var text: Text { Text(wort).foregroundStyle(Systemfarben.vorbereitung) }
}

/// Eine Trennlinie an genau einer Kante. `Divider()` hilft in einer Überlagerung
/// nicht: Ohne Stapel-Zusammenhang zeichnet es waagerecht und mittig.
extension View {
    func trennlinie(_ kante: Edge) -> some View {
        overlay(alignment: kante == .top ? .top
                         : kante == .bottom ? .bottom
                         : kante == .leading ? .leading : .trailing) {
            if kante == .top || kante == .bottom {
                Systemfarben.trennlinie.frame(height: 1)
            } else {
                Systemfarben.trennlinie.frame(width: 1)
            }
        }
    }
}

// ── Sichere Bindung an ein Listenelement ──────────────────────────────────

extension Binding {
    /// Zugriff über die Kennung statt über die Stelle.
    ///
    /// `ForEach($liste)` reicht Bindungen durch, die über den Index greifen —
    /// nach dem Löschen einer Zeile greift ein nachmeldendes Textfeld hinter
    /// das Ende des Feldes und stürzt ab. Hier verfällt der Schreibversuch.
    subscript<Element: Identifiable & Sendable>(kennung id: Element.ID,
                                                letzterStand letzter: Element)
        -> Binding<Element> where Value == [Element], Element.ID: Sendable {
        Binding<Element>(
            get: { self.wrappedValue.first { $0.id == id } ?? letzter },
            set: { neu in
                guard let stelle = self.wrappedValue.firstIndex(where: { $0.id == id })
                else { return }
                self.wrappedValue[stelle] = neu
            })
    }
}

extension View {
    /// Das Feld übergibt seine Eingabe erst beim Verlassen. Solange `offen` gilt, weiß `Schreibende`, wie sie sich
    /// übernehmen lässt: Dann zählt sie mit, wenn ⌘Q oder ⎋ nach ungesicherten Änderungen fragt (A105-01, E2126, E2127).
    func offeneEingabe(_ offen: Bool, _ uebernehmen: @escaping @MainActor () -> Void) -> some View {
        modifier(OffeneEingabe(offen: offen, uebernehmen: uebernehmen))
    }
}

private struct OffeneEingabe: ViewModifier {
    let offen: Bool
    let uebernehmen: @MainActor () -> Void

    /// Der jüngste Abschluss: Ändert sich der Entwurf, während das Feld die Schreibmarke behält, griffe ein bei Beginn
    /// vorgemerkter auf den Stand von damals.
    @MainActor
    private final class Griff {
        let kennung = UUID()
        var uebernehmen: (@MainActor () -> Void)?
    }

    @State private var griff = Griff()

    func body(content: Content) -> some View {
        griff.uebernehmen = uebernehmen
        return content
            .onChange(of: offen) { _, jetzt in
                let griff = griff
                if jetzt {
                    Schreibende.vormerken(griff.kennung) { griff.uebernehmen?() }
                } else {
                    Schreibende.vormerken(griff.kennung, nil)
                }
            }
            .onDisappear { Schreibende.vormerken(griff.kennung, nil) }
    }
}

/// Beendet das Schreiben, sobald neben das Feld geklickt wird — in einem
/// `Form` gibt ein Textfeld die Schreibmarke von sich aus nicht her.
@MainActor
enum Schreibende {
    private static var beobachter: Any?
    /// In der Lücke nach einer Antwort schluckt die App den Klick — dann bleibt auch die Schreibmarke (Z-AU4c-17).
    static var gesperrt: @MainActor () -> Bool = { false }

    /// Eingaben, die ihr Feld erst beim Verlassen übergibt: solange getippt wird, wie sie sich übernehmen lassen
    /// (A105-01, E2126). ⌘Q und ⎋ nehmen dem Feld die Schreibmarke nicht, anders als ein Klick auf „Abbrechen“.
    private(set) static var ausstehend: [UUID: @MainActor () -> Void] = [:]
    /// In welchem Fenster getippt wurde, nach seiner Nummer. Sie bleibt je Fenster einmalig, auch wenn es zu ist.
    private static var herkunft: [UUID: Int] = [:]

    static func vormerken(_ feld: UUID, _ uebernehmen: (@MainActor () -> Void)?) {
        ausstehend[feld] = uebernehmen
        herkunft[feld] = uebernehmen == nil ? nil : NSApp?.keyWindow?.windowNumber
    }

    /// Ob in diesem Fenster etwas getippt und nicht übernommen ist. ⌘Z fragt danach: Was in einem geschlossenen Bogen stehen blieb,
    /// ist bis zum nächsten Blatt noch vorgemerkt, gehört aber keinem Feld mehr, das zu sehen ist (R-BU5N-01).
    static func offen(in fenster: NSWindow?) -> Bool {
        ausstehend.keys.contains { gehoert(herkunft[$0], zu: fenster?.windowNumber) }
    }

    /// Ohne bekannte Herkunft zählt die Eingabe überall.
    static func gehoert(_ herkunft: Int?, zu fenster: Int?) -> Bool { herkunft == nil || herkunft == fenster }

    /// Was getippt und noch nicht übernommen ist, gilt jetzt. Gerufen vor jedem Knopf, der ein Blatt übernimmt oder etwas
    /// anlegt (F105-01, E2158), denn ein Druck ohne Maus lässt dem Feld die Schreibmarke. Ebenso von den Blättern, die nach
    /// ungesicherten Änderungen fragen, unmittelbar davor, und bei ⎋ in den Blättern mit nur „Fertig“ (E2172). Die Einträge
    /// bleiben stehen: Behält ein Feld nach „Abbrechen“ die Schreibmarke, zählt auch, was danach getippt wird. Ausgetragen
    /// wird, wenn das Feld verlassen ist oder geht. Nach ⎋ und „Verwerfen“ geht es erst mit dem nächsten Blatt, so lange hält
    /// SwiftUI den Inhalt (gemessen am 14.12.2026). Übernimmt das Feld dann, geht der Wert in den Zustand des geschlossenen
    /// Blatts und bleibt ohne Folge. Nur wo das Feld unmittelbar an die Planung gebunden ist (Ferien, Prüfungen, ⌘K), gälte er
    /// still beim Abbau. Dort schließen ⎋ (R106-01, E2172), ⌘Q und der Sprung ins Raster (RR106-01, E2176) darum zuerst ab. Ein
    /// zweiter Aufruf übernimmt nichts mehr. Seit 2.9.11 auch vor Handlungen, die mit dem Stand arbeiten oder die Ansicht mit dem
    /// Feld abbauen (F106-01, F106-02; E2189): im Sitzplan-Editor „Drucken …“, „Als PDF sichern …“, „Abbrechen“, „Namen neu
    /// eingeben …“ und „Sitzplan entfernen“ (R107-04), im Blatt „Lernende“ die Umschalter „Zeigen“ und „Teil“ und „Für diese
    /// Person entfernen“. Seit 2.9.12 meldet sich auch der Titel einer Kachel im Raster an (VK1, E2212), also ein Feld
    /// außerhalb der Blätter. Darum schließen seither auch ab: das Beenden auf beiden Wegen (`beenden()` immer,
    /// `beendenErlauben()`), Drucken und Sichern (E2220), das Schieben in der Zelle (E2223) und die beiden Kontextmenüs des
    /// Rasters (E2226).
    static func abschliessen() {
        for uebernehmen in ausstehend.values { uebernehmen() }
    }

    static func beobachten() {
        guard beobachter == nil else { return }
        beobachter = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { ereignis in
            MainActor.assumeIsolated { pruefen(ereignis) }
            return ereignis
        }
    }

    private static func pruefen(_ ereignis: NSEvent) {
        guard !gesperrt(), let fenster = ereignis.window,
              let editor = fenster.firstResponder as? NSTextView,
              let inhalt = fenster.contentView else { return }
        // Der Feldeditor gehört dem Feld, das ihn gerade ausleiht.
        let feld = (editor.delegate as? NSView) ?? editor
        let rahmen = feld.convert(feld.bounds, to: inhalt).insetBy(dx: -3, dy: -3)
        guard !rahmen.contains(inhalt.convert(ereignis.locationInWindow, from: nil)) else { return }
        fenster.makeFirstResponder(nil)
    }
}

import Foundation
import Testing
@testable import Unterrichtsplanung

// Eine Eingabe im Feld gilt vor jeder Handlung, die sie sonst überginge. Gesichert ist das an jeder Handlung einzeln
// (`Schreibende.abschliessen()`), nicht an einem gemeinsamen Ort (E2211). Das trägt nur, solange die Liste der Wege
// vollständig ist. Diese beiden Prüfungen halten die Zahlen der Liste fest: Kommt
// ein Bedienelement oder ein Textfeld dazu, sind sie rot und nennen Datei und Art, bis es in der Liste eingeordnet und die
// Zahl hier nachgezogen ist. Dass die Einordnung stimmt, beweisen sie nicht; das zeigt nur ein Messfall
// (`--uebergangstest eingabemessung`).

@Suite("Eingabe im Feld: Jedes Bedienelement und jedes Textfeld der Oberfläche ist eingeordnet (v108, E2211)")
struct EingabeInventarPruefungen {

    // ── Zählung ────────────────────────────────────────────────

    /// Die drei gesperrten Dateien. Sie tragen keine Oberfläche, diese Zählung liest sie nicht (D108-20).
    private static let ausgenommen: Set<String> = ["Tresor.swift", "Uebergang.swift", "Planungsspeicher+Verschluesselung.swift"]

    private static let arten: [(name: String, muster: String)] = [
        ("Knopf", #"\b(Button|Knopf|Blattknopf|Symbolknopf)\s*(\(|\{)"#),
        ("Schalter", #"\bToggle\s*(\(|\{)"#),
        ("Umschalter", #"\bPicker\s*(\(|\{)"#),
        ("Menü", #"\bMenu\s*(\(|\{)"#),
        ("Tastenkürzel", #"\.keyboardShortcut\("#),
        ("Regler", #"\b(Stepper|Slider|DatePicker|ColorPicker)\s*(\(|\{)"#),
        ("Kontextmenü", #"\.contextMenu\s*(\(|\{)"#),
        ("Tastenbefehl", #"\.(onSubmit|onExitCommand|onDeleteCommand|onMoveCommand|onKeyPress|onCommand)\s*(\(|\{)"#),
    ]

    /// Jede Stelle, an der ein Textfeld entsteht: SwiftUI, AppKit und die eigenen Bausteine. Beschriftungen
    /// (`NSTextField(labelWithString:)`) sind keine Felder.
    private static let textfeld = #"\b(TextField|TextEditor|SecureField|NSTextField|NSSecureTextField|NSSearchField|Tabellenfeld"#
        + #"|Datumsfeld|Suchfeld|Wochenzahlfeld|Textfeld)\((?!labelWithString|wrappingLabelWithString)|\.searchable\("#

    private static var quellordner: URL {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung", directoryHint: .isDirectory)
    }

    /// Jede Swift-Datei der App mit ihrem Quelltext ohne Kommentare, nach Pfad ab dem Quellordner.
    private static func quelltexte() throws -> [String: String] {
        let wurzel = quellordner.standardizedFileURL.path + "/"
        var texte: [String: String] = [:]
        let gang = try #require(FileManager.default.enumerator(at: quellordner, includingPropertiesForKeys: nil))
        for case let datei as URL in gang where datei.pathExtension == "swift" && !ausgenommen.contains(datei.lastPathComponent) {
            let pfad = String(datei.standardizedFileURL.path.dropFirst(wurzel.count))
            texte[pfad] = HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
        }
        return texte
    }

    private static func zahl(_ muster: String, in text: String) throws -> Int {
        try NSRegularExpression(pattern: muster).numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    // ── Bedienelemente je Datei ────────────────────────────────

    /// Knöpfe, Schalter, Umschalter, Menüs, Tastenkürzel, Regler, Kontextmenüs, Tastenbefehle — in dieser Reihenfolge.
    /// Stand 2.9.12.
    private static let bedienelemente: [String: [Int]] = [
        "App/Befehle.swift": [38, 0, 1, 0, 27, 0, 0, 0],
        "Gestaltung/Bausteine.swift": [2, 0, 0, 0, 0, 0, 0, 0],
        "Gestaltung/Dialograhmen.swift": [9, 0, 0, 0, 0, 1, 0, 4],
        "Gestaltung/Seitenleistenrahmen.swift": [2, 0, 0, 0, 2, 0, 0, 1],
        "Oberflaeche/Dialoge/AdressatenBogen.swift": [4, 1, 0, 0, 2, 0, 0, 0],
        "Oberflaeche/Dialoge/AnliegenAnsicht.swift": [29, 9, 7, 5, 6, 0, 0, 8],
        "Oberflaeche/Dialoge/ArchivAnsicht.swift": [6, 0, 2, 0, 0, 0, 0, 0],
        "Oberflaeche/Dialoge/ErsteinrichtungDialog.swift": [13, 0, 0, 0, 12, 0, 0, 0],
        "Oberflaeche/Dialoge/FerienDialog.swift": [2, 0, 0, 0, 1, 0, 0, 0],
        "Oberflaeche/Dialoge/HeuteDialog.swift": [2, 0, 0, 0, 1, 0, 0, 0],
        "Oberflaeche/Dialoge/ImportBogen.swift": [5, 2, 4, 0, 3, 0, 0, 0],
        "Oberflaeche/Dialoge/KlassenDialog.swift": [27, 0, 0, 5, 1, 0, 0, 1],
        "Oberflaeche/Dialoge/LernendenDialog.swift": [29, 4, 2, 6, 8, 0, 0, 6],
        "Oberflaeche/Dialoge/MaterialDialog.swift": [9, 0, 0, 0, 5, 0, 0, 0],
        "Oberflaeche/Dialoge/NachwahlDialog.swift": [2, 0, 0, 0, 1, 0, 0, 0],
        "Oberflaeche/Dialoge/NeuePlanungDialog.swift": [7, 2, 0, 0, 2, 1, 0, 0],
        "Oberflaeche/Dialoge/PruefungsDialog.swift": [3, 2, 0, 1, 1, 0, 0, 0],
        "Oberflaeche/Dialoge/RueckmeldungslisteBogen.swift": [5, 1, 1, 0, 2, 0, 0, 0],
        "Oberflaeche/Dialoge/RueckwegDialog.swift": [1, 0, 0, 0, 1, 0, 0, 0],
        "Oberflaeche/Dialoge/SchuljahrOeffnenDialog.swift": [3, 1, 0, 0, 2, 0, 0, 0],
        "Oberflaeche/Dialoge/SitzplanDialog.swift": [19, 0, 0, 0, 6, 0, 0, 0],
        "Oberflaeche/Dialoge/StundenplanAnsicht.swift": [11, 0, 7, 3, 4, 0, 1, 1],
        "Oberflaeche/Dialoge/UpdateDialog.swift": [5, 0, 0, 0, 4, 0, 0, 0],
        "Oberflaeche/Dialoge/VerschluesselungDialog.swift": [15, 2, 0, 0, 9, 0, 0, 2],
        "Oberflaeche/Dialoge/Verschluesselungsschritte.swift": [2, 2, 0, 0, 0, 0, 0, 0],
        "Oberflaeche/Dialoge/VorhabenDialog.swift": [19, 8, 2, 0, 2, 0, 0, 0],
        "Oberflaeche/Dialoge/WeitereDialoge.swift": [15, 3, 0, 0, 4, 1, 0, 0],
        "Oberflaeche/Dialoge/ZuordnungsBogen.swift": [4, 2, 0, 1, 2, 0, 0, 0],
        "Oberflaeche/Hauptansicht.swift": [19, 0, 0, 0, 0, 1, 0, 0],
        "Oberflaeche/Raster.swift": [19, 0, 0, 1, 0, 0, 4, 0],
        "Oberflaeche/Tour.swift": [5, 0, 0, 0, 4, 0, 0, 0],
    ]

    @Test("Kommt ein Knopf, Schalter, Umschalter, Menü oder Tastenkürzel dazu, nennt die Prüfung Datei und Art")
    func bedienelementeJeDatei() throws {
        let texte = try Self.quelltexte()
        #expect(texte.count > 100, "der Gang durch den Quellordner findet die Dateien der App")
        for (pfad, text) in texte.sorted(by: { $0.key < $1.key }) {
            let erwartet = Self.bedienelemente[pfad] ?? Array(repeating: 0, count: Self.arten.count)
            for (stelle, art) in Self.arten.enumerated() {
                let gefunden = try Self.zahl(art.muster, in: text)
                #expect(gefunden == erwartet[stelle],
                        "\(pfad): \(art.name) \(gefunden) statt \(erwartet[stelle]). Jeden neuen Weg einordnen (was geschieht mit einer Eingabe im Feld?), dann die Zahl hier nachziehen")
            }
        }
        for pfad in Self.bedienelemente.keys.sorted() {
            #expect(texte[pfad] != nil, "\(pfad): steht in der Tabelle, fehlt im Quellordner")
        }
    }

    // ── Bedienelemente außerhalb von SwiftUI (R108-08) ─────────

    /// AppKit und die eigenen Bausteine. Am Raster und auf der Fläche des Sitzplans entstehen die Wege so: Die Zählung oben
    /// sähe dort keinen neuen Menüeintrag. Gezählt wird jedes `addItem` (Trenner ausgenommen), jeder `NSButton`, jede Stelle,
    /// die Tasten deutet, jeder Eingang eines Kontextmenüs und jede Verwendung eines eigenen Knopfs oder Schalters. Eine neue
    /// Taste in einer bestehenden `keyDown`-Verzweigung sieht die Zählung nicht.
    private static let weitereArten: [(name: String, muster: String)] = [
        ("Menüeintrag (AppKit)", #"\.addItem\((?!\s*(NSMenuItem)?\.separator\(\))"#),
        ("Knopf (AppKit)", #"\bNSButton\s*\("#),
        ("Tastenweg (AppKit)", #"override func (keyDown|performKeyEquivalent)\(|doCommandBy"#),
        ("Eingang eines Kontextmenüs (AppKit)", #"override func (menu\(for|accessibilityPerformShowMenu\(|rightMouseDown\()"#),
        ("eigener Baustein", #"\b(Papierkorbknopf|Hakenknopf|Einblendknopf|Farbwahlknopf|Darstellungsschalter|LerngruppenWahl|Materialtagknopf)\s*(\(|\{)"#),
    ]

    /// Die eigenen Knöpfe und Schalter, die als Ansicht gebaut sind. Jede Verwendung zählt oben als „eigener Baustein“.
    private static let bausteine: Set<String> = ["Papierkorbknopf", "Hakenknopf", "Einblendknopf", "Farbwahlknopf",
                                                  "Darstellungsschalter", "LerngruppenWahl", "Materialtagknopf"]

    /// Menüeinträge, Knöpfe, Tastenwege, Eingänge eines Kontextmenüs (alle AppKit), eigene Bausteine — in dieser Reihenfolge.
    /// Stand 2.9.12.
    private static let weitere: [String: [Int]] = [
        "Dienste/Sitzplandruck.swift": [0, 1, 0, 0, 0],
        "Oberflaeche/Dialoge/AnliegenAnsicht.swift": [1, 0, 0, 0, 0],
        "Oberflaeche/Dialoge/FerienDialog.swift": [0, 0, 0, 0, 1],
        "Oberflaeche/Dialoge/HeuteDialog.swift": [0, 0, 0, 0, 1],
        "Oberflaeche/Dialoge/KlassenDialog.swift": [0, 0, 0, 0, 2],
        "Oberflaeche/Dialoge/MaterialDialog.swift": [0, 0, 0, 0, 1],
        "Oberflaeche/Dialoge/NeuePlanungDialog.swift": [0, 0, 0, 0, 3],
        "Oberflaeche/Dialoge/PruefungsDialog.swift": [0, 0, 0, 0, 1],
        "Oberflaeche/Dialoge/SchuljahrOeffnenDialog.swift": [0, 0, 0, 0, 2],
        "Oberflaeche/Hauptansicht.swift": [0, 0, 0, 0, 1],
        "Oberflaeche/Raster.swift": [0, 0, 0, 0, 2],
        "Oberflaeche/Sitzplanflaeche.swift": [5, 0, 2, 1, 0],
        "Raster/Kachelansicht.swift": [0, 3, 2, 1, 0],
        "Raster/Rasteransicht.swift": [18, 0, 0, 0, 0],
        "Raster/Zellenansicht.swift": [0, 2, 0, 2, 0],
    ]

    @Test("Kommt in AppKit ein Menüeintrag, Knopf oder Tastenweg dazu oder eine Verwendung eines eigenen Bausteins, nennt die Prüfung Datei und Art (R108-08)")
    func weitereBedienelementeJeDatei() throws {
        let texte = try Self.quelltexte()
        for (pfad, text) in texte.sorted(by: { $0.key < $1.key }) {
            let erwartet = Self.weitere[pfad] ?? Array(repeating: 0, count: Self.weitereArten.count)
            for (stelle, art) in Self.weitereArten.enumerated() {
                let gefunden = try Self.zahl(art.muster, in: text)
                #expect(gefunden == erwartet[stelle],
                        "\(pfad): \(art.name) \(gefunden) statt \(erwartet[stelle]). Jeden neuen Weg einordnen (was geschieht mit einer Eingabe im Feld?), dann die Zahl hier nachziehen")
            }
        }
        for pfad in Self.weitere.keys.sorted() {
            #expect(texte[pfad] != nil, "\(pfad): steht in der Tabelle, fehlt im Quellordner")
        }
    }

    @Test("Ein neuer eigener Knopf oder Schalter, als Ansicht gebaut, fällt auf, bis die Zählung seine Verwendungen führt (R108-08)")
    func bausteineSindBekannt() throws {
        let muster = try NSRegularExpression(pattern: #"struct (\w*(?:[Kk]nopf|[Ss]chalter|Wahl)\w*)\s*(?:<[^>]*>)?\s*:\s*View"#)
        var gefunden: Set<String> = []
        for (pfad, text) in try Self.quelltexte() {
            for treffer in muster.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let name = String(text[try #require(Range(treffer.range(at: 1), in: text))])
                gefunden.insert(name)
                #expect(Self.bausteine.contains(name), "\(pfad): „\(name)“ ist ein eigener Baustein, den die Zählung nicht führt")
            }
        }
        #expect(gefunden == Self.bausteine, "die geführten Bausteine gibt es — nicht gefunden: \(Self.bausteine.subtracting(gefunden).sorted())")
    }

    // ── Textfelder mit ihrer Art ───────────────────────────────

    /// Was ein Feld mit einer Eingabe tut, die noch nicht bestätigt ist.
    enum Art: String {
        /// Übergibt beim Verlassen und hält die Eingabe bis dahin zurück. Nur diese Felder brauchen einen Weg, auf dem
        /// eine Handlung ohne Maus zuerst abschließt: das Verzeichnis von `Schreibende` oder einen eigenen.
        case verlassen = "übergibt beim Verlassen"
        /// Schreibt 300 ms nach der letzten Taste und beim Verlassen (`Entpreller`).
        case entprellt
        /// Jede Taste steht im Entwurf oder im Zustand des Blatts.
        case sofort
        /// Gehört zu einem Bogen oder einer Zeile „Neu …“ und gilt erst mit deren Knopf.
        case formular = "Formular"
        /// Kein Inhalt der Planung: Suche, Passphrase, Kennwort.
        case keinInhalt = "kein Inhalt der Planung"
        /// Die Stelle, an der ein eigener Baustein sein Feld baut. Die Art steht an jeder Verwendung.
        case baustein = "Baustein"
    }

    /// Jede Stelle, an der ein Textfeld entsteht, je Datei nach Art. Stand 3.0.0: 88 Stellen in 22 Dateien.
    private static let textfelder: [String: [Art: Int]] = [
        "Dienste/Sitzplandruck.swift": [.keinInhalt: 2],
        "Gestaltung/Bausteine.swift": [.baustein: 1],
        "Gestaltung/Dialograhmen.swift": [.baustein: 1],
        "Oberflaeche/Dialoge/AnliegenAnsicht.swift": [.verlassen: 16, .formular: 7],
        "Oberflaeche/Dialoge/FerienDialog.swift": [.entprellt: 1, .verlassen: 2],
        "Oberflaeche/Dialoge/ImportBogen.swift": [.formular: 1],
        "Oberflaeche/Dialoge/KlassenDialog.swift": [.entprellt: 2, .verlassen: 1],
        "Oberflaeche/Dialoge/LernendenDialog.swift": [.verlassen: 3, .formular: 3, .keinInhalt: 2, .baustein: 1],
        "Oberflaeche/Dialoge/MaterialDialog.swift": [.keinInhalt: 1],
        "Oberflaeche/Dialoge/NeuePlanungDialog.swift": [.formular: 2, .verlassen: 2, .sofort: 1, .baustein: 1],
        "Oberflaeche/Dialoge/PruefungsDialog.swift": [.entprellt: 1, .verlassen: 2],
        "Oberflaeche/Dialoge/RueckmeldungslisteBogen.swift": [.keinInhalt: 2],
        "Oberflaeche/Dialoge/SitzplanDialog.swift": [.formular: 1],
        "Oberflaeche/Dialoge/StundenplanAnsicht.swift": [.verlassen: 3, .formular: 2],
        "Oberflaeche/Dialoge/VerschluesselungDialog.swift": [.keinInhalt: 5],
        "Oberflaeche/Dialoge/Verschluesselungsschritte.swift": [.keinInhalt: 3],
        "Oberflaeche/Dialoge/VorhabenDialog.swift": [.sofort: 8, .verlassen: 2, .keinInhalt: 1],
        "Oberflaeche/Dialoge/WeitereDialoge.swift": [.formular: 1, .verlassen: 2, .sofort: 1],
        "Oberflaeche/Dialoge/ZuordnungsBogen.swift": [.sofort: 1],
        "Oberflaeche/Hauptansicht.swift": [.keinInhalt: 1],
        "Oberflaeche/Sitzplanflaeche.swift": [.verlassen: 1],
        "Raster/Kachelansicht.swift": [.verlassen: 1],
    ]

    @Test("Kommt ein Textfeld dazu, nennt die Prüfung die Datei, bis das Feld mit seiner Art eingeordnet ist")
    func textfelderMitArt() throws {
        let texte = try Self.quelltexte()
        var summe = 0
        for (pfad, text) in texte.sorted(by: { $0.key < $1.key }) {
            let gefunden = try Self.zahl(Self.textfeld, in: text)
            let eingeordnet = Self.textfelder[pfad, default: [:]]
            let erwartet = eingeordnet.values.reduce(0, +)
            summe += gefunden
            let arten = eingeordnet.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.value) × \($0.key.rawValue)" }
            #expect(gefunden == erwartet,
                    "\(pfad): \(gefunden) Textfelder, eingeordnet sind \(erwartet) (\(arten.joined(separator: ", "))). Das neue Feld mit seiner Art hier führen; übergibt es erst beim Verlassen, braucht es die Anmeldung bei `Schreibende` und einen Messfall")
        }
        for pfad in Self.textfelder.keys.sorted() {
            #expect(texte[pfad] != nil, "\(pfad): steht in der Tabelle, fehlt im Quellordner")
        }
        #expect(summe == 88, "88 Stellen — gefunden \(summe)")
    }

    // Geprüft je Datei, nicht je Feld (R108-09): Die Datei muss einen der Wege kennen. Ob jedes ihrer Felder ihn nimmt, zeigt
    // nur ein Messfall.
    @Test("Jede Datei mit einem Feld, das beim Verlassen übergibt, kennt einen Weg, auf dem es vorher gilt: das Verzeichnis von `Schreibende` oder den eigenen der Personenleiste")
    func zurueckhaltendeFelderHabenEinenWeg() throws {
        let texte = try Self.quelltexte()
        for (pfad, arten) in Self.textfelder.sorted(by: { $0.key < $1.key }) where arten[.verlassen] != nil {
            let text = try #require(texte[pfad], "\(pfad) gefunden")
            // Das Datumsfeld meldet sich in seinem Baustein an (`Dialograhmen.swift`), die Leisten und der Fachname über
            // `offeneEingabe`, Kachel und Tisch über `vormerken`. Die drei Namen der Personenleiste gehen ihren eigenen,
            // gemessenen Weg (`ausstehendeUebernehmen`, VN1, VN2).
            let weg = text.contains("Datumsfeld(") || text.contains(".offeneEingabe(") || text.contains("Schreibende.vormerken(")
                || text.contains("ausstehendeUebernehmen()")
            #expect(weg, "\(pfad): ein Feld übergibt beim Verlassen, die Datei kennt aber keinen Weg, auf dem es vorher gilt")
        }
        let rahmen = try #require(texte["Gestaltung/Dialograhmen.swift"])
        #expect(rahmen.contains(".offeneEingabe("), "das Datumsfeld meldet sich in seinem Baustein an")
    }
}

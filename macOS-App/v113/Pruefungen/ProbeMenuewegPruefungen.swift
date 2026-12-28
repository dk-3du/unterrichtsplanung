// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

/// Die Probe an SwiftUI-Auswahlfeldern und -Menüs (K2, E1019): Unter macOS 27 haben sie keine eigene AppKit-Ansicht, und die
/// Lernendenprobe bedient sie wie von Hand — ein Klick an ihren Platz neben einer AppKit-Ansicht (`menueAmPunkt`). Am
/// Quelltext, dass jede Stelle diesen Weg hat; ob er trägt, zeigt die Probe am Fenster, unter macOS 27 in der VM-Runde.
@Suite("Probe: SwiftUI-Menüs wie von Hand (K2)")
struct ProbeMenuewegPruefungen {
    /// Der Quelltext der Probe ohne Kommentare — gezählt wird im Code (R8d-08, U3-05).
    static func probe() throws -> String {
        HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("App/Lernendenprobe.swift"))
    }

    @Test("K2: Auswahlfeld der Mitteilungen, „Lerngruppen“, „Stand für …“ und die Schuljahreswahl gehen wie von Hand")
    func stellen() throws {
        let text = try Self.probe()
        func zahl(_ s: String) -> Int { text.components(separatedBy: s).count - 1 }
        // Auswahlfeld: gezeigt nach dem Anlegen, nach dem Wechsel der Lerngruppe, Schritt „Auswahlfeld“ (gefunden, gewählt,
        // gelesen) und Tag des Rücklaufs (gewählt, gelesen). Der Wechsel mit Fokus im Titel entfällt seit v96: unter der
        // Tabelle steht kein Titelfeld mehr (E1175, Z-BC2N-01).
        #expect(zahl("Menueanker.auswahlfeld(") == 7, "das Auswahlfeld an sieben Stellen wie von Hand")
        #expect(zahl("Menueanker.lerngruppen(") == 1, "„Lerngruppen“ → „Umziehen nach“ wie von Hand")
        #expect(zahl("Menueanker.standFuer(") == 1, "„Stand für …“ wie von Hand")
        #expect(text.contains("let menue = await menueAmPunkt(blatt3, punkte,"), "die Schuljahreswahl über denselben Helfer")
        let roh = try HuelltabellePruefungen.quelle("App/Lernendenprobe.swift")
        for alt in ["bedient es nicht", "bedient sie nicht", "bedient die Probe nicht", "sieht die Hand"] {
            #expect(!roh.contains(alt), "keine Stelle mehr, an der die Probe ein Menü der Hand lässt: „\(alt)“")
        }
    }

    @Test("W3-09: Jede Suche der Probe nach einem NSPopUpButton hat ihren Weg wie von Hand — eine neue fällt hier auf")
    func popUpSuchen() throws {
        // Einen NSPopUpButton baut SwiftUI nur unter macOS 26. Die sechs Suchen: das Auswahlfeld der Mitteilungen nach dem
        // Anlegen und mit genau den Einträgen (Wechsel der Lerngruppe), im Schritt „Auswahlfeld“ und beim Tag des Rücklaufs;
        // die Schuljahreswahl beim Öffnen und im Vorjahr. Kommt eine Suche dazu, braucht sie den Weg über `menueAmPunkt`,
        // am Mac in einer Kopie erprobt, in der `suchen` keinen NSPopUpButton findet — erst dann die Zahl hier anpassen.
        let text = try Self.probe()
        #expect(text.components(separatedBy: "NSPopUpButton.self").count - 1 == 6)
    }

    @Test("E2360: In `App/` sucht nur die Lernendenprobe einen NSPopUpButton — die anderen Prüfstände gehen einen Weg für macOS 26 und 27")
    func keineSucheInAnderenProben() throws {
        let ordner = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/App", directoryHint: .isDirectory)
        let gang = try #require(FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil))
        var gelesen: Set<String> = []
        for case let datei as URL in gang where datei.pathExtension == "swift" && datei.lastPathComponent != "Lernendenprobe.swift" {
            gelesen.insert(datei.lastPathComponent)
            let text = HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
            #expect(!text.contains("NSPopUpButton"), "\(datei.lastPathComponent) sucht einen NSPopUpButton, den es unter macOS 27 nicht gibt")
        }
        #expect(gelesen.isSuperset(of: ["Widerrufprobe.swift", "Dialogprobe.swift", "Eingabemessung.swift"]), "die Prüfstände gefunden")
    }

    @Test("E2361: Beide Aufrufe, mit denen ein Zug beginnt, stehen in der Umschaltung der Probe — unter macOS 27 zöge sie sonst wirklich")
    func beideAufrufeZumZiehen() throws {
        // Ab macOS 27 beginnt SwiftUI einen Zug mit der Geste statt mit dem Ereignis (gemessen in 27.3.1). Der zweite Aufruf der
        // Umschaltung gibt beide wieder frei. Gezählt wird am Quelltext, die Reihenfolge zeigt der Lauf am Fenster.
        let text = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("App/Widerrufprobe.swift"))
        func zahl(_ s: String) -> Int { text.components(separatedBy: s).count - 1 }
        for aufruf in ["with:event:source:", "items:gesture:source:"] {
            #expect(zahl("tauschen(#selector(NSView.beginDraggingSession(\(aufruf))), #selector(NSView.zugFesthalten(\(aufruf))))") == 1,
                    "abgefangen: \(aufruf)")
        }
        #expect(zahl("Zugmitschrift.umschalten()") == 2, "zweimal umgeschaltet: abfangen und wieder freigeben")
    }
}

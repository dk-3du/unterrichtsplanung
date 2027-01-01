// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

/// Wie oft ein Abschluss lief.
@MainActor
private final class Zaehler {
    var wert = 0
}

/// Die Fläche des Sitzplans in einem Fenster, das nicht erscheint, mit der Tastatur in ihr — und was sie meldet.
@MainActor
private final class Flaechenprobe {
    let ansicht: Sitzplanansicht
    let fenster: NSWindow
    private(set) var schritte: [Sitzplanhandgriff] = []
    private(set) var gemeldet: [Sitzplan] = []

    init(_ plan: Sitzplan) {
        ansicht = Sitzplanansicht(plan: plan, ton: Farbwelt.ton(0))
        fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        fenster.isReleasedWhenClosed = false
        fenster.contentView = ansicht
        ansicht.beiAenderung = { [weak self] neu, handgriff in
            self?.gemeldet.append(neu)
            self?.schritte.append(handgriff)
        }
        fenster.makeFirstResponder(ansicht)
    }

    /// Wie „Bearbeiten → Löschen“: an den, der die Tastatur hat, von dort die Verantwortungskette hinauf. Ob ihn jemand annahm.
    func loeschen() -> Bool { fenster.firstResponder?.tryToPerform(#selector(NSText.delete(_:)), with: nil) ?? false }

    func ruecktaste() {
        guard let ereignis = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                              characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 51) else { return }
        ansicht.keyDown(with: ereignis)
    }
}

// ── Der Sitzplan ──────────────────────────────────────────────────────────
// Namensliste, Anordnung, Bewegen, Datei, Dienst — und der Behälter in den
// Übergängen des Schutzes: dieselbe Rücknahme wie die Lesezeichen.

@Suite("Sitzplan: Namen, Anordnung, Bewegen, Datei, Behälter, Übergänge")
@MainActor
struct SitzplanPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private let passphrase = "Ein Satz, den man behält"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "sitzplan-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func aufraeumen(_ orte: URL...) {
        for ort in orte { try? FileManager.default.removeItem(at: ort) }
    }

    @Test("Lässt sich ein übernommener Sitzplan nicht sichern, nennt der Folgesatz den Sitzplan, nicht „Er“ — im ganzen Wortlaut (I3, E1754)")
    func nichtGesichertImGanzenWortlaut() {
        // Der Hinweis zu Klartext-Sitzplänen besteht aus zwei Sätzen; „Er“ bezöge sich danach auf „die App“.
        #expect(SitzplanDialog.nichtGesichert(Sitzplandienst.unbestaetigtHinweis)
                == "Der Sitzplan ließ sich nicht sichern: Die Sitzpläne liegen im Klartext neben der versiegelten Planung und "
                + "sind noch nicht übernommen. Beim nächsten Start fragt die App erneut. Der Sitzplan bleibt in dieser "
                + "Sitzung erhalten.")
        #expect(SitzplanDialog.nichtGesichert("kein lesbares JSON")
                == "Der Sitzplan ließ sich nicht sichern (kein lesbares JSON). Der Sitzplan bleibt in dieser Sitzung erhalten.")
    }

    private func namen(_ anzahl: Int) -> [String] {
        (0..<anzahl).map { "Name \($0 + 1)" }
    }

    private func plan(_ anzahl: Int = 10, klasse: String = "k-eins") -> Sitzplan {
        Sitzplan.anordnen(klasseId: klasse, namen: namen(anzahl))
    }

    private func tresor() throws -> Tresor {
        let t = Tresor.neu()
        try t.passphraseSetzen(passphrase, runden: Tresor.rundenMindestens)
        return t
    }

    private func planung() throws -> Planung {
        var p = Planung.leer(titel: "Sitzplan", start: try #require(Tag(iso: "2026-08-03")), wochen: 4,
                             basis: "", klassen: Standardkurse.aufbauen([("7a", "Mathematik"), ("K9", "Chemie")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1, titel: "Brüche",
                                text: "", erledigt: false, materialien: [], links: [])]
        return p
    }

    /// Ein Speicher mit eigener Ablage, die Planung im Klartext.
    private func speicher(ablage: URL) throws -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = try planung()
        return s
    }

    private func kopf(_ url: URL) throws -> Behaelterkopf {
        try Tresor.kopfLesen(try Data(contentsOf: url))
    }

    /// Der Übergang am Dienst, wie der Übergabestand ihn ausführt: den Inhalt
    /// liefern, hinlegen (oder entfernen), umschalten.
    private func umstellen(_ dienst: Sitzplandienst, _ ablage: Ablage, auf t: Tresor?) throws {
        if let daten = try dienst.inhalt(unter: t) {
            try ablage.sitzplaeneSchreiben(daten)
        } else {
            ablage.sitzplaeneEntfernen()
        }
        dienst.umschalten(auf: t)
    }

    // ── Die Namensliste ───────────────────────────────────────────────────

    @Test("Namensliste: leere Zeilen und Windows-Enden übergangen, Doppelte erlaubt, Steuerzeichen weg")
    func namensliste() {
        let liste = Sitzplan.namenLesen("Anna Berg\r\n\r\n  Max  \nMax\n\t\nBe\u{07}n\n")
        #expect(liste.namen == ["Anna Berg", "Max", "Max", "Ben"])
        #expect(liste.fehler.isEmpty)
        #expect(Sitzplan.namenLesen("   \n\n").namen.isEmpty)
    }

    @Test("Namensliste: Ein Name mit 101 Zeichen wird benannt, nicht gekürzt — eine Grenze der Zeilen gibt es nicht mehr (E979)")
    func namenslisteGrenzen() {
        let lang = String(repeating: "x", count: Kennwerte.maxSitzplatzname + 1)
        let text = (namen(41) + ["Noch einer", lang]).joined(separator: "\n")
        let liste = Sitzplan.namenLesen(text)
        #expect(liste.namen.count == 42)
        #expect(liste.fehler.count == 1)
        #expect(liste.fehler.first?.nummer == 43 && liste.fehler.first?.grund.contains("100") == true)
        let genau = String(repeating: "y", count: Kennwerte.maxSitzplatzname)
        #expect(Sitzplan.namenLesen(genau).namen == [genau], "genau 100 Zeichen gehen durch")
    }

    // ── Die Anordnung ─────────────────────────────────────────────────────

    @Test("Anordnung: Reihen zu acht von der Tafel weg, die fünfte ab dem 33. Namen, alles in der Fläche, nichts überlappt")
    func anordnung() {
        for anzahl in [1, 8, 9, 24, 32, 33, 35, 40] {
            let p = plan(anzahl)
            #expect(p.tische.count == anzahl)
            #expect(p.tische.map(\.name) == namen(anzahl), "Reihenfolge der Namen")
            let reihen = Set(p.tische.map(\.y))
            #expect(reihen.count == (anzahl + 7) / 8, "\(anzahl) Namen → \(reihen.count) Reihen")
            #expect(p.tische[0].x == Sitzplanmasse.reihenanfang && p.tische[0].y == Sitzplanmasse.ersteReihe,
                    "der erste Tisch steht vorn an der Tafel, ein Platz vom Rand frei")
            if anzahl > 8 {
                #expect(p.tische[8].y == Sitzplanmasse.ersteReihe - Sitzplanmasse.reihenschritt
                        && p.tische[8].x == Sitzplanmasse.reihenanfang, "die neunte Zeile beginnt die zweite Reihe dahinter")
                #expect(p.tische[7].x + Sitzplanmasse.spaltenschritt == Sitzplanmasse.platz(9),
                        "rechts vom achten Tisch bleibt der zehnte Platz frei")
            }
            for tisch in p.tische {
                #expect(Sitzplanmasse.tischbereich.contains(tisch.rahmen), "\(tisch.name) in der Fläche")
                #expect(tisch.rahmen.maxY <= Sitzplanmasse.tafel.minY, "\(tisch.name) über der Tafel")
            }
            for a in p.tische {
                for b in p.tische where a.id != b.id {
                    #expect(!a.rahmen.intersects(b.rahmen), "\(a.name) und \(b.name) überlappen nicht")
                }
            }
            #expect(p.lehrertisch == Sitzplanmasse.lehrertischStart)
            #expect(Set(p.tische.map(\.id)).count == anzahl, "Kennungen eindeutig")
        }
        #expect(plan(45).tische.count == 45, "keine Grenze der Tische (E979)")
    }

    @Test("Zehn Plätze je Reihe: Ein Tisch rückt um einen Platz nach außen und bleibt auf dem Raster in der Fläche — zwei Gänge lassen sich aussparen")
    func zehnPlaetze() {
        let p = plan(8)
        let links = p.verschoben([p.tische[0].id], um: CGPoint(x: -Sitzplanmasse.spaltenschritt, y: 0))
        #expect(links.tische[0].x == Sitzplanmasse.platz(0) && links.tische[0].x == Sitzplanmasse.rand)
        let rechts = p.verschoben([p.tische[7].id], um: CGPoint(x: Sitzplanmasse.spaltenschritt, y: 0))
        #expect(rechts.tische[7].x == Sitzplanmasse.platz(9))
        #expect(rechts.tische[7].rahmen.maxX == Sitzplanmasse.breite - Sitzplanmasse.rand)
        #expect(Sitzplanmasse.platz(Sitzplanmasse.plaetzeJeReihe - 1) + Sitzplanmasse.tischbreite
                <= Sitzplanmasse.tischbereich.maxX, "der zehnte Platz liegt in der Fläche")
        // Zwei Gänge: Tisch 1 und 2 nach links, Tisch 7 und 8 nach rechts — vier Blöcke, zwei Lücken.
        let gaenge = p.verschoben([p.tische[0].id, p.tische[1].id], um: CGPoint(x: -Sitzplanmasse.spaltenschritt, y: 0))
            .verschoben([p.tische[6].id, p.tische[7].id], um: CGPoint(x: Sitzplanmasse.spaltenschritt, y: 0))
        let belegt = Set(gaenge.tische.map { Int(($0.x - Sitzplanmasse.rand) / Sitzplanmasse.spaltenschritt) })
        #expect(belegt == [0, 1, 3, 4, 5, 6, 8, 9], "Plätze 2 und 7 sind die Gänge")
        for tisch in gaenge.tische { #expect(Sitzplanmasse.tischbereich.contains(tisch.rahmen)) }
        // Weiter nach außen geht es nicht: Die Fläche hält den Tisch am Rand.
        #expect(rechts.verschoben([p.tische[7].id], um: CGPoint(x: Sitzplanmasse.spaltenschritt, y: 0)).tische[7].x
                == Sitzplanmasse.breite - Sitzplanmasse.tischbreite)
    }

    @Test("Anordnung: Die Lagen liegen auf dem 8-Punkt-Raster, Lehrertisch und Tafel überlappen keinen Tisch")
    func anordnungRaster() {
        let p = plan(35)
        for tisch in p.tische {
            #expect(tisch.x.truncatingRemainder(dividingBy: 8) == 0 && tisch.y.truncatingRemainder(dividingBy: 8) == 0)
            #expect(!tisch.rahmen.intersects(Sitzplanmasse.tafel))
            if let lehrer = p.lehrertischRahmen { #expect(!tisch.rahmen.intersects(lehrer)) }
        }
    }

    // ── Bewegen ───────────────────────────────────────────────────────────

    @Test("Verschieben: Mit Fangen rastet der Anker ein, ohne zählt der Punkt, Lagen sind ganze Punkte")
    func verschieben() {
        let p = plan(3)
        let id = p.tische[0].id
        // Die erste Reihe steht an der Tafel — nach oben (kleineres y) ist Platz.
        let gefangen = p.verschoben([id], um: CGPoint(x: 41.4, y: -30.6), anker: id)
        #expect(gefangen.tische[0].x == p.tische[0].x + 40 && gefangen.tische[0].y == p.tische[0].y - 32)
        let frei = p.verschoben([id], um: CGPoint(x: 41.4, y: -30.6), anker: id, fangen: false)
        #expect(frei.tische[0].x == p.tische[0].x + 41 && frei.tische[0].y == p.tische[0].y - 31)
        #expect(p.verschoben([id], um: CGPoint(x: 0, y: 30), anker: id).tische[0].y == p.tische[0].y,
                "nach unten ist an der Tafel Schluss")
        #expect(frei.tische[1] == p.tische[1] && frei.tische[2] == p.tische[2], "die anderen bleiben")
        #expect(p.verschoben([], um: CGPoint(x: 8, y: 8)) == p)
        #expect(p.verschoben(["gibt-es-nicht"], um: CGPoint(x: 8, y: 8)) == p)
    }

    @Test("Verschieben: Eine Gruppe wandert gemeinsam, die Abstände bleiben, der äußerste hält die Gruppe in der Fläche")
    func gruppeVerschieben() {
        let p = plan(9)
        let gruppe: Set<String> = [p.tische[0].id, p.tische[7].id, p.tische[8].id]
        let abstand = p.tische[7].x - p.tische[0].x
        let bewegt = p.verschoben(gruppe, um: CGPoint(x: 8, y: -16), anker: p.tische[0].id)
        #expect(bewegt.tische[0].x == p.tische[0].x + 8 && bewegt.tische[0].y == p.tische[0].y - 16)
        #expect(bewegt.tische[7].x - bewegt.tische[0].x == abstand)
        #expect(bewegt.tische[8].y == p.tische[8].y - 16)
        #expect(bewegt.tische[1] == p.tische[1], "nicht angewählt bleibt stehen")

        // Weit nach rechts: Der achte Tisch stößt an, alle drei bleiben stehen, wo er sie hält.
        let rechts = p.verschoben(gruppe, um: CGPoint(x: 2000, y: 0), anker: p.tische[0].id)
        #expect(rechts.tische[7].rahmen.maxX == Sitzplanmasse.tischbereich.maxX)
        #expect(rechts.tische[7].x - rechts.tische[0].x == abstand)
        // Weit nach unten: Über der Tafel ist Schluss.
        let unten = p.verschoben(gruppe, um: CGPoint(x: 0, y: 5000), anker: p.tische[0].id)
        #expect(unten.tische[0].rahmen.maxY == Sitzplanmasse.tischbereich.maxY)
        for tisch in unten.tische { #expect(Sitzplanmasse.tischbereich.contains(tisch.rahmen)) }
        // Und nach links oben aus der Fläche: nicht unter null.
        let oben = p.verschoben(gruppe, um: CGPoint(x: -9999, y: -9999), anker: p.tische[0].id)
        #expect(oben.tische[0].x == 0 && oben.tische[8].y == 0)
    }

    @Test("Lehrertisch: wählbar, verschiebbar bis an die Unterkante, entfernbar, wieder hinzuzufügen")
    func lehrertisch() {
        let p = plan(2)
        let mit = p.verschoben([Sitzplan.lehrertischKennung, p.tische[0].id], um: CGPoint(x: 0, y: 9999),
                               anker: Sitzplan.lehrertischKennung)
        // Der Tisch hält die Gruppe: Er darf nicht unter die Tafelgrenze.
        #expect(mit.tische[0].rahmen.maxY == Sitzplanmasse.tischbereich.maxY)
        let allein = p.verschoben([Sitzplan.lehrertischKennung], um: CGPoint(x: 0, y: 9999))
        #expect(allein.lehrertischRahmen?.maxY == Sitzplanmasse.lehrertischbereich.maxY)
        let ohne = p.ohne(Sitzplan.lehrertischKennung)
        #expect(ohne.lehrertisch == nil && ohne.elementKennungen.count == 2)
        #expect(ohne.verschoben([Sitzplan.lehrertischKennung], um: CGPoint(x: 8, y: 0)) == ohne)
        #expect(ohne.mitLehrertisch().lehrertisch == Sitzplanmasse.lehrertischStart)
    }

    @Test("Bereichsauswahl trifft genau die Tische im Rechteck, das Element unter dem Punkt ist das oberste")
    func bereich() {
        let p = plan(10)
        let zweiter = p.tische[1].rahmen, dritter = p.tische[2].rahmen
        let rechteck = CGRect(x: zweiter.minX - 2, y: zweiter.minY - 2,
                              width: dritter.maxX - zweiter.minX + 4, height: zweiter.height + 4)
        #expect(p.imBereich(rechteck) == [p.tische[1].id, p.tische[2].id])
        #expect(p.imBereich(CGRect(x: 0, y: 0, width: 4, height: 4)).isEmpty)
        #expect(p.imBereich(CGRect(x: 0, y: 0, width: 9999, height: 9999))
                == Set(p.tische.map(\.id)).union([Sitzplan.lehrertischKennung]))
        #expect(p.element(bei: CGPoint(x: zweiter.midX, y: zweiter.midY)) == p.tische[1].id)
        #expect(p.element(bei: CGPoint(x: 2, y: 2)) == nil)
        if let lehrer = p.lehrertischRahmen {
            #expect(p.element(bei: CGPoint(x: lehrer.midX, y: lehrer.midY)) == Sitzplan.lehrertischKennung)
        }
    }

    @Test("Umbenennen, entfernen, hinzufügen: bereinigt, in der Grenze, an eine freie Stelle, auch über 40 (E979)")
    func aendern() throws {
        var p = plan(3)
        let id = p.tische[1].id
        #expect(p.umbenannt(id, name: "  Mia\u{07} Neu  ").tisch(id)?.name == "Mia Neu")
        #expect(p.umbenannt(id, name: "   ") == p, "leer heißt: bleibt")
        let lang = String(repeating: "z", count: 130)
        #expect(p.umbenannt(id, name: lang).tisch(id)?.name.count == Kennwerte.maxSitzplatzname)
        #expect(p.ohne(id).tische.count == 2 && p.ohne(id).tisch(id) == nil)

        let mehr = p.mitNeuemTisch(name: "Neu")
        #expect(mehr.tische.count == 4)
        #expect(mehr.tische.last?.name == "Neu")
        // Die freie Stelle ist der vierte Platz der Anfangsanordnung in der ersten Reihe.
        #expect(mehr.tische.last?.x == Sitzplanmasse.reihenanfang + 3 * Sitzplanmasse.spaltenschritt
                && mehr.tische.last?.y == Sitzplanmasse.ersteReihe)
        // Ist die erste Reihe voll, kommt die zweite Reihe vor den Randplätzen —
        // die bleiben für die Gänge frei, solange es geht.
        let voll = plan(8).mitNeuemTisch(name: "Neun")
        #expect(voll.tische.last?.x == Sitzplanmasse.reihenanfang
                && voll.tische.last?.y == Sitzplanmasse.ersteReihe - Sitzplanmasse.reihenschritt)
        // Erst wenn alle inneren Plätze belegt sind, der erste Randplatz vorn links.
        let rand = plan(Sitzplanmasse.spalten * Sitzplanmasse.reihenHoechstens - 6)
        #expect(rand.tische.count == 34)
        let neun = rand.mitNeuemTisch(name: "Rand")
        #expect(neun.tische.last?.x == Sitzplanmasse.reihenanfang + 2 * Sitzplanmasse.spaltenschritt
                && neun.tische.last?.y == Sitzplanmasse.ersteReihe - 4 * Sitzplanmasse.reihenschritt,
                "der nächste innere Platz in der fünften Reihe")
        for tisch in mehr.tische.dropLast() {
            #expect(!(tisch.rahmen.intersects(mehr.tische.last?.rahmen ?? .zero)))
        }
        p = plan(40)
        #expect(p.mitNeuemTisch(name: "41").tische.count == 41, "keine Grenze der Tische (E979)")
        #expect(plan(0).mitNeuemTisch(name: "").tische.first?.name == "Name")
    }

    // ── Die Datei ─────────────────────────────────────────────────────────

    @Test("Datei hin und zurück: Byte für Byte derselbe Plan, kanonisch geschrieben")
    func dateiHinUndZurueck() throws {
        var plaene = ["k-eins": plan(35), "k-zwei": plan(3, klasse: "k-zwei").ohne(Sitzplan.lehrertischKennung)]
        plaene["k-zwei"] = plaene["k-zwei"]?.umbenannt(plaene["k-zwei"]!.tische[0].id, name: "Ömer Ünal / ß")
        let daten = try Sitzplandatei.schreiben(plaene)
        #expect(try Sitzplandatei.lesen(daten) == plaene)
        #expect(try Sitzplandatei.schreiben(try Sitzplandatei.lesen(daten)) == daten, "kanonisch")
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.hasPrefix("{\"plaene\":{\"k-eins\":") && text.contains("\"typ\":\"unterrichtsplanung-sitzplaene\"")
                && text.contains("\"version\":2") && text.contains("\"lehrertisch\":null"))
        #expect(try Sitzplandatei.lesen(try Sitzplandatei.schreiben([:])).isEmpty)
    }

    // ── Lernende am Tisch (AP11, E255) ────────────────────────────────────

    private static let vorlage = [
        Sitzplan.Platzvorlage(name: "Anna Abel", lernender: "l-1"),
        Sitzplan.Platzvorlage(name: "Max Mai", lernender: "l-2"),
        Sitzplan.Platzvorlage(name: "Max Mai", lernender: "l-3"),
        Sitzplan.Platzvorlage(name: "Zoe Zander", lernender: "l-4"),
    ]

    @Test("Tisch mit Person: Die Datei liest und schreibt gleich — nur gebundene Tische tragen das Feld")
    func dateiMitPerson() throws {
        var vorlage = Self.vorlage
        vorlage[1].lernender = ""
        let p = Sitzplan.anordnen(klasseId: "k-eins", lernende: vorlage)
        #expect(p.tische.map(\.lernender) == ["l-1", "", "l-3", "l-4"])
        let daten = try Sitzplandatei.schreiben(["k-eins": p])
        let (gelesen, bilanz) = try Sitzplandatei.lesenMitBilanz(daten)
        #expect(gelesen == ["k-eins": p] && bilanz.istLeer, Comment(rawValue: bilanz.beschreibung))
        #expect(try Sitzplandatei.schreiben(gelesen) == daten, "kanonisch")
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.components(separatedBy: "\"lernender\"").count - 1 == 3, "nur die drei gebundenen")
    }

    @Test("Bindung beim Lesen: ungültige, fremd getypte und doppelte Kennung geleert und gezählt — der Name bleibt")
    func bindungBeimLesen() throws {
        func tisch(_ id: String, _ name: String, _ lernender: Any?) -> [String: Any] {
            var t: [String: Any] = ["id": id, "name": name, "x": 96, "y": 336]
            if let lernender { t["lernender"] = lernender }
            return t
        }
        let roh: [String: Any] = [
            "typ": Sitzplandatei.typ, "version": 1,
            "plaene": [
                "k-eins": ["geaendert": "", "lehrertisch": NSNull(), "tische": [
                    tisch("t-1", "A", "l-1"),
                    tisch("t-2", "B", "l-1"),               // doppelt im Plan
                    tisch("t-3", "C", 42),                  // keine Zeichenkette
                    tisch("t-4", "D", "mit Leerzeichen"),   // keine Kennung
                    tisch("t-5", "E", ""),                  // ungebunden, kein Befund
                    tisch("t-6", "F", NSNull()),            // ungebunden, kein Befund
                    tisch("t-7", "G", nil),
                ]],
                // Dieselbe Person in einem anderen Plan ist keine Doppelung.
                "k-zwei": ["geaendert": "", "lehrertisch": NSNull(), "tische": [tisch("t-1", "A", "l-1")]],
            ],
        ]
        let (plaene, bilanz) = try Sitzplandatei.lesenMitBilanz(try JSONSerialization.data(withJSONObject: roh))
        #expect(plaene["k-eins"]?.tische.map(\.name) == ["A", "B", "C", "D", "E", "F", "G"])
        #expect(plaene["k-eins"]?.tische.map(\.lernender) == ["l-1", "", "", "", "", "", ""])
        #expect(plaene["k-zwei"]?.tische.first?.lernender == "l-1")
        #expect(bilanz.geloesteBindungen == 3 && !bilanz.verlust && !bilanz.istLeer)
        #expect(bilanz.beschreibung == "3 Bindungen an Personen gelöst", Comment(rawValue: bilanz.beschreibung))
    }

    @Test("Eine Datei aus 1.9.8 liest unverändert und schreibt sich bis auf die Fassung Byte für Byte gleich (E970)")
    func dateiAus198() throws {
        let alt = #"{"plaene":{"k-eins":{"geaendert":"2026-09-01T08:00:00.000Z","lehrertisch":{"x":24,"y":392},"#
            + #""tische":[{"id":"t-1","name":"Ada","x":96,"y":336},{"id":"t-2","name":"Alan","x":168,"y":336}]}},"#
            + #""typ":"unterrichtsplanung-sitzplaene","version":1}"#
        let daten = Data(alt.utf8)
        let (plaene, bilanz) = try Sitzplandatei.lesenMitBilanz(daten)
        #expect(bilanz.istLeer && plaene["k-eins"]?.tische.count == 2)
        #expect(plaene["k-eins"]?.tische.allSatisfy { $0.lernender.isEmpty } == true)
        #expect(try Sitzplandatei.schreiben(plaene) == Data(alt.replacingOccurrences(of: "\"version\":1}",
                                                                                   with: "\"version\":2}").utf8))
    }

    @Test("Anordnen aus der Lerngruppe: dieselben Plätze wie aus Namen; die Zuordnung bindet nur unveränderte Zeilen, jede Person einmal")
    func anordnenAusDerGruppe() {
        let ausNamen = Sitzplan.anordnen(klasseId: "k", namen: Self.vorlage.map(\.name))
        let ausGruppe = Sitzplan.anordnen(klasseId: "k", lernende: Self.vorlage)
        #expect(ausGruppe.tische.map { CGPoint(x: $0.x, y: $0.y) } == ausNamen.tische.map { CGPoint(x: $0.x, y: $0.y) })
        #expect(ausGruppe.tische.map(\.name) == ausNamen.tische.map(\.name))
        #expect(ausGruppe.tische.map(\.lernender) == ["l-1", "l-2", "l-3", "l-4"])
        #expect(ausNamen.tische.allSatisfy { $0.lernender.isEmpty })
        // Nach der Bearbeitung der Liste: umgestellt, „Zoe“ umgeschrieben, eine neue Zeile, ein Max zu viel.
        let zeilen = ["Max Mai", "Anna Abel", "Zoe Zett", "Neu", "Max Mai", "Max Mai"]
        #expect(Sitzplan.zuordnen(namen: zeilen, vorlage: Self.vorlage).map(\.lernender)
                == ["l-2", "l-1", "", "", "l-3", ""])
        #expect(Sitzplan.zuordnen(namen: zeilen, vorlage: []).allSatisfy { $0.lernender.isEmpty })
    }

    @Test("Name am Tisch frei (E284): Umbenennen behält die Person; „Bindung lösen“ löst nur sie; ein neuer Tisch ist ungebunden")
    func nameAmTischFrei() throws {
        let p = Sitzplan.anordnen(klasseId: "k", lernende: Self.vorlage)
        let id = p.tische[0].id
        #expect(p.umbenannt(id, name: " Anna Abel ") == p, "derselbe Name ändert nichts")
        let neu = p.umbenannt(id, name: "Anna")
        #expect(neu.tisch(id)?.name == "Anna" && neu.tisch(id)?.lernender == "l-1", "gekürzt, die Person bleibt")
        let geloest = neu.ohneBindung(id)
        #expect(geloest.tisch(id)?.lernender == "" && geloest.tisch(id)?.name == "Anna")
        #expect(geloest.tische.dropFirst().map(\.lernender) == ["l-2", "l-3", "l-4"], "die anderen bleiben")
        #expect(geloest.ohneBindung(id) == geloest, "ungebunden ändert nichts")
        #expect(p.ohneBindung("t-unbekannt") == p)
        #expect(p.mitNeuemTisch(name: "Neu").tische.last?.lernender == "")
    }

    // ── Folgen der Lernendenverwaltung (v84, E367, E390) ──────────────────

    @Test("Nachführen (E390): nur gebundene Tische, an denen noch der alte Name steht — ein von Hand geänderter bleibt (E284), ungebundene bleiben")
    func namenNachfuehren() throws {
        var p = Sitzplan.anordnen(klasseId: "k", lernende: Self.vorlage)
        p = p.umbenannt(p.tische[3].id, name: "Zoe")
        p = p.mitNeuemTisch(name: "Anna Abel")
        let wechsel = ["l-1": Sitzplan.Namenswechsel(alt: "Anna Abel", neu: "Anni Abel"),
                       "l-4": Sitzplan.Namenswechsel(alt: "Zoe Zander", neu: "Zoë Zander"),
                       "l-9": Sitzplan.Namenswechsel(alt: "Max Mai", neu: "Moritz Mai")]
        let (neu, zahl) = p.mitNachgefuehrtenNamen(wechsel)
        #expect(zahl == 1)
        #expect(neu.tische.map(\.name) == ["Anni Abel", "Max Mai", "Max Mai", "Zoe", "Anna Abel"],
                "„Zoe“ von Hand, „Anna Abel“ ungebunden, l-9 sitzt hier nicht")
        #expect(neu.tische.map(\.lernender) == p.tische.map(\.lernender) && neu.tische.map(\.id) == p.tische.map(\.id))
        #expect(p.mitNachgefuehrtenNamen([:]).plan == p && p.mitNachgefuehrtenNamen([:]).zahl == 0)
    }

    @Test("Tische entfernen (E367): nur die der genannten Personen, samt Namen — gleichnamige, fremde und ungebundene Tische bleiben (Gegenprobe gegen Übereifer)")
    func tischeEntfernen() throws {
        let p = Sitzplan.anordnen(klasseId: "k", lernende: Self.vorlage).mitNeuemTisch(name: "Gast")
        let (neu, zahl) = p.ohneTische(von: ["l-2", "l-9"])
        #expect(zahl == 1)
        #expect(neu.tische.map(\.lernender) == ["l-1", "l-3", "l-4", ""], "„Max Mai“ (l-3) gleichen Namens bleibt")
        #expect(neu.tische.map(\.name) == ["Anna Abel", "Max Mai", "Zoe Zander", "Gast"])
        #expect(neu.lehrertisch == p.lehrertisch)
        #expect(p.ohneTische(von: []).plan == p && p.ohneTische(von: []).zahl == 0)
        #expect(p.ohneTische(von: [""]).zahl == 0, "die leere Kennung trifft keinen ungebundenen Tisch")
    }

    @Test("Datei mit Müll: Lagen geklemmt, 41 Tische gekappt, Name 101 gekürzt, leerer Name und fremde Kennung übergangen, Kennungen ersetzt")
    func dateiMuell() throws {
        let lang = String(repeating: "q", count: 101)
        var tische: [[String: Any]] = (0..<41).map { ["id": "t-\($0)", "name": "N\($0)", "x": 40, "y": 336] }
        tische[0] = ["id": "t-0", "name": lang, "x": 9999, "y": -50]
        tische[1] = ["id": "t-1", "name": "   ", "x": 0, "y": 0]
        tische[2] = ["id": "t-2", "name": "Bruch", "x": 12.7, "y": true]
        tische[3] = ["id": "t-2", "name": "Doppelt", "x": "x", "y": 8]
        tische[4] = ["id": "", "name": "Ohne Kennung", "x": 8, "y": 8]
        let roh: [String: Any] = ["typ": "unterrichtsplanung-sitzplaene", "version": 1, "plaene": [
            "k-eins": ["tische": tische, "lehrertisch": ["x": -100, "y": 9999], "geaendert": "2026-09-12T10:00:00.000Z"],
            "": ["tische": []],
            "/böse": ["tische": []],
            "k-leer": ["tische": [], "lehrertisch": NSNull()],
            "k-kaputt": "kein Objekt",
        ]]
        let gelesen = try Sitzplandatei.lesen(try JSONSerialization.data(withJSONObject: roh))
        #expect(Set(gelesen.keys) == ["k-eins", "k-leer"])
        let p = try #require(gelesen["k-eins"])
        #expect(p.tische.count == 39, "41 Einträge, einer ohne Namen, der 41. gekappt")
        #expect(p.tische[0].name.count == 100)
        #expect(p.tische[0].x == Sitzplanmasse.tischbereich.maxX - Sitzplanmasse.tischbreite && p.tische[0].y == 0)
        #expect(p.tische[1].name == "Bruch" && p.tische[1].x == 13 && p.tische[1].y == 0)
        #expect(p.tische[2].name == "Doppelt" && p.tische[2].id != "t-2" && p.tische[2].x == 0)
        #expect(p.tische[3].name == "Ohne Kennung" && Kennung.istGueltig(p.tische[3].id))
        #expect(Set(p.tische.map(\.id)).count == p.tische.count)
        #expect(p.lehrertisch == CGPoint(x: 0, y: Sitzplanmasse.lehrertischbereich.maxY - Sitzplanmasse.lehrertischhoehe))
        #expect(p.geaendert == "2026-09-12T10:00:00.000Z", "ein Stempel in der Form der App bleibt")
        #expect(gelesen["k-leer"]?.tische.isEmpty == true && gelesen["k-leer"]?.lehrertisch == nil)

        for kaputt in ["", "[]", "{}", "kein JSON",
                       "{\"typ\":\"unterrichtsplanung\",\"version\":1,\"plaene\":{}}",
                       "{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":true,\"plaene\":{}}",
                       "{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":1,\"plaene\":[]}"] {
            #expect(throws: Sitzplandatei.Fehler.self, "\(kaputt)") { try Sitzplandatei.lesen(Data(kaputt.utf8)) }
        }
        do {
            _ = try Sitzplandatei.lesen(Data(
                "{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":\(Sitzplandatei.version + 1),\"plaene\":{}}".utf8))
            Issue.record("eine neuere Fassung muss abgewiesen werden")
        } catch let fehler as Sitzplandatei.Fehler {
            #expect(fehler.art == .neuereFassung && fehler.text.contains("aktualisieren"))
        }
    }

    // ── Der Dienst ────────────────────────────────────────────────────────

    @Test("Dienst im Klartext: setzen schreibt die Datei, ein frischer Dienst liest sie, entfernen nimmt die Datei weg")
    func dienstKlartext() throws {
        let ort = try ordner("klartext")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let dienst = Sitzplandienst(ablage: ablage)
        #expect(dienst.laden(stempel: "s") == .keine)
        #expect(dienst.schreibbar && dienst.quelle == .klartext && !dienst.hatPlaene)
        let p = plan(12)
        #expect(dienst.setzen(p, fuer: "k-eins") == nil)
        #expect(dienst.hatPlaene && dienst.plan(fuer: "k-eins")?.tische == p.tische)
        let roh = try Data(contentsOf: ablage.sitzplaene)
        #expect(!Tresor.istBehaelter(roh) && String(decoding: roh, as: UTF8.self).contains("Name 12"))

        let frisch = Sitzplandienst(ablage: ablage)
        #expect(frisch.laden(stempel: "s") == .geladen(1))
        #expect(frisch.plan(fuer: "k-eins") == dienst.plan(fuer: "k-eins"))
        #expect(frisch.setzen(nil, fuer: "k-eins") == nil)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path), "ohne Pläne keine Datei")
        #expect(frisch.setzen(nil, fuer: "k-eins") == nil, "nochmal entfernen ist nichts")
    }

    @Test("Dienst: versiegeln, schließen, öffnen, entsiegeln — der Behälter trägt Inhalt „sitzplaene“ und die Kennung")
    func dienstBehaelter() throws {
        let ort = try ordner("behaelter")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let dienst = Sitzplandienst(ablage: ablage)
        _ = dienst.laden(stempel: "s")
        let p = plan(5)
        dienst.setzen(p, fuer: "k-eins")
        let t = try tresor()
        try umstellen(dienst, ablage, auf: t)
        #expect(dienst.quelle == .behaelter && dienst.plan(fuer: "k-eins") != nil)
        let kopf = try kopf(ablage.sitzplaene)
        #expect(kopf.inhalt == "sitzplaene" && kopf.kennung == t.kennung)
        #expect(try Sitzplandatei.lesen(try t.oeffnen(kopf: kopf))["k-eins"]?.tische == p.tische)

        // Wie nach einem Neustart: zu, bis der Schlüssel da ist.
        let neustart = Sitzplandienst(ablage: ablage)
        neustart.schliessen()
        #expect(neustart.quelle == .zu && !neustart.schreibbar && neustart.plan(fuer: "k-eins") == nil)
        #expect(neustart.setzen(plan(2), fuer: "k-zwei") != nil, "zu heißt: nichts nehmen")
        #expect(neustart.sperrhinweis?.contains("entsperren") == true)
        #expect(neustart.oeffnen(mit: t, stempel: "s") == .geladen(1))
        #expect(neustart.quelle == .behaelter && neustart.plan(fuer: "k-eins")?.tische == p.tische)

        // Entsiegeln: Der Klartext liegt wieder da.
        try umstellen(neustart, ablage, auf: nil)
        #expect(neustart.quelle == .klartext)
        #expect(!Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)))
        #expect(try Sitzplandatei.lesen(try Data(contentsOf: ablage.sitzplaene))["k-eins"]?.tische == p.tische)
    }

    @Test("Dienst: Ein fremder Behälter wird als fremd beiseitegelegt, ein beschädigter als beschädigt, ein Behälter neben Klartext als fremd")
    func dienstBeiseitelegen() throws {
        let ort = try ordner("fremd")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let eigener = try tresor()
        let fremder = try tresor()
        try ablage.sitzplaeneSchreiben(try fremder.versiegeln(try Sitzplandatei.schreiben(["k-eins": plan(2)]),
                                                                inhalt: .sitzplaene, ziel: .ablage))
        let dienst = Sitzplandienst(ablage: ablage)
        let befund = dienst.oeffnen(mit: eigener, stempel: "s1")
        guard case .beiseitegelegt(let grund, let rettung) = befund else {
            Issue.record("erwartet beiseitegelegt, war \(befund)")
            return
        }
        #expect(grund.contains("anderen Schlüssel") && rettung == "sitzplaene-fremd-s1.json")
        #expect(FileManager.default.fileExists(atPath: ort.appendingPathComponent(rettung).path))
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path), "ohne Pläne keine Datei")
        #expect(dienst.quelle == .behaelter && !dienst.hatPlaene)

        try Data("kaputt".utf8).write(to: ablage.sitzplaene)
        let zweiter = Sitzplandienst(ablage: ablage)
        guard case .beiseitegelegt(_, let rettung2) = zweiter.oeffnen(mit: eigener, stempel: "s2") else {
            Issue.record("erwartet beiseitegelegt")
            return
        }
        #expect(rettung2 == "sitzplaene-beschaedigt-s2.json")

        // Ein Behälter neben einer Klartext-Planung: fremd, nicht beschädigt.
        try ablage.sitzplaeneSchreiben(try eigener.versiegeln(try Sitzplandatei.schreiben(["k-eins": plan(2)]),
                                                                inhalt: .sitzplaene, ziel: .ablage))
        let dritter = Sitzplandienst(ablage: ablage)
        guard case .beiseitegelegt(_, let rettung3) = dritter.laden(stempel: "s3") else {
            Issue.record("erwartet beiseitegelegt")
            return
        }
        #expect(rettung3 == "sitzplaene-fremd-s3.json" && dritter.quelle == .klartext)
        // Die Rettungskopien stehen im Register der Nebendateien.
        #expect(Set(try ablage.nebendateien().map(\.lastPathComponent))
                == ["sitzplaene-fremd-s1.json", "sitzplaene-beschaedigt-s2.json", "sitzplaene-fremd-s3.json"])
    }

    @Test("B30: Ein anders geschriebener fremder Behälter wird als fremd beiseitegelegt — wie der kanonische; ein abgeschnittener bleibt bewahrt")
    func dienstAndersGeschrieben() throws {
        let ort = try ordner("b30")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let eigener = try tresor()
        let fremder = try tresor()
        let behaelter = try fremder.versiegeln(try Sitzplandatei.schreiben(["k-eins": plan(2)]),
                                               inhalt: .sitzplaene, ziel: .ablage)
        // Bis v59 galt das als „beschädigt“: Der Erkenner sah die Marke und keinen
        // Behälter — obwohl `kopfLesen` ihn annimmt und der Schlüssel entscheidet.
        try ablage.sitzplaeneSchreiben(Data([0xEF, 0xBB, 0xBF]) + behaelter)
        guard case .beiseitegelegt(let grund, let rettung) = Sitzplandienst(ablage: ablage).oeffnen(mit: eigener, stempel: "s1") else {
            Issue.record("erwartet beiseitegelegt")
            return
        }
        #expect(grund.contains("anderen Schlüssel") && rettung == "sitzplaene-fremd-s1.json", Comment(rawValue: grund))
        #expect(try Data(contentsOf: ort.appendingPathComponent(rettung)) == Data([0xEF, 0xBB, 0xBF]) + behaelter,
                "die Rettungskopie ist die Datei, Byte für Byte")

        // Abgeschnitten und umformatiert: kein Klartext, sondern beschädigt — und bewahrt.
        let objekt = try JSONSerialization.jsonObject(with: behaelter)
        let kaputt = try JSONSerialization.data(withJSONObject: objekt, options: [.prettyPrinted, .sortedKeys]).dropLast()
        try ablage.sitzplaeneSchreiben(Data(kaputt))
        guard case .beiseitegelegt(_, let rettung2) = Sitzplandienst(ablage: ablage).oeffnen(mit: eigener, stempel: "s2") else {
            Issue.record("erwartet beiseitegelegt")
            return
        }
        #expect(rettung2 == "sitzplaene-beschaedigt-s2.json")
        #expect(try Data(contentsOf: ort.appendingPathComponent(rettung2)) == Data(kaputt))
    }

    @Test("Dienst: Behälter mit anderem Inhalt, neuere Fassung und Klartext neben versiegelter Ablage")
    func dienstSonderfaelle() throws {
        let ort = try ordner("sonder")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let t = try tresor()
        // Inhalt „lesezeichen“ unter dem eigenen Schlüssel: beschädigt, nicht fremd.
        try ablage.sitzplaeneSchreiben(try t.versiegeln(Data("{}".utf8), inhalt: .lesezeichen, ziel: .ablage))
        guard case .beiseitegelegt(let grund, let rettung) = Sitzplandienst(ablage: ablage).oeffnen(mit: t, stempel: "a") else {
            Issue.record("erwartet beiseitegelegt")
            return
        }
        #expect(grund.contains("lesezeichen") && rettung.hasPrefix("sitzplaene-beschaedigt-"))

        // Eine neuere Fassung bleibt liegen: gesperrt.
        try Data("{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":9,\"plaene\":{}}".utf8).write(to: ablage.sitzplaene)
        let gesperrt = Sitzplandienst(ablage: ablage)
        guard case .gesperrt = gesperrt.laden(stempel: "b") else {
            Issue.record("erwartet gesperrt")
            return
        }
        // Aus einer neueren Fassung ohne die Zusage — ein Neustart hilft dort nicht (H6, E1732).
        #expect(!gesperrt.schreibbar
                && gesperrt.sperrhinweis.map(NeuereFassungOhneStartzusagePruefungen.sagtEinenStartZu) == false)
        #expect(gesperrt.setzen(plan(1), fuer: "k") != nil)
        #expect(FileManager.default.fileExists(atPath: ablage.sitzplaene.path), "unangetastet")
        #expect(throws: Uebergangsfehler.self) { try gesperrt.inhalt(unter: t) }
        gesperrt.umschalten(auf: nil)
        #expect(gesperrt.sperrgrund != nil, "gesperrt bleibt gesperrt")

        // Klartext neben der versiegelten Ablage: gefunden, nicht still versiegelt
        // — erst die Antwort „Versiegeln“ schreibt den Behälter (E43 (b)).
        try Sitzplandatei.schreiben(["k-eins": plan(4)]).write(to: ablage.sitzplaene)
        let klartextDatei = try Data(contentsOf: ablage.sitzplaene)
        let nachholer = Sitzplandienst(ablage: ablage)
        guard case .klartextGefunden(1, _, kopie: nil) = nachholer.oeffnen(mit: t, stempel: "c") else {
            Issue.record("erwartet klartextGefunden")
            return
        }
        // Bis zur Antwort trägt die Sitzung die Pläne nicht, und kein Schreiben geht über die Datei (E1544).
        #expect(nachholer.plan(fuer: "k-eins") == nil && !nachholer.hatPlaene)
        #expect(nachholer.setzen(plan(1), fuer: "k") == Sitzplandienst.unbestaetigtHinweis)
        #expect(try Data(contentsOf: ablage.sitzplaene) == klartextDatei, "unangetastet")
        // Bis zur Antwort geht der Klartext in keine Generation, und Umschalten
        // beantwortet die Frage nicht (F04).
        #expect(throws: Uebergangsfehler.self) { try nachholer.inhalt(unter: t) }
        nachholer.umschalten(auf: t)
        #expect(nachholer.klartextUnbestaetigt)
        nachholer.klartextVersiegeln()
        #expect(nachholer.plan(fuer: "k-eins")?.tische.count == 4, "erst die Antwort nimmt die Pläne auf")
        #expect(try kopf(ablage.sitzplaene).inhalt == "sitzplaene")
        #expect(try nachholer.inhalt(unter: t) != nil, "beantwortet: Der Inhalt kommt")
    }

    // Z-BP2-07 (E1905): Der Befund der Aufnahme trug den vorgesehenen Namen, auch wenn die Kopie bei belegtem Namen unter
    // einem Zähler lag — die Meldung nannte dann die ältere Datei (gemessen am 09.12.2026 an einer Übernahme). Der Stempel
    // kommt aus der angehaltenen Uhr (E2307); bis dahin belegte die Prüfung die Namen der nächsten 30 Sekunden.
    @Test("F103-06 (1): Nimmt ein Übergang Sitzpläne auf, die das Lesen bereinigt, und ist der Name der Kopie belegt, trägt der Befund den Namen mit Zähler, unter dem die Kopie liegt (E1905)")
    func bp2BefundNenntKopieMitZaehler() throws {
        let ort = try ordner("bp2-z07")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let t = try tresor()
        // Eine Datei, die das Lesen mit Verlust bereinigt: ein zweiter Plan ohne Tischliste.
        let original = Data(#"{"typ":"\#(Sitzplandatei.typ)","version":\#(Sitzplandatei.version),"plaene":{"k-eins":{"tische":[]},"k-zwei":{"tische":7}}}"#.utf8)
        let versiegelt = try t.versiegeln(original, inhalt: .sitzplaene, ziel: .ablage)
        try versiegelt.write(to: ablage.sitzplaene, options: [.atomic])
        let dienst = Sitzplandienst(ablage: ablage)
        _ = dienst.zurueckstellen()
        try #require(dienst.zurueckgestellt && dienst.schreibbar, "Vorbedingung: zurückgestellt und fragbar")
        let zeitpunkt = Date(timeIntervalSince1970: 1_796_800_000)
        let belegt = "sitzplaene-bereinigt-\(Zeitrechnung.dateistempel(zeitpunkt)).json"
        try Data("aelter".utf8).write(to: ort.appending(component: belegt), options: [.atomic])
        _ = try Pruefuhr.angehalten(zeitpunkt) { try dienst.inhalt(unter: t) }
        let befund = dienst.aufnahmebefundNehmen()
        guard case .bereinigt(_, _, kopie: let kopie?) = befund else {
            Issue.record("erwartet: bereinigt mit Kopie — bekam \(String(describing: befund))")
            return
        }
        #expect(kopie == belegt.replacingOccurrences(of: ".json", with: "-2.json"), "der Befund nennt \(kopie)")
        let liegt = try? Data(contentsOf: ort.appending(component: kopie))
        #expect(liegt == versiegelt, "unter dem genannten Namen liegt das Original")
        let aeltere = try? Data(contentsOf: ort.appending(component: belegt))
        #expect(aeltere == Data("aelter".utf8), "die ältere Datei ist nicht ersetzt")
    }

    // RR-BP2-06 (E1908, löst E1904 ab): Die Kopie verwaister Pläne schrieb ohne Zähler über eine gleichnamige. Wurde eine
    // Datei geöffnet, während die Startsperre neben einer geretteten Fassung davor stand, liefen zwei Aufräumläufe in
    // einem Handgriff unter demselben Stempel — der Plan des ersten Laufs ging verloren (gemessen am 09.12.2026; seit
    // RR-BP2-06 b, E1914, räumt dort nur noch ein Lauf auf, und der Zähler am Dienst bleibt als Netz). Der
    // Stempel ist am Dienst eine Angabe: Die Prüfung hängt an keiner Uhr.
    @Test("F103-06 (1): Räumt der Dienst zweimal unter demselben Stempel verwaiste Sitzpläne auf, bekommt die zweite Kopie einen Zähler, und die erste bleibt, wie sie lag (E1908)")
    func bp2VerwaisteKopieMitZaehler() throws {
        let ort = try ordner("bp2-rr06")
        defer { aufraeumen(ort) }
        let dienst = Sitzplandienst(ablage: Ablage(ordner: ort))
        try #require(dienst.laden(stempel: "s") == .keine)
        for klasse in ["k-eins", "k-zwei", "k-drei"] {
            try #require(dienst.setzen(plan(3, klasse: klasse), fuer: klasse) == nil, "Vorbedingung: der Plan ist geschrieben")
        }
        let stempel = "2026-12-09-215707"
        let erster = dienst.aufraeumen(behalte: ["k-zwei", "k-drei"], stempel: stempel)
        let zweiter = dienst.aufraeumen(behalte: ["k-drei"], stempel: stempel)
        #expect(erster.entfernt == 1 && erster.kopie == "sitzplaene-verwaist-\(stempel).json" && erster.gescheitert == nil,
                "der erste Lauf: \(erster.kopie ?? "keine Kopie")")
        #expect(zweiter.entfernt == 1 && zweiter.kopie == "sitzplaene-verwaist-\(stempel)-2.json" && zweiter.gescheitert == nil,
                "der zweite Lauf nennt die Kopie mit Zähler: \(zweiter.kopie ?? "keine Kopie")")
        func inhalt(_ name: String) -> String {
            String(decoding: (try? Data(contentsOf: ort.appending(component: name))) ?? Data(), as: UTF8.self)
        }
        let eins = inhalt("sitzplaene-verwaist-\(stempel).json"), zwei = inhalt("sitzplaene-verwaist-\(stempel)-2.json")
        #expect(eins.contains("\"k-eins\"") && !eins.contains("\"k-zwei\""), "die erste Kopie trägt weiter den Plan des ersten Laufs: \(eins.prefix(120))")
        #expect(zwei.contains("\"k-zwei\"") && !zwei.contains("\"k-eins\""), "die zweite Kopie trägt den Plan des zweiten Laufs: \(zwei.prefix(120))")
        #expect(dienst.plan(fuer: "k-drei") != nil && dienst.plan(fuer: "k-eins") == nil && dienst.plan(fuer: "k-zwei") == nil)
    }

    // K4-5 (E2094): Der Satz nennt die Sitzpläne wie die Meldung nach dem Gelingen „ohne Klasse“.
    @Test("F103-06 (1): Sind für die Kopie verwaister Sitzpläne alle Namen bis „-99“ belegt, entfernt der Dienst nichts, nennt als Grund „kein freier Name für die Rettungskopie“ und ersetzt keine Datei (E1908, E1916)")
    func bp2VerwaisteKopieOhneFreienNamen() throws {
        let ort = try ordner("bp2-rr06-voll")
        defer { aufraeumen(ort) }
        let dienst = Sitzplandienst(ablage: Ablage(ordner: ort))
        try #require(dienst.laden(stempel: "s") == .keine)
        try #require(dienst.setzen(plan(3), fuer: "k-eins") == nil, "Vorbedingung: der Plan ist geschrieben")
        let belegt = ["sitzplaene-verwaist-s.json"] + (2...99).map { "sitzplaene-verwaist-s-\($0).json" }
        for name in belegt { try Data("aelter".utf8).write(to: ort.appending(component: name), options: [.atomic]) }
        let lauf = dienst.aufraeumen(behalte: [], stempel: "s")
        #expect(lauf.entfernt == 0 && lauf.kopie == nil && lauf.gescheitert?.anzahl == 1,
                "entfernt \(lauf.entfernt), Kopie \(lauf.kopie ?? "keine")")
        // Der Grund ist ein eigener Text, kein Text des Systems (RR2-BP2-02, E1916): Im Rahmen von W6 steht er in Klammern.
        let grund = lauf.gescheitert?.grund ?? ""
        #expect(grund == "kein freier Name für die Rettungskopie", "der Grund: \(grund)")
        #expect(Planungsspeicher.verwaisteNichtBeiseitegelegtText(1, grund: grund)
                == "Ein Sitzplan ohne Klasse ließ sich nicht beiseitelegen (kein freier Name für die Rettungskopie). "
                + "Der Plan bleibt in der Datei, und die App versucht es beim nächsten Start erneut.")
        #expect(Planungsspeicher.verwaisteNichtBeiseitegelegtText(2, grund: grund)
                == "2 Sitzpläne ohne Klasse ließen sich nicht beiseitelegen (kein freier Name für die Rettungskopie). "
                + "Die Pläne bleiben in der Datei, und die App versucht es beim nächsten Start erneut.")
        #expect(dienst.plan(fuer: "k-eins") != nil, "der Plan bleibt in der Datei")
        let ersetzt = belegt.filter { (try? Data(contentsOf: ort.appending(component: $0))) != Data("aelter".utf8) }
        #expect(ersetzt.isEmpty, "ersetzt: \(ersetzt)")
    }

    @Test("Dienst: Der Inhalt für die Generation entsteht ohne Schreiben — nil ohne Pläne, zu liefert keinen; Umschalten folgt der Platte")
    func dienstInhalt() throws {
        let ort = try ordner("inhalt")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let dienst = Sitzplandienst(ablage: ablage)
        _ = dienst.laden(stempel: "s")
        #expect(try dienst.inhalt(unter: try tresor()) == nil, "ohne Pläne keine Datei")
        dienst.setzen(plan(3), fuer: "k-eins")
        let klartextVorher = try Data(contentsOf: ablage.sitzplaene)
        let neu = try tresor()
        let behaelter = try #require(try dienst.inhalt(unter: neu))
        #expect(try Data(contentsOf: ablage.sitzplaene) == klartextVorher, "nichts geschrieben")
        #expect(dienst.quelle == .klartext, "die Sitzung bleibt, bis die Marke liegt")
        let kopf = try Tresor.kopfLesen(behaelter)
        #expect(kopf.inhalt == "sitzplaene" && kopf.kennung == neu.kennung)
        #expect(try Sitzplandatei.lesen(try neu.oeffnen(kopf: kopf))["k-eins"]?.tische.count == 3)
        #expect(try dienst.inhalt(unter: nil) == klartextVorher, "der Klartext ist derselbe")

        // Umschalten nach dem Einsetzen: Schlüssel und Quelle folgen, nichts wird geschrieben.
        try ablage.sitzplaeneSchreiben(behaelter)
        dienst.umschalten(auf: neu)
        #expect(dienst.quelle == .behaelter && dienst.ungesichert == nil && dienst.plan(fuer: "k-eins") != nil)
        #expect(try Data(contentsOf: ablage.sitzplaene) == behaelter, "unverändert")
        // Der nächste Schreibanlass geht unter dem neuen Schlüssel.
        dienst.setzen(plan(4), fuer: "k-zwei")
        #expect(try self.kopf(ablage.sitzplaene).kennung == neu.kennung)

        // Zu: kein Inhalt — die Datei gehört nicht in die Generation; Umschalten lässt zu zu.
        let zu = Sitzplandienst(ablage: ablage)
        zu.schliessen()
        #expect(throws: Uebergangsfehler.self) { try zu.inhalt(unter: neu) }
        zu.umschalten(auf: nil)
        #expect(zu.quelle == .zu)

        // E46: Das Original einer verlustbehaftet gelesenen Datei muss bewahrt sein, bevor der Übergang es ersetzt.
        let ort2 = try ordner("inhalt-kopie")
        defer { aufraeumen(ort2) }
        let ablage2 = Ablage(ordner: ort2)
        let roh: [String: Any] = ["typ": Sitzplandatei.typ, "version": 1, "plaene": [
            "k-eins": ["tische": [["id": "t-1", "name": String(repeating: "q", count: 120), "x": 40, "y": 336]]]]]
        try JSONSerialization.data(withJSONObject: roh).write(to: ablage2.sitzplaene)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ort2.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort2.path) }
        let bereinigt = Sitzplandienst(ablage: ablage2)
        guard case .bereinigt(1, _, kopie: nil) = bereinigt.laden(stempel: "s") else {
            Issue.record("erwartet bereinigt ohne Kopie")
            return
        }
        #expect(throws: Uebergangsfehler.self, "ohne Kopie kein Inhalt") { try bereinigt.inhalt(unter: neu) }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort2.path)
        #expect(try bereinigt.inhalt(unter: neu) != nil)
        #expect(bereinigt.ausstehendeKopie == nil && FileManager.default.fileExists(atPath: ort2.appendingPathComponent("sitzplaene-bereinigt-s.json").path))
    }

    @Test("Dienst: entfernen und umschreiben — Klasse weg, Plan weg; Übernahme trägt den Plan unter die neue Kennung")
    func dienstUmschreiben() throws {
        let ort = try ordner("umschreiben")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let dienst = Sitzplandienst(ablage: ablage)
        _ = dienst.laden(stempel: "s")
        dienst.setzen(plan(2), fuer: "k-eins")
        dienst.setzen(plan(3, klasse: "k-zwei"), fuer: "k-zwei")
        dienst.setzen(plan(4, klasse: "k-drei"), fuer: "k-drei")
        #expect(dienst.entfernen(klassen: ["k-drei", "k-nie"]) == nil)
        #expect(Set(dienst.plaene.keys) == ["k-eins", "k-zwei"])
        #expect(dienst.umschreiben(zuordnung: ["k-eins": "k-neu"]) == nil)
        #expect(Set(dienst.plaene.keys) == ["k-neu"])
        #expect(dienst.plan(fuer: "k-neu")?.klasseId == "k-neu" && dienst.plan(fuer: "k-neu")?.tische.count == 2)
        #expect(dienst.umschreiben(zuordnung: [:]) == nil && dienst.plaene.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
    }

    @Test("Vorschau schreibt nicht: Pläne gelten für die Sitzung, die Platte bleibt leer")
    func vorschau() throws {
        let ort = try ordner("vorschau")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let dienst = Sitzplandienst(ablage: ablage, vorschau: true)
        #expect(dienst.laden(stempel: "s") == .keine)
        #expect(dienst.setzen(plan(2), fuer: "k-eins") == nil && dienst.hatPlaene)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
        let t = try tresor()
        #expect(try dienst.inhalt(unter: t) != nil)
        dienst.umschalten(auf: t)
        #expect(dienst.quelle == .behaelter && dienst.hatPlaene)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
    }

    // ── Der Speicher: Übergänge des Schutzes ──────────────────────────────

    @Test("Einschalten versiegelt die Klartext-Sitzpläne mit; Aufheben legt sie wieder im Klartext hin")
    func einschaltenUndAufheben() throws {
        let ort = try ordner("einschalten")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        #expect(s.sitzplanUebernehmen(plan(6, klasse: klasse)) == nil)
        let ablage = Ablage(ordner: ort)
        #expect(!Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)), "Klartext neben Klartext")

        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        let ergebnis = s.verschluesselungEinschalten()
        let tresor = try #require(s.tresor)
        #expect(ergebnis.ablage == .geschrieben && ergebnis.sitzplaene == .erledigt && ergebnis.offenes.isEmpty)
        #expect(s.sitzplaene.quelle == .behaelter)
        let kopf = try kopf(ablage.sitzplaene)
        #expect(kopf.inhalt == "sitzplaene" && kopf.kennung == tresor.kennung)
        #expect(try Sitzplandatei.lesen(try tresor.oeffnen(kopf: kopf))[klasse]?.tische.count == 6)
        #expect(s.sitzplan(fuer: klasse)?.tische.count == 6, "in der Sitzung unverändert")

        let aufgehoben = s.verschluesselungAufheben()
        #expect(aufgehoben.ablage == .geschrieben && aufgehoben.sitzplaene == .erledigt)
        #expect(s.sitzplaene.quelle == .klartext)
        #expect(!Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)))
        #expect(try Sitzplandatei.lesen(try Data(contentsOf: ablage.sitzplaene))[klasse]?.tische.count == 6)
    }

    @Test("Einschalten ohne Sitzpläne: nichts nötig, keine Datei; ein Ordner an der Stelle der Sitzpläne ⇒ Erneuern zurückgenommen vor der Marke, Lesezeichen und Ablage beim alten Schlüssel")
    func erneuernScheitert() throws {
        let ort = try ordner("erneuern")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        let ohne = s.verschluesselungEinschalten()
        #expect(ohne.ablage == .geschrieben && ohne.sitzplaene == .nichtNoetig)
        let ablage = Ablage(ordner: ort)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
        let alt = try #require(s.tresor)

        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(7, klasse: klasse))
        #expect(try kopf(ablage.sitzplaene).kennung == alt.kennung)
        // Ein Ordner im Weg: Der Sitzplan-Behälter lässt sich nicht schreiben.
        try FileManager.default.removeItem(at: ablage.sitzplaene)
        try FileManager.default.createDirectory(at: ablage.sitzplaene, withIntermediateDirectories: false)
        _ = try s.schluesselErneuernVorbereiten(alt: passphrase, neu: "Ein anderer Satz")
        let ergebnis = s.verschluesselungEinschalten()
        guard case .zurueckgenommen(let grund) = ergebnis.ablage else {
            Issue.record("erwartet zurückgenommen, war \(ergebnis.ablage)")
            return
        }
        #expect(grund.contains("sitzplaene.json") && grund.contains("Ordner"), "\(grund)")
        #expect(s.tresor?.kennung == alt.kennung, "die Sitzung behält den alten Schlüssel")
        #expect(try kopf(ablage.datei).kennung == alt.kennung, "die Ablage auch")
        #expect(try kopf(ablage.lesezeichen).kennung == alt.kennung, "die Lesezeichen blieben, wie sie waren")
        #expect(s.sitzplan(fuer: klasse)?.tische.count == 7, "der Plan gilt weiter")
        try FileManager.default.removeItem(at: ablage.sitzplaene)
        // Der nächste Schreibanlass legt den Behälter unter dem alten Schlüssel hin.
        s.sitzplanUebernehmen(plan(8, klasse: klasse))
        #expect(try kopf(ablage.sitzplaene).kennung == alt.kennung)
    }

    @Test("Erneuern und Passphrase ändern: Der Sitzplan-Behälter wandert mit — der alte Schlüssel öffnet ihn nicht mehr")
    func erneuernUndPassphrase() throws {
        let ort = try ordner("wandert")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(5, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let alt = try #require(s.tresor)
        let ablage = Ablage(ordner: ort)

        _ = try s.schluesselErneuernVorbereiten(alt: passphrase, neu: "Ein anderer Satz")
        let erneuert = s.verschluesselungEinschalten()
        let neu = try #require(s.tresor)
        #expect(erneuert.ablage == .geschrieben && erneuert.sitzplaene == .erledigt)
        #expect(neu.kennung != alt.kennung)
        let kopf1 = try kopf(ablage.sitzplaene)
        #expect(kopf1.kennung == neu.kennung)
        #expect(throws: Tresorfehler.self) { try alt.oeffnen(kopf: kopf1) }
        #expect(try Sitzplandatei.lesen(try neu.oeffnen(kopf: kopf1))[klasse]?.tische.count == 5)

        let geaendert = try s.passphraseAendern(alt: "Ein anderer Satz", neu: "Der dritte Satz")
        #expect(geaendert.ablage == .geschrieben && geaendert.sitzplaene == .erledigt)
        let kopf2 = try kopf(ablage.sitzplaene)
        #expect(try Tresor.oeffnen(kopf: kopf2, passphrase: "Der dritte Satz").kennung == neu.kennung)
        #expect(throws: Tresorfehler.self) { try Tresor.oeffnen(kopf: kopf2, passphrase: "Ein anderer Satz") }
    }

    @Test("Neustart hinter versiegelter Ablage: zu bis zum Entsperren, danach offen — auch die dritte Spalte weiß es")
    func neustart() async throws {
        let ort = try ordner("neustart")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(9, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        s.jetztSichern()

        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ort))
        zweiter.starten()
        #expect(zweiter.verschluesselungsstand == .gesperrt)
        #expect(zweiter.sitzplaene.quelle == .zu && zweiter.sitzplan(fuer: klasse) == nil)
        #expect(zweiter.sitzplaene.sperrhinweis?.contains("entsperren") == true)
        zweiter.sitzplanOeffnen(klasse: klasse)
        #expect(zweiter.offenerDialog != .sitzplan, "zu heißt: kein Editor")

        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.verschluesselungsstand == .an)
        #expect(zweiter.sitzplaene.quelle == .behaelter)
        #expect(zweiter.sitzplan(fuer: klasse)?.tische.count == 9)
        zweiter.sitzplanOeffnen(klasse: klasse, zurueck: .klassen)
        #expect(zweiter.offenerDialog == .sitzplan && zweiter.sitzplanKlasse == klasse
                && zweiter.sitzplanEntwurf?.tische.count == 9)
        zweiter.sitzplanDialogSchliessen()
        #expect(zweiter.sitzplanEntwurf == nil && zweiter.naechsterDialog == .klassen)
    }

    @Test("Klasse entfernen nimmt den Sitzplan mit — nach der Rückfrage, die ihn nennt")
    func klasseEntfernen() throws {
        let ort = try ordner("klasse")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first)
        s.sitzplanUebernehmen(plan(4, klasse: klasse.id))
        s.offenerDialog = .klassen  // Aus dem Blatt, an dem die Frage hängt (E418).
        s.klasseEntfernen(klasse)
        let frage = try #require(s.rueckfrage)
        #expect(frage.text.contains("Sitzplan") && frage.ort == .klassen)
        s.rueckfrageBeantworten(false)
        #expect(s.sitzplan(fuer: klasse.id) != nil && s.planung?.klasse(klasse.id) != nil, "abgebrochen")
        s.klasseEntfernen(klasse)
        s.rueckfrageBeantworten(true)
        #expect(s.planung?.klasse(klasse.id) == nil && s.sitzplan(fuer: klasse.id) == nil)
        #expect(!FileManager.default.fileExists(atPath: Ablage(ordner: ort).sitzplaene.path))
    }

    @Test("Sitzplan entfernen: zweistufig — die Rückfrage, dann erst weg; danach läuft die Fortsetzung")
    func sitzplanEntfernen() throws {
        let ort = try ordner("entfernen")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first)
        s.sitzplanUebernehmen(plan(4, klasse: klasse.id))
        var fortgesetzt = 0
        s.offenerDialog = .sitzplan  // Aus dem Editor, an dem die Frage hängt (E418).
        s.sitzplanEntfernen(klasse: klasse.id, ort: .sitzplan) { fortgesetzt += 1 }
        let frage = try #require(s.rueckfrage)
        #expect(frage.gefahr && frage.ort == .sitzplan && frage.bestaetigung == "Sitzplan löschen")
        s.rueckfrageBeantworten(false)
        #expect(s.sitzplan(fuer: klasse.id) != nil && fortgesetzt == 0)
        s.offenerDialog = .klassen  // Nun aus dem Blatt „Klassen/Kurse“ (E418).
        s.sitzplanEntfernen(klasse: klasse.id, ort: .klassen)
        s.rueckfrageBeantworten(true)
        #expect(s.sitzplan(fuer: klasse.id) == nil)
        s.sitzplanEntfernen(klasse: klasse.id, ort: .klassen)
        #expect(s.rueckfrage == nil, "ohne Plan keine Frage")
    }

    @Test("Neue Planung: Der Sitzplan folgt der übernommenen Klasse unter die neue Kennung, die übrigen fallen weg")
    func neuePlanung() throws {
        let ort = try ordner("neu")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let alte = try #require(s.planung?.klassen)
        s.sitzplanUebernehmen(plan(4, klasse: alte[0].id))
        s.sitzplanUebernehmen(plan(5, klasse: alte[1].id))
        s.neuePlanung(titel: "Neu", start: try #require(Tag(iso: "2027-08-02")), wochen: 4, basis: "",
                      klassen: Standardkurse.aufbauen([("5c", "Biologie")]), ersterSchultag: nil,
                      uebernahme: [Planung.Uebernahmewunsch(klasse: alte[0], mitVorhaben: true)], ohneMitglieder: [])
        let neue = try #require(s.planung)
        #expect(neue.klassen.count == 2)
        let uebernommen = try #require(neue.klassen.first { $0.name == "7a" })
        #expect(uebernommen.id != alte[0].id)
        #expect(Set(s.sitzplaene.plaene.keys) == [uebernommen.id])
        #expect(s.sitzplan(fuer: uebernommen.id)?.tische.count == 4 && s.sitzplan(fuer: uebernommen.id)?.klasseId == uebernommen.id)
        // Ohne Übernahme: alles weg.
        s.neuePlanung(titel: "Leer", start: try #require(Tag(iso: "2028-08-07")), wochen: 2, basis: "",
                      klassen: [], ersterSchultag: nil, uebernahme: [], ohneMitglieder: [])
        #expect(s.sitzplaene.plaene.isEmpty)
    }

    @Test("Übernahmebilanz nennt die Zuordnung alter zu neuer Kennung — nur für aufgenommene Zeilen")
    func zuordnung() throws {
        let alte = try planung()
        let (neue, bilanz) = Planung.mitUebernahme(
            titel: "Neu", start: try #require(Tag(iso: "2027-08-02")), wochen: 4, basis: "", klassen: [],
            fachfarben: [:], von: alte,
            uebernahme: [Planung.Uebernahmewunsch(klasse: alte.klassen[1], mitVorhaben: false)])
        #expect(bilanz.zuordnung.count == 1 && bilanz.zuordnung[alte.klassen[1].id] == neue.klassen[0].id)
        let (_, ohne) = Planung.mitUebernahme(
            titel: "Neu", start: try #require(Tag(iso: "2027-08-02")), wochen: 4, basis: "", klassen: [],
            fachfarben: [:], von: alte, uebernahme: [])
        #expect(ohne.zuordnung.isEmpty)
    }

    @Test("Druck: Die Kopfzeile nennt Klasse, Fach, Sitzplan und Stand; das PDF ist eine Seite A4 quer")
    func druck() throws {
        var klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        var p = plan(3, klasse: klasse.id)
        p.geaendert = "2026-09-11T10:15:00.000Z"
        #expect(Sitzplandruck.kopfzeile(klasse, plan: p) == "7a · Mathematik · Sitzplan · Stand 11.09.2026")
        klasse.fach = ""
        #expect(Sitzplandruck.kopfzeile(klasse, plan: p) == "7a · Sitzplan · Stand 11.09.2026")
        p.geaendert = ""
        #expect(Sitzplandruck.kopfzeile(klasse, plan: p).hasSuffix("Stand " + Tag.heute.deutsch))

        let daten = try #require(Sitzplandruck.pdf(p, klasse: klasse))
        let quelle = try #require(CGDataProvider(data: daten as CFData))
        let pdf = try #require(CGPDFDocument(quelle))
        #expect(pdf.numberOfPages == 1)
        let kasten = try #require(pdf.page(at: 1)).getBoxRect(.mediaBox)
        #expect(Int(kasten.width) == 842 && Int(kasten.height) == 595)
        #expect(Sitzplanblatt(daten, mass: CGSize(width: 700, height: 500)) != nil)
        #expect(Sitzplanblatt(Data("kein PDF".utf8), mass: CGSize(width: 700, height: 500)) == nil)
    }

    @Test("Sitzplanansicht: Klick wählt, Ziehen verschiebt eingerastet, ⌥ frei, Kontextmenü-Weg entfernt")
    func ansicht() {
        let p = plan(4)
        let ansicht = Sitzplanansicht(plan: p, ton: Farbwelt.ton(0))
        var gemeldet: [Sitzplan] = []
        var handgriffe: [Sitzplanhandgriff] = []
        var auswahlen: [Set<String>] = []
        ansicht.beiAenderung = { neu, handgriff in
            gemeldet.append(neu)
            handgriffe.append(handgriff)
        }
        ansicht.beiAuswahl = { auswahlen.append($0) }
        // Ohne Fenster: die Fläche misst sich selbst.
        #expect(ansicht.intrinsicContentSize == NSSize(width: Sitzplanmasse.breite, height: Sitzplanmasse.hoehe))
        #expect(ansicht.isFlipped && ansicht.acceptsFirstResponder)
        // Bedienungshilfen ohne Fenster: nichts — mit Fenster je Tisch ein Element.
        #expect(ansicht.accessibilityChildren() == nil)
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500),
                               styleMask: [.titled], backing: .buffered, defer: true)
        fenster.contentView = ansicht
        let kinder = ansicht.accessibilityChildren() as? [NSAccessibilityElement]
        #expect(kinder?.count == 4 + 2, "vier Tische, Lehrertisch, Tafel")
        #expect(kinder?.first?.accessibilityLabel()?.hasPrefix("Tisch: Name 1") == true)
        ansicht.auswahl = [p.tische[0].id]
        ansicht.plan = p.verschoben([p.tische[0].id], um: CGPoint(x: 8, y: 0))
        #expect(ansicht.plan.tische[0].x == p.tische[0].x + 8)
        #expect(gemeldet.isEmpty && auswahlen.isEmpty, "von außen gesetzt heißt: nicht zurückgemeldet")

        // Tastatur (B06, B08): ⌫ entfernt die Auswahl, ⏎ ruft den Haken, ⌥⏎ öffnet das Namensfeld.
        var uebernommen = 0
        ansicht.beiUebernehmen = { uebernommen += 1 }
        func taste(_ code: UInt16, _ tasten: NSEvent.ModifierFlags = []) {
            guard let ereignis = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: tasten, timestamp: 0,
                                                  windowNumber: 0, context: nil, characters: "",
                                                  charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
            else { return }
            ansicht.keyDown(with: ereignis)
        }
        ansicht.auswahl = [p.tische[1].id, p.tische[2].id]
        taste(51)
        #expect(ansicht.plan.tische.count == 2 && gemeldet.last?.tische.count == 2 && ansicht.auswahl.isEmpty)
        #expect(handgriffe.last?.name == Schrittname.tischeEntfernen, "zwei Tische, und das Menü sagt es")
        taste(36)
        #expect(uebernommen == 1, "⏎ übernimmt über den Haken")
        ansicht.auswahl = [ansicht.plan.tische[0].id]
        taste(36, .option)
        #expect(ansicht.subviews.contains { $0 is NSTextField }, "⌥⏎ öffnet das Namensfeld")
    }

    @Test("E2466: „Löschen“ aus dem Menü „Bearbeiten“ entfernt im Sitzplan die Auswahl wie ⌫, in einem Schritt mit demselben Namen")
    func loeschenWieDieTaste() {
        let p = plan(4)
        let faelle: [(auswahl: Set<String>, name: String)] = [
            ([p.tische[0].id], Schrittname.tischEntfernen),
            ([p.tische[1].id, p.tische[2].id], Schrittname.tischeEntfernen),
            ([Sitzplan.lehrertischKennung], Schrittname.lehrertischEntfernen),
        ]
        for fall in faelle {
            let menue = Flaechenprobe(p), taste = Flaechenprobe(p)
            menue.ansicht.auswahl = fall.auswahl
            taste.ansicht.auswahl = fall.auswahl
            #expect(menue.loeschen(), "die Fläche nimmt den Befehl an")
            taste.ruecktaste()
            let erwartet = fall.auswahl.reduce(p) { $0.ohne($1) }
            #expect(menue.ansicht.plan == erwartet && taste.ansicht.plan == erwartet, "\(fall.name): genau die Auswahl ist fort")
            #expect(menue.schritte.map(\.name) == [fall.name] && taste.schritte.map(\.name) == [fall.name], "ein Schritt, derselbe Name")
            #expect(menue.gemeldet == [erwartet] && menue.ansicht.auswahl.isEmpty, "gemeldet, und nichts bleibt gewählt")
        }
    }

    @Test("E2466: Ohne Auswahl ändert „Löschen“ im Sitzplan nichts; beim Umbenennen gilt es dem Text im Feld")
    func loeschenOhneAuswahlUndBeimUmbenennen() throws {
        let p = plan(4)
        let probe = Flaechenprobe(p)
        #expect(probe.loeschen(), "die Fläche nimmt den Befehl an")
        #expect(probe.ansicht.plan == p && probe.schritte.isEmpty, "nichts gewählt, nichts geändert")
        probe.ansicht.auswahl = [p.tische[0].id]
        probe.ansicht.umbenennenBeginnen(p.tische[0].id)
        let feld = try #require(probe.ansicht.subviews.compactMap { $0 as? NSTextField }.first, "das Namensfeld steht")
        #expect(probe.fenster.firstResponder is NSTextView && feld.currentEditor()?.string == p.tische[0].name)
        #expect(probe.loeschen() && feld.currentEditor()?.string == "", "der gewählte Text ist fort")
        _ = probe.ansicht.tryToPerform(#selector(NSText.delete(_:)), with: nil)
        #expect(probe.ansicht.plan == p && probe.schritte.isEmpty, "der Tisch steht noch, auch wenn der Befehl die Fläche selbst träfe")
    }

    @Test("E40: Das Sitzplan-PDF trägt auf Wunsch ein Kennwort — ohne geht es nicht auf, mit schon")
    func pdfKennwort() throws {
        let klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        let p = plan(3, klasse: klasse.id)
        guard case .verschluesselt(let daten)? = Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: "geheimes-Kennwort") else {
            Issue.record("erwartet: verschlüsselt")
            return
        }
        let quelle = try #require(CGDataProvider(data: daten as CFData))
        let pdf = try #require(CGPDFDocument(quelle))
        #expect(pdf.isEncrypted && !pdf.isUnlocked)
        #expect(!pdf.unlockWithPassword("falsch"))
        #expect(pdf.unlockWithPassword("geheimes-Kennwort") && pdf.isUnlocked && pdf.numberOfPages == 1)
        let offen = try #require(Sitzplandruck.pdf(p, klasse: klasse))
        let offeneQuelle = try #require(CGDataProvider(data: offen as CFData))
        let offenesPdf = try #require(CGPDFDocument(offeneQuelle))
        #expect(!offenesPdf.isEncrypted)
        // Ein leeres Kennwort heißt kein Schutz: Das Sichern nimmt dann `pdf(_:klasse:)` (Z-AY3-03, -04).
    }

    @Test("B104 (E449): „Als PDF sichern …“ im Sitzplan fragt auch bei eingeschalteter Verschlüsselung nicht — gleich der Sichern-Dialog")
    func pdfOhneFrage() throws {
        let ort = try ordner("pdf-ohne-frage")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first)
        let gesichert = Zaehler()
        func sichern() {
            Sitzplandruck.alsPDFSichern(plan(3, klasse: klasse.id), klasse: klasse, speicher: s,
                                        sichern: { _, _, _ in gesichert.wert += 1 })
        }
        sichern()
        #expect(s.rueckfrage == nil && gesichert.wert == 1, "im Klartext gleich der Sichern-Dialog")
        #expect(Sitzplandruck.kennwortzusatz(fuer: s).gewaehltesKennwort == nil,
                "im Klartext ist der Kennwortschutz nicht vorgewählt")
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        try #require(s.verschluesselt)
        let meldungen = s.meldungen.count
        let toene = s.systemtoene
        sichern()
        // Auch eine Frage, die mangels sichtbaren Orts entfiele, ließe Ton und Hinweis zurück (E418).
        #expect(s.rueckfrage == nil && s.wartendeRueckfragen.isEmpty && s.systemtoene == toene
                && s.meldungen.count == meldungen, "verschlüsselt: keine Frage vorher")
        #expect(gesichert.wert == 2, "verschlüsselt: gleich der Sichern-Dialog")
        #expect(Sitzplandruck.kennwortzusatz(fuer: s).gewaehltesKennwort != nil,
                "verschlüsselt ist der Kennwortschutz vorgewählt")
    }

    @Test("B107 (E459): „Als PDF sichern …“ im Sitzplan, während am Blatt schon ein Bogen hängt — der Systemton, sonst nichts")
    func pdfUnterBogen() throws {
        let ort = try ordner("pdf-unter-bogen")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first)
        let gesichert = Zaehler()
        func sichern() {
            Sitzplandruck.alsPDFSichern(plan(3, klasse: klasse.id), klasse: klasse, speicher: s,
                                        sichern: { _, _, _ in gesichert.wert += 1 })
        }
        let toene = s.systemtoene
        // Der Druckbogen eines ⌘P hängt noch am Editor.
        s.bogenSichtbar = { true }
        sichern()
        #expect(gesichert.wert == 0, "kein zweiter Bogen — er verhallte und ließe sein Zusatzfenster verwaist stehen")
        #expect(s.systemtoene == toene + 1, "der Systemton, wie bei einer stehenden Rückfrage (E318)")
        s.bogenSichtbar = { false }
        sichern()
        #expect(gesichert.wert == 1 && s.systemtoene == toene + 1, "ohne Bogen gleich der Sichern-Dialog, ohne Ton")
        // Dieselbe Sperre vor dem Druck (⌘P) — geprüft an ihr selbst: Ein Druck im Prüfziel hielte die Suite an.
        s.bogenSichtbar = { true }
        s.rueckfrageSichtbar = { true }
        #expect(Sitzplandruck.gesperrt(s) && s.systemtoene == toene + 2,
                "Rückfrage und Bogen zugleich: gesperrt, genau ein Ton — die Rückfrage sperrt zuerst (E318)")
        s.rueckfrageSichtbar = { false }
        #expect(Sitzplandruck.gesperrt(s) && s.systemtoene == toene + 3, "nur der Bogen: gesperrt, ein Ton")
        s.bogenSichtbar = { false }
        #expect(!Sitzplandruck.gesperrt(s) && s.systemtoene == toene + 3, "frei: nicht gesperrt, kein Ton")
    }

    // ── v49: Behebungen nach den Reviews (JB1–JB3) ────────────────────────

    @Test("B01: jeder Zeilenwechsel trennt Namen — \\r, U+2028; ein eingesetzter Absatz wird beim Umbenennen eine Zeile")
    func zeilenwechsel() {
        let liste = Sitzplan.namenLesen("Anna\rBen\u{2028}Cem\r\n\nDana")
        #expect(liste.namen == ["Anna", "Ben", "Cem", "Dana"])
        #expect(liste.fehler.isEmpty)
        let zeilen = Sitzplan.namenLesen("A\n\n\n" + String(repeating: "x", count: 101))
        #expect(zeilen.fehler.first?.nummer == 4, "die Zeilennummer zählt leere Zeilen mit")
        let p = plan(2)
        #expect(p.umbenannt(p.tische[0].id, name: "Mia\r\nNeu  \n").tisch(p.tische[0].id)?.name == "Mia Neu")
    }

    @Test("B07: Ein Tisch über dem Lehrertisch ist das, was der Klick trifft")
    func trefferreihenfolge() throws {
        var p = plan(1)
        let lehrer = try #require(p.lehrertisch)
        p.tische[0].x = lehrer.x
        p.tische[0].y = lehrer.y
        #expect(p.element(bei: CGPoint(x: lehrer.x + 8, y: lehrer.y + 8)) == p.tische[0].id)
        #expect(p.element(bei: CGPoint(x: lehrer.x + Sitzplanmasse.lehrertischbreite - 4, y: lehrer.y + 8))
                == Sitzplan.lehrertischKennung)
    }

    @Test("B14/H01: Die Bilanz nennt, was das Lesen wegnahm oder änderte; ein unlesbarer Stempel wird geleert")
    func lesebilanz() throws {
        var tische: [[String: Any]] = (0..<41).map { ["id": "t-\($0)", "name": "N\($0)", "x": 40, "y": 336] }
        tische[0] = ["id": "t-0", "name": String(repeating: "q", count: 101), "x": 9999, "y": -50]
        tische[1] = ["id": "t-1", "name": "   ", "x": 0, "y": 0]
        tische[2] = ["id": "t-2", "name": "Bruch", "x": 12.7, "y": true]
        tische[3] = ["id": "t-2", "name": "Doppelt", "x": "x", "y": 8]
        tische[4] = ["id": "", "name": "Ohne Kennung", "x": 8, "y": 8]
        let roh: [String: Any] = ["typ": Sitzplandatei.typ, "version": 1, "plaene": [
            "k-eins": ["tische": tische, "lehrertisch": ["x": -100, "y": 9999], "geaendert": "gestern"],
            "": ["tische": []],
            "/böse": ["tische": []],
            "k-kaputt": "kein Objekt",
            "k-sauber": ["tische": [["id": "t-9", "name": "Sauber", "x": 96, "y": 336]],
                         "lehrertisch": NSNull(), "geaendert": "2026-09-12T10:00:00.000Z"],
        ]]
        let (gelesen, bilanz) = try Sitzplandatei.lesenMitBilanz(try JSONSerialization.data(withJSONObject: roh))
        #expect(gelesen.count == 2)
        #expect(bilanz.verworfeneKlassen == 3 && bilanz.verworfeneTische == 2 && bilanz.gekuerzteNamen == 1)
        #expect(bilanz.ersetzteKennungen == 2 && bilanz.bereinigteStempel == 1 && bilanz.geklemmteLagen == 4)
        #expect(bilanz.verlust && !bilanz.istLeer)
        #expect(bilanz.beschreibung.contains("3 Klassen") && bilanz.beschreibung.contains("1 Name gekürzt"))
        #expect(gelesen["k-eins"]?.geaendert == "" && gelesen["k-sauber"]?.geaendert == "2026-09-12T10:00:00.000Z")
        let sauber = try Sitzplandatei.lesenMitBilanz(try Sitzplandatei.schreiben(["k": plan(3, klasse: "k")]))
        #expect(sauber.bilanz.istLeer && !sauber.bilanz.verlust)
    }

    @Test("B14: Ein Dienst, der mit Verlust liest, meldet es und bewahrt das Original im Register")
    func dienstBereinigt() throws {
        let ort = try ordner("bereinigt")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let roh: [String: Any] = ["typ": Sitzplandatei.typ, "version": 1, "plaene": [
            "k-eins": ["tische": [["id": "t-1", "name": String(repeating: "q", count: 120), "x": 40, "y": 336],
                                  ["id": "t-2", "name": "", "x": 40, "y": 200]]]]]
        let original = try JSONSerialization.data(withJSONObject: roh)
        try original.write(to: ablage.sitzplaene)
        let dienst = Sitzplandienst(ablage: ablage)
        guard case .bereinigt(let anzahl, let bilanz, let kopie) = dienst.laden(stempel: "s1") else {
            Issue.record("erwartet bereinigt")
            return
        }
        #expect(anzahl == 1 && bilanz.gekuerzteNamen == 1 && bilanz.verworfeneTische == 1)
        #expect(kopie == "sitzplaene-bereinigt-s1.json")
        let bewahrt = try Data(contentsOf: ort.appendingPathComponent("sitzplaene-bereinigt-s1.json"))
        #expect(bewahrt == original)
        let register = try ablage.nebendateien().map(\.lastPathComponent)
        #expect(register == ["sitzplaene-bereinigt-s1.json"])
        #expect(dienst.plan(fuer: "k-eins")?.tische.count == 1)
    }

    @Test("B05/E43: „Versiegeln“ mit scheiterndem Schreiben meldet nicht „versiegelt“ — ungesichert; nachholen() holt es nach")
    func nachgeholtScheitert() throws {
        let ort = try ordner("nachholen")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        try Sitzplandatei.schreiben(["k-eins": plan(4)]).write(to: ablage.sitzplaene)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ort.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path) }
        let dienst = Sitzplandienst(ablage: ablage)
        guard case .klartextGefunden(1, _, kopie: nil) = dienst.oeffnen(mit: try tresor(), stempel: "s") else {
            Issue.record("erwartet klartextGefunden")
            return
        }
        dienst.klartextVersiegeln()
        #expect(dienst.ungesichert != nil && dienst.plan(fuer: "k-eins")?.tische.count == 4)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path)
        dienst.nachholen()
        let danach = try Data(contentsOf: ablage.sitzplaene)
        #expect(dienst.ungesichert == nil && Tresor.istBehaelter(danach))
    }

    @Test("B02/E38: Ohne Schreibrecht entsteht die Generation des Aufhebens nicht — zurückgenommen vor der Marke; bei gesperrtem Dienst abgewiesen")
    func aufhebenZurueckgenommen() async throws {
        let ort = try ordner("aufheben-speicher")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(5, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let tresor = try #require(s.tresor)
        let ablage = Ablage(ordner: ort)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ort.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path) }
        let ergebnis = s.verschluesselungAufheben()
        guard case .zurueckgenommen(let grund) = ergebnis.ablage else {
            Issue.record("erwartet zurückgenommen, war \(ergebnis.ablage)")
            return
        }
        #expect(grund.hasPrefix("der neue Stand ließ sich nicht anlegen: "), "\(grund)")
        #expect(s.tresor?.kennung == tresor.kennung && s.sitzplaene.quelle == .behaelter)
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)))
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.datei)))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path)

        // Gesperrter Dienst (Datei aus einer neueren Fassung): abgewiesen (E38 (a)).
        try Data("{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":9,\"plaene\":{}}".utf8).write(to: ablage.sitzplaene)
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ort))
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.verschluesselungsstand == .an && zweiter.sitzplaene.sperrgrund != nil)
        guard case .zurueckgenommen(let grund2) = zweiter.verschluesselungAufheben().ablage else {
            Issue.record("erwartet abgewiesen")
            return
        }
        // Aus einer neueren Fassung ohne „Nach einem Neustart erneut versuchen“ (H12, E1739).
        #expect(grund2.contains("nicht lesbar") && !NeuereFassungOhneStartzusagePruefungen.sagtEinenStartZu(grund2)
                && zweiter.tresor != nil, Comment(rawValue: grund2))
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.datei)), "die Ablage bleibt versiegelt")
    }

    @Test("H6, E1823: Nach einem Lesefehler nennt der Sperrhinweis die Wege eines späteren Starts, als eigenen Satz")
    func sperrhinweisNachLesefehler() throws {
        let ort = try ordner("sperrhinweis-lesefehler")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        try FileManager.default.createDirectory(at: ablage.sitzplaene, withIntermediateDirectories: false)
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let hinweisOderNil = s.sitzplaene.sperrhinweis
        let hinweis = try #require(hinweisOderNil)
        #expect(hinweis == "Die Sitzpläne sind gerade nicht verfügbar: „sitzplaene.json“ ist keine reguläre Datei. "
                + "Die App kann die Sitzpläne erst bei einem späteren Start lesen oder beiseitelegen.",
                Comment(rawValue: hinweis))
    }

    @Test("B03: Einschalten aus dem Klartext bei gesperrtem Dienst — eingeschaltet, die Datei bleibt liegen und wird benannt")
    func einschaltenBeiGesperrtemDienst() throws {
        let ort = try ordner("einschalten-gesperrt")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let alt = Data("{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":9,\"plaene\":{}}".utf8)
        try alt.write(to: ablage.sitzplaene)
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        #expect(s.sitzplaene.sperrgrund != nil)
        // Der Hinweis im ganzen Wortlaut (seit 2.9.7 nach RB5-5, E1703).
        let sperrgrundOderNil = s.sitzplaene.sperrgrund
        let sperrgrund = try #require(sperrgrundOderNil)
        let hinweisOderNil = s.sitzplaene.sperrhinweis
        let hinweis = try #require(hinweisOderNil)
        // Aus einer neueren Fassung ohne die Zusage — ein Neustart hilft dort nicht (H6, E1732).
        #expect(sperrgrund == "Die Sitzpläne stammen aus einer neueren Fassung der App (Fassung 9) — bitte die App "
                + "aktualisieren.", Comment(rawValue: sperrgrund))
        #expect(hinweis == "Die Sitzpläne sind gerade nicht verfügbar: Die Sitzpläne stammen aus einer neueren Fassung "
                + "der App (Fassung 9) — bitte die App aktualisieren.", Comment(rawValue: hinweis))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        let ergebnis = s.verschluesselungEinschalten()
        #expect(ergebnis.ablage == .geschrieben)
        guard case .offen(let grund) = ergebnis.sitzplaene else {
            Issue.record("erwartet offen, war \(ergebnis.sitzplaene)")
            return
        }
        #expect(grund == "Die Sitzpläne liegen noch im Klartext: Die Sitzpläne stammen aus einer neueren Fassung der App "
                + "(Fassung 9) — bitte die App aktualisieren. Sobald sie sich lesen lassen, fragt die App beim Start, ob sie "
                + "versiegelt oder beiseitegelegt werden.", "\(grund)")
        let liegt = try Data(contentsOf: ablage.sitzplaene)
        #expect(liegt == alt, "unangetastet")
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.datei)))
    }

    @Test("B09/E47: unveränderbare Sitzpläne oder Lesezeichen — die Passphrase ändert sich nicht, nichts trägt zwei Hüllen; danach gelingt es, ein Stand")
    func huelleInEinemStand() async throws {
        let ort = try ordner("huelle")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(6, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        s.jetztSichern()
        let ablage = Ablage(ordner: ort)
        let dateien = [ablage.sitzplaene, ablage.lesezeichen]
        for datei in dateien { try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: datei.path) }
        defer { for datei in dateien { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: datei.path) } }
        let neu = "Ein ganz anderer Satz"
        let abgewiesen = try s.passphraseAendern(alt: passphrase, neu: neu)
        guard case .zurueckgenommen(let grund) = abgewiesen.ablage else {
            Issue.record("erwartet zurückgenommen, war \(abgewiesen.ablage)")
            return
        }
        #expect(grund.contains("nicht ersetzen"), "\(grund)")
        // Alles trägt noch die alte Hülle — auch die Ablage.
        for datei in dateien + [ablage.datei] {
            _ = try Tresor.oeffnen(kopf: try kopf(datei), passphrase: passphrase)
        }
        for datei in dateien { try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: datei.path) }

        #expect(try s.passphraseAendern(alt: passphrase, neu: neu).ablage == .geschrieben)
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ort))
        let uhr = Stelluhr()
        zweiter.takt = uhr
        defer { uhr.abraeumen() }
        zweiter.starten()
        await zweiter.entsperren(passphrase: neu)
        // Was ohne Frist ansteht, läuft (etwa Vorgemerktes nach dem Blatt „Planung entsperren“) — geprüft vor und nach jedem Ereignis.
        let gesagt = await uhr.vorruecken(bis: {
            zweiter.meldungen.contains { $0.text.contains("neu versiegelt") || $0.text.contains("ließen sich nicht öffnen") }
        }, hoechstens: .zero)
        #expect(!gesagt, "auch nicht kurz gesagt")
        #expect(zweiter.verschluesselungsstand == .an && zweiter.sitzplan(fuer: klasse)?.tische.count == 6)
        for datei in dateien + [ablage.datei, ablage.vorherigeFassung] {
            let k = try kopf(datei)
            #expect(throws: Tresorfehler.self, "\(datei.lastPathComponent) öffnet mit der alten Passphrase") {
                try Tresor.oeffnen(kopf: k, passphrase: passphrase)
            }
            _ = try Tresor.oeffnen(kopf: k, passphrase: neu)
        }
        #expect(!zweiter.meldungen.contains { $0.text.contains("neu versiegelt") || $0.text.contains("ließen sich nicht öffnen") },
                "\(zweiter.meldungen.map(\.text))")
    }

    @Test("B10: Ein Sitzplan, den die Platte nicht trägt, hält das Beenden auf — jetztSichern holt ihn nach")
    func beendenWaechter() throws {
        let ort = try ordner("beenden")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        s.jetztSichern()
        let klasse = try #require(s.planung?.klassen.first?.id)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ort.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path) }
        #expect(s.sitzplanUebernehmen(plan(3, klasse: klasse)) != nil)
        #expect(s.verlustDroht && !s.beendenBeiLetztemFenster)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path)
        s.jetztSichern()
        #expect(s.sitzplaene.ungesichert == nil && !s.verlustDroht)
        #expect(FileManager.default.fileExists(atPath: Ablage(ordner: ort).sitzplaene.path))
    }

    @Test("Der Grund für ein Skript folgt dem Stand: Ein gesperrter Sitzplan nennt die Sitzpläne (Z-AS4-05)")
    func verlustgrundAusDemStandSitzplaene() throws {
        let ort = try ordner("grund-sitzplaene")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        s.jetztSichern()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplaene.schreibsperre = { "eine Prüfsperre" }
        defer { s.sitzplaene.schreibsperre = nil }
        #expect(s.sitzplanUebernehmen(plan(3, klasse: klasse)) != nil && s.verlustDroht)
        #expect(s.verlustgrundJetzt == "Die Sitzpläne ließen sich nicht sichern; das Beenden wartet auf eine Antwort.",
                Comment(rawValue: s.verlustgrundJetzt))
    }

    @Test("E41: Sitzpläne ohne Klasse räumt der Speicher auf — mit Rettungskopie im Register")
    func verwaisteAufgeraeumt() throws {
        let ort = try ordner("verwaist")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(2, klasse: klasse))
        s.sitzplaene.setzen(plan(3, klasse: "k-fort"), fuer: "k-fort")
        #expect(s.sitzplaene.plaene.count == 2)
        s.sitzplaeneAufraeumen()
        #expect(Set(s.sitzplaene.plaene.keys) == [klasse])
        let ablage = Ablage(ordner: ort)
        let kopien = try ablage.nebendateien().map(\.lastPathComponent).filter { $0.hasPrefix("sitzplaene-verwaist-") }
        #expect(kopien.count == 1)
        let gerettet = try Sitzplandatei.lesen(try Data(contentsOf: ort.appendingPathComponent(kopien[0])))
        #expect(gerettet["k-fort"]?.tische.count == 3)
        #expect(s.meldungen.last?.text.contains("ohne Klasse") == true)
        s.sitzplaeneAufraeumen()
        let registerDanach = try ablage.nebendateien()
        #expect(registerDanach.count == 1, "nichts mehr zu tun")
    }

    @Test("B02/E47: unveränderbare Ablage beim Einschalten — zurückgenommen vor der Marke, die Sitzpläne blieben im Klartext")
    func ruecknahmeEinschalten() throws {
        let ort = try ordner("ruecknahme")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        s.jetztSichern()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(4, klasse: klasse))
        let ablage = Ablage(ordner: ort)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: ablage.datei.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: ablage.datei.path) }
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        let ergebnis = s.verschluesselungEinschalten()
        guard case .zurueckgenommen = ergebnis.ablage else {
            Issue.record("erwartet zurückgenommen, war \(ergebnis.ablage)")
            return
        }
        #expect(s.tresor == nil && s.sitzplaene.quelle == .klartext)
        #expect(!Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)))
        #expect(ergebnis.sitzplaene != .erledigt)
        #expect(s.sitzplan(fuer: klasse)?.tische.count == 4)
    }

    // ── v50: Behebungen nach der externen Review an v49 (KB1–KB6) ─────────

    @Test("B17: Die Rücknahme-Meldung nennt die Sitzpläne")
    func ruecknahmeMeldung() throws {
        let s = Planungsspeicher(vorschau: try planung())
        s.schutzMelden(Planungsspeicher.Schutzergebnis(ablage: .zurueckgenommen("die Platte ist voll"),
                                                       sitzplaene: .offen("Die Sitzpläne liegen noch im Klartext (x).")),
                       getan: "Verschlüsselung aufgehoben", nichtGetan: "Verschlüsselung nicht aufgehoben")
        let text = s.meldungen.last?.text ?? ""
        #expect(text.contains("nicht aufgehoben: Die Platte ist voll") && text.contains(" Die Sitzpläne liegen noch im Klartext (x)."))
    }

    @Test("B23: Eine Tischliste, die keine ist, verwirft den Plan und zählt ihn; ein Lehrertisch falscher Form wird benannt; fehlende Schlüssel bleiben gültig")
    func falscheForm() throws {
        let roh: [String: Any] = ["typ": Sitzplandatei.typ, "version": 1, "plaene": [
            "k-eins": ["tische": ["a": 1]],
            "k-zwei": ["tische": "x"],
            "k-drei": ["tische": [["id": "t-1", "name": "Mia", "x": 40, "y": 336]], "lehrertisch": "oben"],
            "k-vier": [String: Any]()]]
        let (plaene, bilanz) = try Sitzplandatei.lesenMitBilanz(try JSONSerialization.data(withJSONObject: roh))
        #expect(Set(plaene.keys) == ["k-drei", "k-vier"])
        #expect(bilanz.verworfeneKlassen == 2 && bilanz.verworfeneFelder == 1 && bilanz.verlust)
        #expect(plaene["k-vier"]?.tische.isEmpty == true)
        let drei = try #require(plaene["k-drei"])
        #expect(drei.lehrertisch == nil)
        #expect(bilanz.beschreibung.contains("Feld ohne lesbare Form"))
    }

    @Test("E46: scheitert die Rettungskopie, geht nichts über das Original — bis die Kopie liegt")
    func kopieScheitert() throws {
        let ort = try ordner("kopie")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let roh: [String: Any] = ["typ": Sitzplandatei.typ, "version": 1, "plaene": [
            "k-eins": ["tische": [["id": "t-1", "name": String(repeating: "q", count: 120), "x": 40, "y": 336]]]]]
        let original = try JSONSerialization.data(withJSONObject: roh)
        try original.write(to: ablage.sitzplaene)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ort.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path) }
        let dienst = Sitzplandienst(ablage: ablage)
        guard case .bereinigt(let anzahl, _, let kopie) = dienst.laden(stempel: "s2") else {
            Issue.record("erwartet bereinigt")
            return
        }
        #expect(anzahl == 1 && kopie == nil && dienst.ausstehendeKopie == "sitzplaene-bereinigt-s2.json")
        #expect(dienst.setzen(plan(2), fuer: "k-zwei")?.contains("noch nicht bewahrt") == true)
        let unangetastet = try Data(contentsOf: ablage.sitzplaene)
        #expect(unangetastet == original, "das Original liegt unangetastet")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ort.path)
        dienst.nachholen()
        #expect(dienst.ungesichert == nil && dienst.ausstehendeKopie == nil)
        let bewahrt = try Data(contentsOf: ort.appendingPathComponent("sitzplaene-bereinigt-s2.json"))
        #expect(bewahrt == original)
        let geschrieben = try Sitzplandatei.lesen(try Data(contentsOf: ablage.sitzplaene))
        #expect(geschrieben.count == 2)
    }

    @Test("E43: Klartext neben der versiegelten Planung wird nicht still übernommen — Versiegeln oder Beiseitelegen")
    func klartextGefunden() throws {
        let ort = try ordner("klartext-frage")
        defer { aufraeumen(ort) }
        let ablage = Ablage(ordner: ort)
        let original = try Sitzplandatei.schreiben(["k-eins": plan(4)])
        try original.write(to: ablage.sitzplaene)
        let t = try tresor()
        let dienst = Sitzplandienst(ablage: ablage)
        guard case .klartextGefunden(let anzahl, let bilanz, let kopie) = dienst.oeffnen(mit: t, stempel: "s") else {
            Issue.record("erwartet klartextGefunden")
            return
        }
        #expect(anzahl == 1 && bilanz.istLeer && kopie == nil)
        // Bis zur Antwort trägt die Sitzung die Pläne nicht (E1544); ein Plan lässt sich nicht setzen, die Datei bleibt.
        #expect(dienst.klartextUnbestaetigt && dienst.schreibbar && dienst.plan(fuer: "k-eins") == nil && !dienst.hatPlaene)
        #expect(dienst.setzen(plan(2), fuer: "k-zwei") == Sitzplandienst.unbestaetigtHinweis && dienst.ungesichert == nil)
        let vorher = try Data(contentsOf: ablage.sitzplaene)
        #expect(vorher == original, "noch nichts geschrieben")
        dienst.klartextVersiegeln()
        #expect(!dienst.klartextUnbestaetigt && dienst.ungesichert == nil)
        #expect(dienst.plan(fuer: "k-eins")?.tische.count == 4 && dienst.plaene.count == 1, "erst die Antwort nimmt die Pläne auf")
        let nachher = try Data(contentsOf: ablage.sitzplaene)
        #expect(Tresor.istBehaelter(nachher))

        // Beiseitelegen: Die Datei wandert ins Register, die Pläne sind leer.
        try original.write(to: ablage.sitzplaene)
        let zweiter = Sitzplandienst(ablage: ablage)
        guard case .klartextGefunden = zweiter.oeffnen(mit: t, stempel: "s") else {
            Issue.record("erwartet klartextGefunden")
            return
        }
        #expect(zweiter.klartextBeiseitelegen(stempel: "s3") == "sitzplaene-unerwartet-s3.json")
        #expect(!zweiter.klartextUnbestaetigt && zweiter.plan(fuer: "k-eins") == nil && !zweiter.hatPlaene)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
        let beiseite = try Data(contentsOf: ort.appendingPathComponent("sitzplaene-unerwartet-s3.json"))
        #expect(beiseite == original)
        let register = try ablage.nebendateien().map(\.lastPathComponent)
        #expect(register.contains("sitzplaene-unerwartet-s3.json"))
    }

    @Test("E43: „Versiegeln“ und „Beiseitelegen“ wirken erst nach dem Schließen des Alerts — „Versiegeln“ füllt die Sitzpläne der Hauptfläche (B95, Z-AU4-02, E1544)")
    func klartextAntwortNachDemSchliessen() async throws {
        let ort = try ordner("klartext-schliessen")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(3, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let ablage = Ablage(ordner: ort)
        let klartext = try Sitzplandatei.schreiben([klasse: plan(3, klasse: klasse)])
        // Versiegeln.
        try klartext.write(to: ablage.sitzplaene)
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ort))
        let uhrZweiter = Stelluhr()
        zweiter.takt = uhrZweiter
        defer { uhrZweiter.abraeumen() }
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.rueckfrage?.bestaetigung == "Versiegeln")
        antwortenBeiHaengendemAlert(zweiter)
        #expect(zweiter.sitzplaene.klartextUnbestaetigt && zweiter.sitzplan(fuer: klasse) == nil,
                "im Klick noch nicht versiegelt und noch nicht in der Sitzung")
        let versiegelt = await uhrZweiter.vorruecken(bis: { !zweiter.sitzplaene.klartextUnbestaetigt }, hoechstens: .seconds(1))
        try #require(versiegelt, "nach dem Schließen versiegelt")
        #expect(zweiter.sitzplan(fuer: klasse)?.tische.count == 3, "erst jetzt trägt die Sitzung den Plan (E1544)")
        // Beiseitelegen.
        try klartext.write(to: ablage.sitzplaene)
        let dritter = Planungsspeicher(ablage: Ablage(ordner: ort))
        let uhrDritter = Stelluhr()
        dritter.takt = uhrDritter
        defer { uhrDritter.abraeumen() }
        dritter.starten()
        await dritter.entsperren(passphrase: passphrase)
        #expect(dritter.rueckfrage?.ablehnung == "Beiseitelegen")
        antwortenBeiHaengendemAlert(dritter, false)
        #expect(dritter.sitzplaene.klartextUnbestaetigt, "im Klick noch nicht beiseitegelegt")
        let beiseitegelegt = await uhrDritter.vorruecken(bis: { !dritter.sitzplaene.klartextUnbestaetigt }, hoechstens: .seconds(1))
        try #require(beiseitegelegt, "nach dem Schließen beiseitegelegt")
        #expect(dritter.sitzplan(fuer: klasse) == nil, "beiseitegelegt trägt die Sitzung keinen Plan")
    }

    @Test("F103-09 Teil 4, N1: Die Rückfrage zu Sitzplänen im Klartext steht ohne die Rolle „Abbrechen“ — ⎋ legt nichts beiseite; die Rückfrage zu Rettungskopien behält „Liegen lassen“ als Abbrechen (A5, E1862, E1893)")
    func f10309SitzplanfrageOhneAbbrechen() async throws {
        let ort = try ordner("f10309-ohne-abbrechen")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(3, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let ablage = Ablage(ordner: ort)
        try Sitzplandatei.schreiben([klasse: plan(3, klasse: klasse)]).write(to: ablage.sitzplaene)
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ort))
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        let frage = try #require(zweiter.rueckfrage, "die Rückfrage zu den Sitzplänen steht")
        #expect(frage.bestaetigung == "Versiegeln" && frage.ablehnung == "Beiseitelegen" && frage.weitere == nil)
        #expect(frage.ohneAbbrechen, "ohne Abbrechen: ⎋ wählt nichts, „Versiegeln“ bleibt der Standardknopf")
        // Die Rückfrage zu Rettungskopien: ⎋ bleibt „Liegen lassen“ — die Übersicht lässt die Wahl nachholen (RS-F12).
        try Data("{\"alt\":true}".utf8).write(to: ort.appending(component: "archiv-x.json"))
        s.rettungskopienFragen(["archiv-x.json"], unlesbar: [], ort: .hauptansicht)
        let zweite = try #require(s.rueckfrage, "die Rückfrage zu den Rettungskopien steht — \(s.meldungen.map(\.text))")
        #expect(zweite.ablehnung == "Liegen lassen" && !zweite.ohneAbbrechen, "dort bleibt ⎋ „Liegen lassen“ (E1862)")
    }

    @Test("E43: Der Speicher fragt beim Entsperren nach dem Klartext — „Versiegeln“ schreibt den Behälter, „Beiseitelegen“ legt ihn ins Register")
    func klartextRueckfrage() async throws {
        let ort = try ordner("klartext-speicher")
        defer { aufraeumen(ort) }
        let s = try speicher(ablage: ort)
        s.sitzplaeneLaden()
        let klasse = try #require(s.planung?.klassen.first?.id)
        s.sitzplanUebernehmen(plan(3, klasse: klasse))
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let ablage = Ablage(ordner: ort)
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)))
        // Wie nach einem Einschalten, dessen Sitzplan-Schreiben liegen blieb: Klartext daneben.
        let klartext = try Sitzplandatei.schreiben([klasse: plan(3, klasse: klasse)])
        try klartext.write(to: ablage.sitzplaene)

        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ort))
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        let frage = try #require(zweiter.rueckfrage)
        #expect(frage.ort == .hauptansicht && frage.bestaetigung == "Versiegeln" && frage.ablehnung == "Beiseitelegen")
        #expect(frage.text == "1 Sitzplan liegt im Klartext neben der versiegelten Planung. Jetzt versiegeln oder "
                + "beiseitelegen?\n\nVersiegelt gehört er zu dieser Planung. Beiseitegelegtes bleibt als Rettungskopie "
                + "neben der Planung.", "der Wortlaut aus E1540 — \(frage.text)")
        #expect(zweiter.sitzplan(fuer: klasse) == nil, "bis zur Antwort trägt die Sitzung die Pläne nicht (E1544)")
        let vorAntwort = try Data(contentsOf: ablage.sitzplaene)
        #expect(!Tresor.istBehaelter(vorAntwort), "vor der Antwort wird nicht geschrieben")
        zweiter.rueckfrageBeantworten(true)
        #expect(zweiter.rueckfrage == nil && !zweiter.sitzplaene.klartextUnbestaetigt)
        #expect(zweiter.sitzplan(fuer: klasse)?.tische.count == 3, "erst die Antwort nimmt die Pläne auf")
        let nachAntwort = try Data(contentsOf: ablage.sitzplaene)
        #expect(Tresor.istBehaelter(nachAntwort))
        #expect(zweiter.meldungen.last?.text.contains("jetzt versiegelt") == true)

        try klartext.write(to: ablage.sitzplaene)
        let dritter = Planungsspeicher(ablage: Ablage(ordner: ort))
        dritter.starten()
        await dritter.entsperren(passphrase: passphrase)
        #expect(dritter.rueckfrage != nil)
        dritter.rueckfrageBeantworten(false)
        #expect(dritter.sitzplan(fuer: klasse) == nil && !dritter.sitzplaene.hatPlaene)
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
        let register = try ablage.nebendateien().map(\.lastPathComponent)
        #expect(register.contains { $0.hasPrefix("sitzplaene-unerwartet-") })
        #expect(dritter.meldungen.last?.text.contains("beiseitegelegt") == true)
    }

    @Test("E45, E872 c: das PDF-Kennwort wie bei der Rückmeldungsliste — 12 bis 32 Zeichen, nur ASCII, nicht nur Leerraum, keine Steuerzeichen; nichts gekürzt")
    func pdfKennwortGrenzen() throws {
        #expect(Sitzplandruck.kennwortEinwand("geheimes-Kennwort") == nil)
        #expect(Sitzplandruck.kennwortEinwand("geheim") == "Das Kennwort braucht mindestens 12 Zeichen.")
        #expect(Sitzplandruck.kennwortEinwand(String(repeating: " ", count: 12)) == "Ein Kennwort nur aus Leerzeichen gilt nicht.")
        // Nachgestellt 27.10.2026 (R86-03): Core Graphics kürzt an einer NUL — „abc⟨NUL⟩def“ ging mit „abc“ auf,
        // „⟨NUL⟩abc“ ohne Kennwort.
        #expect(Sitzplandruck.kennwortEinwand("abc\u{0}defghijklm") == "Das Kennwort darf keine Steuerzeichen enthalten.")
        #expect(Sitzplandruck.kennwortEinwand("\u{0}abcdefghijklm") == "Das Kennwort darf keine Steuerzeichen enthalten.")
        #expect(Sitzplandruck.kennwortEinwand("abcdef\tghijklm") == "Das Kennwort darf keine Steuerzeichen enthalten.")
        #expect(Sitzplandruck.kennwortEinwand("Straßenbahnlinie")?.contains("ASCII") == true)
        #expect(Sitzplandruck.kennwortEinwand(String(repeating: "🙂", count: 12))?.contains("ASCII") == true)
        // Eine Regel an einer Stelle — die Rückmeldungsliste sagt dasselbe (E872 c).
        for k in ["geheim", "geheimes-Kennwort", "abc\u{0}defghijklm", "Straßenbahnlinie", String(repeating: "a", count: 33)] {
            #expect(Listensatz.kennwortEinwand(k) == Sitzplandruck.kennwortEinwand(k), Comment(rawValue: k))
        }
        let einunddreissig = String(repeating: "a", count: 31)
        let zweiunddreissig = einunddreissig + "b"
        let dreiunddreissig = zweiunddreissig + "c"
        #expect(Sitzplandruck.kennwortEinwand(einunddreissig) == nil)
        #expect(Sitzplandruck.kennwortEinwand(zweiunddreissig) == nil)
        #expect(Sitzplandruck.kennwortEinwand(dreiunddreissig)?.contains("32") == true)
        let klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        let p = plan(3, klasse: klasse.id)
        #expect(Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: "Straßenbahnlinie")
                == .abgewiesen(Sitzplandruck.kennwortEinwand("Straßenbahnlinie") ?? ""), "kein PDF mit anderem Schutz als gedacht")
        #expect(Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: dreiunddreissig)
                == .abgewiesen(Sitzplandruck.kennwortEinwand(dreiunddreissig) ?? ""))
        guard case .verschluesselt(let daten)? = Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: zweiunddreissig) else {
            Issue.record("erwartet: verschlüsselt mit 32 Zeichen")
            return
        }
        let quelle = try #require(CGDataProvider(data: daten as CFData))
        let pdf = try #require(CGPDFDocument(quelle))
        #expect(pdf.isEncrypted && !pdf.unlockWithPassword(einunddreissig), "die ersten 31 Zeichen genügen nicht")
        #expect(pdf.unlockWithPassword(zweiunddreissig))
    }

    @Test("E872 c, E886: Das Sitzplan-PDF mit Kennwort entsteht nur, wenn die Nachprüfung es trägt; der Hinweis im Zusatz")
    func geschuetztesPDF() throws {
        let klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        let p = plan(3, klasse: klasse.id)
        guard case .verschluesselt(let daten)? = Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: "geheimes-Kennwort") else {
            Issue.record("erwartet: verschlüsselt")
            return
        }
        // Unabhängig von der Nachprüfung gelesen: zu ohne, zu mit einem Zeichen weniger, offen mit dem Kennwort.
        let quelle = try #require(CGDataProvider(data: daten as CFData))
        let dokument = try #require(CGPDFDocument(quelle))
        #expect(dokument.isEncrypted && !dokument.isUnlocked && !dokument.unlockWithPassword("geheimes-Kennwor"))
        #expect(dokument.unlockWithPassword("geheimes-Kennwort"))
        // Trägt die Nachprüfung nicht, entsteht kein PDF — mit dem Grund nach E886.
        let ohne = Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: "geheimes-Kennwort", belegt: { _, _ in false })
        #expect(ohne == .abgewiesen("Es ließ sich nicht wie verlangt verschlüsseln.")
                && Sitzplandruck.nichtGeschrieben(Sitzplandruck.nichtVerschluesselt)
                    == "Das PDF wurde nicht geschrieben: Es ließ sich nicht wie verlangt verschlüsseln.", "E897")
        // AES am Sitzplan-PDF selbst, nicht über die Nachprüfung (Z-AY3N-04): der Verschlüsselungseintrag wie bei der Liste.
        let roh = String(decoding: daten, as: Unicode.ASCII.self)
        let eintrag = try #require(roh.range(of: #"/Filter\s*/Standard[\s\S]*?endobj"#, options: .regularExpression)
            .map { String(roh[$0]) })
        for muster in [#"/V\s+4\b"#, #"/R\s+4\b"#, #"/CFM\s*/AESV2"#, #"/Length\s+128\b"#] {
            #expect(eintrag.range(of: muster, options: .regularExpression) != nil, "\(muster)")
        }
        #expect(Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: "abc\u{0}defghijklm")
                == .abgewiesen("Das Kennwort darf keine Steuerzeichen enthalten."))
        #expect(Sitzplandruck.geschuetztesPDF(p, klasse: klasse, kennwort: "geheim")
                == .abgewiesen("Das Kennwort braucht mindestens 12 Zeichen."))
        #expect(Sitzplandruck.kennwortHinweis == "Mindestens 12, höchstens 32 Zeichen, nur ASCII — keine Umlaute, kein ß. "
                + "Die App merkt sich das Kennwort nicht; das Kennwort bitte getrennt vom PDF weitergeben.")
        // Satz eins und drei wie im Fuß der Rückmeldungsliste — eine Regel, ein Wortlaut (H2-05).
        let saetze = Sitzplandruck.kennwortHinweis.split(separator: "kein ß. ", maxSplits: 1).map(String.init)
        #expect(saetze.count == 2 && Rueckmeldungslistenbogen.kennwortFuss.hasPrefix(saetze[0] + "kein ß. ")
                && Rueckmeldungslistenbogen.kennwortFuss.hasSuffix(saetze[1]), Comment(rawValue: "\(saetze)"))
        // Der Zusatz zeigt ihn: nur Text, ganz sichtbar in seinem Rahmen (Z-AY3-02, -06).
        let zusatz = Sitzplandruck.Kennwortzusatz(vorgewaehlt: true)
        let hinweis = zusatz.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == Sitzplandruck.kennwortHinweis }
        // „das PDF“ auch im Feld und für VoiceOver (E897).
        #expect(zusatz.subviews.compactMap { $0 as? NSTextField }.contains {
            $0.placeholderString == "für das PDF" && $0.accessibilityLabel() == "Kennwort für das PDF"
        }, "Platzhalter und VoiceOver")
        #expect(hinweis != nil, "der Hinweis steht im Zusatz")
        if let hinweis {
            let noetig = hinweis.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: hinweis.frame.width, height: 1000)).height ?? .infinity
            #expect(!hinweis.isSelectable && !hinweis.isEditable && noetig <= hinweis.frame.height,
                    "nicht wählbar, \(noetig) pt nötig, \(hinweis.frame.height) pt Platz")
        }
    }

    @Test("Z-AY3N-01: 32 Zeichen mit „(“ am Ende sind regelgerecht — ein PDF bei Sitzplan und Liste, obwohl die ersten 31 nach dem Auffüllen der Norm denselben Schlüssel geben")
    func zweiunddreissigMitKlammer() {
        let kennwort = String(repeating: "a", count: 31) + "("
        #expect(Sitzplandruck.kennwortEinwand(kennwort) == nil)
        let klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        let sitzplan = Sitzplandruck.geschuetztesPDF(plan(3, klasse: klasse.id), klasse: klasse, kennwort: kennwort)
        if case .verschluesselt? = sitzplan {} else { Issue.record("Sitzplan: \(String(describing: sitzplan))") }
        let liste = Liste(kopf: ["6b", "Chemie", "Probe"], namensspalte: "Name", spalten: [.init(titel: "Eins")],
                          zeilen: [.init(name: "Abel, Anna", zellen: ["x"])], legende: [])
        let ausgabe = Listensatz.pdf(liste, kennwort: kennwort)
        if case .verschluesselt = ausgabe {} else { Issue.record("Liste: \(ausgabe)") }
        // Ein Leerzeichen am Ende ist regelgerecht und kommt unverändert an — sonst lehnte die Probe es ab.
        let mitLeer = "geheimes-Kennwort "
        let leerAmEnde = Sitzplandruck.geschuetztesPDF(plan(3, klasse: klasse.id), klasse: klasse, kennwort: mitLeer)
        if case .verschluesselt? = leerAmEnde {} else { Issue.record("Leerzeichen am Ende: \(String(describing: leerAmEnde))") }
    }

    @Test("Z-AY3-01: Die Nachprüfung belegt „offen mit genau diesem Kennwort“ — ein PDF, das schon mit einem kürzeren aufgeht, fällt durch")
    func nachpruefungGenau() throws {
        // An der Regel vorbei geschrieben: Core Graphics kürzt das Kennwort an der NUL auf „abc“ (nachgestellt, R86-03).
        let kennwort = "abc\u{0}defghijklm"
        let daten = try Self.rohGeschuetzt(kennwort)
        let quelle = try #require(CGDataProvider(data: daten as CFData))
        let dokument = try #require(CGPDFDocument(quelle))
        #expect(dokument.isEncrypted && dokument.unlockWithPassword("abc"), "die Kürzung, wie nachgestellt")
        // Dasselbe PDF besteht jede übrige Schranke, und es geht mit dem ganzen Kennwort auf (Z-AY3N-02) — das Nein unten
        // kommt also allein aus der Probe mit dem Anfang.
        #expect(Listensatz.verschluesselungBelegt(daten, kennwort: "abc"), "AES, zu ohne, offen mit genau „abc“")
        #expect(CGPDFDocument(quelle).map { $0.unlockWithPassword(kennwort) } == true)
        #expect(!Listensatz.verschluesselungBelegt(daten, kennwort: kennwort), "geht schon mit „abc“ auf — nicht belegt")
        // Die Grenzfälle, in denen der Anfang die NUL nicht mehr enthält (Z-AY3N2-01): NUL am Ende im üblichen Zweig,
        // NUL an Stelle 31 vor „(“ im Zweig der Ausnahme — beide Male ist der Anfang genau das gekürzte Kennwort.
        for k in [String(repeating: "a", count: 13) + "\u{0}", String(repeating: "a", count: 30) + "\u{0}("] {
            #expect(!Listensatz.verschluesselungBelegt(try Self.rohGeschuetzt(k), kennwort: k), "\(k.utf8.count) Byte")
        }
        // Nur ein Eigentümerkennwort: Das PDF geht ohne Kennwort auf — nicht belegt (H2-06).
        let nurEigentuemer = try Self.rohGeschuetzt("geheimes-Kennwort", benutzer: "")
        let offen = try #require(CGDataProvider(data: nurEigentuemer as CFData).flatMap(CGPDFDocument.init))
        // Gemessen 28.10.2026: verschlüsselt, ohne Kennwort offen; mit dem Kennwort offen, mit dem Anfang an einem frischen
        // Dokument zu — das Nein kommt also allein aus der Schranke `!isUnlocked` (Z-AY9N-04).
        #expect(offen.isEncrypted && offen.isUnlocked, "so schreibt Core Graphics es: verschlüsselt, ohne Kennwort offen")
        #expect(!Listensatz.verschluesselungBelegt(nurEigentuemer, kennwort: "geheimes-Kennwort"))
    }

    /// Ein PDF an der Regel vorbei mit `kennwort` geschützt, wie Core Graphics es schreibt — eine leere Seite.
    /// `benutzer`: ein anderes Benutzerkennwort als das des Eigentümers (`""`: ohne).
    static func rohGeschuetzt(_ kennwort: String, benutzer: String? = nil) throws -> Data {
        var kasten = CGRect(x: 0, y: 0, width: 200, height: 200)
        let puffer = NSMutableData()
        let schutz: [CFString: Any] = [kCGPDFContextUserPassword: benutzer ?? kennwort, kCGPDFContextOwnerPassword: kennwort,
                                       kCGPDFContextEncryptionKeyLength: 128]
        let verbraucher = try #require(CGDataConsumer(data: puffer))
        let seite = try #require(CGContext(consumer: verbraucher, mediaBox: &kasten, schutz as CFDictionary))
        seite.beginPDFPage(nil)
        seite.endPDFPage()
        seite.closePDF()
        return puffer as Data
    }

    // ── G110-05 (seit 3.0.3): Nach dem Kürzen kein Leerzeichen am Ende ────

    @Test("G110-05: Legt das Kürzen ein Leerzeichen am Ende frei, fällt es weg: Der Plan lässt sich sichern und kommt gleich zurück, auch aus der Datei")
    func gekuerzterNameOhneLeerzeichen() async throws {
        let stamm = String(repeating: "a", count: Kennwerte.maxSitzplatzname - 1)
        let lang = stamm + " Beispiel"
        #expect(Sitzplan.bereinigterName(lang) == stamm)
        #expect(Sitzplan.bereinigterName(stamm + "bcd") == stamm + "b", "ohne Leerzeichen an der Grenze wie bisher")
        #expect(Sitzplan.bereinigterName(" Anna  Muster ") == "Anna  Muster", "ein kurzer Name wie bisher")

        // Am Tisch eingesetzt: Beide Pläne lassen sich schreiben und kommen gleich zurück.
        let drei = plan(3)
        let plaene = ["k-eins": drei.umbenannt(drei.tische[1].id, name: lang), "k-zwei": plan(2, klasse: "k-zwei")]
        #expect(plaene["k-eins"]?.tische[1].name == stamm)
        let daten = try Sitzplandatei.schreiben(plaene)
        #expect(try Sitzplandatei.lesen(daten) == plaene, "gleich zurück")

        // Aus einer Datei, die den langen Namen trägt: gekürzt, gezählt und beim nächsten Schreiben unverändert.
        let text = String(decoding: try Sitzplandatei.schreiben(["k-eins": plan(2)]), as: UTF8.self)
        try #require(text.contains("\"name\":\"Name 1\""))
        let (gelesen, bilanz) = try Sitzplandatei.lesenMitBilanz(Data(text.replacingOccurrences(of: "\"name\":\"Name 1\"", with: "\"name\":\"\(lang)\"").utf8))
        #expect(gelesen["k-eins"]?.tische.first?.name == stamm && bilanz.gekuerzteNamen == 1)
        #expect(try Sitzplandatei.lesen(try Sitzplandatei.schreiben(gelesen)) == gelesen, "gleich zurück")
    }

    @Test("G110-05: Ein zu langer Name am Tisch hält die Sitzpläne aller Klassen nicht mehr auf")
    func langerNameHaeltNichtAuf() throws {
        let ordner = try ordner("langer-name")
        defer { aufraeumen(ordner) }
        let s = try speicher(ablage: ordner)
        s.jetztSichern()
        s.sitzplaeneLaden()
        let klassen = try #require(s.planung?.klassen.map(\.id))
        let erster = Sitzplan.anordnen(klasseId: klassen[0], namen: ["Ada", "Alan"])
        let lang = String(repeating: "a", count: Kennwerte.maxSitzplatzname - 1) + " Beispiel"
        #expect(s.sitzplanUebernehmen(erster.umbenannt(erster.tische[0].id, name: lang)) == nil, "der Plan mit dem langen Namen")
        #expect(s.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klassen[1], namen: ["Grace"])) == nil, "der Plan der anderen Klasse")
        #expect(s.sitzplaene.ungesichert == nil, "\(s.sitzplaene.ungesichert ?? "")")
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ordner))
        zweiter.starten()
        #expect(zweiter.sitzplaene.plaene == s.sitzplaene.plaene && zweiter.sitzplaene.plaene.count == 2, "der nächste Start liest beide")
    }
}

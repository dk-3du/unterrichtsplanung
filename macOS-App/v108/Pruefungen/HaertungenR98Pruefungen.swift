// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Härtungen nach der externen Review vom 25.11.2026 (v99, BK4a) ──────────────────────
// F-12: Beim Aufheben der Verschlüsselung entsiegelte die Generation die Rettungskopien der Lernendendaten im Speicher.
// F-13: Die Release-Seite galt bei jeder HTTPS-Adresse. F-02.2: UPDATE_QUELLE/MATERIAL_QUELLE wirkten auch außerhalb des
// Prüfstands. F-11.3 (E1344): Der Sitzplan ging bei eingeschalteter Verschlüsselung über den Druckdialog als PDF ohne
// Kennwort hinaus.

@MainActor
private final class DruckZaehler { var zahl = 0 }

@Suite("Review 25.11.2026: Rettungskopien, Release-Seite, Quellen, Sitzplan-Druck (F-12, F-13, F-02.2, F-11.3)")
@MainActor
struct HaertungenR98Pruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "haertungen-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    @Test("F-12: Die Generation des Aufhebens entsiegelt keine Rettungskopie der Lernendendaten; beim Wechsel der Hülle wird sie neu versiegelt")
    func rettungskopienBleibenVersiegelt() throws {
        let o = try ordner("f12")
        defer { try? FileManager.default.removeItem(at: o) }
        let ablage = Ablage(ordner: o)
        let alt = Tresor.neu()
        try alt.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        let neu = Tresor.neu()
        try neu.passphraseSetzen("Ein anderer Satz, den man behält", runden: Tresor.rundenMindestens)
        try alt.versiegeln(Data("{\"probe\":1}".utf8), inhalt: .lernende, ziel: .ablage)
            .write(to: o.appending(component: "lernende-bereinigt-1.json"))
        try alt.versiegeln(Data("{\"probe\":2}".utf8), inhalt: .archiv, ziel: .ablage)
            .write(to: o.appending(component: "archiv-bereinigt-1.json"))
        try alt.versiegeln(Data("{}".utf8), inhalt: .rohdaten, ziel: .ablage)
            .write(to: o.appending(component: "sitzplaene-bereinigt-1.json"))

        let aufheben = ablage.generationErzeugen(neu: nil, alter: alt, hoechstens: Planungsdatei.hoechstgroesse)
        for name in ["lernende-bereinigt-1.json", "archiv-bereinigt-1.json"] {
            #expect(aufheben.dateien[name] == nil, "\(name): beim Aufheben nicht in der Generation, auch nicht im Klartext")
            #expect(!aufheben.bilanz.uebrig.contains { $0.name == name }, "\(name): kein Rest — das Aufheben löscht sie (E278)")
        }
        #expect(aufheben.dateien["sitzplaene-bereinigt-1.json"] == Data("{}".utf8), "andere Nebendateien wie bisher im Klartext")

        let wechsel = ablage.generationErzeugen(neu: neu, alter: alt, hoechstens: Planungsdatei.hoechstgroesse)
        for name in ["lernende-bereinigt-1.json", "archiv-bereinigt-1.json"] {
            let kopf = try Tresor.kopfLesen(try #require(wechsel.dateien[name], "\(name) beim Wechsel der Hülle"))
            #expect(kopf.kennung == neu.kennung, "\(name): unter der neuen Hülle")
        }
    }

    @Test("F-13: Die Release-Seite liegt nur unter https://github.com/dk-3du/unterrichtsplanung/releases/")
    func releaseSeite() {
        let fremde = [
            "https://example.invalid/phish",
            "https:///dk-3du/unterrichtsplanung/releases/tag/v99",
            // Getrennt geschrieben: B10 hielte Nutzerteil und Rechner sonst für eine E-Mail-Adresse.
            "https://nutzer:kennwort" + "@github.com/dk-3du/unterrichtsplanung/releases/tag/v99",
            "https://nutzer" + "@github.com/dk-3du/unterrichtsplanung/releases/tag/v99",
            "https://github.com:8443/dk-3du/unterrichtsplanung/releases/tag/v99",
            "https://github.com/anderes/projekt/releases/tag/v99",
            "https://github.com/dk-3du/unterrichtsplanung/releases/../../../anderes/projekt",
            "https://github.com.example.invalid/dk-3du/unterrichtsplanung/releases/tag/v99",
            "http://github.com/dk-3du/unterrichtsplanung/releases/tag/v99",
            // Der Browser machte aus %2e%2e ein `..` (Z-BK4a-03); `URLComponents.path` liest es dekodiert.
            "https://github.com/dk-3du/unterrichtsplanung/releases/%2e%2e/%2e%2e/anderes/projekt",
            "https://github.com/dk-3du/unterrichtsplanung/releases/%2E%2E/%2E%2E/anderes/projekt",
            "https://www.github.com/dk-3du/unterrichtsplanung/releases/tag/v99",
            "https://github.com./dk-3du/unterrichtsplanung/releases/tag/v99",
        ]
        for adresse in fremde {
            let v = Veroeffentlichung(tagName: "v99", name: nil, htmlUrl: adresse, body: nil, publishedAt: nil, assets: nil)
            #expect(v.seite == nil, "\(adresse)")
        }
        for adresse in ["https://github.com/dk-3du/unterrichtsplanung/releases/tag/v99",
                        "https://GitHub.com/dk-3du/unterrichtsplanung/releases/tag/v100",
                        "https://github.com:443/dk-3du/unterrichtsplanung/releases/tag/v99"] {
            let v = Veroeffentlichung(tagName: "v99", name: nil, htmlUrl: adresse, body: nil, publishedAt: nil, assets: nil)
            #expect(v.seite != nil, "\(adresse)")
        }
        #expect(Veroeffentlichung.probe.seite != nil, "die Probe für Prüfstand und Abbild")
    }

    @Test("F-02.2: Außerhalb des Prüfstands kommen Update-Antwort und Materialliste nie aus der Umgebung")
    func quellenNurImPruefstand() {
        let update = ["UPDATE_QUELLE": "/tmp/antwort.json"]
        let material = ["MATERIAL_QUELLE": "/tmp/inhalte.js"]
        #expect(Updatekoordinator(pruefstand: false, umgebung: update).quelle == Updatepruefer.schnittstelle)
        #expect(Materialkoordinator(pruefstand: false, umgebung: material).quelle == Materiallader.schnittstelle)
        // Im Prüfstand wie bisher: die Datei, ohne Datei gar nichts.
        #expect(Updatekoordinator(pruefstand: true, umgebung: update).quelle == URL(fileURLWithPath: "/tmp/antwort.json"))
        #expect(Materialkoordinator(pruefstand: true, umgebung: material).quelle == URL(fileURLWithPath: "/tmp/inhalte.js"))
        #expect(Updatekoordinator(pruefstand: true, umgebung: [:]).quelle == nil)
        // Die Proben des Netzlaufs lesen die Umgebung weiter selbst (unverändert).
        #expect(Updatepruefer.quelle(umgebung: update, pruefstand: false) == URL(fileURLWithPath: "/tmp/antwort.json"))
    }

    @Test("F-11.3: Bei eingeschalteter Verschlüsselung bekommt nur ein Auftrag an den Drucker den Sitzplan; ein PDF-Weg wird einmal gemeldet")
    func sitzplanDruckweg() throws {
        #expect(Sitzplandruck.behandlung(.drucker, verschluesselt: true) == .zeichnen)
        #expect(Sitzplandruck.behandlung(.pdfWeg, verschluesselt: true) == .abweisen)
        #expect(Sitzplandruck.behandlung(.abgebrochen, verschluesselt: true) == .nichts)
        #expect(Sitzplandruck.behandlung(.drucker, verschluesselt: false) == .zeichnen)
        #expect(Sitzplandruck.behandlung(.pdfWeg, verschluesselt: false) == .zeichnen, "ohne Verschlüsselung wie bisher")
        #expect(Sitzplandruck.behandlung(.abgebrochen, verschluesselt: false) == .zeichnen, "wie bis 2.9.2: immer")

        let seite = NSMutableData()
        var kasten = CGRect(x: 0, y: 0, width: 595, height: 842)
        let zeichner = try #require(CGDataConsumer(data: seite as CFMutableData))
        let pdf = try #require(CGContext(consumer: zeichner, mediaBox: &kasten, nil))
        pdf.beginPDFPage(nil)
        pdf.endPDFPage()
        pdf.closePDF()
        let abgewiesen = DruckZaehler()
        let blatt = try #require(Sitzplanblatt(seite as Data, mass: CGSize(width: 595, height: 842), verschluesselt: true) {
            abgewiesen.zahl += 1
        })
        var bereich = NSRange()
        blatt.wegLesen = { .drucker }
        #expect(blatt.knowsPageRange(&bereich) && bereich == NSRange(location: 1, length: 1) && abgewiesen.zahl == 0)
        blatt.wegLesen = { .pdfWeg }
        #expect(blatt.knowsPageRange(&bereich) && bereich == NSRange(location: 1, length: 1), "die Seite nennt es immer")
        _ = blatt.knowsPageRange(&bereich)
        #expect(abgewiesen.zahl == 1, "einmal je Vorgang")
        #expect(Sitzplandruck.pdfWegAbgewiesen == "Nicht ausgegeben: Ein PDF aus dem Druckdialog wäre unverschlüsselt. Bitte "
                + "„Als PDF sichern …“ wählen.", "Wortlaut E1369")
        // Die Meldung nennt den Knopf, den es gibt: derselbe Wert wie im Editor und in beiden Menüs (F59b-02).
        #expect(Sitzplandruck.pdfKnopf == "Als PDF sichern …")
        #expect(Sitzplandruck.pdfWegAbgewiesen.contains("„" + Sitzplandruck.pdfKnopf + "“"))
    }

    /// Nicht weiße Bildpunkte der Seite, wie das Blatt sie zeichnet — halb so groß, in einen Bildspeicher (wie bei der
    /// Rückmeldungsliste, `RueckmeldungslisteBogenPruefungen.farbpunkte`).
    private func farbpunkte(_ blatt: Sitzplanblatt) throws -> Int {
        let platz = blatt.rectForPage(1)
        let breite = Int(platz.width / 2), hoehe = Int(platz.height / 2)
        let feld = try #require(CGContext(data: nil, width: breite, height: hoehe, bitsPerComponent: 8,
                                          bytesPerRow: breite * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        feld.setFillColor(CGColor(gray: 1, alpha: 1))
        feld.fill(CGRect(x: 0, y: 0, width: breite, height: hoehe))
        feld.scaleBy(x: 0.5, y: 0.5)
        feld.translateBy(x: -platz.minX, y: -platz.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: feld, flipped: false)
        blatt.draw(platz)
        NSGraphicsContext.restoreGraphicsState()
        let punkte = try #require(feld.data)
        var gezaehlt = 0
        for stelle in stride(from: 0, to: breite * hoehe * 4, by: 4) {
            let rot = punkte.load(fromByteOffset: stelle, as: UInt8.self)
            let gruen = punkte.load(fromByteOffset: stelle + 1, as: UInt8.self)
            let blau = punkte.load(fromByteOffset: stelle + 2, as: UInt8.self)
            if rot < 250 || gruen < 250 || blau < 250 { gezaehlt += 1 }
        }
        return gezaehlt
    }

    /// Ohne Druckvorgang: Der Vorgang wird nur als laufender gesetzt, wie AppKit ihn nach dem Dialog führt — ausgeführt
    /// und angezeigt wird nichts. Am echten Druckdialog prüft es die Handprobe (E1344).
    @Test("F-11.3: Der Vorgang trägt die Entscheidung — verschlüsselt an den Drucker begonnen, ein PDF-Weg auf .cancel, gezeichnet nur an den Drucker; ohne Verschlüsselung wie bisher (Z-BK4a-01)")
    func sitzplanVorgang() throws {
        let klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        let plan = Sitzplan.anordnen(klasseId: klasse.id, namen: ["Name 1", "Name 2", "Name 3"])

        let angabenOffen = Drucken.druckangaben()
        angabenOffen.jobDisposition = .save
        let offen = try #require(Sitzplandruck.vorgang(plan, klasse: klasse, verschluesselt: false, angaben: angabenOffen) {})
        #expect(offen.printInfo.jobDisposition == .save, "ohne Verschlüsselung bleibt der Auftrag, wie er kommt")
        let blattOffen = try #require(offen.view as? Sitzplanblatt)
        for weg: Listendruck.Druckweg in [.drucker, .pdfWeg, .abgebrochen] {
            blattOffen.wegLesen = { weg }
            #expect(try farbpunkte(blattOffen) > 500, "ohne Verschlüsselung gezeichnet: \(weg)")
        }

        let angaben = Drucken.druckangaben()
        angaben.jobDisposition = .save
        let abgewiesen = DruckZaehler()
        let vorgang = try #require(Sitzplandruck.vorgang(plan, klasse: klasse, verschluesselt: true, angaben: angaben) {
            abgewiesen.zahl += 1
        })
        #expect(vorgang.printInfo.jobDisposition == .spool, "verschlüsselt an den Drucker begonnen")
        let blatt = try #require(vorgang.view as? Sitzplanblatt)
        blatt.wegLesen = { .drucker }
        #expect(try farbpunkte(blatt) > 500)
        for weg: Listendruck.Druckweg in [.pdfWeg, .abgebrochen] {
            blatt.wegLesen = { weg }
            #expect(try farbpunkte(blatt) == 0, "\(weg)")
        }

        // Der echte Weg des Vorgangs: „Als PDF sichern“ im Dialog — das Blatt setzt ihn auf .cancel und meldet einmal.
        blatt.wegLesen = { Listendruck.wegDesAuftrags() }
        NSPrintOperation.current = vorgang
        defer { NSPrintOperation.current = nil }
        vorgang.printInfo.jobDisposition = .save
        #expect(Listendruck.wegDesAuftrags() == .pdfWeg)
        var bereich = NSRange()
        #expect(blatt.knowsPageRange(&bereich) && bereich == NSRange(location: 1, length: 1))
        #expect(vorgang.printInfo.jobDisposition == .cancel, "abgebrochen, bevor eine Ausgabe entsteht")
        #expect(abgewiesen.zahl == 1)
        _ = blatt.knowsPageRange(&bereich)
        #expect(abgewiesen.zahl == 1, "einmal je Vorgang")
    }

    @Test("F-13: Weist die Release-Seite die Adresse der Antwort ab, führt „Zum Download“ auf die Liste der Releases (Z-BK4a-04)")
    func zumDownloadOhneSeite() {
        let k = Updatekoordinator(pruefstand: true, umgebung: [:])
        k.vorgeben(Veroeffentlichung(tagName: "v99", name: nil, htmlUrl: "https://example.invalid/phish", body: nil,
                                     publishedAt: nil, assets: nil))
        #expect(k.seiteAbrufen() == Veroeffentlichung.releaseliste && k.angebot == nil)
        #expect(k.seiteAbrufen() == nil, "ohne Angebot nichts")
        k.vorgeben(.probe)
        #expect(k.seiteAbrufen() == Veroeffentlichung.probe.seite)
        #expect(Veroeffentlichung.releaseliste.absoluteString == "https://github.com/dk-3du/unterrichtsplanung/releases")
        // Der Knopf ist wählbar, sobald ein Release angeboten wird — auch ohne gültige Seite (R99-W1-01).
        #expect(Veroeffentlichung.downloadMoeglich(Veroeffentlichung(tagName: "v99", name: nil,
                                                                      htmlUrl: "https://example.invalid/phish", body: nil,
                                                                      publishedAt: nil, assets: nil)))
        #expect(!Veroeffentlichung.downloadMoeglich(nil))
        // Verweise der Notizen nur ins eigene Repository (R99-W1-02).
        for (adresse, erlaubt) in [("https://github.com/dk-3du/unterrichtsplanung/blob/main/CHANGELOG.md", true),
                                   ("https://github.com/dk-3du/unterrichtsplanung/releases", true),
                                   ("https://example.invalid/phish", false),
                                   ("https://github.com/anderes/projekt", false),
                                   ("http://github.com/dk-3du/unterrichtsplanung/", false),
                                   ("https://github.com/dk-3du/unterrichtsplanung/../../anderes", false),
                                   ("https://github.com/dk-3du/unterrichtsplanung", true),
                                   ("https://3ducation.org/upapp/", true),
                                   ("https://3ducation.org/anderes/", false)] {
            #expect(Veroeffentlichung.notizverweisErlaubt(URL(string: adresse)!) == erlaubt, "\(adresse)")
        }
    }

    @Test("R99-W1-02, RR99-01/-03: Verweise der Notizen — dieselbe Schranke wie die Release-Seite; fremde verlieren die Verknüpfung")
    func notizverweise() {
        // Dieselben fremden Formen wie bei `releaseSeite`, je in einen Notizverweis gelegt.
        for adresse in ["https://example.invalid/phish", "https:///dk-3du/unterrichtsplanung/x",
                        "https://nutzer:kennwort" + "@github.com/dk-3du/unterrichtsplanung/x",
                        "https://nutzer" + "@github.com/dk-3du/unterrichtsplanung/x",
                        "https://github.com:8443/dk-3du/unterrichtsplanung/x", "https://github.com/anderes/projekt",
                        "https://github.com/dk-3du/unterrichtsplanung/%2e%2e/%2e%2e/anderes",
                        "https://www.github.com/dk-3du/unterrichtsplanung/x", "https://github.com./dk-3du/unterrichtsplanung/x",
                        "http://github.com/dk-3du/unterrichtsplanung/x"] {
            #expect(!Veroeffentlichung.notizverweisErlaubt(URL(string: adresse)!), "\(adresse)")
        }
        #expect(Veroeffentlichung.notizverweisErlaubt(URL(string: "https://GitHub.com/dk-3du/unterrichtsplanung/x")!))
        let gesetzt = Veroeffentlichung.notizenGesetzt(
            "[fremd](https://example.invalid/phish) und [eigen](https://github.com/dk-3du/unterrichtsplanung/releases)")
        let verweise = gesetzt.map { text in text.runs.compactMap { $0.link?.absoluteString } } ?? []
        #expect(verweise == ["https://github.com/dk-3du/unterrichtsplanung/releases"], "\(verweise)")
        #expect(gesetzt.map { String($0.characters) } == "fremd und eigen", "der Text bleibt")
        #expect(Veroeffentlichung(tagName: "v99", name: nil, htmlUrl: Veroeffentlichung.releaseliste.absoluteString,
                                  body: nil, publishedAt: nil, assets: nil).seite == nil,
                "die Liste selbst ist keine Release-Seite — sie gilt nur als Ersatz")
    }
}

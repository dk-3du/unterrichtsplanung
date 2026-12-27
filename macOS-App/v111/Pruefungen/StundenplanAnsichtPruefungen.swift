// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import Testing
import UniformTypeIdentifiers

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag
private typealias Eintrag = Stundenplan.Eintrag

/// Der Eintrag „Stundenplan“ in ⌘K (3.0.0, BU3): Zellen, Beschriftungen, Uhrzeiten im Unterblatt, ⌘Q.
@Suite("Stundenplan: Oberfläche")
@MainActor
struct StundenplanAnsichtPruefungen {

    private static func uhr(_ text: String) -> Uhrzeit { Uhrzeit(eingabe: text) ?? Uhrzeit(minuten: 0) }

    private static func planung() throws -> Planung {
        let start = try #require(Tag(iso: "2026-08-10"))
        var p = Planung.leer(
            titel: "Raster", start: start, wochen: 40, basis: "",
            klassen: [Klasse(id: "k1", name: "K6a", fach: "Biologie", notiz: "", farbe: 0, farbeManuell: false),
                      Klasse(id: "k2", name: "7b", fach: "Informatik", notiz: "", farbe: 1, farbeManuell: false),
                      Klasse(id: "k3", name: "AG", fach: "", notiz: "", farbe: 2, farbeManuell: false)],
            fachfarben: [:])
        p.stundenplan.stunden = [Stundenplan.Stunde(beginn: uhr("07:45"), ende: uhr("08:30")),
                                 Stundenplan.Stunde(beginn: uhr("08:35"), ende: uhr("09:20"))]
        p.stundenplan.plaene = [Stundenplan.Plan(eintraege: [
            Eintrag(klasseId: "k1", tag: .dienstag, lage: .stunde(1), raum: "204"),
            Eintrag(klasseId: "k2", tag: .montag, lage: .stunde(2), woche: .b, raum: "112"),
            Eintrag(klasseId: "k1", tag: .montag, lage: .stunde(2), woche: .a),
            Eintrag(klasseId: "k1", tag: .mittwoch, lage: .ohneUhrzeit),
            Eintrag(klasseId: "k3", tag: .mittwoch, lage: .zeit(beginn: uhr("14:15"), ende: uhr("15:45")), raum: "Halle 2"),
            Eintrag(klasseId: "k2", tag: .mittwoch, lage: .zeit(beginn: uhr("13:00"), ende: uhr("13:45"))),
        ])]
        return p
    }

    // ── B13: was in den Zellen steht und wie es heißt ─────────────────────

    @Test("B13: Eine Zelle zeigt genau ihre Einträge, A vor B, außerhalb des Zeitrasters nach der Uhrzeit und zuletzt ohne")
    func zellen() throws {
        let plan = try Self.planung().stundenplan
        func wer(_ tag: Wochentag, _ stunde: Int?) -> [String] {
            plan.zelle(plan: 0, tag: tag, stunde: stunde).map { $0.klasseId + $0.woche.rawValue }
        }
        #expect(wer(.dienstag, 1) == ["k1"])
        #expect(wer(.montag, 2) == ["k1a", "k2b"], "A vor B, obwohl B zuerst eingetragen wurde")
        #expect(wer(.mittwoch, nil) == ["k2", "k3", "k1"], "13:00, 14:15, ohne Uhrzeit")
        #expect(wer(.dienstag, 2).isEmpty && wer(.dienstag, nil).isEmpty && wer(.montag, 1).isEmpty)
        #expect(plan.zelle(plan: 1, tag: .dienstag, stunde: 1).isEmpty, "ein Plan, den es nicht gibt")
        // Jeder Eintrag steht in genau einer Zelle.
        let alle = Wochentag.allCases.flatMap { tag in [1, 2, nil].flatMap { plan.zelle(plan: 0, tag: tag, stunde: $0) } }
        #expect(alle.count == plan.plaene[0].eintraege.count && Set(alle) == Set(plan.plaene[0].eintraege))
    }

    @Test("B13: Jede Zelle nennt Wochentag, Stunde, Klasse, Raum und Woche")
    func bezeichnungen() throws {
        let p = try Self.planung()
        let e = p.stundenplan.plaene[0].eintraege
        let namen = [(e[0], 1), (e[1], 2), (e[2], 2), (e[3], nil), (e[4], nil)].map {
            Stundenplantext.bedienung($0.0, stunde: $0.1, in: p)
        }
        #expect(namen == ["Dienstag, 1. Stunde, 07:45 bis 08:30, K6a · Biologie, Raum 204",
                          "Montag, 2. Stunde, 08:35 bis 09:20, 7b · Informatik, Raum 112, B-Woche",
                          "Montag, 2. Stunde, 08:35 bis 09:20, K6a · Biologie, A-Woche",
                          "Mittwoch, außerhalb des Zeitrasters, ohne Uhrzeit, K6a · Biologie",
                          "Mittwoch, außerhalb des Zeitrasters, 14:15 bis 15:45, AG, Raum Halle 2"])
        #expect(Stundenplantext.leer(.freitag, stunde: 2, in: p.stundenplan)
                == "Freitag, 2. Stunde, 08:35 bis 09:20, nichts eingetragen")
        #expect(Stundenplantext.leer(.freitag, stunde: nil, in: p.stundenplan)
                == "Freitag, außerhalb des Zeitrasters, nichts eingetragen")
        // Was im Raster steht, zweizeilig: Die Uhrzeit nur, wo keine Stunde sie nennt.
        #expect(e.map { Stundenplantext.titel($0, in: p) } == ["K6a · Biologie", "B: 7b · Informatik", "A: K6a · Biologie",
                                                               "K6a · Biologie", "AG", "7b · Informatik"])
        #expect(e.map(Stundenplantext.zusatz) == ["204", "112", "", "ohne Uhrzeit", "14:15–15:45, Halle 2", "13:00–13:45"])
        #expect(Stundenplan.Wochenwahl.allCases.map(Stundenplantext.woche) == ["jede Woche", "A-Woche", "B-Woche"])
        #expect(Stundenplan.Wechselregel.allCases.map(Stundenplantext.regel)
                == ["keine", "fortlaufend", "nach Kalenderwoche", "nach Schulwoche"])
    }

    @Test("Der Stundenplan erläutert die Hervorhebung, der Fuß von „Klassen/Kurse“ nicht mehr (E2267)")
    func erlaeuterung() {
        #expect(Stundenplantext.erlaeuterung == "Der Stundenplan nennt regelmäßig wiederkehrende Vorhaben (z. B. Unterricht) je "
                + "Wochentag. Das Blatt „Heute“ zeigt danach den Tag. Der Vorhaben-Dialog und das Untermenü „Wochentag“ der Kachel heben die "
                + "Unterrichtstage der jeweiligen Woche hervor. Bestehende Vorhaben bleiben bei einer Änderung hier unverändert.")
        #expect(!KlassenDialog.fussKlassen.contains("Unterrichtstag"), Comment(rawValue: KlassenDialog.fussKlassen))
    }

    @Test("E2300: Die abgenommenen Wortlaute zum Stundenplan stehen in der App, „Unterrichtsstunde“ steht in keiner Zeichenkette mehr")
    func abgenommeneWortlaute() throws {
        #expect([Schrittname.unterrichtsstundeEintragen, Schrittname.unterrichtsstundeAendern, Schrittname.unterrichtsstundeEntfernen]
                == ["Wiederkehrendes Vorhaben eintragen", "Wiederkehrendes Vorhaben ändern", "Wiederkehrendes Vorhaben entfernen"])
        let ansicht = "Oberflaeche/Dialoge/StundenplanAnsicht.swift"
        let seite = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle(ansicht))
        for wortlaut in [#"Text("Zeitraster")"#, #"Text("Noch keine Stunde angelegt.")"#, #""Wiederkehrendes Vorhaben eintragen: \("#,
                         #"Menu("Weiteres wiederkehrendes Vorhaben")"#, #"Button("Wiederkehrendes Vorhaben entfernen""#,
                         #"Dialograhmen(titel: "Wiederkehrendes Vorhaben""#, #"Picker("A- und B-Wochen""#,
                         #"LabeledContent("Erste A-Woche")"#, #"Picker("A-Woche ist""#, #"Text("ungerade").tag(true)"#,
                         #"Text("gerade").tag(false)"#, #"Picker("Woche""#, #"Picker("Wochentag""#, #"Picker("Stunde""#,
                         #"Picker("Plan""#, #"Label("Neuer Plan …""#,
                         #"Label("Plan löschen""#, #"Dialograhmen(titel: "Neuer Plan""#, #"LabeledContent("Gilt ab")"#] {
            #expect(seite.components(separatedBy: wortlaut).count == 2, Comment(rawValue: wortlaut))
        }
        for datei in [ansicht, "Oberflaeche/Dialoge/KlassenDialog.swift", "Oberflaeche/Dialoge/VorhabenDialog.swift",
                      "Oberflaeche/Dialoge/WeitereDialoge.swift", "Speicher/Planungsspeicher+Stundenplan.swift",
                      "Speicher/Schrittname.swift", "Modell/Planungsdatei.swift"] {
            // Jedes zweite Stück zwischen Anführungszeichen ist eine Zeichenkette.
            let stuecke = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle(datei)).split(separator: "\n").flatMap {
                $0.components(separatedBy: "\"").enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
            }
            #expect(!stuecke.isEmpty, Comment(rawValue: datei))
            let alte = stuecke.filter { $0.contains("Unterrichtsstunde") || $0.contains("laut Stundenplan keinen Unterricht") }
            #expect(alte.isEmpty, Comment(rawValue: datei + ": " + alte.joined(separator: " | ")))
        }
    }

    // ── E2326: „Diese Woche ist eine B-Woche.“ ────────────────────────────

    /// Je Tag ein Zeichen: „a“, „b“ oder „.“, wo nichts steht.
    private static func wochenzeile(_ wechsel: Stundenplan.Wechsel, _ tage: [String]) throws -> String {
        var p = try planung()
        p.ersterSchultag = Tag(iso: "2026-08-18")
        p.ferien = [Ferienzeitraum(id: "f1", name: "Herbst", von: try #require(Tag(iso: "2026-10-05")), bis: try #require(Tag(iso: "2026-10-16")))]
        p.stundenplan.wechsel = wechsel
        var zeichen = ""
        for iso in tage {
            let tag = try #require(Tag(iso: iso))
            let eines = switch Stundenplantext.dieseWoche(tag, in: p) {
            case nil: "."
            case "Diese Woche ist eine A-Woche.": "a"
            case "Diese Woche ist eine B-Woche.": "b"
            default: "?"
            }
            zeichen += eines
        }
        return zeichen
    }

    @Test("E2326: Der Kasten „A- und B-Wochen“ nennt, ob diese Woche A oder B ist; ohne Regel, in vollen Ferienwochen nach Schulwoche und vor Schulbeginn steht nichts")
    func dieseWoche() throws {
        // Vor Schulbeginn, der erste Schultag, der Sonntag danach, die nächste Woche, mitten in den Ferien, die Woche danach.
        let tage = ["2026-08-12", "2026-08-18", "2026-08-23", "2026-08-24", "2026-10-07", "2026-10-19"]
        #expect(try Self.wochenzeile(.keiner, tage) == "......")
        let erste = try #require(Tag(iso: "2026-08-17"))
        #expect(try Self.wochenzeile(.fortlaufend(ersteAWoche: erste), tage) == "baabbb")
        #expect(try Self.wochenzeile(.schulwoche(aUngerade: true), tage) == ".aab.b")
        #expect(try Self.wochenzeile(.schulwoche(aUngerade: false), tage) == ".bba.a")
        // KW 53 und KW 1 sind beide ungerade, KW 2 ist gerade.
        let jahreswechsel = ["2026-12-31", "2027-01-08", "2027-01-11"]
        #expect(try Self.wochenzeile(.kalenderwoche(aUngerade: true), jahreswechsel) == "aab")
        #expect(try Self.wochenzeile(.kalenderwoche(aUngerade: false), jahreswechsel) == "bba")
    }

    @Test("E2326: Außerhalb des Planungszeitraums nennt der Kasten keine A- oder B-Woche, am ersten und am letzten Tag schon")
    func dieseWocheImZeitraum() throws {
        let erste = try #require(Tag(iso: "2026-08-17"))
        #expect(try Self.wochenzeile(.fortlaufend(ersteAWoche: erste), ["2026-08-09", "2026-08-10", "2027-05-16", "2027-05-17"]) == ".ba.")
    }

    @Test("E2326 am Quelltext: Die Zeile steht zuletzt im Kasten „A- und B-Wochen“, für den heutigen Tag, und nur, wenn es etwas zu nennen gibt")
    func dieseWocheImKasten() throws {
        let seite = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift"))
        #expect(seite.contains("""
                    Wechselwahl(wechsel: planung.stundenplan.wechsel, hinweis: Stundenplantext.schulwochenhinweis(in: planung),
                                dieseWoche: Stundenplantext.dieseWoche(heute, in: planung))
        """))
        #expect(seite.contains("""
                        Text("gerade").tag(false)
                    }
                }
                if let hinweis { Erlaeuterung(hinweis) }
                if let dieseWoche { Erlaeuterung(dieseWoche) }
            }
        """))
    }

    @Test("E2347: Nur „nach Schulwoche“ ohne ersten Schultag nennt der Kasten, dass sich A- und B-Wochen verschieben können")
    func hinweisOhneSchultag() throws {
        let hinweis = "Die Planung hat keinen ersten Schultag. Die Schulwochen zählen darum ab der ersten Woche mit einem Vorhaben, und "
            + "A- und B-Wochen können sich verschieben. Der Tag lässt sich unter „Einstellungen …“ (⌘,) festlegen."
        let montag = try #require(Tag(iso: "2026-08-17"))
        for (wechsel, ohne) in [(.keiner, nil), (.fortlaufend(ersteAWoche: montag), nil), (.kalenderwoche(aUngerade: true), nil),
                                (.schulwoche(aUngerade: true), hinweis), (.schulwoche(aUngerade: false), hinweis)]
            as [(Stundenplan.Wechsel, String?)] {
            var p = try Self.planung()
            p.stundenplan.wechsel = wechsel
            #expect(p.ersterSchultag == nil && Stundenplantext.schulwochenhinweis(in: p) == ohne, "\(wechsel)")
            p.ersterSchultag = Tag(iso: "2026-08-18")
            #expect(Stundenplantext.schulwochenhinweis(in: p) == nil, "\(wechsel), mit erstem Schultag")
        }
    }

    // ── E2346: der gewählte Plan ──────────────────────────────────────────

    /// Ein Blatt in einem Fenster, das nie auf den Bildschirm kommt.
    private static func unsichtbar(_ ansicht: some View, breite: CGFloat, hoehe: CGFloat) -> NSWindow {
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: breite, height: hoehe), styleMask: [.titled], backing: .buffered,
                               defer: false)
        fenster.isReleasedWhenClosed = false
        fenster.contentView = NSHostingView(rootView: ansicht)
        gezeichnet(fenster)
        return fenster
    }

    /// Nach einer Wahl zeichnet SwiftUI beim nächsten Anordnen; das zweite gilt dem, was erst das erste auslöst.
    private static func gezeichnet(_ fenster: NSWindow) {
        for _ in 0..<3 { fenster.contentView?.layoutSubtreeIfNeeded() }
    }

    private static func ansichten<T: NSView>(_ fenster: NSWindow, _ art: T.Type) -> [T] {
        func alle(_ ansicht: NSView) -> [NSView] { [ansicht] + ansicht.subviews.flatMap(alle) }
        return (fenster.contentView.map(alle) ?? []).compactMap { $0 as? T }
    }

    /// Das Auswahlfeld, das gerade einen Titel zeigt, der so beginnt.
    private static func auswahlfeld(_ fenster: NSWindow, _ anfang: String) -> NSPopUpButton? {
        ansichten(fenster, NSPopUpButton.self).first { $0.title.hasPrefix(anfang) }
    }

    /// Nur bis macOS 26 baut SwiftUI ein Auswahlfeld aus einem `NSPopUpButton`, danach zeichnet es ihn selbst.
    private nonisolated static var mitAuswahlfeld: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 27 }

    /// Die Einträge eines Auswahlfelds. SwiftUI füllt das Menü erst, wenn AppKit es zeigen will.
    private static func menue(_ feld: NSPopUpButton) throws -> NSMenu {
        let menue = try #require(feld.menu)
        let fuellt = try #require(menue.delegate as? NSObject)
        let zeigtGleich = NSSelectorFromString("popUpButtonCell:willShowMenu:")
        try #require(fuellt.responds(to: zeigtGleich))
        _ = fuellt.perform(zeigtGleich, with: feld.cell, with: menue)
        return menue
    }

    /// Wählt einen Eintrag wie über das Menü.
    private static func waehlen(_ fenster: NSWindow, _ feld: NSPopUpButton, _ titel: String) throws {
        let menue = try menue(feld)
        let stelle = try #require(menue.items.firstIndex { $0.title == titel }, Comment(rawValue: "\(titel) in \(menue.items.map(\.title))"))
        menue.performActionForItem(at: stelle)
        gezeichnet(fenster)
    }

    @Test("E2346: Der gewählte Plan bleibt gewählt, wenn die Leiste zu „Klassen/Kurse“ und zurück wechselt; das nächste Öffnen beginnt mit dem von heute",
          .enabled(if: mitAuswahlfeld))
    func gewaehlterPlanBleibt() throws {
        var p = try Self.planung()
        p.stundenplan.planAnlegen(ab: try #require(Tag(iso: "2027-02-01")))
        let s = Planungsspeicher(vorschau: p)
        s.offenerDialog = .klassen
        func oeffnen() -> NSWindow {
            Self.unsichtbar(KlassenDialog(bereich: .stundenplan).environment(s), breite: KlassenDialog.blattbreite, hoehe: KlassenDialog.blatthoehe)
        }
        let fenster = oeffnen()
        let feld = try #require(Self.auswahlfeld(fenster, "ab "), "das Auswahlfeld „Plan“")
        // Welcher heute gilt, hängt vom Tag der Prüfung ab: Gewählt wird der andere.
        let vonHeute = feld.title
        let anderer = try #require(["ab 10.08.2026", "ab 01.02.2027"].first { $0 != vonHeute })
        try Self.waehlen(fenster, feld, anderer)
        #expect(Self.auswahlfeld(fenster, "ab ")?.title == anderer)

        let leiste = try #require(Self.ansichten(fenster, NSTableView.self).first { $0.identifier?.rawValue == "Seitenleiste" })
        leiste.selectRowIndexes([0], byExtendingSelection: false)
        Self.gezeichnet(fenster)
        #expect(Self.auswahlfeld(fenster, "ab ") == nil && !s.stundenplanseiteOffen, "„Klassen/Kurse“ steht da")
        leiste.selectRowIndexes([2], byExtendingSelection: false)
        Self.gezeichnet(fenster)
        #expect(s.stundenplanseiteOffen && Self.auswahlfeld(fenster, "ab ")?.title == anderer, "die Wahl bleibt")
        #expect(Self.auswahlfeld(oeffnen(), "ab ")?.title == vonHeute, "neu geöffnet")
        #expect(s.planung == p, "die Wahl ändert nichts an der Planung")
    }

    // ── E2351: Wochentag und Stunde im Unterblatt ─────────────────────────

    @Test("E2351: „Wochentag“ und „Stunde“ im Unterblatt legen den Eintrag wie beim Ziehen in eine andere Zelle, erst mit „Übernehmen“ und als ein Schritt",
          .enabled(if: mitAuswahlfeld),
          arguments: [(0, "Freitag", "2. Stunde, 08:35 bis 09:20", Wochentag.freitag, Stundenplan.Lage.stunde(2)),
                      (0, "Donnerstag", "außerhalb des Zeitrasters", .donnerstag, .ohneUhrzeit),
                      (1, "Donnerstag", "1. Stunde, 07:45 bis 08:30", .donnerstag, .stunde(1)),
                      (4, "Montag", "1. Stunde, 07:45 bis 08:30", .montag, .stunde(1)),
                      (4, "Freitag", "außerhalb des Zeitrasters", .freitag,
                       .zeit(beginn: Uhrzeit(minuten: 14 * 60 + 15), ende: Uhrzeit(minuten: 15 * 60 + 45)))])
    func verlegenImUnterblatt(stelle: Int, tagtitel: String, stundentitel: String, tag: Wochentag, lage: Stundenplan.Lage) throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        s.offenerDialog = .klassen
        let vorher = try #require(s.planung?.stundenplan.plaene.first?.eintraege)
        let alt = vorher[stelle]
        let fenster = Self.unsichtbar(UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: alt, plan: 0)).environment(s),
                                      breite: UnterrichtsstundeBlatt.breite, hoehe: 520)
        let tagfeld = try #require(Self.auswahlfeld(fenster, alt.tag.lang), "„Wochentag“ zeigt \(alt.tag.lang)")
        #expect(try Self.menue(tagfeld).items.map(\.title) == ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag"])
        try Self.waehlen(fenster, tagfeld, tagtitel)
        let zeile = if case .stunde(let nummer) = alt.lage { "\(nummer). Stunde" } else { "außerhalb" }
        let stundenfeld = try #require(Self.auswahlfeld(fenster, zeile), "„Stunde“ zeigt „\(zeile)“")
        #expect(try Self.menue(stundenfeld).items.map(\.title)
                == ["1. Stunde, 07:45 bis 08:30", "2. Stunde, 08:35 bis 09:20", "außerhalb des Zeitrasters"])
        try Self.waehlen(fenster, stundenfeld, stundentitel)
        #expect(Self.auswahlfeld(fenster, stundentitel) != nil && Self.auswahlfeld(fenster, tagtitel) != nil)
        // Beginn und Ende stehen genau dann da, wenn der Eintrag außerhalb des Zeitrasters liegt.
        let felder = Self.ansichten(fenster, NSTextField.self).filter(\.isEditable).map(\.stringValue)
        let erwartet = switch lage {
        case .stunde: [alt.raum]
        case .ohneUhrzeit: [alt.raum, "", ""]
        case .zeit(let beginn, let ende): [alt.raum, beginn.text, ende.text]
        }
        #expect(felder.sorted() == erwartet.sorted(), Comment(rawValue: "\(felder)"))
        #expect(s.planung?.stundenplan.plaene.first?.eintraege == vorher && s.verlauf.zurueck.isEmpty, "bis dahin ist nichts geschrieben")

        let ein = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                windowNumber: fenster.windowNumber, context: nil, characters: "\r",
                                                charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        #expect(fenster.performKeyEquivalent(with: ein), "⏎ drückt „Übernehmen“")
        Self.gezeichnet(fenster)
        var nachher = vorher
        nachher[stelle] = Eintrag(klasseId: alt.klasseId, tag: tag, lage: lage, woche: alt.woche, raum: alt.raum)
        #expect(s.planung?.stundenplan.plaene.first?.eintraege == nachher, "nur dieser Eintrag, an seiner Stelle, mit Klasse, Woche und Raum")
        #expect(s.verlauf.zurueck.count == 1, "ein Schritt")
        s.stundenplanseiteOffen = true  // sonst der KlassenDialog; ⌘Z wirkt bei offenem Blatt nur auf seiner Seite (E2302)
        s.widerrufen()
        #expect(s.planung?.stundenplan.plaene.first?.eintraege == vorher, "⌘Z nimmt alles zurück")
    }

    @Test("E2353: Steht am gewählten Ziel schon derselbe Eintrag, ändert „Übernehmen“ nichts und meldet es; ohne Zeitraster fehlt „Stunde“",
          .enabled(if: mitAuswahlfeld))
    func belegtesZielImUnterblatt() throws {
        var p = try Self.planung()
        p.stundenplan.plaene[0].eintraege.append(Eintrag(klasseId: "k1", tag: .donnerstag, lage: .stunde(1), raum: "9"))
        let s = Planungsspeicher(vorschau: p)
        s.offenerDialog = .klassen
        func oeffnen(_ stelle: Int) throws -> NSWindow {
            let eintrag = try #require(s.planung?.stundenplan.plaene.first?.eintraege[stelle])
            return Self.unsichtbar(UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: eintrag, plan: 0)).environment(s),
                                   breite: UnterrichtsstundeBlatt.breite, hoehe: 520)
        }
        let fenster = try oeffnen(0)
        try Self.waehlen(fenster, try #require(Self.auswahlfeld(fenster, "Dienstag")), "Donnerstag")
        let ein = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                windowNumber: fenster.windowNumber, context: nil, characters: "\r",
                                                charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        #expect(fenster.performKeyEquivalent(with: ein))
        Self.gezeichnet(fenster)
        #expect(s.planung == p && s.verlauf.zurueck.isEmpty, "nichts geschrieben")
        #expect(s.meldungen.last?.text == "Dieses regelmäßig wiederkehrende Vorhaben steht schon im Stundenplan.")
        #expect(Self.auswahlfeld(fenster, "Donnerstag") != nil, "die Wahl steht noch da")

        p.stundenplan.stunden = []
        p.stundenplan.plaene[0].eintraege = [Eintrag(klasseId: "k1", tag: .mittwoch, lage: .ohneUhrzeit)]
        s.planung = p
        let ohneRaster = try oeffnen(0)
        #expect(Self.auswahlfeld(ohneRaster, "Mittwoch") != nil && Self.auswahlfeld(ohneRaster, "außerhalb") == nil)
    }

    // ── B12: die Uhrzeiten im Unterblatt ──────────────────────────────────

    @Test("E2349: Außerhalb des Zeitrasters nennt das Unterblatt, was ohne Beginn und Ende in „Heute“ geschieht")
    func freieZeitNenntHeute() {
        #expect(Stundenplantext.freieZeit
                == "Ohne Beginn und Ende steht im Stundenplan „ohne Uhrzeit“. Das Blatt „Heute“ zeigt den Eintrag dann nicht.")
    }

    @Test("B12: Beginn und Ende im Unterblatt: beide leer „ohne Uhrzeit“, beide lesbar die freie Zeit, sonst gesperrt")
    func freieLage() {
        #expect(UnterrichtsstundeBlatt.freieLage(beginn: "", ende: " ") == .ohneUhrzeit)
        #expect(UnterrichtsstundeBlatt.freieLage(beginn: "14:15", ende: "15.45")
                == .zeit(beginn: Self.uhr("14:15"), ende: Self.uhr("15:45")))
        for (beginn, ende) in [("25:99", "15:45"), ("14:15", "x"), ("14:15", ""), ("", "15:45")] {
            #expect(UnterrichtsstundeBlatt.freieLage(beginn: beginn, ende: ende) == nil, "„\(beginn)“ bis „\(ende)“")
        }
    }

    @Test("B12 am Quelltext: Eine unlesbare Uhrzeit warnt und schreibt nichts, eine lesbare nimmt die Warnung zurück (R-BU3-06)")
    func unlesbarWarnt() throws {
        let text = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        #expect(text.contains("""
                    guard let neu = Uhrzeit(eingabe: text) else {
                        unlesbar = true
                        return
                    }
                    unlesbar = false
                    text = neu.text
                    if neu != zeit { setzen(neu) }
            """))
        #expect(text.contains(".onChange(of: text) { _, neu in if Uhrzeit(eingabe: neu) != nil { unlesbar = false } }"))
        #expect(text.contains("if beginnUnlesbar || endeUnlesbar {\n                Erlaeuterung(Stundenplantext.uhrzeitWarnung, warnung: true)"))
    }

    @Test("B12 am Quelltext: Ein unlesbarer Tag im Unterblatt „Neuer Plan“ warnt und legt nichts an, ein lesbarer nimmt die Warnung zurück (R-BU5-01)")
    func unlesbarerTagWarnt() throws {
        let blatt = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        #expect(blatt.contains("Datumsfeld(tag: $ab, unlesbar: $unlesbar)"))
        #expect(blatt.contains("if unlesbar {\n                    Erlaeuterung(Stundenplantext.tagWarnung, warnung: true)"))
        #expect(blatt.contains("Schreibende.abschliessen()\n        guard !unlesbar else { return }\n        if speicher.planAnlegen(ab: ab)"))
        let feld = try HuelltabellePruefungen.quelle("Gestaltung/Dialograhmen.swift")
        #expect(feld.contains("""
                    if let unlesbar, let getippt = zwischenstand, Tag(deutsch: getippt) == nil {
                        unlesbar.wrappedValue = true
                        return
                    }
            """))
        #expect(feld.contains("if neu.map({ Tag(deutsch: $0) != nil }) ?? true { unlesbar?.wrappedValue = false }"))
    }

    // ── ⌘Z und ⇧⌘Z auf der Seite „Stundenplan“ (E2302) ────────────────────

    @Test("R-BU5N-01: ⌘Z zählt nur Getipptes in seinem Fenster; was in einem geschlossenen Bogen stehen blieb, gehört nicht dazu")
    func getipptesJeFenster() throws {
        #expect(Schreibende.gehoert(7, zu: 7) && !Schreibende.gehoert(7, zu: 8) && !Schreibende.gehoert(7, zu: nil))
        #expect(Schreibende.gehoert(nil, zu: 8), "ohne bekanntes Fenster zählt es wie bisher überall")
        let befehle = try HuelltabellePruefungen.quelle("App/Befehle.swift")
        #expect(befehle.components(separatedBy: "getippt: Schreibende.offen(in: feld.window), speicher)").count == 3, "⌘Z und ⇧⌘Z")
    }

    /// Je Schritt am Stundenplan ein Griff, wie ihn die Seite auslöst.
    private static let griffe: [(name: String, tun: @MainActor (Planungsspeicher) -> Void)] = [
        (Schrittname.stundeHinzufuegen, { $0.rasterstundeHinzufuegen() }),
        (Schrittname.stundenzeitAendern, { $0.stundenzeitSetzen(1, beginn: uhr("07:50")) }),
        (Schrittname.unterrichtsstundeEintragen,
         { $0.unterrichtsstundeEintragen(klasse: "k1", tag: .freitag, lage: .stunde(1)) }),
        (Schrittname.unterrichtsstundeAendern, { s in
            guard let alt = s.planung?.stundenplan.plaene.first?.eintraege.first else { return }
            var neu = alt
            neu.raum = "318"
            s.unterrichtsstundeAendern(alt, zu: neu)
        }),
        (Schrittname.unterrichtsstundeVerschieben, { s in
            guard let eintrag = s.planung?.stundenplan.plaene.first?.eintraege.first else { return }
            s.unterrichtsstundeVerschieben(eintrag, nach: .freitag, stunde: 2)
        }),
        (Schrittname.unterrichtsstundeEntfernen, { s in
            guard let eintrag = s.planung?.stundenplan.plaene.first?.eintraege.first else { return }
            s.unterrichtsstundeEntfernen(eintrag)
        }),
        (Schrittname.letzteStundeEntfernen, { $0.letzteRasterstundeEntfernen() }),
        (Schrittname.wechselAendern, { $0.wechselregelWaehlen(.fortlaufend) }),
        (Schrittname.planAnlegen, { $0.planAnlegen(ab: $0.planung?.start.plus(tage: 14) ?? .heute) }),
        (Schrittname.planLoeschen, { $0.planLoeschen(0) }),
    ]

    @Test("E2302: Auf der Seite „Stundenplan“ nimmt ⌘Z jeden Schritt am Stundenplan zurück, ⇧⌘Z bringt ihn wieder, das Blatt bleibt offen")
    func widerrufenAufDerSeite() throws {
        #expect(Set(Self.griffe.map(\.name)) == Schrittname.stundenplan, "jeder Schritt am Stundenplan kommt vor")
        for griff in Self.griffe {
            let s = Planungsspeicher(vorschau: try Self.planung())
            s.offenerDialog = .klassen
            s.stundenplanseiteOffen = true
            // Der letzte Plan lässt sich nicht löschen.
            if griff.name == Schrittname.planLoeschen { s.planAnlegen(ab: s.planung?.start.plus(tage: 7) ?? .heute) }
            let vorher = try #require(s.planung?.stundenplan)
            griff.tun(s)
            let nachher = try #require(s.planung?.stundenplan)
            #expect(nachher != vorher, Comment(rawValue: "Vorbedingung: \(griff.name) ändert den Plan"))
            #expect(s.kannWiderrufen && s.widerrufenTitel == "Widerrufen: " + griff.name, Comment(rawValue: s.widerrufenTitel))
            s.widerrufen()
            #expect(s.planung?.stundenplan == vorher, Comment(rawValue: "⌘Z: \(griff.name)"))
            #expect(s.kannWiederholen && s.wiederholenTitel == "Wiederholen: " + griff.name, Comment(rawValue: s.wiederholenTitel))
            s.wiederholen()
            #expect(s.planung?.stundenplan == nachher, Comment(rawValue: "⇧⌘Z: \(griff.name)"))
            #expect(s.offenerDialog == .klassen, "das Blatt bleibt offen")
        }
    }

    @Test("E2302: Mehrere Schritte gehen nacheinander zurück, bis zu dem, was auf der Seite nicht zu sehen ist; dort ruht ⌘Z")
    func widerrufenNurSichtbares() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        s.offenerDialog = .klassen
        let neu = try #require(s.klasseHinzufuegen())
        s.stundenplanseiteOffen = true
        #expect(!s.kannWiderrufen && s.widerrufenTitel == "Widerrufen", "die neue Klasse ist auf dieser Seite nicht zu sehen")
        let vorher = try #require(s.planung?.stundenplan)
        s.unterrichtsstundeEintragen(klasse: neu, tag: .freitag, lage: .stunde(1))
        s.unterrichtsstundeEintragen(klasse: neu, tag: .freitag, lage: .stunde(2))
        s.widerrufen()
        s.widerrufen()
        #expect(s.planung?.stundenplan == vorher)
        s.widerrufen()
        #expect(s.planung?.klasse(neu) != nil && s.verlauf.zurueck.count == 1, "die Klasse bleibt, ihr Schritt wartet")
        s.wiederholen()
        s.wiederholen()
        #expect(s.planung?.stundenplan.plaene[0].eintraege.filter { $0.klasseId == neu }.count == 2)

        // Auf den anderen Seiten und unter einem Bogen ruht der Verlauf wie bisher.
        s.stundenplanseiteOffen = false
        let stand = s.planung
        #expect(!s.kannWiderrufen && s.widerrufenTitel == "Widerrufen")
        s.widerrufen()
        s.stundenplanseiteOffen = true
        let erster = try #require(stand?.stundenplan.plaene[0].eintraege.first)
        s.unterrichtsstundeFuer = Unterrichtsstundenwahl(eintrag: erster, plan: 0)
        #expect(!s.kannWiderrufen && s.widerrufenTitel == "Widerrufen", "unter dem Unterblatt ruht der Verlauf")
        s.widerrufen()
        s.unterrichtsstundeFuer = nil
        #expect(s.planung == stand)
        // Nach dem Schließen gilt der Verlauf der Planung wie bisher, auch mit stehengebliebenem Merker.
        s.offenerDialog = .ferien
        #expect(!s.kannWiderrufen, "in einem anderen Blatt ruht er")
        s.offenerDialog = nil
        #expect(s.kannWiderrufen)
    }

    /// Ein Textfeld mit seinem Verlauf, wie ihn der Feldeditor führt.
    @MainActor
    private final class Schreibfeld {
        let griffe = UndoManager()
        private(set) var text: String

        init(_ text: String) {
            self.text = text
            griffe.groupsByEvent = false
        }

        func setzen(_ neu: String) {
            let alt = text
            griffe.beginUndoGrouping()
            griffe.registerUndo(withTarget: self) { feld in MainActor.assumeIsolated { feld.setzen(alt) } }
            griffe.endUndoGrouping()
            text = neu
        }
    }

    @Test("R-BU4-02: Am Datumsfeld ist nur offen, was noch nicht gilt; eine Pfeiltaste und zurückgenommenes Getipptes sind es nicht")
    func offenesDatum() throws {
        let tag = try #require(Tag(iso: "2026-08-17"))
        #expect(Datumsfeld.offen("17.08.20269", tag: tag) && Datumsfeld.offen("", tag: tag))
        #expect(!Datumsfeld.offen("17.08.2026", tag: tag) && !Datumsfeld.offen(nil, tag: tag))
    }

    @Test("E2302: Außerhalb der Seite „Stundenplan“ gehören ⌘Z und ⇧⌘Z dem Textfeld mit der Schreibmarke, auch ohne Getipptes (E87)")
    func griffeAufAnderenSeiten() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        for dialog in [nil, .klassen] as [Dialogfenster?] {
            s.offenerDialog = dialog
            let feld = Schreibfeld("K6a")
            #expect(Befehle.gehoertDemFeld(zurueck: true, feld.griffe, getippt: false, s))
            #expect(Befehle.gehoertDemFeld(zurueck: false, feld.griffe, getippt: false, s))
            feld.setzen("K6b")
            #expect(Befehle.gehoertDemFeld(zurueck: true, feld.griffe, getippt: false, s) && feld.text == "K6a")
            #expect(Befehle.gehoertDemFeld(zurueck: false, feld.griffe, getippt: false, s) && feld.text == "K6b")
        }
    }

    @Test("E2309: Auf der Seite „Stundenplan“ gehören ⌘Z und ⇧⌘Z dem Uhrzeitfeld nur, solange dort etwas getippt ist")
    func griffeImUhrzeitfeld() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        s.offenerDialog = .klassen
        s.stundenplanseiteOffen = true
        s.rasterstundeHinzufuegen()
        #expect(s.kannWiderrufen)
        @MainActor func griff(_ zurueck: Bool, _ feld: Schreibfeld, getippt: Bool) -> Bool {
            Befehle.gehoertDemFeld(zurueck: zurueck, feld.griffe, getippt: getippt, s)
        }
        // Getipptes überholt kein Schritt am Stundenplan (R-H1-01), und das Feld nimmt es selbst zurück.
        let getippt = Schreibfeld("08:00")
        getippt.setzen("07:5")
        #expect(griff(false, getippt, getippt: true) && getippt.text == "07:5", "⇧⌘Z lässt Getipptes stehen")
        #expect(griff(true, getippt, getippt: true) && getippt.text == "08:00", "⌘Z nimmt es zurück")
        #expect(griff(false, getippt, getippt: false) && getippt.text == "07:5", "⇧⌘Z bringt es wieder")
        // Was ein Schritt am Stundenplan ins Feld setzt, ist nicht getippt, auch wenn es im Verlauf des Felds steht.
        let gesetzt = Schreibfeld("07:45")
        gesetzt.setzen("08:00")
        #expect(!griff(false, gesetzt, getippt: false) && gesetzt.text == "08:00", "⇧⌘Z gilt dem Stundenplan")
        #expect(!griff(true, gesetzt, getippt: false) && gesetzt.text == "08:00", "ein zweites ⌘Z auch, das Feld bleibt")
        // Nach einem ⌘Z am Stundenplan gilt auch ⇧⌘Z ihm, nicht dem vorher zurückgenommenen Getippten.
        let folge = Schreibfeld("08:00")
        folge.setzen("9")
        #expect(griff(true, folge, getippt: true) && !griff(true, folge, getippt: false))
        #expect(!griff(false, folge, getippt: false) && folge.text == "08:00", "in der Folge, in der zurückgenommen wurde")
        // Nichts im Feld, Getipptes nur in einem anderen: Der Griff gilt dem Stundenplan.
        #expect(!griff(true, Schreibfeld("08:00"), getippt: true) && !griff(false, Schreibfeld("08:00"), getippt: true))
        // Hat der Stundenplan nichts zurückzunehmen, bleibt Getipptes für ⇧⌘Z erhalten.
        s.verlauf.leeren()
        let allein = Schreibfeld("08:00")
        allein.setzen("9")
        #expect(griff(true, allein, getippt: true) && !griff(true, allein, getippt: false))
        #expect(griff(false, allein, getippt: false) && allein.text == "9")
    }

    @Test("E2302 am Quelltext: Jeder Schritt am Stundenplan steht in der Liste, und das Blatt meldet die gewählte Seite")
    func widerrufenAmQuelltext() throws {
        let schritte = try HuelltabellePruefungen.quelle("Speicher/Planungsspeicher+Stundenplan.swift")
        let katalog = try HuelltabellePruefungen.quelle("Speicher/Schrittname.swift")
        let liste = try #require(katalog.components(separatedBy: "static let stundenplan: Set<String> = [").dropFirst().first?
            .components(separatedBy: "]").first)
        let namen = schritte.matches(of: /aendern\(Schrittname\.(\w+)\)/).map { String($0.output.1) }
        #expect(!namen.isEmpty)
        for name in namen { #expect(liste.contains(name), Comment(rawValue: "\(name) fehlt in Schrittname.stundenplan")) }
        let blatt = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/KlassenDialog.swift")
        #expect(blatt.contains(".onChange(of: bereich, initial: true) { speicher.stundenplanseiteOffen = $1 == .stundenplan }"))
    }

    // ── B10: welchen Plan die Seite zeigt ─────────────────────────────────

    @Test("B10: Die Seite zeigt nach jedem Schritt, auch nach ⌘Z, den Plan, an dem sich etwas geändert hat, sonst bleibt sie")
    func gezeigterPlan() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        let feb = try #require(Tag(iso: "2027-02-01"))
        func stand() throws -> Stundenplan { try #require(s.planung?.stundenplan) }
        /// Der gezeigte Plan nach einem Griff, wie ihn die Seite daraus bildet.
        func danach(_ gezeigt: Tag?, _ griff: () -> Void) throws -> Tag? {
            let vorher = try stand()
            griff()
            #expect(try stand() != vorher)
            return try stand().zuZeigen(nach: vorher, gezeigt: gezeigt)
        }
        #expect(try danach(nil) { s.planAnlegen(ab: feb) } == feb, "der neue")
        #expect(try danach(feb) { s.widerrufen() } == nil, "nach ⌘Z der, der dort gilt")
        #expect(try danach(nil) { s.wiederholen() } == feb)
        let eintrag = try #require(try stand().plaene[1].eintraege.first)
        #expect(try danach(feb) { s.unterrichtsstundeEntfernen(eintrag, plan: 1) } == feb)
        // Angesehen wird inzwischen der erste Plan, ⌘Z ändert den zweiten.
        #expect(try danach(nil) { s.widerrufen() } == feb, "⌘Z ändert nichts ungesehen (E2302)")
        // Gleiche Pläne ließen sich hier nicht unterscheiden.
        s.unterrichtsstundeEntfernen(eintrag, plan: 1)
        #expect(try danach(nil) { s.planLoeschen(0) } == nil, "der nächste steht an dessen Stelle")
        #expect(try danach(nil) { s.widerrufen() } == nil)
        #expect(try danach(feb) { s.planLoeschen(1) } == nil)
        s.widerrufen()
        // Ein dritter kommt dazu und geht mit ⌘Z wieder, während der erste gezeigt ist: An seinem Tag gilt jetzt der zweite.
        #expect(s.planAnlegen(ab: feb.plus(tage: 63)))
        #expect(try danach(nil) { s.widerrufen() } == feb)
        // Zeitraster und Wechselregel gelten für alle Pläne: Die Seite bleibt, auch wo nur der andere Plan einen Eintrag umstellt.
        #expect(try danach(nil) { s.wechselregelWaehlen(.kalenderwoche) } == nil)
        #expect(try danach(feb) { s.rasterstundeHinzufuegen() } == feb)
        s.unterrichtsstundeEintragen(klasse: "k3", tag: .freitag, lage: .stunde(3), plan: 1)
        #expect(try danach(nil) { s.letzteRasterstundeEntfernen() } == nil)
        #expect(try danach(nil) { s.widerrufen() } == nil)
    }

    @Test("E2372: Gilt ein Plan nach einer Änderung des Zeitraums an keinem Tag mehr, steht es in der Wahl „Plan“ dabei")
    func planOhneGeltung() throws {
        let nie = " (gilt an keinem Tag)"
        var p = try Self.planung()
        let (start, zweiter, dritter) = (try #require(Tag(iso: "2026-08-10")), try #require(Tag(iso: "2026-09-07")),
                                         try #require(Tag(iso: "2027-02-01")))
        p.stundenplan.planAnlegen(ab: zweiter)
        p.stundenplan.planAnlegen(ab: dritter)
        func wahl(_ start: Tag, _ wochen: Int) -> [String] {
            var q = p
            q.start = start
            q.wochen = wochen
            return q.stundenplan.plaene.map { Stundenplantext.planwahl($0, in: q) }
        }
        #expect(wahl(start, 40) == ["ab 10.08.2026", "ab 07.09.2026", "ab 01.02.2027"], "jeder gilt")
        // Der Beginn rückt nach hinten: Am ersten Tag der Planung gilt schon der nächste.
        #expect(wahl(zweiter.plus(tage: -7), 40) == ["ab 31.08.2026", "ab 07.09.2026", "ab 01.02.2027"], "noch eine Woche")
        #expect(wahl(zweiter, 40) == ["ab 07.09.2026" + nie, "ab 07.09.2026", "ab 01.02.2027"])
        #expect(wahl(zweiter.plus(tage: 2), 40) == wahl(zweiter, 40), "gerechnet wird ab dem Montag der Woche")
        #expect(wahl(dritter.plus(tage: -7), 10) == ["ab 25.01.2027" + nie, "ab 07.09.2026", "ab 01.02.2027"])
        #expect(wahl(dritter, 10) == ["ab 01.02.2027" + nie, "ab 07.09.2026" + nie, "ab 01.02.2027"])
        // Das Ende rückt nach vorn: Der Plan beginnt nach dem letzten Tag, dem Sonntag der letzten Woche.
        #expect(wahl(start, 26) == ["ab 10.08.2026", "ab 07.09.2026", "ab 01.02.2027"], "seine erste Woche ist die letzte")
        #expect(wahl(start, 25) == ["ab 10.08.2026", "ab 07.09.2026", "ab 01.02.2027" + nie])
        #expect(wahl(start, 4) == ["ab 10.08.2026", "ab 07.09.2026" + nie, "ab 01.02.2027" + nie])
        // Ein Plan, der nur am letzten Tag gilt, trägt den Zusatz nicht.
        p.stundenplan.plaene[2] = Stundenplan.Plan(ab: start.plus(tage: 40 * 7 - 1), eintraege: [])
        #expect(!p.giltNie(p.stundenplan.plaene[2]) && wahl(start, 39).last?.hasSuffix(nie) == true)
        // Jeder Plan ohne Zusatz gilt an einem Tag, jeder mit ihm an keinem: gezählt über alle Tage.
        for (anfang, wochen) in [(start, 40), (zweiter, 40), (zweiter, 1), (dritter, 10), (start, 4), (start, 39)] {
            var q = p
            q.start = anfang
            q.wochen = wochen
            let gilt = Set((0..<wochen * 7).compactMap { q.stundenplan.plan(am: anfang.montagDerWoche.plus(tage: $0))?.ab?.iso ?? "von Anfang an" })
            for plan in q.stundenplan.plaene {
                #expect(q.giltNie(plan) == !gilt.contains(plan.ab?.iso ?? "von Anfang an"), "\(anfang.iso), \(wochen) Wochen, \(plan.ab?.iso ?? "erster")")
            }
        }
        // Nur in der Wahl: Der Satz im Unterblatt „Neuer Plan“ bleibt, wie er ist.
        #expect(!Stundenplantext.planvorlage(ab: zweiter, in: p).contains("keinem"))
    }

    @Test("F109-08 am Quelltext: Die Wahl „Plan“ greift nach dem ersten Tag des Plans, nicht nach seiner Stelle")
    func planwahlOhneStelle() throws {
        let text = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift"))
        #expect(text.contains("set: { gewaehlt = $0 })) {") && text.contains(".tag(Planwahl(ab: $0.ab))"))
        #expect(!text.contains("plaene[$0]") && !text.contains(".tag($0.offset)"))
        #expect(text.contains("Text(Stundenplantext.planwahl($0, in: planung))"), "die Wahl nennt, dass ein Plan an keinem Tag gilt (E2372)")
    }

    @Test("B10: Die Wahl nennt jeden Plan mit seinem ersten Tag, den ersten mit dem Beginn der Planung")
    func plannamen() throws {
        var p = try Self.planung()
        p.stundenplan.planAnlegen(ab: try #require(Tag(iso: "2027-02-01")))
        #expect(p.stundenplan.plaene.map { Stundenplantext.plan($0, in: p) } == ["ab 10.08.2026", "ab 01.02.2027"])
        #expect(Stundenplantext.planvorlage(ab: try #require(Tag(iso: "2027-03-01")), in: p)
                == "Der neue Plan beginnt als Kopie des Plans ab 01.02.2027, der bis zum Vortag gilt.")
        // Eine Datei kann auch einen ersten Plan mit späterem Beginn nennen.
        p.stundenplan.plaene.removeFirst()
        #expect(Stundenplantext.planvorlage(ab: try #require(Tag(iso: "2026-10-05")), in: p)
                == "Der neue Plan beginnt als Kopie des Plans ab 01.02.2027.")
    }

    // ── E2303: Doppelklick auf einen Eintrag ──────────────────────────────

    /// Beim Öffnen steht der Plan da, der heute gilt, und das Raster bearbeitet genau diesen (R-BU5-04).
    @Test("E2303: Ein Rechtsklick auf eine Kachel der Seite zeigt das Menü, und „Bearbeiten …“ öffnet genau diesen Eintrag des Plans, der heute gilt",
          arguments: [("2027-01-31", 0), ("2027-02-01", 1)])
    func rechtsklick(heute: String, stelle: Int) throws {
        var p = try Self.planung()
        p.stundenplan.planAnlegen(ab: try #require(Tag(iso: "2027-02-01")))
        p.stundenplan.plaene[1].eintraege.removeAll { $0.tag == .mittwoch }
        #expect(p.stundenplan.plaene[1].eintraege != p.stundenplan.plaene[0].eintraege)
        let tag = try #require(Tag(iso: heute))
        let s = Planungsspeicher(vorschau: p)
        s.offenerDialog = .klassen
        s.stundenplanseiteOffen = true
        let vorher = try #require(s.planung)
        // Die ganze Seite in einem Fenster, das nie auf den Bildschirm kommt.
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 640), styleMask: [.titled], backing: .buffered,
                               defer: false)
        fenster.isReleasedWhenClosed = false
        let seite = NSHostingView(rootView: Form { Stundenplanseite(planung: vorher, gewaehlt: .constant(nil), heute: tag) }.formStyle(.grouped)
            .frame(width: 800, height: 640).environment(s))
        fenster.contentView = seite
        seite.layoutSubtreeIfNeeded()

        var geoeffnet: [Eintrag] = []
        for y in stride(from: 630.0, to: 10, by: -10) {
            for x in stride(from: 20.0, to: 790, by: 30) {
                guard let menue = Widerrufprobe.kontextmenue(fenster, NSPoint(x: x, y: y)), !menue.items.isEmpty else { continue }
                #expect(menue.items.filter { !$0.isSeparatorItem }.map(\.title)
                        == ["Bearbeiten …", "Weiteres wiederkehrendes Vorhaben", "Wiederkehrendes Vorhaben entfernen"])
                #expect(s.unterrichtsstundeFuer == nil)
                menue.performActionForItem(at: 0)
                let wahl = try #require(s.unterrichtsstundeFuer, "„Bearbeiten …“ öffnet das Unterblatt")
                #expect(wahl.plan == stelle)
                if !geoeffnet.contains(wahl.eintrag) { geoeffnet.append(wahl.eintrag) }
                s.unterrichtsstundeFuer = nil
            }
        }
        #expect(Set(geoeffnet) == Set(vorher.stundenplan.plaene[stelle].eintraege), "jede Kachel öffnet sich selbst, keine fehlt")
        // Von oben nach unten und in der Zeile von links nach rechts, wie sie dastehen.
        #expect(geoeffnet.first?.tag == .dienstag && geoeffnet.dropFirst().first?.tag == .montag, "1. Stunde vor 2. Stunde")
        #expect(s.planung == vorher, "das Öffnen ändert nichts am Stundenplan")
    }

    // ── E2304: Ziehen und Ablegen ─────────────────────────────────────────

    @Test("E2304: Ein verschobener Eintrag nimmt Raum und Woche mit, alle anderen Einträge bleiben, und es ist ein Schritt")
    func verschieben() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        let vorher = try #require(s.planung?.stundenplan.plaene.first?.eintraege)
        // K6a, Dienstag, 1. Stunde, Raum 204, auf Freitag, 2. Stunde.
        #expect(s.unterrichtsstundeVerschieben(vorher[0], nach: .freitag, stunde: 2))
        var erwartet = vorher
        erwartet[0] = Eintrag(klasseId: "k1", tag: .freitag, lage: .stunde(2), raum: "204")
        #expect(s.planung?.stundenplan.plaene.first?.eintraege == erwartet, "nur dieser Eintrag ändert sich, an seiner Stelle")
        // 7b, Montag, 2. Stunde, B-Woche, Raum 112, auf Montag, 1. Stunde.
        #expect(s.unterrichtsstundeVerschieben(vorher[1], nach: .montag, stunde: 1))
        erwartet[1] = Eintrag(klasseId: "k2", tag: .montag, lage: .stunde(1), woche: .b, raum: "112")
        #expect(s.planung?.stundenplan.plaene.first?.eintraege == erwartet)
        #expect(s.verlauf.zurueck.count == 2 && s.widerrufenTitel == "Widerrufen: Wiederkehrendes Vorhaben verschieben",
                Comment(rawValue: s.widerrufenTitel))
        s.widerrufen()
        s.widerrufen()
        #expect(s.planung?.stundenplan.plaene.first?.eintraege == vorher, "⌘Z bringt jeden an seinen alten Platz")
    }

    @Test("E2304: In einer Stunde gilt deren Zeit; außerhalb des Zeitrasters bleibt eine eigene Uhrzeit, aus einer Stunde wird „ohne Uhrzeit“")
    func verschiebenUndDieUhrzeit() throws {
        let eintraege = try #require(try Self.planung().stundenplan.plaene.first?.eintraege)
        let halle = Stundenplan.Lage.zeit(beginn: Self.uhr("14:15"), ende: Self.uhr("15:45"))
        for (stelle, tag, stunde, lage) in [(4, Wochentag.freitag, 1, .stunde(1)), (4, .freitag, nil, halle), (3, .mittwoch, 2, .stunde(2)),
                                            (3, .freitag, nil, .ohneUhrzeit), (0, .dienstag, nil, .ohneUhrzeit), (0, .donnerstag, nil, .ohneUhrzeit)]
            as [(Int, Wochentag, Int?, Stundenplan.Lage)] {
            let s = Planungsspeicher(vorschau: try Self.planung())
            #expect(s.unterrichtsstundeVerschieben(eintraege[stelle], nach: tag, stunde: stunde))
            let neu = try #require(s.planung?.stundenplan.plaene.first?.eintraege[stelle])
            #expect(neu.tag == tag && neu.lage == lage && neu.raum == eintraege[stelle].raum, Comment(rawValue: "\(neu)"))
        }
    }

    @Test("E2304: In derselben Zelle abgelegt geschieht nichts; steht das Vorhaben am Ziel schon, bleibt alles und eine Meldung sagt es")
    func verschiebenOhneWirkung() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        let vorher = try #require(s.planung)
        let eintraege = vorher.stundenplan.plaene[0].eintraege
        #expect(!s.unterrichtsstundeVerschieben(eintraege[0], nach: .dienstag, stunde: 1))
        #expect(!s.unterrichtsstundeVerschieben(eintraege[4], nach: .mittwoch, stunde: nil))
        #expect(s.meldungen.isEmpty, "dieselbe Zelle ist kein Fehler")
        // K6a jede Woche steht am Dienstag in der 1. Stunde; ein zweiter Eintrag derselben Klasse passt dort nicht hin.
        let zweiter = try #require(s.unterrichtsstundeEintragen(klasse: "k1", tag: .donnerstag, lage: .stunde(1)))
        let stand = s.planung
        #expect(!s.unterrichtsstundeVerschieben(zweiter, nach: .dienstag, stunde: 1))
        #expect(s.planung == stand && s.meldungen.last?.text == "Dieses regelmäßig wiederkehrende Vorhaben steht schon im Stundenplan.",
                Comment(rawValue: s.meldungen.last?.text ?? "keine Meldung"))
        // Eine Stunde, die das Raster nicht hat, und ein Eintrag, den es nicht mehr gibt.
        #expect(!s.unterrichtsstundeVerschieben(zweiter, nach: .freitag, stunde: 9))
        s.unterrichtsstundeEntfernen(zweiter)
        #expect(!s.unterrichtsstundeVerschieben(zweiter, nach: .freitag, stunde: 1))
        #expect(s.planung?.stundenplan == vorher.stundenplan)
    }

    /// Die Seite in ihrem Formular, so groß wie in ⌘K, mit dem Merker des Knopfs von außen.
    private struct Rollblatt: View {
        final class Merker { var waechst = false }
        let speicher: Planungsspeicher
        let merker: Merker

        var body: some View {
            if let planung = speicher.planung {
                Seitenform { Stundenplanseite(planung: planung, gewaehlt: .constant(nil)) }
                    .modifier(Mitrollen(waechst: Binding(get: { merker.waechst }, set: { merker.waechst = $0 })))
                    .frame(width: 730, height: 732)
                    .environment(speicher)
            }
        }
    }

    @Test("E2371: Nach „Stunde hinzufügen“ steht das Ende der Seite, wo es stand, wo immer das Blatt gerollt ist; ⇧⌘Z, eine Uhrzeit und die Wochen rollen nicht",
          arguments: [0, 20, 200])
    func rollenBeimHinzufuegen(ueberDemEnde: CGFloat) throws {
        let (s, merker, fenster, inhalt) = try Self.rollblatt(stunden: 6)
        defer { withExtendedLifetime(fenster) {} }
        func anordnen() { Self.anordnen(inhalt) }
        let rolle = try #require(Self.rolle(inhalt))
        func hoehe() -> CGFloat { rolle.documentView?.frame.height ?? 0 }
        func oben() -> CGFloat { rolle.contentView.bounds.minY }
        /// Der Abstand vom Ende der Seite: Bleibt er, steht der Knopf, wo er stand.
        func rest() -> CGFloat { hoehe() - rolle.contentView.bounds.maxY }
        rolle.contentView.scroll(to: NSPoint(x: 0, y: hoehe() - rolle.contentView.bounds.height - ueberDemEnde))
        rolle.reflectScrolledClipView(rolle.contentView)
        anordnen()
        #expect(abs(rest() - ueberDemEnde) < 1)

        for zahl in 7...8 {
            let davor = hoehe()
            merker.waechst = true
            s.rasterstundeHinzufuegen()
            anordnen()
            #expect(s.planung?.stundenplan.stunden.count == zahl)
            #expect(hoehe() - davor > 60, "die Seite ist gewachsen: \(davor) → \(hoehe())")
            #expect(abs(rest() - ueberDemEnde) < 1, "\(zahl). Stunde: \(rest()) statt \(ueberDemEnde) über dem Ende")
            #expect(!merker.waechst, "gilt nur einmal")
        }

        // Eine Stunde weg und wieder dazu: Das Ziel kann dasselbe sein wie beim vorigen Mal (BV-R-01).
        s.letzteRasterstundeEntfernen()
        anordnen()
        let restDavor = rest()
        merker.waechst = true
        s.rasterstundeHinzufuegen()
        anordnen()
        #expect(abs(rest() - restDavor) < 1, "wieder hinzugefügt: \(rest()) statt \(restDavor) über dem Ende")

        s.widerrufen()
        anordnen()
        var (hoeheDavor, obenDavor) = (hoehe(), oben())
        s.wiederholen()
        anordnen()
        #expect(hoehe() > hoeheDavor)
        #expect(abs(oben() - obenDavor) < 1, "⇧⌘Z rollt das Blatt nicht")
        s.stundenzeitSetzen(8, ende: Self.uhr("17:17"))
        anordnen()
        #expect(abs(oben() - obenDavor) < 1, "eine Uhrzeit rollt das Blatt nicht")
        (hoeheDavor, obenDavor) = (hoehe(), oben())
        s.wechselregelWaehlen(.fortlaufend)
        anordnen()
        #expect(hoehe() > hoeheDavor)
        #expect(abs(oben() - obenDavor) < 1, "die A- und B-Wochen rollen das Blatt nicht")
    }

    @Test("E2371: Auf einer Seite, die kürzer ist als das Blatt, gilt der Merker auch nur für die neue Stunde; die Wochen danach rollen nicht")
    func rollenAufKurzerSeite() throws {
        let (s, merker, fenster, inhalt) = try Self.rollblatt(stunden: 0)
        defer { withExtendedLifetime(fenster) {} }
        let rolle = try #require(Self.rolle(inhalt))
        func hoehe() -> CGFloat { rolle.documentView?.frame.height ?? 0 }
        merker.waechst = true
        s.rasterstundeHinzufuegen()
        Self.anordnen(inhalt)
        #expect(hoehe() < rolle.contentView.bounds.height, "die Seite passt noch ins Blatt: \(hoehe())")
        #expect(!merker.waechst)
        s.wechselregelWaehlen(.fortlaufend)
        Self.anordnen(inhalt)
        #expect(hoehe() > rolle.contentView.bounds.height, "jetzt gäbe es etwas zu rollen: \(hoehe())")
        #expect(rolle.contentView.bounds.minY < 1)
    }

    /// Die Seite im Fenster, mit so vielen Stunden im Zeitraster.
    private static func rollblatt(stunden: Int) throws -> (Planungsspeicher, Rollblatt.Merker, NSWindow, NSView) {
        var p = try planung()
        while p.stundenplan.stunden.count > stunden { p.stundenplan.letzteStundeEntfernen() }
        while p.stundenplan.stunden.count < stunden { p.stundenplan.stunden.append(p.stundenplan.naechsteStunde) }
        let s = Planungsspeicher(vorschau: p)
        s.offenerDialog = .klassen
        s.stundenplanseiteOffen = true
        let merker = Rollblatt.Merker()
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 730, height: 732), styleMask: [.titled], backing: .buffered, defer: false)
        fenster.isReleasedWhenClosed = false
        let inhalt = NSHostingView(rootView: Rollblatt(speicher: s, merker: merker))
        fenster.contentView = inhalt
        anordnen(inhalt)
        return (s, merker, fenster, inhalt)
    }

    /// Was ansteht, in einzelnen Durchgängen der Ereignisschleife ohne Warten.
    private static func anordnen(_ inhalt: NSView) {
        for _ in 0..<12 {
            inhalt.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, 0, false)
        }
    }

    private static func rolle(_ ansicht: NSView) -> NSScrollView? {
        (ansicht as? NSScrollView) ?? ansicht.subviews.lazy.compactMap { rolle($0) }.first
    }

    @Test("E2371 am Quelltext: ⌘K zeigt die Seite mit dem Mitrollen, der Knopf meldet die neue Stunde vor dem Anlegen")
    func mitrollenVerdrahtet() throws {
        let blatt = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/KlassenDialog.swift"))
        #expect(blatt.contains("case .stundenplan: Stundenplanform(planung: planung, gewaehlt: $gezeigterPlan)"))
        let text = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift"))
        #expect(text.contains("vorNeuerStunde: { neueStunde = true }) }\n            .modifier(Mitrollen(waechst: $neueStunde))"))
        #expect(text.contains("vorNeuerStunde: vorNeuerStunde)"))
        #expect(text.contains("vorNeuerStunde()\n                speicher.rasterstundeHinzufuegen()"))
    }

    @Test("E2304: Jede Zelle der Seite nimmt den gezogenen Eintrag an, als „Bewegen“, und legt ihn bei sich ab; Text und Kacheln der Planungsübersicht nimmt keine an")
    func zellenAlsZiel() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        let planung = try #require(s.planung)
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 640), styleMask: [.titled], backing: .buffered,
                               defer: false)
        fenster.isReleasedWhenClosed = false
        let seite = NSHostingView(rootView: Form { Stundenplanseite(planung: planung, gewaehlt: .constant(nil)) }.formStyle(.grouped)
            .frame(width: 800, height: 640).environment(s))
        fenster.contentView = seite
        seite.layoutSubtreeIfNeeded()
        func alle(_ ansicht: NSView) -> [NSView] { [ansicht] + ansicht.subviews.flatMap(alle) }
        let ziele = alle(seite).filter { !$0.registeredDraggedTypes.isEmpty }
        // Fünf Tage; zwei Stunden und „außerhalb des Zeitrasters“.
        #expect(Set(ziele.map { $0.convert($0.bounds, to: nil).midX.rounded() }).count == 5)
        #expect(Set(ziele.map { $0.convert($0.bounds, to: nil).midY.rounded() }).count == 3)
        #expect(ziele.count == 15, "\(ziele.count) Ziele")

        let ablage = NSPasteboard(name: NSPasteboard.Name("E2304-\(UUID().uuidString)"))
        defer { ablage.releaseGlobally() }
        let inhalte: [(typ: String, daten: Data, angenommen: Bool)] = [
            (UTType.stundenplaneintrag.identifier, Data(), true),
            (UTType.vorhabenverweis.identifier, try JSONEncoder().encode(Vorhabenverweis(ids: ["v1"])), false),
            (UTType.utf8PlainText.identifier, Data("Photosynthese".utf8), false),
        ]
        for inhalt in inhalte {
            let stueck = NSPasteboardItem()
            stueck.setData(inhalt.daten, forType: NSPasteboard.PasteboardType(inhalt.typ))
            ablage.clearContents()
            ablage.writeObjects([stueck])
            for ziel in ziele {
                for (arten, erwartet) in [([.copy, .move], .move), (.copy, .copy)] as [(NSDragOperation, NSDragOperation)] {
                    let zug = Ablageattrappe(fenster: fenster, ort: ziel.convert(NSPoint(x: ziel.bounds.midX, y: ziel.bounds.midY), to: nil),
                                             ablage: ablage, arten: arten, quelle: nil)
                    let antwort = (ziel.draggingEntered(zug), ziel.draggingUpdated(zug))
                    ziel.draggingExited(zug)
                    let soll: NSDragOperation = inhalt.angenommen ? erwartet : []
                    #expect(antwort == (soll, soll), Comment(rawValue: "\(inhalt.typ), Arten \(arten.rawValue): \(antwort)"))
                }
            }
        }
        #expect(s.planung == planung, "das Überfahren ändert nichts")

        // Ablegen in jeder Zelle, von oben nach unten und von links nach rechts: K6a vom Dienstag, 1. Stunde.
        func mitte(_ ansicht: NSView) -> NSPoint { ansicht.convert(NSPoint(x: ansicht.bounds.midX, y: ansicht.bounds.midY), to: nil) }
        let zellen = ziele.sorted { a, b in
            let (x, y) = (mitte(a), mitte(b))
            return abs(x.y - y.y) > 1 ? x.y > y.y : x.x < y.x
        }
        let eintrag = try #require(planung.stundenplan.plaene.first?.eintraege.first)
        // Je Zelle einmal allein und einmal mit einer Dateizusage daneben, wie SwiftUI sie beim Ziehen mitgibt.
        // Beides je Zelle neu: Ein Stück gehört zu genau einer Ablage.
        func stueck(mitZusage: Bool) -> any NSPasteboardWriting {
            if mitZusage {
                let zusage = EintragMitZusage()
                zusage.fileType = UTType.stundenplaneintrag.identifier
                zusage.delegate = zusage
                return zusage
            }
            let allein = NSPasteboardItem()
            allein.setData(Data(), forType: NSPasteboard.PasteboardType(UTType.stundenplaneintrag.identifier))
            return allein
        }
        let faelle = zellen.enumerated().flatMap { [($0.offset, $0.element, false), ($0.offset, $0.element, true)] }
        for (stelle, zelle, mitZusage) in faelle {
            ablage.clearContents()
            #expect(ablage.writeObjects([stueck(mitZusage: mitZusage)]))
            #expect(ablage.types?.contains(NSPasteboard.PasteboardType(UTType.stundenplaneintrag.identifier)) == true)
            #expect(ablage.canReadObject(forClasses: [NSFilePromiseReceiver.self]) == mitZusage)
            let (tag, stunde) = (Wochentag.allCases[stelle % 5], stelle < 10 ? stelle / 5 + 1 : nil)
            let vergleich = Planungsspeicher(vorschau: planung)
            let wirkt = vergleich.unterrichtsstundeVerschieben(eintrag, nach: tag, stunde: stunde)
            #expect(wirkt == ![1, 12].contains(stelle), "nur die eigene Zelle und Mittwoch außerhalb (K6a steht dort) wirken nicht")
            // Die Zellen gehören zum Stand beim Zeichnen; der Speicher beginnt je Zelle von vorn.
            s.gezogeneUnterrichtsstunde = eintrag
            let zug = Ablageattrappe(fenster: fenster, ort: mitte(zelle), ablage: ablage, arten: [.copy, .move], quelle: nil)
            _ = zelle.draggingEntered(zug)
            #expect(zelle.prepareForDragOperation(zug))
            // Fragt AppKit hier `true` ab, bleibt das Bild am Zeiger rund eine Drittelsekunde stehen, und erst danach zeichnet das
            // Raster (E2308, vom Nutzer am 23.12.2026 bemerkt).
            #expect(!zug.animatesToDestination, "Das Ziehbild verschwindet beim Loslassen")
            #expect(zelle.performDragOperation(zug) == wirkt, "„abgelegt“ nur, wenn sich etwas ändert")
            zelle.concludeDragOperation(zug)
            #expect(s.planung?.stundenplan == vergleich.planung?.stundenplan, "Zelle \(stelle): \(tag) \(stunde.map(String.init) ?? "außerhalb"), Zusage \(mitZusage)")
            #expect(s.gezogeneUnterrichtsstunde == nil, "verbraucht")
            if wirkt { s.widerrufen() }
            #expect(s.planung?.stundenplan == planung.stundenplan)
        }
        // Ohne gemerkten Eintrag, etwa aus einer zweiten Kopie der App, geschieht nichts.
        let fremd = Ablageattrappe(fenster: fenster, ort: mitte(zellen[0]), ablage: ablage, arten: [.copy, .move], quelle: nil)
        _ = zellen[0].draggingEntered(fremd)
        _ = zellen[0].prepareForDragOperation(fremd) && zellen[0].performDragOperation(fremd)
        #expect(s.planung?.stundenplan == planung.stundenplan)
    }

    @Test("E2355: Passen Uhrzeit und Raum in einer Kachel nicht nebeneinander, steht der Raum in einer weiteren Zeile; ein kurzer Raum allein braucht keine",
          arguments: [(Stundenplan.Lage.zeit(beginn: Uhrzeit(minuten: 435), ende: Uhrzeit(minuten: 460)), "Garten", true),
                      (.ohneUhrzeit, "Werkraum", true), (.stunde(1), "204", false)])
    func raumBrichtUm(lage: Stundenplan.Lage, raum: String, weitereZeile: Bool) throws {
        // Die Höhe der höchsten Zelle, im Blatt mit seiner wirklichen Breite. Verglichen wird mit einem Raum aus einem Zeichen.
        func hoehe(_ raum: String) throws -> CGFloat {
            var planung = try Self.planung()
            planung.stundenplan.plaene = [Stundenplan.Plan(eintraege: [Eintrag(klasseId: "k3", tag: .montag, lage: lage, raum: raum)])]
            let fenster = Self.unsichtbar(KlassenDialog(bereich: .stundenplan).environment(Planungsspeicher(vorschau: planung)),
                                          breite: KlassenDialog.blattbreite, hoehe: KlassenDialog.blatthoehe)
            let zellen = Self.ansichten(fenster, Ablagezielansicht.self)
            try #require(zellen.count == 15, "\(zellen.count) Zellen")
            return zellen.map(\.bounds.height).max() ?? 0
        }
        let (kurz, ganz) = (try hoehe("1"), try hoehe(raum))
        #expect((ganz > kurz + 8) == weitereZeile, "\(kurz) → \(ganz) Punkt")
    }

    @Test("E2304: Der Typ des gezogenen Eintrags ist in der Info.plist angemeldet")
    func typAngemeldet() throws {
        let datei = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Beiwerk/Info.plist")
        let liste = try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: datei), format: nil) as? [String: Any])
        let typen = try #require(liste["UTExportedTypeDeclarations"] as? [[String: Any]])
        #expect(Set(typen.compactMap { $0["UTTypeIdentifier"] as? String })
                == [UTType.vorhabenverweis.identifier, UTType.stundenplaneintrag.identifier])
        #expect(typen.allSatisfy { $0["UTTypeConformsTo"] as? [String] == ["public.data"] })
    }

    @Test("E2308: Das Ziel einer Zelle meldet, ob ein Eintrag darüber schwebt, räumt nach Verlassen, Ablegen und Abbruch auf und fängt keinen Klick ab")
    func ablagezielMeldet() throws {
        let ansicht = Ablagezielansicht(frame: NSRect(x: 0, y: 0, width: 100, height: 40))
        let fenster = NSWindow(contentRect: ansicht.frame, styleMask: [.titled], backing: .buffered, defer: false)
        fenster.isReleasedWhenClosed = false
        fenster.contentView = ansicht
        var (meldungen, abgelegt) = ([Bool](), 0)
        ansicht.ueberfahren = { meldungen.append($0) }
        ansicht.ablegen = { abgelegt += 1; return true }
        let ablage = NSPasteboard(name: NSPasteboard.Name("E2308-\(UUID().uuidString)"))
        defer { ablage.releaseGlobally() }
        func zug(_ typ: UTType) -> Ablageattrappe {
            ablage.clearContents()
            ablage.setData(Data(), forType: NSPasteboard.PasteboardType(typ.identifier))
            return Ablageattrappe(fenster: fenster, ort: NSPoint(x: 50, y: 20), ablage: ablage, arten: [.copy, .move], quelle: nil)
        }
        let eintrag = zug(.stundenplaneintrag)
        #expect(ansicht.draggingEntered(eintrag) == .move && meldungen == [true])
        ansicht.draggingExited(eintrag)
        #expect(meldungen == [true, false])
        _ = ansicht.draggingEntered(eintrag)
        #expect(ansicht.prepareForDragOperation(eintrag) && ansicht.performDragOperation(eintrag))
        #expect(meldungen == [true, false, true, false] && abgelegt == 1)
        // ⎋ über der Zelle: AppKit meldet nur das Ende.
        _ = ansicht.draggingEntered(eintrag)
        ansicht.draggingEnded(eintrag)
        #expect(meldungen.suffix(2) == [true, false] && abgelegt == 1)
        #expect(ansicht.draggingEntered(zug(.utf8PlainText)) == [] && meldungen.last == false, "Fremdes färbt die Zelle nicht")
        #expect(ansicht.hitTest(NSPoint(x: 50, y: 20)) == nil, "Klicks gelten dem Inhalt der Zelle")
    }

    @Test("E2304 am Quelltext: Beim Anfassen merkt sich die App den Eintrag und zeigt sein Bild, außerhalb der App lässt er sich nicht ablegen")
    func ziehenAmQuelltext() throws {
        let quelle = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        for zeile in [".onDrag(ziehen) {\n                        Eintragsbild(planung: planung, eintrag: eintrag)",
                      "private func ziehen() -> NSItemProvider {\n        speicher.gezogeneUnterrichtsstunde = eintrag\n",
                      ".dragConfiguration(DragConfiguration(operationsWithinApp: .init(allowCopy: true, allowMove: true),",
                      "operationsOutsideApp: .init(allowCopy: false)))",
                      ".background(ablageziel ? Color.accentColor.opacity(0.15) : Color.clear)",
                      ".background(Ablageziel(ueberfahren: $ablageziel) {",
                      "Stundenplanraster(planung: planung, stelle: stelle)\n                Erlaeuterung(Stundenplantext.bedienhinweis)\n            }"] {
            #expect(quelle.components(separatedBy: zeile).count == 2, Comment(rawValue: zeile))
        }
    }

    @Test("E2305: Der Hinweis unter dem Raster nennt Doppelklick, Rechtsklick und Ziehen")
    func bedienhinweis() {
        #expect(Stundenplantext.bedienhinweis == "Einträge lassen sich per Doppelklick bearbeiten und durch Ziehen und Ablegen "
                + "verschieben. Ein Rechtsklick zeigt weitere Optionen.")
    }

    /// Klicks nimmt SwiftUI nur in einem sichtbaren Fenster an. Der Doppelklick selbst steht in `--widerruftest`.
    @Test("E2303 am Quelltext: Der Doppelklick öffnet dasselbe wie „Bearbeiten …“, das Menü für Tastatur und VoiceOver bleibt darunter")
    func doppelklickAmQuelltext() throws {
        let quelle = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        let eintrag = try #require(quelle.components(separatedBy: "struct Stundenplaneintrag").dropFirst().first?
            .components(separatedBy: "private struct Unterrichtsstundenliste").first)
        #expect(eintrag.contains("Menu { befehle } label: {"))
        let flaeche = try #require(eintrag.components(separatedBy: ".overlay {").dropFirst().first?
            .components(separatedBy: "private var befehle").first)
        for zeile in [".contentShape(.rect)", ".onTapGesture(count: 2, perform: bearbeiten)", ".contextMenu { befehle }", ".accessibilityHidden(true)"] {
            #expect(flaeche.contains(zeile), Comment(rawValue: zeile))
        }
        #expect(eintrag.contains("Button(\"Bearbeiten …\", action: bearbeiten)"))
    }

    // ── ⌘Q am Unterblatt, wie an „Neue Mitteilung“ (G1) ───────────────────

    @MainActor private final class Lage { var beendet = 0 }

    @Test("B12: ⌘Q bei offenem Unterblatt im Stundenplan fragt wie „Neue Mitteilung“: „Weiter bearbeiten“ lässt es stehen, „Verwerfen“ beendet",
          arguments: ["Wiederkehrendes Vorhaben", "Neuer Plan"])
    func beendenFragt(_ was: String) async throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
        let ablage = URL.temporaryDirectory.appending(component: "bu3-beenden-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ablage, withIntermediateDirectories: true)
        let lage = Lage(), uhr = Stelluhr()
        defer {
            uhr.abraeumen()
            try? FileManager.default.removeItem(at: ablage)
        }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = try Self.planung()
        s.jetztSichern()
        s.rueckfrageSichtbar = { [weak s] in
            guard let s, let frage = s.rueckfrage else { return false }
            return s.ortAngezeigt(frage.ort)
        }
        s.appBeenden = { lage.beendet += 1 }
        s.takt = uhr
        let eintrag = try #require(s.planung?.stundenplan.plaene.first?.eintraege.first)
        s.offenerDialog = .klassen
        #expect(s.ortslage(.klassen) == .sichtbar && s.ortslage(.bogen) == .fort)
        if was == "Neuer Plan" { s.neuenPlanOeffnen() } else { s.unterrichtsstundeFuer = Unterrichtsstundenwahl(eintrag: eintrag, plan: 0) }
        func offen() -> Bool { s.neuerPlan != nil || s.unterrichtsstundeFuer != nil }
        #expect(offen() && s.ortslage(.klassen) == .verdeckt && s.ortslage(.bogen) == .sichtbar && s.dialogOffen && s.bogenAufKlassen)

        s.beenden()
        let frage = try #require(s.rueckfrage, "die Frage steht")
        #expect(frage.text == "Den offenen Bogen verwerfen?" && frage.ort == .bogen && frage.bestaetigung == "Verwerfen"
                && frage.gefahr && frage.ablehnung == "Weiter bearbeiten", Comment(rawValue: frage.text))
        #expect(s.beendengrundJetzt(wartete: false) == "Eine Rückfrage steht; das Beenden wartet auf eine Antwort.",
                "der Grund für ein Skript nennt nicht „Lernende“ (R-BU3-01)")
        s.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .seconds(2))
        #expect(offen() && s.offenerDialog == .klassen && lage.beendet == 0, "alles steht")

        s.beenden()
        s.rueckfrageBeantworten(true)
        let gegangen = await uhr.vorruecken(bis: { lage.beendet == 1 }, hoechstens: .seconds(2))
        #expect(gegangen && !offen() && s.offenerDialog == nil, "beendet \(lage.beendet)")
        #expect(s.planung?.stundenplan == (try Self.planung().stundenplan), "der Stundenplan ist unverändert")
    }

    @Test("Schließt ⌘K von außen, geht das Unterblatt mit; ohne Unterblatt fragt ⌘Q in ⌘K nicht")
    func schliessenVonAussen() throws {
        let s = Planungsspeicher(vorschau: try Self.planung())
        s.offenerDialog = .klassen
        #expect(!s.stundenplanbogenBeimBeendenFragen(dann: {}) && s.rueckfrage == nil)
        let eintrag = try #require(s.planung?.stundenplan.plaene.first?.eintraege.first)
        s.unterrichtsstundeFuer = Unterrichtsstundenwahl(eintrag: eintrag, plan: 0)
        s.alleDialogeSchliessen()
        #expect(s.unterrichtsstundeFuer == nil && !s.dialogOffen)
        s.offenerDialog = .klassen
        s.neuenPlanOeffnen()
        #expect(s.neuerPlan != nil)
        s.alleDialogeSchliessen()
        #expect(s.neuerPlan == nil && !s.dialogOffen)
    }
}

/// Der gezogene Eintrag samt Dateizusage, wie er am 23.12.2026 am Fenster in der Ablage lag (E2304).
private final class EintragMitZusage: NSFilePromiseProvider, NSFilePromiseProviderDelegate {
    private static let eintrag = NSPasteboard.PasteboardType(UTType.stundenplaneintrag.identifier)

    func filePromiseProvider(_ geber: NSFilePromiseProvider, fileNameForType typ: String) -> String { "Eintrag" }
    func filePromiseProvider(_ geber: NSFilePromiseProvider, writePromiseTo ziel: URL,
                             completionHandler fertig: @escaping ((any Error)?) -> Void) { fertig(nil) }
    override func writableTypes(for ablage: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: ablage) + [Self.eintrag]
    }
    override func pasteboardPropertyList(forType typ: NSPasteboard.PasteboardType) -> Any? {
        typ == Self.eintrag ? Data() : super.pasteboardPropertyList(forType: typ)
    }
}

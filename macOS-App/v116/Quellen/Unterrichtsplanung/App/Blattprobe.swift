// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

/// Handgriffe in Blättern am echten Fenster (seit 3.0.2): „+ Lehrertisch“ und seit 3.0.3 „+ Tisch“, während am Tisch ein Name
/// getippt ist (G110-30), eine Person aus einem Termin nehmen und ⌘Z (G110-22), ⌘Z in einem Namensfeld, das die App geleert hat
/// (G110-28).
///
/// Die Probe kennt keine Uhr. Sie wartet auf den Zustand der App und arbeitet dazwischen die Ereignisschlange ab. Tritt er nie ein,
/// beendet die Grenze des ganzen Laufs die Probe, und das Protokoll endet vor „ENDE“.
@MainActor
enum Blattprobe {
    static let arten: Set<String> = ["blaetter"]

    /// Bis etwas gilt. Nicht bei offenem Menü rufen, siehe `Ereignisschlange.abgearbeitet`.
    private static func bis(_ gilt: @MainActor () -> Bool) async {
        while !gilt() { await Ereignisschlange.abgearbeitet(NSApp.keyWindow) }
        await Ereignisschlange.abgearbeitet(NSApp.keyWindow)
    }

    private static func klicken(_ punkt: NSPoint, _ fenster: NSWindow) async {
        for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if art == .leftMouseUp { await Ereignisschlange.durchlauf() }
            if let ereignis = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: fenster.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                                 pressure: art == .leftMouseDown ? 1 : 0) {
                NSApp.postEvent(ereignis, atStart: false)
            }
        }
        await Ereignisschlange.abgearbeitet(fenster)
    }

    private static func tippen(_ text: String) async {
        for zeichen in text { await Widerrufprobe.taste(zeichen == "\n" ? "\r" : String(zeichen), zeichen == "\n" ? 36 : 0) }
    }

    /// `--uebergangstest blaetter` mit der versiegelten Saat der Lernenden und `ENTSPERRPROBE_PASSPHRASE`.
    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        Task { @MainActor in
            @MainActor func zeile(_ text: String) {
                print(text)
                fflush(stdout)
            }
            zeile("UEBERGANGSTEST (\(art))")
            var bestanden = true
            @MainActor func pruefen(_ gilt: Bool, _ text: String) {
                zeile("  \(gilt ? "✓" : "✗") \(text)")
                if !gilt { bestanden = false }
            }
            @MainActor func haupt() -> NSWindow? {
                NSApp.windows.first { $0.isVisible && $0.sheetParent == nil && !($0 is NSPanel) && $0.canBecomeMain }
            }
            await bis { haupt() != nil && (speicher.planung != nil || speicher.verschluesselungsstand == .gesperrt) }
            if speicher.verschluesselungsstand == .gesperrt {
                await speicher.entsperren(passphrase: ProcessInfo.processInfo.environment["ENTSPERRPROBE_PASSPHRASE"] ?? "")
            }
            if speicher.verschluesselungsstand == .an, let fenster = haupt() {
                await bis { speicher.planung != nil && speicher.lernende.bestand != nil }
                NSApp.activate(ignoringOtherApps: true)
                fenster.makeKeyAndOrderFront(nil)
                await bis { fenster.isKeyWindow && fenster.attachedSheet == nil }
                await lehrertischPruefen(speicher, fenster, pruefen)
                await tischPruefen(speicher, fenster, pruefen)
                await personPruefen(speicher, fenster, pruefen)
                await namensfeldPruefen(speicher, fenster, pruefen)
            } else {
                pruefen(false, "entsperrt, mit Fenster")
            }
            zeile(bestanden ? "UEBERGANGSTEST bestanden" : "UEBERGANGSTEST mit Befund")
            await Pruefstaende.abschliessenUndBeenden(speicher)
        }
    }

    /// Alle Blätter zu, das Fenster hat die Tastatur wieder.
    private static func schliessen(_ speicher: Planungsspeicher, _ fenster: NSWindow) async {
        speicher.alleDialogeSchliessen()
        await bis { fenster.attachedSheet == nil && speicher.offenerDialog == nil && speicher.vorhabenDialog == nil && fenster.isKeyWindow }
    }

    /// „+ Lehrertisch“ ohne Maus, etwa mit VoiceOver, während am ersten Tisch ein Name getippt ist (E2223): Der Name gilt, und der
    /// Lehrertisch kommt dazu.
    private static func lehrertischPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow, _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let klasse = speicher.planung?.klassen.first else { return pruefen(false, "Lehrertisch: keine Klasse in der Planung") }
        _ = speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]).ohne(Sitzplan.lehrertischKennung))
        speicher.sitzplanOeffnen(klasse: klasse.id)
        await bis { fenster.attachedSheet?.isKeyWindow == true && !Widerrufprobe.alle(fenster.attachedSheet?.contentView, Sitzplanansicht.self).isEmpty }
        guard let blatt = fenster.attachedSheet, let flaeche = Widerrufprobe.alle(blatt.contentView, Sitzplanansicht.self).first,
              let tisch = flaeche.plan.tische.first else { return pruefen(false, "Lehrertisch: keine Fläche im Editor") }
        flaeche.umbenennenBeginnen(tisch.id)
        await Ereignisschlange.abgearbeitet(blatt)
        let editor = blatt.firstResponder as? NSTextView
        editor?.selectAll(nil)
        await tippen("Neuer Name")
        // Über der Fläche stehen links „Tisch“, „Lehrertisch“ und „Namen neu eingeben …“.
        let breite = blatt.contentView?.frame.width ?? 0
        let links = (Eingabemessung.reihen(Eingabemessung.knopfrahmen(blatt)).last ?? []).filter { $0.midX < breite / 2 }
        pruefen(editor?.string == "Neuer Name" && flaeche.plan.tische.first?.name == "Ada" && flaeche.plan.lehrertisch == nil && links.count == 3,
                "Sitzplan ohne Lehrertisch, am Tisch „Ada“ ist „Neuer Name“ getippt, das Feld ist nicht verlassen (Knöpfe links: \(links.count))")
        if links.count == 3 {
            let beobachter = Schreibende.gesperrt
            Schreibende.gesperrt = { true }
            await klicken(NSPoint(x: links[1].midX, y: links[1].midY), blatt)
            Schreibende.gesperrt = beobachter
        }
        let (name, da) = (speicher.sitzplanEntwurf?.tische.first?.name ?? "—", speicher.sitzplanEntwurf?.lehrertisch != nil)
        pruefen(name == "Neuer Name" && da, "„+ Lehrertisch“ ohne Maus: Der Lehrertisch \(da ? "ist da" : "fehlt"), der Tisch heißt „\(name)“ (G110-30)")
        await schliessen(speicher, fenster)
    }

    /// „+ Tisch“ ohne Maus, während am ersten Tisch ein Name getippt ist (seit 3.0.3, E2405): Der Name gilt zuerst, dann kommt der
    /// Tisch. Sein Namensfeld öffnet, und ⌘Z nimmt zuerst ihn zurück, dann den Namen.
    private static func tischPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow, _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let klasse = speicher.planung?.klassen.first else { return pruefen(false, "Tisch: keine Klasse in der Planung") }
        _ = speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]))
        speicher.sitzplanOeffnen(klasse: klasse.id)
        await bis { fenster.attachedSheet?.isKeyWindow == true && !Widerrufprobe.alle(fenster.attachedSheet?.contentView, Sitzplanansicht.self).isEmpty }
        guard let blatt = fenster.attachedSheet, let flaeche = Widerrufprobe.alle(blatt.contentView, Sitzplanansicht.self).first,
              let tisch = flaeche.plan.tische.first else { return pruefen(false, "Tisch: keine Fläche im Editor") }
        flaeche.umbenennenBeginnen(tisch.id)
        await Ereignisschlange.abgearbeitet(blatt)
        let editor = blatt.firstResponder as? NSTextView
        editor?.selectAll(nil)
        await tippen("Neuer Name")
        // Über der Fläche stehen links „Tisch“ und „Namen neu eingeben …“, der Lehrertisch ist schon da.
        let breite = blatt.contentView?.frame.width ?? 0
        let links = (Eingabemessung.reihen(Eingabemessung.knopfrahmen(blatt)).last ?? []).filter { $0.midX < breite / 2 }
        pruefen(editor?.string == "Neuer Name" && flaeche.plan.tische.first?.name == "Ada" && links.count == 2,
                "Sitzplan mit drei Tischen, am Tisch „Ada“ ist „Neuer Name“ getippt, das Feld ist nicht verlassen (Knöpfe links: \(links.count))")
        if links.count == 2 {
            let beobachter = Schreibende.gesperrt
            Schreibende.gesperrt = { true }
            await klicken(NSPoint(x: links[0].midX, y: links[0].midY), blatt)
            Schreibende.gesperrt = beobachter
        }
        @MainActor func namen() -> [String] { speicher.sitzplanEntwurf?.tische.map(\.name) ?? [] }
        let feld = Widerrufprobe.alle(flaeche, NSTextField.self).first { $0.isEditable }?.stringValue
        pruefen(namen() == ["Neuer Name", "Alan", "Grace", "Name"] && feld == "Name",
                "„+ Tisch“ ohne Maus: Tische \(namen()), offen ist das Feld „\(feld ?? "keins")“ (G110-30)")
        await Widerrufprobe.taste("\r", 36)
        await Widerrufprobe.taste("z", 6, .command)
        pruefen(namen() == ["Neuer Name", "Alan", "Grace"], "⏎, dann ⌘Z: zuerst geht der neue Tisch, der Name bleibt: \(namen())")
        await Widerrufprobe.taste("z", 6, .command)
        pruefen(namen() == ["Ada", "Alan", "Grace"], "noch einmal ⌘Z: Der Name geht zurück: \(namen())")
        await schliessen(speicher, fenster)
    }

    /// Ben im Vorhaben-Blatt aus dem Termin genommen, sonst nichts geändert: ⌘Z bringt ihn mit Stand, Tag und Notiz, ⇧⌘Z nimmt ihn
    /// wieder heraus (E2383).
    private static func personPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow, _ pruefen: @MainActor (Bool, String) -> Void) async {
        let zwei = (speicher.lernende.verzeichnis?.alle ?? []).prefix(2).map(\.id)
        guard let planung = speicher.planung, let klasse = planung.klassen.first, zwei.count == 2 else {
            return pruefen(false, "Termin: keine Klasse oder keine zwei Personen")
        }
        var neu = VorhabenEntwurf(klasseId: klasse.id, woche: 1)
        neu.titel = "Probe zum Termin"
        neu.datum = planung.start.plus(tage: 9)
        neu.termin = true
        neu.terminpersonen = zwei
        speicher.vorhabenSichernFragen(neu)
        @MainActor func vorhaben() -> Vorhaben? { speicher.planung?.eintraege.first { $0.titel == "Probe zum Termin" } }
        guard let kennung = vorhaben()?.id, let termin = vorhaben()?.termin, let bestand = speicher.lernende.bestand,
              speicher.lernende.setzen(bestand.mitRuecklauf(termin, zwei[1], stand: .abgelehnt, datum: planung.start.iso, notiz: "krank",
                                                            jetzt: Zeitrechnung.jetztAlsZeitstempel())) == nil else {
            return pruefen(false, "Termin: Aufbau misslungen (\(speicher.rueckfrage?.text ?? "ohne Rückfrage"))")
        }
        speicher.aendern(Schrittname.planungstitelAendern) { $0.titel = "Schritt davor" }
        speicher.vorhabenOeffnen(id: kennung)
        speicher.vorhabenDialog?.terminpersonen = [zwei[0]]
        await bis { fenster.attachedSheet?.isKeyWindow == true }
        fenster.attachedSheet?.makeFirstResponder(nil)
        while speicher.vorhabenDialog != nil, speicher.rueckfrage == nil { await Widerrufprobe.taste("\r", 36) }
        await bis { fenster.attachedSheet == nil && fenster.isKeyWindow || speicher.rueckfrage != nil }
        fenster.makeFirstResponder(nil)
        @MainActor func lage() -> String {
            let b = speicher.lernende.bestand
            let dabei = b?.anliegen.first { $0.id == termin }?.betroffene ?? []
            let r = b?.rueckmeldungen.first { $0.anliegen == termin && $0.lernender == zwei[1] }
            return "\(dabei == zwei ? "beide" : dabei == [zwei[0]] ? "nur die erste" : "\(dabei.count) Personen")"
                + (r.map { ", \($0.stand.rawValue), \($0.datum == planung.start.iso ? "Tag" : "ohne Tag"), „\($0.notiz)“" } ?? "")
                + ", davor \(speicher.planung?.titel == "Schritt davor" ? "steht" : "fort")"
        }
        let (alle, eine) = ("beide, \(Rueckmeldestand.abgelehnt.rawValue), Tag, „krank“, davor steht", "nur die erste, davor steht")
        pruefen(lage() == eine, "Termin: die zweite Person im Blatt herausgenommen, „Übernehmen“ mit ⏎: \(lage())")
        for runde in 1...2 {
            await Widerrufprobe.taste("z", 6, .command)
            pruefen(lage() == alle, "Termin, ⌘Z (\(runde)): \(lage()) (G110-22)")
            guard lage() == alle else { break }
            if let eintrag = Menuetitel.eintrag(umschalt: true), let griff = eintrag.action { NSApp.sendAction(griff, to: eintrag.target, from: eintrag) }
            await Ereignisschlange.abgearbeitet(fenster)
            pruefen(lage() == eine, "Termin, ⇧⌘Z (\(runde)): \(lage())")
        }
    }

    /// Namen getippt, beim Wechsel der Lerngruppe verworfen: ⌘Z bringt sie nicht wieder, und neu Getipptes lässt sich widerrufen.
    private static func namensfeldPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow, _ pruefen: @MainActor (Bool, String) -> Void) async {
        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        guard let a = speicher.lernende.bestand?.mitNeuerGruppe(name: "ZZ Probe A", art: .klasse, jetzt: jetzt),
              let b = a.bestand.mitNeuerGruppe(name: "ZZ Probe B", art: .klasse, jetzt: jetzt),
              speicher.lernendenUebernehmen(b.bestand) == nil else { return pruefen(false, "Namensfeld: Aufbau misslungen") }
        speicher.lernendenBlattOeffnen(gruppe: a.id)
        @MainActor func feld() -> NSTextView? {
            Widerrufprobe.alle(fenster.attachedSheet?.contentView, NSTextView.self).first { !$0.isFieldEditor && $0.isEditable }
        }
        await bis { fenster.attachedSheet?.isKeyWindow == true && feld() != nil }
        guard let blatt = fenster.attachedSheet, let erstes = feld() else { return pruefen(false, "Namensfeld: kein Feld im Blatt") }
        blatt.makeFirstResponder(erstes)
        await tippen("Muster, Anna\nBeispiel, Ben")
        pruefen(erstes.string == "Muster, Anna\nBeispiel, Ben", "Namensfeld: zwei Namen getippt")
        // Die andere Lerngruppe in der Liste links.
        let gruppen = speicher.lernende.bestand.map { Lernendenblatt.gruppenliste($0, archivierte: false, suche: "") } ?? []
        let liste = Widerrufprobe.alle(blatt.contentView, NSTableView.self).min { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        guard let liste, let stelle = gruppen.firstIndex(where: { $0.id == b.id }), stelle < liste.numberOfRows else {
            return pruefen(false, "Namensfeld: die Liste der Lerngruppen nicht gefunden")
        }
        liste.scrollRowToVisible(stelle)
        await Ereignisschlange.abgearbeitet(blatt)
        let rahmen = liste.rect(ofRow: stelle)
        await klicken(liste.convert(NSPoint(x: rahmen.midX, y: rahmen.midY), to: nil), blatt)
        @MainActor func verwerfen() -> NSButton? {
            Widerrufprobe.alle(Pruefstaende.alertfenster()?.contentView, NSButton.self).first { $0.title == speicher.rueckfrage?.bestaetigung }
        }
        await bis { verwerfen() != nil }
        verwerfen()?.performClick(nil)
        // Der Wechsel folgt der Antwort verzögert und leert das Feld noch einmal. Vorher Getipptes ginge damit gewollt verloren.
        await bis {
            speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil && blatt.isKeyWindow && feld()?.string.isEmpty == true
                && speicher.lernendenblattGriff?.gewaehlteGruppe() == b.id
        }
        await Ereignisschlange.abgearbeitet(blatt)
        guard let danach = feld() else { return pruefen(false, "Namensfeld: danach kein Feld") }
        let welches = danach === erstes ? "dasselbe Feld" : "ein neues Feld"
        blatt.makeFirstResponder(danach)
        await Widerrufprobe.taste("z", 6, .command)
        pruefen(danach.string.isEmpty, "Namensfeld nach „Verwerfen“ leer (\(welches)), ⌘Z: Die verworfenen Namen kommen nicht wieder")
        await tippen("Probe, Cem")
        let (getippt, offen) = (danach.string, speicher.lernendenblattGriff?.namenOffen())
        for _ in 0..<getippt.count where !danach.string.isEmpty { await Widerrufprobe.taste("z", 6, .command) }
        let danachOffen = speicher.lernendenblattGriff?.namenOffen()
        pruefen(getippt == "Probe, Cem" && offen == true && danach.string.isEmpty && danachOffen == false,
                "Namensfeld: „\(getippt)“ getippt, mit ⌘Z zurückgenommen, im Feld steht „\(danach.string)“, im Blatt "
                + "\(danachOffen == false ? "nichts Offenes" : "noch Getipptes") (G110-28)")
        await schliessen(speicher, fenster)
    }
}

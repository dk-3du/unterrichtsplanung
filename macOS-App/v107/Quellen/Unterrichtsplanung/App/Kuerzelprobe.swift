// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

/// Ein Dialog des Systems als Bogen am Hauptfenster, am echten Fenster (2.9.8, BP7c; HP7-03, E2024 — dazu HP7-01,
/// E2032, E2033).
///
/// Gemessen wird am Sichern-Dialog des Exports, ohne die Zwischenablage zu lesen oder zu ändern: Er hängt am
/// Hauptfenster und wandert mit ihm, er zählt wie ein offenes Blatt, und die Menübefehle der App reichen an ihn
/// weiter. Beim Öffnen ist nur der Name vor der Endung gewählt. `delete:` allein lässt darum „.json“ stehen. Kommt
/// „Widerrufen“ im Namensfeld an, steht der Name wieder da, und nach ⌘A leert das nächste `delete:` das Feld ganz.
/// Am Druckdialog misst die Probe, dass der Verlauf der Planung hinter dem Bogen ruht (E2043).
/// Der Dialog des Systems läuft in einem eigenen Prozess: Sein Namensfeld liest die App nur über
/// `nameFieldStringValue`, und Getipptes ohne ⌘ erreicht es aus der App heraus nicht.
///
/// **Die Grenze.** Tasten stellt die Probe nach (`postEvent`), oder sie löst den Menüpunkt aus. Eine echte Taste geht
/// zuerst an den Dialog des Systems (von Hand gemessen am 12.12.2026: ⌘D wechselt auch am Bogen auf den Schreibtisch).
/// Was echte Tasten tun, belegt darum nur die Handprobe.
@MainActor
enum Kuerzelprobe {

    /// Die Arten von `--uebergangstest`, die diese Probe führt.
    static let arten: Set<String> = ["dialogkuerzel"]

    /// `--uebergangstest dialogkuerzel`: mit einer Planung im Prüfordner. Der Dialog geht aus einem Zeitgeber der
    /// Hauptschleife auf, wie ein Klick ihn brächte. Eine Reißleine schließt nach 90 s, was noch hängt.
    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        print("UEBERGANGSTEST (\(art))")
        @MainActor func traeger() -> NSWindow? {
            NSApp.windows.first { ($0.isVisible || $0.isMiniaturized) && $0.sheetParent == nil && !($0 is NSPanel) && $0.canBecomeMain }
                ?? NSApp.windows.first { $0.isMiniaturized && $0.sheetParent == nil && !($0 is NSPanel) }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(90))
            print("  ✗ Reißleine nach 90 s")
            fflush(stdout)
            if let fenster = traeger(), let bogen = fenster.attachedSheet {
                if let panel = bogen as? NSSavePanel { panel.cancel(nil) } else { fenster.endSheet(bogen, returnCode: .cancel) }
            }
            if NSApp.modalWindow != nil { NSApp.abortModal() }
            print("UEBERGANGSTEST mit Befund")
            await Pruefstaende.abschliessenUndBeenden(speicher)
        }
        Task { @MainActor in
            var bestanden = true
            func pruefen(_ gilt: Bool, _ text: String, _ sonst: String = "") {
                print("  \(gilt ? "✓" : "✗") \(text)" + (gilt || sonst.isEmpty ? "" : " — \(sonst)"))
                fflush(stdout)
                if !gilt { bestanden = false }
            }
            @MainActor func ende() async {
                print(bestanden ? "UEBERGANGSTEST bestanden" : "UEBERGANGSTEST mit Befund")
                await Pruefstaende.abschliessenUndBeenden(speicher)
            }
            @MainActor func pause(_ millisekunden: Int) async { try? await Task.sleep(for: .milliseconds(millisekunden)) }
            // Die Tastencodes der Buchstaben (ANSI). Bis dahin trug jedes nachgestellte Kürzel den Code der Taste „a“
            // (R104-W1a-03).
            let tastencodes: [String: UInt16] = ["a": 0, "s": 1, "f": 3, "w": 13, "t": 17, "o": 31, "p": 35, "k": 40, "n": 45]
            @MainActor func taste(_ zeichen: String, _ flaggen: NSEvent.ModifierFlags) async {
                for ereignisart in [NSEvent.EventType.keyDown, .keyUp] {
                    guard let ereignis = NSEvent.keyEvent(
                        with: ereignisart, location: .zero, modifierFlags: flaggen,
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: NSApp.keyWindow?.windowNumber ?? 0,
                        context: nil, characters: zeichen, charactersIgnoringModifiers: zeichen, isARepeat: false,
                        keyCode: tastencodes[zeichen] ?? 0) else { continue }
                    NSApp.postEvent(ereignis, atStart: false)
                    await pause(120)
                }
                await pause(500)
            }
            /// Öffnet den Sichern-Dialog aus einem Zeitgeber der Hauptschleife und wartet, bis er am Fenster hängt.
            @MainActor func oeffnen(an fenster: NSWindow) async -> NSSavePanel? {
                Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                    MainActor.assumeIsolated { speicher.exportieren() }
                }
                for _ in 0..<60 where (fenster.attachedSheet as? NSSavePanel)?.isVisible != true { await pause(250) }
                return fenster.attachedSheet as? NSSavePanel
            }
            @MainActor func schliessen(_ panel: NSSavePanel, an fenster: NSWindow) async {
                panel.cancel(nil)
                for _ in 0..<24 where fenster.attachedSheet != nil || Dialogort.systemdialoge != 0 { await pause(250) }
                await pause(600)
            }
            @MainActor func zaehler() -> String {
                "Bögen \(Dialogort.systemboegen), freie Dialoge \(Dialogort.freieDialoge), am Fenster hängt "
                    + (traeger()?.attachedSheet.map { "\(type(of: $0))" } ?? "nichts")
                    + ", modal " + (NSApp.modalWindow.map { "\(type(of: $0))" } ?? "nichts")
            }
            for _ in 0..<60 where traeger()?.isVisible != true { await pause(250) }
            guard let fenster = traeger(), fenster.isVisible, speicher.planung != nil else {
                pruefen(false, "das Hauptfenster steht mit einer Planung",
                        "Planung \(speicher.planung == nil ? "keine" : "geladen"), \(zaehler())")
                await ende()
                return
            }
            pruefen(!speicher.dialogOffen && Dialogort.systemdialoge == 0 && Dialogort.hauptfenster === fenster,
                    "vor dem Dialog: nichts offen, das Hauptfenster kann einen Bogen tragen", zaehler())
            guard let panel = await oeffnen(an: fenster), panel.isVisible else {
                pruefen(false, "der Sichern-Dialog hängt als Bogen am Hauptfenster", zaehler())
                await ende()
                return
            }
            // Das Namensfeld nimmt Aktionen nur an, wenn die Probe vorn ist und der Dialog die Eingabe hat — steht eine
            // andere App vorn, bleibt sonst jede Aktion ohne Ziel (Lauf vom 12.12.2026, 11:59).
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKey()
            for _ in 0..<16 where !NSApp.isActive || !panel.isKeyWindow { await pause(250) }
            await pause(1500)
            let anfang = panel.nameFieldStringValue
            pruefen(panel.sheetParent === fenster && NSApp.modalWindow == nil && Dialogort.systemboegen == 1
                        && Dialogort.freieDialoge == 0 && anfang.hasSuffix(".json") && anfang.count > 5,
                    "der Sichern-Dialog hängt als Bogen am Hauptfenster, kein freies Fenster (HP7-03)",
                    "Name „\(anfang)“, \(zaehler())")
            pruefen(speicher.dialogOffen && speicher.schreibstelleAktiv && speicher.statusMussWarten,
                    "er zählt wie ein offenes Blatt: Kurzbefehle, Schreibstelle und Statusabruf warten")
            // Wandert der Dialog mit dem Fenster? Der Fund der Handprobe vom 12.12.2026: Der freie Dialog blieb stehen.
            let f0 = fenster.frame.origin, d0 = panel.frame.origin
            fenster.setFrameOrigin(NSPoint(x: f0.x + 60, y: f0.y - 40))
            await pause(900)
            let fx = fenster.frame.origin.x - f0.x, fy = fenster.frame.origin.y - f0.y
            let dx = panel.frame.origin.x - d0.x, dy = panel.frame.origin.y - d0.y
            pruefen(abs(dx - fx) < 1 && abs(dy - fy) < 1 && (fx != 0 || fy != 0), "der Dialog wandert mit dem Fenster",
                    "Fenster um (\(Int(fx)), \(Int(fy))), Dialog um (\(Int(dx)), \(Int(dy)))")
            fenster.setFrameOrigin(f0)
            await pause(500)
            let loeschen = #selector(NSText.delete(_:))
            let ziel = NSApp.target(forAction: loeschen, to: nil, from: nil)
            pruefen(NSApp.isActive && panel.isKeyWindow && ziel != nil && Dialogort.dateidialogVorn(),
                    "die Probe ist vorn, der Dialog hat die Eingabe",
                    "App \(NSApp.isActive ? "aktiv" : "nicht aktiv"), Dialog \(panel.isKeyWindow ? "Schlüsselfenster" : "nicht Schlüsselfenster"), "
                    + "Ziel für `delete:` \(ziel == nil ? "keins" : "da"), Dateidialog vorn \(Dialogort.dateidialogVorn())")
            // Zur Einordnung, keine Zusicherung: Am Bogen bleiben die Menüpunkte der App aktiv, hinter dem freien Dialog
            // waren sie grau (HP7-01).
            let bearbeiten = NSApp.mainMenu?.items.first(where: { $0.title == "Bearbeiten" })?.submenu
            bearbeiten?.update()
            if let bearbeiten {
                let lage = bearbeiten.items.filter { ["x", "c", "v", "a", "z"].contains($0.keyEquivalent.lowercased()) }
                    .map { "„\($0.title)“ \($0.isEnabled ? "aktiv" : "grau")" }
                print("  Menü „Bearbeiten“ am Bogen: \(lage.joined(separator: ", "))")
            }
            // Der Name kommt aus einem anderen Prozess zurück: warten, bis er sich ändert, höchstens 3 s (Z-BP7B-03).
            @MainActor func nameNach(_ erwartet: String) async -> String {
                for _ in 0..<12 where panel.nameFieldStringValue != erwartet { await pause(250) }
                return panel.nameFieldStringValue
            }
            @MainActor func menuepunkt(_ anfangDesTitels: String) -> String {
                guard let bearbeiten, let stelle = bearbeiten.items.firstIndex(where: { $0.title.hasPrefix(anfangDesTitels) }) else {
                    return "kein Menüpunkt „\(anfangDesTitels)“"
                }
                bearbeiten.update()
                guard bearbeiten.items[stelle].isEnabled else { return "der Menüpunkt „\(anfangDesTitels)“ ist grau" }
                bearbeiten.performActionForItem(at: stelle)
                return ""
            }
            _ = NSApp.sendAction(loeschen, to: nil, from: nil)
            let nachErstem = await nameNach(".json")
            pruefen(nachErstem == ".json", "Kontrolle: `delete:` allein lässt die Endung stehen", "Name „\(nachErstem)“")
            // ⌘Z und ⇧⌘Z über ihre Menüpunkte: der Weg hinter der Taste (E2033). Nachgestellt träfe ⇧⌘Z den Menüpunkt
            // in keiner Form (gemessen am 12.12.2026).
            var hindernis = menuepunkt("Widerrufen")
            let nachWiderrufen = await nameNach(anfang)
            pruefen(hindernis.isEmpty && nachWiderrufen == anfang, "„Widerrufen“ kommt im Namensfeld an: Der Name steht wieder da (E2033)",
                    hindernis.isEmpty ? "Name „\(nachWiderrufen)“" : hindernis)
            hindernis = menuepunkt("Wiederholen")
            let nachWiederholen = await nameNach(".json")
            pruefen(hindernis.isEmpty && nachWiederholen == ".json", "„Wiederholen“ kommt im Namensfeld an: Wieder steht nur die Endung",
                    hindernis.isEmpty ? "Name „\(nachWiederholen)“" : hindernis)
            let auswahlVorher = speicher.auswahl.count
            await taste("a", .command)
            _ = NSApp.sendAction(loeschen, to: nil, from: nil)
            let nachZweitem = await nameNach("")
            pruefen(nachZweitem.isEmpty && speicher.auswahl.count == auswahlVorher,
                    "⌘A (nachgestellt) kommt im Namensfeld an und wählt nichts im Raster: Das zweite `delete:` leert das Feld",
                    "Name „\(nachZweitem)“, Auswahl im Raster \(auswahlVorher) → \(speicher.auswahl.count)")
            // Kürzel der App hinter dem Bogen, nachgestellt: Ohne die Sperre legte ⌘N ein Blatt hinter den Dialog.
            @MainActor func zustand() -> String {
                "Blatt \(speicher.offenerDialog?.rawValue ?? "—"), Vorhaben-Blatt \(speicher.vorhabenDialog == nil ? "—" : "offen"), "
                    + "Auswahl \(speicher.auswahl.count), Rückfrage \(speicher.rueckfrage == nil ? "keine" : "steht"), "
                    + "Suchfeld \(speicher.suchfeldAktiv ? "aktiv" : "—"), Fenster \(fenster.isVisible ? "sichtbar" : "fort"), \(zaehler())"
                    // Ohne die Sperre hingen ⌘O, ⌘S und ⌘P ihren Dialog an den Sichern-Dialog selbst (Z-BP7C-04).
                    + ", am Dialog hängt " + (panel.attachedSheet.map { "\(type(of: $0))" } ?? "nichts")
                    + ", Druckvorgang \(NSPrintOperation.current == nil ? "—" : "läuft")"
            }
            var geaendert: [String] = []
            for zeichen in ["n", "t", "f", "k", "o", "s", "p", "w"] {
                let vorher = zustand()
                await taste(zeichen, .command)
                let nachher = zustand()
                if vorher != nachher { geaendert.append("⌘\(zeichen.uppercased()): \(nachher)") }
            }
            pruefen(geaendert.isEmpty && fenster.attachedSheet === panel,
                    "⌘N, ⌘T, ⌘F, ⌘K, ⌘O, ⌘S, ⌘P und ⌘W (nachgestellt) ändern hinter dem Bogen nichts",
                    geaendert.joined(separator: " · "))
            // Eine Datei aus Finder oder Dock hinter dem Bogen (R104-W1a-01, E2059): Die App öffnet sie nicht. Aus einem
            // Zeitgeber, wie das Ereignis des Systems käme. Dass der Delegat diesen Weg nimmt, prüft
            // `r104W1a01DelegatNimmtDieSchranke` am Quelltext. Ein echter Doppelklick im Finder ist hier nicht gemessen.
            let pruefordner = ProcessInfo.processInfo.environment["PLANUNGSORDNER"].map { URL(fileURLWithPath: $0) }
                ?? FileManager.default.temporaryDirectory
            let vonAussen = pruefordner.appendingPathComponent("bogenprobe-von-aussen-\(UUID().uuidString.prefix(8)).json")
            let satzVonAussen = Planungsspeicher.dialogOffenText(vonAussen.lastPathComponent)
            var geschrieben = false
            if var fremd = speicher.planung {
                fremd.titel += " — von außen"
                geschrieben = (try? Planungsdatei.schreiben(fremd).write(to: vonAussen)) != nil
            }
            let toeneVorher = speicher.systemtoene, titelVorher = speicher.planung?.titel
            Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                MainActor.assumeIsolated { speicher.vonAussenOeffnen(vonAussen) }
            }
            for _ in 0..<12 where speicher.systemtoene == toeneVorher { await pause(250) }
            await pause(600)
            let nochKeineMeldung = !speicher.meldungen.contains(where: { $0.text == satzVonAussen })
            pruefen(geschrieben && speicher.systemtoene == toeneVorher + 1 && speicher.rueckfrage == nil
                        && speicher.wartendeRueckfragen.isEmpty && speicher.offenerDialog == nil
                        && speicher.planung?.titel == titelVorher && fenster.attachedSheet === panel && nochKeineMeldung,
                    "eine Datei von außen geht hinter dem Bogen nicht auf: Ton, keine Rückfrage, kein Blatt, noch keine Meldung (E2059)",
                    "Datei \(geschrieben ? "geschrieben" : "nicht geschrieben"), Töne \(toeneVorher) → \(speicher.systemtoene), "
                    + "Meldung \(nochKeineMeldung ? "noch keine" : "steht schon"), \(zustand())")
            // „Beenden“ prallt am hängenden Bogen ab (E2044, Z-BP7C-08): Die Nachwahl wird nicht auf den nächsten Start
            // verschoben. Steht sie schon verschoben, misst die Zeile nichts und sagt es.
            if speicher.nachwahlVerschoben {
                print("  „Beenden“ am Bogen: nicht gemessen, die Nachwahl stand schon verschoben")
            } else {
                speicher.beenden()
                await pause(600)
                pruefen(!speicher.nachwahlVerschoben && !speicher.beendetGleich && fenster.attachedSheet === panel,
                        "„Beenden“ prallt am Bogen ab: Die Nachwahl bleibt, der Dialog hängt weiter (E2044)",
                        "Nachwahl verschoben \(speicher.nachwahlVerschoben), \(zustand())")
            }
            await schliessen(panel, an: fenster)
            for _ in 0..<12 where !speicher.meldungen.contains(where: { $0.text == satzVonAussen }) { await pause(250) }
            let meldungSteht = speicher.meldungen.contains(where: { $0.text == satzVonAussen && $0.art == .warnung })
            pruefen(meldungSteht && speicher.planung?.titel == titelVorher,
                    "nach dem Schließen steht die Meldung „… weil ein Dialog offen war. Bitte die Datei erneut öffnen.“ (E2059)",
                    "Meldungen: \(speicher.meldungen.map(\.text).joined(separator: " | "))")
            try? FileManager.default.removeItem(at: vonAussen)
            pruefen(fenster.attachedSheet == nil && Dialogort.systemdialoge == 0 && !speicher.dialogOffen && speicher.rueckfrage == nil,
                    "nach „Abbrechen“ ist der Bogen fort und die Sperre auch", zustand())
            // Ein zweites Mal: Der Zähler stimmt nur, wenn jeder Bogen seinen Abschluss meldet.
            if let zweiter = await oeffnen(an: fenster) {
                await pause(800)
                pruefen(zweiter.sheetParent === fenster && Dialogort.systemboegen == 1, "ein zweites Öffnen hängt wieder am Hauptfenster", zaehler())
                await schliessen(zweiter, an: fenster)
            } else {
                pruefen(false, "ein zweites Öffnen hängt wieder am Hauptfenster", zaehler())
            }
            // Das Fenster im Dock (E2032): Die App holt es hervor und hängt den Dialog daran.
            fenster.miniaturize(nil)
            for _ in 0..<24 where !fenster.isMiniaturized { await pause(250) }
            await pause(800)
            let lagImDock = fenster.isMiniaturized && Dialogort.hauptfenster === fenster
            let ausDemDock = await oeffnen(an: fenster)
            await pause(800)
            pruefen(lagImDock && ausDemDock != nil && fenster.isVisible && !fenster.isMiniaturized && Dialogort.systemboegen == 1
                        && NSApp.modalWindow == nil,
                    "liegt das Fenster im Dock, kommt es hervor, und der Dialog hängt daran (E2032)",
                    "lag im Dock \(lagImDock), Fenster \(fenster.isVisible ? "sichtbar" : "nicht sichtbar"), \(zaehler())")
            if let ausDemDock { await schliessen(ausDemDock, an: fenster) }
            // Der Verlauf der Planung ruht hinter einem Bogen am Hauptfenster (E2043, Z-BP7C-01): Am Druckdialog ging
            // „Widerrufen“ sonst an die Planung dahinter, sobald dort kein Textfeld die Eingabe hatte.
            NSApp.activate(ignoringOtherApps: true)
            fenster.makeKeyAndOrderFront(nil)
            await pause(600)
            let titelDavor = speicher.planung?.titel ?? ""
            speicher.titelSetzen(titelDavor + " — Bogenprobe")
            await pause(1000)
            let titelGeaendert = speicher.planung?.titel ?? ""
            let eintrag = Menuetitel.eintrag(umschalt: false)
            let titelOhneBogen = eintrag?.title ?? "fehlt"
            pruefen(titelGeaendert != titelDavor && speicher.kannWiderrufen && titelOhneBogen.hasPrefix("Widerrufen: "),
                    "vor dem Druckdialog: Ein Schritt der Planung lässt sich widerrufen, das Menü nennt ihn",
                    "Menü „\(titelOhneBogen)“, kannWiderrufen \(speicher.kannWiderrufen)")
            Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                MainActor.assumeIsolated {
                    if let planung = speicher.planung { Drucken.drucken(planung, speicher: speicher) }
                }
            }
            for _ in 0..<60 where fenster.attachedSheet == nil { await pause(250) }
            await pause(2500)
            if let druckdialog = fenster.attachedSheet {
                // Wie nach einem Klick neben die Felder: Der Dialog selbst hat die Eingabe, kein Textfeld.
                _ = druckdialog.makeFirstResponder(nil)
                await pause(400)
                let titelAmBogen = eintrag?.title ?? "fehlt"
                pruefen(Dialogort.systemboegen == 1 && Dialogort.freieDialoge == 0 && speicher.dialogOffen && !speicher.kannWiderrufen
                            && titelAmBogen == "Widerrufen" && Schreibmarke.feldeditor == nil && !Dialogort.dateidialogVorn(),
                        "am Druckdialog ruht der Verlauf der Planung, das Menü nennt keinen Schritt (E2043)",
                        "Menü „\(titelAmBogen)“, kannWiderrufen \(speicher.kannWiderrufen), Feldeditor "
                        + "\(Schreibmarke.feldeditor == nil ? "keiner" : "da"), \(zaehler())")
                hindernis = menuepunkt("Widerrufen")
                await pause(1000)
                let titelNachGriff = speicher.planung?.titel ?? ""
                pruefen(hindernis.isEmpty && titelNachGriff == titelGeaendert,
                        "„Widerrufen“ am Druckdialog ändert die Planung dahinter nicht (E2043)",
                        hindernis.isEmpty ? "Titel der Planung „\(titelNachGriff)“" : hindernis)
                fenster.endSheet(druckdialog, returnCode: .cancel)
                for _ in 0..<24 where fenster.attachedSheet != nil || Dialogort.systemboegen != 0 { await pause(250) }
                await pause(800)
            } else {
                pruefen(false, "der Druckdialog hängt als Bogen am Hauptfenster", zaehler())
            }
            let titelDanach = eintrag?.title ?? "fehlt"
            pruefen(fenster.attachedSheet == nil && Dialogort.systemdialoge == 0 && speicher.kannWiderrufen
                        && titelDanach.hasPrefix("Widerrufen: "),
                    "nach dem Schließen des Druckdialogs steht der Zähler auf null, und der Verlauf gilt wieder",
                    "Menü „\(titelDanach)“, \(zaehler())")
            // Über den Menüpunkt, nicht am Speicher vorbei: Das belegt auch, dass der Griff am Druckdialog davor ankam
            // und nur ruhte (RR-BP7C-03).
            NSApp.activate(ignoringOtherApps: true)
            fenster.makeKeyAndOrderFront(nil)
            await pause(600)
            hindernis = menuepunkt("Widerrufen")
            await pause(1000)
            pruefen(hindernis.isEmpty && speicher.planung?.titel == titelDavor,
                    "danach nimmt der Menüpunkt „Widerrufen“ den Schritt zurück: Der Titel steht wie vorher",
                    hindernis.isEmpty ? "Titel der Planung „\(speicher.planung?.titel ?? "")“" : hindernis)
            // Ein Druck ohne Dialog in eine Datei: Meldet AppKit auch das Gelingen, geht der Zähler zurück — sonst
            // bliebe die App nach einem Druck gesperrt.
            let ordner = ProcessInfo.processInfo.environment["PLANUNGSORDNER"].map { URL(fileURLWithPath: $0) }
                ?? FileManager.default.temporaryDirectory
            let druckziel = ordner.appendingPathComponent("bogenprobe-druck-\(UUID().uuidString.prefix(8)).pdf")
            let info = NSPrintInfo(dictionary: [.jobDisposition: NSPrintInfo.JobDisposition.save, .jobSavingURL: druckziel])
            let vorgang = NSPrintOperation(view: NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 200)), printInfo: info)
            vorgang.showsPrintPanel = false
            vorgang.showsProgressPanel = false
            NSApp.activate(ignoringOtherApps: true)
            fenster.makeKeyAndOrderFront(nil)
            await pause(600)
            let wegVorDemDruck = Dialogort.aktuell
            // Kann das Hauptfenster den Bogen tragen, nimmt `drucken` den Weg über das Fenster und nicht das Netz: Nur dort
            // zählt `Druckende` zurück (Z-BP7C-04).
            let traegtVorDemDruck = Dialogort.hauptfenster === fenster
            Dialogort.drucken(vorgang)
            for _ in 0..<32 where Dialogort.systemdialoge != 0 || !FileManager.default.fileExists(atPath: druckziel.path) { await pause(250) }
            pruefen(wegVorDemDruck == .ohneBlatt && traegtVorDemDruck && Dialogort.systemdialoge == 0
                        && FileManager.default.fileExists(atPath: druckziel.path),
                    "ein Druck in eine Datei läuft über das Hauptfenster und meldet sein Ende: Die Datei steht, der Zähler steht auf null",
                    "Weg \(wegVorDemDruck), Hauptfenster trägt \(traegtVorDemDruck), Datei "
                    + "\(FileManager.default.fileExists(atPath: druckziel.path) ? "da" : "fehlt"), \(zaehler())")
            // Die Druckdatei der Probe bleibt nicht im Prüfordner liegen (Z-BP7C-04).
            try? FileManager.default.removeItem(at: druckziel)
            // Auch kein freier Dialog: `dialogOffen` zählt ihn nicht (Z-N1-10, Lauf der Gegenprobe G1230).
            pruefen(!speicher.dialogOffen && speicher.auswahl.isEmpty && speicher.rueckfrage == nil
                        && Dialogort.systemdialoge == 0 && NSApp.modalWindow == nil,
                    "am Ende ist nichts offen, das Raster unberührt", zustand())
            // Gegenprobe ohne Bogen (R104-W1a-03): Sie belegt, dass ein nachgestelltes ⌘-Kürzel mit seinem Tastencode die
            // Menüleiste überhaupt erreicht, wenn das Hauptfenster die Eingabe hat. Ob ein Kürzel hinter dem Bogen an der
            // Sperre endet oder der Dialog es abnimmt, trennt sie nicht (Z-N1-02). Am Ende des Laufs, nach der Zeile zum
            // Raster: Am Anfang blieb danach ein Vorhaben im Raster gewählt (Lauf vom 13.12.2026, Ursache offen, Z-N1-03).
            NSApp.activate(ignoringOtherApps: true)
            fenster.makeKeyAndOrderFront(nil)
            for _ in 0..<16 where !NSApp.isActive || !fenster.isKeyWindow { await pause(250) }
            await pause(600)
            await taste("k", .command)
            for _ in 0..<12 where speicher.offenerDialog != .klassen { await pause(250) }
            pruefen(speicher.offenerDialog == .klassen,
                    "Gegenprobe ohne Bogen: ⌘K (nachgestellt) erreicht die Menüleiste und öffnet „Klassen/Kurse und Fächer“",
                    "Blatt \(speicher.offenerDialog?.rawValue ?? "—"), App \(NSApp.isActive ? "aktiv" : "nicht aktiv"), \(zaehler())")
            speicher.offenerDialog = nil
            for _ in 0..<24 where fenster.attachedSheet != nil { await pause(250) }
            await pause(800)
            // Auskunft, keine Zusicherung (Z-N1-03).
            print("  Auskunft nach der Gegenprobe: Blatt \(speicher.offenerDialog?.rawValue ?? "—"), am Fenster hängt "
                  + (fenster.attachedSheet == nil ? "nichts" : "noch ein Bogen") + ", Auswahl im Raster \(speicher.auswahl.count)")
            fflush(stdout)
            await ende()
        }
    }
}

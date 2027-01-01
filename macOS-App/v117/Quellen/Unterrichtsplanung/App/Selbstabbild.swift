// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

/// `--abbild <datei.png>`: startet, wartet auf das Fenster, legt es als PNG ab
/// und beendet sich. Liquid Glass zeichnet das Fenstersystem — abseits des
/// Bildschirms gezeichnete Ansichten zeigen davon nichts.
@MainActor
enum Selbstabbild {

    /// Der Prüfordner des Laufs — dorthin wandert ein Abbild, das im Sandbox
    /// außerhalb des Containers läge. Gesetzt vom Verteiler.
    static var pruefordner: URL?

    /// Mit `--dialog <name>` wird vorher der genannte Dialog abgebildet;
    /// `ABBILD_DUNKEL=1` schaltet die Darstellung vorher auf dunkel.
    static func ablegenUndBeenden(_ speicher: Planungsspeicher, ziel: URL,
                                  nach wartezeit: TimeInterval = 2.0) {
        // `ABBILD_KNOEPFE=anmeldepasswort|touchid` (v104; N3, E1895): die Knopfreihe des gesperrten Startbildschirms
        // beschriftet wie mit einer Wicklung dieses Macs — vor dem ersten Zeichnen gesetzt.
        if let knoepfe = ProcessInfo.processInfo.environment["ABBILD_KNOEPFE"] {
            Leerzustand.abbildBiometrie = knoepfe == "touchid"
        }
        Task { @MainActor in
            if ProcessInfo.processInfo.environment["ABBILD_DUNKEL"] == "1" { speicher.erscheinung = .dunkel }
            try? await Task.sleep(for: .seconds(wartezeit))
            // `ABBILD_BREITE=<Punkte>` (v104; N3, E1895): das Hauptfenster in dieser Breite — die kleinste ist 900.
            if let roh = ProcessInfo.processInfo.environment["ABBILD_BREITE"], let breite = Double(roh),
               let fenster = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) {
                fenster.setContentSize(NSSize(width: breite, height: fenster.contentView?.bounds.height ?? 700))
                try? await Task.sleep(for: .milliseconds(600))
                print("ABBILD Fensterbreite: \(Int(fenster.contentView?.bounds.width ?? 0)) Punkte")
            }
            let teile = ProcessInfo.processInfo.arguments
            // Eine versiegelte Saat mit `ENTSPERRPROBE_PASSPHRASE`: erst entsperren —
            // außer das Abbild gilt dem Entsperren selbst (v80) oder dem Neubeginn ohne Entsperren (E1387).
            if ProcessInfo.processInfo.environment["ENTSPERRPROBE_PASSPHRASE"] != nil,
               speicher.verschluesselungsstand == .gesperrt, !teile.contains("entsperren"),
               !teile.contains("neubeginn"), !teile.contains("neubeginn-neuere") {
                await speicher.entsperren(passphrase: ProcessInfo.processInfo.environment["ENTSPERRPROBE_PASSPHRASE"] ?? "")
                try? await Task.sleep(for: .milliseconds(800))
            }
            if let stelle = teile.firstIndex(of: "--dialog"), stelle + 1 < teile.count {
                let name = teile[stelle + 1]
                // `ABBILD_MELDUNG=<Text>`: eine Warnung, während das Blatt steht — mit der Meldungszeile (E487).
                let meldung = ProcessInfo.processInfo.environment["ABBILD_MELDUNG"] ?? ""
                // `neubeginn` (E1387): der gesperrte Leerzustand mit „Neue Planung …“, das Entsperren abgebrochen; mit
                // `ABBILD_RUECKFRAGE=1` dazu die Rückfrage. Beiseitegelegt wird nichts — beantwortet wird sie nie.
                // `neubeginn-neuere` (E1402, E1405): eine Planung aus einer neueren Fassung in der Ablage — nichts abzubrechen.
                if name == "neubeginn" || name == "neubeginn-neuere" {
                    if name == "neubeginn" { speicher.entsperrungAbbrechen() }
                    if ProcessInfo.processInfo.environment["ABBILD_RUECKFRAGE"] == "1" {
                        try? await Task.sleep(for: .milliseconds(1200))
                        speicher.neuePlanungOeffnen()
                    }
                }
                // `uebernahme` (v102, E1521): ohne Planung die verschlüsselte Datei aus `ABBILD_UEBERNAHME` öffnen und mit
                // `ENTSPERRPROBE_PASSPHRASE` entsperren — danach stehen die Rückfragen zu Sitzplänen und Rettungskopien im
                // Klartext (E1540, E1553). `ABBILD_SITZPLANVERSUCH=1`: vor der Antwort `sitzplanOeffnen` rufen — ein Aufruf
                // am Modell, kein Klick — und sagen, was geschah (E1541). `ABBILD_ABLEHNEN=<n>`: n Rückfragen ablehnen
                // („Beiseitelegen“, „Liegen lassen“). Das Blatt „Verschlüsselung“ lässt sich danach so nicht abbilden:
                // Nach den Rückfragen steht die App im Vordergrund (gemessen), und im Vordergrund zeichnet
                // `cacheDisplay` dieses Blatt leer — gemessen auch ohne Rückfrage und auch an 2.9.5; den Sitzplan-Editor
                // zeichnet es auch dann. Die Übersicht deshalb über `--dialog verschluesselung` mit einer Saat.
                if name == "uebernahme", let datei = ProcessInfo.processInfo.environment["ABBILD_UEBERNAHME"] {
                    speicher.importieren(von: URL(fileURLWithPath: datei))
                    try? await Task.sleep(for: .milliseconds(1500))
                    await speicher.entsperren(passphrase: ProcessInfo.processInfo.environment["ENTSPERRPROBE_PASSPHRASE"] ?? "")
                    try? await Task.sleep(for: .milliseconds(2000))
                    if ProcessInfo.processInfo.environment["ABBILD_SITZPLANVERSUCH"] == "1",
                       let klasse = speicher.planung?.klassen.first(where: \.erlaubtSitzplan) {
                        let haengt = NSApp.windows.contains { $0.attachedSheet != nil }
                        let gesperrt = speicher.frageSperrtBefehl()
                        speicher.sitzplanOeffnen(klasse: klasse.id)
                        try? await Task.sleep(for: .milliseconds(800))
                        print("E1541 — Rückfrage steht: \(speicher.rueckfrage != nil), als Blatt am Fenster: \(haengt), "
                              + "Befehle gesperrt: \(gesperrt), Sitzplan-Blatt offen: \(speicher.offenerDialog == .sitzplan), "
                              + "Pläne in der Sitzung: \(speicher.sitzplaene.plaene.count)")
                    }
                    for _ in 0..<(Int(ProcessInfo.processInfo.environment["ABBILD_ABLEHNEN"] ?? "") ?? 0) {
                        speicher.rueckfrageBeantworten(false)
                        try? await Task.sleep(for: .milliseconds(2000))
                    }
                }
                if name == "ueber" {
                    // Eigenes Fenster, kein Blatt — deshalb das Schlüsselfenster.
                    Ueber.zeigen()
                    try? await Task.sleep(for: .milliseconds(1200))
                    if let fenster = NSApp.keyWindow ?? NSApp.windows.last(where: \.isVisible) {
                        Selbstabbild.ablegen(fenster, nach: ziel)
                    }
                    await Pruefstaende.abschliessenUndBeenden(speicher)
                    return
                }
                if name == "vorhaben" || name == "material" {
                    let mitLink = speicher.planung?.eintraege.first { !$0.links.isEmpty }
                    if let mitLink { speicher.vorhabenOeffnen(id: mitLink.id) }
                    // `ABBILD_REITER=<reiter>` (v85): das Blatt auf diesem Reiter — `grundlegendes`, `kommentar`,
                    // `pruefung`, `termin`, `hausaufgabe`, `material` oder `links`.
                    if let wert = ProcessInfo.processInfo.environment["ABBILD_REITER"] {
                        if let reiter = Vorhabenreiter.allCases.first(where: { "\($0)" == wert }) {
                            speicher.vorhabenReiter = reiter
                        } else {
                            print("ABBILD_REITER=\(wert): kein Reiter (grundlegendes, kommentar, pruefung, termin, "
                                  + "hausaufgabe, material, links)")
                        }
                    }
                    // `--dialog material`: dazu das Material-Blatt als Bogen — mit
                    // der Liste aus `MATERIAL_QUELLE`; `MATERIAL_ZUSTAND=frage` zeigt
                    // die Frage (keine Erlaubnis), sonst gilt sie für dieses Abbild —
                    // gemerkt wird im Prüfstand nichts. Ins Netz geht das Abbild nie.
                    if name == "material" {
                        if ProcessInfo.processInfo.environment["MATERIAL_ZUSTAND"] != "frage" {
                            speicher.materialienErlauben(true)
                        }
                        try? await Task.sleep(for: .milliseconds(900))
                        speicher.materialblattOffen = true
                    }
                } else if name == "sitzplan" {
                    // Der Editor braucht seine Klasse — nicht nur das Blatt.
                    Sitzplanprobe.abbildVorbereiten(speicher)
                } else if name == "lernende" {
                    // Entsperren und die Lage des Blatts vorgeben.
                    await Lernendenprobe.abbildVorbereiten(speicher)
                } else if let welcher = Dialogfenster(rawValue: name) {
                    if welcher == .ersteinrichtung { ersteinrichtungVorbereiten(speicher) }
                    if welcher == .update { updateVorbereiten(speicher) }
                    if welcher == .nachwahl { nachwahlVorbereiten(speicher) }
                    if welcher == .schuljahrOeffnen { await Lernendenprobe.schuljahrOeffnenVorbereiten(speicher) }
                    if welcher == .neuePlanung, ProcessInfo.processInfo.environment["ABBILD_NEUEPLANUNG"] == "folgejahr" {
                        // `ABBILD_ZUORDNUNG_SAAT=b1`: dazu die Lerngruppen für das Abbild B1 (v86, R2-A2N).
                        if ProcessInfo.processInfo.environment["ABBILD_ZUORDNUNG_SAAT"] == "b1" {
                            Lernendenprobe.zuordnungSaatB1(speicher)
                        } else {
                            Lernendenprobe.neuePlanungVorbereiten(speicher)
                        }
                    }
                    // `ABBILD_NEUEPLANUNG=vorbereitet` (ohne Saat): Frage 1 „Einrichten“, die Passphrase, „Weiter zur
                    // Planung“ — das Blatt öffnet sich selbst, sobald die Einrichtung fort ist, mit vorbereiteter
                    // Verschlüsselung (E604).
                    // `ABBILD_FELD=voll`: 75 Zeilen im Feld — die Klassen der Musterdatei kommen dahinter, ohne Zeile, und der
                    // Hinweis aus E617 erscheint (Z-AT7N-03). Mit einer Saat; über die Ersteinrichtung leert ein zweites
                    // `vorbelegen` das Feld.
                    if welcher == .neuePlanung, ProcessInfo.processInfo.environment["ABBILD_FELD"] == "voll" {
                        speicher.neuePlanungVorgabe = Neuplanungsvorgabe(
                            start: Tag.laufendesSchuljahr,
                            kurstext: (1...Kennwerte.maxKlassen).map { "Kurs \($0)" }.joined(separator: "\n"), mitnehmen: [:])
                    }
                    if welcher == .neuePlanung, ProcessInfo.processInfo.environment["ABBILD_NEUEPLANUNG"] == "vorbereitet" {
                        speicher.ersteinrichtungEinrichten()
                        try? speicher.ersteinrichtungWeiter(passphrase: "Ein Satz, den man behält")
                        speicher.ersteinrichtungZurPlanung()
                    } else {
                        speicher.offenerDialog = welcher
                    }
                    // Die Schritte am stehenden Blatt, je nach derselben Ruhe wie die Meldung unten — bis zu fünfmal
                    // hintereinander, keine neue Frist. An „Neue Planung“: `ABBILD_RUECKFRAGE=1` die Rückfrage ohne
                    // Verschlüsselung (E275) — angelegt wird nichts; `ABBILD_IMPORT=bogen|zeile` (E610); `ABBILD_ZUORDNUNG`
                    // der Bogen „Lerngruppen zuordnen“ in einer Lage (E630). An ⌘O nur `ABBILD_ZUORDNUNG` (Z-AT8P-08).
                    if welcher == .neuePlanung || welcher == .schuljahrOeffnen {
                        for schritt in neuePlanungSchritte(speicher, nurZuordnung: welcher == .schuljahrOeffnen) {
                            try? await Task.sleep(for: .milliseconds(1200))
                            schritt()
                        }
                    }
                }
                // Nach jedem Blatt, auch Vorhaben, Sitzplan und Lernende.
                if !meldung.isEmpty {
                    try? await Task.sleep(for: .milliseconds(1200))
                    speicher.melden(meldung, .warnung)
                }
                try? await Task.sleep(for: .milliseconds(1800))
            }
            if teile.contains("--auswahl"), let eintraege = speicher.planung?.eintraege {
                for (stelle, eintrag) in eintraege.prefix(30).enumerated()
                where stelle % 27 == 0 || stelle == 1 {
                    speicher.anwaehlen(vorhaben: eintrag.id, erweitern: stelle > 0)
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
            if let fenster = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) {
                // Das tiefste Blatt: ein Bogen am Blatt (Material-Blatt) vor dem Blatt.
                var blatt = fenster
                while let bogen = blatt.attachedSheet { blatt = bogen }
                // `ABBILD_ENDE=1`: ein langes Blatt bis ans Ende gerollt — für
                // die Abschnitte unter der Falz (das Vorhaben-Blatt zeigt sie seit
                // AW3-neu über `ABBILD_REITER`).
                if ProcessInfo.processInfo.environment["ABBILD_ENDE"] == "1",
                   let inhalt = blatt.contentView, zumEndeRollen(inhalt) {
                    try? await Task.sleep(for: .milliseconds(400))
                }
                // `ABBILD_ROLLEN=0.45`: ein Abschnitt in der Mitte eines langen Blatts.
                if let roh = ProcessInfo.processInfo.environment["ABBILD_ROLLEN"], let anteil = Double(roh),
                   let inhalt = blatt.contentView, zumEndeRollen(inhalt, anteil: min(max(anteil, 0), 1)) {
                    try? await Task.sleep(for: .milliseconds(400))
                }
                Selbstabbild.ablegen(blatt, nach: ziel)
                // `ABBILD_W8=1` mit `--dialog verschluesselung` (v104; W8, RS-F12): nach dem Abbild den Knopf
                // „Rettungskopien versiegeln …“ am Blatt drücken und messen, was geschieht.
                if ProcessInfo.processInfo.environment["ABBILD_W8"] == "1", speicher.offenerDialog == .verschluesselung {
                    await w8Messen(speicher, blatt: blatt, ziel: ziel)
                }
            }
            await Pruefstaende.abschliessenUndBeenden(speicher)
        }
    }

    /// `ABBILD_W8=1` (v104; W8, RS-F12, E1887): am Blatt „Verschlüsselung“ mit einer Rettungskopie im Klartext in der
    /// Ablage. Die Knöpfe des Blatts sind SwiftUI — der eigene Prozess sieht sie nur als Rahmen ohne Rolle und Namen
    /// (E143), und die Liste trägt auch Rahmen aus der Lage vor dem Einblenden des Abschnitts (gemessen am
    /// 09.12.2026: dieselben Knöpfe ein zweites Mal, 177 Punkt höher). Darum klickt die Probe die Rahmen von oben nach
    /// unten, bis die Rückfrage aus E1553 am Blatt steht: Der Knopf unter der Übersicht ist der oberste Knopf des
    /// Blatts, darüber liegt nur Text. Unter der stehenden Frage nehmen die Knöpfe im sichtbaren Teil des
    /// Blatts keinen Klick an („Passphrase ändern …“, „Schlüssel erneuern …“; „Verschlüsselung aufheben …“ liegt hier
    /// unter der Falz und wird nicht geklickt) — gemessen daran, dass kein Eingabefeld erscheint, keine zweite Frage
    /// kommt und das Blatt offen bleibt. Nach „Versiegeln“ sind die Rettungskopien
    /// Behälter, und die Übersicht führt keine mehr; zur Gegenprobe nimmt das Blatt danach wieder Klicks an.
    private static func w8Messen(_ speicher: Planungsspeicher, blatt: NSWindow, ziel: URL) async {
        var zeilen = ["W8 (RS-F12): der Knopf „Rettungskopien versiegeln …“ am Blatt „Verschlüsselung“"]
        defer { print(zeilen.joined(separator: "\n")) }
        /// Alles, was der eigene Prozess am Blatt sieht: Ansichten und, was die Bedienungshilfen darunter kennen.
        @MainActor func elemente() -> [NSAccessibilityProtocol] {
            var liste: [NSAccessibilityProtocol] = []
            @MainActor func sammeln(_ element: Any, _ tiefe: Int) {
                guard tiefe < 40, let e = element as? NSAccessibilityProtocol else { return }
                liste.append(e)
                if let ansicht = e as? NSView {
                    for kind in ansicht.subviews { sammeln(kind, tiefe + 1) }
                }
                for kind in e.accessibilityChildren() ?? [] where !(kind is NSView) { sammeln(kind, tiefe + 1) }
            }
            if let inhalt = blatt.contentView { sammeln(inhalt, 0) }
            return liste
        }
        /// Die Rahmen in Knopfgröße ohne Rolle und Namen, in Punkten des Blatts, von oben nach unten.
        @MainActor func rahmen() -> [NSRect] {
            var liste: [NSRect] = []
            for e in elemente() {
                let rolle = e.accessibilityRole()
                let r = e.accessibilityFrame()
                guard rolle == nil || rolle == .unknown, r.height > 20, r.height < 30, r.width >= 60, r.width < 400 else { continue }
                let imBlatt = blatt.convertFromScreen(r)
                if !liste.contains(where: { abs($0.midX - imBlatt.midX) < 2 && abs($0.midY - imBlatt.midY) < 2 }) {
                    liste.append(imBlatt)
                }
            }
            return liste.sorted { $0.midY > $1.midY }
        }
        /// Eingabefelder am Blatt: In der Übersicht steht keines; die Schritte hinter „Passphrase ändern …“ und
        /// „Schlüssel erneuern …“ tragen welche.
        @MainActor func eingabefelder() -> Int { elemente().compactMap { $0 as? NSTextField }.filter(\.isEditable).count }
        @MainActor func klicken(_ r: NSRect) {
            for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let ereignis = NSEvent.mouseEvent(
                    with: art, location: NSPoint(x: r.midX, y: r.midY), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: blatt.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: art == .leftMouseDown ? 1 : 0) else { continue }
                NSApp.postEvent(ereignis, atStart: false)
            }
        }
        @MainActor func lage(_ liste: [NSRect]) -> String {
            liste.map { "\(Int($0.width))×\(Int($0.height)) bei y \(Int($0.midY))" }.joined(separator: ", ")
        }
        let vorher = await speicher.offenliegendeDateienErmitteln()
        zeilen.append("  vorher — genannt: \(vorher.namen), davon unlesbar: \(vorher.unlesbar.sorted()), "
                      + "Rettungskopien im Register: \(vorher.rettungskopien)" + (vorher.rettungskopien.isEmpty ? " ✗" : " ✓"))
        let knoepfe = rahmen()
        zeilen.append("  Rahmen in Knopfgröße am Blatt (\(knoepfe.count)): \(lage(knoepfe)); Eingabefelder: \(eingabefelder())")
        // Von oben nach unten, bis die Frage steht — darüber liegt nur Text; ein Knopf darunter käme erst danach.
        var getroffen: NSRect?
        for r in knoepfe where r.midY > 0 {
            klicken(r)
            for _ in 0..<6 where speicher.rueckfrage == nil { try? await Task.sleep(for: .milliseconds(250)) }
            if speicher.rueckfrage != nil || eingabefelder() > 0 || speicher.offenerDialog != .verschluesselung {
                getroffen = r
                break
            }
        }
        for _ in 0..<8 where speicher.rueckfrage != nil && Pruefstaende.alertfenster() == nil {
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard let knopf = getroffen, let frage = speicher.rueckfrage, frage.bestaetigung == "Versiegeln",
              frage.ort == .verschluesselung, Pruefstaende.alertfenster() != nil else {
            zeilen.append("  der erste Knopf von oben stellt die Rückfrage zu Rettungskopien nicht ✗ — getroffen: "
                          + "\(getroffen.map { lage([$0]) } ?? "nichts"), Frage „\(speicher.rueckfrage?.bestaetigung ?? "keine")“, "
                          + "Eingabefelder \(eingabefelder()), Blatt \(speicher.offenerDialog?.rawValue ?? "zu")")
            return
        }
        zeilen.append("  der erste Knopf von oben (\(lage([knopf]))) stellt die Rückfrage als Alert am Blatt ✓")
        zeilen.append("  ihr Wortlaut: " + frage.text.replacingOccurrences(of: "\n", with: " ⏎ "))
        // Unter der Frage: Jeder Klick auf einen Rahmen in Knopfgröße im sichtbaren Teil des Blatts muss abprallen —
        // kein Eingabefeld („Passphrase ändern …“, „Schlüssel erneuern …“), keine zweite Frage, das Blatt bleibt offen.
        // Ein Rahmen außerhalb des sichtbaren Teils („Verschlüsselung aufheben …“) wird nicht geklickt.
        for r in knoepfe where r.midY > 0 { klicken(r) }
        try? await Task.sleep(for: .milliseconds(1500))
        let unveraendert = eingabefelder() == 0 && speicher.rueckfrage?.id == frage.id && speicher.wartendeRueckfragen.isEmpty
            && speicher.offenerDialog == .verschluesselung && speicher.verschluesselungsstand == .an
            && !speicher.schluesselarbeitLaeuft
        zeilen.append("  unter der Frage: Klicks auf die \(knoepfe.filter { $0.midY > 0 }.count) Rahmen im sichtbaren Teil des Blatts ändern nichts"
                      + (unveraendert ? " ✓" : " ✗ — Eingabefelder \(eingabefelder()), Frage „\(speicher.rueckfrage?.bestaetigung ?? "keine")“, "
                         + "Blatt \(speicher.offenerDialog?.rawValue ?? "zu")"))
        guard speicher.rueckfrage?.id == frage.id else { return }
        if let fehlt = await Pruefstaende.vonHandAntworten(speicher, true) {
            zeilen.append("  der Knopf „\(fehlt)“ fehlte im Alert ✗")
        }
        for _ in 0..<24 where Pruefstaende.alertfenster() != nil || speicher.handlungAussteht {
            try? await Task.sleep(for: .milliseconds(250))
        }
        try? await Task.sleep(for: .milliseconds(1500))
        let danach = await speicher.offenliegendeDateienErmitteln()
        let ordner = speicher.sicherung.ablage.ordner
        let versiegelt = vorher.rettungskopien.allSatisfy { name in
            (try? Data(contentsOf: ordner.appendingPathComponent(name))).map(Tresor.istBehaelter) ?? false
        }
        zeilen.append("  nach „Versiegeln“ — jede der Rettungskopien ist ein Behälter: " + (versiegelt ? "ja ✓" : "nein ✗")
                      + "; die Übersicht nennt noch: \(danach.namen), Rettungskopien: \(danach.rettungskopien)"
                      + (danach.rettungskopien.isEmpty ? " ✓" : " ✗"))
        zeilen.append("  Meldungen: " + speicher.meldungen.map(\.text).joined(separator: " | "))
        // Das Blatt nach dem Neulesen — im Vordergrund zeichnet `cacheDisplay` es womöglich leer (siehe oben).
        Selbstabbild.ablegen(blatt, nach: ziel.deletingPathExtension().appendingPathExtension("danach.png"))
        // Die Gegenprobe zum Abprallen: Ohne Frage nimmt das Blatt den Klick an — von oben nach unten, bis sich etwas
        // ändert („Passphrase ändern …“ zeigt Eingabefelder).
        let rest = rahmen()
        var geaendert = "nichts"
        for r in rest where r.midY > 0 {
            klicken(r)
            try? await Task.sleep(for: .milliseconds(900))
            if eingabefelder() > 0 { geaendert = "Eingabefelder (\(eingabefelder())) nach dem Klick bei y \(Int(r.midY))" }
            else if speicher.rueckfrage != nil { geaendert = "eine Rückfrage „\(speicher.rueckfrage?.bestaetigung ?? "")“ nach dem Klick bei y \(Int(r.midY))" }
            else if speicher.offenerDialog != .verschluesselung { geaendert = "das Blatt schloss nach dem Klick bei y \(Int(r.midY))" }
            if geaendert != "nichts" { break }
        }
        zeilen.append("  Rahmen danach (\(rest.count)): \(lage(rest))")
        zeilen.append("  Gegenprobe ohne Frage: ein Klick auf einen Knopf des Blatts wirkt — " + geaendert
                      + (geaendert == "nichts" ? " ✗" : " ✓"))
        if speicher.rueckfrage != nil { _ = await Pruefstaende.vonHandAntworten(speicher, false) }
    }

    /// Rollt die erste senkrecht rollbare Ansicht unter `ansicht` ans Ende —
    /// oder an den Anteil `anteil` des Rollwegs. `false`, wenn es keine gibt.
    private static func zumEndeRollen(_ ansicht: NSView, anteil: Double = 1) -> Bool {
        if let rollen = ansicht as? NSScrollView, let dokument = rollen.documentView,
           dokument.bounds.height > rollen.contentView.bounds.height {
            let weg = (dokument.bounds.height - rollen.contentView.bounds.height) * anteil
            rollen.contentView.scroll(to: NSPoint(x: 0, y: dokument.isFlipped ? weg : dokument.bounds.height
                                                  - rollen.contentView.bounds.height - weg))
            rollen.reflectScrolledClipView(rollen.contentView)
            return true
        }
        for kind in ansicht.subviews where zumEndeRollen(kind, anteil: anteil) { return true }
        return false
    }

    /// `--dialog ersteinrichtung` mit `ABBILD_SCHRITT=frage|passphrase|blatt|
    /// sicherung|updates|materialien`: die Station der Ersteinrichtung (in
    /// Schritten), bevor das Blatt aufgeht. Die Passphrase ist ein
    /// Wegwerfwert. `materialien` ist die vierte Frage — seit v71 gibt es sie,
    /// abbildbar ist sie seit v77. Das Blatt sieht auf jedem Weg gleich aus;
    /// was B67 änderte, ist der Zeitpunkt, nicht das Bild.
    private static func ersteinrichtungVorbereiten(_ speicher: Planungsspeicher) {
        switch ProcessInfo.processInfo.environment["ABBILD_SCHRITT"] ?? "frage" {
        case "passphrase":
            speicher.ersteinrichtungEinrichten()
        case "blatt":
            speicher.ersteinrichtungEinrichten()
            try? speicher.ersteinrichtungWeiter(passphrase: "Ein Satz, den man behält")
            // Der Prüfstand meidet die Enklave — die Vorbereitung endet ehrlich
            // mit „nicht verfügbar“ (E139). Das Abbild soll aber den Betriebsfall
            // zeigen: Mit PRUEFSTAND_BIOMETRIE=0|1 wird das Ergebnis „angelegt“
            // nach dem gestellten Gerät gestellt; ohne Hebel bleibt die Wahrheit
            // des Prüfstands im Bild.
            if ProcessInfo.processInfo.environment["PRUEFSTAND_BIOMETRIE"] != nil {
                speicher.vorbereitungGeraet = .angelegt(biometrie: Tresor.biometrieEingerichtet)
            }
        case "sicherung":
            speicher.ersteinrichtungUeberspringen()
        case "updates":
            speicher.ersteinrichtungUeberspringen()
            speicher.ersteinrichtungZuUpdates()
        case "materialien":
            speicher.ersteinrichtungUeberspringen()
            speicher.ersteinrichtungZuUpdates()
            speicher.ersteinrichtungUpdates(erlauben: false)
        default:
            break
        }
        // `ABBILD_ERSETZT=1`: Eine Übernahme hat die Vorbereitung aus Frage 1 ersetzt — der Hinweis oben in Frage 2
        // (E719, E720; offene Sichtprüfung G3-05: das Abbild ohne Fenster kam weiß).
        if ProcessInfo.processInfo.environment["ABBILD_ERSETZT"] == "1" {
            speicher.verschluesselungsfrage = .ersetzt
        }
    }

    /// Was am stehenden Blatt „Neue Planung“ geschieht, Schritt für Schritt — an ⌘O nur `ABBILD_ZUORDNUNG` (ein ⏎ träfe dort
    /// „Archivieren und öffnen“, Z-AT8P-08): `ABBILD_ZUORDNUNG=vorschlag|verdraengt|ohne` der Bogen „Lerngruppen zuordnen“ in
    /// dieser Lage (E630; an beiden Blättern braucht er eine verschlüsselte Saat mit Lerngruppen, an „Neue Planung“ dazu
    /// `ABBILD_NEUEPLANUNG=folgejahr`);
    /// `ABBILD_RUECKFRAGE=1` die Rückfrage
    /// ohne Verschlüsselung (E275); `ABBILD_IMPORT=bogen` die Musterdatei wie aus dem Dateidialog — der Bogen „Aus IServ
    /// importieren“ (E610); `zeile` dazu ⏎ „Übernehmen“ — die Zeile nach dem Bogen, die Klassen im Feld. Nach
    /// `ABBILD_NEUEPLANUNG=vorbereitet` erst eine Ruhe mehr: Das Blatt kommt dort erst nach der Einrichtung.
    private static func neuePlanungSchritte(_ speicher: Planungsspeicher, nurZuordnung: Bool = false) -> [@MainActor () -> Void] {
        let umgebung = ProcessInfo.processInfo.environment
        var schritte: [@MainActor () -> Void] = []
        // Der Bogen „Lerngruppen zuordnen“ in einer Lage (E629, E630) — ein unbekannter Wert steht im Protokoll.
        if let wert = umgebung["ABBILD_ZUORDNUNG"] {
            if let lage = Zuordnungslage(rawValue: wert) {
                if nurZuordnung { return [{ speicher.zuordnungsbogenVorgabe = lage }] }
            } else {
                print("ABBILD_ZUORDNUNG=\(wert): keine Lage (vorschlag, verdraengt, ohne)")
            }
        }
        if nurZuordnung { return [] }
        if umgebung["ABBILD_NEUEPLANUNG"] == "vorbereitet" { schritte.append {} }
        if umgebung["ABBILD_RUECKFRAGE"] == "1" { schritte.append { speicher.neuePlanungFragen(ort: .neuePlanung) {} } }
        if let art = umgebung["ABBILD_IMPORT"], art == "bogen" || art == "zeile" {
            schritte.append {
                let datei = FileManager.default.temporaryDirectory.appending(component: "abbild-iserv.csv")
                try? Data(iservMuster.utf8).write(to: datei)
                speicher.neuePlanungImportdatei = datei
            }
            if art == "zeile" { schritte.append { eingabetaste() } }
        }
        // Der Bogen „Lerngruppen zuordnen“ in einer Lage (E629, E630) — hier an „Neue Planung“; an ⌘O oben.
        if let lage = umgebung["ABBILD_ZUORDNUNG"].flatMap(Zuordnungslage.init(rawValue:)) {
            schritte.append { speicher.zuordnungsbogenVorgabe = lage }
        }
        return schritte
    }

    /// Eine erfundene Liste der Benutzerverwaltung — nur Vorname, Nachname und Klasse.
    private static let iservMuster = """
        Vorname;Nachname;Klasse
        Anna;Becker;5a
        Ben;Schulz;5a
        Clara;Wagner;5a
        David;Hoffmann;5b
        Emma;Koch;5b
        Finn;Richter;5b
        Greta;Klein;6c
        Hannes;Wolf;6c
        Ida;Neumann;6c
        Jonas;Schröder;6c
        """

    /// ⏎ an das tiefste Blatt — der Weg des Nutzers.
    private static func eingabetaste() {
        guard var fenster = NSApp.windows.first(where: { $0.isVisible && $0.sheetParent == nil && $0.attachedSheet != nil })
        else { return }
        while let bogen = fenster.attachedSheet { fenster = bogen }
        fenster.makeFirstResponder(nil)
        if let ereignis = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: fenster.windowNumber, context: nil,
                                           characters: "\r", charactersIgnoringModifiers: "\r",
                                           isARepeat: false, keyCode: 36) {
            NSApp.postEvent(ereignis, atStart: false)
        }
    }

    /// `--dialog nachwahl`: das Blatt mit zwei vorgegebenen Ordnern, die der
    /// App nicht offenstehen — gemerkt wird nichts.
    private static func nachwahlVorbereiten(_ speicher: Planungsspeicher) {
        speicher.nachwahlVorgeben(
            zielordner: "/Users/lehrkraft/Library/Mobile Documents/com~apple~CloudDocs/Unterrichtsplanung",
            basis: "/Users/lehrkraft/Unterricht")
    }

    /// `--dialog update`: das Release aus `UPDATE_QUELLE` (eine gespeicherte
    /// Antwort der Schnittstelle), sonst das erfundene der Probe. Ins Netz
    /// geht der Prüfstand nie.
    private static func updateVorbereiten(_ speicher: Planungsspeicher) {
        if let pfad = ProcessInfo.processInfo.environment["UPDATE_QUELLE"], !pfad.isEmpty,
           let daten = try? Data(contentsOf: URL(fileURLWithPath: pfad)),
           let release = try? Veroeffentlichung.lesen(daten) {
            speicher.updateVorgeben(release)
        } else {
            speicher.updateVorgeben(.probe)
        }
    }

    /// Im Sandbox schreibt der Prüfstand nur in den Container und seit 3.0.3 nie in die echte Ablage (G110-02, E2401): Ein anderes
    /// Ziel wandert in den Prüfordner, der Name bleibt — die Ausgabe nennt den Ort.
    static func abbildziel(_ gewuenscht: URL, container: URL?,
                           pruefordner: URL) -> URL {
        // Die Regel des Prüfordners, an der Datei selbst: Neben der Ablage bleibt der Wunsch, in ihr nicht.
        guard !Ablage.pruefordnerZulaessig(gewuenscht.path, container: container) else { return gewuenscht }
        return pruefordner.appendingPathComponent(gewuenscht.lastPathComponent, isDirectory: false)
    }

    /// Wohin ein Abbild dieses Laufs geht. Jeder Prüfstand, der ein Bild schreibt, fragt hier.
    static func abbildort(_ gewuenscht: URL) -> URL {
        let ziel = abbildziel(gewuenscht, container: Ablage.container,
                              pruefordner: pruefordner ?? gewuenscht.deletingLastPathComponent())
        if ziel != gewuenscht {
            print("ABBILD Ziel außerhalb des Containers oder in der echten Ablage — abgelegt im Prüfordner \(ziel.deletingLastPathComponent().path)")
        }
        return ziel
    }

    /// Legt zwei PNG ab: Der übergebene Pfad gibt Ordner und Grundnamen, die
    /// Dateien heißen `<Grundname>-rahmen.png` und `<Grundname>-inhalt.png`.
    static func ablegen(_ fenster: NSWindow, nach gewuenscht: URL) {
        let ziel = abbildort(gewuenscht)
        // Abzeichnen statt Bildschirmaufnahme: Die bräuchte eine Erlaubnis.
        for (name, ansicht) in [("rahmen", fenster.contentView?.superview),
                                ("inhalt", fenster.contentView)] {
            guard let ansicht,
                  let abzug = ansicht.bitmapImageRepForCachingDisplay(in: ansicht.bounds)
            else { continue }
            ansicht.cacheDisplay(in: ansicht.bounds, to: abzug)
            guard let daten = abzug.representation(using: .png, properties: [:]) else { continue }
            let datei = ziel.deletingPathExtension().lastPathComponent + "-" + name + ".png"
            let ort = ziel.deletingLastPathComponent().appendingPathComponent(datei)
            do {
                try daten.write(to: ort)
                print("ABBILD abgelegt: \(ort.path)")
            } catch {
                print("ABBILD nicht ablegbar (\(ort.path)): \(error.localizedDescription)")
            }
        }
    }
}

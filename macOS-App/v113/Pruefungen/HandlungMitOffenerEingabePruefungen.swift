// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// ── F106-01, F106-02 (seit 2.9.11, E2189): Was noch im Feld getippt steht, gilt vor jeder Handlung, die es sonst überginge ──
// Seit 2.9.10 schließt jeder Knopf zuerst ab, der ein Blatt übernimmt oder etwas anlegt (F105-01). Dasselbe gilt für
// Handlungen, die mit dem Stand arbeiten (drucken, nach dem Verwerfen fragen, eine Liste füllen) oder die Ansicht mit dem Feld
// abbauen (Umschalter, „Für diese Person entfernen“): Ein Tastenkürzel oder ein Druck ohne Maus lässt dem Feld die
// Schreibmarke. Gemessen am Fenster in `--uebergangstest eingabemessung` (Fälle SP1 bis SP9, LE1 bis LE6b), hier die
// Verdrahtung am Quelltext, ohne Kommentare und mit zusammengezogenem Leerraum.

@Suite("F106-01, F106-02: Eine Eingabe im Feld gilt vor jeder Handlung, die sie sonst überginge")
struct HandlungMitOffenerEingabePruefungen {

    private static func quelle(_ pfad: String) throws -> String {
        let datei = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/" + pfad)
        return HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let abschluss = "Schreibende.abschliessen()"

    /// Nach jedem `anfang` (so oft, wie `zahl` sagt): Steht der Abschluss vor `gelesen`, dem ersten Zugriff der Handlung?
    private static func abschlussVor(_ text: String, _ anfang: String, _ gelesen: String, _ name: String,
                                     zahl: Int = 1) throws {
        let stellen = text.ranges(of: anfang)
        #expect(stellen.count == zahl, "\(name): „\(anfang)“ \(stellen.count)×")
        for a in stellen {
            let lesen = try #require(text.range(of: gelesen, range: a.upperBound..<text.endIndex), "\(name): „\(gelesen)“ gefunden")
            #expect(text[a.upperBound..<lesen.lowerBound].contains(abschluss), "\(name): \(abschluss) vor „\(gelesen)“")
        }
    }

    @Test("Sitzplan: „Drucken …“ und „Als PDF sichern …“ geben den Plan mit dem getippten Namen aus (F106-01, E2189)")
    func sitzplanGibtDenPlanVonJetztAus() throws {
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        // Die Marke ist das `guard`: Dort wird `plan` gebunden, nicht erst im Aufruf danach (R107-03).
        try Self.abschlussVor(blatt, "private func drucken() {", "guard let klasse, let plan else", "Sitzplan · Drucken …")
        try Self.abschlussVor(blatt, "private func alsPDFSichern() {", "guard let klasse, let plan else",
                              "Sitzplan · Als PDF sichern …")
        #expect(blatt.contains("guard let klasse, let plan else { return } Sitzplandruck.drucken(plan, klasse: klasse, ")
                && blatt.contains("guard let klasse, let plan else { return } Sitzplandruck.alsPDFSichern(plan, klasse: klasse, "),
                "ausgegeben wird der eben gebundene Plan")
        // Der Plan von jetzt: Der beim Zeichnen gebundene Stand kennt den Namen nicht.
        #expect(!blatt.contains("drucken(stand)") && !blatt.contains("alsPDFSichern(stand)"), "kein beim Zeichnen gebundener Stand")
        let speicher = try Self.quelle("Speicher/Planungsspeicher+Sitzplan.swift")
        try Self.abschlussVor(speicher, "func sitzplanDrucken() {", "sitzplanEntwurf", "Menü · Drucken …")
        try Self.abschlussVor(speicher, "func sitzplanAlsPDFSichern() {", "sitzplanEntwurf", "Menü · Als PDF sichern …")
    }

    @Test("Sitzplan: Der Editor meldet dem Speicher den Entwurf im selben Zug (F106-01, E2189)")
    func sitzplanMeldetDenEntwurfSofort() throws {
        // Der Menübefehl liest den Entwurf im Speicher gleich nach dem Abschluss. `onChange` käme erst nach dem Zeichnen.
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        #expect(blatt.contains("guard let vorher = plan else { plan = neu; entwurfMelden(neu); return } "
                               + "guard neu != vorher else { return } plan = neu entwurfMelden(neu)"))
        #expect(blatt.contains("private func entwurfMelden(_ neu: Sitzplan) { "
                               + "if speicher.sitzplanblattOffen { speicher.sitzplanEntwurf = neu } }"))
    }

    @Test("Sitzplan: „Abbrechen“ und „Namen neu eingeben …“ zählen den getippten Namen mit (F106-01, E2189)")
    func sitzplanZaehltDenNamenMit() throws {
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        try Self.abschlussVor(blatt, "private func abbrechen() {", "if veraendert {", "Sitzplan · Abbrechen")
        try Self.abschlussVor(blatt, "Button(\"Namen neu eingeben …\") {", "neuEingebenFragen = true",
                              "Sitzplan · Namen neu eingeben …")
        // Das Popover der Bedienung schließt weiter zuerst, ohne Abschluss.
        #expect(blatt.contains("private func abbrechen() { if bedienungOffen { bedienungOffen = false; return } "
                               + "guard !speicher.frageSperrtBefehl(), !antwortAussteht else { return } " + Self.abschluss))
    }

    @Test("G110-30: „+ Lehrertisch“ übernimmt den getippten Namen und fügt dem Plan von jetzt hinzu (seit 3.0.2, E2223)")
    func sitzplanLehrertischNachDemNamen() throws {
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        try Self.abschlussVor(blatt, "private func lehrertischHinzufuegen() {", "guard let plan else", "Sitzplan · Lehrertisch")
        #expect(blatt.contains("guard let plan else { return } entwurfAendern(plan.mitLehrertisch(), "))
        #expect(!blatt.contains("stand.mitLehrertisch()"), "kein beim Zeichnen gebundener Stand")
    }

    @Test("G110-30: „+ Tisch“ übernimmt den getippten Namen, ehe der neue Tisch dazukommt (seit 3.0.3, E2405)")
    func sitzplanTischNachDemNamen() throws {
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        // Die Marke ist das `guard`: Dort wird der Plan gebunden, zu dem der Tisch kommt.
        try Self.abschlussVor(blatt, "private func tischHinzufuegen() {", "guard let stand = plan else", "Sitzplan · Tisch")
    }

    @Test("Sitzplan: „Sitzplan entfernen“ schließt ab, ehe das Blatt geht (R107-04, E2189)")
    func sitzplanEntfernenSchliesstAb() throws {
        // Bliebe das Feld am Tisch über das Schließen hinaus vorgemerkt, übergäbe es später in den Entwurf des nächsten Editors.
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        try Self.abschlussVor(blatt, "private func entfernen() {", "speicher.sitzplanEntfernen(", "Sitzplan · Sitzplan entfernen")
    }

    @Test("Sitzplan: Jeder Weg, der den Editor schließt, schließt zuerst ab (R107-04, E2198)")
    func sitzplanEditorSchliesstNurNachAbschluss() throws {
        // Überlebt das Feld am Tisch den Editor, übergibt es später in den Entwurf des nächsten (gemessen als SP8). Diese
        // Prüfung zählt darum die Stellen, die den Editor schließen. Kommt eine dazu, ist sie rot, bis der neue Weg hier
        // mit seinem Abschluss steht. Sie zählt nur diese Schreibweisen. Was sie nicht sieht: ein Schließen von außen über
        // den Speicher (`dialogOeffnen`, `offenerDialog`, `alleDialogeSchliessen`). Dafür steht die Kennung
        // (`sitzplanNurDerAngemeldeteEditorAendert`, gemessen als SP9).
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        #expect(!blatt.contains("offenerDialog = ") && !blatt.contains("alleDialogeSchliessen"),
                "der Editor schließt sich nicht über den Speicher an seinen Wegen vorbei")
        // `schliessen` ist `dismiss`. Mit Leerzeichen davor gezählt, sonst zählte `Schreibende.abschliessen()` mit.
        #expect(blatt.ranges(of: " schliessen()").count == 3, "dismiss an drei Stellen: zumachen, Verschlüsselung, Entfernen")
        #expect(blatt.ranges(of: "speicher.sitzplanDialogSchliessen()").count == 3, "der Speicher erfährt es an denselben drei")
        #expect(blatt.ranges(of: "zumachen()").count == 4, "zumachen: die Funktion, „Verwerfen“, Abbrechen, Übernehmen")
        #expect(blatt.contains("private func zumachen() { speicher.sitzplanDialogSchliessen() schliessen() }"))
        // 1 „Übernehmen“ (auch ⏎).
        try Self.abschlussVor(blatt, "private func uebernehmen() {", "zumachen()", "Sitzplan · Übernehmen")
        // 2 „Abbrechen“ (auch ⎋): schließt gleich oder fragt. „Verwerfen“ gibt es nur hinter dieser Frage.
        try Self.abschlussVor(blatt, "private func abbrechen() {", "if veraendert { verwerfenFragen = true } else { zumachen() }",
                              "Sitzplan · Abbrechen")
        #expect(blatt.ranges(of: "verwerfenFragen = true").count == 1, "die Frage stellt nur „Abbrechen“")
        #expect(blatt.ranges(of: "Button(\"Verwerfen\", role: .destructive) { nachDemAlert { zumachen() } }").count == 1)
        // 3 „Sitzplan entfernen“: schließt erst nach der bestätigten Rückfrage.
        try Self.abschlussVor(blatt, "private func entfernen() {",
                              "speicher.sitzplanEntfernen(klasse: klasse.id, ort: .sitzplan) { "
                              + "speicher.sitzplanDialogSchliessen() schliessen() }", "Sitzplan · Sitzplan entfernen")
        // 4 „Verschlüsselung einrichten …“ im Hinweis über der Fläche.
        try Self.abschlussVor(blatt, "Button(\"Verschlüsselung einrichten …\") {", "speicher.sitzplanDialogSchliessen()",
                              "Sitzplan · Verschlüsselung einrichten …")
        // Von außen schließt das Beenden alle Blätter. Vorher gilt, was im Editor getippt ist (A105-01, E2126).
        let speicher = try Self.quelle("Speicher/Planungsspeicher.swift")
        #expect(speicher.contains("if vorhabenDialog != nil || offenerDialog == .sitzplan { Schreibende.abschliessen() }"))
        let fragt = try #require(speicher.range(of: "if entwurfsblattBeimBeendenFragen(dann:"), "das Beenden fragt den Editor")
        let zu = try #require(speicher.range(of: "alleDialogeSchliessen() beimBeendenSichern()"), "das Beenden schließt alles")
        #expect(fragt.lowerBound < zu.lowerBound, "erst fragen und abschließen, dann schließen")
    }

    @Test("Sitzplan: Was ein Feld nach dem Schließen übergibt, ändert Entwurf und Verlauf nicht (H2, E2199)")
    func sitzplanNurDerAngemeldeteEditorAendert() throws {
        // Die Sicherung an der Wurzel: Ein Feld, das seinen Editor überlebt, übergibt in einen Editor ohne Kennung. Der
        // Speicher vergibt sie beim Anmelden und nimmt sie bei jedem Schließen zurück, gleich auf welchem Weg (`didSet` von
        // `offenerDialog`). Gemessen am Fenster als SP9.
        let blatt = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        #expect(blatt.contains("private func entwurfAendern(_ neu: Sitzplan, _ handgriff: Sitzplanhandgriff) { "
                               + "guard let anmeldung, speicher.sitzplanblattKennung == anmeldung else { speicher.uebergabeAbgewiesen() return }"),
                "die Kennung zuerst, vor Entwurf und Verlauf")
        #expect(blatt.contains("anmeldung = speicher.sitzplanblattUebernimmt(veraendert: { veraendert }) { zurueck in"),
                "der Editor merkt sich die Kennung seiner Anmeldung")
        // Der Entwurf wird an drei Stellen geschrieben: `onChange`, `entwurfMelden`, `laden`. Ein Feld erreicht nur die zweite,
        // hinter der Kennung.
        #expect(blatt.ranges(of: "speicher.sitzplanverlauf.anmelden(").count == 1
                && blatt.ranges(of: "speicher.sitzplanEntwurf = ").count == 3, "Verlauf und Entwurf nur an den bekannten Stellen")
        // Eine zweite Anmeldung, die ihre Kennung verwirft, nähme dem Editor jede Änderung (der Bau warnte nicht).
        #expect(blatt.ranges(of: " anmeldung = ").count == 1 && blatt.ranges(of: "sitzplanblattUebernimmt(").count == 1,
                "genau eine Anmeldung, und sie merkt sich die Kennung")
        let speicher = try Self.quelle("Speicher/Planungsspeicher.swift")
        #expect(speicher.contains("let kennung = UUID() sitzplanblattKennung = kennung"), "je Anmeldung eine neue Kennung")
        #expect(speicher.contains("func sitzplanblattGibtAb() { sitzplanblattKennung = nil"), "beim Abgeben fällt sie")
        #expect(speicher.contains("if oldValue == .sitzplan, offenerDialog != .sitzplan { sitzplanblattGibtAb() }"),
                "abgegeben wird bei jedem Schließen")
    }

    @Test("Lernende: Was ein Feld nach dem Schließen übergibt, meldet keinen Schritt im Verlauf an (N107-07, E2200)")
    func lernendeNurDasAngemeldeteBlattAendert() throws {
        // Wie im Sitzplan-Editor: Schließt der Speicher das Blatt von außen, übergibt ein getipptes Feld erst, wenn SwiftUI
        // das alte Blatt abbaut. Dann steht schon das nächste. Gemessen als LE6a (zuerst rot: ein Schritt „Maßnahme ändern“
        // im Verlauf des nächsten Blatts). Der Entwurf ändert sich im Blatt nur an einer Stelle, und die prüft die Kennung.
        let blatt = try Self.quelle("Oberflaeche/Dialoge/LernendenDialog.swift")
        #expect(blatt.contains("private func entwurfAendern(_ name: String, kennung: String? = nil, _ neu: Lernendenbestand) { "
                               + "guard let anmeldung, speicher.lernendenblattKennung == anmeldung else { speicher.uebergabeAbgewiesen() return }"),
                "die Kennung zuerst, vor Entwurf und Verlauf")
        #expect(blatt.contains("anmeldung = speicher.lernendenblattUebernimmt({ zurueck in stand(zurueck) }, griff: "
                               + "Lernendenblattgriff("), "das Blatt merkt sich die Kennung seiner Anmeldung")
        #expect(blatt.ranges(of: "speicher.lernendenverlauf.anmelden(").count == 1, "der Verlauf nur an der einen Stelle")
        #expect(blatt.ranges(of: " anmeldung = ").count == 1 && blatt.ranges(of: "lernendenblattUebernimmt(").count == 1,
                "genau eine Anmeldung, und sie merkt sich die Kennung")
        // Das Netz im Blatt meldet nur ab, wenn kein Blatt derselben Art steht. Sonst nähme ein verspätetes `onDisappear` des
        // alten Blatts dem neuen die Kennung, und das neue bliebe ohne Wirkung (M107-07). Ebenso im Sitzplan-Editor.
        #expect(blatt.contains(".onDisappear { if speicher.offenerDialog != .lernende { speicher.lernendenblattGibtAb() } }"))
        let editor = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        #expect(editor.contains(".onDisappear { if speicher.offenerDialog != .sitzplan { speicher.sitzplanblattGibtAb() } }"))
        let speicher = try Self.quelle("Speicher/Planungsspeicher.swift")
        #expect(speicher.contains("let kennung = UUID() lernendenblattKennung = kennung"), "je Anmeldung eine neue Kennung")
        #expect(speicher.contains("func lernendenblattGibtAb() { lernendenblattKennung = nil"), "beim Abgeben fällt sie")
        #expect(speicher.contains("if oldValue == .lernende, offenerDialog != .lernende { lernendenblattGibtAb() }"),
                "abgegeben wird bei jedem Schließen")
        // Die Kennungen setzt nur der Speicher, und nur beim Anmelden und Abgeben (`private(set)`): Die Frage beim Beenden
        // nimmt den Griff, die Kennung bleibt (M107-07).
        #expect(speicher.ranges(of: "lernendenblattKennung = ").count == 2
                && speicher.ranges(of: "sitzplanblattKennung = ").count == 2, "je Kennung genau zwei Schreibstellen")
        // Der Zähler für den Prüfstand: je Blatt eine Zählzeile, im abweisenden Zweig (M107-01, E2201).
        #expect(speicher.ranges(of: "abgewieseneUebergaben += 1").count == 1, "eine Stelle zählt")
        // Nicht beobachtet: Ein Zählen mitten in einer Sichtaktualisierung löst nichts aus (K107-03).
        #expect(speicher.contains("@ObservationIgnored private(set) var abgewieseneUebergaben = 0"))
        #expect(blatt.ranges(of: "speicher.uebergabeAbgewiesen()").count == 1
                && editor.ranges(of: "speicher.uebergabeAbgewiesen()").count == 1, "je Blatt eine Zählzeile")
        // Über alle Quellen: Riefe eine dritte Stelle den Zähler, hielten SP9, LE6a und LE6b eine Übergabe für abgewiesen,
        // die keine Kennung gesehen hat.
        let wurzel = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung")
        let dateien = try #require(FileManager.default.enumerator(at: wurzel, includingPropertiesForKeys: nil))
        var aufrufe = 0
        var gelesen = 0
        for case let datei as URL in dateien where datei.pathExtension == "swift" {
            let text = try String(contentsOf: datei, encoding: .utf8)
            gelesen += 1
            aufrufe += HuelltabellePruefungen.code(text).ranges(of: "uebergabeAbgewiesen()").count
        }
        #expect(gelesen > 100, "die Quellen gefunden (\(gelesen) Dateien)")
        #expect(aufrufe == 3, "die Erklärung im Speicher und zwei Aufrufe, gefunden \(aufrufe)")
    }

    @Test("Lernende: „Archivierte zeigen“ schließt ab, ehe die Zeile einer archivierten Person geht (H3, E2196)")
    func archivierteZeigenSchliesstAb() throws {
        // Am Fenster nicht gemessen: Der Schalter ist für den Prüfstand weder Knopf noch Rahmen. Derselbe Mechanismus wie
        // bei „Für diese Person entfernen“ (LE4, LE5).
        let blatt = try Self.quelle("Oberflaeche/Dialoge/LernendenDialog.swift")
        try Self.abschlussVor(blatt, "private func archivierteZeigenSetzen(_ an: Bool) {", "let verdeckt",
                              "Lernende · Archivierte zeigen")
        #expect(!blatt.contains("isOn: $archivierteZeigen"), "kein Schalter am Abschluss vorbei")
    }

    @Test("Lernende: Die Umschalter „Zeigen“ und „Teil“ schließen ab, ehe sie die Leiste abbauen (F106-02, E2189)")
    func umschalterSchliessenAb() throws {
        let blatt = try Self.quelle("Oberflaeche/Dialoge/LernendenDialog.swift")
        try Self.abschlussVor(blatt, "Picker(\"Zeigen\", selection: Binding(get: { ansicht }, set: { neu in", "ansicht = neu",
                              "Lernende · Zeigen")
        try Self.abschlussVor(blatt, "Picker(\"Teil\", selection: Binding(get: { teil }, set: { neu in", "teil = neu",
                              "Lernende · Teil")
        #expect(!blatt.contains("selection: $ansicht") && !blatt.contains("selection: $teil"), "kein Umschalter am Abschluss vorbei")
    }

    @Test("Lernende: „Für diese Person entfernen“ schließt ab, ehe die Zeile geht (F106-02, E2189)")
    func personEntfernenSchliesstAb() throws {
        let listen = try Self.quelle("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        try Self.abschlussVor(listen, "Button(\"Für diese Person entfernen\") {", "bezug.handgriff(Schrittname.betroffeneAendern",
                              "Maßnahme und Vereinbarung · Für diese Person entfernen", zahl: 2)
    }

    @Test("Prüfstand: Ein von außen geschlossenes Blatt nennt im Protokoll, woran der Fall scheiterte, und Grün folgt daraus (K107-01, E2202; B107-03 bis B107-05, E2205)")
    func ausgangVonAussen() throws {
        #expect(Eingabemessung.ausgangVonAussen(bereit: true, abgewiesen: 1, unberuehrt: true).isEmpty,
                "abgewiesen und unberührt: ohne Zusatz, nur das ist grün")
        #expect(Eingabemessung.ausgangVonAussen(bereit: false, abgewiesen: 1, unberuehrt: true)
                == " (nicht hergestellt: so misst der Fall nichts)")
        #expect(Eingabemessung.ausgangVonAussen(bereit: false, abgewiesen: 0, unberuehrt: true)
                == " (nicht hergestellt: so misst der Fall nichts)", "die achte Kombination (C107-02)")
        // Nicht hergestellt und trotzdem ein fremder Schritt oder Entwurf: Der Zusatz nennt beides (B107-04).
        #expect(Eingabemessung.ausgangVonAussen(bereit: false, abgewiesen: 0, unberuehrt: false)
                == " (nicht hergestellt, und doch geändert)")
        #expect(Eingabemessung.ausgangVonAussen(bereit: false, abgewiesen: 2, unberuehrt: false)
                == " (nicht hergestellt, und doch geändert)")
        #expect(Eingabemessung.ausgangVonAussen(bereit: true, abgewiesen: 0, unberuehrt: true)
                == " (nicht hergestellt: keine Übergabe kam an, so misst der Fall nichts)")
        // Der Ausgang der Gegenprobe ohne Kennung (G1337): ein fremder Schritt, und nichts wurde abgewiesen.
        #expect(Eingabemessung.ausgangVonAussen(bereit: true, abgewiesen: 0, unberuehrt: false)
                == " (übergeben und nicht abgewiesen)")
        #expect(Eingabemessung.ausgangVonAussen(bereit: true, abgewiesen: 2, unberuehrt: false)
                == " (abgewiesen, und doch geändert)")
        // SP9 und LE6 nennen den Ausgang über dieselbe Funktion; LE6 verlangt, dass vorher nichts vorgemerkt ist (K107-02).
        let lauf = try Self.quelle("App/Eingabemessung.swift")
        #expect(lauf.ranges(of: "Eingabemessung.ausgangVonAussen(bereit: bereit, abgewiesen: abgewiesen").count == 2,
                "SP9 und LE6a/LE6b")
        #expect(lauf.contains("let bereit = getippt && vor == 0 && mitFeld == 1 && ueberlebt == 1 && angemeldet"),
                "LE6: nichts vorgemerkt vor dem Fall")
        // SP9 ebenso (B107-03): Sonst höbe ein übrig gebliebenes Feld den Zähler, und das eigene hätte nichts übergeben.
        #expect(lauf.contains("let bereit = vorSP9 == 0 && mitFeld == 1 && ueberlebt == 1 && angemeldet && nachAbschluss == 0"),
                "SP9: nichts vorgemerkt vor dem Fall")
        // Grün ist genau der Ausgang ohne Zusatz, in beiden Fällen und nirgends eigens gerechnet (B107-05).
        #expect(lauf.ranges(of: "let gruen = ausgang.isEmpty").count == 2, "SP9 und LE6a/LE6b: Grün folgt aus dem Zusatz")
        #expect(!lauf.contains("let gruen = bereit &&") && !lauf.contains("let gruen = geschlossen && bereit"),
                "keine eigene Rechnung für Grün")
        // Steht das Blatt noch, ist nichts gemessen und nichts geändert (C107-01).
        #expect(lauf.contains("unberuehrt: !geschlossen || unberuehrt)") && lauf.contains("unberuehrt: !geschlossen || sauber)"),
                "„und doch geändert“ nur, wo das Blatt zu ist")
    }
}

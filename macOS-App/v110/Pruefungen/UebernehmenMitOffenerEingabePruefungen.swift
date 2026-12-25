// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// ── F105-01 (seit 2.9.10, E2149, E2158): Was noch im Feld getippt steht, gilt vor jedem Knopf, der übernimmt ──
// Ein Druck ohne Maus — Sprachsteuerung oder eine andere Bedienungshilfe — lässt dem Feld die Schreibmarke; nur ein Klick
// nimmt sie ihm (`Schreibende`). Darum ruft jede Handlung, die ein Blatt übernimmt oder etwas anlegt, zuerst
// `Schreibende.abschliessen()`, ehe sie den Zustand liest. Gemessen am Fenster in `--uebergangstest eingabemessung`, hier die
// Verdrahtung am Quelltext — ohne Kommentare (R106-05) und mit zusammengezogenem Leerraum, damit sie nicht an der
// Einrückung hängt.

@Suite("F105-01: Eine Eingabe im Feld gilt beim Übernehmen, auch ohne Maus")
struct UebernehmenMitOffenerEingabePruefungen {

    private static func quelle(_ pfad: String) throws -> String {
        let datei = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/" + pfad)
        return HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let abschluss = "Schreibende.abschliessen()"

    /// Ab `anfang`: Steht der Abschluss vor `gelesen`, dem ersten Zugriff der Handlung auf den Zustand? `anfang` muss genau
    /// einmal vorkommen — sonst prüfte die Zeile eine andere Stelle.
    private static func abschlussVor(_ text: String, _ anfang: String, _ gelesen: String, _ name: String) throws {
        let stellen = text.ranges(of: anfang)
        #expect(stellen.count == 1, "\(name): „\(anfang)“ \(stellen.count)×")
        let a = try #require(stellen.first, "\(name): Handlung gefunden")
        let lesen = try #require(text.range(of: gelesen, range: a.upperBound..<text.endIndex), "\(name): „\(gelesen)“ gefunden")
        let dazwischen = text[a.upperBound..<lesen.lowerBound]
        #expect(dazwischen.contains(abschluss), "\(name): \(abschluss) vor „\(gelesen)“")
    }

    @Test("Jeder Knopf, der ein Blatt übernimmt oder etwas anlegt, schließt zuerst ab (F105-01, E2158)")
    func jederKnopfSchliesstAb() throws {
        let vorhaben = try Self.quelle("Oberflaeche/Dialoge/VorhabenDialog.swift")
        try Self.abschlussVor(vorhaben, "private func uebernehmen() {", "entwurf.reiterDesGrundes", "Vorhaben · Übernehmen")
        let lernende = try Self.quelle("Oberflaeche/Dialoge/LernendenDialog.swift")
        try Self.abschlussVor(lernende, "private func uebernehmen() {", "ausstehendeUebernehmen()", "Lernende · Übernehmen")
        let anliegen = try Self.quelle("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        try Self.abschlussVor(anliegen, "Button(vorlage.anliegen == nil ? \"Anlegen\" : \"Übernehmen\") {", "if fertig(",
                              "Bogen · Anlegen")
        try Self.abschlussVor(anliegen, "private func anlegenUndSchliessen() {", "anlegen(titel, an, mitFrist, frist)",
                              "Neue Mitteilung · Anlegen")
        try Self.abschlussVor(anliegen, "Button(\"Fertig\") {", "Self.werte(", "Einstellungen der Mitteilung · Fertig")
        let sitzplan = try Self.quelle("Oberflaeche/Dialoge/SitzplanDialog.swift")
        try Self.abschlussVor(sitzplan, "private func uebernehmen() {", "planUebernehmen(plan)", "Sitzplan · Übernehmen")
        try Self.abschlussVor(sitzplan, "Button(\"Verschlüsselung einrichten …\") {", "planUebernehmen(plan)",
                              "Sitzplan · Verschlüsselung einrichten …")
        let einstellungen = try Self.quelle("Oberflaeche/Dialoge/WeitereDialoge.swift")
        try Self.abschlussVor(einstellungen, "Button(\"Übernehmen\", action: speicher.blattknopf {",
                              "speicher.einstellungenUebernehmen(", "Einstellungen · Übernehmen")
        let neuePlanung = try Self.quelle("Oberflaeche/Dialoge/NeuePlanungDialog.swift")
        try Self.abschlussVor(neuePlanung, "private func anlegen() {", "let ergebnis = pruefung", "Neue Planung · Planung anlegen")
        for (datei, name) in [("FerienDialog.swift", "Ferien · Fertig"), ("PruefungsDialog.swift", "Prüfungen · Fertig"),
                              ("KlassenDialog.swift", "⌘K · Fertig")] {
            let text = try Self.quelle("Oberflaeche/Dialoge/" + datei)
            // Mit Leerzeichen davor: „schliessen()“ steckt auch in „abschliessen()“.
            try Self.abschlussVor(text, "private func fertig() {", " schliessen()", name)
        }
    }

    @Test("B12: „Stunde hinzufügen“ und „Letzte Stunde entfernen“ schließen zuerst ab, die Uhrzeiten sind bei `Schreibende` angemeldet")
    func stundenplanSchliesstAb() throws {
        let text = try Self.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        try Self.abschlussVor(text, "HStack(spacing: 8) { Button {", "speicher.rasterstundeHinzufuegen()", "Stunde hinzufügen")
        try Self.abschlussVor(text, "speicher.rasterstundeHinzufuegen()", "speicher.letzteRasterstundeEntfernen()",
                              "Letzte Stunde entfernen")
        try Self.abschlussVor(text, "HStack(spacing: 8) { Button(action: speicher.blattknopf {", "speicher.neuenPlanOeffnen()", "Neuer Plan …")
        try Self.abschlussVor(text, "speicher.neuenPlanOeffnen()", "speicher.planLoeschen(stelle)", "Plan löschen")
        try Self.abschlussVor(text, "private func anlegen() {", "speicher.planAnlegen(ab: ab)", "Neuer Plan · Anlegen")
        #expect(text.contains(".offeneEingabe(schreibmarke && text != zeit.text) { uebernehmen() }"), "Beginn und Ende der Stunden")
    }

    @Test("F109-05: Eintragen, Entfernen und „Bearbeiten …“ im Stundenplan schließen zuerst ab, eine getippte Uhrzeit gilt")
    func eintraegeSchliessenAb() throws {
        let text = try Self.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        try Self.abschlussVor(text, "Button(klasse.beschriftung) {", "speicher.unterrichtsstundeEintragen(", "Eintragen")
        try Self.abschlussVor(text, "entfernen\", role: .destructive) {", "speicher.unterrichtsstundeEntfernen(", "Entfernen")
        try Self.abschlussVor(text, "private func bearbeiten() {", "speicher.unterrichtsstundeFuer = ", "Bearbeiten …")
    }

    @Test("Bogen „Termin“ prüft nach dem Abschluss neu, ob er bereit ist (R106-03, E2169)")
    func bogenPrueftNachDemAbschluss() throws {
        // Am Fenster misst es die Eingabemessung („Termin ändern“, RR106-04); hier die Reihenfolge.
        let anliegen = try Self.quelle("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        let knopf = "Button(vorlage.anliegen == nil ? \"Anlegen\" : \"Übernehmen\") {"
        #expect(anliegen.contains(knopf + " " + Self.abschluss + " guard bereit else { return } if fertig("))
    }

    @Test("„Neue Planung“: Titel und erster Schultag folgen dem Start im selben Aufruf (R106-02, E2169)")
    func startZiehtImSelbenAufrufNach() throws {
        let text = try Self.quelle("Oberflaeche/Dialoge/NeuePlanungDialog.swift")
        #expect(text.ranges(of: "set: { startSetzen($0.montagDerWoche) }").count == 1, "Das Startfeld setzt über startSetzen")
        #expect(text.contains("private func startSetzen(_ neu: Tag) { let alt = start start = neu nachziehen(von: alt, auf: neu) }"))
        #expect(text.contains(".onChange(of: start) { alt, neu in nachziehen(von: alt, auf: neu) }"))
        // Auch der Rumpf (RR106-07): Fiele eine der beiden Zeilen weg, folgte Titel oder erster Schultag nicht mehr.
        #expect(text.contains("private func nachziehen(von alt: Tag, auf neu: Tag) { "
                              + "if titel == vorschlagstitel(alt) { titel = vorschlagstitel(neu) } "
                              + "if ersterSchultag == alt { ersterSchultag = neu } }"))
    }

    @Test("⎋ wirkt in „Ferien“, „Prüfungen“ und ⌘K wie „Fertig“ (E2172, R106-01)")
    func escWieFertig() throws {
        // Gemessen am Fenster für Ferien und ⌘K (Eingabemessung, R106-01); „Prüfungen“ nur hier.
        for (datei, knopf) in [("FerienDialog.swift", "Button(\"Fertig\", action: fertig)"),
                               ("PruefungsDialog.swift", "Button(\"Fertig\", action: fertig)"),
                               ("KlassenDialog.swift", "Button(\"Fertig\", action: speicher.blattknopf(fertig))")] {
            let text = try Self.quelle("Oberflaeche/Dialoge/" + datei)
            #expect(text.ranges(of: "beimSchliessen: fertig").count == 1, "\(datei): ⎋ ruft „fertig“")
            #expect(text.ranges(of: knopf).count == 1, "\(datei): „Fertig“ ruft dieselbe Handlung")
        }
    }

    @Test("Auch „Anlegen“ bei Maßnahme und Vereinbarung im Blatt schließt ab, ehe es Frist oder Ablauf liest (F105-01, E2158)")
    func anlegenImBlattSchliesstAb() throws {
        let anliegen = try Self.quelle("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        for (art, gelesen) in [("massnahme", "neueFrist.iso"), ("vereinbarung", "neuerAblauf.iso")] {
            let aufruf = try #require(anliegen.range(of: "bezug.anlegen(.\(art), neuerTitel,"), "\(art): Anlegen gefunden")
            let funktion = try #require(anliegen.range(of: "private func anlegen() {", options: .backwards,
                                                       range: anliegen.startIndex..<aufruf.lowerBound), "\(art): Funktion")
            let davor = anliegen[funktion.upperBound..<aufruf.lowerBound]
            #expect(davor.contains(Self.abschluss), "\(art): \(Self.abschluss) vor dem Lesen von \(gelesen)")
        }
    }

    @Test("Der Fachname in ⌘K ist bei `Schreibende` angemeldet, solange getippt ist; die Wochenzahl übergibt schon beim Tippen (F105-01, E2158)")
    func fachnameAngemeldetWochenzahlSofort() throws {
        let klassen = try Self.quelle("Oberflaeche/Dialoge/KlassenDialog.swift")
        let fachname = try #require(klassen.range(of: "private struct Fachname: View {"), "Fachname gefunden")
        #expect(klassen[fachname.upperBound...].contains(".offeneEingabe(text != fach) { umbenennen() }"), "Fachname angemeldet")
        // Ein Feld mit Zahlformat übergibt jede lesbare Zahl, während getippt wird — „ohne Maus“ gilt dort ohne Anmeldung
        // (gemessen in `eingabemessung`). Bekäme das Feld einen eigenen Puffer, müsste es sich anmelden wie das Datumsfeld.
        let neuePlanung = try Self.quelle("Oberflaeche/Dialoge/NeuePlanungDialog.swift")
        let feld = try #require(neuePlanung.range(of: "struct Wochenzahlfeld: View {"), "Wochenzahlfeld gefunden")
        let rumpf = neuePlanung[feld.upperBound...]
        #expect(rumpf.contains("TextField(\"Wochen\", value: Binding("), "die Wochenzahl ohne eigenen Puffer")
    }
}

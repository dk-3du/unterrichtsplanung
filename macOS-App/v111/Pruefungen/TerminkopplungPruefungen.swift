// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Termin ↔ Vorhaben am Speicher (v80, AP13c-1, E293) ───────────────────
// „Übernehmen“ des Blatts legt das Vorhaben an und zieht es nach; jede
// Änderung der Planung zieht den Termin nach — Widerrufen und Wiederholen
// eingeschlossen; gelöscht gehen immer beide; das Öffnen gleicht ab.

@Suite("Termin ↔ Vorhaben am Speicher: Übernehmen, Nachführen, Widerrufen, Löschen, Abgleich beim Öffnen")
@MainActor
struct TerminkopplungPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private let passphrase = "Ein Satz, den man behält"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "terminkopplung-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    /// Ein eingeschalteter Speicher: 6a, Klassenleitung · 6a und Weiteres über zehn
    /// Wochen ab 3. August 2026; in der Jahresdatei Anna und Ben in der Lerngruppe
    /// „6a“, verknüpft mit „6a · Biologie“ und „Klassenleitung · 6a“ (E686), und ein
    /// Termin für Anna — mit Wunsch übernommen.
    private func speicher(_ ablage: URL) async throws -> (Planungsspeicher, termin: String, vorhaben: String) {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        var p = Planung.leer(titel: "Schuljahr 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                             basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        var leitung = Klasse.sonderzeile(.klassenleitung)
        leitung.id = "k-kl"
        leitung.fach = "6a"
        var weiteres = Klasse.sonderzeile(.weiteres)
        weiteres.id = "k-we"
        p.klassen += [leitung, weiteres]
        // Gefärbt wie jede neue Zeile in der App (`sonderzeileHinzufuegen`): Von Hand ohne Farbe angehängt, las sich das
        // Archiv beim Schuljahreswechsel anders — das Artefakt hinter EB-1 (E1383).
        p.farbenVervollstaendigen()
        s.planung = p
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: passphrase))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        let a = try #require(s.lernendenEntwurfBeginnen())
        let s0 = a.erstellt
        let (b, gruppe) = try #require(a.mitNeuerGruppe(name: "6a", art: .klasse, jetzt: s0))
        let c = b.mitPersonen(Namenszeilen.lesen("Abel, Anna\nBauer, Ben").namen, inGruppe: gruppe, jetzt: s0).bestand
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: p.klassen[0].id), jetzt: s0)
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: "k-kl"), jetzt: s0)
        let anna = try #require(c.lernende.first).id
        #expect(Terminabgleich.vorbelegteZeile(fuer: anna, planung: try #require(s.planung), bestand: c) == "k-kl")
        let (d, termin) = try #require(c.mitNeuemAnliegen(.termin, titel: "Elterngespräch", lerngruppe: "", betroffene: [anna],
                                                          datum: "2026-08-20", frist: "", uhrzeit: "07:45", jetzt: s0))
        #expect(s.lernendenUebernehmen(d.mitTerminwunsch(termin, zeile: "k-kl")) == nil)
        let vorhaben = try #require(s.planung?.eintraege.first { $0.termin == termin }).id
        return (s, termin, vorhaben)
    }

    private func termin(_ s: Planungsspeicher, _ id: String) -> Anliegen? {
        s.lernende.bestand?.anliegen.first { $0.id == id }
    }

    private func vorhaben(_ s: Planungsspeicher, _ id: String) -> Vorhaben? {
        s.planung?.eintraege.first { $0.id == id }
    }

    @Test("„Übernehmen“ mit Wunsch: ein Schritt „Termine übernehmen“; ⌘Z nimmt Vorhaben und Termin, ⇧⌘Z bringt beide")
    func uebernehmenUndWiderrufen() async throws {
        let ablage = try ordner("uebernehmen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let vh = try #require(vorhaben(s, v))
        #expect(vh.klasseId == "k-kl" && vh.woche == 2 && vh.datum == Tag(iso: "2026-08-20") && vh.terminzeit == "07:45")
        #expect(termin(s, t)?.vorhaben == v && termin(s, t)?.planung == s.planung?.erstellt)
        #expect(s.verlauf.naechsterName == Schrittname.termineUebernehmen)
        let frisch = Lernendendienst(ablage: Ablage(ordner: ablage))
        _ = frisch.oeffnen(mit: try #require(s.tresor), stempel: "probe")
        #expect(frisch.bestand?.anliegen.first { $0.id == t }?.vorhaben == v, "so in der Datei")

        s.widerrufen()
        #expect(vorhaben(s, v) == nil && termin(s, t) == nil, "immer beide")
        s.wiederholen()
        #expect(vorhaben(s, v)?.termin == t && termin(s, t)?.uhrzeit == "07:45", "beide zurück")
    }

    @Test("Verschieben, Haken und Titel in der Planung ziehen den Termin sofort nach — auch beim Widerrufen")
    func planungZiehtNach() async throws {
        let ablage = try ordner("nachziehen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.vorhabenVerschieben(v, klasse: "k-we", woche: 3)
        #expect(vorhaben(s, v)?.datum == Tag(iso: "2026-08-27") && termin(s, t)?.datum == "2026-08-27",
                "der Wochentag bleibt, der Termin folgt")
        s.erledigtUmschalten(v)
        let anna = try #require(termin(s, t)?.betroffene.first)
        #expect(s.lernende.verzeichnis?.stand(t, anna) == .erledigt, "der Haken setzt „stattgefunden“")
        s.aendern(Schrittname.titelAendern, kennung: v) { p in
            if let i = p.eintraege.firstIndex(where: { $0.id == v }) { p.eintraege[i].titel = "Gespräch" }
        }
        #expect(termin(s, t)?.titel == "Gespräch")
        s.widerrufen()
        s.widerrufen()
        s.widerrufen()
        #expect(termin(s, t)?.datum == "2026-08-20" && termin(s, t)?.titel == "Elterngespräch")
        #expect(s.lernende.verzeichnis?.stand(t, anna) == .offen)
    }

    @Test("Im Blatt geändert: Beim „Übernehmen“ zieht das Vorhaben nach; im Blatt gelöscht: Das Vorhaben geht mit")
    func blattZiehtNach() async throws {
        let ablage = try ordner("blatt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let bestand = try #require(s.lernende.bestand)
        let geaendert = bestand.mitAnliegen(t, titel: "Gespräch", datum: "2026-09-08", frist: "", notiz: "", uhrzeit: "09:30",
                                            jetzt: bestand.geaendert)
        #expect(s.lernendenUebernehmen(geaendert) == nil)
        let vh = try #require(vorhaben(s, v))
        #expect(vh.woche == 5 && vh.datum == Tag(iso: "2026-09-08") && vh.terminzeit == "09:30" && vh.titel == "Gespräch")

        #expect(s.lernendenUebernehmen(try #require(s.lernende.bestand).ohneAnliegen(t).bestand) == nil)
        #expect(vorhaben(s, v) == nil, "immer beide")
        s.widerrufen()
        #expect(vorhaben(s, v) != nil && termin(s, t)?.titel == "Gespräch", "⌘Z bringt beide")
    }

    @Test("Mehrere Vorhaben löschen: Die Rückfrage nennt die Termine, die mitgehen — ohne Termin nicht (F-21.5, E1347)")
    func mehrereLoeschen() async throws {
        let ablage = try ordner("mehrere")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let k = try #require(s.planung?.klassen[0].id)
        s.aendern(Schrittname.vorhabenHinzufuegen) {
            $0.eintraege.append(Vorhaben(id: "ohne-termin-1", klasseId: k, woche: 1, titel: "Zellen", text: "",
                                         erledigt: false, materialien: [], links: []))
            $0.eintraege.append(Vorhaben(id: "ohne-termin-2", klasseId: k, woche: 2, titel: "Organe", text: "",
                                         erledigt: false, materialien: [], links: []))
        }

        s.auswahl = ["ohne-termin-1", "ohne-termin-2"]
        s.auswahlLoeschen()
        let ohne = try #require(s.rueckfrage)
        #expect(!ohne.text.contains("Lernendenverwaltung"), Comment(rawValue: ohne.text))
        s.rueckfrageBeantworten(false)

        s.auswahl = [v, "ohne-termin-1"]
        s.auswahlLoeschen()
        let mit = try #require(s.rueckfrage)
        #expect(mit.text == "2 Vorhaben endgültig entfernen?\n\nMit ihnen wird auch ein Termin in der Lernendenverwaltung "
                + "gelöscht.\n\nVerknüpfte Dateien bleiben unangetastet auf der Festplatte.", Comment(rawValue: mit.text))
        // Beide Fassungen aus E1347 (Z-BK1-03); ohne Termin kein Satz.
        #expect(Planungsspeicher.termineSatz(0) == "")
        #expect(Planungsspeicher.termineSatz(1)
                == "\n\nMit ihnen wird auch ein Termin in der Lernendenverwaltung gelöscht.")
        #expect(Planungsspeicher.termineSatz(2)
                == "\n\nMit ihnen werden auch 2 Termine in der Lernendenverwaltung gelöscht.")
        s.rueckfrageBeantworten(true)
        #expect(vorhaben(s, v) == nil && termin(s, t) == nil, "der Termin geht mit")
    }

    @Test("Vorhaben löschen: Die Rückfrage nennt den Termin, und er geht mit")
    func vorhabenLoeschen() async throws {
        let ablage = try ordner("loeschen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.vorhabenOeffnen(id: v)  // Aus dem Blatt, an dem die Frage hängt (E418).
        s.vorhabenLoeschen(v)
        let frage = try #require(s.rueckfrage)
        #expect(frage.text.contains("Mit dem Vorhaben wird auch sein Termin in der Lernendenverwaltung gelöscht."),
                Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(true)
        #expect(vorhaben(s, v) == nil && termin(s, t) == nil)

        // Am offenen Blatt „Lernende“: Gäbe es den Termin, stünde die Frage (Z-AU5-05).
        s.offenerDialog = .lernende
        try #require(s.ortAngezeigt(.lernende), "eine Frage am Blatt wäre zu sehen")
        s.anliegenLoeschenFragen(t, in: try #require(s.lernende.bestand)) { _ in }
        #expect(s.rueckfrage == nil && s.wartendeRueckfragen.isEmpty, "den Termin gibt es nicht mehr")
    }

    @Test("F-03: Wechselt der Schauplatz, ist die Ablage der Termine leer — mit dem Widerrufen geht, wofür sie da war")
    func wechselLeertAblage() async throws {
        let ablage = try ordner("f03")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.vorhabenOeffnen(id: v)
        s.vorhabenLoeschen(v)
        s.rueckfrageBeantworten(true)
        #expect(vorhaben(s, v) == nil && termin(s, t) == nil)
        try #require(s.terminablage[t] != nil && s.verlauf.kannZurueck, "gemerkt für ⌘Z")

        // Ein Wechsel des Schauplatzes (Laden, Import, Entsperren, ein Stand vom iPad): Verlauf und Ablage sind leer —
        // bis 2.9.2 blieben Termine gelöschter Vorhaben samt Rückläufen bis zum Beenden im Arbeitsspeicher (F-03).
        let offen = s.planung
        s.planung = offen
        #expect(!s.verlauf.kannZurueck)
        #expect(s.terminablage.isEmpty, "\(s.terminablage.keys.sorted())")
    }

    @Test("F-03: Auch der Schuljahreswechsel leert die Ablage der Termine — er wechselt über schauplatzGewechselt (Z-BK4c-01)")
    func jahreswechselLeertAblage() async throws {
        let ablage = try ordner("f03j")
        defer { try? FileManager.default.removeItem(at: ablage) }
        // Mit Zeile „Klassenleitung“ über den Weg der App, die Gruppe an sie gebunden, der Termin an ihr (E1383: EB-1 war
        // ein Artefakt einer Zeile ohne Farbe).
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Schuljahr 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        let leitung = try klassenleitungAnlegen(s)
        let p = try #require(s.planung)
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: passphrase))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        let a = try #require(s.lernendenEntwurfBeginnen())
        let s0 = a.erstellt
        let (b, gruppe) = try #require(a.mitNeuerGruppe(name: "6a", art: .klasse, jetzt: s0))
        let c = b.mitPersonen(Namenszeilen.lesen("Abel, Anna\nBauer, Ben").namen, inGruppe: gruppe, jetzt: s0).bestand
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: p.klassen[0].id), jetzt: s0)
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: leitung), jetzt: s0)
        let anna = try #require(c.lernende.first).id
        let (d, t) = try #require(c.mitNeuemAnliegen(.termin, titel: "Elterngespräch", lerngruppe: "", betroffene: [anna],
                                                     datum: "2026-08-20", frist: "", uhrzeit: "07:45", jetzt: s0))
        #expect(s.lernendenUebernehmen(d.mitTerminwunsch(t, zeile: leitung)) == nil)
        let v = try #require(s.planung?.eintraege.first { $0.termin == t }).id
        s.vorhabenOeffnen(id: v)
        s.vorhabenLoeschen(v)
        s.rueckfrageBeantworten(true)
        try #require(s.terminablage[t] != nil, "gemerkt für ⌘Z")
        s.offenerDialog = nil
        let alt = try #require(s.planung)
        s.neuePlanung(titel: "Schuljahr 2027/28", start: try #require(Tag(iso: "2027-08-02")), wochen: 4, basis: "",
                      klassen: [], ersterSchultag: nil,
                      uebernahme: [Planung.Uebernahmewunsch(klasse: alt.klassen[0], mitVorhaben: false)], ohneMitglieder: [])
        try #require(s.planung?.erstellt != alt.erstellt, Comment(rawValue: "das neue Schuljahr ist offen — Rückfrage: "
            + (s.rueckfrage?.text ?? "keine") + "; Meldung: " + (s.meldungen.last?.text ?? "keine")))
        #expect(!s.verlauf.kannZurueck)
        #expect(s.terminablage.isEmpty, "\(s.terminablage.keys.sorted())")
    }

    /// „Klassenleitung · 6a“ über den Weg der App (⌘K, dann das Fach wie im Blatt) — liefert ihre Kennung.
    private func klassenleitungAnlegen(_ s: Planungsspeicher) throws -> String {
        let id = try #require(s.sonderzeileHinzufuegen(.klassenleitung))
        #expect(s.aendern("Fach setzen") { p in
            if let stelle = p.klassen.firstIndex(where: { $0.id == id }) { p.klassen[stelle].fach = "6a" }
        })
        #expect(Farbwelt.istGueltig(try #require(s.planung?.klassen.first { $0.id == id }).farbe), "die App färbt die Zeile")
        return id
    }

    @Test("BL0a (E1383): Schuljahreswechsel bei Verschlüsselung, Gruppe an „Klassenleitung“ gebunden — über den Weg der App, mit und ohne Termin",
          arguments: [false, true])
    func jahreswechselMitKlassenleitung(mitTermin: Bool) async throws {
        let ablage = try ordner("bl0a")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Schuljahr 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        let leitung = try klassenleitungAnlegen(s)
        let p = try #require(s.planung)
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: passphrase))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        let a = try #require(s.lernendenEntwurfBeginnen())
        let s0 = a.erstellt
        let (b, gruppe) = try #require(a.mitNeuerGruppe(name: "6a", art: .klasse, jetzt: s0))
        let c = b.mitPersonen(Namenszeilen.lesen("Abel, Anna\nBauer, Ben").namen, inGruppe: gruppe, jetzt: s0).bestand
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: p.klassen[0].id), jetzt: s0)
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: leitung), jetzt: s0)
        if mitTermin {
            let anna = try #require(c.lernende.first).id
            let (d, t) = try #require(c.mitNeuemAnliegen(.termin, titel: "Elterngespräch", lerngruppe: "", betroffene: [anna],
                                                         datum: "2026-08-20", frist: "", uhrzeit: "07:45", jetzt: s0))
            #expect(s.lernendenUebernehmen(d.mitTerminwunsch(t, zeile: leitung)) == nil)
        } else {
            #expect(s.lernendenUebernehmen(c) == nil)
        }
        // Wie in der Gegenmessung vom 26.11.2026: übernommen wird die Zeile 6a.
        let alt = try #require(s.planung)
        s.neuePlanung(titel: "Schuljahr 2027/28", start: try #require(Tag(iso: "2027-08-02")), wochen: 4, basis: "",
                      klassen: [], ersterSchultag: nil,
                      uebernahme: [Planung.Uebernahmewunsch(klasse: alt.klassen[0], mitVorhaben: false)], ohneMitglieder: [])
        #expect(s.planung?.erstellt != alt.erstellt, Comment(rawValue: "das neue Schuljahr ist offen — Rückfrage: "
            + (s.rueckfrage?.text ?? "keine") + "; Meldung: " + (s.meldungen.last?.text ?? "keine")))
    }

    @Test("Zeile entfernen: Die Rückfrage nennt den Termin unter ihren Vorhaben, er geht mit, ⌘Z bringt ihn")
    func zeileEntfernen() async throws {
        let ablage = try ordner("zeile")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let leitung = try #require(s.planung?.klassen.first { $0.id == "k-kl" })
        s.offenerDialog = .klassen  // Aus dem Blatt, an dem die Frage hängt (E418).
        s.klasseEntfernen(leitung)
        let frage = try #require(s.rueckfrage)
        #expect(frage.text.contains("Damit wird auch 1 Vorhaben gelöscht, darunter 1 Termin, der in der Lernendenverwaltung "
                                    + "ebenfalls gelöscht wird."), Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(true)
        s.offenerDialog = nil  // Das Blatt ist zu; ⌘Z gilt der Planung.
        #expect(vorhaben(s, v) == nil && termin(s, t) == nil)
        s.widerrufen()
        #expect(vorhaben(s, v) != nil && termin(s, t) != nil)
    }

    @Test("Kopie eines Termin-Vorhabens (E294): ein eigener Termin für dieselben Personen, offen, am selben Wochentag der Zielwoche; ⌘Z nimmt beide")
    func kopieAlsTermin() async throws {
        let ablage = try ordner("kopie")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.erledigtUmschalten(v)
        let original = try #require(vorhaben(s, v))
        let anna = try #require(termin(s, t)?.betroffene.first)
        s.versetzen([original], nach: Zellenort(klasse: "k-we", woche: 4), verschieben: false)
        let kopie = try #require(s.planung?.eintraege.first { $0.istTermin && $0.id != v })
        let neu = try #require(termin(s, kopie.termin))
        #expect(kopie.klasseId == "k-we" && kopie.datum == Tag(iso: "2026-09-03") && kopie.terminzeit == "07:45" && !kopie.erledigt)
        #expect(neu.id != t && neu.titel == "Elterngespräch" && neu.uhrzeit == "07:45" && neu.datum == "2026-09-03"
                && neu.betroffene == [anna] && neu.vorhaben == kopie.id)
        #expect(s.lernende.verzeichnis?.stand(neu.id, anna) == .offen, "die Kopie ist offen")
        #expect(s.lernende.verzeichnis?.stand(t, anna) == .erledigt, "das Original bleibt, wie es war")
        #expect(s.meldungen.contains { $0.text == "Die Kopie ist ein eigener Termin für dieselben Personen — am selben "
                                       + "Wochentag der neuen Woche." })
        s.widerrufen()
        #expect(termin(s, neu.id) == nil && s.planung?.eintraege.contains { $0.id == kopie.id } == false, "⌘Z nimmt beide")
        s.wiederholen()
        #expect(termin(s, neu.id) != nil && s.planung?.eintraege.contains { $0.id == kopie.id } == true, "⇧⌘Z bringt beide")
        #expect(termin(s, t) != nil && vorhaben(s, v)?.termin == t)
    }

    @Test("Kopie ohne ihren Termin (E294): Eine gewöhnliche Kopie ohne Tag, und die Meldung sagt es")
    func kopieOhneTermin() async throws {
        let ablage = try ordner("kopie-ohne")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        // Der Termin fehlt in der Jahresdatei, das Vorhaben trägt noch seine Kennung.
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohneAnliegen(t).bestand) == nil)
        let original = try #require(vorhaben(s, v))
        s.versetzen([original], nach: Zellenort(klasse: "k-we", woche: 4), verschieben: false)
        let kopie = try #require(s.planung?.eintraege.first { $0.id != v && $0.klasseId == "k-we" })
        #expect(!kopie.istTermin && kopie.terminzeit.isEmpty && kopie.datum == nil)
        #expect(s.meldungen.contains { $0.text == "Die Kopie ist kein Termin: Die Lernendenverwaltung ist nicht offen, der "
                                       + "Termin besteht nicht mehr, oder die Grenze der Anliegen ist erreicht." })
    }

    // ── Vorhaben → Termin im Dialog (AP13c-2, E295) ──────────────────────

    private func personen(_ s: Planungsspeicher) throws -> (anna: String, ben: String) {
        let ids = try #require(s.lernende.bestand).lernende.map(\.id)
        return (ids[0], ids[1])
    }

    /// Setzt ein Merkmal direkt an der Planung — so, wie eine fremde Datei es neben einen Termin stellt (E1080).
    private func merkmalSetzen(_ s: Planungsspeicher, _ v: String, _ merkmal: String) throws {
        var p = try #require(s.planung)
        let stelle = try #require(p.eintraege.firstIndex { $0.id == v })
        switch merkmal {
        case "korrektur": p.eintraege[stelle].korrektur = true
        case "vorbereitung": p.eintraege[stelle].vorbereitung = true
        default:
            p.eintraege[stelle].pruefung = true
            p.eintraege[stelle].pruefungstag = p.eintraege[stelle].datum
        }
        s.planung = p
    }

    @Test("Merkmal neben einem Termin, Verwaltung offen (H1-01, R-BE8-01): Übernehmen behält Termin und Anliegen, ohne Rückfrage")
    func merkmalNebenTerminUebernehmen() async throws {
        for merkmal in ["korrektur", "vorbereitung", "pruefung"] {
            let ablage = try ordner("merkmal-\(merkmal)")
            defer { try? FileManager.default.removeItem(at: ablage) }
            let (s, t, v) = try await speicher(ablage)
            try merkmalSetzen(s, v, merkmal)
            s.vorhabenOeffnen(id: v)
            var e = try #require(s.vorhabenDialog)
            e.titel = "Elterngespräch mit Unterlagen"
            s.vorhabenSichernFragen(e)
            #expect(s.rueckfrage == nil, "\(merkmal): keine Rückfrage zum Löschen")
            #expect(vorhaben(s, v)?.termin == t && termin(s, t) != nil, "\(merkmal): Termin und Anliegen bleiben")
            #expect(vorhaben(s, v)?.titel == "Elterngespräch mit Unterlagen", "\(merkmal): übernommen")
        }
    }

    @Test("Prüfung neben einem Termin im Blatt lösen (E1086, R-BE8-01): Übernehmen nimmt die Prüfung, Termin und Anliegen bleiben")
    func pruefungImBlattLoesen() async throws {
        let ablage = try ordner("pruefung-loesen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        try merkmalSetzen(s, v, "pruefung")
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        #expect(!e.pruefungGesperrt, "der Schalter der Prüfung ist frei")
        e.pruefung = false
        s.vorhabenSichernFragen(e)
        #expect(s.rueckfrage == nil)
        #expect(vorhaben(s, v)?.pruefung == false && vorhaben(s, v)?.termin == t && termin(s, t) != nil)
    }

    @Test("Fremder Termin ohne Anliegen neben einem Merkmal (R-BE8-02): Terminschalter und Menü lösen ihn, Übernehmen ohne Termin")
    func fremderTerminNebenMerkmal() async throws {
        let ablage = try ordner("fremder-termin")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, v) = try await speicher(ablage)
        var p = try #require(s.planung)
        let stelle = try #require(p.eintraege.firstIndex { $0.id == v })
        p.eintraege[stelle].termin = "m-fremd"
        p.eintraege[stelle].korrektur = true
        s.planung = p
        let anliegen = s.lernende.bestand?.anliegen.count
        let vorher = try #require(vorhaben(s, v))
        let zeile = try #require(Rasterkoordinator.merkmalzeilen(vorher).first { $0.merkmal == .termin })
        #expect(!zeile.gesperrt && zeile.gesetzt, "im Menü lösbar")
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        #expect(!e.terminSchalterGesperrt(verwaltungOffen: true), "der Terminschalter ist frei")
        e.termin = false
        s.vorhabenSichernFragen(e)
        #expect(s.rueckfrage == nil, "das Anliegen gibt es nicht — nichts zu fragen")
        #expect(vorhaben(s, v)?.istTermin == false && vorhaben(s, v)?.korrektur == true, "ohne Termin, die Korrektur bleibt")
        #expect(s.lernende.bestand?.anliegen.count == anliegen, "kein neues Anliegen")
        let nachher = try #require(vorhaben(s, v))
        let danach = try #require(Rasterkoordinator.merkmalzeilen(nachher).first { $0.merkmal == .termin })
        #expect(danach.gesperrt, "neben der Korrektur lässt sich kein Termin setzen")
    }

    @Test("Als Termin führen (E295): Kennzeichnen legt den Termin für die gewählten Personen an, ohne Lerngruppe; ⌘Z nimmt beide")
    func kennzeichnen() async throws {
        let ablage = try ordner("kennzeichnen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, _) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Hospitation"
        e.datum = Tag(iso: "2026-08-12")
        e.termin = true
        e.terminzeit = "9.15"
        e.terminpersonen = [anna, ben]
        s.vorhabenSichernFragen(e)
        #expect(s.rueckfrage == nil)
        let v = try #require(s.planung?.eintraege.first { $0.titel == "Hospitation" })
        #expect(v.istTermin && v.terminzeit == "09:15" && v.datum == Tag(iso: "2026-08-12"))
        let t = try #require(termin(s, v.termin))
        #expect(t.betroffene == [anna, ben] && t.titel == "Hospitation" && t.datum == "2026-08-12" && t.uhrzeit == "09:15"
                && t.lerngruppe.isEmpty && t.vorhaben == v.id)
        s.widerrufen()
        #expect(termin(s, v.termin) == nil && vorhaben(s, v.id) == nil, "⌘Z nimmt beide")
        s.wiederholen()
        #expect(termin(s, v.termin)?.betroffene == [anna, ben] && vorhaben(s, v.id)?.istTermin == true)
    }

    @Test("Personen im Dialog (E295): hinzu und heraus, direkt geschrieben; wer herausgeht, verliert seinen Stand; der Haken folgt")
    func personenAendern() async throws {
        let ablage = try ordner("personen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.erledigtUmschalten(v)
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        #expect(e.termin && e.terminpersonen == [anna] && e.terminzeit == "07:45")
        e.terminpersonen = [ben]
        s.vorhabenSichernFragen(e)
        #expect(termin(s, t)?.betroffene == [ben])
        #expect(s.lernende.bestand?.rueckmeldungen.contains { $0.anliegen == t && $0.lernender == anna } == false)
        #expect(vorhaben(s, v)?.erledigt == false, "Ben ist offen — der Haken geht")
        #expect(s.lernende.verzeichnis?.stand(t, ben) == .offen)
    }

    @Test("Z-BK1-06: Gehört die offene Jahresdatei zu einer anderen Planung, fragt „Nicht mehr als Termin führen“ nicht nach ihrem Termin")
    func terminNurAusDerJahresdateiDieserPlanung() async throws {
        let ablage = try ordner("andere-planung")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        #expect(s.hatTermin(try #require(vorhaben(s, v))), "Ausgang: der Termin der eigenen Jahresdatei")
        // Dieselbe Planung unter anderer Kennung: Die Jahresdatei gehört dann nicht mehr zu ihr, ihr Termin geht nicht mit.
        var andere = try #require(s.planung)
        andere.erstellt = "2026-01-01T00:00:00.000Z"
        s.planung = andere
        #expect(!s.hatTermin(try #require(vorhaben(s, v))), "der Termin einer fremden Jahresdatei zählt nicht")
        s.terminkennzeichnungEntfernenFragen(v)
        #expect(s.rueckfrage == nil, "keine Frage nach einem Termin, der nicht mitgeht")
        #expect(vorhaben(s, v)?.istTermin == false && termin(s, t) != nil, "die Kennzeichnung geht, der fremde Termin bleibt")
    }

    @Test("BL4a-1: Ist die Jahresdatei einer anderen Planung voll, hält ihre Grenze ein Termin-Vorhaben dieser Planung nicht auf")
    func grenzeNurFuerDieEigeneJahresdatei() async throws {
        let ablage = try ordner("grenze-fremd")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, v) = try await speicher(ablage)
        try auffuellen(s, fuer: try #require(s.lernende.bestand?.lernende.first).id)
        #expect(s.lernende.bestand?.anliegen.count == Lernendendatei.maxAnliegen)
        var andere = try #require(s.planung)
        andere.erstellt = "2026-01-01T00:00:00.000Z"
        s.planung = andere
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Elterngespräch, verschoben"
        s.vorhabenSichernFragen(e)
        #expect(!s.meldungen.contains { $0.text.hasPrefix("Höchstens") }, "die Grenze einer fremden Jahresdatei zählt nicht")
        #expect(vorhaben(s, v)?.titel == "Elterngespräch, verschoben")
    }

    @Test("Abschalten (E295): Die Rückfrage nennt den Termin; er geht, das Vorhaben bleibt; ⌘Z bringt ihn")
    func abschalten() async throws {
        let ablage = try ordner("abschalten")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        e.termin = false
        s.vorhabenSichernFragen(e)
        let frage = try #require(s.rueckfrage)
        #expect(frage.text.hasPrefix("Den Termin „Elterngespräch“ in der Lernendenverwaltung löschen?")
                && frage.text.contains("Das Vorhaben bleibt in der Planung."), Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(true)
        #expect(vorhaben(s, v)?.istTermin == false && vorhaben(s, v)?.terminzeit == "" && termin(s, t) == nil)
        s.widerrufen()
        #expect(vorhaben(s, v)?.termin == t && termin(s, t) != nil, "⌘Z bringt beide")
    }

    @Test("Schranken (E293, E295, E1075): Prüfung, Korrektur oder Vorbereitung schließen den Termin aus; ohne Tag oder Person kein Termin — gemeldet")
    func schranken() async throws {
        let ablage = try ordner("schranken")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        let vorher = s.planung
        s.pruefungUmschalten(v)
        s.korrekturUmschalten(v)
        s.vorbereitungUmschalten(v)
        #expect(s.planung == vorher, "an einem Termin werden weder Prüfung noch Korrektur noch Vorbereitung")
        let menue = Rasterkoordinator.merkmalzeilen(vorhaben(s, v))
        #expect(menue.map(\.merkmal) == [.dringlich, .vorbereitung, .korrektur, .pruefung, .termin], "die Folge des Blatts")
        #expect(menue.filter(\.gesperrt).map(\.merkmal) == [.vorbereitung, .korrektur, .pruefung], "im Menü ausgegraut")
        #expect(menue.last?.gesetzt == true)

        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Klassenarbeit"
        e.datum = Tag(iso: "2026-08-12")
        e.pruefung = true
        e.termin = true
        e.terminpersonen = [anna]
        s.vorhabenSichernFragen(e)
        let arbeit = s.planung?.eintraege.first { $0.titel == "Klassenarbeit" }
        #expect(arbeit?.pruefung == true && arbeit?.istTermin == false, "die Prüfung gilt")

        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var f = try #require(s.vorhabenDialog)
        f.titel = "Ohne Person"
        f.datum = Tag(iso: "2026-08-12")
        f.termin = true
        s.vorhabenSichernFragen(f)
        #expect(s.planung?.eintraege.contains { $0.titel == "Ohne Person" } == false)
        #expect(s.meldungen.last?.text == "Ein Termin braucht mindestens eine Person.")
        f.terminpersonen = [anna]
        f.datum = nil
        s.vorhabenSichernFragen(f)
        #expect(s.planung?.eintraege.contains { $0.titel == "Ohne Person" } == false)
        #expect(s.meldungen.last?.text == "Ein Termin braucht einen Tag — bitte einen Wochentag wählen.")
    }

    @Test("Kontextmenü (E296): „Als Termin führen …“ öffnet den Dialog eingeschaltet, mit Tag; „Nicht mehr als Termin führen …“ fragt")
    func kontextmenue() async throws {
        let ablage = try ordner("menue")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        // Ohne offene Verwaltung ist der Eintrag grau.
        #expect(Rasterkoordinator.merkmalzeilen(nil, termineMoeglich: false).last?.gesperrt == true)
        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Sprechstunde"
        s.vorhabenSichernFragen(e)
        let neu = try #require(s.planung?.eintraege.first { $0.titel == "Sprechstunde" })
        s.vorhabenOeffnen(id: neu.id, alsTermin: true)
        let entwurf = try #require(s.vorhabenDialog)
        #expect(entwurf.termin && entwurf.datum != nil && entwurf.terminpersonen.isEmpty, "eingeschaltet, mit vorgeschlagenem Tag")
        s.vorhabenDialog = nil

        s.terminkennzeichnungEntfernenFragen(v)
        let frage = try #require(s.rueckfrage)
        #expect(frage.text.hasPrefix("Den Termin „Elterngespräch“ in der Lernendenverwaltung löschen?"), Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(true)
        #expect(vorhaben(s, v)?.istTermin == false && termin(s, t) == nil)
        #expect(s.verlauf.naechsterName == Schrittname.terminkennzeichnungEntfernen)
        s.widerrufen()
        #expect(vorhaben(s, v)?.termin == t && termin(s, t) != nil, "⌘Z bringt beide")
    }

    @Test("Wochentag aus dem Kachelmenü (E655): wechselt Vorhaben und Termin über das Nachführen, ⌘Z beide; der gesetzte Tag bleibt")
    func wochentagAmTermin() async throws {
        let ablage = try ordner("wochentag")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        // Das Vorhaben steht in Woche 2 (17.–21.08.2026) am Donnerstag, dem 20.08.
        s.wochentagUmschalten(v, .freitag)
        #expect(vorhaben(s, v)?.datum == Tag(iso: "2026-08-21") && termin(s, t)?.datum == "2026-08-21", "der Termin folgt")
        #expect(s.verlauf.naechsterName == Schrittname.wochentagSetzen)
        s.widerrufen()
        #expect(vorhaben(s, v)?.datum == Tag(iso: "2026-08-20") && termin(s, t)?.datum == "2026-08-20", "⌘Z nimmt beide zurück")
        s.wiederholen()
        #expect(vorhaben(s, v)?.datum == Tag(iso: "2026-08-21") && termin(s, t)?.datum == "2026-08-21", "⇧⌘Z bringt beide wieder")
        s.widerrufen()
        let vorher = s.planung
        s.wochentagUmschalten(v, .donnerstag)
        #expect(s.planung == vorher && termin(s, t)?.datum == "2026-08-20", "ein Termin braucht einen Tag (E293)")
    }

    @Test("Termin im Blatt löschen: Die Rückfrage nennt das Vorhaben in der Planung")
    func terminLoeschenFrage() async throws {
        let ablage = try ordner("terminfrage")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, _) = try await speicher(ablage)
        s.offenerDialog = .lernende  // Die Frage hängt am Blatt (E418).
        s.anliegenLoeschenFragen(t, in: try #require(s.lernende.bestand)) { _ in }
        let frage = try #require(s.rueckfrage)
        #expect(frage.text.contains("Beim „Übernehmen“ wird auch sein Vorhaben aus der Planung entfernt."),
                Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(false)
    }

    @Test("Abgleich beim Öffnen: Planung → Termin; ein Termin ohne sein Vorhaben verliert nur den Verweis und wird gemeldet")
    func abgleichBeimOeffnen() async throws {
        let ablage = try ordner("abgleich")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        // Wie eine Jahresdatei, die eine ohne offene Verwaltung bearbeitete Planung
        // trifft: der Titel veraltet, das Vorhaben eines zweiten Termins fehlt.
        var bestand = try #require(s.lernende.bestand)
        if let i = bestand.anliegen.firstIndex(where: { $0.id == t }) { bestand.anliegen[i].titel = "Veraltet" }
        let zweiter = try #require(bestand.mitNeuemAnliegen(.termin, titel: "Zweiter", lerngruppe: "",
                                                            betroffene: bestand.lernende.map(\.id), datum: "2026-08-21",
                                                            frist: "", jetzt: bestand.geaendert))
        var mitVerweis = zweiter.bestand
        if let i = mitVerweis.anliegen.firstIndex(where: { $0.id == zweiter.id }) {
            mitVerweis.anliegen[i].planung = bestand.planung
            mitVerweis.anliegen[i].vorhaben = "e-fehlt"
        }
        #expect(s.lernende.setzen(mitVerweis) == nil)
        s.termineAbgleichen()
        #expect(termin(s, t)?.titel == "Elterngespräch" && vorhaben(s, v)?.titel == "Elterngespräch", "das Vorhaben führt")
        #expect(termin(s, zweiter.id)?.vorhaben == "" && termin(s, zweiter.id) != nil, "gelöst, nicht gelöscht")
        #expect(s.meldungen.contains { $0.text == "1 Termin hat sein Vorhaben in der Planung verloren und bleibt ohne Vorhaben." })
    }

    // ── Nach der Review (AP14a) ──────────────────────────────────────────

    @Test("Keine Grenze der Personen je Termin (v90, E978): 41 und 300 — der Dialog nimmt sie an, der Speicher legt alle an, ⇧⌘Z bringt alle zurück")
    func ohneGrenzeDerPersonen() async throws {
        for n in [41, 300] {
            let ablage = try ordner("ohne-grenze-\(n)")
            defer { try? FileManager.default.removeItem(at: ablage) }
            let (s, _, _) = try await speicher(ablage)
            var b = try #require(s.lernende.bestand)
            let jetzt = b.geaendert
            // Feste Kennungen: `Kennung.neu` zieht fünf Zufallszeichen je Millisekunde, und 300 in einer Schleife trafen selten
            // zweimal dieselbe — die Jahresdatei las sich dann anders, als sie geschrieben wurde (gesehen 28.11.2026). Die App
            // vergibt Kennungen von Personen über `neueKennung(_:belegt:)`.
            for i in b.lernende.count..<n {
                b.lernende.append(Lernender(id: "l-ohne-grenze-\(i)", vorname: "V\(i)", nachname: "N\(i)", angelegt: jetzt,
                                            geaendert: jetzt, archiviert: ""))
            }
            #expect(s.lernende.setzen(b) == nil)
            s.vorhabenOeffnen(klasse: "k-we", woche: 1)
            var e = try #require(s.vorhabenDialog)
            e.titel = "Elternabend"
            e.datum = Tag(iso: "2026-08-12")
            e.termin = true
            e.terminpersonen = b.lernende.map(\.id)
            #expect(e.terminFehlt == nil, "\(n) Personen: \(e.terminFehlt ?? "")")
            s.vorhabenSichernFragen(e)
            let v = try #require(s.planung?.eintraege.first { $0.titel == "Elternabend" }, "angelegt mit \(n)")
            #expect(termin(s, v.termin)?.betroffene.count == n, "alle \(n) betroffen")
            #expect(s.lernende.ungesichert == nil, "die Jahresdatei ist geschrieben")
            s.widerrufen()
            #expect(termin(s, v.termin) == nil && vorhaben(s, v.id) == nil, "⌘Z nimmt beide")
            s.wiederholen()
            #expect(termin(s, v.termin)?.betroffene.count == n, "⇧⌘Z bringt alle \(n) zurück")
        }
    }

    @Test("Z-BB8-W2-01: Einen bestehenden Termin über 40 ändern und zurück — erst 3, dann 41, dann 2 Personen")
    func bestehenderTerminUeberVierzig() async throws {
        let ablage = try ordner("bestehend-ueber-40")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, _) = try await speicher(ablage)
        var b = try #require(s.lernende.bestand)
        let jetzt = b.geaendert
        for i in b.lernende.count..<41 {  // feste Kennungen wie in `ohneGrenzeDerPersonen`
            b.lernende.append(Lernender(id: "l-ueber-40-\(i)", vorname: "V\(i)", nachname: "N\(i)", angelegt: jetzt,
                                        geaendert: jetzt, archiviert: ""))
        }
        #expect(s.lernende.setzen(b) == nil)
        let alle = b.lernende.map(\.id)
        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Elternabend"
        e.datum = Tag(iso: "2026-08-12")
        e.termin = true
        e.terminpersonen = Array(alle.prefix(3))
        s.vorhabenSichernFragen(e)
        let v = try #require(s.planung?.eintraege.first { $0.titel == "Elternabend" })
        #expect(termin(s, v.termin)?.betroffene.count == 3)
        for ziel in [alle, Array(alle.suffix(2))] {
            s.vorhabenOeffnen(id: v.id)
            var neu = try #require(s.vorhabenDialog)
            neu.terminpersonen = ziel
            s.vorhabenSichernFragen(neu)
            #expect(Set(termin(s, v.termin)?.betroffene ?? []) == Set(ziel), "\(ziel.count) betroffen")
        }
    }

    @Test("Z-BB8-NF-05: Betroffene auf einmal setzen gleicht dem Schritt je Person — Folge, Rückläufe, Doppelte, Unbekannte")
    func betroffeneAufEinmal() async throws {
        let ablage = try ordner("auf-einmal")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, k, _) = try await speicher(ablage)
        var b = try #require(s.lernende.bestand)
        let jetzt = b.geaendert
        for i in b.lernende.count..<8 {  // feste Kennungen wie in `ohneGrenzeDerPersonen`
            b.lernende.append(Lernender(id: "l-auf-einmal-\(i)", vorname: "V\(i)", nachname: "N\(i)", angelegt: jetzt,
                                        geaendert: jetzt, archiviert: ""))
        }
        let ids = b.lernende.map(\.id)
        let stelle = try #require(b.anliegen.firstIndex { $0.id == k })
        b.anliegen[stelle].betroffene = Array(ids.prefix(5))
        b.anliegen[stelle].ungueltig = [ids[1]]
        b.rueckmeldungen = ids.prefix(5).map { Rueckmeldung(anliegen: k, lernender: $0, stand: .erledigt, datum: "", notiz: "",
                                                            geaendert: jetzt) }
        func einzeln(_ personen: [String]) -> Lernendenbestand {
            let alt = b.anliegen[stelle].betroffene
            var neu = b
            for p in alt where !personen.contains(p) { neu = neu.mitBetroffenem(k, p, false, jetzt: "z") }
            for p in personen where !alt.contains(p) { neu = neu.mitBetroffenem(k, p, true, jetzt: "z") }
            return neu
        }
        for personen in [Array(ids.suffix(4)), ids.reversed(), [ids[6], ids[6], "l-unbekannt", ids[0]], [], Array(ids.prefix(5))] {
            #expect(b.mitBetroffenen(k, personen, jetzt: "z") == einzeln(personen), "\(personen.count) Personen")
        }
    }

    @Test("Die Grenze der Anliegen gilt auch für einen neuen Termin aus dem Dialog — abgewiesen und gesagt (W1-02)")
    func grenzeDerAnliegen() async throws {
        let ablage = try ordner("grenze")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, _) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        var b = try #require(s.lernende.bestand)
        let jetzt = b.geaendert
        var belegt = Set(b.anliegen.map(\.id))
        while b.anliegen.count < Lernendendatei.maxAnliegen {
            var id = Kennung.neu("m")
            while belegt.contains(id) { id = Kennung.neu("m") }
            belegt.insert(id)
            b.anliegen.append(Anliegen(id: id, art: .massnahme, titel: "Nacharbeit", lerngruppe: "", betroffene: [anna],
                                       datum: "2026-08-20", frist: "", notiz: "", angelegt: jetzt, geaendert: jetzt))
        }
        #expect(s.lernende.setzen(b) == nil)
        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Sprechtag"
        e.datum = Tag(iso: "2026-08-12")
        e.termin = true
        e.terminpersonen = [anna]
        s.vorhabenSichernFragen(e)
        #expect(s.planung?.eintraege.contains { $0.titel == "Sprechtag" } == false, "abgewiesen")
        // Mit dem Oberbegriff wie die beiden anderen Grenzmeldungen (E810, E822).
        #expect(s.meldungen.last?.text == "Höchstens \(Lernendendatei.maxAnliegen) Anliegen je Schuljahr — der Termin "
                + "wurde nicht angelegt.")
        #expect(s.lernende.ungesichert == nil, "die Jahresdatei bleibt schreibbar")
    }

    @Test("Scheitert das Schreiben der Jahresdatei, folgt die Planung trotzdem dem Stand der Sitzung (W2-01)")
    func schreibenScheitert() async throws {
        let ablage = try ordner("schreiben")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.lernende.schreibsperre = { "Probe: gesperrt" }
        defer { s.lernende.schreibsperre = nil }
        let grund = s.lernendenUebernehmen(try #require(s.lernende.bestand).ohneAnliegen(t).bestand)
        #expect(grund != nil, "der Grund kommt zurück")
        #expect(termin(s, t) == nil, "die Sitzung trägt den Stand")
        #expect(vorhaben(s, v) == nil, "die Planung folgt — das Vorhaben des gelöschten Termins geht")
    }

    @Test("RS-B9 (A17, E1875): Scheitert das Abgleichen am Schreiben, steht der Grund nach dem Doppelpunkt als ganzer Satz groß und mit Schlusspunkt (E619)")
    func abgleichenScheitert() async throws {
        let ablage = try ordner("abgleichen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, v) = try await speicher(ablage)
        s.lernende.schreibsperre = { "die Platte ist voll" }
        defer { s.lernende.schreibsperre = nil }
        s.planung?.eintraege.removeAll { $0.id == v }
        s.termineAbgleichen()
        #expect(s.meldungen.last?.text == "Die Termine ließen sich nicht abgleichen: Die Platte ist voll.",
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
    }

    @Test("⌘Z nach dem Löschen einer Person: Der Termin der Person kommt nicht ohne Personen zurück — die Meldung sagt es (W1-05)")
    func zurueckOhnePersonen() async throws {
        let ablage = try ordner("ohne-personen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        #expect(s.lernendenUebernehmen(try #require(s.lernende.bestand).ohnePerson(anna).bestand) == nil)
        #expect(termin(s, t) == nil && vorhaben(s, v) == nil, "mit der Person gehen Termin und Vorhaben")
        s.widerrufen()
        #expect(vorhaben(s, v) != nil, "⌘Z bringt das Vorhaben")
        #expect(termin(s, t) == nil, "ein Termin ohne Personen kommt nicht zurück")
        #expect(s.meldungen.last?.text.hasPrefix("Der Termin „Elterngespräch“ kam nicht zurück: Seine Personen gibt es "
                                                  + "nicht mehr.") == true, Comment(rawValue: s.meldungen.last?.text ?? "—"))
    }

    @Test("Abschalten ohne offene Verwaltung wirkt wie im Kontextmenü: Die Kennzeichnung geht (W2-02)")
    func abschaltenOhneVerwaltung() async throws {
        let ablage = try ordner("ohne-verwaltung")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, v) = try await speicher(ablage)
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        s.lernende.schliessen()
        e.termin = false
        s.vorhabenSichernFragen(e)
        #expect(s.rueckfrage == nil, "ohne offene Verwaltung nichts zu fragen")
        #expect(vorhaben(s, v)?.istTermin == false && vorhaben(s, v)?.terminzeit == "", "die Kennzeichnung geht")
    }

    @Test("Ohne offene Verwaltung geöffnet: Ein Nachtrag wird gesichert, der Termin bleibt, wie er war (E721)")
    func ohneVerwaltungNachtrag() async throws {
        let ablage = try ordner("e721-nachtrag")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.lernende.schliessen()
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        #expect(e.terminpersonen.isEmpty, "ohne Verwaltung kennt das Blatt die Personen nicht")
        #expect(e.warTermin, "der Entwurf weiß, dass er schon ein Termin war — das Blatt sperrt die Uhrzeit (Z-AW3n-01)")
        e.kommentar = "Nachtrag"
        s.vorhabenSichernFragen(e)
        #expect(vorhaben(s, v)?.kommentar == "Nachtrag", "der Nachtrag ist gesichert")
        #expect(vorhaben(s, v)?.termin == t && vorhaben(s, v)?.terminzeit == "07:45", "der Termin, wie er war")
        #expect(s.vorhabenDialog == nil, "das Blatt ist zu")
    }

    @Test("G1-01: Ohne offene Verwaltung lässt sich ein bestehender Termin aus- und wieder einschalten; „Übernehmen“ behält ihn")
    func ohneVerwaltungTerminWiederAn() async throws {
        let ablage = try ordner("g101-wieder-an")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.lernende.schliessen()
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        #expect(!e.terminSchalterGesperrt(verwaltungOffen: false), "an: ausschaltbar")
        e.termin = false
        #expect(!e.terminSchalterGesperrt(verwaltungOffen: false), "aus: wieder einschaltbar, denn es war ein Termin")
        e.termin = true
        s.vorhabenSichernFragen(e)
        #expect(vorhaben(s, v)?.termin == t && vorhaben(s, v)?.terminzeit == "07:45", "der Termin, wie er war")
        #expect(VorhabenEntwurf(klasseId: "k", woche: 0).terminSchalterGesperrt(verwaltungOffen: false),
                "ein Vorhaben, das kein Termin war, wird es ohne Verwaltung nicht")
    }

    @Test("Z-AW10N-02: Prüfung oder Korrektur sperren den Termin-Schalter — mit und ohne offene Verwaltung; sonst ist er mit ihr frei")
    func terminSchalterGesperrtFaelle() {
        var e = VorhabenEntwurf(klasseId: "k", woche: 0)
        #expect(!e.terminSchalterGesperrt(verwaltungOffen: true), "mit offener Verwaltung frei")
        e.pruefung = true
        #expect(e.terminSchalterGesperrt(verwaltungOffen: true), "Prüfung: gesperrt (E293)")
        #expect(e.terminSchalterGesperrt(verwaltungOffen: false))
        e.pruefung = false
        e.korrektur = true
        #expect(e.terminSchalterGesperrt(verwaltungOffen: true), "Korrektur: gesperrt (E293)")
        #expect(e.terminSchalterGesperrt(verwaltungOffen: false))

        // Ein bestehender Termin, ausgeschaltet und als Prüfung geführt: Auch hier geht die Prüfung vor.
        var vorhaben = Vorhaben(id: "e1", klasseId: "k", woche: 2, titel: "Elterngespräch", text: "", erledigt: false,
                                materialien: [], links: [])
        vorhaben.termin = "m-1"
        vorhaben.terminzeit = "07:45"
        var t = VorhabenEntwurf(vorhaben)
        t.termin = false
        t.pruefung = true
        #expect(t.terminSchalterGesperrt(verwaltungOffen: true))
        #expect(t.terminSchalterGesperrt(verwaltungOffen: false))
        t.pruefung = false
        #expect(!t.terminSchalterGesperrt(verwaltungOffen: true) && !t.terminSchalterGesperrt(verwaltungOffen: false),
                "ohne Prüfung wieder einschaltbar — mit und ohne Verwaltung (G1-01)")
    }

    @Test("Ohne offene Verwaltung geht auch „Hausaufgabe hinzufügen …“ durch (E721, E653)")
    func ohneVerwaltungHausaufgabe() async throws {
        let ablage = try ordner("e721-hausaufgabe")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.lernende.schliessen()
        s.vorhabenOeffnen(id: v, alsHausaufgabe: true)
        s.vorhabenSichernFragen(try #require(s.vorhabenDialog))
        #expect(vorhaben(s, v)?.hausaufgabe == true, "die Hausaufgabe steht")
        #expect(vorhaben(s, v)?.termin == t, "der Termin bleibt")
    }

    @Test("Weist „Übernehmen“ einen Termin ab, steht das Blatt auf dem Reiter des Grundes (E374, E732)")
    func abweisungWechseltDenReiter() async throws {
        let ablage = try ordner("reiter-des-grundes")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, _) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        s.vorhabenOeffnen(klasse: s.planung?.klassen.first?.id, woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Elternabend"
        e.termin = true
        // Erst als `Tag`: An ein Optional zugewiesen, prüfte `#require` nichts.
        let tag = try #require(Tag(iso: "2026-08-12"))
        e.datum = tag
        s.vorhabenReiter = .links
        s.vorhabenSichernFragen(e)
        #expect(s.vorhabenReiter == .termin, "ohne Person: „Termin“")
        e.terminpersonen = [anna]
        e.datum = nil
        s.vorhabenReiter = .links
        s.vorhabenSichernFragen(e)
        #expect(s.vorhabenReiter == .grundlegendes, "ohne Tag: „Grundlegendes“ mit den Wochentagen (E732)")
        #expect(s.vorhabenDialog != nil, "das Blatt bleibt offen")
    }

    @Test("G1-03: Auch an der Grenze der Anliegen und ohne offene Verwaltung steht das Blatt danach auf „Termin“")
    func weitereAbweisungenAufTermin() async throws {
        let ablage = try ordner("g103")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, _) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        let tag = try #require(Tag(iso: "2026-08-12"))
        // An der Grenze der Anliegen ließe ein neuer Termin die Jahresdatei nicht mehr schreiben (W1-02).
        try auffuellen(s, fuer: anna)
        s.vorhabenOeffnen(klasse: "k-we", woche: 1)
        var e = try #require(s.vorhabenDialog)
        e.titel = "Sprechtag"
        e.datum = tag
        e.termin = true
        e.terminpersonen = [anna]
        s.vorhabenReiter = .grundlegendes
        s.vorhabenSichernFragen(e)
        #expect(s.meldungen.last?.text.hasPrefix("Höchstens \(Lernendendatei.maxAnliegen) ") == true,
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(s.vorhabenReiter == .termin, "an der Grenze: „Termin“ — dort lässt sich der Schalter ausschalten")
        // Randfall: Die Verwaltung schloss, während das Blatt offen war.
        s.lernende.schliessen()
        s.vorhabenReiter = .grundlegendes
        s.vorhabenSichernFragen(e)
        #expect(s.meldungen.last?.text == "Termine gibt es nur mit offener Lernendenverwaltung.",
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(s.vorhabenReiter == .termin, "ohne Verwaltung: „Termin“")
        #expect(s.planung?.eintraege.contains { $0.titel == "Sprechtag" } == false && s.vorhabenDialog != nil,
                "abgewiesen, das Blatt bleibt offen")
    }

    @Test("Der Wunsch „In der Planung eintragen“ gehört zum Stand (W3-03): ein Schritt, nie geschrieben; ohne ihn kein Vorhaben")
    func wunschImStand() async throws {
        let ablage = try ordner("wunsch")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, _) = try await speicher(ablage)
        let (_, ben) = try personen(s)
        let b = try #require(s.lernende.bestand)
        let (c, id) = try #require(b.mitNeuemAnliegen(.termin, titel: "Sprechstunde", lerngruppe: "", betroffene: [ben],
                                                       datum: "2026-08-21", frist: "", uhrzeit: "", jetzt: b.geaendert))
        let mitWunsch = c.mitTerminwunsch(id, zeile: "k-we")
        #expect(mitWunsch != c, "ein Wunsch ist eine Änderung — ein Schritt im Verlauf des Blatts")
        #expect(mitWunsch.terminwuensche.wuensche == [id: "k-we"] && mitWunsch.terminwuensche.bestand == c)
        #expect(try Lernendendatei.lesen(try Lernendendatei.schreiben(mitWunsch)) == c, "geschrieben wird er nie")
        #expect(!String(decoding: try Lernendendatei.schreiben(mitWunsch), as: UTF8.self).contains("wunschzeile"),
                "auch nicht als Schlüssel, den der Leser übergeht (Z14a-05)")
        // ⌘Z im Blatt setzt den Stand vor dem Wunsch ein: übernommen ohne Vorhaben.
        #expect(s.lernendenUebernehmen(c) == nil)
        #expect(s.planung?.eintraege.contains { $0.termin == id } == false)
        #expect(s.lernendenUebernehmen(mitWunsch) == nil)
        #expect(s.planung?.eintraege.first { $0.termin == id }?.klasseId == "k-we", "mit Wunsch bekommt er sein Vorhaben")
        #expect(s.lernende.bestand?.anliegen.allSatisfy { $0.wunschzeile.isEmpty } == true, "die Jahresdatei trägt keinen Wunsch")
    }

    // ── Nach der Review des Zugs AP14a ───────────────────────────────────

    @Test("⌘Z bringt einen Termin mit weniger Personen zurück: Seine Stände bleiben, der Haken folgt ihnen (Z14a-01)")
    func zurueckMitWenigerPersonen() async throws {
        let ablage = try ordner("weniger")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        e.terminpersonen = [anna, ben]
        s.vorhabenSichernFragen(e)
        let b = try #require(s.lernende.bestand)
        #expect(s.lernendenUebernehmen(b.mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "",
                                                      jetzt: b.geaendert)) == nil)
        #expect(vorhaben(s, v)?.erledigt == false, "gemischt: kein Haken")
        s.vorhabenOeffnen(id: v)  // Aus dem Blatt, an dem die Frage hängt (E418).
        s.vorhabenLoeschen(v)
        s.rueckfrageBeantworten(true)
        #expect(s.lernendenUebernehmen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        s.widerrufen()
        #expect(s.lernende.verzeichnis?.stand(t, anna) == .erledigt, "der Stand bleibt")
        #expect(vorhaben(s, v)?.erledigt == true, "der Haken folgt den Ständen: Alle haben stattgefunden")
    }

    @Test("Haken im Dialog entfernt und Person hinzugefügt: Das Entfernen kommt an (Z14a-02)")
    func hakenUndPersonImDialog() async throws {
        let ablage = try ordner("haken-person")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.erledigtUmschalten(v)
        #expect(s.lernende.verzeichnis?.stand(t, anna) == .erledigt)
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        e.erledigt = false
        e.terminpersonen = [anna, ben]
        s.vorhabenSichernFragen(e)
        #expect(vorhaben(s, v)?.erledigt == false)
        #expect(s.lernende.verzeichnis?.stand(t, anna) == .offen, "der entfernte Haken nimmt „stattgefunden“")
    }

    /// Bis zur Grenze der Anliegen auffüllen — Maßnahmen für eine Person.
    private func auffuellen(_ s: Planungsspeicher, fuer person: String) throws {
        var b = try #require(s.lernende.bestand)
        var belegt = Set(b.anliegen.map(\.id)).union(s.terminablage.keys)
        while b.anliegen.count < Lernendendatei.maxAnliegen {
            var id = Kennung.neu("m")
            while belegt.contains(id) { id = Kennung.neu("m") }
            belegt.insert(id)
            b.anliegen.append(Anliegen(id: id, art: .massnahme, titel: "Nacharbeit", lerngruppe: "", betroffene: [person],
                                       datum: "2026-08-20", frist: "", notiz: "", angelegt: b.geaendert, geaendert: b.geaendert))
        }
        #expect(s.lernende.setzen(b) == nil)
    }

    @Test("Kopie an der Grenze der Anliegen: eine gewöhnliche Kopie und eine Meldung, die das sagt (Z14a-03)")
    func kopieAnDerGrenze() async throws {
        let ablage = try ordner("kopie-grenze")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, _, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        try auffuellen(s, fuer: anna)
        let original = try #require(vorhaben(s, v))
        s.versetzen([original], nach: Zellenort(klasse: "k-we", woche: 4), verschieben: false)
        let kopie = try #require(s.planung?.eintraege.first { $0.id != v && $0.klasseId == "k-we" })
        #expect(!kopie.istTermin, "keine Kennzeichnung ohne Termin")
        #expect(s.meldungen.contains { $0.text == "Die Kopie ist kein Termin: Die Lernendenverwaltung ist nicht offen, der "
                                       + "Termin besteht nicht mehr, oder die Grenze der Anliegen ist erreicht." })
        #expect(!s.meldungen.contains { $0.text.hasPrefix("Die Kopie ist ein eigener Termin") }, "keine zweite, widersprechende")
    }

    @Test("Ein Termin, der an der Grenze nicht zurückkam, kommt nach Platz und erneutem ⌘Z doch (Z14a-04)")
    func spaeterZurueck() async throws {
        let ablage = try ordner("spaeter")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        s.vorhabenOeffnen(id: v)  // Aus dem Blatt, an dem die Frage hängt (E418).
        s.vorhabenLoeschen(v)
        s.rueckfrageBeantworten(true)
        try auffuellen(s, fuer: anna)
        s.widerrufen()
        #expect(vorhaben(s, v) != nil && termin(s, t) == nil)
        #expect(s.meldungen.last?.text.hasPrefix("Der Termin „Elterngespräch“ kam nicht zurück: Die Lernendenverwaltung enthält "
                                                  + "schon") == true, Comment(rawValue: s.meldungen.last?.text ?? "—"))
        var b = try #require(s.lernende.bestand)
        b.anliegen.removeLast()
        #expect(s.lernende.setzen(b) == nil)
        s.wiederholen()
        s.widerrufen()
        #expect(termin(s, t) != nil, "mit Platz kommt er zurück")
    }

    @Test("Abgeschaltet und ohne Tag: das Vorhaben verliert sein Datum, wie gewählt (W2-03)")
    func abschaltenOhneTag() async throws {
        let ablage = try ordner("ohne-tag")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        e.termin = false
        e.datum = nil
        s.vorhabenSichernFragen(e)
        s.rueckfrageBeantworten(true)
        #expect(termin(s, t) == nil && vorhaben(s, v)?.istTermin == false)
        #expect(vorhaben(s, v)?.datum == nil, "der Tag geht, wie gewählt")
    }

    // ── G110-22 (seit 3.0.2, E2383): ⌘Z holt eine herausgenommene Person zurück ──

    /// Anna und Ben am Termin, Ben „abgesagt“ mit Tag und Notiz; davor liegt ein anderer Schritt.
    private func mitBen(_ s: Planungsspeicher, _ t: String) throws -> (anna: String, ben: String) {
        let (anna, ben) = try personen(s)
        let jetzt = "2026-08-19T08:00:00.000Z"
        let b = try #require(s.lernende.bestand).mitBetroffenen(t, [anna, ben], jetzt: jetzt)
            .mitRuecklauf(t, ben, stand: .abgelehnt, datum: "2026-08-19", notiz: "krank", jetzt: jetzt)
        #expect(s.lernende.setzen(b) == nil)
        s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Schritt davor" }
        return (anna, ben)
    }

    /// Das Vorhaben im Blatt öffnen, ändern und „Übernehmen“.
    private func imBlatt(_ s: Planungsspeicher, _ v: String, _ aendern: (inout VorhabenEntwurf) -> Void) throws {
        s.vorhabenOeffnen(id: v)
        var e = try #require(s.vorhabenDialog)
        aendern(&e)
        s.vorhabenSichernFragen(e)
        #expect(s.rueckfrage == nil, "keine Rückfrage (E2383)")
    }

    private func ruecklauf(_ s: Planungsspeicher, _ t: String, _ person: String) -> Rueckmeldung? {
        s.lernende.bestand?.rueckmeldungen.first { $0.anliegen == t && $0.lernender == person }
    }

    /// Der Termin, wie er auf der Platte steht.
    private func aufDerPlatte(_ s: Planungsspeicher, _ ablage: URL, _ t: String) throws -> (Anliegen?, [Rueckmeldung]) {
        let frisch = Lernendendienst(ablage: Ablage(ordner: ablage))
        _ = frisch.oeffnen(mit: try #require(s.tresor), stempel: "probe")
        return (frisch.bestand?.anliegen.first { $0.id == t }, frisch.bestand?.rueckmeldungen.filter { $0.anliegen == t } ?? [])
    }

    @Test("G110-22 (E2383): Ben herausgenommen, sonst nichts geändert: ⌘Z bringt ihn mit „abgesagt“, Tag und Notiz, ⇧⌘Z nimmt ihn heraus, der Schritt davor bleibt",
          arguments: [false, true])
    func personHerausUndZurueck(_ mitTitel: Bool) async throws {
        let ablage = try ordner("person-zurueck")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let bens = try #require(ruecklauf(s, t, ben))
        let titel = try #require(vorhaben(s, v)?.titel)
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            if mitTitel { $0.titel = "Elterngespräch neu" }
        }
        #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, ben) == nil, "Ben ist heraus")
        #expect(s.verlauf.naechsterName == Schrittname.vorhabenAendern, "ein eigener Schritt")
        for runde in 1...2 {
            s.widerrufen()
            #expect(termin(s, t)?.betroffene == [anna, ben], "⌘Z \(runde): Ben steht wieder an seiner Stelle")
            #expect(ruecklauf(s, t, ben) == bens, "⌘Z \(runde): mit Stand, Tag und Notiz")
            #expect(vorhaben(s, v)?.titel == titel && termin(s, t)?.titel == titel, "⌘Z \(runde): in einem Schritt mit dem Titel")
            #expect(s.planung?.titel == "Schritt davor", "⌘Z \(runde): der Schritt davor bleibt")
            let (platte, stand) = try aufDerPlatte(s, ablage, t)
            #expect(platte?.betroffene == [anna, ben] && stand == [bens], "⌘Z \(runde): so in der Datei")
            s.wiederholen()
            #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, ben) == nil, "⇧⌘Z \(runde): wieder heraus")
            #expect(vorhaben(s, v)?.titel == (mitTitel ? "Elterngespräch neu" : titel), "⇧⌘Z \(runde): der Titel mit")
        }
        s.widerrufen()
        s.widerrufen()
        #expect(s.planung?.titel != "Schritt davor" && termin(s, t)?.betroffene == [anna, ben], "erst das nächste ⌘Z nimmt den Schritt davor")
    }

    @Test("G110-22: Folgt der Haken dem Herausnehmen, nimmt ⌘Z ihn zurück, und Annas „stattgefunden“ bleibt")
    func personZurueckUndDerHakenFolgt() async throws {
        let ablage = try ordner("person-haken-folgt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let b = try #require(s.lernende.bestand).mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "",
                                                             jetzt: "2026-08-20T08:00:00.000Z")
        #expect(s.lernende.setzen(b) == nil)
        let (annas, bens) = (try #require(ruecklauf(s, t, anna)), try #require(ruecklauf(s, t, ben)))
        #expect(vorhaben(s, v)?.erledigt == false, "Vorbedingung: Ben hat abgesagt, der Haken steht nicht")
        try imBlatt(s, v) { $0.terminpersonen = [anna] }
        #expect(vorhaben(s, v)?.erledigt == true, "alle Übrigen haben stattgefunden: Der Haken folgt")
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false && termin(s, t)?.betroffene == [anna, ben])
        #expect(ruecklauf(s, t, anna) == annas && ruecklauf(s, t, ben) == bens, "beide Stände wie davor")
        s.wiederholen()
        #expect(vorhaben(s, v)?.erledigt == true && termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, anna) == annas)
    }

    @Test("G110-22: Haken im selben „Übernehmen“ gesetzt oder genommen: ⌘Z stellt Haken und alle Stände her, ⇧⌘Z beides wieder", arguments: [true, false])
    func personZurueckMitHaken(_ setzen: Bool) async throws {
        let ablage = try ordner("person-mit-haken")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        if !setzen { s.erledigtUmschalten(v) }
        let (annas, bens) = (ruecklauf(s, t, anna), try #require(ruecklauf(s, t, ben)))
        #expect(vorhaben(s, v)?.erledigt == !setzen && (annas?.stand ?? .offen) == (setzen ? .offen : .erledigt))
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            $0.erledigt = setzen
        }
        #expect(vorhaben(s, v)?.erledigt == setzen && s.lernende.verzeichnis?.stand(t, anna) == (setzen ? .erledigt : .offen))
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == !setzen && termin(s, t)?.betroffene == [anna, ben])
        #expect(ruecklauf(s, t, anna) == annas && ruecklauf(s, t, ben) == bens, "beide Stände wie davor")
        s.wiederholen()
        #expect(vorhaben(s, v)?.erledigt == setzen && termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, ben) == nil)
        #expect(s.lernende.verzeichnis?.stand(t, anna) == (setzen ? .erledigt : .offen))
    }

    @Test("G110-22: Ben gegen Cem getauscht: ⌘Z bringt Ben mit seinem Stand und nimmt Cem, ⇧⌘Z umgekehrt, auch mit Cems Stand von inzwischen")
    func personGetauscht() async throws {
        let ablage = try ordner("person-getauscht")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let jetzt = "2026-08-19T09:00:00.000Z"
        let gruppe = try #require(s.lernende.bestand?.lerngruppen.first).id
        let mitCem = try #require(s.lernende.bestand).mitPersonen(Namenszeilen.lesen("Probe, Cem").namen, inGruppe: gruppe, jetzt: jetzt).bestand
        #expect(s.lernende.setzen(mitCem) == nil)
        let cem = try #require(mitCem.lernende.last).id
        let bens = try #require(ruecklauf(s, t, ben))
        try imBlatt(s, v) { $0.terminpersonen = [anna, cem] }
        #expect(termin(s, t)?.betroffene == [anna, cem])
        let mitStand = try #require(s.lernende.bestand).mitRuecklauf(t, cem, stand: .abgelehnt, datum: "2026-08-20", notiz: "", jetzt: jetzt)
        #expect(s.lernende.setzen(mitStand) == nil)
        let cems = try #require(ruecklauf(s, t, cem))
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna, ben] && ruecklauf(s, t, ben) == bens && ruecklauf(s, t, cem) == nil)
        s.wiederholen()
        #expect(termin(s, t)?.betroffene == [anna, cem] && ruecklauf(s, t, cem) == cems && ruecklauf(s, t, ben) == nil)
    }

    @Test("G110-22: Nur hinzugenommen: ⌘Z nimmt Ben wieder heraus, ⇧⌘Z bringt ihn")
    func personHinzuUndZurueck() async throws {
        let ablage = try ordner("person-hinzu")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Schritt davor" }
        try imBlatt(s, v) { $0.terminpersonen = [anna, ben] }
        #expect(termin(s, t)?.betroffene == [anna, ben])
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna] && s.planung?.titel == "Schritt davor")
        s.wiederholen()
        #expect(termin(s, t)?.betroffene == [anna, ben])
    }

    @Test("G110-22: Was danach am Termin geändert wurde, bleibt bei ⌘Z: Annas Notiz und eine später hinzugenommene Person")
    func personZurueckNachWeiterenAenderungen() async throws {
        let ablage = try ordner("person-danach")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let bens = try #require(ruecklauf(s, t, ben))
        try imBlatt(s, v) { $0.terminpersonen = [anna] }
        // Danach außerhalb des Verlaufs, wie beim Abgleich mit dem Stand der Web App.
        let jetzt = "2026-08-21T08:00:00.000Z"
        let gruppe = try #require(s.lernende.bestand?.lerngruppen.first).id
        var b = try #require(s.lernende.bestand).mitPersonen(Namenszeilen.lesen("Probe, Cem").namen, inGruppe: gruppe, jetzt: jetzt).bestand
        let cem = try #require(b.lernende.last).id
        b = b.mitBetroffenen(t, [anna, cem], jetzt: jetzt).mitRuecklauf(t, anna, stand: .offen, datum: "", notiz: "ruft an", jetzt: jetzt)
        #expect(s.lernende.setzen(b) == nil)
        let annas = try #require(ruecklauf(s, t, anna))
        s.widerrufen()
        #expect(Set(termin(s, t)?.betroffene ?? []) == [anna, ben, cem], "Ben zurück, Cem bleibt")
        #expect(ruecklauf(s, t, ben) == bens && ruecklauf(s, t, anna) == annas, "Bens Stand zurück, Annas Notiz bleibt")
        s.wiederholen()
        #expect(termin(s, t)?.betroffene == [anna, cem] && ruecklauf(s, t, anna) == annas)
    }

    @Test("G110-22: Ist Ben inzwischen endgültig gelöscht, bleibt er bei ⌘Z fort, und das Übrige kommt zurück")
    func personInzwischenGeloescht() async throws {
        let ablage = try ordner("person-geloescht")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let titel = try #require(vorhaben(s, v)?.titel)
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            $0.titel = "Elterngespräch neu"
        }
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, ben) == nil, "Ben gibt es nicht mehr")
        #expect(vorhaben(s, v)?.titel == titel && s.planung?.titel == "Schritt davor", "der Titel kommt zurück")
    }

    @Test("G110-22: Kommt Ben nicht zurück, weil es ihn nicht mehr gibt, bleibt Annas „stattgefunden“, und der Haken folgt ihm")
    func personGeloeschtUndDerHakenFolgt() async throws {
        let ablage = try ordner("person-geloescht-haken")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let jetzt = "2026-08-20T08:00:00.000Z"
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "", jetzt: jetzt)) == nil)
        let annas = try #require(ruecklauf(s, t, anna))
        try imBlatt(s, v) { $0.terminpersonen = [anna] }
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true)
        s.wiederholen()
        #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true)
    }

    @Test("G110-22: Kam Ben nicht zurück, lässt auch das ⌘Z danach Annas „stattgefunden“ stehen: Der Schritt davor hat den Haken nicht geändert")
    func personGeloeschtUndNochEinSchritt() async throws {
        let ablage = try ordner("person-geloescht-weiter")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let titel = s.planung?.titel
        let (anna, ben) = try mitBen(s, t)
        let jetzt = "2026-08-20T08:00:00.000Z"
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "", jetzt: jetzt)) == nil)
        let annas = try #require(ruecklauf(s, t, anna))
        try imBlatt(s, v) { $0.terminpersonen = [anna] }
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        for runde in 1...2 {
            s.widerrufen()
            s.widerrufen()
            #expect(s.planung?.titel == titel, "Runde \(runde): Der Schritt davor ist zurückgenommen")
            #expect(ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true, "Runde \(runde), nach ⌘Z")
            s.wiederholen()
            #expect(s.planung?.titel == "Schritt davor" && ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true, "Runde \(runde), nach ⇧⌘Z")
            s.wiederholen()
            #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true, "Runde \(runde), nach zwei ⇧⌘Z")
        }
    }

    @Test("G110-22: Anna gegen Ben getauscht und gelöscht: Kein weiteres ⌘Z setzt Ben auf „stattgefunden“, das nur Anna hatte")
    func personGetauschtUndNochEinSchritt() async throws {
        let ablage = try ordner("person-getauscht-weiter")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.erledigtUmschalten(v)
        #expect(ruecklauf(s, t, anna)?.stand == .erledigt && vorhaben(s, v)?.erledigt == true)
        s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Schritt davor" }
        try imBlatt(s, v) { $0.terminpersonen = [ben] }
        #expect(vorhaben(s, v)?.erledigt == false, "der Haken folgt Ben")
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(anna).bestand) == nil)
        for griff in 1...3 {
            s.widerrufen()
            #expect(termin(s, t)?.betroffene == [ben] && (ruecklauf(s, t, ben)?.stand ?? .offen) == .offen && vorhaben(s, v)?.erledigt == false, "⌘Z \(griff)")
        }
    }

    @Test("Vorhaben gelöscht, Ben endgültig fort: Auch das ⌘Z nach dem Zurückholen lässt Annas „stattgefunden“ stehen (zu Z14a-01)")
    func zurueckMitWenigerPersonenUndNochEinSchritt() async throws {
        let ablage = try ordner("weniger-weiter")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let titel = s.planung?.titel
        let (anna, ben) = try mitBen(s, t)
        let jetzt = "2026-08-20T08:00:00.000Z"
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "", jetzt: jetzt)) == nil)
        let annas = try #require(ruecklauf(s, t, anna))
        s.vorhabenOeffnen(id: v)
        s.vorhabenLoeschen(v)
        s.rueckfrageBeantworten(true)
        #expect(termin(s, t) == nil)
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna] && ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true)
        s.widerrufen()
        #expect(s.planung?.titel == titel && ruecklauf(s, t, anna) == annas && vorhaben(s, v)?.erledigt == true)
    }

    // ── Haken, Personen und Stände gehen als ein Schritt zurück ──────────

    /// Was an Planung und Termin zu sehen ist. „Offen“ ohne Tag und Notiz zählt wie kein Rücklauf.
    private struct Lage: Equatable {
        var titel: String?, vorhaben: String?, tag: String?, haken: Bool?, personen: [String], staende: [String: String]
    }

    private func lage(_ s: Planungsspeicher, _ t: String, _ v: String) -> Lage {
        let r = s.lernende.bestand?.rueckmeldungen.filter { $0.anliegen == t } ?? []
        return Lage(titel: s.planung?.titel, vorhaben: vorhaben(s, v)?.titel, tag: termin(s, t)?.datum, haken: vorhaben(s, v)?.erledigt,
                    personen: termin(s, t)?.betroffene ?? [],
                    staende: Dictionary(r.map { ($0.lernender, "\($0.stand.rawValue)|\($0.datum)|\($0.notiz)") }, uniquingKeysWith: { a, _ in a })
                        .filter { $0.value != "\(Rueckmeldestand.offen.rawValue)||" })
    }

    /// „Übernehmen“ im Blatt „Lernende“ mit einem gewählten Stand.
    private func standWaehlen(_ s: Planungsspeicher, _ t: String, _ person: String, _ stand: Rueckmeldestand, _ tag: String, _ notiz: String) throws {
        let b = try #require(s.lernende.bestand)
        #expect(s.lernendenUebernehmen(b.mitRuecklauf(t, person, stand: stand, datum: tag, notiz: notiz, jetzt: "2026-08-21T08:00:00.000Z")) == nil)
    }

    /// Alle Handgriffe nacheinander, dann ganz zurück und ganz vor, zweimal. Jeder Griff trifft die aufgezeichnete Lage.
    private func hinUndZurueck(_ s: Planungsspeicher, _ t: String, _ v: String, _ handgriffe: [() throws -> Void]) throws {
        var lagen = [lage(s, t, v)]
        for (n, griff) in handgriffe.enumerated() {
            let davor = s.verlauf.zurueck.count
            try griff()
            #expect(s.verlauf.zurueck.count == davor + 1, "Handgriff \(n + 1) ist ein Schritt")
            lagen.append(lage(s, t, v))
        }
        for runde in 1...2 {
            for n in stride(from: handgriffe.count - 1, through: 0, by: -1) {
                s.widerrufen()
                #expect(lage(s, t, v) == lagen[n], "Runde \(runde), ⌘Z von Handgriff \(n + 1)")
            }
            for n in 1...handgriffe.count {
                s.wiederholen()
                #expect(lage(s, t, v) == lagen[n], "Runde \(runde), ⇧⌘Z von Handgriff \(n)")
            }
        }
    }

    @Test("BW-RR-01: Titel, Ben dazu, abgehakt: Jedes ⌘Z und ⇧⌘Z trifft die Lage davor, auch Annas Tag")
    func hakenNachPersonZurueck() async throws {
        let ablage = try ordner("wurzel-dazu")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        try standWaehlen(s, t, anna, .erledigt, "2026-08-20", "")
        #expect(vorhaben(s, v)?.erledigt == true)
        try hinUndZurueck(s, t, v, [{ s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Neu" } },
                                    { try self.imBlatt(s, v) { $0.terminpersonen = [anna, ben] } }, { s.erledigtUmschalten(v) }])
    }

    @Test("BW-RR-01: Abgehakt, Ben sagt ab, Ben heraus, Titel: Jedes ⌘Z und ⇧⌘Z trifft die Lage davor")
    func absageUndPersonZurueck() async throws {
        let ablage = try ordner("wurzel-absage")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).mitBetroffenen(t, [anna, ben], jetzt: "2026-08-19T08:00:00.000Z")) == nil)
        try hinUndZurueck(s, t, v, [{ s.erledigtUmschalten(v) }, { try self.standWaehlen(s, t, ben, .abgelehnt, "2026-08-19", "krank") },
                                    { try self.imBlatt(s, v) { $0.terminpersonen = [anna] } },
                                    { s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Neu" } }])
    }

    @Test("E298 und ⌘Z: Bei gemischten Ständen abgehakt, bringt ⌘Z Annas Tag und Bens „abgesagt“ zurück, statt beide auf „offen“ zu setzen")
    func hakenBeiGemischtenStaenden() async throws {
        let ablage = try ordner("wurzel-gemischt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try mitBen(s, t)
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "da", jetzt: "2026-08-20T08:00:00.000Z")) == nil)
        try hinUndZurueck(s, t, v, [{ s.erledigtUmschalten(v) }, { s.erledigtUmschalten(v) }])
    }

    @Test("Nach dem Abhaken eine Notiz: ⌘Z nimmt den Haken und „stattgefunden“, die Notiz bleibt; ⇧⌘Z setzt beides wieder")
    func notizNachDemHaken() async throws {
        let ablage = try ordner("wurzel-notiz")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        s.erledigtUmschalten(v)
        let tag = try #require(ruecklauf(s, t, anna)).datum
        try standWaehlen(s, t, anna, .erledigt, tag, "mit Notiz")
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false && ruecklauf(s, t, anna)?.stand == .offen && ruecklauf(s, t, anna)?.notiz == "mit Notiz")
        s.wiederholen()
        #expect(vorhaben(s, v)?.erledigt == true && ruecklauf(s, t, anna)?.stand == .erledigt && ruecklauf(s, t, anna)?.notiz == "mit Notiz")
    }

    @Test("Abgehakt, dann ⌘Z bei geschlossener Verwaltung: Es geht, und ⇧⌘Z bei wieder offener setzt Haken und Annas Stand")
    func hakenZurueckOhneVerwaltung() async throws {
        let ablage = try ordner("wurzel-zu")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        s.erledigtUmschalten(v)
        let tresor = try #require(s.tresor)
        s.lernende.schliessen()
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false, "der Haken geht auch ohne Verwaltung zurück")
        _ = s.lernende.oeffnen(mit: tresor, stempel: "probe")
        s.termineAbgleichen()
        #expect((ruecklauf(s, t, anna)?.stand ?? .offen) == .offen, "beim Öffnen folgt der Stand dem Haken")
        s.wiederholen()
        #expect(vorhaben(s, v)?.erledigt == true && ruecklauf(s, t, anna)?.stand == .erledigt)
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false && (ruecklauf(s, t, anna)?.stand ?? .offen) == .offen)
    }

    @Test("BW-RR-02: Anna abgehakt, gegen Ben getauscht und gelöscht: Auch drei ⇧⌘Z setzen Ben nicht auf „stattgefunden“")
    func getauschtGeloeschtUndWiederholt() async throws {
        let ablage = try ordner("wurzel-getauscht")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.erledigtUmschalten(v)
        s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Neu" }
        try imBlatt(s, v) { $0.terminpersonen = [ben] }
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(anna).bestand) == nil)
        for runde in 1...2 {
            for griff in 1...3 { s.widerrufen(); #expect(vorhaben(s, v)?.erledigt == false && (ruecklauf(s, t, ben)?.stand ?? .offen) == .offen, "\(runde), ⌘Z \(griff)") }
            for griff in 1...3 { s.wiederholen(); #expect(vorhaben(s, v)?.erledigt == false && (ruecklauf(s, t, ben)?.stand ?? .offen) == .offen, "\(runde), ⇧⌘Z \(griff)") }
        }
    }

    private func loeschen(_ s: Planungsspeicher, _ t: String, _ v: String) {
        s.vorhabenOeffnen(id: v)
        s.vorhabenLoeschen(v)
        s.rueckfrageBeantworten(true)
        #expect(vorhaben(s, v) == nil && termin(s, t) == nil)
    }

    @Test("Zufällige Handgriffe an Haken, Personen, Ständen, Tagen und Titeln: Jedes ⌘Z und ⇧⌘Z trifft genau die Lage davor", arguments: 1...24)
    func zufaelligeHandgriffe(_ saat: Int) async throws {
        let ablage = try ordner("wurzel-zufall")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let namen = Namenszeilen.lesen("Cramer, Cem").namen
        let mitCem = try #require(s.lernende.bestand)
        #expect(s.lernende.setzen(mitCem.mitPersonen(namen, inGruppe: try #require(mitCem.lerngruppen.first).id, jetzt: mitCem.geaendert).bestand) == nil)
        let alle = try #require(s.lernende.bestand).lernende.map(\.id)
        #expect(alle.count == 3 && alle.contains(anna) && alle.contains(ben))
        var x = UInt64(saat) &* 0x9E37_79B9_7F4A_7C15
        func wurf(_ n: Int) -> Int {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            return Int(x % UInt64(n))
        }
        s.verlauf.leeren()
        var lagen = [lage(s, t, v)]
        for nummer in 1...16 {
            let davor = s.verlauf.zurueck.count
            let jetzige = try #require(termin(s, t)).betroffene
            switch wurf(8) {
            case 0, 1: s.erledigtUmschalten(v)
            case 6: try imBlatt(s, v) { $0.datum = Tag(iso: "2026-08-\(10 + nummer)") }
            case 7:
                loeschen(s, t, v)
                s.widerrufen()
                #expect(lage(s, t, v) == lagen.last, "Saat \(saat), ⌘Z nach dem Löschen")
            case 2: s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Titel \(nummer)" }
            case 3, 4:
                let wahl = alle.filter { _ in wurf(2) == 0 }
                let haken = wurf(3) == 0
                try imBlatt(s, v) {
                    if !wahl.isEmpty { $0.terminpersonen = wahl }
                    if haken { $0.erledigt.toggle() }
                    if wurf(3) == 0 { $0.titel = "Vorhaben \(nummer)" }
                }
            default:
                // Ein Stand im Blatt „Lernende“ ist nur dann ein Schritt der Planung, wenn der Haken folgt.
                let person = jetzige[wurf(jetzige.count)]
                let stand: Rueckmeldestand = [.offen, .erledigt, .abgelehnt][wurf(3)]
                let folgt = jetzige.allSatisfy { ($0 == person ? stand : ruecklauf(s, t, $0)?.stand ?? .offen) == .erledigt }
                if folgt != vorhaben(s, v)?.erledigt { try standWaehlen(s, t, person, stand, stand == .offen ? "" : "2026-08-\(10 + nummer)", "Notiz \(nummer)") }
            }
            if s.verlauf.zurueck.count > davor { lagen.append(lage(s, t, v)) }
        }
        if saat.isMultiple(of: 2) {
            loeschen(s, t, v)
            lagen.append(lage(s, t, v))
        }
        var stelle = lagen.count - 1
        #expect(stelle >= 5 && s.verlauf.zurueck.count == stelle, "genug Schritte: \(stelle)")
        for _ in 1...60 {
            let zurueck = stelle == lagen.count - 1 || (stelle > 0 && wurf(5) < 3)
            if zurueck { s.widerrufen() } else { s.wiederholen() }
            stelle += zurueck ? -1 : 1
            #expect(lage(s, t, v) == lagen[stelle], "Saat \(saat), \(zurueck ? "⌘Z" : "⇧⌘Z") nach Lage \(stelle)")
            #expect(s.meldungen.last?.text.contains("Haken") != true, "der Haken folgt (E2393)")
        }
    }

    @Test("Zufällige Handgriffe an zwei Terminen, auch beide in einem Schritt: Jedes ⌘Z und ⇧⌘Z trifft an beiden die Lage davor", arguments: 1...24)
    func zufaelligeHandgriffeAnZweien(_ saat: Int) async throws {
        let ablage = try ordner("wurzel-zwei")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t1, v1) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.versetzen([try #require(vorhaben(s, v1))], nach: Zellenort(klasse: "k-we", woche: 4), verschieben: false)
        let kopie = try #require(s.planung?.eintraege.first { $0.istTermin && $0.id != v1 })
        let paare = [(t1, v1), (kopie.termin, kopie.id)]
        let alle = [anna, ben]
        func beide() -> [Lage] { paare.map { lage(s, $0.0, $0.1) } }
        var x = UInt64(saat) &* 0xA076_1D64_78BD_642F
        func wurf(_ n: Int) -> Int {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            return Int(x % UInt64(n))
        }
        s.verlauf.leeren()
        var lagen = [beide()]
        func ausUndZurueck(_ griff: () throws -> Void) rethrows {
            try griff()
            s.widerrufen()
            #expect(beide() == lagen.last, "Saat \(saat), ⌘Z gleich danach")
        }
        for nummer in 1...16 {
            let davor = s.verlauf.zurueck.count
            let (t, v) = paare[wurf(2)]
            switch wurf(9) {
            case 0, 1: s.erledigtUmschalten(v)
            case 2: s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Titel \(nummer)" }
            case 3, 4:
                let wahl = [[anna], [ben], alle][wurf(3)]
                let haken = wurf(3) == 0
                try imBlatt(s, v) {
                    $0.terminpersonen = wahl
                    if haken { $0.erledigt.toggle() }
                }
            case 5: ausUndZurueck {
                s.terminkennzeichnungEntfernenFragen(v)
                s.rueckfrageBeantworten(true)
                #expect(termin(s, t) == nil && vorhaben(s, v)?.istTermin == false)
            }
            case 6: ausUndZurueck { loeschen(s, t, v) }
            case 7: s.versetzen([try #require(vorhaben(s, v))], nach: Zellenort(klasse: "k-we", woche: 1 + wurf(8)), verschieben: true)
            default:
                // Beide Termine in einem „Übernehmen“ des Blatts „Lernende“; ein Schritt nur, wenn ein Haken folgt.
                var b = try #require(s.lernende.bestand)
                var folgt = false
                for (tt, vv) in paare {
                    let stand: Rueckmeldestand = [.offen, .erledigt, .abgelehnt][wurf(3)]
                    let betroffene = try #require(termin(s, tt)).betroffene
                    guard (stand == .erledigt) != vorhaben(s, vv)?.erledigt else { continue }
                    for person in betroffene { b = b.mitRuecklauf(tt, person, stand: stand, datum: stand == .offen ? "" : "2026-08-\(10 + nummer)", notiz: "", jetzt: "2026-08-21T08:00:00.000Z") }
                    folgt = true
                }
                if folgt { #expect(s.lernendenUebernehmen(b) == nil) }
            }
            if s.verlauf.zurueck.count > davor { lagen.append(beide()) }
        }
        var stelle = lagen.count - 1
        #expect(stelle >= 4 && s.verlauf.zurueck.count == stelle, "genug Schritte: \(stelle)")
        for _ in 1...60 {
            let zurueck = stelle == lagen.count - 1 || (stelle > 0 && wurf(5) < 3)
            if zurueck { s.widerrufen() } else { s.wiederholen() }
            stelle += zurueck ? -1 : 1
            #expect(beide() == lagen[stelle], "Saat \(saat), \(zurueck ? "⌘Z" : "⇧⌘Z") nach Lage \(stelle)")
            #expect(s.meldungen.last?.text.contains("Haken") != true, "der Haken folgt (E2393)")
        }
    }

    @Test("Zufällige Handgriffe, dann eine Person endgültig gelöscht: Kein ⌘Z und kein ⇧⌘Z ändert den Übrigen ihren Stand", arguments: 1...24)
    func zufaelligeHandgriffeMitLoeschen(_ saat: Int) async throws {
        let ablage = try ordner("wurzel-loeschen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        var x = UInt64(saat) &* 0xD1B5_4A32_D192_ED03
        func wurf(_ n: Int) -> Int {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            return Int(x % UInt64(n))
        }
        s.verlauf.leeren()
        var lagen = [lage(s, t, v)]
        for nummer in 1...10 {
            let davor = s.verlauf.zurueck.count
            switch wurf(4) {
            case 0, 1: s.erledigtUmschalten(v)
            case 2: s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Titel \(nummer)" }
            default: try imBlatt(s, v) { $0.terminpersonen = [[anna], [ben], [anna, ben]][wurf(3)] }
            }
            if s.verlauf.zurueck.count > davor { lagen.append(lage(s, t, v)) }
        }
        // Nur wer gerade nicht am Termin ist, damit der Termin bleibt. Sind beide da, geht Ben vorher heraus.
        if termin(s, t)?.betroffene.count == 2 {
            try imBlatt(s, v) { $0.terminpersonen = [anna] }
            lagen.append(lage(s, t, v))
        }
        let draussen = [anna, ben].first { termin(s, t)?.betroffene.contains($0) == false }
        let fort = try #require(draussen)
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(fort).bestand) == nil)
        var stelle = lagen.count - 1
        for _ in 1...40 {
            guard stelle > 0 || stelle < lagen.count - 1 else { break }
            let zurueck = stelle == lagen.count - 1 || (stelle > 0 && wurf(5) < 3)
            if zurueck { s.widerrufen() } else { s.wiederholen() }
            stelle += zurueck ? -1 : 1
            let jetzt = lage(s, t, v)
            #expect(!jetzt.personen.isEmpty && !jetzt.personen.contains(fort))
            #expect(jetzt.haken == jetzt.personen.allSatisfy { jetzt.staende[$0]?.hasPrefix(Rueckmeldestand.erledigt.rawValue) == true }, "Haken und Stände passen")
            for person in jetzt.personen where lagen[stelle].personen.contains(person) {
                #expect(jetzt.staende[person] == lagen[stelle].staende[person], "Saat \(saat), \(zurueck ? "⌘Z" : "⇧⌘Z") nach Lage \(stelle)")
            }
        }
    }

    @Test("G110-22: Setzte derselbe Schritt den Haken und sagt Anna danach ab, bleibt ihre Absage bei ⌘Z stehen")
    func personZurueckNachNeuemStand() async throws {
        let ablage = try ordner("person-neuer-stand")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        let bens = try #require(ruecklauf(s, t, ben))
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            $0.erledigt = true
        }
        let jetzt = "2026-08-21T08:00:00.000Z"
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).mitRuecklauf(t, anna, stand: .abgelehnt, datum: "2026-08-21", notiz: "krank", jetzt: jetzt)) == nil)
        let annas = try #require(ruecklauf(s, t, anna))
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna, ben] && ruecklauf(s, t, ben) == bens && ruecklauf(s, t, anna) == annas)
        #expect(vorhaben(s, v)?.erledigt == false)
    }

    @Test("G110-22: Kommt niemand zurück, geht auch niemand: Ein Termin ohne Person entsteht auch mit ⌘Z nie (E295)")
    func personGetauschtUndGeloescht() async throws {
        let ablage = try ordner("person-niemand")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        #expect(termin(s, t)?.betroffene == [anna])
        try imBlatt(s, v) { $0.terminpersonen = [ben] }
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(anna).bestand) == nil)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [ben])
    }

    @Test("G110-22: Ohne Verschlüsselung gibt es keine Lernendendaten mehr; ⌘Z nimmt das Vorhaben allein zurück und bleibt nicht hängen")
    func personZurueckOhneVerschluesselung() async throws {
        let ablage = try ordner("person-aus")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try mitBen(s, t)
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            $0.titel = "Elterngespräch neu"
        }
        s.lernende.zurueckstellen()
        #expect(s.lernende.quelle == .aus)
        s.widerrufen()
        #expect(vorhaben(s, v)?.titel == "Elterngespräch" && s.planung?.titel == "Schritt davor")
    }

    @Test("G110-22: Mehrere kommen und gehen: Die Folge der Personen ist nach ⌘Z und ⇧⌘Z wie davor, fremde Rückläufe bleiben")
    func personenwechselInFolge() throws {
        let jetzt = "2026-08-19T08:00:00.000Z"
        var a = Lernendenbestand.leer(planung: "p", schuljahr: "2026/27", jetzt: jetzt)
        a = try #require(a.mitNeuerGruppe(name: "7a", art: .klasse, jetzt: jetzt)).bestand
        let gruppe = try #require(a.lerngruppen.first).id
        a = a.mitPersonen(Namenszeilen.lesen("Muster, Anna\nBeispiel, Ben\nProbe, Cem\nTest, Dana\nVersuch, Emil").namen, inGruppe: gruppe, jetzt: jetzt).bestand
        let p = a.lernende.map(\.id)
        #expect(p.count == 5)
        func anliegen(_ id: String) -> Anliegen {
            Anliegen(id: id, art: .termin, titel: "Gespräch", lerngruppe: "", betroffene: [p[1], p[0], p[3]], datum: "2026-08-20", frist: "",
                     notiz: "", angelegt: jetzt, geaendert: jetzt)
        }
        a.anliegen = [anliegen("m-a"), anliegen("m-b")]
        for (termin, person) in [("m-b", p[1]), ("m-a", p[1]), ("m-a", p[0]), ("m-b", p[0]), ("m-a", p[3])] {
            a = a.mitRuecklauf(termin, person, stand: .abgelehnt, datum: "2026-08-20", notiz: person, jetzt: jetzt)
        }
        let b = a.mitBetroffenen("m-a", [p[0], p[2], p[4]], jetzt: jetzt)
        #expect(b.anliegen[0].betroffene == [p[0], p[2], p[4]])
        let zurueck = try #require(Terminabgleich.Personenwechsel(von: b, nach: a, termin: "m-a"))
        let c = zurueck.angewandt(auf: b, jetzt: jetzt)
        #expect(c.anliegen == a.anliegen, "die Folge wie davor")
        #expect(Set(c.rueckmeldungen) == Set(a.rueckmeldungen) && c.rueckmeldungen.count == a.rueckmeldungen.count)
        #expect(c.rueckmeldungen.filter { $0.anliegen == "m-b" } == a.rueckmeldungen.filter { $0.anliegen == "m-b" }, "der andere Termin unberührt")
        let vor = try #require(Terminabgleich.Personenwechsel(von: c, nach: b, termin: "m-a"))
        #expect(vor.angewandt(auf: c, jetzt: jetzt) == b)
        #expect(Terminabgleich.Personenwechsel(von: a, nach: a, termin: "m-a") == nil)
    }

    @Test("G110-22: Trüge die Datei die Rückläufe nicht mehr, bleibt der Schritt stehen, und die Meldung nennt die Grenze")
    func personZurueckAnDerGrenze() async throws {
        let ablage = try ordner("person-grenze")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        try imBlatt(s, v) { $0.terminpersonen = [anna] }
        var b = try #require(s.lernende.bestand)
        let voll = b
        b.rueckmeldungen += (0..<(Lernendendatei.maxRueckmeldungen - b.rueckmeldungen.count)).map {
            Rueckmeldung(anliegen: "m-x\($0)", lernender: anna, stand: .erledigt, datum: "", notiz: "", geaendert: b.geaendert)
        }
        s.lernende.setzen(b)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna] && s.verlauf.naechsterName == Schrittname.vorhabenAendern)
        let grund = Lernendenbestand.ruecklaufgrenzmeldung(Lernendendatei.maxRueckmeldungen + 1)
        #expect(s.meldungen.contains { $0.text.contains(grund) }, Comment(rawValue: s.meldungen.last?.text ?? "—"))
        s.lernende.setzen(voll)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna, ben])
    }

    @Test("G110-22: Ist die Lernendenverwaltung zu, nimmt ⌘Z nichts zurück und nennt den Grund; danach geht es")
    func personZurueckNurMitVerwaltung() async throws {
        let ablage = try ordner("person-gesperrt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            $0.titel = "Elterngespräch neu"
        }
        let tresor = try #require(s.tresor)
        s.lernende.schliessen()
        let grund = try #require(s.lernende.sperrhinweis)
        s.widerrufen()
        #expect(vorhaben(s, v)?.titel == "Elterngespräch neu" && s.verlauf.naechsterName == Schrittname.vorhabenAendern, "der Schritt bleibt stehen")
        #expect(s.meldungen.last?.text.contains(grund) == true, Comment(rawValue: s.meldungen.last?.text ?? "—"))
        _ = s.lernende.oeffnen(mit: tresor, stempel: "probe")
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna, ben] && vorhaben(s, v)?.titel == "Elterngespräch")
    }

    @Test("E2389: Geht ⇧⌘Z gerade nicht, sagt die Meldung „wiederholen“, bei ⌘Z weiter „zurücknehmen“; der Schritt bleibt stehen")
    func meldungNenntDieRichtung() async throws {
        let ablage = try ordner("richtung")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        try imBlatt(s, v) { $0.terminpersonen = [anna] }
        let tresor = try #require(s.tresor)
        for (vor, wort) in [(false, "zurücknehmen"), (true, "wiederholen")] {
            s.lernende.schliessen()
            let grund = try #require(s.lernende.sperrhinweis)
            if vor { s.wiederholen() } else { s.widerrufen() }
            #expect(s.meldungen.last?.text == "„Vorhaben ändern“ lässt sich gerade nicht \(wort): \(grund)", Comment(rawValue: s.meldungen.last?.text ?? "—"))
            _ = s.lernende.oeffnen(mit: tresor, stempel: "probe")
            #expect(termin(s, t)?.betroffene == (vor ? [anna, ben] : [anna]), "nichts geschehen")
            if vor { s.wiederholen() } else { s.widerrufen() }
            #expect(termin(s, t)?.betroffene == (vor ? [anna] : [anna, ben]), "danach geht es")
        }
    }

    @Test("E2390: Gibt es eine herausgenommene Person nicht mehr, sagt ⌘Z es einmal, mit dem Titel nach dem Schritt und ohne Namen")
    func geloeschtePersonGemeldet() async throws {
        let ablage = try ordner("fehlt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        try imBlatt(s, v) {
            $0.terminpersonen = [anna]
            $0.titel = "Elterngespräch neu"
        }
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        s.widerrufen()
        #expect(termin(s, t)?.betroffene == [anna] && vorhaben(s, v)?.titel == "Elterngespräch")
        #expect(s.meldungen.last?.text == "Eine Person kam nicht in den Termin „Elterngespräch“ zurück: Es gibt sie nicht mehr.",
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(s.meldungen.last?.art == .warnung)
        let zahl = s.meldungen.count
        s.wiederholen()
        s.widerrufen()
        #expect(s.meldungen.count == zahl, "danach fehlt niemand mehr, den der Schritt brächte")
    }

    @Test("E2390: Auch ⇧⌘Z sagt es, und fehlen mehrere, nennt die Meldung ihre Zahl; kommen alle zurück, schweigt sie")
    func mehrereGeloeschteGemeldet() async throws {
        let ablage = try ordner("fehlen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let davor = try #require(s.lernende.bestand)
        let gruppe = try #require(davor.lerngruppen.first).id
        #expect(s.lernende.setzen(davor.mitPersonen(Namenszeilen.lesen("Cramer, Cem").namen, inGruppe: gruppe, jetzt: davor.geaendert).bestand) == nil)
        let cem = try #require(s.lernende.bestand?.lernende.first { ![anna, ben].contains($0.id) }).id
        try imBlatt(s, v) { $0.terminpersonen = [anna, ben, cem] }
        let zahl = s.meldungen.count
        s.widerrufen()
        s.wiederholen()
        #expect(termin(s, t)?.betroffene == [anna, ben, cem] && s.meldungen.count == zahl, "alle da, keine Meldung")
        s.widerrufen()
        #expect(s.lernende.setzen(try #require(s.lernende.bestand).ohnePerson(ben).bestand.ohnePerson(cem).bestand) == nil)
        s.wiederholen()
        #expect(termin(s, t)?.betroffene == [anna])
        #expect(s.meldungen.last?.text == "2 Personen kamen nicht in den Termin „Elterngespräch“ zurück: Es gibt sie nicht mehr.",
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
    }

    @Test("E2393: Ben in „Lernende“ gelöscht, zwei Termine damit abgehakt: ⌘Z sagt in einer Meldung, dass er in beide nicht zurückkam, und schweigt zum Haken")
    func geloeschtAnZweiTerminen() async throws {
        let ablage = try ordner("fehlt-zwei")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try mitBen(s, t)
        s.versetzen([try #require(vorhaben(s, v))], nach: Zellenort(klasse: "k-we", woche: 4), verschieben: false)
        let kopie = try #require(s.planung?.eintraege.first { $0.istTermin && $0.id != v })
        try imBlatt(s, kopie.id) { $0.titel = "Zweites Gespräch" }
        let jetzt = "2026-08-21T08:00:00.000Z"
        #expect(s.lernende.setzen(try #require(s.lernende.bestand)
            .mitRuecklauf(t, anna, stand: .erledigt, datum: "2026-08-20", notiz: "", jetzt: jetzt)
            .mitRuecklauf(kopie.termin, anna, stand: .erledigt, datum: "2026-08-21", notiz: "", jetzt: jetzt)) == nil)
        #expect(s.lernendenUebernehmen(try #require(s.lernende.bestand).ohnePerson(ben).bestand) == nil)
        #expect(vorhaben(s, v)?.erledigt == true && vorhaben(s, kopie.id)?.erledigt == true, "beide Haken folgen")
        let zahl = s.meldungen.count
        s.widerrufen()
        #expect(s.meldungen.dropFirst(zahl).map(\.text) == ["Eine Person kam nicht in 2 Termine zurück: Es gibt sie nicht mehr."],
                Comment(rawValue: "\(s.meldungen.dropFirst(zahl).map(\.text))"))
        #expect(vorhaben(s, v)?.erledigt == true && vorhaben(s, kopie.id)?.erledigt == true, "die Haken bleiben")
        for (tt, tag) in [(t, "2026-08-20"), (kopie.termin, "2026-08-21")] {
            #expect(termin(s, tt)?.betroffene == [anna] && ruecklauf(s, tt, anna)?.stand == .erledigt && ruecklauf(s, tt, anna)?.datum == tag)
        }
    }

    @Test("E2388: Eine Notiz, die nach dem Schritt entfernt wurde, bringt ⌘Z nicht wieder; Stand und Tag kommen zurück")
    func entfernteNotizBleibtFort() async throws {
        let ablage = try ordner("notiz-fort")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        try standWaehlen(s, t, anna, .erledigt, "2026-08-20", "krank")
        #expect(vorhaben(s, v)?.erledigt == true)
        s.erledigtUmschalten(v)
        #expect(ruecklauf(s, t, anna)?.stand == .offen && ruecklauf(s, t, anna)?.notiz == "krank")
        try standWaehlen(s, t, anna, .offen, "", "")
        #expect(ruecklauf(s, t, anna) == nil)
        s.widerrufen()
        let r = try #require(ruecklauf(s, t, anna))
        #expect(r.stand == .erledigt && r.datum == "2026-08-20" && r.notiz.isEmpty, Comment(rawValue: r.notiz))
        s.wiederholen()
        #expect(ruecklauf(s, t, anna) == nil, "offen ohne Notiz steht nicht in der Datei")
    }

    @Test("E2388: War jemand „offen“ mit Notiz und wird sie nach dem Abhaken entfernt, lässt ⌘Z keinen leeren Eintrag in der Datei")
    func offenOhneNotizStehtNichtInDerDatei() async throws {
        let ablage = try ordner("notiz-leer")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        try standWaehlen(s, t, anna, .offen, "", "krank")
        s.erledigtUmschalten(v)
        let gesetzt = try #require(ruecklauf(s, t, anna))
        #expect(gesetzt.stand == .erledigt && gesetzt.notiz == "krank")
        try standWaehlen(s, t, anna, .erledigt, gesetzt.datum, "")
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false && ruecklauf(s, t, anna) == nil)
    }

    @Test("E2388: Trüge die Datei den Stand nicht mehr, bleibt auch ein bloßer Haken stehen, und die Meldung nennt die Grenze")
    func hakenZurueckAnDerGrenze() async throws {
        let ablage = try ordner("haken-grenze")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        s.erledigtUmschalten(v)
        s.erledigtUmschalten(v)
        let frei = try #require(s.lernende.bestand)
        func voll(_ zahl: Int) -> Lernendenbestand {
            var b = frei
            b.rueckmeldungen += (0..<(zahl - b.rueckmeldungen.count)).map {
                Rueckmeldung(anliegen: "m-x\($0)", lernender: anna, stand: .erledigt, datum: "", notiz: "", geaendert: b.geaendert)
            }
            return b
        }
        s.lernende.setzen(voll(Lernendendatei.maxRueckmeldungen))
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false && ruecklauf(s, t, anna) == nil)
        let grund = Lernendenbestand.ruecklaufgrenzmeldung(Lernendendatei.maxRueckmeldungen + 1)
        #expect(s.meldungen.last?.text.contains(grund) == true, Comment(rawValue: s.meldungen.last?.text ?? "—"))
        s.lernende.setzen(frei)
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == true && ruecklauf(s, t, anna)?.stand == .erledigt, "mit Platz geht es")
    }

    @Test("E2388: Lässt sich ein bloßer Haken nicht in die Datei schreiben, spricht die Meldung vom Termin, nicht von Personen")
    func hakenZurueckNichtGeschrieben() async throws {
        let ablage = try ordner("haken-schreiben")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        s.erledigtUmschalten(v)
        // Eine Datei über der Grenze lässt sich nicht schreiben; der Schritt selbst fügt nichts hinzu.
        var b = try #require(s.lernende.bestand)
        b.rueckmeldungen += (0..<(Lernendendatei.maxRueckmeldungen + 3)).map {
            Rueckmeldung(anliegen: "m-x\($0)", lernender: anna, stand: .erledigt, datum: "", notiz: "", geaendert: b.geaendert)
        }
        s.lernende.setzen(b)
        try #require(s.lernende.ungesichert != nil)
        let zahl = s.meldungen.count
        s.widerrufen()
        #expect(vorhaben(s, v)?.erledigt == false && ruecklauf(s, t, anna) == nil)
        let neu = s.meldungen.dropFirst(zahl).map(\.text)
        #expect(neu.count == 1 && neu.first?.hasPrefix("Der Termin ließ sich nicht nachführen") == true, Comment(rawValue: "\(neu)"))
    }

    // ── E2393 (V9, BW8): Was ⌘Z nicht zurückbringt, sagt eine Meldung ──

    private static let ohneHaken = "Das Vorhaben „Elterngespräch“ bleibt ohne Haken: Nicht jede Person des Termins steht auf „stattgefunden“."
    private static let mitHaken = "Das Vorhaben „Elterngespräch“ behält den Haken: Jede Person des Termins steht auf „stattgefunden“."
    private static let nichtNachgefuehrt = "Der Termin ließ sich nicht nachführen: Die Platte ist voll."

    private func neueMeldungen(_ s: Planungsspeicher, _ griff: () throws -> Void) rethrows -> [String] {
        let zahl = s.meldungen.count
        try griff()
        return s.meldungen.dropFirst(zahl).map(\.text)
    }

    /// Betroffene und Stände wie im Blatt „Lernende“ gesetzt und übernommen; der Haken folgt.
    private func staende(_ s: Planungsspeicher, _ termine: [String], _ personen: [(id: String, stand: Rueckmeldestand)]) throws {
        let jetzt = "2026-08-21T08:00:00.000Z"
        var b = try #require(s.lernende.bestand)
        for t in termine {
            b = b.mitBetroffenen(t, personen.map(\.id), jetzt: jetzt)
            for p in personen { b = b.mitRuecklauf(t, p.id, stand: p.stand, datum: p.stand == .offen ? "" : "2026-08-20", notiz: "", jetzt: jetzt) }
        }
        #expect(s.lernendenUebernehmen(b) == nil)
    }

    private func ohnePersonen(_ s: Planungsspeicher, _ personen: [String]) throws {
        let b = try #require(s.lernende.bestand)
        #expect(s.lernendenUebernehmen(personen.reduce(b) { $0.ohnePerson($1).bestand }) == nil)
    }

    /// Eine Kopie des Termins mit demselben Titel, zwei Wochen später.
    private func zweiterTermin(_ s: Planungsspeicher, _ v: String) throws -> (termin: String, vorhaben: String) {
        s.versetzen([try #require(vorhaben(s, v))], nach: Zellenort(klasse: "k-we", woche: 4), verschieben: false)
        let kopie = try #require(s.planung?.eintraege.first { $0.istTermin && $0.id != v })
        return (kopie.termin, kopie.id)
    }

    @Test("E2393: Hat nach dem Herausnehmen des Hakens jemand abgesagt, folgt der Haken ⌘Z nicht, und eine Meldung sagt es; ⇧⌘Z danach schweigt")
    func hakenBleibtAus() async throws {
        let ablage = try ordner("haken-aus")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        try staende(s, [t], [(anna, .erledigt), (ben, .erledigt)])
        #expect(vorhaben(s, v)?.erledigt == true)
        s.aendern(Schrittname.planungstitelAendern) { $0.titel = "Schritt davor" }
        s.erledigtUmschalten(v)
        try standWaehlen(s, t, ben, .abgelehnt, "2026-08-21", "")
        #expect(neueMeldungen(s) { s.widerrufen() } == [Self.ohneHaken], Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(s.meldungen.last?.art == .warnung)
        #expect(vorhaben(s, v)?.erledigt == false && ruecklauf(s, t, anna)?.stand == .erledigt && ruecklauf(s, t, ben)?.stand == .abgelehnt)
        #expect(neueMeldungen(s) { s.wiederholen() }.isEmpty, "ohne Haken wollte ⇧⌘Z ihn")
        #expect(vorhaben(s, v)?.erledigt == false)
        #expect(neueMeldungen(s) { s.widerrufen() } == [Self.ohneHaken], "wieder ohne Wirkung am Haken, wieder gesagt")
        #expect(s.verlauf.naechsterName == Schrittname.planungstitelAendern)
        #expect(neueMeldungen(s) { s.widerrufen() }.isEmpty, "der Schritt davor hat den Haken nicht geändert")
        #expect(vorhaben(s, v)?.erledigt == false)
    }

    @Test("E2393: Auch ⇧⌘Z sagt, dass der Haken nicht folgt; folgt er, schweigen ⌘Z und ⇧⌘Z")
    func hakenBleibtAusBeimWiederholen() async throws {
        let ablage = try ordner("haken-vor")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        try staende(s, [t], [(anna, .offen), (ben, .offen)])
        s.erledigtUmschalten(v)
        #expect(neueMeldungen(s) {
            s.widerrufen()
            s.wiederholen()
            s.widerrufen()
        }.isEmpty)
        try standWaehlen(s, t, ben, .abgelehnt, "2026-08-21", "")
        #expect(neueMeldungen(s) { s.wiederholen() } == [Self.ohneHaken], Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(vorhaben(s, v)?.erledigt == false && ruecklauf(s, t, anna)?.stand == .erledigt)
    }

    @Test("E2393: Ist nach dem Abhaken gelöscht, wer noch offen war, bleibt der Haken bei ⌘Z stehen, und eine Meldung sagt es")
    func hakenBleibtStehen() async throws {
        let ablage = try ordner("haken-steht")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        try staende(s, [t], [(anna, .erledigt), (ben, .offen)])
        s.erledigtUmschalten(v)
        try ohnePersonen(s, [ben])
        #expect(neueMeldungen(s) { s.widerrufen() } == [Self.mitHaken], Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(vorhaben(s, v)?.erledigt == true && ruecklauf(s, t, anna)?.datum == "2026-08-20")
        #expect(neueMeldungen(s) { s.wiederholen() }.isEmpty)
    }

    @Test("E2393: Folgen die Haken zweier Termine einem Schritt nicht, sagt es eine Meldung mit ihrer Zahl", arguments: [false, true])
    func hakenZweierTermine(_ bleibt: Bool) async throws {
        let ablage = try ordner("haken-zwei")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let (t2, v2) = try zweiterTermin(s, v)
        if bleibt {
            try staende(s, [t, t2], [(anna, .erledigt), (ben, .offen)])
            try staende(s, [t, t2], [(anna, .erledigt), (ben, .erledigt)])
            try ohnePersonen(s, [ben])
        } else {
            try staende(s, [t, t2], [(anna, .erledigt), (ben, .erledigt)])
            try staende(s, [t, t2], [(anna, .offen), (ben, .offen)])
            try staende(s, [t, t2], [(anna, .offen), (ben, .abgelehnt)])
        }
        #expect(vorhaben(s, v)?.erledigt == bleibt && vorhaben(s, v2)?.erledigt == bleibt)
        #expect(neueMeldungen(s) { s.widerrufen() } == [bleibt
            ? "2 Vorhaben behalten den Haken: Jede Person ihrer Termine steht auf „stattgefunden“."
            : "2 Vorhaben bleiben ohne Haken: Nicht jede Person ihrer Termine steht auf „stattgefunden“."],
            Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(vorhaben(s, v)?.erledigt == bleibt && vorhaben(s, v2)?.erledigt == bleibt)
    }

    @Test("BW8-R-01: Trägt das Vorhaben keinen Titel, nennt die Meldung zum Haken es „Ohne Titel“ wie die Kachel")
    func hakenOhneTitel() async throws {
        let ablage = try ordner("haken-titel")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        try staende(s, [t], [(anna, .offen), (ben, .offen)])
        try imBlatt(s, v) {
            $0.titel = ""
            $0.erledigt = true
        }
        try #require(vorhaben(s, v)?.titel == "" && vorhaben(s, v)?.erledigt == true)
        s.widerrufen()
        try standWaehlen(s, t, ben, .abgelehnt, "2026-08-21", "")
        #expect(neueMeldungen(s) { s.wiederholen() }
                == ["Das Vorhaben „Ohne Titel“ bleibt ohne Haken: Nicht jede Person des Termins steht auf „stattgefunden“."],
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
    }

    @Test("BW8-R-02: Kommt der Haken erst mit ⌘Z, weil nur noch Personen mit „stattgefunden“ übrig sind, sagt keine Meldung, er bleibe")
    func hakenKommtErst() async throws {
        let ablage = try ordner("haken-kommt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let davor = try #require(s.lernende.bestand)
        let gruppe = try #require(davor.lerngruppen.first).id
        #expect(s.lernendenUebernehmen(davor.mitPersonen(Namenszeilen.lesen("Cramer, Cem").namen, inGruppe: gruppe,
                                                         jetzt: davor.geaendert).bestand) == nil)
        let cem = try #require(s.lernende.bestand?.lernende.first { ![anna, ben].contains($0.id) }).id
        try staende(s, [t], [(anna, .erledigt), (ben, .offen)])
        try imBlatt(s, v) {
            $0.terminpersonen = [anna, ben, cem]
            $0.erledigt = true
        }
        #expect(vorhaben(s, v)?.erledigt == true)
        try standWaehlen(s, t, cem, .offen, "", "")
        try standWaehlen(s, t, cem, .abgelehnt, "2026-08-21", "")
        try ohnePersonen(s, [ben])
        #expect(vorhaben(s, v)?.erledigt == false)
        #expect(neueMeldungen(s) { s.widerrufen() } == [Self.ohneHaken], Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(neueMeldungen(s) { s.widerrufen() }.isEmpty, Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(termin(s, t)?.betroffene == [anna] && vorhaben(s, v)?.erledigt == true, "Anna war da, der Haken folgt")
        #expect(neueMeldungen(s) { s.wiederholen() }.isEmpty, "geht er gerade erst, bleibt er auch nicht aus (BW8-RR-01)")
        #expect(termin(s, t)?.betroffene == [anna, cem] && vorhaben(s, v)?.erledigt == false)
    }

    @Test("BW8-R-04: Fehlt an einem Termin jemand und folgt am anderen der Haken nicht, sagt ⌘Z beides")
    func fehltUndHakenBleibtAus() async throws {
        let ablage = try ordner("fehlt-und-haken")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let (t2, v2) = try zweiterTermin(s, v)
        s.titelSetzen(vorhaben: v2, titel: "Zweites Gespräch")
        try staende(s, [t], [(anna, .erledigt), (ben, .offen)])
        try staende(s, [t2], [(anna, .erledigt)])
        #expect(vorhaben(s, v)?.erledigt == false && vorhaben(s, v2)?.erledigt == true)
        let b = try #require(s.lernende.bestand)
        #expect(s.lernendenUebernehmen(b.mitRuecklauf(t2, anna, stand: .offen, datum: "", notiz: "", jetzt: b.geaendert).ohnePerson(ben).bestand) == nil)
        #expect(vorhaben(s, v)?.erledigt == true && vorhaben(s, v2)?.erledigt == false, "beide Haken in einem Schritt")
        try standWaehlen(s, t2, anna, .abgelehnt, "2026-08-21", "")
        #expect(neueMeldungen(s) { s.widerrufen() }
                == ["Eine Person kam nicht in den Termin „Elterngespräch“ zurück: Es gibt sie nicht mehr.",
                    "Das Vorhaben „Zweites Gespräch“ bleibt ohne Haken: Nicht jede Person des Termins steht auf „stattgefunden“."],
                Comment(rawValue: "\(s.meldungen.suffix(3).map(\.text))"))
    }

    @Test("BW8-R-04: Bleibt in einem Schritt ein Haken aus und einer stehen, sagt ⌘Z beides mit dem Titel")
    func hakenAusUndStehend() async throws {
        let ablage = try ordner("haken-beide")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let (t2, v2) = try zweiterTermin(s, v)
        s.titelSetzen(vorhaben: v2, titel: "Zweites Gespräch")
        try staende(s, [t], [(anna, .erledigt), (ben, .offen)])
        try staende(s, [t2], [(anna, .erledigt)])
        let jetzt = "2026-08-21T08:00:00.000Z"
        #expect(s.lernendenUebernehmen(try #require(s.lernende.bestand)
            .mitRuecklauf(t, ben, stand: .erledigt, datum: "2026-08-20", notiz: "", jetzt: jetzt)
            .mitRuecklauf(t2, anna, stand: .offen, datum: "", notiz: "", jetzt: jetzt)) == nil)
        #expect(vorhaben(s, v)?.erledigt == true && vorhaben(s, v2)?.erledigt == false)
        try ohnePersonen(s, [ben])
        try standWaehlen(s, t2, anna, .abgelehnt, "2026-08-21", "")
        #expect(neueMeldungen(s) { s.widerrufen() }
                == ["Das Vorhaben „Zweites Gespräch“ bleibt ohne Haken: Nicht jede Person des Termins steht auf „stattgefunden“.", Self.mitHaken],
                Comment(rawValue: "\(s.meldungen.suffix(3).map(\.text))"))
    }

    @Test("E2393: Kommt ein gelöschtes Vorhaben mit ⌘Z zurück und gibt es eine Person seines Termins nicht mehr, sagt es die Meldung einmal")
    func geloeschtesVorhabenOhnePerson() async throws {
        let ablage = try ordner("vorhaben-fehlt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        try staende(s, [t], [(anna, .erledigt), (ben, .offen)])
        loeschen(s, t, v)
        #expect(neueMeldungen(s) { s.widerrufen() }.isEmpty, "alle da, keine Meldung")
        s.wiederholen()
        try ohnePersonen(s, [ben])
        #expect(neueMeldungen(s) { s.widerrufen() } == ["Eine Person kam nicht in den Termin „Elterngespräch“ zurück: Es gibt sie nicht mehr."],
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(termin(s, t)?.betroffene == [anna] && vorhaben(s, v)?.erledigt == true, "der Haken folgt den Ständen (Z14a-01)")
        #expect(neueMeldungen(s) {
            s.wiederholen()
            s.widerrufen()
        }.isEmpty, "danach fehlt niemand mehr")
    }

    @Test("E2393: Kommen zwei gelöschte Vorhaben zurück, nennt eine Meldung Personen und Termine; wer an beiden fehlt, zählt einmal", arguments: [1, 3])
    func zweiGeloeschteVorhabenOhnePersonen(_ zahl: Int) async throws {
        let ablage = try ordner("vorhaben-fehlen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        let davor = try #require(s.lernende.bestand)
        let gruppe = try #require(davor.lerngruppen.first).id
        #expect(s.lernendenUebernehmen(davor.mitPersonen(Namenszeilen.lesen("Cramer, Cem\nDietz, Dora").namen, inGruppe: gruppe,
                                                         jetzt: davor.geaendert).bestand) == nil)
        let weitere = try #require(s.lernende.bestand).lernende.map(\.id).filter { $0 != anna && $0 != ben }
        try #require(weitere.count == 2)
        let (t2, v2) = try zweiterTermin(s, v)
        try staende(s, [t], [(anna, .offen), (ben, .offen), (weitere[0], .offen)])
        try staende(s, [t2], [(anna, .offen), (ben, .offen), (weitere[1], .offen)])
        s.auswahl = [v, v2]
        s.auswahlLoeschen()
        s.rueckfrageBeantworten(true)
        #expect(termin(s, t) == nil && termin(s, t2) == nil)
        try ohnePersonen(s, zahl == 1 ? [ben] : [ben] + weitere)
        #expect(neueMeldungen(s) { s.widerrufen() } == ["\(zahl == 1 ? "Eine Person kam" : "3 Personen kamen") nicht in 2 Termine zurück: Es gibt sie nicht mehr."],
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(termin(s, t)?.betroffene.first == anna && termin(s, t2)?.betroffene.first == anna)
    }

    @Test("E2393: Trägt die Platte die Jahresdatei nicht, spricht „Übernehmen“ mit bloßem Haken vom Termin, und kein Schritt sagt denselben Satz zweimal")
    func nichtNachgefuehrtEinmal() async throws {
        let ablage = try ordner("platte-voll")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, ben) = try personen(s)
        s.lernende.schreibsperre = { "die Platte ist voll" }
        defer { s.lernende.schreibsperre = nil }
        // Die Störung steht schon; ihre eigene Meldung kommt je Störung nur einmal.
        s.lernende.setzen(try #require(s.lernende.bestand))
        try #require(s.lernende.ungesichert != nil)
        #expect(try neueMeldungen(s) { try imBlatt(s, v) { $0.erledigt.toggle() } } == [Self.nichtNachgefuehrt],
                Comment(rawValue: s.meldungen.last?.text ?? "—"))
        #expect(neueMeldungen(s) { s.vorhabenVerschieben(v, klasse: "k-we", woche: 3) } == [Self.nichtNachgefuehrt],
                "der nächste Handgriff nach „Übernehmen“ sagt es wieder")
        #expect(try neueMeldungen(s) {
            try imBlatt(s, v) {
                $0.erledigt.toggle()
                $0.titel = "Gespräch"
            }
        } == [Self.nichtNachgefuehrt], "Titel und Haken in einem „Übernehmen“")
        #expect(neueMeldungen(s) { s.widerrufen() } == [Self.nichtNachgefuehrt], "Titel und Haken in einem ⌘Z")
        #expect(neueMeldungen(s) { s.wiederholen() } == [Self.nichtNachgefuehrt])
        #expect(neueMeldungen(s) {
            s.aendern(Schrittname.titelAendern) { p in
                if let i = p.eintraege.firstIndex(where: { $0.id == v }) { p.eintraege[i].titel = "Neuer Titel" }
            }
        } == [Self.nichtNachgefuehrt], "der nächste Handgriff sagt es wieder")
        #expect(try neueMeldungen(s) { try imBlatt(s, v) { $0.terminpersonen = [anna, ben] } }
                == ["Die Personen des Termins ließen sich nicht schreiben: Die Platte ist voll."], "geänderte Personen wie bisher")
        #expect(termin(s, t)?.betroffene == [anna, ben], "die Sitzung trägt es")
    }

    // ── G110-25 (seit 3.0.2, E2384): Die Rückfrage beim Kürzen nennt die Termine ──

    @Test("G110-25 (E2384): Beim Kürzen nennt die Rückfrage Vorhaben und Termine in den fünf Wortlauten; ⌘Z bringt beide")
    func kuerzenNenntTermine() async throws {
        let ablage = try ordner("kuerzen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let (s, t, v) = try await speicher(ablage)
        let (anna, _) = try personen(s)
        let start = try #require(s.planung?.start)
        func frage() throws -> String {
            s.offenerDialog = .einstellungen
            s.einstellungenUebernehmen(start: start, wochen: 2, ersterSchultag: nil)
            let text = try #require(s.rueckfrage?.text)
            #expect(s.rueckfrage?.bestaetigung == "Entfernen")
            s.rueckfrageBeantworten(false)
            s.offenerDialog = nil
            return text
        }
        func dazu(_ titel: String, termin: Bool) throws {
            s.vorhabenOeffnen(klasse: "k-we", woche: 3)
            var e = try #require(s.vorhabenDialog)
            e.titel = titel
            if termin {
                e.datum = Tag(iso: "2026-08-26")
                e.termin = true
                e.terminpersonen = [anna]
            }
            s.vorhabenSichernFragen(e)
            #expect(s.planung?.eintraege.contains { $0.titel == titel && $0.istTermin == termin } == true)
        }
        #expect(try frage() == "1 Vorhaben liegt hinter der neuen letzten Woche und wird entfernt.\n\nMit dem Vorhaben wird auch "
                + "sein Termin in der Lernendenverwaltung gelöscht.\n\nFortfahren?")
        try dazu("Ausflug", termin: false)
        #expect(try frage() == "2 Vorhaben liegen hinter der neuen letzten Woche und werden entfernt.\n\nMit ihnen wird auch ein "
                + "Termin in der Lernendenverwaltung gelöscht.\n\nFortfahren?")
        try dazu("Hospitation", termin: true)
        #expect(try frage() == "3 Vorhaben liegen hinter der neuen letzten Woche und werden entfernt.\n\nMit ihnen werden auch 2 "
                + "Termine in der Lernendenverwaltung gelöscht.\n\nFortfahren?")
        // „Entfernen“: Vorhaben und Termine gehen, ⌘Z bringt beide.
        s.offenerDialog = .einstellungen
        s.einstellungenUebernehmen(start: start, wochen: 2, ersterSchultag: nil)
        s.rueckfrageBeantworten(true)
        #expect(s.planung?.wochen == 2 && vorhaben(s, v) == nil && termin(s, t) == nil)
        s.widerrufen()
        #expect(s.planung?.wochen == 10 && vorhaben(s, v)?.termin == t && termin(s, t) != nil)
        // Ohne Termin wie bisher, bei einem Vorhaben in der Einzahl.
        s.planung?.eintraege.removeAll { $0.titel != "Ausflug" }
        #expect(try frage() == "1 Vorhaben liegt hinter der neuen letzten Woche und wird entfernt. Fortfahren?")
        try dazu("Lesenacht", termin: false)
        #expect(try frage() == "2 Vorhaben liegen hinter der neuen letzten Woche und werden entfernt. Fortfahren?")
    }
}

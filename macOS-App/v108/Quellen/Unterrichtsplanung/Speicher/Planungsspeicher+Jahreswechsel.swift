// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// ── Der Schuljahreswechsel (v80, E246, E271, E275, E277) ──────────────────
extension Planungsspeicher {

    /// „Neue Planung“ über einer bisherigen: Ohne eingeschaltete
    /// Verschlüsselung gibt es kein Archiv — die App sagt das vorher und
    /// bietet an, sie zuerst einzuschalten (E275). Mit Verschlüsselung oder
    /// ohne bisherige Planung wird gleich angelegt.
    func neuePlanungFragen(ort: Rueckfrageort = .hauptansicht, _ anlegen: @escaping @MainActor () -> Void) {
        guard tresor == nil, let bisherige = planung else {
            anlegen()
            return
        }
        // Das Blatt „Verschlüsselung“ löst „Neue Planung“ ab; dessen Eingaben gehen (E302, W3-04).
        fragen("Die bisherige Planung „\(bisherige.titel)“ wird nur bei eingeschalteter Verschlüsselung archiviert; "
               + "ohne sie ersetzt die neue Planung die bisherige wie gewohnt. Wird zuerst die Verschlüsselung "
               + "eingerichtet, beginnt das Anlegen der neuen Planung von vorn, und die bisherigen Eingaben werden nicht "
               + "übernommen.\n\nZuerst die Verschlüsselung einrichten oder ohne Archiv fortfahren?",
               bestaetigung: "Ohne Archiv fortfahren", gefahr: true, ort: ort,
               weitere: "Verschlüsselung einrichten …",
               beiWeitere: { [weak self] in self?.dialogOeffnen(.verschluesselung) },
               nachDemSchliessen: true, handlung: anlegen)
    }

    /// Die Personen der Jahresdatei — vor einem Wechsel gemerkt.
    var lernendenKennungen: Set<String> { Set(lernende.bestand?.lernende.map(\.id) ?? []) }

    /// Nach einem gelungenen Wechsel: Wen die neue Jahresdatei nicht trägt, lässt
    /// seine Tische los, der Name bleibt (E304, Z14c-04). Gerufen nach dem
    /// Umschreiben bzw. Aufräumen der Sitzpläne (Z14c-10). Nur Pläne der Klassen der
    /// Planung — verwaiste, deren Rettungskopie scheiterte, bleiben (Z-AS5a-10).
    func bindungenNachWechselLoesen(_ bisherige: Set<String>) {
        sitzplaene.bindungenLoesen(bisherige.subtracting(lernendenKennungen),
                                   in: planung.map { Set($0.klassen.map(\.id)) })
        // E765: An einer Zeile, an der nur Lerngruppen ohne Mitglieder hängen, lassen alle Tische los — auch die Personen,
        // die anderswo mitkommen; Namen und Tischordnung bleiben, still wie oben. Gemischte Zeilen bleiben, wie sie sind.
        guard let planung, let bestand = lernende.bestand else { return }
        let zeilen = bestand.zeilenNurOhneMitglieder(planung: planung.erstellt).intersection(planung.klassen.map(\.id))
        guard !zeilen.isEmpty else { return }
        sitzplaene.bindungenLoesen(sitzplaene.gebundene(in: zeilen), in: zeilen)
    }

    /// „Archivieren und öffnen“ im Blatt „Neues Schuljahr öffnen“ (E305) —
    /// `ziele`: Name und Zeilen je Gruppe (E308, E310, E649); `ohneMitglieder`: die Gruppen mit dem Schalter „mit
    /// Mitgliedern“ aus (E699, E708) — das Blatt gibt die Menge immer mit, leer nur ohne Blatt (wie bisher alle mit).
    func schuljahrOeffnen(gruppen: Set<String>, ziele: [String: Gruppenziel] = [:], ohneMitglieder: Set<String>) {
        guard let wechsel = schuljahrwechsel else { return }
        schuljahrwechsel = nil
        if offenerDialog == .schuljahrOeffnen { offenerDialog = nil }
        wechsel.oeffnen(gruppen, ziele, ohneMitglieder)
    }

    /// Das Schuljahr der Jahresdatei — ohne Eintrag das der Planung (E307).
    var bisherigesSchuljahr: String {
        if let s = lernende.bestand?.schuljahr, !s.isEmpty { return s }
        return planung.map { Lernendenbestand.schuljahr(fuer: $0.start) } ?? ""
    }

    /// Die Stufen vom bisherigen Schuljahr zur ersten Woche einer neuen Planung — dieselbe Zahl für „Neue Planung“, das Blatt
    /// „Neues Schuljahr öffnen“ und den Wechsel selbst (Z-R2A2N2-04).
    func stufen(zu beginn: Tag) -> Int {
        Hochstufung.stufen(von: bisherigesSchuljahr, beginn: beginn)
    }

    /// Die Lerngruppen, die ins neue Schuljahr wählbar sind — in der Folge,
    /// in der die Blätter sie zeigen und die Zuteilung sie bedient (E311).
    var lerngruppenZurWahl: [Lerngruppe] {
        // Eindeutig: Bei gleichem Namen entscheidet die Folge, wer eine Zeile bekommt.
        (lernende.bestand?.lerngruppen ?? []).filter { $0.archiviert.isEmpty }.sorted(by: Lerngruppe.vorgehen)
    }

    /// Was das Blatt „Neues Schuljahr öffnen“ zum Hochstufen und Zuordnen
    /// braucht (E307–E311): die Schuljahre und Stufen, die Zeilen der
    /// geöffneten Planung, je Gruppe die übernommenen Zeilen (E277, E650) und
    /// die Gruppen, die mitkommen, weil sich eine Zeile findet (E657) — mit den
    /// Namen, die der Schalter vorgibt.
    func hochstufungsvorgabe(zu geladen: Planung, zuordnung: [String: String]) -> Schuljahrwechsel.Vorgabe {
        let bisher = bisherigesSchuljahr
        let neu = Lernendenbestand.schuljahr(fuer: geladen.start)
        let stufen = self.stufen(zu: geladen.start)
        let gruppen = lerngruppenZurWahl
        let zeilen = geladen.klassen.map { Hochstufung.Zeile($0) }
        let herkunft = lernende.bestand?.planung ?? ""
        var uebernommen: [String: [String]] = [:]
        var namen: [String: String] = [:]
        for g in gruppen {
            let folge = Hochstufung.uebernommeneZeilen(g, planung: herkunft, zuordnung: zuordnung)
            if !folge.isEmpty { uebernommen[g.id] = folge }
            namen[g.id] = Hochstufung.name(g.name, um: stufen)
        }
        let zuteilung = Hochstufung.zuteilung(gruppen, namen: namen, uebernommen: uebernommen, zeilen: zeilen,
                                              gewaehlt: [:])
        return .init(bisherigesSchuljahr: bisher, neuesSchuljahr: neu, stufen: stufen, zeilen: zeilen,
                     uebernommen: uebernommen, mitkommend: Hochstufung.mitkommend(zuteilung))
    }

    /// „Abbrechen“ im Blatt „Neues Schuljahr öffnen“: Nichts geschieht (E305).
    func schuljahrOeffnenAbbrechen() {
        schuljahrwechsel = nil
        if offenerDialog == .schuljahrOeffnen { offenerDialog = nil }
    }

    /// Die Lerngruppen, die ohne eigene Wahl mitgehen: die, deren Zeile der
    /// laufenden Planung übernommen wird (E271) — wenn das Blatt keine Wahl mitgibt.
    func lerngruppenDerUebernahme(_ zuordnung: [String: String]) -> Set<String> {
        lerngruppenVorgabe(fuerZeilen: Set(zuordnung.keys))
    }

    /// Die Gruppen, deren Zeile übernommen wird (E271) — nur für Aufrufe ohne
    /// Wahl aus einem Blatt (etwa Prüfungen); ein eigener, anderer Weg als E657,
    /// dem die Blätter folgen.
    func lerngruppenVorgabe(fuerZeilen zeilen: Set<String>) -> Set<String> {
        guard let bestand = lernende.bestand else { return [] }
        return Set(bestand.lerngruppen.filter { gruppe in
            gruppe.archiviert.isEmpty
                && gruppe.zeilen.contains { $0.planung == bestand.planung && zeilen.contains($0.klasseId) }
        }.map(\.id))
    }

    /// Zeilen zweier Planungen, die zueinander passen — gleicher Name, gleiches
    /// Fach, gleiche Art, und nur eindeutige Paare. Für ⌘O, wo keine Übernahme
    /// die Zuordnung liefert (E277).
    static func zuordnungNachNamen(von alt: Planung, zu neu: Planung) -> [String: String] {
        func schluessel(_ k: Klasse) -> String {
            [k.name, k.fach, k.art.rawValue].map { $0.lowercased() }.joined(separator: "\u{1F}")
        }
        var neuNach: [String: [String]] = [:]
        for k in neu.klassen { neuNach[schluessel(k), default: []].append(k.id) }
        var altNach: [String: [String]] = [:]
        for k in alt.klassen { altNach[schluessel(k), default: []].append(k.id) }
        var zuordnung: [String: String] = [:]
        for (s, alte) in altNach where alte.count == 1 {
            if let neue = neuNach[s], neue.count == 1 { zuordnung[alte[0]] = neue[0] }
        }
        return zuordnung
    }

    /// Der Schuljahreswechsel (E246): Die bisherige Planung geht samt ihrer
    /// Jahresdatei ins Archiv, `neue` wird die Planung, die neue Jahresdatei
    /// trägt die gewählten Gruppen (E271) — Planung, Jahresdatei und Archiv in
    /// **einem** Übergang (`jahreswechsel`), alle oder keine. Die Generation
    /// nimmt die Planung aus der Sitzung; misslingt der Übergang, kehrt die
    /// bisherige zurück. Nur mit eingeschalteter Verschlüsselung. `nil`: gelungen.
    /// `ohneMitglieder`: die gewählten Gruppen, die ohne Mitglieder mitkommen (E699, E708, E763, E764).
    func jahreswechsel(zu neue: Planung, zuordnung: [String: String], gruppen: Set<String>,
                       ziele: [String: Gruppenziel] = [:], ohneMitglieder: Set<String>) -> String? {
        guard let tresor, let alt = planung else { return "keine verschlüsselte Planung geladen" }
        if let grund = schutzuebergangGesperrt { return grund }
        guard lernende.schreibbar else {
            return (lernende.sperrhinweis ?? "die Lernendenverwaltung ist nicht offen").ohneSchlusspunkt
        }
        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        let stempel = Zeitrechnung.dateistempel()
        let archiv: Archivbestand
        switch lernende.archivLesen(stempel: stempel) {
        case .gelesen(_, let bilanz, nil) where bilanz.zuBewahren:
            // Bereinigt oder aus einer älteren Fassung gelesen, das Original aber nicht bewahrt (E472, E970) — kein
            // Wechsel darüber (Z-AV10-01, E456).
            return "das Original des Archivs ist noch nicht bewahrt"
        case .gelesen(let gelesen, _, _): archiv = gelesen
        case .nichtLesbar(let grund): return "das Archiv lässt sich nicht lesen\(grund.alsGrund)"
        }
        let bisherige = lernende.bestand
        let neuesArchiv = archiv.mitJahr(planung: alt, lernende: bisherige, jetzt: jetzt)
        // Die Termine: beim echten Wechsel ab dem neuen Schuljahr, bei einer anderen oder früheren Planung nur offene (E830) —
        // die Stufen dieselben wie in den Blättern (`stufen(zu:)`).
        let schuljahr = Lernendenbestand.schuljahr(fuer: neue.start)
        let stufen = self.stufen(zu: neue.start)
        let neuesJahr = (bisherige ?? .leer(planung: alt.erstellt, schuljahr: "", jetzt: jetzt))
            .neuesJahr(gruppen: gruppen, zuordnung: zuordnung, planung: neue.erstellt,
                       schuljahr: schuljahr, termine: Lernendenbestand.terminwahl(stufen: stufen), jetzt: jetzt,
                       ziele: ziele, zeilen: neue.klassen, ohneMitglieder: ohneMitglieder)
        var dateien: [String: Uebergangsdienst.Inhalt] = [:]
        // Solange die Jahresdatei auf der Platte ungelesen ist, wirft der Dienst hier mit dem Grund (R102-W1-01): Der
        // Wechsel ersetzte sie sonst durch eine leere und trüge das alte Jahr ohne seine Lernenden ins Archiv.
        do {
            dateien[sicherung.ablage.lernende.lastPathComponent] = .daten(try lernende.jahresdatei(neuesJahr))
            dateien[sicherung.ablage.archiv.lastPathComponent] = .daten(try lernende.archivdatei(neuesArchiv))
        } catch {
            return error.localizedDescription.ohneSchlusspunkt
        }
        // Die neue Planung in die Sitzung — die Generation nimmt sie von dort. Vorläufig:
        // Scheitert der Wechsel, gilt die bisherige samt ihrem Verlauf (W2-09).
        planungVorlaeufigSetzen(neue)
        if let grund = jahreswechselEinsetzen(tresor: tresor, dateien: dateien) {
            planungVorlaeufigSetzen(alt)
            return grund
        }
        schauplatzGewechselt()
        let jahresdatei: Int = if case .daten(let d)? = dateien[sicherung.ablage.lernende.lastPathComponent] { d.count } else { 0 }
        lernende.nachJahreswechsel(neuesJahr, groesse: jahresdatei)
        sitzplaene.nachJahreswechsel()
        // Ab 90 % der Grenze des Archivs die Warnung (E978, BB4) — das nächste Schuljahr nähme es sonst nicht mehr auf.
        if case .daten(let archiv)? = dateien[sicherung.ablage.archiv.lastPathComponent],
           let warnung = Lernendendienst.archivwarnung(archiv.count, ab: lernende.archivwarnschwelle) {
            melden(warnung, .warnung)
        }
        return nil
    }

    /// Vorbereiten, Übergeben, Einsetzen — derselbe Übergabestand wie beim
    /// Schutz, unter demselben Schlüssel. `nil`: Die Marke liegt, der neue
    /// Stand gilt (ein unvollendetes Einsetzen vollendet jeder Anlass).
    private func jahreswechselEinsetzen(tresor: Tresor, dateien: [String: Uebergangsdienst.Inhalt]) -> String? {
        var alle = dateien
        let generation: (dateien: [String: Data], bilanz: Ablage.Nebendateienbilanz, nummer: Int, stand: String, abdruck: Data)
        do {
            generation = try sicherung.generationErzeugen(neu: tresor, alter: tresor)
        } catch {
            // Dieselben Gründe wie beim Wechsel der Verschlüsselung (W7-23; nach E1654 für alle Orte, E1775, E1776).
            return switch error {
            case .vorschau: "in einer Vorschau schreibt die App nichts"
            case .nichtsZuSchreiben: "keine Planung geladen"
            case .gesperrt: "die Ablage ist gesperrt, weil noch ein unlesbarer Stand im Weg liegt"
            case .schreiben(let text): text
            }
        }
        for (name, daten) in generation.dateien { alle[name] = .daten(daten) }
        let dienst = sicherung.uebergang
        if let grund = dienst.vorbereiten(.jahreswechsel, kennung: tresor.kennung, stempel: Zeitrechnung.dateistempel(),
                                          dateien: alle) {
            return "der neue Stand ließ sich nicht anlegen\(grund.alsGrund)"
        }
        if let grund = dienst.uebergeben() {
            dienst.verwerfen()
            return "die Übergangsdatei ließ sich nicht schreiben\(grund.alsGrund)"
        }
        if case .unvollendet(let grund) = sicherung.uebergangEinsetzen(nummer: generation.nummer, stand: generation.stand,
                                                                        abdruck: generation.abdruck) {
            // RS-C8 (A22, E1880): Der Satz verbindet „Schuljahreswechsel“ und „Übergang“ — die Werkzeugleiste nennt
            // dieselbe Störung „Übergang“.
            melden("Die App hat noch nicht alle Dateien des Schuljahreswechsels eingesetzt\(grund.alsGrund). Bis "
                   + "dieser Übergang eingesetzt ist, ruht die Autosicherung. Die App versucht es bei jedem Schreiben erneut "
                   + "und vollendet den Übergang spätestens beim nächsten Start.", .warnung)
        }
        return nil
    }
}

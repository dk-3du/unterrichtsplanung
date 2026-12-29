// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// ── Termin ↔ Vorhaben (v80, E291, E293) ───────────────────────────────────
//
// Ein Termin der Lernendenverwaltung kann ein Vorhaben in der Planung haben.
// Das Vorhaben trägt nur die Kennung des Termins (`Vorhaben.termin`), nie
// einen Namen; der Termin den Rückverweis auf sein Vorhaben. Tag, Uhrzeit,
// Titel und Stand („stattgefunden“ ↔ Haken „Durchgeführt“) laufen in beide
// Richtungen synchron: Was in der Planung geändert wird, zieht der Termin nach
// (`ausPlanung`); was im Blatt „Lernende“ geändert wird, zieht beim
// „Übernehmen“ das Vorhaben nach (`inPlanung`). Gelöscht gehen immer beide.
// Reines Modell ohne AppKit.

enum Terminabgleich {

    /// Die Spalte eines Tags in der Planung — `nil` außerhalb.
    static func woche(von tag: Tag, in planung: Planung) -> Int? {
        let tage = planung.start.montagDerWoche.tageBis(tag)
        guard tage >= 0, tage / 7 < planung.wochen else { return nil }
        return tage / 7
    }

    /// Die Zeile, die der Bogen vorschlägt (E291): die Klassenleitung, deren
    /// Lerngruppe die Person führt — sonst „Weiteres“; gibt es beides nicht, keine.
    static func vorbelegteZeile(fuer person: String, planung: Planung, bestand: Lernendenbestand) -> String? {
        let leitung = planung.klassen.first { k in
            k.art == .klassenleitung && bestand.lerngruppen.contains {
                $0.archiviert.isEmpty && $0.mitglieder.contains(person)
                    && $0.zeilen.contains(Zeilenbindung(planung: planung.erstellt, klasseId: k.id))
            }
        }
        return (leitung ?? planung.klassen.first { $0.art == .weiteres })?.id
    }

    /// Termin-Kennung → Vorhaben: die Verbindungen dieser Planung.
    static func verbunden(_ planung: Planung) -> [String: Vorhaben] {
        var aus: [String: Vorhaben] = [:]
        for v in planung.eintraege where v.istTermin && aus[v.termin] == nil { aus[v.termin] = v }
        return aus
    }

    /// Der Tag eines Zeitstempels als ISO-Tag — für den Stand, den ein Haken setzt.
    private static func tag(aus jetzt: String) -> String {
        Zeitrechnung.zeitpunkt(aus: jetzt).map { Tag($0).iso } ?? Tag.heute.iso
    }

    // ── Planung → Jahresdatei ─────────────────────────────────────────────

    /// Ob alle Betroffenen eines Termins „stattgefunden“ haben — so steht der
    /// Haken seines Vorhabens (E293); ohne Betroffene nie.
    static func stattgefunden(_ a: Anliegen, _ verzeichnis: Lernendenverzeichnis) -> Bool {
        !a.betroffene.isEmpty && a.betroffene.allSatisfy { verzeichnis.stand(a.id, $0) == .erledigt }
    }

    /// Jeder Termin mit Vorhaben in dieser Planung folgt ihm: Tag, Uhrzeit,
    /// Titel, Rückverweis. Vom Haken wirkt nur sein Wechsel (E298): Stimmt er
    /// mit „alle stattgefunden“ überein, bleiben die Stände, auch gemischte.
    /// Weicht er ab, hat die Planung ihn gesetzt — dann haben alle
    /// stattgefunden — oder genommen — dann wird „stattgefunden“ wieder
    /// „offen“ („abgesagt“ bleibt). Eine Jahresdatei einer anderen Planung bleibt unberührt.
    static func ausPlanung(_ planung: Planung, _ bestand: Lernendenbestand, jetzt: String) -> Lernendenbestand {
        guard bestand.planung == planung.erstellt else { return bestand }
        let verbunden = verbunden(planung)
        guard !verbunden.isEmpty else { return bestand }
        var neu = bestand
        for stelle in neu.anliegen.indices {
            let alt = neu.anliegen[stelle]
            guard alt.art == .termin, let v = verbunden[alt.id] else { continue }
            var a = alt
            if let tag = v.datum { a.datum = tag.iso }
            a.uhrzeit = v.terminzeit
            let titel = Lernendenbestand.zeile(v.titel, Lernendendatei.maxTitel)
            if !titel.isEmpty { a.titel = titel }
            a.planung = planung.erstellt
            a.vorhaben = v.id
            if a != alt {
                a.geaendert = jetzt
                neu.anliegen[stelle] = a
            }
            guard v.erledigt != stattgefunden(a, Lernendenverzeichnis(neu)) else { continue }
            neu = mitHaken(v.erledigt, a, neu, jetzt: jetzt)
        }
        if neu != bestand { neu.geaendert = jetzt }
        return neu
    }

    /// Was ein Haken an einem Termin bewirkt (E298): Gesetzt haben alle
    /// stattgefunden, genommen wird „stattgefunden“ wieder „offen“
    /// („abgesagt“ bleibt). Die Notizen bleiben.
    static func mitHaken(_ erledigt: Bool, _ a: Anliegen, _ bestand: Lernendenbestand, jetzt: String) -> Lernendenbestand {
        var neu = bestand
        let verzeichnis = Lernendenverzeichnis(bestand)
        for person in a.betroffene {
            let rueck = verzeichnis.rueckmeldung(a.id, person)
            let stand = rueck?.stand ?? .offen
            if erledigt, stand != .erledigt {
                neu = neu.mitRuecklauf(a.id, person, stand: .erledigt, datum: tag(aus: jetzt), notiz: rueck?.notiz ?? "",
                                       jetzt: jetzt)
            } else if !erledigt, stand == .erledigt {
                neu = neu.mitRuecklauf(a.id, person, stand: .offen, datum: "", notiz: rueck?.notiz ?? "", jetzt: jetzt)
            }
        }
        return neu
    }

    /// Den Haken eines Termins legt ⌘Z oder ⇧⌘Z nur zurück, wenn der Schritt ihn geändert hat (seit 3.0.2, G110-22): wenn er in
    /// `ziel` und in `gegenueber`, den beiden Aufnahmen des Schritts, verschieden steht. Sonst bleibt er wie in `jetzt`. Eine
    /// Aufnahme weiß nicht, dass eine Person inzwischen gelöscht ist und der Haken seither den Ständen der übrigen folgt; ihr
    /// alter Haken überschriebe diese Stände (`ausPlanung`).
    static func mitStehendemHaken(_ ziel: Planung, gegenueber: Planung, jetzt: Planung?) -> Planung {
        guard let jetzt else { return ziel }
        let (andere, stehende) = (verbunden(gegenueber), verbunden(jetzt))
        var neu = ziel
        for stelle in neu.eintraege.indices where neu.eintraege[stelle].istTermin {
            let v = neu.eintraege[stelle]
            guard let a = andere[v.termin], a.erledigt == v.erledigt,
                  let s = stehende[v.termin], s.id == v.id, s.erledigt != v.erledigt else { continue }
            neu.eintraege[stelle].erledigt = s.erledigt
        }
        return neu
    }

    /// Termine mit Rückverweis auf diese Planung, deren Vorhaben fehlt oder
    /// nicht mehr auf sie zeigt — etwa nach einer Bearbeitung ohne offene Verwaltung.
    static func verwaiste(_ planung: Planung, _ bestand: Lernendenbestand) -> [String] {
        guard bestand.planung == planung.erstellt else { return [] }
        let verbunden = verbunden(planung)
        return bestand.anliegen.filter { a in
            a.art == .termin && a.planung == planung.erstellt && !a.vorhaben.isEmpty && verbunden[a.id]?.id != a.vorhaben
        }.map(\.id)
    }

    /// Den Rückverweis lösen — der Termin bleibt.
    static func ohneRueckverweis(_ ids: [String], _ bestand: Lernendenbestand) -> Lernendenbestand {
        guard !ids.isEmpty else { return bestand }
        let menge = Set(ids)
        var neu = bestand
        for stelle in neu.anliegen.indices where menge.contains(neu.anliegen[stelle].id) {
            neu.anliegen[stelle].planung = ""
            neu.anliegen[stelle].vorhaben = ""
        }
        return neu
    }

    // ── Jahresdatei → Planung (beim „Übernehmen“ des Blatts) ─────────────

    struct Uebertrag: Equatable, Sendable {
        var planung: Planung
        /// Die Jahresdatei mit den Rückverweisen neuer Vorhaben.
        var bestand: Lernendenbestand
        /// Termine, die im Blatt gelöscht wurden und ihr Vorhaben mitnahmen.
        var entfernt: [String]
        /// Termine, deren Tag außerhalb der Planung liegt — ohne neues Vorhaben
        /// bzw. mit dem Tag ihres bestehenden Vorhabens.
        var ausserhalb: Int
    }

    /// Was das Blatt zwischen `vorher` und `nachher` an Terminen geändert hat,
    /// in der Planung: Gelöschte nehmen ihr Vorhaben mit; Verbundene ziehen ihr
    /// Vorhaben nach (Tag samt Woche, Uhrzeit, Titel, Haken); neue Termine mit
    /// Wunsch (Kennung → Zeile) bekommen ihr Vorhaben.
    static func inPlanung(_ planung: Planung, vorher: Lernendenbestand, nachher: Lernendenbestand,
                          wuensche: [String: String], jetzt: String) -> Uebertrag {
        var p = planung
        var b = nachher
        var entfernt: [String] = []
        var ausserhalb = 0
        guard nachher.planung == planung.erstellt else {
            return Uebertrag(planung: planung, bestand: nachher, entfernt: [], ausserhalb: 0)
        }
        let bleiben = Set(nachher.anliegen.map(\.id))
        for a in vorher.anliegen where a.art == .termin && !bleiben.contains(a.id) && p.eintraege.contains(where: { $0.termin == a.id }) {
            p.eintraege.removeAll { $0.termin == a.id }
            entfernt.append(a.id)
        }
        let verzeichnis = Lernendenverzeichnis(nachher)
        var belegt = Set(p.eintraege.map(\.id))
        for stelle in b.anliegen.indices where b.anliegen[stelle].art == .termin {
            let a = b.anliegen[stelle]
            let stattgefunden = Self.stattgefunden(a, verzeichnis)
            if let i = p.eintraege.firstIndex(where: { $0.termin == a.id }) {
                var v = p.eintraege[i]
                if let tag = Tag(iso: a.datum), tag != v.datum {
                    if let woche = woche(von: tag, in: p) {
                        v.woche = woche
                        v.datum = tag
                    } else {
                        // Außerhalb der Planung behält der Termin den Tag seines
                        // Vorhabens — sonst nähme ihn der nächste Abgleich still zurück (W1-03).
                        ausserhalb += 1
                        if let alt = v.datum { b.anliegen[stelle].datum = alt.iso }
                    }
                }
                v.terminzeit = a.uhrzeit
                v.titel = a.titel
                // Ohne Betroffene (nur nach bereinigtem Lesen) gibt es keinen Stand, dem der Haken folgen könnte (Z14a-06).
                if !a.betroffene.isEmpty, v.erledigt != stattgefunden {
                    v.erledigt = stattgefunden
                    v.statusGeaendert = jetzt
                }
                if v != p.eintraege[i] { p.eintraege[i] = v }
                b.anliegen[stelle].planung = planung.erstellt
                b.anliegen[stelle].vorhaben = v.id
            } else if let zeile = wuensche[a.id], a.vorhaben.isEmpty, p.klassen.contains(where: { $0.id == zeile }) {
                guard let tag = Tag(iso: a.datum), let woche = woche(von: tag, in: p) else {
                    ausserhalb += 1
                    continue
                }
                var id = Kennung.neu("e")
                while belegt.contains(id) { id = Kennung.neu("e") }
                belegt.insert(id)
                p.eintraege.append(Vorhaben(
                    id: id, klasseId: zeile, woche: woche, titel: a.titel, text: "", erledigt: stattgefunden,
                    materialien: [], links: [], datum: tag, statusGeaendert: stattgefunden ? jetzt : "",
                    termin: a.id, terminzeit: a.uhrzeit))
                b.anliegen[stelle].planung = planung.erstellt
                b.anliegen[stelle].vorhaben = id
            }
        }
        return Uebertrag(planung: p, bestand: b, entfernt: entfernt, ausserhalb: ausserhalb)
    }

    /// Was das Blatt an Terminen nicht anfasste, hat den Stand der Sitzung —
    /// ein Haken vom iPad oder ein Nachführen aus der Planung, während das
    /// Blatt offen war, bleibt (offener Punkt 3). Angefasst oder gelöscht gilt
    /// das Blatt; ein Termin, der in der Sitzung inzwischen erschien, bleibt.
    static func mitStandDerSitzung(_ entwurf: Lernendenbestand, ausgang: Lernendenbestand,
                                   sitzung: Lernendenbestand) -> Lernendenbestand {
        func termin(_ b: Lernendenbestand, _ id: String) -> Anliegen? {
            b.anliegen.first { $0.id == id && $0.art == .termin }
        }
        func rueck(_ b: Lernendenbestand, _ id: String) -> [Rueckmeldung] { b.rueckmeldungen.filter { $0.anliegen == id } }
        // Nur Personen, die das Blatt behält — sonst trüge die Datei Verweise ins Leere.
        let personen = Set(entwurf.lernende.map(\.id))
        func behalten(_ a: Anliegen) -> Anliegen? {
            var a = a
            a.betroffene = a.betroffene.filter(personen.contains)
            return a.betroffene.isEmpty ? nil : a
        }
        var neu = entwurf
        for alt in ausgang.anliegen where alt.art == .termin {
            // Eine im Blatt gelöschte Person fasst den Termin nicht an — verglichen wird ohne sie (Z14c-06).
            var ohneGeloeschte = alt
            ohneGeloeschte.betroffene = alt.betroffene.filter(personen.contains)
            guard termin(entwurf, alt.id) == ohneGeloeschte,
                  rueck(entwurf, alt.id) == rueck(ausgang, alt.id).filter({ personen.contains($0.lernender) }),
                  let stelle = neu.anliegen.firstIndex(where: { $0.id == alt.id }) else { continue }
            neu.rueckmeldungen.removeAll { $0.anliegen == alt.id }
            if let jetzig = termin(sitzung, alt.id).flatMap(behalten) {
                neu.anliegen[stelle] = jetzig
                neu.rueckmeldungen += rueck(sitzung, alt.id).filter { jetzig.betroffene.contains($0.lernender) }
            } else {
                neu.anliegen.remove(at: stelle)
            }
        }
        for erschienen in sitzung.anliegen where erschienen.art == .termin
            && termin(ausgang, erschienen.id) == nil && termin(entwurf, erschienen.id) == nil {
            // Über der Grenze der Anliegen ließe sich die Jahresdatei nicht schreiben (W1-02).
            guard neu.anliegen.count < Lernendendatei.maxAnliegen, let jetzig = behalten(erschienen) else { continue }
            neu.anliegen.append(jetzig)
            neu.rueckmeldungen += rueck(sitzung, jetzig.id).filter { jetzig.betroffene.contains($0.lernender) }
        }
        return neu
    }

    // ── Die Personen eines Termins im Verlauf (seit 3.0.2, G110-22, E2383) ─

    /// Was einen Termin von einem Stand der Jahresdatei zum anderen bringt: wer mit welchem Rücklauf kommt, wer geht, und
    /// welche Rückläufe der Bleibenden derselbe Handgriff änderte. Ein Unterschied und keine Momentaufnahme: ⌘Z legt nur
    /// zurück, was der Schritt entfernt hat. Was seither am Termin geändert wurde, bleibt.
    struct Personenwechsel: Equatable, Sendable {
        struct Kommend: Equatable, Sendable {
            let person: String
            let stelle: Int
            let rueck: Rueckmeldung?
        }
        struct Standwechsel: Equatable, Sendable {
            let person: String
            let von: Rueckmeldung?
            let nach: Rueckmeldung?
        }

        let termin: String
        let kommen: [Kommend]
        let gehen: [String]
        let staende: [Standwechsel]

        /// Ändert sich, wer betroffen ist?
        var wechseltPersonen: Bool { !kommen.isEmpty || !gehen.isEmpty }

        /// `nil`, wenn Personen und Rückläufe des Termins gleich sind oder er in einem der Stände fehlt.
        init?(von alt: Lernendenbestand, nach neu: Lernendenbestand, termin: String) {
            guard let a = alt.anliegen.first(where: { $0.id == termin && $0.art == .termin }),
                  let b = neu.anliegen.first(where: { $0.id == termin && $0.art == .termin }) else { return nil }
            let (vorher, nachher) = (Self.ruecklaeufe(alt, termin), Self.ruecklaeufe(neu, termin))
            let (davor, danach) = (Set(a.betroffene), Set(b.betroffene))
            self.termin = termin
            kommen = b.betroffene.enumerated().filter { !davor.contains($0.element) }
                .map { Kommend(person: $0.element, stelle: $0.offset, rueck: nachher[$0.element]) }
            gehen = a.betroffene.filter { !danach.contains($0) }
            staende = a.betroffene.filter { danach.contains($0) && vorher[$0] != nachher[$0] }
                .map { Standwechsel(person: $0, von: vorher[$0], nach: nachher[$0]) }
            if kommen.isEmpty, gehen.isEmpty, staende.isEmpty { return nil }
        }

        private static func ruecklaeufe(_ b: Lernendenbestand, _ termin: String) -> [String: Rueckmeldung] {
            Dictionary(b.rueckmeldungen.filter { $0.anliegen == termin }.map { ($0.lernender, $0) }, uniquingKeysWith: { erster, _ in erster })
        }

        /// Der Wechsel am Stand von jetzt. Wen es nicht mehr gibt, der kommt nicht; bliebe niemand am Termin, geht auch niemand
        /// (E295). Stand und Tag eines Bleibenden nimmt er nur mit, wenn der Stand noch der ist, den der Schritt hinterließ. Die
        /// Notiz bleibt, wie sie jetzt ist, wenn sie danach geändert oder entfernt wurde.
        func angewandt(auf bestand: Lernendenbestand, jetzt: String) -> Lernendenbestand {
            guard let i = bestand.anliegen.firstIndex(where: { $0.id == termin && $0.art == .termin }) else { return bestand }
            let bekannt = Set(bestand.lernende.map(\.id))
            let bisher = bestand.anliegen[i].betroffene
            let schon = Set(bisher)
            let dazu = kommen.filter { bekannt.contains($0.person) && !schon.contains($0.person) }
            var fort = schon.intersection(gehen)
            if dazu.isEmpty, fort.count == schon.count { fort = [] }
            var betroffene = bisher.filter { !fort.contains($0) }
            for k in dazu { betroffene.insert(k.person, at: min(k.stelle, betroffene.count)) }

            let jetzige = Self.ruecklaeufe(bestand, termin)
            var ersatz: [String: Rueckmeldung?] = [:]
            for person in fort { ersatz.updateValue(nil, forKey: person) }
            for k in dazu { ersatz.updateValue(k.rueck, forKey: k.person) }
            // Wer schon da ist, weil sonst niemand bliebe, bekommt seinen Stand zurück, solange noch keiner gewählt ist.
            for k in kommen where schon.contains(k.person) && k.rueck != nil {
                let steht = jetzige[k.person]
                if (steht?.stand ?? .offen) == .offen, (steht?.notiz ?? "").isEmpty { ersatz.updateValue(k.rueck, forKey: k.person) }
            }
            for s in staende where schon.contains(s.person) && !fort.contains(s.person) {
                let steht = jetzige[s.person]
                guard (steht?.stand ?? .offen) == (s.von?.stand ?? .offen) else { continue }
                var ziel = s.nach
                let notiz = steht?.notiz ?? ""
                if notiz != s.von?.notiz ?? "" {
                    let stand = s.nach?.stand ?? .offen
                    // „Offen“ ohne Notiz steht nicht in der Datei, wie bei `mitRuecklauf`.
                    ziel = stand == .offen && notiz.isEmpty ? nil
                        : Rueckmeldung(anliegen: termin, lernender: s.person, stand: stand, datum: s.nach?.datum ?? "", notiz: notiz, geaendert: jetzt)
                }
                ersatz.updateValue(ziel, forKey: s.person)
            }
            var neu = bestand
            neu.anliegen[i].betroffene = betroffene
            neu.anliegen[i].ungueltig.removeAll { fort.contains($0) }
            // Ein ersetzter Rücklauf bleibt an seiner Stelle, neue stehen hinten — wie bei `mitRuecklauf`.
            neu.rueckmeldungen = bestand.rueckmeldungen.compactMap { r in
                guard r.anliegen == termin, let anderer = ersatz.removeValue(forKey: r.lernender) else { return r }
                return anderer
            }
            neu.rueckmeldungen += betroffene.compactMap { ersatz[$0] ?? nil }
            guard neu != bestand else { return bestand }
            neu.anliegen[i].geaendert = jetzt
            neu.geaendert = jetzt
            return neu
        }
    }

    // ── Zwischen zwei Ständen derselben Planung ───────────────────────────

    /// Termin-Kennungen, deren Vorhaben zwischen `alt` und `neu` verschwand.
    static func verschwunden(von alt: Planung, zu neu: Planung) -> Set<String> {
        guard alt.erstellt == neu.erstellt else { return [] }
        return Set(verbunden(alt).keys).subtracting(verbunden(neu).keys)
    }

    /// Termin-Kennungen, deren Vorhaben zwischen `alt` und `neu` erschien.
    static func erschienen(von alt: Planung, zu neu: Planung) -> Set<String> {
        guard alt.erstellt == neu.erstellt else { return [] }
        return Set(verbunden(neu).keys).subtracting(verbunden(alt).keys)
    }
}

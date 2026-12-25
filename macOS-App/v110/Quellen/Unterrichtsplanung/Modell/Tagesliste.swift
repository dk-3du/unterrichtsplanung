// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Warum ein Vorhaben auf der Tagesliste steht. `woche` heißt: Kein Tag
/// gesetzt, es gehört in die laufende Woche.
enum Tagesgrund: Sendable, Hashable {
    case datum
    case pruefung
    case beides
    case woche

    var beschriftung: String {
        switch self {
        case .datum: "für heute datiert"
        case .pruefung: "Prüfung heute"
        case .beides: "für heute datiert · Prüfung heute"
        case .woche: "ohne festen Tag"
        }
    }

    var amTag: Bool { self != .woche }

    /// Nur dann heißt die Marke „Prüfung heute“: Ein als Prüfung geführtes
    /// Vorhaben ohne Termin steht wegen seiner Woche auf der Liste.
    var pruefungHeute: Bool { self == .pruefung || self == .beides }
}

/// Ein Posten der Tagesliste — ein Vorhaben samt seinem Kurs.
struct Tagesposten: Identifiable, Hashable, Sendable {
    let vorhaben: Vorhaben
    let klasse: Klasse
    let grund: Tagesgrund

    var id: String { vorhaben.id }

    /// Steht das Vorhaben in einer anderen Woche als dem Tag der Liste?
    ///
    /// Erlaubt, aber meist ein Vertippen. Gefragt wird nach der Angabe, die den
    /// Posten auf die Liste gebracht hat.
    func ausserhalbSeinerWoche(start: Tag) -> Bool {
        switch grund {
        case .datum: vorhaben.datumAusserhalb(start: start)
        case .pruefung: vorhaben.terminAusserhalb(start: start)
        case .beides: vorhaben.datumAusserhalb(start: start)
                   || vorhaben.terminAusserhalb(start: start)
        case .woche: false
        }
    }
}

/// Eine Zeile der Gruppe „Stundenplan“ (3.0.0): eine Stunde des Tages, mehrere hintereinander oder eine freie Uhrzeit.
struct Tagesstunde: Identifiable, Hashable, Sendable {
    let klasse: Klasse
    let beginn: Uhrzeit
    var ende: Uhrzeit
    /// Die Stunden des Zeitrasters, gezählt ab 1; `nil` bei einer freien Uhrzeit.
    var stunden: ClosedRange<Int>?
    let raum: String
    /// Was die Klasse heute vorhat. Es steht nur unter ihrer ersten Zeile (E2269).
    var posten: [Tagesposten] = []
    /// Wo die Vorhaben der Klasse stehen, wenn nicht hier: „1. Stunde“ oder „07:15“ an einer späteren Zeile, „Weitere Vorhaben“,
    /// wenn die Klasse heute nur dort etwas hat (E2338).
    var siehe: String?

    var id: String { [klasse.id, stunden.map { String($0.lowerBound) } ?? "", beginn.text, ende.text, raum].joined(separator: "|") }

    /// „1. Stunde“ oder „3.–4. Stunde“; `nil` bei einer freien Uhrzeit.
    var stundentext: String? {
        stunden.map { $0.count == 1 ? "\($0.lowerBound). Stunde" : "\($0.lowerBound).–\($0.upperBound). Stunde" }
    }

    /// Ist `nummer` schon in dieser Zeile oder die nächste Stunde danach?
    func reicht(bis nummer: Int) -> Bool { stunden.map { $0.contains(nummer) || $0.upperBound + 1 == nummer } ?? false }
}

struct Tagesliste: Sendable {
    var tag: Tag = .heute
    /// Die Stunden des Tages nach dem Stundenplan, geordnet nach Beginn und Ende ihrer ersten Stunde, dann wie im Raster (3.0.0). Leer, wo an diesem Tag nichts mit Uhrzeit
    /// eingetragen ist, an einem Ferientag und in einer unterrichtsfreien Woche.
    var stunden: [Tagesstunde] = []
    /// Vorhaben, deren Tag genau dieser Tag ist, soweit sie nicht unter einer Stunde stehen.
    var amTag: [Tagesposten] = []
    /// Vorhaben ohne eigenen Tag, die in der laufenden Woche stehen.
    var inDerWoche: [Tagesposten] = []
    /// Die laufende Woche — `nil`, wenn der Tag außerhalb des Zeitraums liegt.
    var woche: Woche?
    var lage: Wochenlage = .unterricht
    /// A- oder B-Woche; `nil`, wo es keine von beiden ist.
    var wochenart: Stundenplan.Wochenwahl?
    /// Der Name des Ferienzeitraums, in den DER TAG fällt (nicht die Woche).
    var ferientag: String?

    var alle: [Tagesposten] { stunden.flatMap(\.posten) + amTag + inDerWoche }
    var anzahl: Int { alle.count }
    var erledigt: Int { alle.count(where: \.vorhaben.erledigt) }
    var offen: Int { anzahl - erledigt }
    /// Auch eine Stunde ohne Vorhaben steht auf der Liste (E2268).
    var istLeer: Bool { stunden.isEmpty && anzahl == 0 }
}

extension Planung {

    /// Was an einem Tag ansteht: die Stunden nach dem Stundenplan mit ihren Vorhaben, dann was sonst für heute eingetragen ist,
    /// dann die Woche.
    ///
    /// **Die Wochengruppe ist keine Notlösung:** Ohne sie bliebe die Liste bei
    /// einer Planung ohne Datumsangaben immer leer. **Wessen Tag bekannt ist
    /// und nicht heute, steht nicht darauf.** Geordnet wird wie im Raster, die Stunden nach ihrem Beginn. Wortgleich in der
    /// Web App (`tagesliste`).
    func tagesliste(am tag: Tag = .heute) -> Tagesliste {
        var liste = Tagesliste(tag: tag)
        let woche = wochenListe.first { $0.montag == tag.montagDerWoche }
        liste.woche = woche
        if let woche {
            liste.lage = lage(woche)
            liste.wochenart = wochenart(tag)
        }
        liste.ferientag = ferien.first { !$0.ungueltig && $0.von <= tag && tag <= $0.bis }?.name

        // Ganz unterrichtsfreie Woche: Keine Wochengruppe, aber für heute Datiertes bleibt.
        let wochengruppe: Woche? = liste.lage.frei ? nil : woche

        var kurse: [String: (platz: Int, klasse: Klasse)] = [:]
        for (platz, klasse) in klassen.enumerated() {
            kurse[klasse.id] = (platz, klasse)
        }

        var amTag: [(platz: Int, stelle: Int, posten: Tagesposten)] = []
        var inDerWoche: [(platz: Int, stelle: Int, posten: Tagesposten)] = []

        for (stelle, eintrag) in eintraege.enumerated() {
            guard let kurs = kurse[eintrag.klasseId] else { continue }

            let datiert = eintrag.datum == tag
            let geprueft = eintrag.pruefung && eintrag.pruefungstag == tag
            if datiert || geprueft {
                let grund: Tagesgrund = datiert && geprueft ? .beides : (datiert ? .datum : .pruefung)
                amTag.append((kurs.platz, stelle,
                              Tagesposten(vorhaben: eintrag, klasse: kurs.klasse, grund: grund)))
                continue
            }

            guard let wochengruppe, eintrag.woche == wochengruppe.nummer else { continue }
            guard eintrag.datum == nil, !(eintrag.pruefung && eintrag.pruefungstag != nil)
            else { continue }
            guard !istZelleFrei(klasse: eintrag.klasseId, woche: wochengruppe) else { continue }
            inDerWoche.append((kurs.platz, stelle,
                               Tagesposten(vorhaben: eintrag, klasse: kurs.klasse, grund: .woche)))
        }

        liste.amTag = ordnen(amTag)
        liste.inDerWoche = ordnen(inDerWoche)
        if let wochengruppe, liste.ferientag == nil {
            liste.stunden = tagesstunden(am: tag, in: wochengruppe, art: liste.wochenart, kurse: kurse)
        }
        if !liste.stunden.isEmpty { liste.zuordnen() }
        return liste
    }

    /// Die Stunden eines Tages nach dem Stundenplan. Hintereinander liegende Stunden derselben Klasse im selben Raum sind eine Zeile.
    private func tagesstunden(am tag: Tag, in woche: Woche, art: Stundenplan.Wochenwahl?,
                              kurse: [String: (platz: Int, klasse: Klasse)]) -> [Tagesstunde] {
        guard let wochentag = tag.wochentag, let plan = stundenplan.plan(am: tag) else { return [] }
        var roh: [(rang: [Int], stunde: Tagesstunde)] = []
        for (stelle, eintrag) in plan.eintraege.enumerated() where eintrag.tag == wochentag && stundenplan.gilt(eintrag, in: art) {
            // Ohne Uhrzeit hat er keinen Platz in der Folge; eine freigestellte Klasse hat heute nichts vor.
            guard let zeit = stundenplan.zeiten(eintrag), let kurs = kurse[eintrag.klasseId],
                  !istZelleFrei(klasse: eintrag.klasseId, woche: woche) else { continue }
            var stunde = Tagesstunde(klasse: kurs.klasse, beginn: zeit.beginn, ende: zeit.ende, raum: eintrag.raum)
            if case .stunde(let nummer) = eintrag.lage { stunde.stunden = nummer...nummer }
            roh.append(([zeit.beginn.minuten, zeit.ende.minuten, kurs.platz, stelle], stunde))
        }
        var zeilen: [Tagesstunde] = []
        for (_, neue) in roh.sorted(by: { $0.rang.lexicographicallyPrecedes($1.rang) }) {
            if let nummer = neue.stunden?.lowerBound,
               let stelle = zeilen.lastIndex(where: { $0.klasse.id == neue.klasse.id && $0.raum == neue.raum && $0.reicht(bis: nummer) }) {
                guard let bisher = zeilen[stelle].stunden, nummer > bisher.upperBound else { continue }
                zeilen[stelle].stunden = bisher.lowerBound...nummer
                zeilen[stelle].ende = neue.ende
            } else if !zeilen.contains(where: { $0.id == neue.id }) {
                // Derselbe Eintrag für „jede Woche“ und für „A“ ergibt eine Zeile.
                zeilen.append(neue)
            }
        }
        return zeilen
    }

    private func ordnen(_ roh: [(platz: Int, stelle: Int, posten: Tagesposten)]) -> [Tagesposten] {
        roh.sorted { ($0.platz, $0.stelle) < ($1.platz, $1.stelle) }.map(\.posten)
    }
}

extension Tagesliste {
    /// Stellt die Vorhaben des Tages unter die erste Stunde ihrer Klasse. Termine, Korrekturen und Vorbereitungen belegen keine
    /// Stunde (E2270, E2271) und bleiben in der zweiten Gruppe, Termine mit Uhrzeit oben.
    fileprivate mutating func zuordnen() {
        var erste: [String: Int] = [:]
        for (stelle, stunde) in stunden.enumerated() where erste[stunde.klasse.id] == nil { erste[stunde.klasse.id] = stelle }

        var termine: [Tagesposten] = [], weitere: [Tagesposten] = []
        for posten in amTag {
            let vorhaben = posten.vorhaben
            if vorhaben.istTermin {
                if vorhaben.terminzeit.isEmpty { weitere.append(posten) } else { termine.append(posten) }
            } else if let stelle = erste[posten.klasse.id], !vorhaben.korrektur, !vorhaben.vorbereitung {
                stunden[stelle].posten.append(posten)
            } else {
                weitere.append(posten)
            }
        }
        // „hh:mm“ ordnet sich als Text wie als Uhrzeit; Gleiches bleibt in der Folge des Rasters.
        let nachUhrzeit = termine.enumerated()
            .sorted { ($0.element.vorhaben.terminzeit, $0.offset) < ($1.element.vorhaben.terminzeit, $1.offset) }
        amTag = nachUhrzeit.map(\.element) + weitere

        let unterWeitere = Set(amTag.map(\.klasse.id))
        for stelle in stunden.indices {
            guard let vorn = erste[stunden[stelle].klasse.id] else { continue }
            if !stunden[vorn].posten.isEmpty {
                if vorn != stelle { stunden[stelle].siehe = stunden[vorn].stundentext ?? stunden[vorn].beginn.text }
            } else if unterWeitere.contains(stunden[stelle].klasse.id) {
                stunden[stelle].siehe = "Weitere Vorhaben"
            }
        }
    }
}

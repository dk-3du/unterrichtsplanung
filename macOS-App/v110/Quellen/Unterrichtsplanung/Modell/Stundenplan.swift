// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Eine Uhrzeit des Stundenplans, auf die Minute. In der Datei steht „07:45“, wie die Uhrzeit eines Termins.
struct Uhrzeit: Hashable, Comparable, Sendable {
    /// Minuten seit Mitternacht, 0 bis 1439.
    let minuten: Int

    /// Begrenzt auf den Tag: Ein Vorschlag, der über Mitternacht hinausliefe, bleibt bei 23:59.
    init(minuten: Int) { self.minuten = min(max(minuten, 0), 24 * 60 - 1) }

    /// Aus der Datei: genau „hh:mm“, sonst `nil`. Wortgleich in der Web App (`uhrzeitLesen`).
    init?(datei roh: String) {
        guard !roh.isEmpty, Lernendenbestand.uhrzeit(roh) == roh else { return nil }
        self.init(eingabe: roh)
    }

    /// Aus einem Feld: auch „7:45“ und „7.45“. Leer oder unlesbar: `nil`.
    init?(eingabe: String) {
        guard let form = Lernendenbestand.uhrzeit(eingabe), !form.isEmpty else { return nil }
        let teile = form.split(separator: ":").compactMap { Int($0) }
        guard teile.count == 2 else { return nil }
        self.init(minuten: teile[0] * 60 + teile[1])
    }

    var text: String { String(format: "%02d:%02d", minuten / 60, minuten % 60) }

    static func < (links: Uhrzeit, rechts: Uhrzeit) -> Bool { links.minuten < rechts.minuten }
}

/// Der Stundenplan einer Planung (3.0.0, E2260 bis E2265): die Zeiten der Stunden, die Regel für A- und B-Wochen und ein
/// oder mehrere Pläne mit „gilt ab“. Er ist die Quelle der Unterrichtstage einer Zeile (E2261); ein eigenes Feld dafür
/// gibt es nicht. Er datiert kein Vorhaben und ändert keines.
///
/// In der Datei steht er nur, wenn er mehr sagt als die Unterrichtstage (`nurTage`): Eine Planung ohne Stundenplan bleibt
/// Byte für Byte, wie 2.9.12 sie schrieb. `unterrichtstage` steht weiter an jeder Zeile und nennt die Tage aller Pläne und
/// Wochen, für ältere Versionen.
struct Stundenplan: Hashable, Sendable {

    // Grenzen (E2283): Sie fangen eine beschädigte oder fremde Datei ab. Wortgleich in der Web App.
    static let maxStunden = 16
    static let maxPlaene = 12
    /// Einträge mit Stunde oder Uhrzeit je Plan. Einträge „ohne Uhrzeit“ zählen nicht: Sie entstehen aus den
    /// Unterrichtstagen, und 75 Zeilen mit je fünf Tagen lägen schon darüber.
    static let maxEintraege = 300
    static let maxRaum = 40

    /// Eine Stunde des Rasters. Ihre Nummer ist ihre Stelle, gezählt ab 1.
    struct Stunde: Hashable, Sendable {
        var beginn: Uhrzeit
        var ende: Uhrzeit
    }

    /// Der Wechsel von A- und B-Wochen (E2264).
    enum Wechsel: Hashable, Sendable {
        case keiner
        /// Jede zweite Woche ab der Woche dieses Montags, auch über Ferien hinweg.
        case fortlaufend(ersteAWoche: Tag)
        case kalenderwoche(aUngerade: Bool)
        case schulwoche(aUngerade: Bool)

        var regel: Wechselregel {
            switch self {
            case .keiner: .keine
            case .fortlaufend: .fortlaufend
            case .kalenderwoche: .kalenderwoche
            case .schulwoche: .schulwoche
            }
        }
    }

    /// Der Wechsel ohne seine Angaben, wie ihn das Menü „A- und B-Wochen“ anbietet.
    enum Wechselregel: CaseIterable, Hashable, Sendable {
        case keine, fortlaufend, kalenderwoche, schulwoche
    }

    /// In welchen Wochen ein Eintrag gilt.
    enum Wochenwahl: String, CaseIterable, Hashable, Sendable {
        case jede = "", a, b
    }

    /// Wann am Tag ein Eintrag liegt.
    enum Lage: Hashable, Sendable {
        /// In dieser Stunde des Rasters, gezählt ab 1.
        case stunde(Int)
        case zeit(beginn: Uhrzeit, ende: Uhrzeit)
        /// Nur der Tag steht fest, etwa aus den Unterrichtstagen einer älteren Planung.
        case ohneUhrzeit
    }

    /// Ein regelmäßig wiederkehrendes Vorhaben: welche Zeile, an welchem Tag, wann, in welchen Wochen und wo.
    struct Eintrag: Hashable, Sendable {
        var klasseId: String
        var tag: Wochentag
        var lage: Lage
        var woche: Wochenwahl = .jede
        var raum: String = ""

        /// Derselbe Eintrag ohne Raum: Zeile, Tag, Lage und Woche gibt es je Plan nur einmal.
        var platz: Eintrag {
            var ohne = self
            ohne.raum = ""
            return ohne
        }

        /// Trägt der Eintrag eine Stunde oder eine Uhrzeit? Nur solche zählen an der Grenze.
        var hatZeit: Bool { lage != .ohneUhrzeit }
    }

    struct Plan: Hashable, Sendable {
        /// Ab diesem Tag gilt der Plan. `nil`: von Anfang an.
        var ab: Tag? = nil
        /// In der Folge, in der sie eingetragen wurden.
        var eintraege: [Eintrag] = []

        /// An der Grenze lässt sich nichts hinzufügen, Vorhandenes bleibt.
        var istVoll: Bool { eintraege.count(where: \.hatZeit) >= Stundenplan.maxEintraege }
    }

    var stunden: [Stunde] = []
    var wechsel: Wechsel = .keiner
    /// Mindestens einer, geordnet nach „gilt ab“; kein Tag steht zweimal.
    var plaene: [Plan] = [Plan()]

    // ── Lesen ─────────────────────────────────────────────────────────────

    /// Beginn und Ende eines Eintrags; `nil` ohne Uhrzeit.
    func zeiten(_ eintrag: Eintrag) -> Stunde? {
        switch eintrag.lage {
        case .stunde(let nummer): stunden.indices.contains(nummer - 1) ? stunden[nummer - 1] : nil
        case .zeit(let beginn, let ende): Stunde(beginn: beginn, ende: ende)
        case .ohneUhrzeit: nil
        }
    }

    /// Der Plan, der an diesem Tag gilt: der letzte, dessen „gilt ab“ erreicht ist (E2274).
    func plan(am tag: Tag) -> Plan? {
        plaene.last { plan in plan.ab.map { $0 <= tag } ?? true }
    }

    /// Dessen Stelle in `plaene`; die erste, solange noch keiner gilt.
    func stelle(am tag: Tag) -> Int {
        plaene.lastIndex { plan in plan.ab.map { $0 <= tag } ?? true } ?? 0
    }

    /// Welchen Plan die Seite „Stundenplan“ nach einem Schritt zeigt, genannt nach seinem ersten Tag: den gezeigten, solange sich an
    /// ihm etwas geändert hat oder an keinem, sonst den geänderten. So ändert auch ⌘Z nichts ungesehen (E2302).
    func zuZeigen(nach vorher: Stundenplan, gezeigt ab: Tag?) -> Tag? {
        let gezeigter = plaene.first { $0.ab == ab }
        // Das Zeitraster gilt für alle Pläne: Wer dort eine Stunde entfernt, bleibt, wo er ist.
        if let gezeigter, stunden != vorher.stunden || !vorher.plaene.contains(gezeigter) { return ab }
        if let anderer = plaene.first(where: { !vorher.plaene.contains($0) }) { return anderer.ab }
        // Einer ist fort, der gezeigte oder ein anderer: Es folgt der, der an seinem Tag jetzt gilt.
        let fort = vorher.plaene.first { alter in !plaene.contains { $0.ab == alter.ab } }
        guard let tag = fort?.ab else { return ab }
        return plaene[stelle(am: tag)].ab
    }

    /// Die Tage einer Zeile über alle Pläne und Wochen. So stehen sie in der Datei für ältere Versionen.
    func unterrichtstage(klasse id: String) -> Set<Wochentag> {
        Set(plaene.flatMap(\.eintraege).lazy.filter { $0.klasseId == id }.map(\.tag))
    }

    /// Ist die Woche mit diesem Montag eine A- oder eine B-Woche? `nil` ohne Wechselregel und, nach Schulwoche gezählt, in Wochen
    /// ohne Nummer: volle Ferienwochen und die Zeit vor Schulbeginn. `schulwoche` ist die Nummer aus `Planung.schulwochen`.
    func wochenart(montag: Tag, schulwoche: Int?) -> Wochenwahl? {
        switch wechsel {
        case .keiner:
            nil
        case .fortlaufend(let ersteAWoche):
            // Auch rückwärts: Vor der ersten A-Woche wechselt es ebenso.
            (ersteAWoche.tageBis(montag) / 7).isMultiple(of: 2) ? .a : .b
        case .kalenderwoche(let aUngerade):
            !montag.kalenderwoche.kw.isMultiple(of: 2) == aUngerade ? .a : .b
        case .schulwoche(let aUngerade):
            schulwoche.map { !$0.isMultiple(of: 2) == aUngerade ? .a : .b }
        }
    }

    /// Gilt der Eintrag in einer Woche dieser Art? Ohne Wechselregel gilt jeder in jeder Woche, auch einer für „A“ oder „B“.
    func gilt(_ eintrag: Eintrag, in art: Wochenwahl?) -> Bool {
        eintrag.woche == .jede || wechsel == .keiner || eintrag.woche == art
    }

    /// Die Tage einer Zeile in der Woche, in der `tag` liegt; `art` sagt, ob sie A- oder B-Woche ist. Ein Plan kann mitten in der
    /// Woche beginnen, darum entscheidet jeder Tag für sich.
    func unterrichtstage(klasse id: String, inWocheVon tag: Tag, art: Wochenwahl?) -> Set<Wochentag> {
        Set(Wochentag.allCases.filter { wochentag in
            plan(am: wochentag.datum(inWocheVon: tag))?.eintraege
                .contains { $0.klasseId == id && $0.tag == wochentag && gilt($0, in: art) } ?? false
        })
    }

    /// Was im Wochenraster in einer Zelle steht: eine Stunde des Rasters oder, ohne Nummer, was außerhalb liegt, nach der
    /// Uhrzeit und zuletzt ohne. Gleiches bleibt in der Folge, in der es eingetragen wurde.
    func zelle(plan stelle: Int, tag: Wochentag, stunde: Int?) -> [Eintrag] {
        guard plaene.indices.contains(stelle) else { return [] }
        let wochen = Wochenwahl.allCases
        func rang(_ eintrag: Eintrag) -> [Int] {
            [zeiten(eintrag)?.beginn.minuten ?? .max, wochen.firstIndex(of: eintrag.woche) ?? 0]
        }
        return plaene[stelle].eintraege
            .filter { eintrag in
                guard eintrag.tag == tag else { return false }
                if case .stunde(let nummer) = eintrag.lage { return nummer == stunde }
                return stunde == nil
            }
            .enumerated()
            .sorted { a, b in
                let (x, y) = (rang(a.element), rang(b.element))
                return x == y ? a.offset < b.offset : x.lexicographicallyPrecedes(y)
            }
            .map(\.element)
    }

    /// Sagt er nicht mehr als die Unterrichtstage je Zeile? Dann steht er nicht in der Datei.
    var nurTage: Bool {
        stunden.isEmpty && wechsel == .keiner && plaene.count == 1 && plaene[0].ab == nil
            && plaene[0].eintraege.allSatisfy { !$0.hatZeit && $0.woche == .jede && $0.raum.isEmpty }
    }

    /// Aus den Unterrichtstagen einer Datei ohne Stundenplan: je Tag ein Eintrag ohne Uhrzeit (E2261).
    static func ausTagen(_ zeilen: [(klasseId: String, tage: Set<Wochentag>)]) -> Stundenplan {
        Stundenplan(plaene: [Plan(eintraege: zeilen.flatMap { zeile in
            zeile.tage.sorted().map { Eintrag(klasseId: zeile.klasseId, tag: $0, lage: .ohneUhrzeit) }
        })])
    }

    // ── Ändern ────────────────────────────────────────────────────────────

    /// Die nächste Stunde des Rasters als Vorschlag: gleich lang wie die letzte und ab deren Ende; die erste von 08:00 bis
    /// 08:45. Pausen trägt die Lehrkraft selbst ein (E2262).
    var naechsteStunde: Stunde {
        guard let letzte = stunden.last else {
            return Stunde(beginn: Uhrzeit(minuten: 8 * 60), ende: Uhrzeit(minuten: 8 * 60 + 45))
        }
        let laenge = max(letzte.ende.minuten - letzte.beginn.minuten, 1)
        return Stunde(beginn: letzte.ende, ende: Uhrzeit(minuten: letzte.ende.minuten + laenge))
    }

    /// Nimmt die letzte Stunde aus dem Raster. Ihr Unterricht bleibt mit seiner Uhrzeit als freie Zeit stehen (E2274).
    mutating func letzteStundeEntfernen() {
        guard let zeit = stunden.last else { return }
        let nummer = stunden.count
        for stelle in plaene.indices {
            var gesehen = Set<Eintrag>()
            plaene[stelle].eintraege = plaene[stelle].eintraege.compactMap { eintrag in
                var neu = eintrag
                if eintrag.lage == .stunde(nummer) { neu.lage = .zeit(beginn: zeit.beginn, ende: zeit.ende) }
                // Steht dort schon dieselbe freie Zeit, gilt der erste Eintrag.
                return gesehen.insert(neu.platz).inserted ? neu : nil
            }
        }
        stunden.removeLast()
    }

    /// Ein weiterer Plan, der an diesem Tag beginnt, als Kopie dessen, der dort bisher gilt (E2274).
    mutating func planAnlegen(ab tag: Tag) {
        let neu = Plan(ab: tag, eintraege: plaene[stelle(am: tag)].eintraege)
        plaene.insert(neu, at: plaene.firstIndex { plan in plan.ab.map { $0 > tag } ?? false } ?? plaene.count)
    }

    /// Entfernt einen Plan, nie den letzten. Der vorige gilt weiter; fällt der erste weg, beginnt der nächste an dessen Tag, sonst
    /// hätte die Zeit davor keinen.
    mutating func planLoeschen(_ stelle: Int) {
        guard plaene.count > 1, plaene.indices.contains(stelle) else { return }
        let ab = plaene.remove(at: stelle).ab
        if stelle == 0 { plaene[0].ab = ab }
    }

    /// Warum an einem Tag kein neuer Plan beginnen kann.
    enum Planhindernis: Hashable, Sendable {
        /// Zwölf Pläne gibt es schon.
        case voll
        case ausserhalb
        /// An diesem Tag beginnt schon einer.
        case vergeben
    }

    /// Alle Einträge einer Zeile, die es nicht mehr gibt.
    mutating func zeileEntfernen(_ id: String) {
        for stelle in plaene.indices { plaene[stelle].eintraege.removeAll { $0.klasseId == id } }
    }

    /// Trägt das Raster diese Lage? Eine Stunde, die es nicht hat, stünde nach dem nächsten Öffnen „ohne Uhrzeit“ da.
    func kennt(_ lage: Lage) -> Bool {
        if case .stunde(let nummer) = lage { return stunden.indices.contains(nummer - 1) }
        return true
    }
}

extension Planung {
    /// Die Unterrichtstage einer Zeile über alle Pläne und Wochen.
    func unterrichtstage(klasse id: String) -> Set<Wochentag> { stundenplan.unterrichtstage(klasse: id) }

    /// Die Unterrichtstage einer Zeile in der Woche, in der `tag` liegt. Sie werden im Vorhaben-Dialog und im Untermenü
    /// „Wochentag“ der Kachel hervorgehoben.
    func unterrichtstage(klasse id: String, inWocheVon tag: Tag) -> Set<Wochentag> {
        stundenplan.unterrichtstage(klasse: id, inWocheVon: tag, art: wochenart(tag))
    }

    /// Der erste Tag eines Plans. Der Plan „von Anfang an“ beginnt mit der Planung.
    func beginn(_ plan: Stundenplan.Plan) -> Tag { plan.ab ?? start.montagDerWoche }

    /// Gilt dieser Plan an keinem Tag der Planung (E2372)? Dann beginnt er nach ihrem letzten, oder der nächste beginnt spätestens
    /// am ersten. In der App entsteht beides nur, wenn sich der Zeitraum ändert.
    func giltNie(_ plan: Stundenplan.Plan) -> Bool {
        let erster = start.montagDerWoche
        if let ab = plan.ab, ab > erster, !ab.liegtImZeitraum(start: start, wochen: wochen) { return true }
        let naechster = stundenplan.plaene.firstIndex { $0.ab == plan.ab }.flatMap { stundenplan.plaene.dropFirst($0 + 1).first?.ab }
        return naechster.map { $0 <= erster } ?? false
    }

    /// Warum an diesem Tag kein neuer Plan beginnen kann; `nil`, wenn er es kann.
    func planhindernis(ab tag: Tag) -> Stundenplan.Planhindernis? {
        if stundenplan.plaene.count >= Stundenplan.maxPlaene { return .voll }
        if !tag.liegtImZeitraum(start: start, wochen: wochen) { return .ausserhalb }
        return stundenplan.plaene.contains { beginn($0) == tag } ? .vergeben : nil
    }

    /// Vorschlag für „Gilt ab“: der Montag nach heute und nach dem jüngsten Plan, höchstens der letzte der Planung.
    func planvorschlag(heute: Tag) -> Tag {
        let letzter = stundenplan.plaene.last.map(beginn) ?? start
        let montag = start.montagDerWoche
        return min(max(heute, letzter, montag).montagDerWoche.plus(tage: 7), montag.plus(tage: (wochen - 1) * 7))
    }

    /// Vorbelegung für „Erste A-Woche“: die Woche des ersten Schultags, ohne ihn die erste der Planung.
    var ersteAWocheVorbelegt: Tag { (ersterSchultag ?? start).montagDerWoche }

    /// Ist die Woche, in der `tag` liegt, eine A- oder eine B-Woche? `nil`, wo es keine von beiden ist.
    func wochenart(_ tag: Tag) -> Stundenplan.Wochenwahl? {
        let montag = tag.montagDerWoche
        // Die Schulwochen zählen sich nur über die ganze Wochenliste, darum nicht ohne Not.
        guard case .schulwoche = stundenplan.wechsel else { return stundenplan.wochenart(montag: montag, schulwoche: nil) }
        let stand = wochenstand()
        let nummer = stand.wochen.first { $0.montag == montag }.flatMap { stand.schulwoche($0) }
        return stundenplan.wochenart(montag: montag, schulwoche: nummer)
    }
}

// ── Datei ─────────────────────────────────────────────────────────────────

extension Stundenplan {
    /// Die Form in der Datei. `woche`, `raum` und `ab` stehen nur, wo gesetzt.
    var alsObjekt: [String: Any] {
        var objekt: [String: Any] = [
            "stunden": stunden.map { ["beginn": $0.beginn.text, "ende": $0.ende.text] },
            "plaene": plaene.map { plan in
                var p: [String: Any] = ["eintraege": plan.eintraege.map(\.alsObjekt)]
                if let ab = plan.ab { p["ab"] = ab.iso }
                return p
            },
        ]
        switch wechsel {
        case .keiner: break
        case .fortlaufend(let woche): objekt["wechsel"] = ["regel": "fortlaufend", "ersteAWoche": woche.iso]
        case .kalenderwoche(let ungerade):
            objekt["wechsel"] = ["regel": "kalenderwoche", "aWoche": ungerade ? "ungerade" : "gerade"]
        case .schulwoche(let ungerade):
            objekt["wechsel"] = ["regel": "schulwoche", "aWoche": ungerade ? "ungerade" : "gerade"]
        }
        return objekt
    }
}

extension Stundenplan.Eintrag {
    var alsObjekt: [String: Any] {
        var objekt: [String: Any] = ["klasseId": klasseId, "tag": tag.rawValue]
        switch lage {
        case .stunde(let nummer): objekt["stunde"] = nummer
        case .zeit(let beginn, let ende):
            objekt["beginn"] = beginn.text
            objekt["ende"] = ende.text
        case .ohneUhrzeit: break
        }
        if woche != .jede { objekt["woche"] = woche.rawValue }
        if !raum.isEmpty { objekt["raum"] = raum }
        return objekt
    }
}

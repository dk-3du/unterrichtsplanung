// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Welches wiederkehrende Vorhaben das Unterblatt bearbeitet: der Eintrag, wie er beim Öffnen im Plan stand.
struct Unterrichtsstundenwahl: Identifiable, Hashable {
    let id = UUID()
    let eintrag: Stundenplan.Eintrag
    let plan: Int
}

/// Das Unterblatt „Neuer Plan“ mit dem Tag, den „Gilt ab“ beim Öffnen vorschlägt.
struct Planvorschlag: Identifiable, Hashable {
    let id = UUID()
    let ab: Tag
}

/// Den Stundenplan ändern (3.0.0): je Eingabe ein Schritt mit eigenem Namen, den ⌘Z zurücknimmt. Kein Vorhaben ändert sich
/// dabei.
extension Planungsspeicher {

    /// Steht in ⌘K die Seite „Stundenplan“ vorn, ohne Bogen darauf? Dort gelten ⌘Z und ⇧⌘Z den Schritten am Stundenplan (E2302):
    /// Jede Eingabe der Seite gilt sofort, und zu sehen ist der Stundenplan nur hier. Jeder andere Schritt wartet, bis das Blatt
    /// zu ist (E112), sonst änderte sich dahinter etwas ungesehen.
    var stundenplanVorn: Bool {
        offenerDialog == .klassen && stundenplanseiteOffen && !bogenAufKlassen && !Dialogort.blattbogenHaengt
    }

    // ── Die Zeiten der Stunden ────────────────────────────────────────────

    /// Hängt eine Stunde an das Raster; ihre Zeiten sind ein Vorschlag (`Stundenplan.naechsteStunde`).
    func rasterstundeHinzufuegen() {
        guard let plan = planung?.stundenplan else { return }
        guard plan.stunden.count < Stundenplan.maxStunden else {
            melden("Mehr als \(Stundenplan.maxStunden) Stunden sind nicht vorgesehen.", .warnung)
            return
        }
        let neu = plan.naechsteStunde
        aendern(Schrittname.stundeHinzufuegen) { $0.stundenplan.stunden.append(neu) }
    }

    /// Nimmt die letzte Stunde aus dem Raster; ihr Unterricht bleibt als freie Zeit stehen (E2274).
    func letzteRasterstundeEntfernen() {
        aendern(Schrittname.letzteStundeEntfernen) { $0.stundenplan.letzteStundeEntfernen() }
    }

    /// Beginn oder Ende einer Stunde des Rasters, gezählt ab 1.
    func stundenzeitSetzen(_ nummer: Int, beginn: Uhrzeit? = nil, ende: Uhrzeit? = nil) {
        aendern(Schrittname.stundenzeitAendern) { p in
            guard p.stundenplan.stunden.indices.contains(nummer - 1) else { return }
            if let beginn { p.stundenplan.stunden[nummer - 1].beginn = beginn }
            if let ende { p.stundenplan.stunden[nummer - 1].ende = ende }
        }
    }

    // ── A- und B-Wochen ───────────────────────────────────────────────────

    /// Wählt, wie A- und B-Wochen wechseln. Vorbelegt ist die Woche des ersten Schultags, ohne ihn die erste der Planung, sonst
    /// „ungerade“. Zwischen Kalender- und Schulwoche bleibt, was gewählt war. Die Einträge behalten ihre Woche.
    func wechselregelWaehlen(_ regel: Stundenplan.Wechselregel) {
        guard let p = planung, p.stundenplan.wechsel.regel != regel else { return }
        let ungerade = switch p.stundenplan.wechsel {
        case .kalenderwoche(let ungerade), .schulwoche(let ungerade): ungerade
        case .keiner, .fortlaufend: true
        }
        aendern(Schrittname.wechselAendern) {
            $0.stundenplan.wechsel = switch regel {
            case .keine: .keiner
            case .fortlaufend: .fortlaufend(ersteAWoche: p.ersteAWocheVorbelegt)
            case .kalenderwoche: .kalenderwoche(aUngerade: ungerade)
            case .schulwoche: .schulwoche(aUngerade: ungerade)
            }
        }
    }

    /// Die erste A-Woche, als Montag der Woche, in der `tag` liegt.
    func ersteAWocheSetzen(_ tag: Tag) {
        aendern(Schrittname.wechselAendern) { p in
            guard case .fortlaufend = p.stundenplan.wechsel else { return }
            p.stundenplan.wechsel = .fortlaufend(ersteAWoche: tag.montagDerWoche)
        }
    }

    /// Ob die ungeraden oder die geraden Kalender- oder Schulwochen A-Wochen sind.
    func aWocheWaehlen(ungerade: Bool) {
        aendern(Schrittname.wechselAendern) { p in
            switch p.stundenplan.wechsel {
            case .keiner, .fortlaufend: break
            case .kalenderwoche: p.stundenplan.wechsel = .kalenderwoche(aUngerade: ungerade)
            case .schulwoche: p.stundenplan.wechsel = .schulwoche(aUngerade: ungerade)
            }
        }
    }

    // ── Mehrere Pläne (E2274) ─────────────────────────────────────────────

    /// Öffnet das Unterblatt „Neuer Plan“.
    func neuenPlanOeffnen() {
        guard let p = planung else { return }
        guard p.stundenplan.plaene.count < Stundenplan.maxPlaene else {
            melden("Mehr als \(Stundenplan.maxPlaene) Pläne sind nicht vorgesehen.", .warnung)
            return
        }
        neuerPlan = Planvorschlag(ab: p.planvorschlag(heute: .heute))
    }

    /// Legt einen Plan an, der ab diesem Tag gilt. `false`, wo keiner beginnen kann (`Planung.planhindernis`).
    @discardableResult
    func planAnlegen(ab tag: Tag) -> Bool {
        guard let p = planung, p.planhindernis(ab: tag) == nil else { return false }
        return aendern(Schrittname.planAnlegen) { $0.stundenplan.planAnlegen(ab: tag) }
    }

    /// Nimmt einen Plan samt seinen Einträgen heraus, ohne Frage: ⌘Z bringt ihn auf derselben Seite zurück.
    func planLoeschen(_ stelle: Int) {
        aendern(Schrittname.planLoeschen) { $0.stundenplan.planLoeschen(stelle) }
    }

    // ── Die Einträge ──────────────────────────────────────────────────────

    /// Trägt eine Zeile ein, immer ohne Raum: Er wechselt auch bei derselben Klasse, darum setzt ihn nur die Lehrkraft (E2301).
    /// Stand der Tag bisher ohne
    /// Uhrzeit und ohne Raum im Plan, etwa aus den Unterrichtstagen einer älteren Planung, tritt die neue Stunde an seine
    /// Stelle. Mit Raum ist er von Hand eingetragen und bleibt.
    @discardableResult
    func unterrichtsstundeEintragen(klasse id: String, tag: Wochentag, lage: Stundenplan.Lage,
                                    plan stelle: Int = 0) -> Stundenplan.Eintrag? {
        guard let p = planung, p.klasse(id) != nil, p.stundenplan.plaene.indices.contains(stelle),
              p.stundenplan.kennt(lage) else { return nil }
        let plan = p.stundenplan.plaene[stelle]
        let neu = Stundenplan.Eintrag(klasseId: id, tag: tag, lage: lage)
        guard !plan.eintraege.contains(where: { $0.platz == neu }) else { return nil }
        guard !neu.hatZeit || !plan.istVoll else {
            unterrichtsstundenVollMelden()
            return nil
        }
        aendern(Schrittname.unterrichtsstundeEintragen) { p in
            if neu.hatZeit {
                p.stundenplan.plaene[stelle].eintraege
                    .removeAll { $0.klasseId == id && $0.tag == tag && !$0.hatZeit && $0.woche == .jede && $0.raum.isEmpty }
            }
            p.stundenplan.plaene[stelle].eintraege.append(neu)
        }
        return neu
    }

    /// Ändert einen Eintrag an seiner Stelle, als ein Schritt. `false`, wenn er nicht mehr da ist, die Zeile an diesem Platz
    /// schon steht oder der Plan voll ist; die beiden letzten Gründe nennt eine Meldung.
    @discardableResult
    func unterrichtsstundeAendern(_ alt: Stundenplan.Eintrag, zu eingabe: Stundenplan.Eintrag, plan stelle: Int = 0,
                                  schritt: String = Schrittname.unterrichtsstundeAendern) -> Bool {
        guard let p = planung, p.klasse(eingabe.klasseId) != nil, p.stundenplan.plaene.indices.contains(stelle),
              p.stundenplan.kennt(eingabe.lage) else { return false }
        let plan = p.stundenplan.plaene[stelle]
        guard let platz = plan.eintraege.firstIndex(of: alt) else { return false }
        var neu = eingabe
        // Wie jeder Text einer Zeile vor der Datei zugeschnitten: Der Leser kürzte sonst beim nächsten Öffnen.
        let raum = Planungsdatei.zugeschnitten(Planungsdatei.einzeilig(eingabe.raum), grenze: Stundenplan.maxRaum)
        neu.raum = raum.text
        guard neu.platz == alt.platz || !plan.eintraege.contains(where: { $0.platz == neu.platz }) else {
            melden("Dieses regelmäßig wiederkehrende Vorhaben steht schon im Stundenplan.", .warnung)
            return false
        }
        guard alt.hatZeit || !neu.hatZeit || !plan.istVoll else {
            unterrichtsstundenVollMelden()
            return false
        }
        aendern(schritt) { $0.stundenplan.plaene[stelle].eintraege[platz] = neu }
        if raum.gekuerzt { kuerzungMelden("Der Raum", grenze: Stundenplan.maxRaum) }
        return true
    }

    /// Legt einen Eintrag in eine andere Zelle des Rasters (E2304). Klasse, Woche und Raum nimmt er mit, kein anderer Eintrag
    /// ändert sich. In einer Stunde gilt deren Zeit. Außerhalb des Zeitrasters behält er eine eigene Uhrzeit; aus einer Stunde
    /// kommt er ohne, denn ihre Zeit gälte dort nicht. In derselben Zelle geschieht nichts, sonst gilt `unterrichtsstundeAendern`.
    @discardableResult
    func unterrichtsstundeVerschieben(_ eintrag: Stundenplan.Eintrag, nach tag: Wochentag, stunde: Int?, plan stelle: Int = 0) -> Bool {
        var neu = eintrag
        neu.tag = tag
        if let stunde {
            neu.lage = .stunde(stunde)
        } else if case .stunde = eintrag.lage {
            neu.lage = .ohneUhrzeit
        }
        guard neu != eintrag else { return false }
        return unterrichtsstundeAendern(eintrag, zu: neu, plan: stelle, schritt: Schrittname.unterrichtsstundeVerschieben)
    }

    func unterrichtsstundeEntfernen(_ eintrag: Stundenplan.Eintrag, plan stelle: Int = 0) {
        aendern(Schrittname.unterrichtsstundeEntfernen) { p in
            guard p.stundenplan.plaene.indices.contains(stelle) else { return }
            p.stundenplan.plaene[stelle].eintraege.removeAll { $0 == eintrag }
        }
    }

    /// Beim Beenden mit offenem Unterblatt „Wiederkehrendes Vorhaben“ oder „Neuer Plan“: dieselbe Frage wie bei „Neue Mitteilung“ (G1), auf dem
    /// Unterblatt. `true`, wenn sie steht; nach „Verwerfen“ setzt `dann` das Beenden fort.
    func stundenplanbogenBeimBeendenFragen(dann: @escaping @MainActor () -> Void) -> Bool {
        guard offenerDialog == .klassen, stundenplanbogen else { return false }
        nachVornFuerFrage()
        fragen(Self.bogenVerwerfenfrage, bestaetigung: "Verwerfen", gefahr: true, ort: .bogen,
               ablehnung: "Weiter bearbeiten", nachDemSchliessen: true) { [weak self] in
            self?.unterrichtsstundeFuer = nil
            self?.neuerPlan = nil
            self?.nachDerAntwort(dann)
        }
        return true
    }

    private func unterrichtsstundenVollMelden() {
        melden("Mehr als \(Stundenplan.maxEintraege) regelmäßig wiederkehrende Vorhaben je Plan sind nicht vorgesehen.", .warnung)
    }
}

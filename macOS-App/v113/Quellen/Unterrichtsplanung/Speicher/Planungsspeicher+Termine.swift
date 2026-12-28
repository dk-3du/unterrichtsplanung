// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Ein Termin samt Rückläufen, dessen Vorhaben ein Handgriff nahm — bis sein
/// Widerrufen ihn zurückbringt.
struct Terminablage: Sendable {
    let anliegen: Anliegen
    let rueckmeldungen: [Rueckmeldung]
    /// Ein neuer Termin (Dialog, Kopie) statt eines zurückgelegten — für die Meldung.
    var neu = false
}

// ── Termin ↔ Vorhaben an der Sitzung (v80, E293) ──────────────────────────
// Die Planung führt, was sie ändert: Nach jeder Zuweisung zieht der Termin
// nach — Handgriff, Widerrufen, Wiederholen, ein Stand vom iPad. Verschwindet
// in der Sitzung ein Vorhaben, geht sein Termin mit und wird gemerkt; kommt es
// zurück, kommt er mit. Beim Öffnen der Verwaltung wird abgeglichen; ein
// Termin ohne sein Vorhaben verliert nur den Verweis und wird genannt.
extension Planungsspeicher {

    /// Die offene Jahresdatei derselben Planung — sonst nichts zu tun.
    private var terminbestand: (planung: Planung, bestand: Lernendenbestand)? {
        guard lernende.schreibbar, let p = planung, let b = lernende.bestand, b.planung == p.erstellt else { return nil }
        return (p, b)
    }

    /// Nach jeder Zuweisung der Planung. `inSitzung`: ein Handgriff oder eine
    /// Rücknahme — dann zählt, was zwischen den Ständen verschwand oder erschien.
    /// Liefert die Planung, wenn sie nachzuziehen ist: Kommt ein Termin mit
    /// weniger Personen zurück, folgt der Haken seines Vorhabens den Ständen,
    /// statt sie zu überschreiben (Z14a-01) — gesetzt vom Aufrufer im `didSet`.
    @discardableResult
    func termineNachfuehren(von alt: Planung?, inSitzung: Bool) -> Planung? {
        guard inSitzung, let alt else {
            termineAbgleichen()
            return nil
        }
        guard let (p, bestand) = terminbestand else { return nil }
        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        var neu = bestand
        // Ging ein Termin mit seinem Vorhaben, kam er zurück oder entstand er neu, sichert `sichern()` die Planung sofort
        // (H1-01, E896 a, E900 a, E901).
        var gingOderKam = false
        for k in Terminabgleich.verschwunden(von: alt, zu: p).sorted() {
            guard let a = neu.anliegen.first(where: { $0.id == k && $0.art == .termin }) else { continue }
            terminablage[k] = Terminablage(anliegen: a, rueckmeldungen: neu.rueckmeldungen.filter { $0.anliegen == k })
            neu = neu.ohneAnliegen(k).bestand
            gingOderKam = true
        }
        var nichtZurueck: [String] = []
        var nachgezogen = p
        for k in Terminabgleich.erschienen(von: alt, zu: p).sorted() where !neu.anliegen.contains(where: { $0.id == k }) {
            guard let gemerkt = terminablage[k] else { continue }
            guard let zurueck = Self.zurueckgelegt(gemerkt, in: neu) else {
                // Bleibt gemerkt: Mit Platz bringt ein späteres ⌘Z ihn doch (Z14a-04).
                nichtZurueck.append(Self.nichtZurueck(gemerkt, in: neu))
                continue
            }
            terminablage[k] = nil
            neu = zurueck
            gingOderKam = true
            let fehlend = Set(gemerkt.anliegen.betroffene).subtracting(neu.lernende.map(\.id))
            if !fehlend.isEmpty { fehlendePersonen[k] = fehlend }
            guard !gemerkt.neu, let a = neu.anliegen.first(where: { $0.id == k }),
                  let i = nachgezogen.eintraege.firstIndex(where: { $0.termin == k }) else { continue }
            let stattgefunden = Terminabgleich.stattgefunden(a, Lernendenverzeichnis(neu))
            if nachgezogen.eintraege[i].erledigt != stattgefunden {
                nachgezogen.eintraege[i].erledigt = stattgefunden
                nachgezogen.eintraege[i].statusGeaendert = jetzt
            }
        }
        neu = Terminabgleich.ausPlanung(nachgezogen, neu, jetzt: jetzt)
        if neu != bestand, let grund = lernende.setzen(neu), grund != nachfuehrgrund {
            melden(grund.satzanfang.nachVorgangAlsSatz("Der Termin ließ sich nicht nachführen"), .warnung)
        }
        if gingOderKam { terminfolgeSofort = true }
        for text in nichtZurueck { melden(text, .warnung) }
        return nachgezogen == p ? nil : nachgezogen
    }

    /// Beim Öffnen der Verwaltung und bei jedem Wechsel des Schauplatzes:
    /// Planung → Termin; ein Termin, dessen Vorhaben fehlt, verliert nur den
    /// Verweis — gelöscht wird beim Öffnen nichts.
    func termineAbgleichen() {
        guard let (p, bestand) = terminbestand else { return }
        let verwaist = Terminabgleich.verwaiste(p, bestand)
        let neu = Terminabgleich.ausPlanung(p, Terminabgleich.ohneRueckverweis(verwaist, bestand),
                                            jetzt: Zeitrechnung.jetztAlsZeitstempel())
        guard neu != bestand else { return }
        if let grund = lernende.setzen(neu) {
            melden(grund.satzanfang.nachVorgangAlsSatz("Die Termine ließen sich nicht abgleichen"), .warnung)
            return
        }
        if !verwaist.isEmpty {
            melden(verwaist.count == 1
                   ? "1 Termin hat sein Vorhaben in der Planung verloren und bleibt ohne Vorhaben."
                   : "\(verwaist.count) Termine haben ihr Vorhaben in der Planung verloren und bleiben ohne Vorhaben.",
                   .warnung)
        }
    }

    /// Ein gemerkter Termin zurück — nur mit den Personen, die es noch gibt (ohne Grenze, E978),
    /// und nur, solange die Grenze der Anliegen ihn trägt.
    /// `nil`: Er kommt nicht (W1-05, W1-02) — ein Termin ohne Person entsteht
    /// nie (E295), und über der Grenze ließe sich die Jahresdatei nicht mehr schreiben.
    private static func zurueckgelegt(_ gemerkt: Terminablage, in bestand: Lernendenbestand) -> Lernendenbestand? {
        let personen = Set(bestand.lernende.map(\.id))
        var a = gemerkt.anliegen
        a.betroffene = a.betroffene.filter(personen.contains)
        guard !a.betroffene.isEmpty, bestand.anliegen.count < Lernendendatei.maxAnliegen else { return nil }
        var neu = bestand
        neu.anliegen.append(a)
        neu.rueckmeldungen += gemerkt.rueckmeldungen.filter { a.betroffene.contains($0.lernender) }
        return neu
    }

    /// Warum ein gemerkter Termin nicht kam — das Vorhaben trägt seine Kennzeichnung weiter.
    private static func nichtZurueck(_ gemerkt: Terminablage, in bestand: Lernendenbestand) -> String {
        let personen = Set(bestand.lernende.map(\.id))
        let grund = gemerkt.anliegen.betroffene.contains(where: personen.contains)
            ? Lernendendatei.vollmeldung
            : "Seine Personen gibt es nicht mehr."
        return "Der Termin „\(gemerkt.anliegen.titel)“ \(gemerkt.neu ? "wurde nicht angelegt" : "kam nicht zurück"): "
            + "\(grund) Das Vorhaben bleibt als Termin gekennzeichnet; „Nicht mehr als Termin führen …“ entfernt die "
            + "Kennzeichnung."
    }

    /// Was aus der Kopie eines Vorhabens wurde (E294).
    enum Terminkopie { case keinTermin, termin, ohneTermin }

    /// Die Kopie eines Termin-Vorhabens wird ein eigener Termin (E294): dieselben
    /// Personen, Titel, Uhrzeit und Notiz, Stand offen, derselbe Wochentag in der
    /// Zielwoche. Der neue Termin wird in die Ablage gelegt — das Nachführen nach
    /// dem Einsetzen holt ihn von dort, ⌘Z nimmt ihn wieder mit. Ohne offene
    /// Verwaltung oder ohne Original-Termin bleibt eine gewöhnliche Kopie: ohne
    /// Termin, ohne Tag. `kopie` trägt schon ihre neue Kennung und Zielwoche.
    func terminkopie(_ kopie: inout Vorhaben, vonWoche alt: Int) -> Terminkopie {
        guard kopie.istTermin else { return .keinTermin }
        // An der Grenze der Anliegen — mitgezählt, was diese Kopien schon vorgemerkt haben — bleibt sie gewöhnlich (Z14a-03).
        let vorgemerkt = terminablage.values.filter(\.neu).count
        guard let (p, bestand) = terminbestand, let tag = kopie.datum,
              bestand.anliegen.count + vorgemerkt < Lernendendatei.maxAnliegen,
              let original = bestand.anliegen.first(where: { $0.id == kopie.termin && $0.art == .termin }) else {
            kopie.termin = ""
            kopie.terminzeit = ""
            return .ohneTermin
        }
        var id = Kennung.neu("m")
        while bestand.anliegen.contains(where: { $0.id == id }) || terminablage[id] != nil { id = Kennung.neu("m") }
        let neuerTag = tag.plus(tage: (kopie.woche - alt) * 7)
        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        var neu = original
        neu.id = id
        neu.datum = neuerTag.iso
        neu.angelegt = jetzt
        neu.geaendert = jetzt
        neu.planung = p.erstellt
        neu.vorhaben = kopie.id
        terminablage[id] = Terminablage(anliegen: neu, rueckmeldungen: [], neu: true)
        kopie.termin = id
        kopie.datum = neuerTag
        kopie.erledigt = false
        return .termin
    }

    /// Die Meldungen nach dem Einsetzen von Kopien (E294).
    func terminkopienMelden(termine: Int, ohneTermin: Int) {
        if termine > 0 {
            melden(termine == 1
                   ? "Die Kopie ist ein eigener Termin für dieselben Personen — am selben Wochentag der neuen Woche."
                   : "\(termine) Kopien sind eigene Termine für dieselben Personen — am selben Wochentag der neuen Woche.")
        }
        if ohneTermin > 0 {
            melden((ohneTermin == 1 ? "Die Kopie ist kein Termin" : "\(ohneTermin) Kopien sind keine Termine")
                   + ": Die Lernendenverwaltung ist nicht offen, der Termin besteht nicht mehr, oder die Grenze der "
                   + "Anliegen ist erreicht.", .warnung)
        }
    }

    // ── Vorhaben → Termin im Dialog (AP13c-2, E295) ───────────────────────

    /// Was das Vorhaben nach dem Dialog am Termin trägt — und, wenn sich die
    /// Personen änderten, ob danach alle stattgefunden haben.
    struct Terminstand {
        var kennung: String
        var zeit: String
        var erledigt: Bool?
        /// Änderten sich die Personen oder der Haken, gehören Personen und Stände in denselben Schritt wie die Planung (G110-22,
        /// E2383, E2388).
        var beiwerk: Ruecknahme<Planung>.Beiwerk?
    }

    /// Vor dem Schritt: ein neuer Termin über die Ablage (das Nachführen holt
    /// ihn, ⌘Z nimmt ihn mit), geänderte Personen direkt in die Jahresdatei
    /// (ohne Grenze, E978); abgeschaltet bleibt keine Kennung — das Nachführen
    /// nimmt den Termin, auch ohne offene Verwaltung wie im Kontextmenü (W2-02;
    /// der Termin verliert dann beim nächsten Öffnen seinen Verweis). Sonst
    /// bleibt ohne offene Verwaltung der Termin, wie er war.
    func terminVorbereiten(_ entwurf: VorhabenEntwurf, bisher: Vorhaben?, vorhaben: String,
                           titel: String) -> Terminstand {
        let ohne = Terminstand(kennung: "", zeit: "", erledigt: nil)
        guard entwurf.alsTermin else { return ohne }
        guard let (p, bestand) = terminbestand else {
            return Terminstand(kennung: bisher?.termin ?? "", zeit: bisher?.terminzeit ?? "", erledigt: nil)
        }
        guard let tag = entwurf.datum else { return ohne }
        let zeit = Lernendenbestand.uhrzeit(entwurf.terminzeit) ?? ""
        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        let bekannt = Set(bestand.lernende.map(\.id))
        let personen = entwurf.terminpersonen.filter(bekannt.contains)
        if let k = bisher?.termin, !k.isEmpty, bestand.anliegen.contains(where: { $0.id == k && $0.art == .termin }) {
            // Auf einmal statt je Person (Z-BB8-W2-01, NF-05): bei 2 000 Personen und 50 000 Rückläufen sonst bis zu 3 s.
            var neu = bestand.mitBetroffenen(k, personen, jetzt: jetzt)
            // Ein im Dialog geänderter Haken wirkt ausdrücklich, mit den Personen von jetzt —
            // nicht erraten aus der Abweichung, die neue Personen verdecken (E298, Z14a-02).
            if entwurf.hakenGeaendert, let jetzig = neu.anliegen.first(where: { $0.id == k }) {
                neu = Terminabgleich.mitHaken(entwurf.erledigt, jetzig, neu, jetzt: jetzt)
            }
            guard neu != bestand else { return Terminstand(kennung: k, zeit: zeit, erledigt: nil) }
            let wechsel = Terminabgleich.Personenwechsel(von: neu, nach: bestand, termin: k)
            terminpersonenSchreiben(neu, personen: wechsel?.wechseltPersonen ?? true)
            let erledigt = neu.anliegen.first { $0.id == k }.map { Terminabgleich.stattgefunden($0, Lernendenverzeichnis(neu)) }
            var stand = Terminstand(kennung: k, zeit: zeit, erledigt: erledigt ?? false)
            if !lernende.aufnahmeOffen, let wechsel {
                stand.beiwerk = personenBeiwerk([wechsel])
            }
            return stand
        }
        var id = Kennung.neu("m")
        while bestand.anliegen.contains(where: { $0.id == id }) || terminablage[id] != nil { id = Kennung.neu("m") }
        terminablage[id] = Terminablage(anliegen: Anliegen(
            id: id, art: .termin, titel: Lernendenbestand.zeile(titel, Lernendendatei.maxTitel), lerngruppe: "",
            betroffene: personen, datum: tag.iso, frist: "", uhrzeit: zeit, notiz: "", angelegt: jetzt, geaendert: jetzt,
            planung: p.erstellt, vorhaben: vorhaben), rueckmeldungen: [], neu: true)
        return Terminstand(kennung: id, zeit: zeit, erledigt: nil)
    }

    /// Schreibt geänderte Personen oder, mit `personen: false`, bloße Stände in die Jahresdatei und meldet, wenn es nicht geht.
    private func terminpersonenSchreiben(_ bestand: Lernendenbestand, personen: Bool) {
        guard let grund = lernende.setzen(bestand) else { return }
        if !personen { nachfuehrgrund = grund }
        melden(grund.satzanfang.nachVorgangAlsSatz(personen ? "Die Personen des Termins ließen sich nicht schreiben"
                                                            : "Der Termin ließ sich nicht nachführen"), .warnung)
    }

    /// Die Personen eines Termins im Verlauf der Planung (G110-22, E2383): „Übernehmen“ schreibt sie sofort in die Jahresdatei,
    /// und wer herausgeht, verliert dort seinen Rücklauf. Die Tasche trägt den Weg des nächsten Griffs, zuerst den zurück;
    /// jeder Griff legt den Gegenweg hinein, gemessen an dem, was er wirklich geändert hat.
    private func personenBeiwerk(_ zurueck: [Terminabgleich.Personenwechsel]) -> Ruecknahme<Planung>.Beiwerk {
        let tasche = Ruecknahme<Planung>.Tasche(zurueck)
        let personen = zurueck.contains(where: \.wechseltPersonen)
        let griff: @MainActor () -> Void = { [weak self] in
            guard let self, let wechsel = tasche.inhalt else { return }
            // Ohne offene Verwaltung wirkt ab hier allein der Haken, wie bei einem Schritt ohne Beiwerk.
            guard let bestand = terminbestand?.bestand else { return tasche.inhalt = nil }
            let jetzt = Zeitrechnung.jetztAlsZeitstempel()
            let bekannt = Set(bestand.lernende.map(\.id))
            for w in wechsel {
                let fehlend = Set(w.kommen.map(\.person)).subtracting(bekannt)
                if !fehlend.isEmpty { fehlendePersonen[w.termin] = fehlend }
            }
            let neu = wechsel.reduce(bestand) { $1.angewandt(auf: $0, jetzt: jetzt) }
            tasche.inhalt = wechsel.compactMap { Terminabgleich.Personenwechsel(von: neu, nach: bestand, termin: $0.termin) }
            guard neu != bestand else { return }
            terminpersonenSchreiben(neu, personen: personen)
            // Die Planung kommt sofort dazu, wie bei einem Termin, der ging oder kam (H1-01); beim bloßen Haken nicht (E901).
            if personen { terminfolgeSofort = true }
        }
        return Ruecknahme<Planung>.Beiwerk(
            moeglich: { [weak self] _ in
                // Ohne Verschlüsselung gibt es keine Lernendendaten mehr: Die Planung geht allein zurück.
                // Ändert der Schritt nur Stände, geht sie auch bei geschlossener Verwaltung zurück: Der Haken wirkt beim Öffnen.
                guard let self, let wechsel = tasche.inhalt, lernende.quelle != .aus else { return nil }
                if personen, !lernende.schreibbar || lernende.aufnahmeOffen { return lernende.sperrhinweis }
                guard let bestand = terminbestand?.bestand else { return nil }
                let zahl = wechsel.reduce(bestand) { $1.angewandt(auf: $0, jetzt: bestand.geaendert) }.rueckmeldungen.count
                return zahl > max(Lernendendatei.maxRueckmeldungen, bestand.rueckmeldungen.count)
                    ? Lernendenbestand.ruecklaufgrenzmeldung(zahl) : nil
            },
            zurueck: griff, vor: griff,
            ausrichten: { [weak self] stand in
                tasche.inhalt == nil ? stand : zurueck.reduce(stand) { self?.mitHakenNachStaenden($0, termin: $1.termin) ?? $0 }
            })
    }

    /// Ändert ein Schritt den Haken eines Termins, ändert er damit Stände in der Jahresdatei (E298). Der Schritt trägt sie, damit ⌘Z
    /// genau sie zurücklegt: Aus dem Haken allein ließe sich nicht sagen, wer vorher „abgesagt“ hatte und wann jemand da war.
    /// `staendeDavor` ist die Jahresdatei vor dem Schritt. Ohne offene Verwaltung trägt er nichts, dann wirkt der Haken wie bisher.
    func hakenBeiwerk(vorher: Planung, nachher: Planung, staendeDavor: Lernendenbestand?) -> Ruecknahme<Planung>.Beiwerk? {
        guard let staendeDavor, !lernende.aufnahmeOffen, let danach = terminbestand?.bestand, danach != staendeDavor else { return nil }
        let davor = Terminabgleich.verbunden(vorher)
        let wechsel = nachher.eintraege.filter { v in v.istTermin && davor[v.termin].map { $0.erledigt != v.erledigt } == true }
            .compactMap { Terminabgleich.Personenwechsel(von: danach, nach: staendeDavor, termin: $0.termin) }
        return wechsel.isEmpty ? nil : personenBeiwerk(wechsel)
    }

    /// Sagt nach ⌘Z oder ⇧⌘Z, was an Terminen nicht zurückkam. Sonst sähe der Schritt wie wirkungslos aus. Erst nach dem Schritt,
    /// damit Titel und Haken die von jetzt sind. Je Art eine Meldung statt einer je Termin: Mehrere Termine tragen oft denselben
    /// Titel (E2393). `ziel` ist die Aufnahme, die der Schritt zurücklegt, `gegenueber` die andere, `vorher` die Planung vor dem Schritt.
    func ruecknahmeMelden(ziel: Planung, gegenueber: Planung, vorher: Planung?) {
        defer { fehlendePersonen = [:] }
        // Wer fehlt, weil es ihn nicht mehr gibt (E2390). Den Namen nennt die Meldung nicht: Die Person ist gelöscht.
        let termine = terminbestand?.bestand.anliegen.filter { fehlendePersonen[$0.id] != nil } ?? []
        if let erster = termine.first {
            let zahl = termine.reduce(into: Set<String>()) { $0.formUnion(fehlendePersonen[$1.id] ?? []) }.count
            let wohin = termine.count == 1 ? "den Termin „\(erster.titel)“" : "\(termine.count) Termine"
            melden(zahl == 1 ? "Eine Person kam nicht in \(wohin) zurück: Es gibt sie nicht mehr."
                             : "\(zahl) Personen kamen nicht in \(wohin) zurück: Es gibt sie nicht mehr.", .warnung)
        }
        // Ein Haken, den der Schritt ändern sollte, der aber den Ständen folgt (`mitHakenNachStaenden`). Fehlt am Termin jemand,
        // sagt das schon die Meldung davor. Stand der Haken vor dem Schritt anders, blieb er nicht: Er folgt gerade den Ständen (BW8-R-02).
        guard let planung, let vorher else { return }
        let (andere, jetzige) = (Terminabgleich.verbunden(gegenueber), Terminabgleich.verbunden(planung))
        let vorige = Terminabgleich.verbunden(vorher)
        let abweichend = ziel.eintraege.filter { v in
            v.istTermin && fehlendePersonen[v.termin] == nil && andere[v.termin].map { $0.erledigt != v.erledigt } == true
                && jetzige[v.termin].map { $0.id == v.id && $0.erledigt != v.erledigt } == true
                && vorige[v.termin].map { $0.erledigt != v.erledigt } == true
        }
        let (ohne, mit) = (abweichend.filter(\.erledigt), abweichend.filter { !$0.erledigt })
        func titel(_ v: Vorhaben) -> String { (jetzige[v.termin] ?? v).anzeigeTitel }
        if let v = ohne.first {
            melden(ohne.count == 1
                   ? "Das Vorhaben „\(titel(v))“ bleibt ohne Haken: Nicht jede Person des Termins steht auf „stattgefunden“."
                   : "\(ohne.count) Vorhaben bleiben ohne Haken: Nicht jede Person ihrer Termine steht auf „stattgefunden“.", .warnung)
        }
        if let v = mit.first {
            melden(mit.count == 1
                   ? "Das Vorhaben „\(titel(v))“ behält den Haken: Jede Person des Termins steht auf „stattgefunden“."
                   : "\(mit.count) Vorhaben behalten den Haken: Jede Person ihrer Termine steht auf „stattgefunden“.", .warnung)
        }
    }

    /// Der Haken des Vorhabens folgt den Ständen, die am Termin stehen, statt sie zu überschreiben (wie Z14a-01). Abweichen kann
    /// er, wenn eine Person nicht zurückkam, weil es sie nicht mehr gibt, oder wenn sich ein Stand inzwischen geändert hat.
    private func mitHakenNachStaenden(_ stand: Planung, termin: String) -> Planung {
        guard let bestand = terminbestand?.bestand, let i = stand.eintraege.firstIndex(where: { $0.termin == termin }),
              let a = bestand.anliegen.first(where: { $0.id == termin && $0.art == .termin }), !a.betroffene.isEmpty else { return stand }
        var neu = stand
        neu.eintraege[i].erledigt = Terminabgleich.stattgefunden(a, Lernendenverzeichnis(bestand))
        return neu
    }

    /// „Übernehmen“ im Vorhaben-Dialog: Was einem Termin fehlt, sagt die
    /// Meldung; wird ein Termin abgeschaltet, fragt die Rückfrage (E295).
    func vorhabenSichernFragen(_ entwurf: VorhabenEntwurf) {
        if let fehlt = entwurf.terminFehlt(verwaltungOffen: terminbestand != nil) {
            // Auf den Reiter, auf dem sich der Grund beheben lässt (E374, E732).
            if let reiter = entwurf.reiterDesGrundes(verwaltungOffen: terminbestand != nil) { vorhabenReiter = reiter }
            melden(fehlt, .warnung)
            return
        }
        let bisher = entwurf.vorhabenId.flatMap { id in planung?.eintraege.first { $0.id == id } }
        // Beide Abweisungen stehen auf „Termin“: Dort lässt sich der Schalter ausschalten (G1-03, wie E374).
        if entwurf.alsTermin, bisher?.istTermin != true, terminbestand == nil {
            vorhabenReiter = .termin
            melden(VorhabenEntwurf.termineNurMitVerwaltung, .warnung)
            return
        }
        // Ein neuer Termin über der Grenze der Anliegen ließe die Jahresdatei
        // nicht mehr schreiben (W1-02) — der Dialog bleibt offen.
        // Gezählt wird die Jahresdatei, in der der Termin entstünde — nur die dieser Planung (BL4a-1, wie `hatTermin`).
        if entwurf.alsTermin, let bestand = terminbestand?.bestand, bisher.map(hatTermin) != true,
           bestand.anliegen.count >= Lernendendatei.maxAnliegen {
            vorhabenReiter = .termin
            // Mit dem Oberbegriff wie die beiden anderen Grenzmeldungen (E810, E822).
            melden("Höchstens \(Lernendendatei.maxAnliegen) Anliegen je Schuljahr — der Termin wurde nicht angelegt.",
                   .warnung)
            return
        }
        guard entwurf.terminAbgeschaltet, let bisher, hatTermin(bisher),
              let termin = lernende.bestand?.anliegen.first(where: { $0.id == bisher.termin }) else {
            vorhabenSichern(entwurf)
            return
        }
        fragen("Den Termin „\(termin.titel)“ in der Lernendenverwaltung löschen?\n\n"
               + "Das Vorhaben bleibt in der Planung. Mit dem Termin werden auch die Stände seiner Personen gelöscht.",
               bestaetigung: "Löschen", gefahr: true, ort: .vorhaben, nachDemSchliessen: true) { [weak self] in
            self?.vorhabenSichern(entwurf)
        }
    }

    /// Ob sich Vorhaben dieser Planung als Termin kennzeichnen lassen (E296).
    var termineMoeglich: Bool { terminbestand != nil }

    /// Aus dem Kontextmenü (E296): „Nicht mehr als Termin führen …“ — mit derselben
    /// Rückfrage wie im Dialog; der Termin geht mit, ⌘Z bringt beide.
    func terminkennzeichnungEntfernenFragen(_ id: String) {
        guard let v = planung?.eintraege.first(where: { $0.id == id }), v.istTermin else { return }
        let entfernen: @MainActor () -> Void = { [weak self] in
            self?.aendern(Schrittname.terminkennzeichnungEntfernen) { p in
                guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
                p.eintraege[stelle].termin = ""
                p.eintraege[stelle].terminzeit = ""
            }
        }
        guard hatTermin(v), let termin = lernende.bestand?.anliegen.first(where: { $0.id == v.termin }) else {
            entfernen()
            return
        }
        fragen("Den Termin „\(termin.titel)“ in der Lernendenverwaltung löschen?\n\n"
               + "Das Vorhaben bleibt in der Planung. Mit dem Termin werden auch die Stände seiner Personen gelöscht.",
               bestaetigung: "Löschen", gefahr: true, ort: .hauptansicht, nachDemSchliessen: true) { entfernen() }
    }

    /// Ob ein Vorhaben ein Termin der offenen Verwaltung ist — für die Rückfrage. Unter denselben Bedingungen, unter
    /// denen er mitgeht (`terminbestand`): Die Jahresdatei muss schreibbar sein und zu dieser Planung gehören (Z-BK1-06);
    /// sonst nennte die Rückfrage einen Termin, der bleibt.
    func hatTermin(_ vorhaben: Vorhaben) -> Bool {
        vorhaben.istTermin
            && terminbestand?.bestand.anliegen.contains { $0.id == vorhaben.termin && $0.art == .termin } == true
    }

    /// Ob ein Termin ein Vorhaben in der Planung hat — für die Rückfrage im Blatt.
    func hatVorhaben(_ termin: String) -> Bool {
        planung?.eintraege.contains { $0.termin == termin } == true
    }

    /// „Übernehmen“ des Blatts mit den Terminen: erst die Jahresdatei samt
    /// Rückverweisen, dann die Planung als ein Schritt „Termine übernehmen“ —
    /// so findet das Nachführen danach beide Seiten gleich. Die Wünsche
    /// (neue Termine, die ein Vorhaben bekommen sollen) trägt der Stand selbst
    /// (W3-03); geschrieben wird er ohne sie.
    func termineUebernehmen(_ entwurf: Lernendenbestand, ausgang: Lernendenbestand? = nil,
                            herkunftVersucht: Bool = false) -> String? {
        // Solange die Jahresdatei auf der Platte ungelesen ist, nimmt der Dienst keinen Stand an (R102-W1-09) — dann
        // folgen ihm auch die Planung und die Sitzpläne nicht.
        if lernende.aufnahmeOffen { return lernende.sperrhinweis }
        let (tischeFort, ohneTischwahl) = entwurf.tischwahl
        let (wuensche, ohneWuensche) = ohneTischwahl.terminwuensche
        var neu = ohneWuensche
        let sitzung = lernende.bestand
        // Die erste Jahresdatei bindet sich an die Herkunft der Planung — die steht vorher auf der Platte (W1-06, A4).
        // Gelingt das nicht, gilt der Stand trotzdem für die Sitzung — gesagt, nicht verworfen (Z14c-01).
        if !herkunftVersucht, lernende.schreibbar, sitzung == nil, let p = planung, neu.planung == p.erstellt,
           herkunftSichern() != nil {
            melden("Die Planung ließ sich nicht sichern, daher steht ihre Herkunft noch nicht auf der Platte. Erst nach "
                   + "einer gelungenen Sicherung ordnet die App die Lernendendaten verlässlich der Planung zu.",
                   .warnung)
        }
        // Was das Blatt an Terminen nicht anfasste, behält den Stand der Sitzung (offener Punkt 3).
        if let ausgang, let sitzung {
            neu = Terminabgleich.mitStandDerSitzung(neu, ausgang: ausgang.terminwuensche.bestand, sitzung: sitzung)
        }
        // Ein geänderter Bestand trägt den Stempel der Änderung (W1-09) — auch eine, die erst
        // der Abgleich mit der Planung bringt, etwa ein Rückverweis (Z14c-07).
        func gestempelt(_ b: Lernendenbestand) -> Lernendenbestand {
            guard let sitzung, b != sitzung else { return b }
            var gestempelt = b
            gestempelt.geaendert = Zeitrechnung.jetztAlsZeitstempel()
            return gestempelt
        }
        // Endgültig gelöschte Personen lassen ihre Tische los (E304) — der Name am Tisch bleibt. Wer eine Lerngruppe
        // verließ, verlässt die Sitzpläne ihrer Zeilen; geänderte Namen folgen an gebundenen Tischen (E367, E390).
        let geloescht = Set(sitzung?.lernende.map(\.id) ?? []).subtracting(neu.lernende.map(\.id))
        let folgen = sitzung.map { Sitzplanfolgen(vorher: $0, nachher: neu, planung: planung?.erstellt) }
        defer {
            // Wer mit „Löschen und Tisch(e) entfernen“ ging, nimmt seine Tische mit (AY6a, E884 b); die übrigen bleiben,
            // wie sie sind — Platz, Name, Bindung; die Lücke bleibt.
            sitzplaene.tischeEntfernen(geloescht.intersection(tischeFort))
            sitzplaene.bindungenLoesen(geloescht)
            if let folgen { sitzplanfolgenAnwenden(folgen) }
        }
        guard let p = planung, neu.planung == p.erstellt, lernende.schreibbar else { return lernende.setzen(gestempelt(neu)) }
        let vorher = lernende.bestand ?? .leer(planung: neu.planung, schuljahr: neu.schuljahr, jetzt: neu.erstellt)
        let u = Terminabgleich.inPlanung(p, vorher: vorher, nachher: neu, wuensche: wuensche,
                                         jetzt: Zeitrechnung.jetztAlsZeitstempel())
        for k in u.entfernt {
            guard let a = vorher.anliegen.first(where: { $0.id == k }) else { continue }
            terminablage[k] = Terminablage(anliegen: a, rueckmeldungen: vorher.rueckmeldungen.filter { $0.anliegen == k })
        }
        // Was die Platte nicht trägt, gilt für die Sitzung — die Planung folgt
        // ihm trotzdem, sonst zeigten Termine auf Vorhaben, die es nicht gibt (W2-01).
        lernende.setzen(gestempelt(u.bestand))
        if u.planung != p {
            aendern(Schrittname.termineUebernehmen, staendeDavor: vorher) { $0 = u.planung }
            // Steht die Jahresdatei auf der Platte, kommt die Planung, die ihr folgt, sofort dazu (B109, E887 a): Endete
            // die App in der Entprellung, läse der nächste Start sonst eine neue Jahresdatei neben einer alten Planung.
            // Trägt die Platte die Jahresdatei nicht, folgt die Planung trotzdem (W2-01) — und `jetztSichern` versucht
            // die Jahresdatei dabei noch einmal.
            jetztSichern()
        }
        if u.ausserhalb > 0 {
            melden(u.ausserhalb == 1
                   ? "1 Termin liegt außerhalb der Planung: Ein neuer wird im Raster nicht eingetragen, ein verbundener "
                     + "behält den Tag seines Vorhabens."
                   : "\(u.ausserhalb) Termine liegen außerhalb der Planung: Neue werden im Raster nicht eingetragen, "
                     + "verbundene behalten den Tag ihres Vorhabens.", .warnung)
        }
        // Der Stand nach dem letzten Versuch — `jetztSichern` kann die Jahresdatei eben noch geschrieben haben (Z-AY7-01).
        return lernende.ungesichert
    }
}

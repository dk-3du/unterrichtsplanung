// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// ── Titel, Einstellungen, unterrichtsfreie Zeiten, Klassen, Farben, Prüfungen, Heute, Sperrzeiträume ───
extension Planungsspeicher {

    // ── Titel und Einstellungen ───────────────────────────────────────────

    /// Der Titel als Bindung für die Fensterleiste; entprellt geschrieben, weil
    /// jeder Tastendruck sonst einen Neuaufbau des Rasters nach sich zöge.
    var planungstitel: String {
        get { planung?.titel ?? "Unterrichtsplanung" }
        set {
            guard planung != nil else { return }
            titelentwurf = newValue
            titelentpreller.nach(400) { [weak self] in
                guard let self, let entwurf = titelentwurf else { return }
                titelentwurf = nil
                titelSetzen(entwurf)
            }
        }
    }

    func titelSetzen(_ titel: String) {
        let gekappt = Planungsspeicher.aufNamenslaenge(titel)
        aendern(Schrittname.planungstitelAendern, kennung: "titel") { $0.titel = gekappt }
        if gekappt != titel { kuerzungMelden("Der Titel") }
    }

    /// Vorhaben hinter der neuen letzten Woche gehen verloren — deshalb vorher
    /// die Rückfrage.
    /// `bezeichnung` gilt im selben Schritt (HP105-01, E2137), zugeschnitten wie beim Anlegen; unverändert oder `nil` bleibt sie,
    /// wie sie ist.
    func einstellungenUebernehmen(bezeichnung: String? = nil, start: Tag, wochen: Int, ersterSchultag: Tag?) {
        guard let aktuell = planung else { return }
        let anzahl = min(Kennwerte.wochenMax, max(1, wochen))
        let entfallende = aktuell.eintraege.filter { $0.woche >= anzahl }

        // Ein Tag außerhalb des Zeitraums ließe die Zählung still auf die Herleitung zurückfallen.
        if let erster = ersterSchultag, !erster.liegtImZeitraum(start: start, wochen: anzahl) {
            melden("Der erste Schultag liegt außerhalb des Planungszeitraums.", .warnung)
            return
        }

        let neuerTitel = bezeichnung.flatMap { $0 == aktuell.titel ? nil : Planungsdatei.planungstitel($0) }
        let gekuerzt = bezeichnung.map {
            Planungsdatei.zugeschnitten($0, grenze: Planungsdatei.maxNamenslaenge, leerraum: .whitespaces).gekuerzt
        } ?? false

        let uebernehmen: @MainActor () -> Void = { [weak self] in
            guard let self, planung != nil else { return }
            aendern(Schrittname.einstellungenUebernehmen) { p in
                if let neuerTitel { p.titel = neuerTitel }
                p.start = start.montagDerWoche
                p.wochen = anzahl
                p.ersterSchultag = ersterSchultag
                p.eintraege.removeAll { $0.woche >= anzahl }
                // `frei` und `zellenfrei` bleiben stehen wie `ferien` und
                // `sperrzeiten` — sie hängen am Montagsdatum, nicht am Spaltenindex,
                // werden nur über die Wochenliste nachgeschlagen und sind
                // gedeckelt. Gefiltert verschwänden sie beim bloßen Verschieben des
                // Starts still und wären nicht zurückzuholen.

            }
            offenerDialog = nil
            melden("Einstellungen übernommen.")
            if neuerTitel != nil, gekuerzt { kuerzungMelden("Der Titel") }
        }

        if !entfallende.isEmpty {
            fragen(kuerzungsfrage(entfallende),
                   bestaetigung: "Entfernen", gefahr: true, ort: .einstellungen,
                   nachDemSchliessen: true, handlung: uebernehmen)
        } else {
            uebernehmen()
        }
    }

    /// Die Rückfrage vor dem Kürzen der Planung. Sie nennt auch die Termine, die mit ihren Vorhaben gehen, wie beim Entfernen
    /// einer Auswahl (G110-25, E2384).
    private func kuerzungsfrage(_ vorhaben: [Vorhaben]) -> String {
        let termine = Set(vorhaben.filter { hatTermin($0) }.map(\.termin)).count
        let eines = vorhaben.count == 1
        let satz = eines && termine == 1
            ? "\n\nMit dem Vorhaben wird auch sein Termin in der Lernendenverwaltung gelöscht."
            : Planungsspeicher.termineSatz(termine)
        return (eines ? "1 Vorhaben liegt hinter der neuen letzten Woche und wird entfernt."
                      : "\(vorhaben.count) Vorhaben liegen hinter der neuen letzten Woche und werden entfernt.")
            + satz + (satz.isEmpty ? " " : "\n\n") + "Fortfahren?"
    }

    // ── Unterrichtsfreie Zeiten ───────────────────────────────────────────

    func wocheFreiSchalten(_ woche: Woche) {
        let frei = planung?.frei.contains(woche.montag) == true
        aendern(frei ? Schrittname.wocheUnterricht : Schrittname.wocheFrei) { p in
            if p.frei.contains(woche.montag) { p.frei.remove(woche.montag) }
            else { p.frei.insert(woche.montag) }
        }
    }

    func zelleFreiSchalten(klasse: String, woche: Woche) {
        let zelle = FreieZelle(klasseId: klasse, woche: woche.montag)
        let frei = planung?.zellenfrei.contains(zelle) == true
        aendern(frei ? Schrittname.zelleUnterricht : Schrittname.zelleFrei) { p in
            if p.zellenfrei.contains(zelle) { p.zellenfrei.remove(zelle) }
            else { p.zellenfrei.insert(zelle) }
        }
    }

    @discardableResult
    func ferienHinzufuegen() -> String? {
        guard let p = planung else { return nil }
        let letzte = p.ferien.map(\.bis).max()
        let start = letzte?.plus(tage: 7) ?? p.start
        let montag = start.montagDerWoche
        let neu = Ferienzeitraum(id: Kennung.neu("f"), name: "Ferien",
                                 von: montag, bis: montag.plus(tage: 4))
        aendern(Schrittname.ferienHinzufuegen) { $0.ferien.append(neu) }
        return neu.id
    }

    /// Nur den Namen: Ein entprellter Schreibvorgang trüge sonst den alten
    /// Zeitraum mit sich und nähme eine Datumsänderung zurück.
    func ferienNamenSetzen(id: String, name: String) {
        let gekappt = Planungsspeicher.aufNamenslaenge(name)
        aendern(Schrittname.ferienUmbenennen, kennung: id) { p in
            guard let stelle = p.ferien.firstIndex(where: { $0.id == id }) else { return }
            p.ferien[stelle].name = gekappt
        }
        if gekappt != name { kuerzungMelden("Die Bezeichnung des Ferienzeitraums") }
    }

    func ferienAendern(_ zeitraum: Ferienzeitraum) {
        // Mit Kennung: Ein Datumsfeld meldet beim Ziehen mehrfach (B12).
        aendern(Schrittname.ferienAendern, kennung: zeitraum.id) { p in
            guard let stelle = p.ferien.firstIndex(where: { $0.id == zeitraum.id }) else { return }
            p.ferien[stelle] = zeitraum
        }
    }

    func ferienEntfernen(_ id: String) {
        aendern(Schrittname.ferienEntfernen) { $0.ferien.removeAll { $0.id == id } }
    }

    // ── Klassen ───────────────────────────────────────────────────────────

    /// Liefert die Kennung, damit die Liste die Schreibmarke gleich in das
    /// Namensfeld setzen kann.
    @discardableResult
    func klasseHinzufuegen() -> String? {
        guard let p = planung else { return nil }
        guard p.klassen.count < Kennwerte.maxKlassen else {
            melden("Mehr als \(Kennwerte.maxKlassen) Zeilen sind nicht vorgesehen.",
                   .warnung)
            return nil
        }
        let neu = Klasse(
            id: Kennung.neu("k"), name: "", fach: "", notiz: "",
            farbe: Farbwelt.ohneFarbe, farbeManuell: false)
        aendern(Schrittname.kursHinzufuegen) { p in
            // Vor die Sonderzeilen, nicht ans Ende (E157).
            p.klassen.insert(neu, at: p.unterrichtszeilen)
            p.farbenVervollstaendigen()
        }
        return neu.id
    }

    /// Eine Sonderzeile (E157): höchstens eine je Art; sie steht am Ende in
    /// fester Folge. Liefert die Kennung — oder nil, wenn es sie schon gibt,
    /// kein Platz ist oder die Art keine Sonderzeile ist.
    @discardableResult
    func sonderzeileHinzufuegen(_ art: Zeilenart) -> String? {
        guard let p = planung, art.istSonderzeile else { return nil }
        guard !p.hatSonderzeile(art) else {
            melden("„\(art.titel)“ gibt es in dieser Planung schon.")
            return nil
        }
        guard p.klassen.count < Kennwerte.maxKlassen else {
            melden("Mehr als \(Kennwerte.maxKlassen) Zeilen sind nicht vorgesehen.",
                   .warnung)
            return nil
        }
        let neu = Klasse.sonderzeile(art)
        aendern(Schrittname.sonderzeileHinzufuegen(art)) { p in
            p.klassen.append(neu)
            p.farbenVervollstaendigen()
            p.zeilenOrdnen()
        }
        return neu.id
    }

    /// Die Fachfarbe zieht nach, solange sie nicht von Hand gesetzt wurde.
    /// Das Fachfeld ist entprellt und meldet auch Halbgetipptes („Mat“) — das
    /// darf nichts hinterlassen, deshalb entscheidet allein `farbeNachziehen`.
    func klasseAendern(id: String, name: String? = nil, fach: String? = nil, notiz: String? = nil) {
        // Je Feld ein Schritt, und je Feld eine eigene Schreibphase: Wer die
        // Bezeichnung tippt und dann das Fach, hat zwei Schritte, nicht zwölf.
        let feld = switch (name, fach, notiz) {
        case (.some, nil, nil): Schrittname.bezeichnungAendern
        case (nil, .some, nil): Schrittname.fachAendern
        case (nil, nil, .some): Schrittname.notizAendern
        default: Schrittname.kursAendern
        }
        // Der Leser kappt Bezeichnung, Fach und Notiz auf `maxNamenslaenge`;
        // ungekappt geschrieben verschwände der Überhang beim nächsten Start.
        var gekuerztes: String?
        func gekappt(_ wert: String?, _ feld: String) -> String? {
            guard let wert else { return nil }
            let kurz = Planungsspeicher.aufNamenslaenge(wert)
            if kurz != wert { gekuerztes = feld }
            return kurz
        }
        // Der Titel einer Sonderzeile ist fest (E157) — der Speicher lässt ihn stehen,
        // auch wenn ein Aufrufer einen Namen reicht (B36, v70); das Blatt zeigt kein Feld.
        let neueBezeichnung = (planung?.klasse(id)?.istSonderzeile ?? false)
            ? nil : gekappt(name, "Die Bezeichnung")
        let neueNotiz = gekappt(notiz, "Die Notiz")
        // Weiteres und Vertretungen tragen kein Fach (E161) — das Feld ist abgeblendet.
        let neuesFach = (planung?.klasse(id)?.erlaubtFach ?? true) ? gekappt(fach, "Das Fach") : nil
        aendern(feld, kennung: id + "·" + feld) { p in
            guard let stelle = p.klassen.firstIndex(where: { $0.id == id }) else { return }
            if let neueBezeichnung { p.klassen[stelle].name = neueBezeichnung }
            if let neueNotiz { p.klassen[stelle].notiz = neueNotiz }
            if let neuesFach { p.klassen[stelle].fach = neuesFach }
            p.farbeNachziehen(zeile: stelle)
        }
        // Ein Schreibvorgang, der nichts ändert, entsteht hier gar nicht mehr:
        // `aendern` vergleicht und lässt es dann. Früher verdrängte schon das
        // Befüllen der Felder beim Erscheinen die Vorgängerfassung.
        if let gekuerztes { kuerzungMelden(gekuerztes) }
    }

    /// Samt der Klassen und Kurse, die das Fach tragen.
    func fachUmbenennen(von alt: String, nach rohNeu: String) {
        guard let bestand = planung else { return }
        var p = bestand
        let neu = Planungsspeicher.aufNamenslaenge(rohNeu)
        let alterSchluessel = Farbwelt.fachSchluessel(alt)
        let neuerSchluessel = Farbwelt.fachSchluessel(neu)
        guard alterSchluessel != neuerSchluessel else { return }
        guard !neuerSchluessel.isEmpty else { return }
        // `fachfarben` genügt als Prüfung nicht: Die meisten Fächer hängen an ihren Zeilen.
        guard !p.kenntFach(neu) else {
            melden("„\(neu)“ steht bereits in der Liste.", .warnung)
            return
        }
        if let familie = p.fachfarben.removeValue(forKey: alterSchluessel) {
            p.fachfarben[neuerSchluessel] = familie
        }
        for stelle in p.klassen.indices
        where Farbwelt.fachSchluessel(p.klassen[stelle].fach) == alterSchluessel {
            p.klassen[stelle].fach = neu.trimmingCharacters(in: .whitespaces)
        }
        aendern(Schrittname.fachUmbenennen, kennung: alterSchluessel) { $0 = p }
    }

    /// Nur für Fächer ohne Zeile — sonst stünde der Eintrag gleich wieder da.
    func fachEntfernen(_ schluessel: String) {
        guard let p = planung,
              !p.klassen.contains(where: { Farbwelt.fachSchluessel($0.fach) == schluessel })
        else { return }
        farbeSchreiben(fach: schluessel, ton: nil, name: Schrittname.fachEntfernen)
    }

    /// Die Warnung, wenn ein Pfad ein Steuer- oder Richtungszeichen trägt, das beim Lesen fortfiele (E964) — `nil`
    /// sonst. Sie nennt die Art (E969) und, steht das Zeichen nicht im Dateinamen, den ersten Ordner damit (E966).
    static func kursdateiWarnung(_ pfad: String, art: Kursdateiart) -> String? {
        guard Planungsdatei.ohneSteuerzeichen(pfad) != pfad else { return nil }
        let name = Pfade.dateiName(pfad)
        let als = art == .leistungsdokumentation ? "externe Leistungsdokumentation" : art.dateibeschriftung
        let kopf = "„\(Planungsdatei.ohneSteuerzeichen(name))“ lässt sich nicht als \(als) hinterlegen — "
        if Planungsdatei.ohneSteuerzeichen(name) == name,
           let ordner = pfad.split(separator: "/").dropLast().map(String.init)
               .first(where: { Planungsdatei.ohneSteuerzeichen($0) != $0 }) {
            return kopf + "der Ordner „\(Planungsdatei.ohneSteuerzeichen(ordner))“ auf dem Weg dorthin enthält ein "
                + "Steuer- oder Richtungszeichen. Den Ordner im Finder umbenennen und neu wählen."
        }
        return kopf + "der Name enthält ein Steuer- oder Richtungszeichen. Die Datei im Finder umbenennen und "
            + "neu wählen."
    }

    /// Setzt oder entfernt eine der Dateien einer Zeile — Verwaltungsdatei,
    /// Curriculum, Leistungsdokumentation (E662); hinterlegt wird wie bei den
    /// Materialien nur der Verweis — der Pfad aus der Dateiwahl unverkürzt (E960). Einen Pfad mit Steuer- oder
    /// Richtungszeichen (im Namen der Datei oder eines Ordners) hinterlegt die Funktion nicht, sie warnt (E964).
    func kursdateiSetzen(klasse id: String, art: Kursdateiart, pfad: String?) {
        guard planung != nil else { return }
        guard erlaubtAnZeile(id, art) else { return }
        let wert = if let pfad, !pfad.trimmingCharacters(in: .whitespaces).isEmpty {
            Pfade.ausDemSystem(pfad)
        } else {
            ""
        }
        // Ein Steuer- oder Richtungszeichen im Pfad fiele beim Lesen der Planungsdatei fort (`ohneSteuerzeichen`,
        // wie in der Web App) — der Verweis zeigte danach ins Leere. Nicht still: abgelehnt, mit Warnung
        // (E964, E966, E969).
        if let warnung = Planungsspeicher.kursdateiWarnung(wert, art: art) {
            melden(warnung, .warnung)
            return
        }
        // Sechs Wortlaute statt zusammengesetzter — sie stehen im Menü, und der
        // Katalog trägt nur, was er auch sieht.
        let name = switch (art, wert.isEmpty) {
        case (.verwaltung, true): Schrittname.verwaltungsdateiEntfernen
        case (.verwaltung, false): Schrittname.verwaltungsdateiHinterlegen
        case (.curriculum, true): Schrittname.curriculumEntfernen
        case (.curriculum, false): Schrittname.curriculumHinterlegen
        case (.leistungsdokumentation, true): Schrittname.leistungsdokumentationEntfernen
        case (.leistungsdokumentation, false): Schrittname.leistungsdokumentationHinterlegen
        }
        aendern(name) { p in
            guard let stelle = p.klassen.firstIndex(where: { $0.id == id }) else { return }
            switch art {
            case .verwaltung: p.klassen[stelle].verwaltung = wert
            case .curriculum: p.klassen[stelle].curriculum = wert
            case .leistungsdokumentation: p.klassen[stelle].leistungsdokumentation = wert
            }
        }
    }

    /// Eine Sonderzeile kann nicht alles (E161): Was nicht vorgesehen ist,
    /// wird benannt und nicht gesetzt — die Oberfläche bietet es gar nicht an.
    func erlaubtAnZeile(_ id: String, _ art: Kursdateiart) -> Bool {
        guard let zeile = planung?.klasse(id) else { return false }
        guard zeile.erlaubt(art) else {
            melden(art.nichtVorgesehen(an: zeile.name) + ".", .warnung)
            return false
        }
        return true
    }

    func kursdateiWaehlen(klasse id: String, art: Kursdateiart) {
        guard erlaubtAnZeile(id, art) else { return }
        Systemzugriff.dateiWaehlen(start: planung?.basis ?? "",
                                   titel: art.auswahltitel, zugriff: zugriff) { [weak self] gewaehlt in
            guard let self, let gewaehlt else { return }
            kursdateiSetzen(klasse: id, art: art, pfad: gewaehlt)
        }
    }

    /// Nur unter den Klassen/Kursen: Sonderzeilen stehen fest (E157).
    func klassenTauschen(_ a: Int, _ b: Int) {
        aendern(Schrittname.kurseUmstellen) { p in
            guard p.klassen.indices.contains(a), p.klassen.indices.contains(b),
                  a < p.unterrichtszeilen, b < p.unterrichtszeilen else { return }
            p.klassen.swapAt(a, b)
        }
    }

    func klasseEntfernen(_ klasse: Klasse) {
        guard let p = planung else { return }
        let anzahl = p.anzahlVorhaben(klasse: klasse.id)
        // Gelöscht gehen Termin und Vorhaben immer beide (E293) — die Rückfrage nennt es.
        let termine = p.eintraege.filter { $0.klasseId == klasse.id && hatTermin($0) }.count
        let mitTerminen = termine == 0 ? ""
            : termine == 1 ? ", darunter 1 Termin, der in der Lernendenverwaltung ebenfalls gelöscht wird"
            : ", darunter \(termine) Termine, die in der Lernendenverwaltung ebenfalls gelöscht werden"
        var frage = anzahl > 0
            ? "„\(klasse.name)“ entfernen? \(Self.vorhabenGeloescht(anzahl))\(mitTerminen).\n\n"
              + "Verknüpfte Dateien bleiben unangetastet."
            : "„\(klasse.name)“ entfernen?"
        // Die Einträge im Stundenplan gehen mit (E2348), auch die ohne Uhrzeit.
        let imStundenplan = !p.stundenplan.unterrichtstage(klasse: klasse.id).isEmpty
        if imStundenplan {
            frage += (anzahl > 0 ? " " : "\n\n") + "Die Einträge der Klasse im Stundenplan werden mit entfernt."
        }
        // Der Sitzplan hängt an der Klasse — die Rückfrage nennt ihn. Er liegt
        // außerhalb der Planung und hat seinen eigenen Schauplatz (E82); damit
        // ein Widerrufen nicht den Kurs zurückbrächte und den Sitzplan nicht,
        // reist er als Beiwerk des Schrittes mit.
        if sitzplaene.plan(fuer: klasse.id) != nil {
            frage += anzahl > 0 || imStundenplan ? " Der Sitzplan der Klasse wird mit entfernt."
                                                 : "\n\nDer Sitzplan der Klasse wird mit entfernt."
            frage += Self.kopienSatz(sitzplankopienVorDemUmschreiben, wen: "den Sitzplan")  // E1070
        }
        fragen(frage, bestaetigung: "Entfernen", gefahr: true, ort: .klassen, nachDemSchliessen: true) { [weak self] in
            guard let self, var p = planung else { return }
            // Die Tasche vor dem Entfernen füllen: Danach ist er fort. Immer eine —
            // auch leer (B31): Ein Sitzplan, der nach ⌘Z angelegt wird, muss beim
            // ⇧⌘Z mitreisen können.
            let beiwerk = sitzplanBeiwerk(fuer: klasse.id)
            sitzplaene.entfernen(klassen: [klasse.id])
            p.klassen.removeAll { $0.id == klasse.id }
            p.eintraege.removeAll { $0.klasseId == klasse.id }
            p.zellenfrei = p.zellenfrei.filter { $0.klasseId != klasse.id }
            // Fällt der letzte Kurs aus einer Sperre, gilt sie wieder für alle.
            for stelle in p.sperrzeiten.indices {
                p.sperrzeiten[stelle].kurse.removeAll { $0 == klasse.id }
            }
            p.stundenplan.zeileEntfernen(klasse.id)
            aendern(Schrittname.kursEntfernen, beiwerk: beiwerk) { $0 = p }
        }
    }

    /// „Damit wird auch 1 Vorhaben gelöscht“ / „Damit werden auch 2 Vorhaben gelöscht“ — in der Rückfrage vor dem
    /// Entfernen einer Klasse oder eines Kurses (W9-16, E1670).
    static func vorhabenGeloescht(_ anzahl: Int) -> String {
        "Damit \(anzahl == 1 ? "wird" : "werden") auch \(anzahl) Vorhaben gelöscht"
    }

    /// Das Beiwerk eines Löschschritts, der den Sitzplan einer Klasse mitnimmt
    /// — Kurs entfernen und Sitzplan löschen tragen dasselbe (E110). Die Tasche
    /// nimmt beim Anlegen den Sitzplan auf, der jetzt liegt; **`vor` greift beim
    /// Wiederholen den, der dann liegt**, und `zurueck` legt genau den zurück —
    /// nicht die Momentaufnahme vom ersten Löschen (N58-02). Richtungsweise
    /// gefragt: Zurücklegen braucht schreibbare Sitzpläne nur, wenn die Tasche
    /// etwas trägt; Entfernen braucht sie, um zu wissen, was da ist.
    func sitzplanBeiwerk(fuer klasseId: String) -> Ruecknahme<Planung>.Beiwerk {
        let tasche = Ruecknahme<Planung>.Tasche(sitzplaene.plan(fuer: klasseId))
        return Ruecknahme<Planung>.Beiwerk(
            moeglich: { [weak self] richtung in
                guard let self else { return "die Planung ist fort" }
                if richtung == .zurueck, tasche.inhalt == nil { return nil }
                return sitzplaene.schreibbar ? nil
                    : (sitzplaene.sperrhinweis ?? "die Sitzpläne sind gesperrt")
            },
            zurueck: { [weak self] in
                guard let self, let plan = tasche.inhalt else { return }
                tasche.inhalt = nil
                sitzplanZurueck(plan, fuer: klasseId)
            },
            vor: { [weak self] in
                guard let self else { return }
                tasche.inhalt = sitzplaene.plan(fuer: klasseId)
                sitzplaene.setzen(nil, fuer: klasseId)
            })
    }

    /// Den Sitzplan einer zurückgeholten Klasse wieder hinlegen. Gelingt das
    /// Schreiben nicht (gesperrte Ablage, offener Übergang), gilt er für diese
    /// Sitzung und wird nachgeholt — wie jeder Sitzplan, der noch nicht liegt.
    func sitzplanZurueck(_ plan: Sitzplan, fuer klasseId: String) {
        // Dass die Sitzpläne beschreibbar sind, hat `Beiwerk.moeglich` schon
        // gefragt; bleibt der Fall, dass das Schreiben selbst noch aussteht.
        guard let grund = sitzplaene.setzen(plan, fuer: klasseId) else { return }
        melden("Der Sitzplan ist zurück, liegt aber noch nicht auf der Platte\(grund.alsGrund). "
               + "Die App versucht es beim nächsten Schreiben erneut.", .warnung)
    }

    // ── Farben ────────────────────────────────────────────────────────────

    func farbeSetzen(klasse id: String, farbe: Int) {
        aendern(Schrittname.farbeWaehlen, kennung: id) { p in
            guard let stelle = p.klassen.firstIndex(where: { $0.id == id }) else { return }
            p.klassen[stelle].farbe = farbe
            p.klassen[stelle].farbeManuell = true
        }
    }

    /// Erst die Farbe holen, dann das Merkmal löschen: Sonst zählte die Zeile
    /// als erste ihres Fachs und folgte ihrer eigenen Handauswahl.
    func farbeDemFachFolgen(klasse id: String) {
        aendern(Schrittname.farbeDemFachFolgen) { p in
            guard let stelle = p.klassen.firstIndex(where: { $0.id == id }) else { return }
            if let farbe = p.fachfarbe(p.klassen[stelle].fach) { p.klassen[stelle].farbe = farbe }
            p.klassen[stelle].farbeManuell = false
        }
    }

    /// Färbt alle Zeilen des Fachs nach — außer denen, deren Farbe von Hand
    /// gesetzt wurde.
    func fachfarbeSetzen(fach schluessel: String, ton: String?) {
        farbeSchreiben(fach: schluessel, ton: ton,
                       name: ton == nil ? Schrittname.fachfarbeEntfernen : Schrittname.fachfarbeWaehlen)
    }

    private func farbeSchreiben(fach schluessel: String, ton: String?, name: String) {
        guard var p = planung else { return }
        if let ton, Farbwelt.tonNachSchluessel[ton] != nil {
            // Der Leser kappt bei `maxFachfarben`; ein bereits belegtes Fach
            // darf seine Farbe auch am Rand der Grenze noch wechseln.
            guard p.fachfarben[schluessel] != nil
                    || p.fachfarben.count < Planungsdatei.maxFachfarben else {
                melden("Es sind bereits \(Planungsdatei.maxFachfarben) Fachfarben vergeben.",
                       .warnung)
                return
            }
            p.fachfarben[schluessel] = ton
        } else {
            p.fachfarben.removeValue(forKey: schluessel)
        }

        let betroffen = p.klassen.indices.filter {
            Farbwelt.fachSchluessel(p.klassen[$0].fach) == schluessel && !p.klassen[$0].farbeManuell
        }
        if let farbe = p.fachfarbenWirksam()[schluessel] {
            for stelle in betroffen { p.klassen[stelle].farbe = farbe }
        }
        aendern(name, kennung: schluessel) { $0 = p }
    }

    // ── Prüfungen ─────────────────────────────────────────────────────────

    /// Nach Termin geordnet, ohne Termin ans Ende; innerhalb desselben Tages
    /// nach Kurs, damit die Reihenfolge feststeht.
    var pruefungsliste: [(vorhaben: Vorhaben, klasse: Klasse)] {
        guard let p = planung else { return [] }
        var nachKurs: [String: Klasse] = [:]
        for klasse in p.klassen { nachKurs[klasse.id] = klasse }
        return p.eintraege
            .filter(\.pruefung)
            .compactMap { eintrag in
                nachKurs[eintrag.klasseId].map { (vorhaben: eintrag, klasse: $0) }
            }
            .sorted { a, b in
                switch (a.vorhaben.pruefungstag, b.vorhaben.pruefungstag) {
                case let (x?, y?) where x != y: x < y
                case (nil, _?): false
                case (_?, nil): true
                default: (a.klasse.name, a.vorhaben.anzeigeTitel)
                    < (b.klasse.name, b.vorhaben.anzeigeTitel)
                }
            }
    }

    // ── Heute ─────────────────────────────────────────────────────────────

    /// Was heute ansteht — bei jedem Abruf frisch gerechnet: Der Haken im
    /// Dialog ändert die Planung, eine gehaltene Kopie zeigte den alten Stand.
    var tagesliste: Tagesliste { planung?.tagesliste() ?? Tagesliste() }

    // ── Sperrzeiträume ────────────────────────────────────────────────────

    /// Die eine Stelle, an der die Frage beantwortet wird: Der Dialog fragt sie,
    /// bevor er ein Datum annimmt, das Sichern noch einmal.
    func sperre(am tag: Tag, fuer klasseId: String) -> Sperrzeitraum? {
        planung?.sperre(am: tag, fuer: klasseId)
    }

    /// Entsteht, wenn ein Sperrzeitraum **nachträglich** über einen Termin
    /// gelegt wird. Bestehende Eintragungen bleiben stehen.
    var gesperrteTermine: [(vorhaben: Vorhaben, sperre: Sperrzeitraum)] {
        guard let p = planung else { return [] }
        return p.eintraege.compactMap { eintrag in
            guard eintrag.pruefung, let tag = eintrag.pruefungstag,
                  let sperre = p.sperre(am: tag, fuer: eintrag.klasseId) else { return nil }
            return (eintrag, sperre)
        }
    }

    func sperrzeitHinzufuegen() -> String? {
        guard let p = planung else { return nil }
        let letzte = p.sperrzeiten.map(\.bis).max()
        let montag = (letzte?.plus(tage: 7) ?? p.start).montagDerWoche
        let neu = Sperrzeitraum(id: Kennung.neu("s"), name: "Sperrzeitraum",
                                von: montag, bis: montag.plus(tage: 4))
        aendern(Schrittname.sperrzeitHinzufuegen) { $0.sperrzeiten.append(neu) }
        meldeGesperrteTermine()
        return neu.id
    }

    /// Nur den Namen — wie bei den Ferien (siehe `ferienNamenSetzen`).
    func sperrzeitNamenSetzen(id: String, name: String) {
        let gekappt = Planungsspeicher.aufNamenslaenge(name)
        aendern(Schrittname.sperrzeitUmbenennen, kennung: id) { p in
            guard let stelle = p.sperrzeiten.firstIndex(where: { $0.id == id }) else { return }
            p.sperrzeiten[stelle].name = gekappt
        }
        if gekappt != name { kuerzungMelden("Die Bezeichnung des Sperrzeitraums") }
    }

    func sperrzeitAendern(_ zeitraum: Sperrzeitraum) {
        aendern(Schrittname.sperrzeitAendern, kennung: zeitraum.id) { p in
            guard let stelle = p.sperrzeiten.firstIndex(where: { $0.id == zeitraum.id }) else { return }
            p.sperrzeiten[stelle] = zeitraum
        }
        meldeGesperrteTermine()
    }

    /// Leere Liste heißt: für alle. Die Reihenfolge folgt der Kursliste, nicht
    /// der des Anklickens.
    func sperrzeitKurseSetzen(id: String, kurse: Set<String>) {
        aendern(Schrittname.sperrzeitKurse, kennung: id) { p in
            guard let stelle = p.sperrzeiten.firstIndex(where: { $0.id == id }) else { return }
            p.sperrzeiten[stelle].kurse = p.klassen.map(\.id).filter(kurse.contains)
        }
        meldeGesperrteTermine()
    }

    func sperrzeitEntfernen(_ id: String) {
        aendern(Schrittname.sperrzeitEntfernen) { $0.sperrzeiten.removeAll { $0.id == id } }
    }

    private func meldeGesperrteTermine() {
        let betroffen = gesperrteTermine
        guard !betroffen.isEmpty else { return }
        melden(betroffen.count == 1
               ? "Eine bereits eingetragene Prüfung liegt jetzt in einem Sperrzeitraum — "
                 + "sie ist in der Übersicht mit einem Hinweis markiert."
               : "\(betroffen.count) bereits eingetragene Prüfungen liegen jetzt in einem "
                 + "Sperrzeitraum — sie sind in der Übersicht mit einem Hinweis markiert.", .warnung)
    }

    func zeigeVorhaben(_ id: String) {
        // Eine stehende Rückfrage nimmt die App nicht selbst weg (B82).
        guard !alertSteht, let p = planung, let eintrag = p.eintraege.first(where: { $0.id == id }) else { return }
        // Wartende Fragen bleiben (Z14c4-07); eine gesetzte, nie angezeigte geht still (E333).
        alleDialogeSchliessen(mitWartenden: false)
        anwaehlen(vorhaben: id)
        sprung = Rastersprung(woche: eintrag.woche)
    }

    func pruefungUmschalten(_ id: String) {
        guard var p = planung, let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
        // Prüfung, Korrektur, Vorbereitung oder Termin — Setzen an den anderen dreien ohne Wirkung (E293, E1075); Lösen geht
        // immer, auch neben einem Termin aus einer fremden Datei (v93, E1086).
        guard p.eintraege[stelle].pruefung || (!p.eintraege[stelle].korrektur && !p.eintraege[stelle].vorbereitung
                                               && !p.eintraege[stelle].istTermin) else { return }
        let an = !p.eintraege[stelle].pruefung
        let name = an ? Schrittname.alsPruefungFuehren : Schrittname.pruefungEntfernen
        p.eintraege[stelle].pruefung = an
        // Beim Ausschalten den Termin mitnehmen — sonst käme er beim erneuten Einschalten wieder.
        var hinweis: String?
        if an {
            let vorschlag = p.start.montagDerWoche.plus(tage: p.eintraege[stelle].woche * 7)
            if let gesperrt = p.sperre(am: vorschlag, fuer: p.eintraege[stelle].klasseId) {
                p.eintraege[stelle].pruefungstag = nil
                hinweis = gesperrt.abweisung + " Die Prüfung ist ohne Termin eingetragen."
            } else {
                p.eintraege[stelle].pruefungstag = vorschlag
            }
        } else {
            p.eintraege[stelle].pruefungstag = nil
        }
        aendern(name) { $0 = p }
        if let hinweis { melden(hinweis, .warnung) }
    }

    // ── Namenslängen ──────────────────────────────────────────────────────

    /// Kappt eine Bezeichnung auf die Grenze, die `Planungsdatei` beim Lesen
    /// anlegt. Ohne Trimmen: Die Felder schreiben entprellt schon beim Tippen,
    /// ein weggenommenes Leerzeichen stünde gegen das, was im Feld steht.
    private static func aufNamenslaenge(_ wert: String) -> String {
        let sauber = Planungsdatei.ohneSteuerzeichen(wert)
        return sauber.count > Planungsdatei.maxNamenslaenge
            ? String(sauber.prefix(Planungsdatei.maxNamenslaenge)) : sauber
    }

    /// Erst **nach** dem Schreiben zu melden: Die entprellten Felder liefern
    /// den überlangen Wert bei jedem weiteren Tastendruck erneut, und erst der
    /// Vergleich mit dem schon gekappten Stand fängt die Wiederholung ab.
    func kuerzungMelden(_ feld: String, grenze: Int = Planungsdatei.maxNamenslaenge) {
        melden("\(feld) war länger als \(grenze) Zeichen "
               + "und wurde gekürzt.", .warnung)
    }
}

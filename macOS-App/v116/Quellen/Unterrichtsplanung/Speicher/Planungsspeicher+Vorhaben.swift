// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// ── Vorhaben und ihre Reihenfolge in der Zelle ───────────────────────────────
// Die Kacheln stehen in der Reihenfolge der Eintragsliste; sortiert wird nirgends.
extension Planungsspeicher {

    // ── Vorhaben ──────────────────────────────────────────────────────────

    /// Fürs Umbenennen an der Kachel. Ein leerer Titel wird nicht abgewiesen —
    /// die Kachel zeigt dann „Ohne Titel“.
    func titelSetzen(vorhaben id: String, titel: String) {
        let sauber = bereinigt(titel, auf: Planungsdatei.maxNamenslaenge, feld: "Der Titel")
        // Mit Kennung: Wer den Titel tippt, erzeugt einen Schritt, nicht sechs (E88).
        aendern(Schrittname.titelAendern, kennung: id) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            p.eintraege[stelle].titel = sauber
        }
    }

    // ── Reihenfolge innerhalb einer Zelle ─────────────────────────────────

    /// Die Stellen aller Vorhaben, die mit diesem in einer Zelle liegen.
    private func zellenstellen(_ id: String, in p: Planung) -> (stellen: [Int], eigene: Int)? {
        guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return nil }
        let kurs = p.eintraege[stelle].klasseId
        let woche = p.eintraege[stelle].woche
        let stellen = p.eintraege.indices.filter {
            p.eintraege[$0].klasseId == kurs && p.eintraege[$0].woche == woche
        }
        guard let eigene = stellen.firstIndex(of: stelle) else { return nil }
        return (stellen, eigene)
    }

    func kannReihen(_ id: String, nachOben: Bool) -> Bool {
        guard let p = planung, let (stellen, eigene) = zellenstellen(id, in: p) else { return false }
        return nachOben ? eigene > 0 : eigene < stellen.count - 1
    }

    func reihen(_ id: String, nachOben: Bool) {
        // Die Kacheln einer Zelle stehen nach ihrem Platz. Ein Titel, der an einer von ihnen getippt und nicht bestätigt
        // ist, gilt zuerst: Sonst bekäme die Kachel beim Tausch das andere Vorhaben und verwürfe ihn (E2223). ⌥⌘↑ und
        // ⌥⌘↓ nehmen dem Feld die Schreibmarke nicht.
        Schreibende.abschliessen()
        aendern(Schrittname.vorhabenUmstellen) { p in
            guard let (stellen, eigene) = zellenstellen(id, in: p) else { return }
            let nachbar = nachOben ? eigene - 1 : eigene + 1
            guard stellen.indices.contains(nachbar) else { return }
            p.eintraege.swapAt(stellen[eigene], stellen[nachbar])
        }
    }

    func auswahlReihen(nachOben: Bool) {
        guard auswahl.count == 1, let id = auswahl.first else { return }
        reihen(id, nachOben: nachOben)
    }

    var kannAuswahlReihen: (hoch: Bool, runter: Bool) {
        guard auswahl.count == 1, let id = auswahl.first else { return (false, false) }
        return (kannReihen(id, nachOben: true), kannReihen(id, nachOben: false))
    }

    func erledigtUmschalten(_ id: String) {
        let gesetzt = planung?.eintraege.first { $0.id == id }?.erledigt == true
        aendern(gesetzt ? Schrittname.hakenEntfernen : Schrittname.vorhabenAbhaken) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            p.eintraege[stelle].erledigt.toggle()
            p.eintraege[stelle].statusGeaendert = Zeitrechnung.jetztAlsZeitstempel()
        }
    }

    func dringlichUmschalten(_ id: String) {
        let gesetzt = planung?.eintraege.first { $0.id == id }?.dringend == true
        aendern(gesetzt ? Schrittname.dringlichkeitEntfernen : Schrittname.dringlichKennzeichnen) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            p.eintraege[stelle].dringend.toggle()
        }
    }

    /// Als Korrektur kennzeichnen oder die Kennzeichnung entfernen — gehandhabt
    /// wie die Dringlichkeit. Setzen an einer Prüfung, Vorbereitung oder einem
    /// Termin ohne Wirkung — ein Vorhaben ist entweder Prüfung, Korrektur,
    /// Vorbereitung oder Termin, und ein Klick nimmt nie still einen
    /// Prüfungstermin weg; Lösen geht immer.
    func korrekturUmschalten(_ id: String) {
        // Setzen an einer Prüfung, Vorbereitung oder einem Termin ohne Wirkung (E1075); Lösen geht immer — auch eine Korrektur,
        // die eine fremde Datei neben einen Termin stellte (v93, E1083).
        guard let vorhanden = planung?.eintraege.first(where: { $0.id == id }),
              vorhanden.korrektur || (!vorhanden.pruefung && !vorhanden.vorbereitung && !vorhanden.istTermin) else { return }
        aendern(vorhanden.korrektur ? Schrittname.korrekturEntfernen : Schrittname.alsKorrekturKennzeichnen) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            p.eintraege[stelle].korrektur.toggle()
        }
    }

    /// Als Vorbereitung kennzeichnen oder die Kennzeichnung entfernen (v93, E1074, E1075) — gehandhabt wie die
    /// Korrektur. Setzen an einer Prüfung, einer Korrektur oder einem Termin bleibt ohne Wirkung: Ein Vorhaben trägt
    /// höchstens eine dieser Kennzeichnungen; mit dringlich geht sie zusammen. Lösen geht immer — auch eine
    /// Vorbereitung, die eine fremde Datei neben einen Termin stellte (E1080, Z-BE3-04).
    func vorbereitungUmschalten(_ id: String) {
        guard let vorhanden = planung?.eintraege.first(where: { $0.id == id }),
              vorhanden.vorbereitung || (!vorhanden.pruefung && !vorhanden.korrektur && !vorhanden.istTermin)
        else { return }
        aendern(vorhanden.vorbereitung ? Schrittname.vorbereitungEntfernen : Schrittname.alsVorbereitungKennzeichnen) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            p.eintraege[stelle].vorbereitung.toggle()
        }
    }

    /// Aus dem Rechtsklickmenü: Hausaufgabe hinzufügen oder entfernen. Entfernen
    /// nimmt die Zeile mit — sie gilt nur mit Hausaufgabe, und beim nächsten
    /// Hinzufügen soll nichts Altes wiederkommen.
    func hausaufgabeUmschalten(_ id: String) {
        let gesetzt = planung?.eintraege.first { $0.id == id }?.hausaufgabe == true
        aendern(gesetzt ? Schrittname.hausaufgabeEntfernen : Schrittname.hausaufgabeHinzufuegen) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            let an = !p.eintraege[stelle].hausaufgabe
            p.eintraege[stelle].hausaufgabe = an
            if !an { p.eintraege[stelle].hausaufgabenText = "" }
        }
    }

    /// Aus dem Untermenü „Wochentag“ der Kachel (E655): setzt das Datum dieses Wochentags in der Woche des Vorhabens, am
    /// gesetzten Tag nimmt es das Datum — je ein Schritt mit ⌘Z. Ein **Termin** wechselt seinen Tag nur (E293); das
    /// Nachführen nach dem Schritt zieht den Termin mit (`termineNachfuehren`), wie nach „Übernehmen“ im Blatt. An einer
    /// **Prüfung** wandert der Prüfungstermin mit, wenn er auf dem Datum lag (E803) oder das Vorhaben kein Datum hat (E824:
    /// „Datum nehmen, dann neu setzen“ endet wie der direkte Wechsel) — dann mit der Schranke des Blatts (`terminSetzen` im
    /// Teil „Prüfung“), sofern sich der Prüfungstermin ändert (Z-AX5-02): Liegt der Tag in einem Sperrzeitraum der Zeile,
    /// bleibt alles, und die Meldung nennt den Zeitraum.
    /// Ohne Prüfungstermin oder mit einem anderen bei gesetztem Datum setzt der Klick nur das Datum. Das Datum zu nehmen
    /// nimmt nie still den Prüfungstermin.
    func wochentagUmschalten(_ id: String, _ tag: Wochentag) {
        guard let bestand = planung, let vorhanden = bestand.eintraege.first(where: { $0.id == id }) else { return }
        let neu = tag.datum(inWocheVon: bestand.start.montagDerWoche.plus(tage: vorhanden.woche * 7))
        if vorhanden.datum == neu {
            guard !vorhanden.istTermin else { return }
            aendern(Schrittname.wochentagEntfernen) { p in
                guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
                p.eintraege[stelle].datum = nil
            }
            return
        }
        // Der Prüfungstermin wandert, wenn er auf dem Datum lag (E803) oder kein Datum steht (E824) — und nur dann gilt
        // ihm die Schranke, und nur, wenn er sich ändert: geprüft wird, was sich ändert, wie `zulaessigerTermin` beim
        // Sichern (Z-AX5-02, Z-R2B1N-01).
        let wandert = vorhanden.pruefung && vorhanden.pruefungstag != nil
            && (vorhanden.pruefungstag == vorhanden.datum || vorhanden.datum == nil)
        if wandert, vorhanden.pruefungstag != neu, let gesperrt = bestand.sperre(am: neu, fuer: vorhanden.klasseId) {
            melden(gesperrt.abweisung, .warnung)
            return
        }
        aendern(Schrittname.wochentagSetzen) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }) else { return }
            p.eintraege[stelle].datum = neu
            if wandert { p.eintraege[stelle].pruefungstag = neu }
        }
    }

    func vorhabenVerschieben(_ id: String, klasse: String, woche: Int) {
        var verfallen = false
        aendern(Schrittname.vorhabenVerschieben) { p in
            guard let stelle = p.eintraege.firstIndex(where: { $0.id == id }),
                  p.eintraege[stelle].klasseId != klasse || p.eintraege[stelle].woche != woche
            else { return }
            p.eintraege[stelle].klasseId = klasse
            verfallen = p.eintraege[stelle].wocheWechseln(nach: woche)
        }
        if verfallen { melden(Planungsspeicher.zurueckgesetzt(1)) }
    }

    /// Die Meldung zum verfallenen Datum — für ein Vorhaben in der Einzahl,
    /// für mehrere in der Mehrzahl.
    static func zurueckgesetzt(_ anzahl: Int) -> String {
        anzahl == 1
            ? "Durch das Verschieben des Ereignisses in eine andere Woche wurden Wochentag "
              + "und Datum für dieses Vorhaben zurückgesetzt."
            : "Durch das Verschieben in eine andere Woche wurden Wochentag und Datum für "
              + "\(anzahl) Vorhaben zurückgesetzt."
    }

    /// Dasselbe für Kopien — sie kommen grundsätzlich ohne Wochentag und Datum an.
    static func kopieOhneDatum(_ anzahl: Int) -> String {
        (anzahl == 1 ? "Die Kopie wurde" : "Die \(anzahl) Kopien wurden")
            + " ohne Wochentag und Datum eingefügt; beides wird neu festgelegt."
    }

    // ── Vorhaben anlegen, ändern, entfernen ───────────────────────────────

    func vorhabenSichern(_ entwurf: VorhabenEntwurf) {
        guard let bestand = planung else { return }
        let titel = bereinigt(entwurf.titel, auf: Planungsdatei.maxNamenslaenge,
                              feld: "Der Titel")
        let text = bereinigt(entwurf.text, auf: Planungsdatei.maxTextlaenge,
                             feld: "Die Beschreibung")
        let kommentar = bereinigt(entwurf.kommentar, auf: Planungsdatei.maxTextlaenge,
                                  feld: "Der Kommentar")
        // Ohne Schalter keine Zeile; mit Schalter eine Zeile — Umbrüche aus
        // einem eingesetzten Text werden zu Leerzeichen.
        let hausaufgabenText = entwurf.hausaufgabe
            ? bereinigt(Planungsspeicher.einzeilig(entwurf.hausaufgabenText),
                        auf: Planungsdatei.maxNamenslaenge, feld: "Die Hausaufgabe")
            : ""
        // Den Überhang weisen `materialAufnehmen` und `linksAufnehmen` schon mit
        // Meldung ab; hier steht nur noch die Schranke vor der Datei.
        var langeNamen = 0
        // Eine Reihenfolge wie der Dateileser (`nichtLeer`), ohne dessen Rest:
        // bereinigen, trimmen, bei leer sein Ersatzname, kappen (E200, v73), was
        // das Kappen freilegt, weg (E208, v74) —
        // was hier bliebe, änderte sich beim nächsten Start still.
        func benennung(_ wert: String, ersatz: @autoclosure () -> String) -> String {
            let (text, gekuerzt) = VorhabenEntwurf.bezeichnung(wert, ersatz: ersatz())
            if gekuerzt { langeNamen += 1 }
            return text
        }
        let materialien = entwurf.materialien.prefix(Planungsdatei.maxMaterialien)
            .map { Material(id: $0.id, titel: benennung($0.titel, ersatz: Pfade.dateiName($0.pfad)), pfad: $0.pfad) }
        let links = entwurf.gereinigteLinks().prefix(Planungsdatei.maxLinks)
            .map { Weblink(id: $0.id, titel: benennung($0.titel, ersatz: Weblinks.name($0.adresse)), adresse: $0.adresse) }
        if langeNamen > 0 {
            melden("Bezeichnungen von Materialien und Links sind auf "
                   + "\(Planungsdatei.maxNamenslaenge) Zeichen begrenzt — \(langeNamen) "
                   + "\(langeNamen == 1 ? "wurde" : "wurden") gekürzt.", .warnung)
        }
        var verfallen = false
        let bearbeitet = entwurf.vorhabenId.map { kennung in
            bestand.eintraege.contains { $0.id == kennung }
        } ?? false
        var neueKennung = Kennung.neu("e")
        while bestand.eintraege.contains(where: { $0.id == neueKennung }) { neueKennung = Kennung.neu("e") }
        let bisher = entwurf.vorhabenId.flatMap { kennung in bestand.eintraege.first { $0.id == kennung } }
        let termin = terminVorbereiten(entwurf, bisher: bisher, vorhaben: bisher?.id ?? neueKennung, titel: titel)
        defer { nachfuehrgrund = nil }  // gilt nur für diesen Schritt (E2393)
        let name = bearbeitet ? Schrittname.vorhabenAendern : Schrittname.vorhabenHinzufuegen
        let geaendert = aendern(name, beiwerk: termin.beiwerk) { p in
            if let id = entwurf.vorhabenId, let stelle = p.eintraege.firstIndex(where: { $0.id == id }) {
                let vorher = p.eintraege[stelle]
                p.eintraege[stelle].titel = titel
                p.eintraege[stelle].text = text
                p.eintraege[stelle].klasseId = entwurf.klasseId
                p.eintraege[stelle].woche = entwurf.woche
                p.eintraege[stelle].materialien = materialien
                p.eintraege[stelle].links = links
                p.eintraege[stelle].pruefung = entwurf.pruefung
                p.eintraege[stelle].pruefungstag = zulaessigerTermin(entwurf, in: p)
                // Wechselt die Woche und steht das Datum noch auf dem alten Stand,
                // verfällt es wie beim Verschieben im Raster — der Dialog tut das
                // selbst und sagt es; hier steht die Schranke für jeden Weg daran
                // vorbei. Ein in der neuen Woche gewähltes Datum bleibt.
                // Nur, was Termin bleibt — abgeschaltet gilt der gewählte Tag (W2-03).
                if vorher.istTermin, !termin.kennung.isEmpty, let tag = vorher.datum,
                   entwurf.datum == nil || (vorher.woche != entwurf.woche && entwurf.datum == vorher.datum) {
                    // Ein Termin behält seinen Tag bzw. Wochentag (E293) — wie beim Verschieben.
                    p.eintraege[stelle].datum = tag.plus(tage: (entwurf.woche - vorher.woche) * 7)
                } else if vorher.woche != entwurf.woche, vorher.datum != nil,
                   entwurf.datum == vorher.datum {
                    p.eintraege[stelle].datum = nil
                    verfallen = true
                } else {
                    p.eintraege[stelle].datum = entwurf.datum
                }
                p.eintraege[stelle].dringend = entwurf.dringend
                p.eintraege[stelle].korrektur = entwurf.korrektur && !entwurf.pruefung
                p.eintraege[stelle].vorbereitung = entwurf.vorbereitung && !entwurf.pruefung && !entwurf.korrektur
                p.eintraege[stelle].hausaufgabe = entwurf.hausaufgabe
                p.eintraege[stelle].hausaufgabenText = hausaufgabenText
                // Haken und Kommentar teilt sich die App mit der iPad-Ansicht.
                // Geschrieben wird nur, was das Blatt geändert hat (E122): Ein
                // Stand vom iPad, der die Planung erreicht, während das Blatt
                // offen ist, bliebe sonst unter dem unberührten Ausgangsstand
                // des Entwurfs — überschrieben und frisch ausgestempelt. Und
                // gestempelt wird nur, was sich am Bestand wirklich ändert.
                p.eintraege[stelle].termin = termin.kennung
                p.eintraege[stelle].terminzeit = termin.zeit
                if entwurf.hakenGeaendert {
                    p.eintraege[stelle].erledigt = entwurf.erledigt
                } else if let erledigt = termin.erledigt {
                    // Andere Personen: Der Haken gilt, wenn alle stattgefunden haben (E293).
                    p.eintraege[stelle].erledigt = erledigt
                }
                if entwurf.kommentarGeaendert { p.eintraege[stelle].kommentar = kommentar }
                if p.eintraege[stelle].kommentar != vorher.kommentar
                    || p.eintraege[stelle].erledigt != vorher.erledigt {
                    p.eintraege[stelle].statusGeaendert = Zeitrechnung.jetztAlsZeitstempel()
                }
            } else {
                // Auch ein neu angelegtes Vorhaben braucht den Stempel, sobald es
                // belegt ist: Sonst überschriebe ihn ein älterer iPad-Stand.
                let stempel = (entwurf.erledigt || !kommentar.isEmpty)
                    ? Zeitrechnung.jetztAlsZeitstempel() : ""
                p.eintraege.append(Vorhaben(
                    id: neueKennung, klasseId: entwurf.klasseId, woche: entwurf.woche,
                    titel: titel, text: text,
                    erledigt: entwurf.erledigt,
                    materialien: materialien, links: links,
                    pruefung: entwurf.pruefung,
                    pruefungstag: zulaessigerTermin(entwurf, in: p),
                    datum: entwurf.datum, dringend: entwurf.dringend,
                    korrektur: entwurf.korrektur && !entwurf.pruefung,
                    vorbereitung: entwurf.vorbereitung && !entwurf.pruefung && !entwurf.korrektur,
                    kommentar: kommentar, statusGeaendert: stempel,
                    hausaufgabe: entwurf.hausaufgabe, hausaufgabenText: hausaufgabenText,
                    termin: termin.kennung, terminzeit: termin.zeit))
            }
        }
        // Nur die Personen des Termins sind andere: Auch das ist ein Schritt. Ohne ihn nahm ⌘Z den Schritt davor zurück (G110-22).
        if !geaendert, let beiwerk = termin.beiwerk { nurBeiwerkAnmelden(name, beiwerk: beiwerk) }
        vorhabenDialog = nil
        if verfallen { melden(Planungsspeicher.zurueckgesetzt(1)) }
    }

    /// Zeilenumbrüche zu Leerzeichen, Mehrfache zu einem: Die Hausaufgabe ist
    /// eine Zeile, auch wenn ein Absatz eingesetzt wurde.
    static func einzeilig(_ wert: String) -> String { Planungsdatei.einzeilig(wert) }

    /// Schneidet zu (`Planungsdatei.zugeschnitten`) auf die Grenze, die
    /// `Planungsdatei` beim Lesen anlegt — sonst verschwände der Überhang beim
    /// nächsten Start ohne jede Meldung. Idempotent seit v74 (E208, R73-02):
    /// Ein zweites Sichern ändert nichts und meldet nichts.
    private func bereinigt(_ wert: String, auf grenze: Int, feld: String) -> String {
        let (text, gekuerzt) = Planungsdatei.zugeschnitten(wert, grenze: grenze)
        if gekuerzt { melden("\(feld) war länger als \(grenze) Zeichen und wurde gekürzt.", .warnung) }
        return text
    }

    /// Die letzte Schranke vor der Datei — sie fängt jeden Weg, der am Dialog
    /// vorbeiführt.
    ///
    /// **Geprüft wird nur, was sich ändert:** Ein Termin, der schon in der Datei
    /// steht, bleibt auch unter einer später gelegten Sperre stehen.
    private func zulaessigerTermin(_ entwurf: VorhabenEntwurf, in p: Planung) -> Tag? {
        guard entwurf.pruefung, let tag = entwurf.pruefungstag else { return nil }
        let bisher = entwurf.vorhabenId
            .flatMap { kennung in p.eintraege.first { $0.id == kennung } }
        if bisher?.pruefung == true, bisher?.pruefungstag == tag { return tag }
        guard let gesperrt = p.sperre(am: tag, fuer: entwurf.klasseId) else { return tag }
        melden(gesperrt.abweisung + " Die Prüfung ist ohne Termin eingetragen.", .warnung)
        return nil
    }

    /// `ort` sagt, an welchem Fenster die Rückfrage hängt — aus dem Raster
    /// heraus muss das die Hauptansicht sein, sonst bliebe sie unsichtbar.
    func vorhabenLoeschen(_ id: String, ort: Rueckfrageort = .vorhaben) {
        guard let p = planung, let vorhaben = p.eintraege.first(where: { $0.id == id }) else { return }
        fragen("Das Vorhaben „\(vorhaben.anzeigeTitel)“ endgültig entfernen?\n\n"
               + "Verknüpfte Dateien bleiben unangetastet auf der Festplatte."
               + (hatTermin(vorhaben)
                  ? "\n\nMit dem Vorhaben wird auch sein Termin in der Lernendenverwaltung gelöscht." : ""),
               bestaetigung: "Entfernen", gefahr: true, ort: ort, nachDemSchliessen: true) { [weak self] in
            guard let self, planung != nil else { return }
            // Vorher merken: Das Zuweisen der Planung führt die Auswahl nach.
            let warAngewaehlt = auswahl.contains(id)
            aendern(Schrittname.vorhabenEntfernen) { $0.eintraege.removeAll { $0.id == id } }
            vorhabenDialog = nil
            if warAngewaehlt, auswahl.isEmpty {
                zielzelle = Zellenort(klasse: vorhaben.klasseId, woche: vorhaben.woche)
            }
            if ablage?.vorhaben.contains(where: { $0.id == id }) == true { ablage = nil }
            melden("Vorhaben entfernt.")
        }
    }

    /// `alsTermin`: aus dem Kontextmenü „Als Termin führen …“ (E296) — der Schalter
    /// steht an, der Tag ist vorgeschlagen; die Personen wählt der Dialog. Ohne
    /// weitere Eingabe gilt der Entwurf als unverändert (E786).
    /// `alsHausaufgabe`: aus „Hausaufgabe hinzufügen …“ (E653) — der Schalter steht an,
    /// das Blatt auf dem Reiter „Hausaufgabe“; die Zeile trägt der Dialog ein. Ohne
    /// weitere Eingabe gilt der Entwurf als unverändert (G1-02).
    func vorhabenOeffnen(id: String? = nil, klasse: String? = nil, woche: Int = 0, alsTermin: Bool = false,
                         alsHausaufgabe: Bool = false) {
        // Öffnet sich das Vorhaben-Blatt über dem Hauptfenster, gilt zuerst, was dort noch im Feld steht: der getippte Titel
        // einer Kachel, wie bei den anderen Blättern (E2232). Hier und nicht erst am Blatt: Der Entwurf unten liest die
        // Planung, und das Blatt derselben Kachel soll den getippten Titel zeigen (E2236). Nur ohne offenes Blatt.
        if offenerDialog == nil, vorhabenDialog == nil { Schreibende.abschliessen() }
        guard let p = planung else {
            neuePlanungOeffnen()
            return
        }
        guard !p.klassen.isEmpty else {
            melden("Zuerst eine Klasse oder einen Kurs anlegen.", .warnung)
            offenerDialog = .klassen
            return
        }
        if let id, let vorhanden = p.eintraege.first(where: { $0.id == id }) {
            let personen = vorhanden.istTermin
                ? lernende.bestand?.anliegen.first { $0.id == vorhanden.termin && $0.art == .termin }?.betroffene ?? []
                : []
            var entwurf = VorhabenEntwurf(vorhanden, terminpersonen: personen)
            if alsTermin, !vorhanden.istTermin, !vorhanden.pruefung, !vorhanden.korrektur, !vorhanden.vorbereitung {
                entwurf.termin = true
                if entwurf.datum == nil {
                    let montag = p.start.montagDerWoche.plus(tage: vorhanden.woche * 7)
                    let tage = p.unterrichtstage(klasse: vorhanden.klasseId, inWocheVon: montag)
                    entwurf.datum = tage.sorted().first.map { $0.datum(inWocheVon: montag) } ?? montag
                }
                // Schalter und vorgeschlagener Tag sind keine Eingabe: Ohne weitere schließt ⎋ still (E786, G1-02).
                entwurf.vorbelegungMerken()
            }
            if alsHausaufgabe {
                entwurf.hausaufgabe = true
                // Der Schalter aus dem Menü ist keine Eingabe: Ohne weitere schließt ⎋ still (G1-02).
                entwurf.vorbelegungMerken()
            }
            vorhabenDialog = entwurf
            // Gleich auf „Hausaufgabe“ statt „Grundlegendes“ (E653, E731).
            if alsHausaufgabe { vorhabenReiter = .hausaufgabe }
        } else {
            vorhabenDialog = VorhabenEntwurf(klasseId: klasse ?? p.klassen[0].id, woche: woche)
        }
    }
}

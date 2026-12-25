// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

struct Planungsfehler: LocalizedError {
    enum Art { case ungueltig, neuereFassung }
    let text: String
    /// `neuereFassung`: nicht anfassen, nicht beiseitelegen — nur warten.
    var art: Art = .ungueltig
    var errorDescription: String? { text }
}

/// Lesen und Schreiben der Planungsdatei.
///
/// Gelesen wird **nachsichtig und geprüft**: Eine fremde oder beschädigte Datei
/// darf die Planung nicht beschädigen und erst recht nichts ausführen.
enum Planungsdatei {

    // ── Obergrenzen beim Lesen ────────────────────────────────────────────
    // Gehören sachlich neben `Kennwerte.maxKlassen` (Modell/Planung.swift).
    // Großzügig bemessen: Gekappt wird nur eine fremde oder verdorbene Datei,
    // eine wirkliche Planung bleibt weit darunter.

    /// Vorhaben je Datei; 75 Zeilen mal 52 Wochen sind 3.900 Zellen.
    static let maxVorhaben = 20_000
    /// Materialien je Vorhaben.
    static let maxMaterialien = 200
    /// Links je Vorhaben.
    static let maxLinks = 200
    /// Zeichen in Beschreibung und Kommentar.
    static let maxTextlaenge = 20_000
    /// Zeichen in Titeln und Namen.
    static let maxNamenslaenge = 500
    /// Zeichen in Kennungen; erzeugte haben 16. Das Muster steht bei `Kennung`.
    static let maxKennungslaenge = 64
    /// Zeichen in Dateiverweisen. macOS lässt einen Pfad bis 1024 Byte zu;
    /// enger gekappt zeigte der Verweis nach dem nächsten Öffnen ins Leere.
    static let maxPfadlaenge = 1_024
    /// Ferien- und Sperrzeiträume je Datei. Jeder kostet den Rasteraufbau
    /// einen Vergleich je Schultag; ohne Grenze wächst er quadratisch.
    static let maxFerien = 2_000
    static let maxSperrzeiten = 2_000
    /// Einzeln freigestellte Tage; 52 Wochen haben 364.
    static let maxFreieTage = 4_000
    /// Freie Zellen; mehr unterscheidbare gibt das Raster nicht her.
    static let maxFreieZellen = Kennwerte.wochenMax * Kennwerte.maxKlassen
    /// Obergrenze der Datei selbst, geprüft vor dem Lesen — beim Öffnen von
    /// außen und in der Ansicht (`MAX_DATEIGROESSE`); die eigene Ablage misst
    /// der `Sicherungsdienst` daran (Schreibgrenze) und liest sie bis zu seiner
    /// Decke. Das Gegenstück zu `Statusdatei.hoechstgroesse`, nur großzügiger:
    /// Auch die Planungsdatei kommt von außen, wird aber auf dem Hauptstrang gelesen.
    static let hoechstgroesse = 32 * 1024 * 1024
    /// Festgelegte Fachfarben je Datei. Großzügig über `Kennwerte.maxKlassen`,
    /// weil eine festgelegte Farbe ihr Fach überdauert; die Liste im
    /// Klassendialog führt jede einzelne und wird bei jedem Neuzeichnen gebaut.
    static let maxFachfarben = 500

    /// Die Angaben eines Vorhabens, die diese Fassung kennt (v93, E1079) — dazu der Altname `beschreibung` (vor `text`),
    /// den frühere Fassungen schrieben. Alles andere zählt die Bilanz als unbekannte Angabe. Wortgleich in der Web
    /// App (`BEKANNTE_VORHABENSCHLUESSEL`).
    static let bekannteVorhabenschluessel: Set<String> = [
        "id", "klasseId", "woche", "titel", "text", "erledigt", "materialien", "links", "pruefung", "pruefungstag",
        "datum", "dringend", "korrektur", "vorbereitung", "kommentar", "statusGeaendert", "hausaufgabe",
        "hausaufgabenText", "termin", "terminzeit", "beschreibung",
    ]

    /// Was die Datei nannte und die Planung nicht übernommen hat.
    ///
    /// Der Leser ist nachsichtig und kappt; ohne Bilanz bliebe das unbemerkt,
    /// und die nächste Sicherung schriebe den verkürzten Stand zurück — eine
    /// Grenze, die nur beim Lesen gälte, wäre eine Datenfalle.
    struct Verlustbilanz: Equatable, Sendable {
        var klassen = 0
        var vorhaben = 0
        var materialien = 0
        var links = 0
        var ferien = 0
        var sperrzeiten = 0
        var freieTage = 0
        var freieZellen = 0
        var fachfarben = 0
        /// Titel, Namen und Texte, die auf ihre Höchstlänge gekürzt wurden.
        var gekuerzteTexte = 0
        /// Texte, aus denen Steuerzeichen entfernt wurden (`ohneSteuerzeichen`), und verworfene `statusGeaendert` (F-14).
        var bereinigteTexte = 0
        /// Kennungen, die leer, doppelt oder außerhalb des Musters waren und
        /// eine neue bekommen haben (`Kennung.istGueltig`).
        var ersetzteKennungen = 0
        /// Verwaltungs- und Curriculumverweise an Sonderzeilen, deren Art sie
        /// nicht vorsieht (E161) — verworfen und gezählt (B34, E164, v70): Behalten
        /// stünden sie unsichtbar und unentfernbar in der Datei. Die
        /// Leistungsdokumentation sieht jede Art vor (E662); sie fällt hier nie.
        var dateiverweise = 0
        /// Pläne des Stundenplans über der Grenze, ohne lesbares „gilt ab“, ohne Liste der Einträge oder mit einem Tag, ab dem
        /// schon einer gilt (3.0.0).
        var stundenplaene = 0
        /// Stunden des Zeitrasters, die sich nicht übernehmen ließen: ab der ersten ohne lesbare Zeiten alle (3.0.0).
        var rasterstunden = 0
        /// Einträge des Stundenplans, die sich nicht übernehmen ließen, etwa ohne bekannte Zeile oder doppelt (3.0.0).
        var stundeneintraege = 0
        /// Einträge des Stundenplans, deren Stunde oder Uhrzeit nicht lesbar war: Sie bleiben „ohne Uhrzeit“ (3.0.0).
        var uhrzeiten = 0
        /// Angaben zu A- und B-Wochen, die sich nicht lesen ließen: die Regel, ihre erste A-Woche, die Woche eines Eintrags (3.0.0).
        var wechselangaben = 0
        /// Vorhaben mit Angaben, die diese Fassung nicht kennt (v93, E1079) — je Vorhaben einmal gezählt, nur
        /// übernommene. Nichts davon wird geschrieben: Beim nächsten Sichern gehen sie verloren.
        var unbekannteAngaben = 0

        var istLeer: Bool {
            klassen == 0 && vorhaben == 0 && materialien == 0 && links == 0
                && ferien == 0 && sperrzeiten == 0 && freieTage == 0
                && freieZellen == 0 && fachfarben == 0 && gekuerzteTexte == 0
                && bereinigteTexte == 0 && ersetzteKennungen == 0 && dateiverweise == 0
                && stundenplaene == 0 && rasterstunden == 0 && stundeneintraege == 0 && uhrzeiten == 0 && wechselangaben == 0
                && unbekannteAngaben == 0
        }

        /// Das Verworfene in Worten, feste Reihenfolge. Gekürzte Texte stehen
        /// nicht darin — sie sind beschnitten, nicht verworfen.
        var verworfenes: [String] {
            var teile: [String] = []
            if klassen > 0 { teile.append(wort(klassen, "Zeile", "Zeilen")) }
            if vorhaben > 0 { teile.append(wort(vorhaben, "Vorhaben", "Vorhaben")) }
            if ferien > 0 {
                teile.append(wort(ferien, "Ferienzeitraum", "Ferienzeiträume"))
            }
            if sperrzeiten > 0 {
                teile.append(wort(sperrzeiten, "Sperrzeitraum", "Sperrzeiträume"))
            }
            if freieTage > 0 {
                teile.append(wort(freieTage, "freier Tag", "freie Tage"))
            }
            if freieZellen > 0 {
                teile.append(wort(freieZellen, "freie Zelle", "freie Zellen"))
            }
            if fachfarben > 0 {
                teile.append(wort(fachfarben, "Fachfarbe", "Fachfarben"))
            }
            if materialien > 0 {
                teile.append(wort(materialien, "Material", "Materialien"))
            }
            if links > 0 { teile.append(wort(links, "Link", "Links")) }
            if dateiverweise > 0 { teile.append(wort(dateiverweise, "Dateiverweis", "Dateiverweise")) }
            if stundenplaene > 0 { teile.append(wort(stundenplaene, "Stundenplan", "Stundenpläne")) }
            if rasterstunden > 0 { teile.append(wort(rasterstunden, "Stunde des Zeitrasters", "Stunden des Zeitrasters")) }
            if stundeneintraege > 0 {
                teile.append(wort(stundeneintraege, "regelmäßig wiederkehrendes Vorhaben", "regelmäßig wiederkehrende Vorhaben"))
            }
            if uhrzeiten > 0 { teile.append(wort(uhrzeiten, "Uhrzeit", "Uhrzeiten")) }
            if wechselangaben > 0 {
                teile.append(wort(wechselangaben, "Angabe zu A- und B-Wochen", "Angaben zu A- und B-Wochen"))
            }
            return teile
        }

        /// Was nicht verworfen, sondern gekürzt, bereinigt oder neu benannt
        /// wurde — in Worten, feste Reihenfolge hinter `verworfenes`.
        var hinweise: [String] {
            var teile: [String] = []
            if gekuerzteTexte > 0 {
                teile.append(wort(gekuerzteTexte, "gekürzter Text", "gekürzte Texte"))
            }
            if bereinigteTexte > 0 {
                teile.append(wort(bereinigteTexte, "bereinigter Text", "bereinigte Texte"))
            }
            if ersetzteKennungen > 0 {
                teile.append(wort(ersetzteKennungen, "ersetzte Kennung", "ersetzte Kennungen"))
            }
            return teile
        }

        private func wort(_ anzahl: Int, _ einzahl: String,
                          _ mehrzahl: String) -> String {
            "\(anzahl) " + (anzahl == 1 ? einzahl : mehrzahl)
        }
    }

    // ── Lesen ─────────────────────────────────────────────────────────────

    static func lesen(_ daten: Data) throws -> Planung {
        try lesenMitBilanz(daten).planung
    }

    /// Wie `lesen`, gibt aber zusätzlich heraus, was dabei verlorenging.
    static func lesenMitBilanz(_ daten: Data) throws
        -> (planung: Planung, bilanz: Verlustbilanz) {
        let roh: Any
        do {
            roh = try JSONSerialization.jsonObject(with: daten, options: [])
        } catch {
            throw Planungsfehler(text: "Die Datei ist kein lesbares JSON.")
        }
        return try pruefenMitBilanz(roh)
    }

    static func pruefen(_ roh: Any) throws -> Planung {
        try pruefenMitBilanz(roh).planung
    }

    static func pruefenMitBilanz(_ roh: Any) throws
        -> (planung: Planung, bilanz: Verlustbilanz) {
        guard let d = roh as? [String: Any] else {
            throw Planungsfehler(text: "Die Datei ist keine gültige Planung.")
        }
        // Typ und Fassung werden geprüft, nicht geraten — wortgleich in der
        // Ansicht (`planungPruefen`, Abzugvergleich): Gelesen wird, was eine
        // unterstützte Fassung geschrieben hat; eine ältere Datei wird benannt
        // statt mit falschen Farben geöffnet, eine neuere nicht gedeutet.
        let typ = text(d["typ"])
        guard typ == Kennwerte.dateiTyp else {
            throw Planungsfehler(text: typ.isEmpty
                ? "Die Datei enthält keine Unterrichtsplanung."
                : "Die Datei gehört zu einer anderen Anwendung.")
        }
        guard let version = ganzzahl(d["version"]), version >= Kennwerte.dateiVersion else {
            throw Planungsfehler(text: "Die Datei stammt aus einer Fassung, die nicht mehr unterstützt wird. "
                                 + "Bitte die Datei einmal mit einer früheren Fassung der App öffnen und sichern.")
        }
        guard version == Kennwerte.dateiVersion else {
            throw Planungsfehler(text: "Die Datei stammt aus einer neueren Fassung (\(version)) und "
                                 + "bleibt unangetastet — bitte die App aktualisieren.",
                                 art: .neuereFassung)
        }

        var bilanz = Verlustbilanz()
        // Leer → Ersatz, zu lang → gekürzt. Gezählt wird als Bezugswert der
        // umschließenden `bilanz`; ein `inout`-Zähler verstieße dort, wo zwei
        // Aufrufe in einem Ausdruck stehen, gegen die Ausschließlichkeit.
        // `sonst` als `@autoclosure`: Ein geschachtelter Rückfall zählte sein
        // eigenes Kürzen sonst auch dann mit, wenn sein Wert verworfen wird.
        func nichtLeer(_ wert: Any?, sonst ersatz: @autoclosure () -> String,
                       hoechstens grenze: Int = maxNamenslaenge) -> String {
            let roh = text(wert)
            let t = ohneSteuerzeichen(roh)
            if t != roh { bilanz.bereinigteTexte += 1 }
            // Den Ersatznamen so, wie der Schreiber ihn schriebe: bereinigt und
            // gestutzt (E209, B53, v74) — sonst käme ein Dateiname nur aus
            // Leerraum oder Steuerzeichen am Leser vorbei. Wortgleich in der Ansicht.
            let voll = t.isEmpty ? ohneSteuerzeichen(ersatz()).trimmingCharacters(in: .whitespacesAndNewlines) : t
            guard voll.count > grenze else { return voll }
            bilanz.gekuerzteTexte += 1
            return String(voll.prefix(grenze))
        }

        // `statusGeaendert` nur in der Form eines Zeitstempels der App, sonst leer — gezählt wie ein bereinigter Text
        // (F-14). Nur die Form, keine Uhr: Dieselbe Datei läse sonst je nach Uhrzeit anders; ob er gilt, entscheidet der
        // Abgleich beim Gebrauch (`Statusabgleich.zeitstempelBrauchbar`). Wortgleich in der Web App (`ZEITSTEMPEL_FORM`).
        func zeitstempel(_ wert: Any?) -> String {
            let roh = text(wert)
            if roh.isEmpty || istZeitstempelform(roh) { return roh }
            bilanz.bereinigteTexte += 1
            return ""
        }

        // Ein Materialpfad wird nur auf `maxPfadlaenge` gekappt und dabei gezählt, nicht bereinigt: Er muss die Datei
        // treffen, auch wenn ihr Name Steuer- oder Bidi-Zeichen trägt (E209, `ersatznameRundreise`); macOS begrenzt echte
        // Pfade ohnehin auf 1 024 Byte (F-14, Vorlage vor BK6 Punkt 8 a). Wortgleich in der Web App.
        func pfadGekappt(_ wert: Any?) -> String {
            let roh = text(wert)
            guard roh.count > maxPfadlaenge else { return roh }
            bilanz.gekuerzteTexte += 1
            return String(roh.prefix(maxPfadlaenge))
        }

        // Kennungen sind Struktur: Leer, doppelt, zu lang oder außerhalb des
        // Musters bekommt eine neue, gezählt — sonst erschiene ein Vorhaben in
        // zwei Zeilen, Löschen träfe beide Ferienzeiträume, und ein Statuseintrag
        // gehörte zweien. Wortgleich in der Ansicht (`kennungLesen`).
        func kennung(_ wert: Any?, _ vorsatz: String, belegt: inout Set<String>) -> String {
            var id = text(wert).trimmingCharacters(in: .whitespaces)
            if !Kennung.istGueltig(id) || belegt.contains(id) {
                bilanz.ersetzteKennungen += 1
                repeat { id = Kennung.neu(vorsatz) } while belegt.contains(id)
            }
            belegt.insert(id)
            return id
        }

        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        let startRoh = (d["start"].flatMap { Tag(iso: text($0)) }) ?? Tag.heute.montagDerWoche
        // Auch die Null fällt auf den Standard.
        let gelesen = ganzzahl(d["wochen"]) ?? 0
        let wochen = min(Kennwerte.wochenMax,
                         max(1, gelesen == 0 ? Kennwerte.wochenStandard : gelesen))

        let roheTage = d["frei"] as? [Any] ?? []
        bilanz.freieTage = max(0, roheTage.count - maxFreieTage)
        var freieTage = Set<Tag>()
        for fall in roheTage.prefix(maxFreieTage) {
            guard let tag = Tag(iso: text(fall)) else {
                bilanz.freieTage += 1
                continue
            }
            freieTage.insert(tag)
        }

        // Ein Pfad, kein Name: an `maxPfadlaenge` gemessen.
        let basis = nichtLeer(d["basis"], sonst: "", hoechstens: maxPfadlaenge)

        var planung = Planung(
            titel: nichtLeer(d["titel"], sonst: "Unterrichtsplanung"),
            erstellt: nichtLeer(d["erstellt"], sonst: jetzt),
            geaendert: nichtLeer(d["geaendert"], sonst: jetzt),
            basis: basis,
            start: startRoh.montagDerWoche,
            wochen: wochen,
            ersterSchultag: d["ersterSchultag"].flatMap { Tag(iso: text($0)) },
            frei: freieTage,
            ferien: [], fachfarben: [:], klassen: [], zellenfrei: [], eintraege: [])

        var ferienBelegt = Set<String>()
        let roheFerien = d["ferien"] as? [Any] ?? []
        bilanz.ferien = max(0, roheFerien.count - maxFerien)
        for fall in roheFerien.prefix(maxFerien) {
            guard let f = fall as? [String: Any],
                  let von = Tag(iso: text(f["von"])), let bis = Tag(iso: text(f["bis"]))
            else {
                bilanz.ferien += 1
                continue
            }
            // Roh übernommen, auch wenn `bis` vor `von` liegt: Gedreht würde ein
            // Zeitraum, den die App als „Ende vor Beginn“ ausweist und den
            // `ungueltig` überall aussortiert, beim nächsten Öffnen stillschweigend
            // wirksam. Dieselbe Datei muss vor und nach einem Neustart dasselbe
            // bedeuten.
            planung.ferien.append(Ferienzeitraum(
                id: kennung(f["id"], "f", belegt: &ferienBelegt),
                name: nichtLeer(f["name"], sonst: "Ferien"),
                von: von, bis: bis))
        }

        var sperrenBelegt = Set<String>()
        let roheSperren = d["sperrzeiten"] as? [Any] ?? []
        bilanz.sperrzeiten = max(0, roheSperren.count - maxSperrzeiten)
        for fall in roheSperren.prefix(maxSperrzeiten) {
            guard let s = fall as? [String: Any],
                  let von = Tag(iso: text(s["von"])), let bis = Tag(iso: text(s["bis"]))
            else {
                bilanz.sperrzeiten += 1
                continue
            }
            // Ungedreht wie die Ferien.
            planung.sperrzeiten.append(Sperrzeitraum(
                id: kennung(s["id"], "s", belegt: &sperrenBelegt),
                name: nichtLeer(s["name"], sonst: "Sperrzeitraum"),
                von: von, bis: bis,
                // Geprüft wird weiter unten, sobald die Zeilen gelesen sind.
                kurse: (s["kurse"] as? [Any] ?? []).map(text)))
        }

        if let karte = d["fachfarben"] as? NSDictionary {
            // Über `NSDictionary`, nicht über die Swift-Karte: Zwei Schlüssel, die
            // sich nur in der Unicode-Form unterscheiden (é gegen e + U+0301),
            // fielen beim Brücken zufällig auf einen zusammen. Hier gelten sie
            // nach NFC als einer, und von zweien gewinnt der in Codepunkt-Ordnung
            // erste — wortgleich in der Ansicht. Doppelte gleiche Schlüssel hat
            // `JSONSerialization` schon auf den ersten gezogen (nachgemessen; die
            // Ansicht behält dort den letzten).
            var gelesen: [String: Any] = [:]
            let rohe = karte.compactMap { $0.key as? String }.sorted(by: Kennung.nachCodepunkten)
            for fach in rohe {
                let nfc = fach.precomposedStringWithCanonicalMapping
                if gelesen[nfc] == nil { gelesen[nfc] = karte[fach] }
            }
            // Sortiert gelesen: Welche Einträge über der Grenze wegfallen und
            // welcher zweier Schlüssel mit gleichem Fachschlüssel gilt, wäre
            // über eine Swift-Karte sonst von Lauf zu Lauf verschieden.
            let roheFaecher = gelesen.keys.sorted(by: Kennung.nachCodepunkten)
            bilanz.fachfarben = max(0, roheFaecher.count - maxFachfarben)
            for fach in roheFaecher.prefix(maxFachfarben) {
                // Gekappt wie der Fachname einer Zeile, damit beide nach dem
                // Kürzen noch zueinanderfinden.
                let schluessel = Farbwelt.fachSchluessel(nichtLeer(fach, sonst: ""))
                let wert = text(gelesen[fach])
                if !schluessel.isEmpty, Farbwelt.tonNachSchluessel[wert] != nil {
                    planung.fachfarben[schluessel] = wert
                }
            }
        }

        var idsBelegt = Set<String>()
        // Ein Verweis auf eine ersetzte Kennung folgt ihr — genannt, wie die
        // Datei sie bei der Zeile nannte. Gemerkt wird ein Wert, der nach dem
        // Stutzen nicht leer ist, nicht Kennung einer früheren Zeile ist und
        // noch keiner Zeile gehört; eine doppelte Kennung bleibt bei der
        // ersten Zeile, die sie trug. Wortgleich in der Ansicht (`ersetzt`).
        var ersetzt: [String: String] = [:]
        // Die Unterrichtstage je Zeile, wie die Datei sie nennt. Sie gelten nur, wenn sie keinen Stundenplan trägt.
        var tageJeZeile: [String: Set<Wochentag>] = [:]
        let roheKlassen = d["klassen"] as? [Any] ?? []
        bilanz.klassen = max(0, roheKlassen.count - Kennwerte.maxKlassen)
        for (stelle, fall) in roheKlassen.prefix(Kennwerte.maxKlassen).enumerated() {
            // Ein Nicht-Objekt ist keine Zeile — verworfen und gezählt wie in
            // jeder anderen Sammlung, statt als leere Zeile nachgebildet.
            guard let k = fall as? [String: Any] else {
                bilanz.klassen += 1
                continue
            }
            // Die Art (E157): Fehlend oder unbekannt heißt Unterricht; der Titel
            // einer Sonderzeile ist fest, was die Datei nennt, zählt nicht.
            let art = Zeilenart.lesen(k["art"])
            let name = art.istSonderzeile ? art.titel : nichtLeer(k["name"], sonst: "Klasse/Kurs \(stelle + 1)")
            // Ein Fach trägt nur, was eine Lerngruppe hat (E161) — die Ansicht liest gleich.
            let fach = art.erlaubtFach ? nichtLeer(k["fach"], sonst: "") : ""
            // Grau, ein Wert außerhalb der Liste, gar keiner: bleibt offen.
            let farbe = ganzzahl(k["farbe"]).flatMap { Farbwelt.istGueltig($0) ? $0 : nil }
                ?? Farbwelt.ohneFarbe

            let genannt = text(k["id"])
            let warKennung = idsBelegt.contains(genannt)
            let id = kennung(genannt, "k", belegt: &idsBelegt)
            if !genannt.trimmingCharacters(in: .whitespaces).isEmpty, !warKennung, genannt != id,
               ersetzt[genannt] == nil { ersetzt[genannt] = id }

            // Pfade, keine Namen: siehe `basis`. Ein Verweis, den die Art nicht
            // vorsieht (E161), fällt und zählt (B34, E164) — behalten stünde er
            // unsichtbar und unentfernbar in der Datei; die Ansicht liest gleich.
            let verwaltungRoh = nichtLeer(k["verwaltung"], sonst: "",
                                          hoechstens: maxPfadlaenge)
            let curriculumRoh = nichtLeer(k["curriculum"], sonst: "",
                                          hoechstens: maxPfadlaenge)
            // E662: fehlend heißt leer — jede Datei bis 2.1 hat das Feld nicht.
            let leistungsdokumentationRoh = nichtLeer(k["leistungsdokumentation"], sonst: "",
                                                      hoechstens: maxPfadlaenge)
            let verwaltung = art.erlaubt(.verwaltung) ? verwaltungRoh : ""
            let curriculum = art.erlaubt(.curriculum) ? curriculumRoh : ""
            let leistungsdokumentation = art.erlaubt(.leistungsdokumentation) ? leistungsdokumentationRoh : ""
            if !verwaltungRoh.isEmpty, !art.erlaubt(.verwaltung) { bilanz.dateiverweise += 1 }
            if !curriculumRoh.isEmpty, !art.erlaubt(.curriculum) { bilanz.dateiverweise += 1 }
            if !leistungsdokumentationRoh.isEmpty, !art.erlaubt(.leistungsdokumentation) {
                bilanz.dateiverweise += 1
            }
            // Wie `farbe`: Was keinen Wochentag Montag bis Freitag nennt,
            // fällt still weg — eine Menge kennt keine Dubletten, und die
            // Ansichtsfassung liest wortgleich (`leser_pruefen.py`).
            let roheTage = k["unterrichtstage"] as? [Any] ?? []
            tageJeZeile[id] = Set(roheTage.compactMap { wert -> Wochentag? in
                ganzzahl(wert).flatMap(Wochentag.init(rawValue:))
            })

            planung.klassen.append(Klasse(id: id, name: name, fach: fach,
                                          notiz: nichtLeer(k["notiz"], sonst: ""),
                                          farbe: farbe,
                                          // Ohne gültige Farbe sagt das Merkmal nichts aus.
                                          farbeManuell: Farbwelt.istGueltig(farbe)
                                              && wahrheit(k["farbeManuell"]),
                                          verwaltung: verwaltung,
                                          curriculum: curriculum,
                                          leistungsdokumentation: leistungsdokumentation,
                                          art: art))
        }
        // Erst jetzt, mit allen Zeilen und Fachfarben beisammen.
        planung.farbenVervollstaendigen()
        // Sonderzeilen ans Ende, in fester Folge — die Ansicht ordnet ebenso.
        planung.zeilenOrdnen()

        let bekannt = idsBelegt

        for stelle in planung.sperrzeiten.indices {
            let genannt = Set(planung.sperrzeiten[stelle].kurse.map { ersetzt[$0] ?? $0 }).intersection(bekannt)
            planung.sperrzeiten[stelle].kurse = planung.klassen.map(\.id).filter(genannt.contains)
        }

        func genannt(_ wert: Any?) -> Bool { wert != nil && !(wert is NSNull) }
        /// Zählt eine genannte Angabe zu A- und B-Wochen, die keiner der erwarteten Texte ist.
        func wechselangabePruefen(_ wert: Any?, _ erwartet: [String]) {
            if genannt(wert), !(wert is String) || !erwartet.contains(text(wert)) { bilanz.wechselangaben += 1 }
        }

        // Der Stundenplan (3.0.0). Wortgleich in der Web App (`stundenplanLesen`): Fehlt er oder trägt er keinen lesbaren
        // Plan, stehen die Unterrichtstage der Zeilen als „ohne Uhrzeit“ darin.
        func stundenplanLesen(_ roh: Any?) -> Stundenplan {
            var aus = Stundenplan.ausTagen(planung.klassen.map { ($0.id, tageJeZeile[$0.id] ?? []) })
            guard let s = roh as? [String: Any] else { return aus }
            // Bis zur ersten Stunde ohne lesbare Zeiten: Fiele nur diese weg, rückten die folgenden um eine Nummer vor.
            let roheStunden = s["stunden"] as? [Any] ?? []
            for fall in roheStunden.prefix(Stundenplan.maxStunden) {
                guard let o = fall as? [String: Any], let beginn = Uhrzeit(datei: text(o["beginn"])),
                      let ende = Uhrzeit(datei: text(o["ende"])) else { break }
                // Auch mit dem Ende vor dem Beginn: Gezeigt wird, was die Datei nennt, wie bei den Ferien.
                aus.stunden.append(Stundenplan.Stunde(beginn: beginn, ende: ende))
            }
            bilanz.rasterstunden += roheStunden.count - aus.stunden.count
            let w = s["wechsel"] as? [String: Any] ?? [:]
            if genannt(s["wechsel"]), !(s["wechsel"] is [String: Any]) { bilanz.wechselangaben += 1 }
            wechselangabePruefen(w["regel"], ["", "fortlaufend", "kalenderwoche", "schulwoche"])
            let regel = text(w["regel"])
            let aUngerade = text(w["aWoche"]) != "gerade"
            switch regel {
            case "fortlaufend":
                let erste = Tag(iso: text(w["ersteAWoche"]))
                if erste == nil, genannt(w["ersteAWoche"]) { bilanz.wechselangaben += 1 }
                aus.wechsel = .fortlaufend(ersteAWoche: (erste ?? planung.start).montagDerWoche)
            case "kalenderwoche", "schulwoche":
                wechselangabePruefen(w["aWoche"], ["ungerade", "gerade"])
                aus.wechsel = regel == "kalenderwoche" ? .kalenderwoche(aUngerade: aUngerade) : .schulwoche(aUngerade: aUngerade)
            default: break
            }
            let rohePlaene = s["plaene"] as? [Any] ?? []
            bilanz.stundenplaene += max(0, rohePlaene.count - Stundenplan.maxPlaene)
            var plaene: [Stundenplan.Plan] = []
            for fall in rohePlaene.prefix(Stundenplan.maxPlaene) {
                // Einträge, die keine Liste sind, ergäben einen leeren Plan, und der ginge den Unterrichtstagen vor.
                guard let o = fall as? [String: Any], !genannt(o["eintraege"]) || o["eintraege"] is [Any] else {
                    bilanz.stundenplaene += 1
                    continue
                }
                // Je Tag ein Plan, der erste gilt. Leer oder nicht genannt heißt „von Anfang an“, eine Zahl nicht.
                let ab = Tag(iso: text(o["ab"]))
                let vonAnfang = !genannt(o["ab"]) || o["ab"] is String && text(o["ab"]).isEmpty
                guard vonAnfang || ab != nil, !plaene.contains(where: { $0.ab == ab }) else {
                    bilanz.stundenplaene += 1
                    continue
                }
                plaene.append(Stundenplan.Plan(ab: ab, eintraege: planeintraege(o["eintraege"], stunden: aus.stunden.count)))
            }
            if !plaene.isEmpty {
                aus.plaene = plaene.sorted { a, b in
                    guard let bAb = b.ab else { return false }
                    return a.ab.map { $0 < bAb } ?? true
                }
            }
            return aus
        }

        func planeintraege(_ roh: Any?, stunden: Int) -> [Stundenplan.Eintrag] {
            let rohe = roh as? [Any] ?? []
            var eintraege: [Stundenplan.Eintrag] = []
            var belegt = Set<Stundenplan.Eintrag>()
            var mitZeit = 0
            for fall in rohe {
                guard let o = fall as? [String: Any] else { continue }
                let klasseId = ersetzt[text(o["klasseId"])] ?? text(o["klasseId"])
                guard bekannt.contains(klasseId), let tag = ganzzahl(o["tag"]).flatMap(Wochentag.init(rawValue:)) else { continue }
                let nummer = ganzzahl(o["stunde"]) ?? 0
                let lage: Stundenplan.Lage = if nummer >= 1, nummer <= stunden {
                    .stunde(nummer)
                } else if let beginn = Uhrzeit(datei: text(o["beginn"])), let ende = Uhrzeit(datei: text(o["ende"])) {
                    .zeit(beginn: beginn, ende: ende)
                } else {
                    .ohneUhrzeit
                }
                var eintrag = Stundenplan.Eintrag(klasseId: klasseId, tag: tag, lage: lage,
                                                  woche: Stundenplan.Wochenwahl(rawValue: text(o["woche"])) ?? .jede)
                guard !eintrag.hatZeit || mitZeit < Stundenplan.maxEintraege, belegt.insert(eintrag).inserted else { continue }
                if eintrag.hatZeit { mitZeit += 1 }
                if !eintrag.hatZeit, genannt(o["stunde"]) || genannt(o["beginn"]) || genannt(o["ende"]) { bilanz.uhrzeiten += 1 }
                wechselangabePruefen(o["woche"], ["", "a", "b"])
                eintrag.raum = nichtLeer(o["raum"], sonst: "", hoechstens: Stundenplan.maxRaum)
                eintraege.append(eintrag)
            }
            bilanz.stundeneintraege += rohe.count - eintraege.count
            return eintraege
        }
        planung.stundenplan = stundenplanLesen(d["stundenplan"])

        let roheZellen = d["zellenfrei"] as? [Any] ?? []
        bilanz.freieZellen = max(0, roheZellen.count - maxFreieZellen)
        for fall in roheZellen.prefix(maxFreieZellen) {
            guard let z = fall as? [String: Any] else {
                bilanz.freieZellen += 1
                continue
            }
            let klasseId = ersetzt[text(z["klasseId"])] ?? text(z["klasseId"])
            guard bekannt.contains(klasseId), let woche = Tag(iso: text(z["woche"]))
            else {
                bilanz.freieZellen += 1
                continue
            }
            planung.zellenfrei.insert(FreieZelle(klasseId: klasseId, woche: woche))
        }

        var vorhabenBelegt = Set<String>()
        var termineBelegt = Set<String>()
        let roheVorhaben = d["eintraege"] as? [Any] ?? []
        bilanz.vorhaben = max(0, roheVorhaben.count - maxVorhaben)
        for fall in roheVorhaben.prefix(maxVorhaben) {
            guard let e = fall as? [String: Any] else {
                bilanz.vorhaben += 1
                continue
            }
            let klasseId = ersetzt[text(e["klasseId"])] ?? text(e["klasseId"])
            guard bekannt.contains(klasseId) else {
                bilanz.vorhaben += 1
                continue
            }
            guard let woche = ganzzahl(e["woche"]), woche >= 0, woche < planung.wochen
            else {
                bilanz.vorhaben += 1
                continue
            }

            let roheMaterialien = e["materialien"] as? [Any] ?? []
            let materialien: [Material] = roheMaterialien
                .prefix(maxMaterialien).compactMap { fall in
                    guard let m = fall as? [String: Any] else { return nil }
                    let roh = pfadGekappt(m["pfad"])
                    guard !roh.isEmpty else { return nil }
                    let pfad = Pfade.zusammenfassen(roh, basis: planung.basis)
                    guard !pfad.isEmpty else { return nil }
                    return Material(titel: nichtLeer(m["titel"],
                                                     sonst: Pfade.dateiName(pfad)),
                                    pfad: pfad)
                }

            bilanz.materialien += roheMaterialien.count - materialien.count

            let roheLinks = e["links"] as? [Any] ?? []
            let links: [Weblink] = roheLinks
                .prefix(maxLinks).compactMap { fall in
                    guard let l = fall as? [String: Any],
                          let adresse = Weblinks.pruefen(text(l["url"]))
                    else { return nil }
                    return Weblink(titel: nichtLeer(l["titel"],
                                                    sonst: Weblinks.name(adresse)),
                                   adresse: adresse)
                }

            bilanz.links += roheLinks.count - links.count

            // Der Verweis auf einen Termin (E293). Die Web App liest daraus nur, ob es einer ist und wann er beginnt
            // (3.0.0, für „Heute“). Ein Termin hat ein Vorhaben: Das erste gilt.
            // Ohne Halt geleert, nicht gezählt: Inhalt geht dabei keiner verloren.
            var termin = text(e["termin"])
            if !Kennung.istGueltig(termin) || termineBelegt.contains(termin) { termin = "" }
            if !termin.isEmpty { termineBelegt.insert(termin) }
            let rohzeit = text(e["terminzeit"])
            let terminzeit = !termin.isEmpty && Lernendenbestand.uhrzeit(rohzeit) == rohzeit ? rohzeit : ""

            // Angaben, die diese Fassung nicht kennt (E1079) — je Vorhaben einmal, wortgleich in der Web App.
            if !Set(e.keys).isSubset(of: bekannteVorhabenschluessel) { bilanz.unbekannteAngaben += 1 }
            planung.eintraege.append(Vorhaben(
                id: kennung(e["id"], "e", belegt: &vorhabenBelegt),
                klasseId: klasseId, woche: woche,
                titel: nichtLeer(e["titel"], sonst: ""),
                text: nichtLeer(e["text"], sonst: "", hoechstens: maxTextlaenge),
                erledigt: wahrheit(e["erledigt"]),
                materialien: materialien, links: links,
                pruefung: wahrheit(e["pruefung"]),
                pruefungstag: Tag(iso: text(e["pruefungstag"])),
                datum: Tag(iso: text(e["datum"])),
                dringend: wahrheit(e["dringend"]),
                // Entweder Prüfung oder Korrektur: Trägt eine fremde Datei
                // beides, gilt die Prüfung. Wortgleich in der Ansicht.
                korrektur: wahrheit(e["korrektur"]) && !wahrheit(e["pruefung"]),
                // Die Vorbereitung (v93, E1075): Prüfung und Korrektur gehen vor — am Rohwert, wortgleich in der
                // Web App. Neben einem Termin bleibt sie; die Zeile über dem Titel zeigt sie statt des Termins (E1080).
                vorbereitung: wahrheit(e["vorbereitung"]) && !wahrheit(e["pruefung"]) && !wahrheit(e["korrektur"]),
                kommentar: nichtLeer(e["kommentar"], sonst: "",
                                     hoechstens: maxTextlaenge),
                statusGeaendert: zeitstempel(e["statusGeaendert"]),
                hausaufgabe: wahrheit(e["hausaufgabe"]),
                // Eine Zeile, gemessen wie ein Titel; ohne Schalter bleibt
                // stehen, was da ist — die App schreibt es so nie.
                hausaufgabenText: nichtLeer(e["hausaufgabenText"], sonst: ""),
                termin: termin, terminzeit: terminzeit))
        }

        return (planung, bilanz)
    }

    // ── Schreiben ─────────────────────────────────────────────────────────

    static func schreiben(_ planung: Planung) throws -> Data {
        let daten = try JSONSerialization.data(
            withJSONObject: alsObjekt(planung),
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        guard let text = String(data: daten, encoding: .utf8) else { return daten }
        // JSONSerialization schreibt leere Sammlungen mehrzeilig; Umbrüche in
        // Zeichenketten stehen als \n und werden vom Zusammenziehen nicht getroffen.
        let aufgeraeumt = text
            .ersetzen(muster: #"\[\s*\n\s*\]"#, durch: "[]")
            .ersetzen(muster: #"\{\s*\n\s*\}"#, durch: "{}")
        return aufgeraeumt.data(using: .utf8) ?? daten
    }

    static func alsObjekt(_ p: Planung) -> [String: Any] {
        var objekt: [String: Any] = [
            "typ": Kennwerte.dateiTyp,
            "version": Kennwerte.dateiVersion,
            "titel": p.titel,
            "erstellt": p.erstellt,
            "geaendert": p.geaendert,
            "basis": p.basis,
            "start": p.start.iso,
            "wochen": p.wochen,
            // Leer statt fehlend: Die Ansichtsfassung liest dasselbe Feld.
            "ersterSchultag": p.ersterSchultag?.iso ?? "",
            "frei": p.frei.map(\.iso).sorted(),
            "ferien": p.ferien.map { ["id": $0.id, "name": $0.name, "von": $0.von.iso, "bis": $0.bis.iso] },
            "sperrzeiten": p.sperrzeiten.map {
                ["id": $0.id, "name": $0.name, "von": $0.von.iso, "bis": $0.bis.iso,
                 "kurse": $0.kurse]
            },
            "fachfarben": p.fachfarben,
            "klassen": p.klassen.map { k in
                var zeile: [String: Any] = [
                    "id": k.id, "name": k.name, "fach": k.fach, "notiz": k.notiz,
                    "farbe": k.farbe, "farbeManuell": k.farbeManuell,
                    "verwaltung": k.verwaltung, "curriculum": k.curriculum,
                    // Für ältere Versionen: die Tage aller Pläne und Wochen (E2274).
                    "unterrichtstage": p.unterrichtstage(klasse: k.id).gespeichert,
                    "art": k.art.rawValue,
                ]
                // Nur, wo gesetzt (E709, wie der Termin, E293): Eine Planung ohne
                // Leistungsdokumentation bleibt Byte für Byte, wie sie war.
                if !k.leistungsdokumentation.isEmpty { zeile["leistungsdokumentation"] = k.leistungsdokumentation }
                return zeile
            },
            "zellenfrei": p.zellenfrei
                .sorted { ($0.klasseId, $0.woche.iso) < ($1.klasseId, $1.woche.iso) }
                .map { ["klasseId": $0.klasseId, "woche": $0.woche.iso] },
            "eintraege": p.eintraege.map { e in
                var eintrag: [String: Any] = [
                    "id": e.id, "klasseId": e.klasseId, "woche": e.woche,
                    "titel": e.titel, "text": e.text, "erledigt": e.erledigt,
                    "materialien": e.materialien.map { ["titel": $0.titel, "pfad": $0.pfad] },
                    "links": e.links.map { ["titel": $0.titel, "url": $0.adresse] },
                    "pruefung": e.pruefung,
                    "pruefungstag": e.pruefungstag?.iso ?? "",
                    "datum": e.datum?.iso ?? "",
                    "dringend": e.dringend,
                    "korrektur": e.korrektur,
                    "kommentar": e.kommentar,
                    "statusGeaendert": e.statusGeaendert,
                    "hausaufgabe": e.hausaufgabe,
                    "hausaufgabenText": e.hausaufgabenText,
                ]
                // Nur, wo gesetzt (E293): Eine Planung ohne Termine bleibt Byte für Byte, wie sie war.
                if e.istTermin {
                    eintrag["termin"] = e.termin
                    if !e.terminzeit.isEmpty { eintrag["terminzeit"] = e.terminzeit }
                }
                // Ebenso die Vorbereitung (E1077): Eine Planung ohne sie bleibt Byte für Byte, wie 2.6.1 sie schrieb.
                if e.vorbereitung { eintrag["vorbereitung"] = true }
                return eintrag
            },
        ]
        // Nur, wo er mehr sagt als die Unterrichtstage (E2260): Eine Planung ohne Stundenplan bleibt Byte für Byte, wie
        // 2.9.12 sie schrieb.
        if !p.stundenplan.nurTage { objekt["stundenplan"] = p.stundenplan.alsObjekt }
        return objekt
    }

    /// Aus dem Titel, entschärft und datiert.
    static func exportName(titel: String, endung: String = "json") -> String {
        entschaerft(titel) + "_" + Tag.heute.iso + "." + endung
    }

    /// Derselbe Name **ohne Datum** — für die Sicherungskopie beim Beenden, auf
    /// die die iPad-Ansicht dauerhaft zeigen können muss.
    static func festerName(titel: String, endung: String = "json") -> String {
        entschaerft(titel) + "." + endung
    }

    /// Dateisysteme nehmen 255 Byte je Namensbestandteil; ein Titel darf bis
    /// `maxNamenslaenge` lang sein. Gekürzt wird auf Bytes, nicht auf Zeichen,
    /// und an einer Zeichengrenze — ein halbes Zeichen wäre kein Name mehr.
    static let maxDateinamensbytes = 200

    /// Schrägstriche und Doppelpunkte heraus, Leerzeichen zu Unterstrichen.
    private static func entschaerft(_ titel: String) -> String {
        var sauber = titel.ersetzen(muster: #"[/\\:]+"#, durch: "-")
        sauber = sauber.ersetzen(muster: #"[^\p{L}\p{N} _-]+"#, durch: "")
        sauber = sauber.trimmingCharacters(in: .whitespaces).ersetzen(muster: #"\s+"#, durch: "_")
        while sauber.utf8.count > maxDateinamensbytes { sauber.removeLast() }
        return sauber.isEmpty ? "Unterrichtsplanung" : sauber
    }

    // ── Nachsichtiges Lesen einzelner Werte ───────────────────────────────

    private static func istWahrheitswert(_ wert: Any?) -> Bool {
        guard let z = wert as? NSNumber else { return false }
        return CFGetTypeID(z) == CFBooleanGetTypeID()
    }

    /// Texte sind Zeichenketten: Zahl, Wahrheitswert, Objekt und Fehlendes
    /// gelten als leer — die App schreibt nie etwas anderes in ein Textfeld,
    /// und eine Zahl schrieben beide Leser verschieden („1e-07“ gegen „1e-7“).
    /// Auch von `Statusdatei` benutzt: Dieselbe Eintragsform liest die
    /// Ansichtsfassung mit `textwert` — beide Leser müssen gleich deuten.
    static func text(_ wert: Any?) -> String {
        wert as? String ?? ""
    }

    /// Die Form, die `Zeitrechnung.jetztAlsZeitstempel` schreibt: „0000-00-00T00:00:00.000Z“ mit ASCII-Ziffern — wie
    /// `ZEITSTEMPEL_FORM` der Web App, deren `\d` nur ASCII trifft (F-14). Nur die Form, kein Datum.
    static func istZeitstempelform(_ wert: String) -> Bool {
        let maske = Array("0000-00-00T00:00:00.000Z".utf8)
        let zeichen = Array(wert.utf8)
        guard zeichen.count == maske.count else { return false }
        for (z, m) in zip(zeichen, maske) {
            if m == UInt8(ascii: "0") ? !(UInt8(ascii: "0")...UInt8(ascii: "9")).contains(z) : z != m { return false }
        }
        return true
    }

    /// Wie `Number.isInteger` in der Ansicht: nur echte ganze Zahlen, keine
    /// Zeichenkette, kein Bruch — Wahrheitswerte liefert `JSONSerialization`
    /// ebenfalls als `NSNumber`. Dieselbe Grenze wie dort (`abs < 1e15`).
    /// Auch von `Statusdatei` benutzt (Fassungsprüfung).
    static func ganzzahl(_ wert: Any?) -> Int? {
        guard !istWahrheitswert(wert), let z = wert as? NSNumber else { return nil }
        let d = z.doubleValue
        guard d.isFinite, d == d.rounded(), abs(d) < 1e15 else { return nil }
        return Int(d)
    }

    /// `true`, jede Zahl außer 0 und jede nichtleere Zeichenkette gelten —
    /// wie `wahrheit` in der Ansichtsfassung. Auch von `Statusdatei` benutzt.
    static func wahrheit(_ wert: Any?) -> Bool {
        switch wert {
        case let z as NSNumber: return z.doubleValue != 0
        case let s as String: return !s.isEmpty
        default: return false
        }
    }

    /// Der Zuschnitt an der Schranke vor der Datei (E208, R73-02, v74):
    /// Steuerzeichen heraus, Leerraum an den Rändern weg, auf `grenze` Zeichen
    /// kappen — und den Leerraum, den das Kappen am Ende freilegt, auch weg.
    /// Erst so ist er idempotent: Ein zugeschnittener Text kommt beim nächsten
    /// Sichern unverändert heraus. `gekuerzt`: Die Grenze griff.
    static func zugeschnitten(_ wert: String, grenze: Int,
                              leerraum: CharacterSet = .whitespacesAndNewlines) -> (text: String, gekuerzt: Bool) {
        let sauber = ohneSteuerzeichen(wert).trimmingCharacters(in: leerraum)
        guard sauber.count > grenze else { return (sauber, false) }
        return (String(sauber.prefix(grenze)).trimmingCharacters(in: leerraum), true)
    }

    /// Der Titel, den eine neue Planung trägt: zugeschnitten wie jede Schranke,
    /// als Rand nur Leerzeichen und Tabulator; leer wird der Ersatzname. Das
    /// Anlegen und die Warnung vor dem gleichen Namen der Sicherungskopie
    /// rechnen mit dieser einen Funktion (E214, R74-01, v75) — bis 1.9.3 sah die
    /// Warnung die Eingabe, die Kopie aber den gekappten Titel.
    static func planungstitel(_ eingabe: String) -> String {
        let titel = zugeschnitten(eingabe, grenze: maxNamenslaenge, leerraum: .whitespaces).text
        return titel.isEmpty ? "Unterrichtsplanung" : titel
    }

    /// Ohne Steuerzeichen: U+0000–U+001F außer Tabulator, Zeilenumbruch und
    /// Wagenrücklauf, dazu U+007F und die Bidi-Steuerzeichen U+202A–U+202E und
    /// U+2066–U+2069, die eine Anzeige umdrehen. Solche Zeichen tragen in einem Titel oder
    /// Kommentar nichts und liefen sonst in Blatt, Druck und Ansicht mit.
    /// Wortgleich in der Ansicht (`ohneSteuerzeichen`); auch von `Statusdatei`
    /// und beim Eingeben benutzt, damit die App nichts schreibt, was ihr Leser
    /// beim nächsten Start bereinigen und melden müsste.
    static func ohneSteuerzeichen(_ wert: String) -> String {
        guard wert.unicodeScalars.contains(where: istSteuerzeichen) else { return wert }
        var aus = String.UnicodeScalarView()
        for zeichen in wert.unicodeScalars where !istSteuerzeichen(zeichen) {
            aus.append(zeichen)
        }
        return String(aus)
    }

    /// Zeilenumbrüche zu Leerzeichen, Mehrfache zu einem: eine Zeile, auch
    /// wenn ein Absatz eingesetzt wurde — Hausaufgabe, Name am Tisch.
    static func einzeilig(_ wert: String) -> String {
        wert.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func istSteuerzeichen(_ zeichen: Unicode.Scalar) -> Bool {
        switch zeichen.value {
        case 0x09, 0x0A, 0x0D: false
        case 0x00...0x1F, 0x7F, 0x202A...0x202E, 0x2066...0x2069: true
        default: false
        }
    }
}

extension String {
    func ersetzen(muster: String, durch ersatz: String) -> String {
        guard let ausdruck = try? NSRegularExpression(pattern: muster) else { return self }
        return ausdruck.stringByReplacingMatches(
            in: self, range: NSRange(startIndex..., in: self), withTemplate: ersatz)
    }
}

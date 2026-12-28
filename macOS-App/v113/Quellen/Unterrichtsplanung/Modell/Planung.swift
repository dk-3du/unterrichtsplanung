// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum Kennwerte {
    static let maxKlassen = 75
    static let dateiTyp = "unterrichtsplanung"
    /// Die Fassung der Planungsdatei, die geschrieben wird — und die einzige,
    /// die gelesen wird: Ältere werden benannt statt mit falschen Farben
    /// geöffnet, neuere nicht gedeutet. Anheben nur bei unverträglichen
    /// Änderungen; ein zusätzliches Feld braucht keinen Sprung.
    static let dateiVersion = 2
    static let wochenStandard = 52
    static let wochenMax = 52
    /// Sitzplan je Klasse: Zeichen je Namenseintrag — ein eigener Festwert, die Ansicht kennt ihn nicht (kein Fall in
    /// `masse_pruefen.py`). Die Zahl der Tische hat seit 2.5.0 keine Grenze mehr (E979); Fassung 1 der Sitzplandatei liest
    /// weiter höchstens 40 (`Sitzplandatei.grenzeFassungEins`, E283).
    static let maxSitzplatzname = 100
    /// Lernendenverwaltung (v80), je Schuljahr — ebenfalls eigene Festwerte
    /// ohne Gegenstück in der Ansicht (A3); geprüft in `LernendenPruefungen`.
    static let maxLernende = 2_000
    static let maxLerngruppen = 200
    // Eine Grenze je Lerngruppe, je Anliegen, je Termin und je Eingabe gibt es seit 2.5.0 nicht mehr (E978); Fassung 1
    // der Jahresdatei liest weiter höchstens 40 (`Lernendendatei.grenzeFassungEins`, E279).
    static let maxLernendenname = 100
    // ── Spaltenbreite: drei Rasten von 210 bis 350 Punkt ──────────────────
    static let spalteMin: Double = 210
    static let spalteMax: Double = 350
    static let spalteStandard: Double = 280
    static let spalteStufen = 3
    static var spalteRaster: Double {
        (spalteMax - spalteMin) / Double(spalteStufen - 1)
    }

    /// Gerastert wird ab dem kleinsten Wert, nicht ab null — sonst träfe das
    /// Runden die Stufen nicht, sobald `spalteMin` kein Vielfaches der
    /// Rasterweite ist.
    static func spalteRasten(_ wert: Double) -> Double {
        let stufe = ((wert - spalteMin) / spalteRaster).rounded()
        return min(spalteMax, max(spalteMin, spalteMin + stufe * spalteRaster))
    }
}

/// Gespeichert wird **nur der Verweis** — Form siehe `Pfade`.
struct Material: Identifiable, Hashable, Sendable {
    var id = UUID()
    var titel: String
    var pfad: String

    var istAbsolut: Bool { Pfade.istAbsolut(pfad) }

    /// Die zwei Hilfen an einem Material der Kachel — an einer Stelle gebildet und wörtlich geprüft. Der volle Pfad
    /// steht darin ohne Steuer- und Bidi-Zeichen; `pfad` selbst bleibt roh, damit die Datei gefunden wird (E1582).
    static func finderHilfe(_ voll: String) -> String { "Im Finder zeigen: " + Pfade.angezeigt(voll) }
    static func oeffnenHilfe(_ voll: String) -> String { "Datei öffnen: " + Pfade.angezeigt(voll) }
}

/// Ein Weblink. `adresse` ist immer eine geprüfte http- oder https-Adresse.
struct Weblink: Identifiable, Hashable, Sendable {
    var id = UUID()
    var titel: String
    var adresse: String
}

struct Klasse: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var fach: String
    var notiz: String
    /// Stelle in `Farbwelt.toene`; `Farbwelt.ohneFarbe` heißt: noch keine.
    var farbe: Int
    /// Von Hand gesetzt — dann zieht die Fachfarbe nicht mehr nach.
    var farbeManuell: Bool
    /// Notenliste, Kursbuch — wie bei den Materialien nur der Pfad.
    var verwaltung: String = ""
    /// Lehrplan, Fachcurriculum — getrennt von der Verwaltungsdatei.
    var curriculum: String = ""
    /// Wo die Leistungen festgehalten werden — eine Datei außerhalb der App,
    /// gemerkt wird nur der Pfad (E662). Jede Zeilenart trägt sie; in der Datei
    /// steht sie nur, wo gesetzt (E709); beim Schuljahreswechsel bleibt sie im
    /// alten Jahr (E710). Nicht zu verwechseln mit den Leistungen der
    /// Lernendenverwaltung (`Leistung`).
    var leistungsdokumentation: String = ""
    /// Unterricht — oder eine der drei Sonderzeilen (v69, E157). Eine
    /// Sonderzeile ist in allem eine Zeile wie jede; nur ihr Titel ist fest,
    /// und sie steht stets unter den Klassen/Kursen (`Planung.zeilenOrdnen`).
    var art: Zeilenart = .unterricht

    var istSonderzeile: Bool { art.istSonderzeile }
    /// Was diese Zeile kann — nach ihrer Art (E161).
    func erlaubt(_ dateiart: Kursdateiart) -> Bool { art.erlaubt(dateiart) }
    var erlaubtSitzplan: Bool { art.erlaubtSitzplan }
    var erlaubtFach: Bool { art.erlaubtFach }

    /// Eine neue Sonderzeile: fester Titel, kein Fach, noch keine Farbe.
    static func sonderzeile(_ art: Zeilenart) -> Klasse {
        Klasse(id: Kennung.neu("k"), name: art.titel, fach: "", notiz: "",
               farbe: Farbwelt.ohneFarbe, farbeManuell: false, art: art)
    }

    var beschriftung: String { name + (fach.isEmpty ? "" : " · " + fach) }
    var hatVerwaltung: Bool { !verwaltung.trimmingCharacters(in: .whitespaces).isEmpty }
    var hatCurriculum: Bool { !curriculum.trimmingCharacters(in: .whitespaces).isEmpty }
    var hatLeistungsdokumentation: Bool { !leistungsdokumentation.trimmingCharacters(in: .whitespaces).isEmpty }

    func pfad(_ art: Kursdateiart) -> String {
        switch art {
        case .verwaltung: verwaltung
        case .curriculum: curriculum
        case .leistungsdokumentation: leistungsdokumentation
        }
    }

    func hat(_ art: Kursdateiart) -> Bool {
        switch art {
        case .verwaltung: hatVerwaltung
        case .curriculum: hatCurriculum
        case .leistungsdokumentation: hatLeistungsdokumentation
        }
    }
}

/// Die Dateien, die an einer Zeile hängen können — gemerkt wird je nur der Pfad.
/// In der Kurszelle und in ⌘K stehen Verwaltungsdatei und Curriculum über dem
/// Sitzplan, die Leistungsdokumentation darunter (E662).
enum Kursdateiart: String, CaseIterable, Identifiable, Sendable {
    case verwaltung, curriculum, leistungsdokumentation

    /// Die Arten über dem Sitzplan, in ihrer Folge.
    static let ueberDemSitzplan: [Kursdateiart] = [.verwaltung, .curriculum]
    /// Die Arten unter dem Sitzplan (E662).
    static let unterDemSitzplan: [Kursdateiart] = [.leistungsdokumentation]
    /// Jede Art, in der Folge der Kurszelle — ohne den Sitzplan dazwischen. Gleich
    /// `allCases`; Kurszelle und ⌘K stellen die Arten über `ueberDemSitzplan` und
    /// `unterDemSitzplan` (v86, AX6, E774).
    static let alle: [Kursdateiart] = ueberDemSitzplan + unterDemSitzplan

    var id: String { rawValue }

    /// Am Satzanfang — in Hilfen, ⌘K und VoiceOver. Die Leistungsdokumentation liegt außerhalb der App und heißt darum
    /// „externe“ (E867, E881); nur das Angebot in der Kurszelle bleibt „+ Leistungsdokumentation“ (E881, Nutzer).
    var beschriftung: String {
        switch self {
        case .verwaltung: "Verwaltung"
        case .curriculum: "Curriculum"
        case .leistungsdokumentation: "Externe Leistungsdokumentation"
        }
    }

    /// Nur am Satzanfang — „Externe Leistungsdokumentation“ (E881, Z-AY6-04); verneint mitten im Satz: `verneint`;
    /// sonst mitten im Satz ausschreiben, wie Tour und Fuß in ⌘K („externe Leistungsdokumentation“, Z-AY6N-02).
    var dateibeschriftung: String {
        switch self {
        case .verwaltung: "Verwaltungsdatei"
        case .curriculum: "Curriculumdatei"
        case .leistungsdokumentation: "Externe Leistungsdokumentation"
        }
    }

    var auswahltitel: String { dateibeschriftung + " wählen" }

    /// Die fertigen Sätze an Kurszelle und ⌘K (E881) — an einer Stelle gebildet und wörtlich geprüft (Z-AY6-01):
    /// „Externe Leistungsdokumentation öffnen: …“ und „… von 7b öffnen“ in der Kurszelle, „… für 7b wählen“ am Angebot,
    /// „…: …“ oder „… zuweisen“ in ⌘K samt VoiceOver. Der Pfad steht in beiden Hilfen ohne Steuer- und Bidi-Zeichen
    /// (F101-03 in ⌘K, E1579 in der Kurszelle); der Leser bereinigt die Pfade der Kursdateien schon.
    func oeffnenHilfe(_ pfad: String) -> String { beschriftung + " öffnen: " + Pfade.angezeigt(pfad) }
    func oeffnenBedienung(_ zeile: String) -> String { "\(beschriftung) von \(zeile) öffnen" }
    func waehlenHilfe(_ zeile: String) -> String { "\(dateibeschriftung) für \(zeile) wählen" }
    /// Der Pfad für die Anzeige ohne Steuer- und Bidi-Zeichen (F101-03).
    func zuweisenHilfe(gesetzt pfad: String?) -> String {
        pfad.map { beschriftung + ": " + Pfade.angezeigt($0) } ?? dateibeschriftung + " zuweisen"
    }
    func zuweisenBedienung(_ zeile: String, gesetzt: Bool) -> String {
        gesetzt ? "\(beschriftung) von \(zeile)" : "\(dateibeschriftung) für \(zeile) zuweisen"
    }

    /// Der Satz an einer Zeile, die diese Art nicht trägt (E161) — die Hilfe in der Kurszelle und in ⌘K und die Meldung
    /// von `erlaubtAnZeile` (mit Punkt) bilden ihn hier (Z-AX6-06): „Für „Vertretungen“ ist keine Curriculumdatei
    /// vorgesehen“.
    func nichtVorgesehen(an zeile: String) -> String { Self.nichtVorgesehen(an: zeile, verneint: verneint) }

    /// Derselbe Satz für alles, was eine Zeile nicht trägt — den Sitzplan in der Kurszelle („kein Sitzplan“), in ⌘K auch
    /// Lerngruppe und Fach (`KlassenDialog.gesperrtHilfe` und Geschwister, geprüft; Z-AX6N-02, -03).
    static func nichtVorgesehen(an zeile: String, verneint: String) -> String {
        "Für „\(zeile)“ ist \(verneint) vorgesehen"
    }

    /// Verneint, mit dem Artikel des Worts — für die Hilfe an einer gesperrten
    /// Zeile: „Für „Vertretungen“ ist keine Curriculumdatei vorgesehen“.
    var verneint: String {
        switch self {
        case .verwaltung: "keine Verwaltungsdatei"
        case .curriculum: "keine Curriculumdatei"
        case .leistungsdokumentation: "keine externe Leistungsdokumentation"
        }
    }

    /// Das Angebot in der Kurszelle, solange nichts hinterlegt ist — „+
    /// Verwaltungsdatei“, „+ Curriculum“ (E34, E35 (b)), „+ Leistungsdokumentation“ (E662).
    var angebot: String {
        switch self {
        case .verwaltung: "+ Verwaltungsdatei"
        case .curriculum: "+ Curriculum"
        case .leistungsdokumentation: "+ Leistungsdokumentation"
        }
    }

    var symbol: String {
        switch self {
        case .verwaltung: Zeichen.kursdatei
        case .curriculum: Zeichen.curriculum
        case .leistungsdokumentation: Zeichen.leistungsdokumentation
        }
    }

    var symbolGesetzt: String {
        switch self {
        case .verwaltung: Zeichen.kursdateiGesetzt
        case .curriculum: Zeichen.curriculumGesetzt
        case .leistungsdokumentation: Zeichen.leistungsdokumentationGesetzt
        }
    }
}

/// Was für Ferien und Sperrzeiten gleichermaßen gilt — einmal geschrieben.
protocol Zeitspanne {
    var von: Tag { get set }
    var bis: Tag { get set }
}

extension Zeitspanne {
    /// „Ende vor Beginn“: überall wirkungslos, weil `tag >= von && tag <= bis`
    /// nie zutrifft. Gelesen wird so ein Zeitraum trotzdem roh — gedreht würde
    /// er nach einem Neustart stillschweigend wirksam (siehe `Planungsdatei`).
    var ungueltig: Bool { von > bis }

    /// Beim Setzen eines Datums zieht das andere mit. Beide Dialoge halten sich
    /// daran: Über die Oberfläche entsteht kein Zeitraum, der nichts bewirkt
    /// und dessen Wirkungslosigkeit nur an einer roten Beschriftung hinge.
    func mitBeginn(_ tag: Tag) -> Self {
        var geaendert = self
        geaendert.von = tag
        if geaendert.bis < tag { geaendert.bis = tag }
        return geaendert
    }

    func mitEnde(_ tag: Tag) -> Self {
        var geaendert = self
        geaendert.bis = tag
        if geaendert.von > tag { geaendert.von = tag }
        return geaendert
    }
}

struct Ferienzeitraum: Identifiable, Hashable, Sendable, Zeitspanne {
    var id: String
    var name: String
    var von: Tag
    var bis: Tag
}

/// Ein Zeitraum, in dem keine Prüfung liegen darf — getrennt von den Ferien:
/// Hier wird unterrichtet, nur nicht geprüft.
struct Sperrzeitraum: Identifiable, Hashable, Sendable, Zeitspanne {
    var id: String
    var name: String
    var von: Tag
    var bis: Tag
    /// Für welche Klassen und Kurse die Sperre gilt. **Leer heißt: für alle**
    /// — dorthin fällt auch eine Sperre zurück, deren Zeilen gelöscht wurden.
    var kurse: [String] = []

    var giltFuerAlle: Bool { kurse.isEmpty }

    func enthaelt(_ tag: Tag) -> Bool { tag >= von && tag <= bis }

    func gilt(fuer klasseId: String) -> Bool { kurse.isEmpty || kurse.contains(klasseId) }

    var abweisung: String {
        "Im Zeitraum vom \(von.deutsch) bis zum \(bis.deutsch) dürfen keine "
        + "Prüfungen eingetragen werden."
    }
}

/// Eine einzeln freigestellte Klasse bzw. ein Kurs in einer einzelnen Woche. Der Schlüssel ist
/// das ISO-Datum des Montags, nicht der Spaltenindex — so übersteht die
/// Markierung eine Verschiebung des Startdatums.
struct FreieZelle: Hashable, Sendable {
    var klasseId: String
    var woche: Tag
}

struct Vorhaben: Identifiable, Hashable, Sendable {
    var id: String
    var klasseId: String
    /// Spaltenindex, 0-basiert.
    var woche: Int
    var titel: String
    var text: String
    var erledigt: Bool
    var materialien: [Material]
    var links: [Weblink]
    /// Klassenarbeit, Test, Klausur.
    var pruefung: Bool = false
    /// Wann geschrieben wird — getrennt von der Woche, die sagt, wann geplant
    /// wird. `nil` heißt: gekennzeichnet, Termin offen.
    var pruefungstag: Tag? = nil
    /// Der Tag, an dem das Vorhaben stattfindet — getrennt vom Prüfungstermin,
    /// weil ein Sperrzeitraum Prüfungen verbietet, nicht den Unterricht.
    var datum: Tag? = nil
    var dringend: Bool = false
    /// Das Vorhaben ist eine Korrektur — die Arbeit nach einer Prüfung.
    /// Gehandhabt wie die Dringlichkeit: ein Schalter, kein Pflichttermin (ein
    /// festes Datum trägt, wer will, in `datum`). Ein Vorhaben ist entweder
    /// Prüfung, Korrektur, Vorbereitung oder Termin (E293, E1075) — Speicher
    /// und Dialog halten das; der Leser setzt Prüfung vor Korrektur, einen
    /// Termin daneben lässt er stehen. Lösen geht immer (E1083, E1086).
    var korrektur: Bool = false
    /// Das Vorhaben ist eine Vorbereitung (v93, E1074, E1075) — gehandhabt wie
    /// die Korrektur: ein Schalter, kein Pflichttermin. Nie zugleich mit
    /// `pruefung` oder `korrektur` (die gehen vor, schon im Leser) und nie mit
    /// einem Termin (Speicher und Blatt halten das); mit `dringend` zusammen.
    /// Aus einer fremden Datei kann sie neben einem Termin stehen: Der Leser
    /// setzt nicht durch, die Zeile über dem Titel zeigt die Vorbereitung statt
    /// des Termins (E1080), das Blatt behält beide (H1-01). Eine Kopie erbt den
    /// Zustand: Die Kopie eines Termins wird ein eigener Termin (H1-02).
    var vorbereitung: Bool = false
    /// Prüfung, Korrektur, Vorbereitung und Termin tragen über dem Titel eine
    /// Zeile — dieselbe Stelle, dieselbe Höhe; es gilt die erste der vier.
    var traegtMarkenzeile: Bool { pruefung || korrektur || vorbereitung || istTermin }

    var istTermin: Bool { !termin.isEmpty }

    /// „Termin · 07:45“ — oder „Termin“ ohne Uhrzeit.
    var terminmarke: String { terminzeit.isEmpty ? "Termin" : "Termin · " + terminzeit }
    /// Notiz aus dem Unterricht — auch in der Ansichtsfassung fürs iPad
    /// geschrieben und über `current_status.json` hereingereicht.
    ///
    /// Getrennt von `text`: Der Text sagt, was **geplant** ist, der Kommentar,
    /// wie es **gelaufen** ist.
    var kommentar: String = ""
    /// Wann `erledigt` oder `kommentar` zuletzt **hier** geändert wurden —
    /// die Vergleichsgröße gegen den Stempel aus der iPad-Ansicht. Leer heißt:
    /// nie angefasst, der hereinkommende Stand gilt.
    var statusGeaendert: String = ""
    /// Das Vorhaben trägt eine Hausaufgabe — ein Merkmal am Vorhaben, kein
    /// anderes Vorhaben. Der Schalter trägt das Zeichen; die Zeile darunter ist
    /// freiwillig und ohne Schalter nie gesetzt.
    var hausaufgabe: Bool = false
    /// Eine Zeile: Was aufgegeben ist („S. 42, Nr. 3–5“). Gemessen wie ein Titel.
    var hausaufgabenText: String = ""
    /// Die Kennung eines Termins der Lernendenverwaltung (E291, E293) — nie ein
    /// Name; leer heißt: kein Termin. Tag, Uhrzeit, Titel und Haken laufen mit
    /// dem Termin synchron (`Terminabgleich`).
    var termin: String = ""
    /// „07:45“ oder leer — nur an einem Termin.
    var terminzeit: String = ""

    var anzeigeTitel: String { titel.isEmpty ? "Ohne Titel" : titel }

    /// „Hausaufgabe“ oder „Hausaufgabe: S. 42“ — ein Wortlaut für Tagesliste,
    /// Bedienungshilfen und Ansicht.
    var hausaufgabenBeschriftung: String {
        hausaufgabenText.isEmpty ? "Hausaufgabe" : "Hausaufgabe: " + hausaufgabenText
    }

    /// Für den Ausdruck, wie „Prüfung · Termin offen“: „Hausaufgabe · S. 42“.
    var hausaufgabenDruckmarke: String {
        hausaufgabenText.isEmpty ? "Hausaufgabe" : "Hausaufgabe · " + hausaufgabenText
    }

    /// Der Wochentag des Vorhabens ist der seines Datums — **kein eigenes
    /// Feld**: Zwei Angaben, die dasselbe sagen, liefen auseinander (Datum an
    /// einem Mittwoch, Wochentag „Fr.“). Im Dialog setzt ein Klick auf „Mi.“
    /// das Datum auf den Mittwoch der gewählten Woche; ein getipptes Datum
    /// kreuzt seinen Wochentag an. `nil` ohne Datum und am Wochenende.
    var wochentag: Wochentag? { datum?.wochentag }

    /// Beim Wechsel in eine andere Woche verfallen Wochentag und Datum: Der
    /// alte Tag läge außerhalb, und dass der Unterricht in der neuen Woche
    /// auf denselben Wochentag fällt, ist nicht anzunehmen. Liefert, ob dabei
    /// ein Datum verfallen ist — die Meldung hängt daran.
    ///
    /// Ein Termin behält seinen Wochentag (E293): Sein Tag wandert mit, denn
    /// Vorhaben und Termin laufen synchron.
    mutating func wocheWechseln(nach neueWoche: Int) -> Bool {
        if istTermin, let tag = datum {
            datum = tag.plus(tage: (neueWoche - woche) * 7)
            woche = neueWoche
            return false
        }
        let verfallen = neueWoche != woche && datum != nil
        woche = neueWoche
        if verfallen { datum = nil }
        return verfallen
    }

    /// Eine Kopie wird neu platziert und neu terminiert: Wochentag und Datum
    /// gehen nicht mit — auch nicht in dieselbe Woche —, und ein Termin auch
    /// nicht: Er hat genau ein Vorhaben. Liefert, ob dabei ein Datum verfallen ist.
    mutating func datumVerwerfen() -> Bool {
        termin = ""
        terminzeit = ""
        guard datum != nil else { return false }
        datum = nil
        return true
    }

    /// Kein Fehler, aber eine Auffälligkeit — die Übersicht weist darauf hin.
    func terminAusserhalb(start: Tag) -> Bool {
        guard pruefung else { return false }
        return liegtAusserhalb(pruefungstag, start: start)
    }

    func datumAusserhalb(start: Tag) -> Bool { liegtAusserhalb(datum, start: start) }

    private func liegtAusserhalb(_ tag: Tag?, start: Tag) -> Bool {
        guard let tag else { return false }
        let montag = start.montagDerWoche.plus(tage: woche * 7)
        return tag < montag || tag > montag.plus(tage: 6)
    }

    /// Die Fassung für eine neue Planung: Der Inhalt bleibt, der
    /// Verlaufszustand nicht. Bewusst als **Voll-Kopie mit ausdrücklichem
    /// Zurücksetzen** gebaut — wie die Kopierwege beim Duplizieren und
    /// Einsetzen: Ein künftiges Feld wandert dann automatisch mit, und jedes
    /// Zurücksetzen steht hier schwarz auf weiß.
    ///
    /// Materialpfade werden über den Basisordner der alten Planung voll
    /// aufgelöst — die neue Planung hat keinen, relativ geführte Verweise
    /// zeigten sonst ins Leere.
    func uebernommen(klasseId neueKlasse: String, woche neueWoche: Int,
                     basis alteBasis: String, kennung: String = Kennung.neu("e")) -> Vorhaben {
        var neu = self
        neu.id = kennung
        neu.klasseId = neueKlasse
        neu.woche = neueWoche
        neu.erledigt = false
        neu.dringend = false
        neu.pruefungstag = nil
        neu.datum = nil
        neu.kommentar = ""
        neu.statusGeaendert = ""
        // Ein Termin gehört zum Schuljahr seiner Jahresdatei.
        neu.termin = ""
        neu.terminzeit = ""
        // `hausaufgabe` und `hausaufgabenText` bleiben: Inhalt wie der Text, kein Verlauf.
        neu.materialien = materialien.map { material in
            var kopie = material
            if !kopie.pfad.isEmpty {
                kopie.pfad = Pfade.vollerPfad(kopie.pfad, basis: alteBasis)
            }
            return kopie
        }
        return neu
    }
}

/// Entspricht Feld für Feld der JSON-Datei der Web-Fassung, damit sich beide
/// dieselben Dateien teilen.
struct Planung: Hashable, Sendable {
    var titel: String
    var erstellt: String
    var geaendert: String
    var basis: String
    var start: Tag
    var wochen: Int
    /// Von Hand gesetzt beim Anlegen: Die 1. Schulwoche ist die Kalenderwoche,
    /// in die dieser Tag fällt. `nil` (ältere Dateien) heißt: Die Zählung
    /// leitet sich her — siehe `schulwochen`.
    var ersterSchultag: Tag? = nil
    /// Ganze Wochen, die von Hand als unterrichtsfrei geführt werden.
    var frei: Set<Tag>
    var ferien: [Ferienzeitraum]
    /// Fachschlüssel → Tonschlüssel, **nur ausdrücklich festgelegte Farben**.
    /// Alles Übrige leitet sich aus den Zeilen ab: `fachfarbenWirksam()`.
    var fachfarben: [String: String]
    var klassen: [Klasse]
    var zellenfrei: Set<FreieZelle>
    var eintraege: [Vorhaben]
    /// Zeiträume, in denen keine Prüfung liegen darf.
    var sperrzeiten: [Sperrzeitraum] = []
    /// Der regelmäßige Unterricht je Wochentag (3.0.0). Aus ihm folgen die Unterrichtstage jeder Zeile (E2261).
    var stundenplan = Stundenplan()

    static func leer(titel: String, start: Tag, wochen: Int, basis: String,
                     klassen: [Klasse], fachfarben: [String: String],
                     ersterSchultag: Tag? = nil) -> Planung {
        let jetzt = Zeitrechnung.jetztAlsZeitstempel()
        var neue = Planung(titel: titel, erstellt: jetzt, geaendert: jetzt, basis: basis,
                           start: start.montagDerWoche, wochen: wochen,
                           ersterSchultag: ersterSchultag, frei: [], ferien: [],
                           fachfarben: fachfarben, klassen: klassen, zellenfrei: [], eintraege: [],
                           sperrzeiten: [])
        neue.farbenVervollstaendigen()
        neue.zeilenOrdnen()
        return neue
    }

    // ── Sonderzeilen (E157) ───────────────────────────────────────────────

    /// Sonderzeilen stehen stets unter den Klassen/Kursen in fester Folge;
    /// innerhalb der Unterrichtszeilen — und innerhalb derselben Art — bleibt
    /// die Reihenfolge, wie sie war. Umgestellt wird, nie neu angelegt: Die
    /// Kennungen und damit Vorhaben, Sperren und Sitzpläne wandern mit.
    static func geordnet(_ zeilen: [Klasse]) -> [Klasse] {
        zeilen.enumerated()
            .sorted { ($0.element.art.rang, $0.offset) < ($1.element.art.rang, $1.offset) }
            .map(\.element)
    }

    /// Nach jeder Änderung an der Liste — der Leser ruft es ebenso.
    mutating func zeilenOrdnen() { klassen = Self.geordnet(klassen) }

    func hatSonderzeile(_ art: Zeilenart) -> Bool { klassen.contains { $0.art == art } }

    /// Wie viele Zeilen Unterricht sind — dort endet die freie Reihenfolge;
    /// eine neue Klasse wird an dieser Stelle eingefügt, nicht angehängt.
    var unterrichtszeilen: Int { klassen.count { !$0.istSonderzeile } }
    var sonderzeilenzahl: Int { klassen.count - unterrichtszeilen }

    /// Was beim Anlegen aus der bisherigen Planung übernommen werden soll: die
    /// Zeile (Klasse/Kurs und Fach) — wahlweise samt allen zugehörigen Vorhaben.
    struct Uebernahmewunsch: Hashable, Sendable {
        var klasse: Klasse
        var mitVorhaben: Bool
    }

    /// Was die Übernahme ergeben hat — für die Meldung an die Nutzenden.
    struct Uebernahmebilanz: Hashable, Sendable {
        var klassen = 0
        var vorhaben = 0
        /// Vorhaben ohne Schulwoche (volle Ferienwoche, vor Schulbeginn) oder
        /// mit einer Schulwoche jenseits der neuen Planung.
        var uebergangen = 0
        /// Alte Klassen-Kennung → neue, für jede aufgenommene Zeile: Der
        /// Sitzplan folgt seiner Klasse in die neue Planung.
        var zuordnung: [String: String] = [:]
    }

    /// Eine neue Planung samt Übernahme aus der bisherigen — rein gerechnet,
    /// damit prüfbar. Übernommene Zeilen behalten Farbe, Notiz, Verwaltungsdatei
    /// und Curriculum (Verweise voll aufgelöst über den alten Basisordner), nicht
    /// aber die Leistungsdokumentation, die zum alten Jahr gehört (E710), und nicht
    /// ihre Einträge im Stundenplan: Der Stundenplan ist jedes Jahr ein neuer (E2266). Das
    /// Zeitraster und die Regel für A- und B-Wochen gelten weiter, auch ohne übernommene Zeile. Sie
    /// bekommen eigene Kennungen; was übernommene Vorhaben behalten und was nicht,
    /// steht bei `Vorhaben.uebernommen`. Eingeordnet werden sie nach ihrer
    /// **Schulwoche**: Das Vorhaben der 5. Schulwoche der alten Planung liegt
    /// in der 5. zählbaren Woche der neuen — verankert an deren erstem
    /// Schultag (der Anlege-Dialog übergibt immer einen). `ersterSchultag`
    /// darf hier trotzdem auf `nil` vorbelegen: nil ist ein gültiger Zustand
    /// (hergeleitete Zählung, siehe `schulwochen`), und der einzige
    /// Produktiv-Zugang `Planungsspeicher.neuePlanung` erzwingt die Angabe.
    /// Die angezeigte Zählung richtet sich nach später eingetragenen Ferien.
    static func mitUebernahme(titel: String, start: Tag, wochen: Int, basis: String,
                              klassen: [Klasse], fachfarben: [String: String],
                              ersterSchultag: Tag? = nil,
                              von alte: Planung?, uebernahme: [Uebernahmewunsch],
                              quelle: (String) -> String = { Kennung.neu($0) })
        -> (planung: Planung, bilanz: Uebernahmebilanz) {

        // Jede Zeile höchstens einmal — sonst Doppelzeile samt doppelter Vorhaben.
        var gesehen = Set<String>()
        let wuensche = alte == nil ? [] : uebernahme.filter { gesehen.insert($0.klasse.id).inserted }

        var zuordnung: [String: String] = [:]   // alte Klassen-Kennung → neue
        var uebernommene: [Klasse] = []
        var vergeben = Set(klassen.map(\.id))
        for wunsch in wuensche {
            var kopie = wunsch.klasse
            repeat { kopie.id = Kennung.neu("k") } while vergeben.contains(kopie.id)
            vergeben.insert(kopie.id)
            if !kopie.verwaltung.isEmpty {
                kopie.verwaltung = Pfade.vollerPfad(kopie.verwaltung, basis: alte?.basis ?? "")
            }
            if !kopie.curriculum.isEmpty {
                kopie.curriculum = Pfade.vollerPfad(kopie.curriculum, basis: alte?.basis ?? "")
            }
            // Die Leistungen des alten Jahres bleiben dort (E710): im neuen leer.
            kopie.leistungsdokumentation = ""
            zuordnung[wunsch.klasse.id] = kopie.id
            uebernommene.append(kopie)
        }

        var neue = leer(titel: titel, start: start, wochen: wochen, basis: basis,
                        klassen: Array((klassen + uebernommene).prefix(Kennwerte.maxKlassen)),
                        fachfarben: fachfarben, ersterSchultag: ersterSchultag)
        if let bisher = alte?.stundenplan {
            neue.stundenplan.stunden = bisher.stunden
            neue.stundenplan.wechsel = bisher.wechsel
            // Die erste A-Woche des alten Jahres sagt nichts über das neue.
            if case .fortlaufend = bisher.wechsel {
                neue.stundenplan.wechsel = .fortlaufend(ersteAWoche: neue.ersteAWocheVorbelegt)
            }
        }
        var bilanz = Uebernahmebilanz()
        guard let alte, !wuensche.isEmpty else { return (neue, bilanz) }

        let aufgenommen = Set(neue.klassen.map(\.id))
        bilanz.klassen = uebernommene.count { aufgenommen.contains($0.id) }
        bilanz.zuordnung = zuordnung.filter { aufgenommen.contains($0.value) }

        let alteSchulwochen = alte.wochenstand().schulwochen
        // Schulwoche → Spaltenindex der neuen Planung.
        var ziel: [Int: Int] = [:]
        for (stelle, sw) in neue.wochenstand().schulwochen.enumerated() {
            if let sw { ziel[sw] = stelle }
        }

        var belegt = Set<String>()
        for wunsch in wuensche where wunsch.mitVorhaben {
            guard let neueKennung = zuordnung[wunsch.klasse.id] else { continue }
            let eigene = alte.eintraege.filter { $0.klasseId == wunsch.klasse.id }
            guard aufgenommen.contains(neueKennung) else {
                bilanz.uebergangen += eigene.count
                continue
            }
            for alt in eigene {
                guard alteSchulwochen.indices.contains(alt.woche),
                      let schulwoche = alteSchulwochen[alt.woche],
                      let zielWoche = ziel[schulwoche] else {
                    bilanz.uebergangen += 1
                    continue
                }
                neue.eintraege.append(alt.uebernommen(klasseId: neueKennung,
                                                      woche: zielWoche, basis: alte.basis,
                                                      kennung: Kennung.neu("e", belegt: &belegt, quelle: quelle)))
                bilanz.vorhaben += 1
            }
        }
        return (neue, bilanz)
    }

    var wochenListe: [Woche] { Tag.wochenListe(start: start, anzahl: wochen) }

    func klasse(_ id: String) -> Klasse? { klassen.first { $0.id == id } }

    /// Der Sperrzeitraum, der dieser Klasse bzw. diesem Kurs an diesem Tag im
    /// Weg steht. Die Zeile ist Pflichtangabe: Eine Sperre kann schulweit oder
    /// nur für einzelne Klassen/Kurse gelten.
    func sperre(am tag: Tag, fuer klasseId: String) -> Sperrzeitraum? {
        sperrzeiten.first { !$0.ungueltig && $0.enthaelt(tag) && $0.gilt(fuer: klasseId) }
    }

    func vorhaben(klasse: String, woche: Int) -> [Vorhaben] {
        eintraege.filter { $0.klasseId == klasse && $0.woche == woche }
    }

    func anzahlVorhaben(klasse: String) -> Int {
        eintraege.count { $0.klasseId == klasse }
    }

    /// Nur erste und letzte Spalte werden gebaut — die ganze Wochenliste hieße
    /// 52 Kalenderrechnungen je Tastendruck im Suchfeld.
    var kennzahlen: String {
        guard wochen > 0 else { return "—" }
        let ersterMontag = start.montagDerWoche
        let erste = Woche(nummer: 0, montag: ersterMontag)
        let letzte = wochen == 1
            ? erste
            : Woche(nummer: wochen - 1, montag: ersterMontag.plus(tage: (wochen - 1) * 7))
        return "KW \(erste.kw)/\(erste.jahr) – KW \(letzte.kw)/\(letzte.jahr)"
            + " · \(wochen) \(wochen == 1 ? "Woche" : "Wochen")"
            + " · \(unterrichtszeilen) \(unterrichtszeilen == 1 ? "Klasse/Kurs" : "Klassen/Kurse")"
            + " · \(eintraege.count) Vorhaben"
    }
}

// ── Farbvergabe ───────────────────────────────────────────────────────────

extension Planung {

    /// Wie oft jede Farbe vorkommt — festgelegte Fachfarben und Zeilen zusammen.
    var farbnutzung: [Int: Int] {
        var zaehler: [Int: Int] = [:]
        for wert in fachfarben.values {
            if let stelle = Farbwelt.stelle(wert) { zaehler[stelle, default: 0] += 1 }
        }
        for klasse in klassen where Farbwelt.istGueltig(klasse.farbe) {
            zaehler[klasse.farbe, default: 0] += 1
        }
        return zaehler
    }

    /// **Die eine Regel:** Die Farbe eines Fachs ist die festgelegte — sonst
    /// die seiner ersten Zeile, die sie nicht von Hand trägt. Nichts trägt ein
    /// Fach nach; deshalb bleibt keine Farbe an einem Fach hängen, das es nicht
    /// mehr gibt. `ohneZeile` blendet die Zeile aus, über die gerade entschieden
    /// wird — sie soll ihre eigene Fachfarbe nicht bestimmen.
    func fachfarbenWirksam(ohneZeile ausgeblendet: Int? = nil) -> [String: Int] {
        var karte: [String: Int] = [:]
        for (stelle, klasse) in klassen.enumerated()
        where stelle != ausgeblendet && !klasse.farbeManuell && Farbwelt.istGueltig(klasse.farbe) {
            let schluessel = Farbwelt.fachSchluessel(klasse.fach)
            guard !schluessel.isEmpty, karte[schluessel] == nil else { continue }
            karte[schluessel] = klasse.farbe
        }
        for (schluessel, wert) in fachfarben {
            if let stelle = Farbwelt.stelle(wert) { karte[schluessel] = stelle }
        }
        return karte
    }

    /// Die Farbe, der die Zeilen eines Fachs folgen.
    func fachfarbe(_ fach: String) -> Int? {
        fachfarbenWirksam()[Farbwelt.fachSchluessel(fach)]
    }

    /// Ob die Planung dieses Fach schon kennt — festgelegt oder an einer Zeile.
    /// Eine Frage nach dem Namen, nicht nach der Farbe: Nach einer Farbe zu
    /// fragen überginge ein Fach, dessen Zeilen alle von Hand gefärbt sind.
    func kenntFach(_ fach: String) -> Bool {
        let schluessel = Farbwelt.fachSchluessel(fach)
        guard !schluessel.isEmpty else { return false }
        return fachfarben[schluessel] != nil
            || klassen.contains { Farbwelt.fachSchluessel($0.fach) == schluessel }
    }

    /// Jede Zeile bekommt eine Farbe: die ihres Fachs, sonst die nächste freie.
    /// Wortgleich in der Ansichtsfassung.
    mutating func farbenVervollstaendigen() {
        var karte = fachfarbenWirksam()
        var nutzung = farbnutzung
        for stelle in klassen.indices where !Farbwelt.istGueltig(klassen[stelle].farbe) {
            let schluessel = Farbwelt.fachSchluessel(klassen[stelle].fach)
            let farbe = karte[schluessel] ?? Farbwelt.naechsteFreieFarbe(nutzung)
            klassen[stelle].farbe = farbe
            nutzung[farbe, default: 0] += 1
            if !schluessel.isEmpty, !klassen[stelle].farbeManuell, karte[schluessel] == nil {
                karte[schluessel] = farbe
            }
        }
    }

    /// Nach einer Änderung an einer Zeile: Die Zeile folgt der Farbe ihres Fachs.
    /// Bestimmt sie diese selbst, trägt sie aber noch die eines anderen Fachs,
    /// weicht sie aus — sonst sähen zwei Fächer gleich aus.
    mutating func farbeNachziehen(zeile stelle: Int) {
        guard klassen.indices.contains(stelle), !klassen[stelle].farbeManuell else { return }
        let schluessel = Farbwelt.fachSchluessel(klassen[stelle].fach)
        let karte = fachfarbenWirksam(ohneZeile: stelle)
        if let farbe = karte[schluessel] {
            klassen[stelle].farbe = farbe
            return
        }
        let eigene = klassen[stelle].farbe
        let fremd = !schluessel.isEmpty && karte.values.contains(eigene)
        if !Farbwelt.istGueltig(eigene) || fremd {
            klassen[stelle].farbe = Farbwelt.naechsteFreieFarbe(farbnutzung)
        }
    }
}

// ── Zellenverzeichnis ─────────────────────────────────────────────────────

/// Die Vorhaben einer Planung, nach Klasse/Kurs und Woche vorsortiert —
/// `Planung.vorhaben(klasse:woche:)` geht je Frage die ganze Liste durch.
struct Zellenverzeichnis {
    private let nachKurs: [String: [Int: [Vorhaben]]]

    init(_ planung: Planung) {
        var karte: [String: [Int: [Vorhaben]]] = [:]
        for eintrag in planung.eintraege {
            karte[eintrag.klasseId, default: [:]][eintrag.woche, default: []].append(eintrag)
        }
        nachKurs = karte
    }

    subscript(klasse: String, woche: Int) -> [Vorhaben] { nachKurs[klasse]?[woche] ?? [] }

    func kurs(_ klasse: String) -> [Int: [Vorhaben]] { nachKurs[klasse] ?? [:] }
}

// ── Kennungen ─────────────────────────────────────────────────────────────

enum Kennung {
    /// Vorsatz, Zeitanteil, Zufallsanteil — eindeutig genug fürs Zusammenführen.
    static func neu(_ vorsatz: String) -> String {
        let zeit = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
        let zeichen = "abcdefghijklmnopqrstuvwxyz0123456789"
        let zufall = String((0..<5).map { _ in zeichen.randomElement() ?? "0" })
        return "\(vorsatz)-\(zeit)-\(zufall)"
    }

    /// Eine Kennung, die unter `belegt` noch nicht vorkommt, und dort gleich vermerkt. Wer mehrere auf einmal vergibt,
    /// nimmt diese: Innerhalb derselben Millisekunde trennt nur der Zufallsanteil, und bei Hunderten reicht er nicht
    /// immer (G110-20).
    static func neu(_ vorsatz: String, belegt: inout Set<String>,
                    quelle: (String) -> String = { Kennung.neu($0) }) -> String {
        var id = quelle(vorsatz)
        while !belegt.insert(id).inserted { id = quelle(vorsatz) }
        return id
    }

    /// Das Muster einer Kennung in Planung und Status: ASCII-Buchstaben und
    /// Ziffern, dazu Bindestrich, Unterstrich, Punkt und Doppelpunkt ab dem
    /// zweiten Zeichen; 1 bis `Planungsdatei.maxKennungslaenge` Zeichen. Eine
    /// Kennung ist Struktur, kein Text — was nicht passt, bekommt beim Lesen
    /// eine neue. Wortgleich in der Ansicht (`kennungGueltig`).
    static func istGueltig(_ wert: String) -> Bool {
        let zeichen = wert.unicodeScalars
        guard !zeichen.isEmpty, zeichen.count <= Planungsdatei.maxKennungslaenge else {
            return false
        }
        for (stelle, z) in zeichen.enumerated() {
            switch z.value {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A: continue
            // Bindestrich, Unterstrich, Punkt, Doppelpunkt — nicht am Anfang.
            case 0x2D, 0x5F, 0x2E, 0x3A: if stelle > 0 { continue } else { return false }
            default: return false
            }
        }
        return true
    }

    /// Ordnet nach Unicode-Codepunkten, wie `nachCodepunkten` in der Ansicht —
    /// Swifts `<` auf `String` ordnet nach kanonischer Form und träfe bei
    /// nicht normalisierten Schlüsseln eine andere Reihenfolge.
    static func nachCodepunkten(_ a: String, _ b: String) -> Bool {
        a.unicodeScalars.lexicographicallyPrecedes(b.unicodeScalars) { $0.value < $1.value }
    }
}

// ── Die Art einer Zeile ───────────────────────────────────────────────────

/// Unterricht — eine Klasse oder ein Kurs — oder eine der drei Sonderzeilen
/// „Klassenleitung“, „Weiteres“, „Vertretungen“ (v69, E157). Bis v68 behalf
/// sich der Autor mit gewöhnlichen Zeilen als Ersatz; jetzt ist die Zeile durch
/// ihre Art eindeutig. In der Datei heißt das Feld `art`; **fehlend oder
/// unbekannt heißt Unterricht**, damit jede Datei bis v68 unverändert lädt und
/// eine v68-Ansicht eine v69-Datei weiter richtig zeigt. Die Ansicht liest
/// wortgleich (`leser_pruefen.py`).
enum Zeilenart: String, CaseIterable, Sendable {
    case unterricht, klassenleitung, weiteres, vertretungen

    /// Die drei Sonderzeilen in der Folge, in der sie im Raster stehen.
    static let sonderzeilen: [Zeilenart] = [.klassenleitung, .weiteres, .vertretungen]

    /// Der feste Titel einer Sonderzeile; Unterricht hat keinen.
    var titel: String {
        switch self {
        case .unterricht: ""
        case .klassenleitung: "Klassenleitung"
        case .weiteres: "Weiteres"
        case .vertretungen: "Vertretungen"
        }
    }

    var istSonderzeile: Bool { self != .unterricht }

    /// Was eine Zeile dieser Art kann (E161, Nutzer 17.09.2026): Klassenleitung
    /// und Weiteres tragen eine Verwaltungsdatei, kein Curriculum und keinen
    /// Sitzplan; Vertretungen nichts davon. Unterricht kann alles. Vorhaben,
    /// Termine, Sperren, Fach, Farbe, Notiz und die Leistungsdokumentation (E662)
    /// hat jede Zeile. `erlaubt(.verwaltung)` heißt zugleich: Die Zeile kann eine
    /// Lerngruppe tragen.
    func erlaubt(_ art: Kursdateiart) -> Bool {
        switch (self, art) {
        case (.unterricht, _), (_, .leistungsdokumentation): true
        case (.klassenleitung, .verwaltung), (.weiteres, .verwaltung): true
        default: false
        }
    }

    var erlaubtSitzplan: Bool { self == .unterricht }

    /// Ein Fach trägt nur, was eine Lerngruppe hat: Unterricht und die
    /// Klassenleitung (dort die Klasse, etwa „7a“). Weiteres und Vertretungen
    /// berühren verschiedene Lerngruppen — kein Fach (Nutzer, 17.09.2026).
    var erlaubtFach: Bool { self == .unterricht || self == .klassenleitung }

    /// Unterricht 0, dann die feste Folge — der Schlüssel der Ordnung.
    var rang: Int { Self.sonderzeilen.firstIndex(of: self).map { $0 + 1 } ?? 0 }

    /// Aus der Datei: genau der Schlüssel, sonst Unterricht.
    static func lesen(_ roh: Any?) -> Zeilenart {
        (roh as? String).flatMap(Zeilenart.init(rawValue:)) ?? .unterricht
    }
}

// ── Standarddatensatz ─────────────────────────────────────────────────────

/// Eine Liste erfundener Klassen und Kurse für die Prüfungen. Die App selbst zeigt sie nirgends.
enum Standardkurse {
    static let liste: [(name: String, fach: String)] = [
        ("5a", "Biologie"),
        ("5c", "Biologie"),
        ("10b", "Biologie"),
        ("10b", "Geographie"),
        ("10b", "Mathematik"),
        ("8c", "Mathematik"),
        ("9d", "Chemie"),
        ("7d", "WPU Astronomie"),
        ("8a", "WPU Astronomie"),
        ("7c", "Mathematik"),
        ("9a", "Mathematik"),
        ("9c", "Mathematik"),
        ("AG", "Schul-Imkerei"),
    ]

    /// Ohne Farbe: Erst in einer Planung ist bekannt, welche schon vergeben
    /// sind — `farbenVervollstaendigen()` holt das nach.
    /// `sonderzeilen` folgen danach. Alle entstehen zugleich, darum gleichen sie ihre Kennungen untereinander ab (BY-R-06).
    static func aufbauen(_ roh: [(name: String, fach: String)], sonderzeilen: [Zeilenart] = [],
                         quelle: (String) -> String = { Kennung.neu($0) }) -> [Klasse] {
        var belegt = Set<String>()
        let zeilen = roh.prefix(Kennwerte.maxKlassen).map { eintrag in
            let name = eintrag.name.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Ohne Bezeichnung" : eintrag.name.trimmingCharacters(in: .whitespaces)
            return Klasse(id: Kennung.neu("k", belegt: &belegt, quelle: quelle), name: name,
                          fach: eintrag.fach.trimmingCharacters(in: .whitespaces), notiz: "",
                          farbe: Farbwelt.ohneFarbe, farbeManuell: false)
        }
        return zeilen + sonderzeilen.map { art in
            var zeile = Klasse.sonderzeile(art)
            zeile.id = Kennung.neu("k", belegt: &belegt, quelle: quelle)
            return zeile
        }
    }
}

// ── Eingabezeilen ─────────────────────────────────────────────────────────

/// Je Zeile eine Klasse oder ein Kurs; ein Fach lässt sich mit „ – “ anhängen.
/// Die Leerzeichen um den Strich sind Pflicht — sonst bräche „AG – Schul-Imkerei“
/// falsch, und „7a-Sport“ verlöre seinen Bindestrich.
enum Kurszeilen {
    struct Fehler: Identifiable, Hashable, Sendable {
        var id: Int { nummer }
        let nummer: Int
        let zeile: String
        let grund: String
    }

    struct Ergebnis: Sendable {
        var kurse: [(name: String, fach: String)] = []
        var fehler: [Fehler] = []
    }

    private static let zeilenmuster = Zeilenmuster()
    private static let strichVorn = Muster(#"^[-–](\s|$)"#)
    private static let strichHinten = Muster(#"(\s|^)[-–]$"#)

    /// Eigener Halter, damit die übersetzte Form geteilt werden kann, ohne die
    /// Nebenläufigkeitsprüfung zu umgehen.
    private struct Zeilenmuster: @unchecked Sendable {
        let ausdruck = try? NSRegularExpression(pattern: #"^(.+?)\s+[-–]\s+(.+)$"#)
    }

    static func pruefen(_ text: String) -> Ergebnis {
        var ergebnis = Ergebnis()
        for (stelle, roh) in text.components(separatedBy: "\n").enumerated() {
            // .whitespacesAndNewlines wegen des \r aus Windows-Text.
            let zeile = roh.trimmingCharacters(in: .whitespacesAndNewlines)
            if zeile.isEmpty { continue }

            let bereich = NSRange(zeile.startIndex..., in: zeile)
            if let treffer = zeilenmuster.ausdruck?.firstMatch(in: zeile, range: bereich),
               let ersterBereich = Range(treffer.range(at: 1), in: zeile),
               let zweiterBereich = Range(treffer.range(at: 2), in: zeile) {
                let name = String(zeile[ersterBereich])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let fach = String(zeile[zweiterBereich])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                ergebnis.kurse.append((name, fach))
                continue
            }

            if strichVorn.trifft(zeile) {
                ergebnis.fehler.append(Fehler(
                    nummer: stelle + 1, zeile: zeile,
                    grund: "Vor dem Strich fehlt die Klasse bzw. der Kurs."))
                continue
            }
            if strichHinten.trifft(zeile) {
                ergebnis.fehler.append(Fehler(
                    nummer: stelle + 1, zeile: zeile,
                    grund: "Nach dem Strich fehlt das Fach. Ohne Fach genügt die "
                         + "Klasse bzw. der Kurs allein."))
                continue
            }

            ergebnis.kurse.append((zeile, ""))
        }
        return ergebnis
    }
}

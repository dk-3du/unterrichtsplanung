// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import LocalAuthentication
import Observation

struct Meldung: Identifiable, Sendable {
    enum Art: Sendable { case hinweis, warnung }
    let id = UUID()
    let text: String
    let art: Art

    /// V7 an der Wurzel (F103-07; V-BP4-7, E1949): Der Text verliert Steuer- und Richtungszeichen, wenn die Meldung
    /// entsteht. Zeilenumbruch und Tabulator bleiben. Einen Weg daran vorbei gibt es nicht.
    init(text: String, art: Art) {
        self.text = Planungsdatei.ohneSteuerzeichen(text)
        self.art = art
    }
}

/// Wo eine Rückfrage erscheinen muss. Ein Fenster trägt nur ein Blatt: Aus
/// einem Dialog heraus muss sie an diesem hängen, sonst bleibt sie unsichtbar.
enum Rueckfrageort: Sendable, Hashable {
    case hauptansicht, klassen, einstellungen, vorhaben, verschluesselung, sitzplan, lernende, neuePlanung
    /// Ein Bogen auf dem Blatt „Lernende“ (Import, Maßnahme/Termin, Zeilen wählen, Rückmeldungsliste, seit v96 auch die
    /// Unterblätter der Lerngruppe und der Mitteilungen samt „Einzelne …“) — dort sichtbar, wo er zuoberst steht.
    case bogen
}

struct Rueckfrage: Identifiable {
    let id = UUID()
    /// Ohne Steuer- und Richtungszeichen: Der Initialisierer unten bereinigt ihn (V7, E1852; V-BP4-7, E1949).
    let text: String
    let bestaetigung: String
    var gefahr: Bool = false
    var ort: Rueckfrageort = .hauptansicht
    /// Beschriftung des zweiten Knopfs — „Abbrechen“, oder eine zweite
    /// Antwort, die selbst etwas tut (E43: „Beiseitelegen“).
    var ablehnung: String = "Abbrechen"
    var beiAblehnung: (@MainActor () -> Void)? = nil
    /// Ein dritter Knopf, der selbst etwas tut — neben „Abbrechen“ (E275:
    /// „Verschlüsselung einrichten …“).
    var weitere: String? = nil
    /// Der dritte Knopf ebenfalls rot (Rolle destruktiv) — wo er so endgültig ist wie die Bestätigung (E894).
    var weitereGefahr = false
    /// Die Bestätigung steht über dem dritten Knopf statt darunter (E894) — nur, wo sie gesetzt ist.
    var bestaetigungZuerst = false
    /// A5 (F103-09 Teil 4, E1862) mit N1 (E1893): Die zweite Antwort trägt nicht die Rolle „Abbrechen“ — ⎋ wählt
    /// nichts, und die Frage bleibt stehen, bis jemand klickt. Die Bestätigung wird dann zuerst erklärt und bleibt
    /// der Standardknopf (⏎). Nur die Rückfrage zu Sitzplänen im Klartext setzt es: ⎋ legte dort sonst Sitzpläne mit
    /// den Namen der Lernenden im Klartext beiseite. Nur für Fragen mit genau zwei Knöpfen (`fragen` sichert es zu,
    /// Z-BP3C-05): Ein dritter Knopf würde nicht gezeichnet, und ohne zweite Antwort wirkte das Feld nicht. Mit
    /// `gefahr` ist nicht gemessen, ob die Bestätigung der Standardknopf bleibt.
    var ohneAbbrechen = false
    var beiWeitere: (@MainActor () -> Void)? = nil
    /// Die Überschrift des Meldungsfensters (E2017): Mit nur einem Knopf fragt es nichts und heißt „Hinweis“ (W3-06),
    /// sonst „Rückfrage“. Bis 2.9.7 hieß jedes Fenster „Rückfrage“.
    var ueberschrift: String { ablehnung.isEmpty ? "Hinweis" : "Rückfrage" }
    /// Was ein Beenden per AppleScript als Grund meldet, wenn es diese Frage stellte —
    /// stand sie schon, gilt der allgemeine Satz. Nur die Verlustfrage setzt es (Z14c3-07, E327).
    var skriptgrund: String? = nil
    let handlung: @MainActor () -> Void

    /// Von Hand statt vom Übersetzer, damit der Text beim Entstehen bereinigt wird (V7 an der Wurzel; V-BP4-7, E1949).
    /// Reihenfolge und Vorgaben wie die Felder oben; Absätze im Text bleiben.
    init(text: String, bestaetigung: String, gefahr: Bool = false, ort: Rueckfrageort = .hauptansicht,
         ablehnung: String = "Abbrechen", beiAblehnung: (@MainActor () -> Void)? = nil, weitere: String? = nil,
         weitereGefahr: Bool = false, bestaetigungZuerst: Bool = false, ohneAbbrechen: Bool = false,
         beiWeitere: (@MainActor () -> Void)? = nil, skriptgrund: String? = nil,
         handlung: @escaping @MainActor () -> Void) {
        self.text = Planungsdatei.ohneSteuerzeichen(text)
        self.bestaetigung = bestaetigung
        self.gefahr = gefahr
        self.ort = ort
        self.ablehnung = ablehnung
        self.beiAblehnung = beiAblehnung
        self.weitere = weitere
        self.weitereGefahr = weitereGefahr
        self.bestaetigungZuerst = bestaetigungZuerst
        self.ohneAbbrechen = ohneAbbrechen
        self.beiWeitere = beiWeitere
        self.skriptgrund = skriptgrund
        self.handlung = handlung
    }
}

struct Rastersprung: Equatable {
    let id = UUID()
    let woche: Int
}

struct Zellenort: Hashable, Sendable {
    let klasse: String
    let woche: Int
}

/// Der Inhalt der Zwischenablage. Beim Verschieben bleiben die Vorhaben
/// zunächst stehen — erst das Einfügen versetzt sie.
struct Ablageinhalt: Sendable {
    let vorhaben: [Vorhaben]
    let verschieben: Bool
}

/// Wofür die Farbwahl offen ist: für eine einzelne Zeile — oder für ein Fach,
/// dessen Farbe alle seine Zeilen tragen.
struct Farbwahlziel: Identifiable, Hashable {
    let id = UUID()
    let klasseId: String?
    let fach: String?

    static func kurs(_ id: String) -> Farbwahlziel {
        Farbwahlziel(klasseId: id, fach: nil)
    }

    static func fach(_ schluessel: String) -> Farbwahlziel {
        Farbwahlziel(klasseId: nil, fach: schluessel)
    }
}

/// Welcher Dialog gerade offen ist. Nur einer zugleich.
enum Dialogfenster: String, Identifiable {
    case neuePlanung, ersteinrichtung, klassen, ferien, pruefungen, heute, einstellungen, hilfe
    /// Die Freigabe beim Start und die Einrichtung der Verschlüsselung.
    case entsperren, verschluesselung
    /// Das Angebot der Tour nach der ersten Planung.
    case tour
    /// Ein neueres Release — und die einmalige Frage nach der Prüfung für
    /// Planungen, die es vor dieser Frage schon gab.
    case update, updateNachfrage
    /// Die einmalige Frage nach der Materialliste von 3ducation.org für
    /// Planungen, die es vor dieser Frage schon gab (v71, E176).
    case materialNachfrage
    /// Die Nachwahl im Sandbox: bisher genutzte Ordner einmal neu wählen.
    case nachwahl
    /// Der Sitzplan-Editor — für die Klasse in `sitzplanKlasse`.
    case sitzplan
    /// Die Lernendenverwaltung des laufenden Schuljahrs (v80) — nur mit
    /// eingeschalteter Verschlüsselung (E249).
    case lernende
    /// Der einmalige Hinweis gegen den Rückweg auf eine Vorversion (v80, E286, E297).
    case rueckwegHinweis
    /// ⌘O mit einer Planung anderer Herkunft: archivieren und öffnen, mit der
    /// Wahl der Lerngruppen wie bei „Neue Planung“ (E277, E305).
    case schuljahrOeffnen
    var id: String { rawValue }
}

/// Was das Blatt „Neues Schuljahr öffnen“ braucht (E305): Wer geöffnet wird,
/// was bisher galt, welche Lerngruppen mitkommen (E657) — und das Öffnen selbst.
/// Dazu, was Hochstufen und Zuordnen brauchen (E307–E311): die Schuljahre,
/// die Stufen dazwischen, die Zeilen der geöffneten Planung und je Gruppe die
/// übernommenen Zeilen (E277, E650).
struct Schuljahrwechsel {
    struct Vorgabe {
        let bisherigesSchuljahr: String
        let neuesSchuljahr: String
        let stufen: Int
        let zeilen: [Hochstufung.Zeile]
        let uebernommen: [String: [String]]
        /// Wer mitkommt, wie das Blatt aufgeht — wer nach dem Vorschlag eine Zeile trägt (E657).
        let mitkommend: Set<String>
    }

    let titel: String
    let bisher: String
    let hochstufen: Vorgabe
    /// Die gewählten Gruppen, Name und Zeilen je Gruppe und die Gruppen ohne Mitglieder (E699, E708).
    let oeffnen: @MainActor (Set<String>, [String: Gruppenziel], Set<String>) -> Void

    var bisherigesSchuljahr: String { hochstufen.bisherigesSchuljahr }
    var neuesSchuljahr: String { hochstufen.neuesSchuljahr }
    var stufen: Int { hochstufen.stufen }
    var zeilen: [Hochstufung.Zeile] { hochstufen.zeilen }
    var uebernommen: [String: [String]] { hochstufen.uebernommen }
    var mitkommend: Set<String> { hochstufen.mitkommend }
}

/// Die Zeile, die „Neue Planung“ einer Lerngruppe gibt (E310) — ehe die
/// übernommenen Zeilen ihre neue Kennung haben.
enum Zielzeile: Hashable, Sendable {
    case keine
    /// Eine Zeile, die das Blatt der neuen Planung mitgibt — an ihrer Kennung.
    case kennung(String)
    /// Eine übernommene Zeile der bisherigen Planung — an ihrer alten Kennung.
    case uebernommen(String)
}

/// Name und Zeilen einer Lerngruppe aus dem Blatt „Neue Planung“ (E308, E310,
/// E649), in ihrer Folge; ein Fach setzt der Wechsel nicht (E656).
struct Gruppenwahl: Hashable, Sendable {
    var name: String
    var zeilen: [Zielzeile]
}

/// Erste Woche, Eingabeliste und übernommene Zeilen, mit denen ein Abbild das
/// Blatt „Neue Planung“ öffnet.
struct Neuplanungsvorgabe {
    var start: Tag
    var kurstext: String
    var mitnehmen: [String: Bool]
}

/// Die Lagen des Bogens „Lerngruppen zuordnen“ für Prüfstand und Abbild (E630).
enum Zuordnungslage: String {
    /// Wie geöffnet: alles zugeordnet.
    case vorschlag
    /// An einer Zeile kommt eine weitere Lerngruppe hinzu, die bisherige behält sie (E649, E670 — der Name aus E385 bleibt).
    case verdraengt
    /// Eine Lerngruppe ohne Zeile hinten — sie kommt nur mit, wenn der Import sie erkennt (E382 b, E657) —, dazu eine Zeile „Keine Gruppe“.
    case ohne
}

/// Der Zustand der Anwendung — und was ihn ändert, nach Abschnitten in den
/// Erweiterungen `Planungsspeicher+*.swift`. Gespeicherte Eigenschaften
/// stehen nur hier; die Merker eines Abschnitts stehen unter seinem Titel.
/// Was eine Erweiterung schreibt, kann nicht `private(set)` sein — für die
/// Oberfläche gilt trotzdem: lesen, nicht setzen.
@MainActor
@Observable
final class Planungsspeicher {

    // ── Zustand ───────────────────────────────────────────────────────────

    /// Die Sitzung: Planung und Schutzzustand in einem Wert. Beim Zuweisen
    /// wird die Auswahl nachgeführt — an einer Stelle statt an dreißig:
    /// Auswahl, Zwischenablage und Zielzelle zeigen auf Kennungen, die es
    /// danach nicht mehr geben muss. Auch ein Schlüsselwechsel zählt als neuer
    /// Stand; das Raster baut seine Momentaufnahme dann einmal neu — selten.
    var sitzung: Planungssitzung = .leer {
        didSet {
            Planungsspeicher.standzaehler &+= 1
            planungsstand = Planungsspeicher.standzaehler
            // Jede Zuweisung, die nicht über `aendern` oder eine Rücknahme
            // kommt, ist ein Wechsel des Schauplatzes: Laden, Import, neue
            // Planung, Entsperren, ein Schutzübergang, ein Stand vom iPad
            // (E84). Der Verlauf davor gehört dann zu etwas anderem (E82) —
            // und die Sitzung ist eine andere (E236, v77).
            if !eigenerWeg { schauplatzGewechselt() }
            // Termin ↔ Vorhaben (E293): Was die Planung ändert, zieht der Termin nach.
            // Kommt ein Termin mit weniger Personen zurück, folgt der Haken seinen
            // Ständen (Z14a-01): gesetzt hier, vor den Ableitungen. Unter
            // `@Observable` läuft die Zuweisung noch einmal durch (wie bei
            // `spaltenbreite`); dieser Durchlauf findet nichts mehr nachzuziehen.
            if planung != oldValue.planung,
               let nachgezogen = termineNachfuehren(von: oldValue.planung, inSitzung: eigenerWeg) {
                sitzung = sitzung.mit(planung: nachgezogen)
            }
            // Das Ende eines Entsperrens kommt über die Sitzung (E216 d).
            statusNachholenWennFrei()
            // Ableitungen, damit die Hauptansicht nicht `planung` liest — sie würde
            // samt Liquid-Glass-Werkzeugleiste je Handgriff rund 20 ms neu ausgewertet.
            let neuHat = planung != nil
            if neuHat != hatPlanung { hatPlanung = neuHat }
            // N4 (E1896, E1944): verschlüsselt und nicht geöffnet oder aus einer neueren Fassung — der Untertitel sagt es
            // wie die Mitte. Beides hängt an der Sitzung und wird darum hier nachgeführt.
            let neuKennzahlen = planung?.kennzahlen ?? Planungsspeicher.untertitelOhnePlanung(
                gesperrt: verschluesselungsstand == .gesperrt, ausNeuererFassung: ausNeuererFassung)
            if neuKennzahlen != kennzahlen { kennzahlen = neuKennzahlen }
            auswahlNachfuehren()
            if planung?.basis != oldValue.planung?.basis { freigabenNachfuehren() }
        }
    }

    /// Die Planung der Sitzung — gelesen von der Oberfläche, geschrieben von
    /// den Erweiterungen des Speichers; der Schlüssel bleibt dabei, wo er ist.
    var planung: Planung? {
        get { sitzung.planung }
        set { sitzung = sitzung.mit(planung: newValue) }
    }

    private(set) var hatPlanung = false

    /// Woran die App ihre Sitzung wiedererkennt (R76-01, E236, v77).
    ///
    /// Eine Arbeit, die den Hauptstrang verlässt und später zurückkommt, darf
    /// ihr Ergebnis nur anwenden, wenn es noch zu derselben Lage gehört. Die
    /// Marke steigt bei jedem **Wechsel des Schauplatzes** — an derselben
    /// Stelle, an der auch der Verlauf geleert wird: Laden, Import, neue
    /// Planung, Entsperren, Schutzübergang, ein Stand aus der Web App — und
    /// bei einem neuen Zielordner. Die Marke steigt **nicht** bei gewöhnlicher
    /// Bearbeitung, auch nicht bei Widerrufen und Wiederholen: Dafür ist der
    /// Abgleich je Vorhaben nach Zeitstempel gebaut (E120), und ein Widerruf
    /// soll den Stand der Web App nicht aussperren.
    ///
    /// **Warum nicht `planung?.erstellt`:** Bis 1.9.5 prüfte der Wächter den
    /// Zeitstempel der Erstellung. Der steht in der Datei und überlebt jedes
    /// Sichern, Öffnen und Einlesen derselben Planung — er sagt, woher eine
    /// Planung stammt, nicht, welche Sitzung gerade läuft. `&+=` statt `+=`,
    /// damit die Zahl bei Überlauf umläuft.
    private(set) var sitzungsmarke = 0

    /// Der Verlauf des Hauptfensters — die Planung selbst (E82). Der Entwurf im
    /// Sitzplanblatt und das Textfeld führen ihre eigenen; welcher gilt,
    /// entscheidet der Ersthelfer der Tastatur (E87).
    let verlauf = Ruecknahme<Planung>()

    /// Läuft die Zuweisung gerade über `aendern`, eine Rücknahme oder den
    /// Stempel der Sicherung? Nur dann bleibt der Verlauf stehen.
    private var eigenerWeg = false

    /// Ein Termin ging mit seinem Vorhaben, kam mit ihm zurück oder entstand neu,
    /// oder ⌘Z/⇧⌘Z hat seine Personen zurückgelegt (G110-22), und die Jahresdatei
    /// ist schon geschrieben — dann sichert `sichern()` die Planung sofort statt
    /// entprellt (H1-01, E896 a, E900 a, E901). Gesetzt in `termineNachfuehren`
    /// und im Griff von `personenBeiwerk`.
    var terminfolgeSofort = false
    /// Je Termin die Personen, die ein Schritt eben nicht zurückbrachte, weil es sie nicht mehr gibt (E2390, E2393). Gemeldet nur
    /// nach ⌘Z und ⇧⌘Z; jeder Schritt dort beginnt leer.
    var fehlendePersonen: [String: Set<String>] = [:]
    /// Der Grund, mit dem ein Schritt eben schon sagte, dass sich der Termin nicht nachführen ließ. Führt er danach noch
    /// etwas nach, sagt er denselben Satz nicht zweimal (E2393).
    var nachfuehrgrund: String?

    /// Eine Zuweisung auf dem eigenen Weg — sie ist kein Wechsel des
    /// Schauplatzes und lässt den Verlauf stehen. Verschachtelt gilt sie
    /// weiter: `aendern` sichert, und die Sicherung stempelt.
    private func aufEigenemWeg(_ was: () -> Void) {
        let davor = eigenerWeg
        eigenerWeg = true
        was()
        eigenerWeg = davor
    }

    /// Ein Stand der Web App, der nur Stempel bringt — auf dem Gerät ein Haken
    /// gesetzt und wieder entfernt: Kein Wechsel des Schauplatzes, der Verlauf
    /// bleibt (B59, E217). Ein späteres Widerrufen senkt diese Stempel nicht
    /// (`Statusabgleich.nachRuecknahme`, E120). Bis 1.9.3 leerte ein solcher
    /// Stand still den Verlauf.
    func stempelEinsetzen(_ neu: Planung) {
        aufEigenemWeg { planung = neu }
    }

    /// Der Titel des gesperrten Startbildschirms — und, solange die Planung verschlüsselt und nicht geöffnet ist,
    /// der Untertitel der Kopfleiste (N4, E1896).
    nonisolated static let planungVerschluesselt = "Planung verschlüsselt"

    /// Der Titel des Startbildschirms bei einer Planung aus einer neueren Fassung — und dann auch der Untertitel der
    /// Kopfleiste (E1944).
    nonisolated static let planungAusNeuererFassung = "Planung aus einer neueren Fassung"

    /// Der Untertitel der Kopfleiste, solange keine Planung geöffnet ist. Bis 2.9.7 stand dort auch über einer
    /// verschlüsselten, nicht geöffneten Planung und über einer Planung aus einer neueren Fassung „Noch keine Planung
    /// angelegt“ (N4, gemessen 07.12.2026). Der Untertitel lautet jetzt wie der Titel in der Mitte (E1896, E1944).
    nonisolated static func untertitelOhnePlanung(gesperrt: Bool, ausNeuererFassung: Bool) -> String {
        ausNeuererFassung ? planungAusNeuererFassung : gesperrt ? planungVerschluesselt : "Noch keine Planung angelegt"
    }

    /// Der Untertitel der Kopfleiste.
    private(set) var kennzahlen = "Noch keine Planung angelegt"

    /// Sagt dem Raster, wann seine Momentaufnahme veraltet ist.
    ///
    /// Prozessweit vergeben, nicht je Speicher: Der Vorrat in
    /// `Rasterdaten.bereitstellen` ist eine statische Momentaufnahme und
    /// erkennt nur den Stand wieder. Im Betrieb gibt es einen Speicher, im
    /// Prüflauf mehrere — zwei mit demselben Stand bekämen sonst die Daten des
    /// jeweils anderen. `&+=` statt `+=`, damit die Zahl bei Überlauf umläuft.
    private static var standzaehler = 0

    private(set) var planungsstand: Int = 0

    var suchbegriff = "" { didSet { suchworte = Planungsspeicher.zerlegen(suchbegriff) } }

    private(set) var suchworte: [String] = []

    /// Dann gehören ⌘C und ⌘V dem Textfeld, nicht dem Raster.
    var suchfeldAktiv = false

    var auswahl: Set<String> = []

    /// Die angewählte Zelle, sofern kein Vorhaben angewählt ist — das Ziel
    /// fürs Einfügen.
    var zielzelle: Zellenort?

    /// Von wo aus ⇧ eine Spanne aufzieht.
    var auswahlanker: String?

    var ablage: Ablageinhalt?

    var offenerDialog: Dialogfenster? {
        willSet {
            // Öffnet sich ein Blatt über dem Hauptfenster, gilt zuerst, was dort noch im Feld steht: der getippte Titel einer
            // Kachel. Sonst stünde das Feld unter dem Blatt weiter, und eine Handlung des Blatts, die Vorhaben umstellt, gäbe
            // der Kachel ein anderes Vorhaben: Sie verwürfe das Getippte (in ⌘K eine Klasse über eine gleich hohe Zeile
            // schieben, am Fenster gemessen; E2232). Nur beim Öffnen: Wechselt oder schließt ein Blatt, läuft hier nichts.
            if offenerDialog == nil, newValue != nil { Schreibende.abschliessen() }
        }
        didSet {
            // Der Verlauf des Blatts endet mit dem Blatt. Nicht erst in dessen
            // `onDisappear`: Am gebauten Paket gemessen kam das nicht, wenn das
            // Blatt von außen geschlossen wurde (S7-R2) — und ein Verlauf, der
            // einem geschlossenen Blatt gehört, gehört niemandem.
            if oldValue == .sitzplan, offenerDialog != .sitzplan { sitzplanblattGibtAb() }
            // Die Zeile zum Verlust gehört dem Blatt der Ersteinrichtung (E779).
            if oldValue == .ersteinrichtung, offenerDialog != .ersteinrichtung, naechsterDialog != .ersteinrichtung {
                verlustUnterDerErsteinrichtung = nil
            }
            if oldValue == .lernende, offenerDialog != .lernende { lernendenblattGibtAb() }
            statusNachholenWennFrei()
            vorgemerkteMeldungenZeigen()
        }
    }

    var vorhabenDialog: VorhabenEntwurf? {
        // Geht das Vorhaben-Blatt von außen zu (Prüfstände, Löschen), geht der
        // Bogen mit — sonst öffnete das nächste Vorhaben-Blatt ihn gleich wieder.
        didSet {
            if vorhabenDialog == nil { materialblattOffen = false }
            // Der Reiter: beim Öffnen und mit dem Blatt zurück auf „Grundlegendes“ (E731).
            if vorhabenDialog?.id != oldValue?.id {
                vorhabenReiter = .grundlegendes
                // Was das Blatt über seinen Entwurf meldete, geht mit ihm (A105-01).
                vorhabenblattVeraendert = nil
            }
            statusNachholenWennFrei()
            vorgemerkteMeldungenZeigen()
        }
    }

    /// Ob das Vorhaben-Blatt ungesicherte Änderungen hält — danach fragt das Beenden (A105-01). Vom Blatt
    /// hereingereicht: Den Entwurf hält es selbst, `vorhabenDialog` trägt nur den Stand beim Öffnen.
    @ObservationIgnored var vorhabenblattVeraendert: (@MainActor () -> Bool)?

    /// Das Material-Blatt von 3ducation.org — ein Bogen am Vorhaben-Blatt
    /// (v71). Im Speicher, damit Prüfstände und Abbilder es öffnen können.
    var materialblattOffen = false

    /// Der Reiter des Vorhaben-Blatts (E731, v85) — im Speicher, damit Prüfstände und Abbilder ihn setzen
    /// können und „Hausaufgabe hinzufügen …“ das Blatt auf „Hausaufgabe“ öffnet (E653). Nur in der Sitzung.
    var vorhabenReiter: Vorhabenreiter = .grundlegendes

    var farbwahlFuer: Farbwahlziel? { didSet { statusNachholenWennFrei() } }

    /// Das Unterblatt „Wiederkehrendes Vorhaben“ am Blatt ⌘K (3.0.0). Im Speicher, damit ⌘Q es kennt und die Prüfstände es öffnen.
    var unterrichtsstundeFuer: Unterrichtsstundenwahl? { didSet { statusNachholenWennFrei() } }

    /// Das Unterblatt „Neuer Plan“ am Blatt ⌘K (3.0.0), ebenso.
    var neuerPlan: Planvorschlag? { didSet { statusNachholenWennFrei() } }

    /// Steht an ⌘K eines der beiden Unterblätter des Stundenplans?
    var stundenplanbogen: Bool { unterrichtsstundeFuer != nil || neuerPlan != nil }

    /// Der Eintrag, der auf der Seite „Stundenplan“ gerade gezogen wird (E2304), gemerkt beim Anfassen und beim Ablegen
    /// verbraucht. Er geht nicht durch die Ablage: SwiftUI legt dort eine Dateizusage dazu, und mit ihr kam er in der
    /// Nachstellung nicht an (23.12.2026, macOS 26.7.5).
    @ObservationIgnored var gezogeneUnterrichtsstunde: Stundenplan.Eintrag?

    /// Ob in ⌘K die Seite „Stundenplan“ gewählt ist (3.0.0, E2302), gesetzt vom Blatt. Daran hängt, ob ⌘Z dort gilt.
    var stundenplanseiteOffen = false

    /// Liegt auf ⌘K ein Bogen? Dann zeigt er die Meldungen, nicht das Blatt darunter.
    var bogenAufKlassen: Bool { farbwahlFuer != nil || stundenplanbogen }

    var rueckfrage: Rueckfrage? {
        didSet { statusNachholenWennFrei(); wartendeNachholen(); vorgemerkteMeldungenZeigen(); zurueckgestellteNachholen() }
    }

    /// Ein Stand der Web App, der nach dem Aufwachen wartet, bis kein Blatt,
    /// kein Dialog und keine Rückfrage mehr offen ist (E216 d).
    @ObservationIgnored var statusVorgemerkt = false

    /// Die Nummer der jüngsten Übernahme im Hintergrund: Ein älteres Ergebnis
    /// wird verworfen, wenn inzwischen eine jüngere Anfrage lief (R75-01, v76).
    @ObservationIgnored var statusAnfrage = 0

    /// Es liest gerade einer (R76-03, E238, v77). Weitere Anfragen bündeln
    /// sich zu einer Wiederholung, und der Menüeintrag ist derweil grau —
    /// darum **nicht** `@ObservationIgnored`: Das Menü führt ihn nach.
    /// Geschrieben in `Planungsspeicher+Status.swift`, darum nicht
    /// `private(set)` — für die Oberfläche gilt trotzdem: lesen, nicht setzen.
    var statusLaeuft = false

    var sprung: Rastersprung?

    /// Solange ein Dialog offen ist, greifen die Kurzbefehle nicht. Ein Dialog des Systems, der als Bogen am
    /// Hauptfenster hängt, zählt wie ein offenes Blatt (seit 2.9.8, HP7-03). `Dialogort.systemboegen` ist nicht
    /// beobachtet: Die Menübefehle lesen beim Griff, und was auf ein freies Fenster gewartet hat, stößt
    /// `Dialogort.nachDemSchliessen` an.
    var dialogOffen: Bool {
        offenerDialog != nil || vorhabenDialog != nil || bogenAufKlassen || rueckfrage != nil
            || Dialogort.systemboegen > 0
    }

    /// Gesetzt aus `NSText.didBeginEditingNotification` (siehe
    /// `Anwendungsdelegat`) — deckt den **Fenstertitel** ab, den SwiftUI nicht
    /// meldet. Zuvor löschte ⌫ beim Korrigieren des Titels Vorhaben.
    var textfeldAktiv = false

    var schreibstelleAktiv: Bool { dialogOffen || suchfeldAktiv || textfeldAktiv }

    /// `mitWartenden`: Wartende Fragen gehören zu dem, was hier schließt (E317) — beim
    /// Sprung zu einem Vorhaben bleiben sie (Z14c4-07); das Nachholen sortiert die
    /// Fragen geschlossener Blätter aus.
    ///
    /// Ferien, Prüfungen und ⌘K haben nur „Fertig“, und ihre Felder schreiben unmittelbar in die Planung. Was dort noch im Feld
    /// steht, gilt darum zuerst, wie bei „Fertig“ und ⎋ (RR106-01, RR106-02, E2176). Bis dahin ging es bei ⌘Q ohne Frage
    /// verloren (am Fenster gemessen).
    func alleDialogeSchliessen(mitWartenden: Bool = true) {
        switch offenerDialog {
        case .ferien, .pruefungen, .klassen: Schreibende.abschliessen()
        default: break
        }
        if mitWartenden { wartendeRueckfragen = [] }
        offenerDialog = nil
        naechsterDialog = nil
        vorhabenDialog = nil
        materialblattOffen = false
        farbwahlFuer = nil
        unterrichtsstundeFuer = nil
        neuerPlan = nil
        rueckfrage = nil
    }

    /// Ein Verlust beim Öffnen einer Planung, während die Ersteinrichtung steht oder kommt: der Titel der Planung — das
    /// Blatt zeigt eine Zeile, die Meldung selbst folgt nach dem Blatt (E779, Z-AW10N-04). Geht mit dem Blatt.
    var verlustUnterDerErsteinrichtung: String?

    /// Ein Fenster trägt nur ein Blatt: Ist eines offen, wird es geschlossen
    /// und das nächste vorgemerkt — die Hauptansicht öffnet es, sobald das
    /// alte abgelöst ist (`naechstenDialogOeffnen`). Auch sein Ende kann den
    /// vorgemerkten Stand der Web App freigeben (B62, v75).
    private(set) var naechsterDialog: Dialogfenster? { didSet { statusNachholenWennFrei(); vorgemerkteMeldungenZeigen() } }

    func dialogOeffnen(_ fenster: Dialogfenster) {
        if offenerDialog == nil {
            offenerDialog = fenster
        } else {
            naechsterDialog = fenster
            offenerDialog = nil
        }
    }

    func naechstenDialogOeffnen() {
        guard offenerDialog == nil, let naechster = naechsterDialog else { return }
        naechsterDialog = nil
        // Die vorgemerkte Einrichtung nimmt die Fortsetzung mit — bliebe der Merker stehen, käme sie nach ihrem Schließen
        // ein zweites Mal; hier, wo sie aufgeht, gleich in welcher Folge geprüft wird (Z-AX9M-01, Z-AX9T3-01).
        if naechster == .ersteinrichtung { ersteinrichtungFortsetzen = false }
        offenerDialog = naechster
    }

    /// Das Blatt, das nach dem gerade schließenden kommen soll — der Rückweg
    /// aus dem Sitzplan-Editor in die Klassen-/Kursverwaltung.
    func dialogVormerken(_ fenster: Dialogfenster) {
        naechsterDialog = fenster
    }

    /// Steht während des einen Beendens nach „Trotzdem beenden“ — sonst stellte
    /// `beendenErlauben()` die Verlustfrage ein zweites Mal (E414).
    private var beendenFreigegeben = false

    /// Die wievielte Verlustfrage gestellt ist — beendet wird nur aus der Antwort auf die jüngste (Z-AU2-01).
    @ObservationIgnored private var verlustfragen = 0

    /// Was ein Beenden per AppleScript meldet, wenn es wartet oder abgelehnt wurde
    /// (Z14b-03, E316) — `wartete`: Schon vor dem Beenden stand ein Alert, oder nach
    /// dem späten Versuch steht eine Frage ohne eigenen Grund.
    /// `blatt`: abgelehnt nach dem Schließen der Blätter, oder gleich, während ein Blatt hing (E428) oder die App den
    /// Schlüssel ableitet (E2414).
    static func beendengrund(frage: Rueckfrage?, wartete: Bool, archiv: Bool = false, blatt: Bool = false,
                             handlung: Bool = false, aufKlassen: Bool = false) -> String {
        let rueckfrageSteht = "Eine Rückfrage steht; das Beenden wartet auf eine Antwort."
        if wartete { return rueckfrageSteht }
        // In der Lücke nach einer Antwort (E436, E439).
        if handlung { return "Eine bestätigte Handlung läuft noch; das Beenden wurde abgelehnt — ein erneutes Beenden beendet." }
        // Angehalten an einer Löschung im Archiv — es steht keine Frage (E396, Z-AS2a-11).
        if archiv {
            return "Eine Löschung im Archiv ließ sich nicht schreiben; das Beenden wurde angehalten — ein erneutes Beenden beendet."
        }
        // Die Verlustfrage nennt, was sich nicht sichern ließ (E327).
        if let grund = frage?.skriptgrund { return grund }
        // Ohne Frage an einem Blatt abgelehnt: AppKit fragte den Delegaten nicht (B90, E427, E428), oder die App leitet
        // gerade den Schlüssel ab, und das Blatt bleibt bis dahin stehen (E2414).
        if frage == nil, blatt { return "Ein Blatt ließ sich nicht schließen; das Beenden wurde abgelehnt." }
        // Die Frage nach den ungesicherten Änderungen am Vorhaben-Blatt oder am Sitzplan-Editor (A105-01), ebenso am
        // Unterblatt „Wiederkehrendes Vorhaben“ auf ⌘K (`aufKlassen`, 3.0.0).
        if frage?.ort == .vorhaben || frage?.ort == .sitzplan || (frage?.ort == .bogen && aufKlassen) { return rueckfrageSteht }
        // Sonst gehört der offene Bogen zum Blatt „Lernende“.
        return frage?.ort == .lernende || frage?.ort == .bogen
            ? "Das Blatt „Lernende“ hat ungesicherte Änderungen; das Beenden wartet auf eine Antwort."
            : "Die Planung ließ sich nicht sichern; das Beenden wartet auf eine Antwort."
    }

    /// Der Grund der Verlustfrage für Skripte, in der Folge ihres Texts (E328).
    static func verlustgrund(planung: Bool, sitzplaene: Bool, lernende: Bool) -> String {
        var was: [String] = []
        if planung { was.append("die Planung") }
        if sitzplaene { was.append("die Sitzpläne") }
        if lernende { was.append("die Lernendendaten") }
        let satz = was.count <= 1 ? was.joined() : was.dropLast().joined(separator: ", ") + " und " + (was.last ?? "")
        let verb = was == ["die Planung"] ? "ließ" : "ließen"
        return satz.prefix(1).uppercased() + satz.dropFirst() + " \(verb) sich nicht sichern; das Beenden wartet auf eine Antwort."
    }

    /// Der Grund für Skripte aus dem Stand der Sicherung — die Verlustfrage trägt ihn (Z-AS4-05).
    var verlustgrundJetzt: String {
        Self.verlustgrund(planung: planungsverlustDroht, sitzplaene: sitzplaene.ungesichert != nil,
                          lernende: lernende.ungesichert != nil)
    }

    /// Das Beenden hielt an einer Löschung im Archiv an, die sich nicht schreiben ließ (Z-AS2a-11) — auch nach
    /// „Trotzdem beenden“ (Z-AU2-04), dort nur für die Diagnose: `beenden()` setzt den Merker zurück, ehe ein
    /// Skript ihn sähe.
    @ObservationIgnored private(set) var beendenAmArchivAngehalten = false

    /// Die Frage, nach der sich der Grund für ein Skript richtet: die gesetzte — oder die, die das Beenden eben
    /// stellte und die unter einem Bogen auf ihren Ort wartet (E418, Z-AU3-12). Ist ihr Ort fort, entfiel sie.
    var frageFuerSkript: Rueckfrage? { rueckfrage ?? wartendeRueckfragen.last }

    /// Steht ein Alert — eine Rückfrage oder ein eigener Alert eines Dialogs
    /// (Sitzplan, Vorhaben)? Danach fragen die Sperren (E315, Z14c4-10). Eine
    /// gesetzte, aber nicht angezeigte Rückfrage — am verdeckten Ort, oder ihr
    /// Blatt ging — hängt nicht und sperrt nichts; sie darf weg, ohne dass
    /// SwiftUI ein Alert-Blatt schließen muss (Z14c3-01, Z14c3-02).
    var alertSteht: Bool { rueckfrageSichtbar() }

    /// Wo eine Rückfrage an ihrem Ort stünde: zu sehen; verdeckt — ein Bogen liegt über
    /// ihrem Blatt, oder das Blatt ist im Kommen —; oder fort (Z14c4-06, Z-AS3-03).
    enum Ortslage { case sichtbar, verdeckt, fort }

    /// Die Hauptfläche ist nur ohne Blatt zu sehen — ein Fenster trägt nur eines; ein
    /// Blatt darüber zählt als fort (E394).
    func ortslage(_ ort: Rueckfrageort) -> Ortslage {
        switch ort {
        case .hauptansicht:
            return offenerDialog == nil && naechsterDialog == nil && vorhabenDialog == nil ? .sichtbar : .fort
        case .vorhaben:
            guard vorhabenDialog != nil else { return .fort }
            return materialblattOffen || offenerDialog != nil || bogenSichtbar() ? .verdeckt : .sichtbar
        case .bogen:
            // Am Blatt „Lernende“ oder, seit 3.0.0, ein Unterblatt des Stundenplans an ⌘K.
            guard offenerDialog == .lernende && lernendenblattGriff?.bogenOffen() == true
                    || offenerDialog == .klassen && stundenplanbogen else { return .fort }
            // Ein Vorhaben-Blatt darüber verdeckt auch den Bogen (Z-AS3-12).
            return vorhabenDialog != nil ? .verdeckt : .sichtbar
        case .klassen: return blattlage(.klassen, verdeckt: bogenAufKlassen)
        case .lernende: return blattlage(.lernende, verdeckt: lernendenblattGriff?.bogenOffen() == true)
        case .einstellungen: return blattlage(.einstellungen)
        case .verschluesselung: return blattlage(.verschluesselung)
        case .sitzplan: return blattlage(.sitzplan)
        case .neuePlanung: return blattlage(.neuePlanung)
        }
    }

    private func blattlage(_ blatt: Dialogfenster, verdeckt: Bool = false) -> Ortslage {
        if offenerDialog == blatt { return verdeckt || vorhabenDialog != nil || bogenSichtbar() ? .verdeckt : .sichtbar }
        return naechsterDialog == blatt ? .verdeckt : .fort
    }

    /// Ob eine Rückfrage an diesem Ort jetzt zu sehen wäre. Gesetzt ohne Oberfläche
    /// sperrte sie das Menü still (Z14c4-06).
    func ortAngezeigt(_ ort: Rueckfrageort) -> Bool { ortslage(ort) == .sichtbar }

    /// Der Hinweis, wenn eine wartende Frage entfällt — als Warnung (E332, E394, E395).
    static func entfallenhinweis(_ ort: Rueckfrageort) -> String {
        switch ort {
        case .hauptansicht: "Eine wartende Rückfrage entfiel, weil ein Blatt darüber geöffnet wurde."
        case .bogen: "Eine wartende Rückfrage entfiel, weil ihr Bogen geschlossen wurde."
        default: "Eine wartende Rückfrage entfiel, weil ihr Blatt geschlossen wurde."
        }
    }

    /// Der Hinweis, wenn eine neue Frage gleich entfällt — ihr Ort war beim Fragen nicht offen (Z-AU5-03).
    static func sofortEntfallenhinweis(_ ort: Rueckfrageort) -> String {
        switch ort {
        case .hauptansicht: "Eine Rückfrage entfiel, weil ein Blatt offen war."
        case .bogen: "Eine Rückfrage entfiel, weil ihr Bogen nicht mehr offen war."
        default: "Eine Rückfrage entfiel, weil ihr Blatt nicht mehr offen war."
        }
    }

    /// Wann eine wartende Frage frühestens erscheint: nach einer Folgefrage,
    /// deren Fortsetzung `folgefrageVerzug` wartet (Z14c4-01, Z14c4-11).
    static let nachholfrist = 2 * folgefrageVerzug

    /// Steht ein Alert als Blatt an einem Fenster der App (B82)? Ohne App —
    /// im Prüfziel — nie.
    static func alertAngeheftet() -> Bool { alertfenster() != nil }

    /// Hängt an einem Blatt ein Bogen, der kein Alert ist? Geprüft wird jedes Fenster
    /// ohne Kindfenster-Eltern, auch ein Blatt selbst — so zählt nur, was wirklich
    /// über einem Blatt liegt. Ohne App — im Prüfziel — nie.
    static func bogenAmBlatt() -> Bool {
        guard let app = NSApp as NSApplication? else { return false }
        return app.windows.contains { fenster in
            guard fenster.parent == nil, let bogen = fenster.attachedSheet?.attachedSheet else { return false }
            return !istAlert(bogen)
        }
    }

    /// Ein Alert-Fenster, erkannt am Klassennamen (`_NSAlertPanel`) — die eine Stelle dafür (Z14c3-16, Z-AS3-15).
    static func istAlert(_ fenster: NSWindow) -> Bool { String(describing: type(of: fenster)).contains("Alert") }

    /// Das Alert-Fenster in der Blattkette eines Fensters der App — erkannt am
    /// Klassennamen (`_NSAlertPanel`), die eine Stelle dafür (Z14c3-16).
    static func alertfenster() -> NSWindow? {
        guard let app = NSApp as NSApplication? else { return nil }
        for fenster in app.windows where fenster.parent == nil {
            var blatt = fenster.attachedSheet
            while let b = blatt {
                if istAlert(b) { return b }
                blatt = b.attachedSheet
            }
        }
        return nil
    }

    /// Eine Frage beim Beenden braucht die App vorn — über das Dock beendet,
    /// stünde sie sonst hinter anderen Programmen (Z14b-04). Aktivieren und
    /// Fokus nie im Prüflauf: `swift test` nähme dem Nutzer sonst den Fokus.
    func nachVornFuerFrage() {
        guard let app = NSApp as NSApplication? else { return }
        let fenster = Self.rueckfragefenster()
        // Aus dem Dock zurück — auch im Prüflauf: Es nimmt keinen Fokus und schließt kein
        // Blatt; `makeKeyAndOrderFront` holt ein minimiertes Fenster nicht (Z14c3-08, E329).
        if let fenster, fenster.isMiniaturized { fenster.deminiaturize(nil) }
        guard !Ablage.istPruefstand, !app.isActive else { return }
        app.activate()
        fenster?.makeKeyAndOrderFront(nil)
    }

    /// Das Fenster, in dem eine Rückfrage stehen kann — auch ein geschlossenes:
    /// SwiftUI hält das Fenster der Szene und ordnet es beim Schließen nur aus.
    ///
    /// `canBecomeMain` scheidet als Merkmal aus; AppKit meldet dort für ein
    /// unsichtbares Fenster `false`.
    private static func rueckfragefenster() -> NSWindow? {
        guard let app = NSApp as NSApplication? else { return nil }
        let taugliche = app.windows.filter {
            $0.styleMask.contains(.titled) && !($0 is NSPanel) && $0.parent == nil
        }
        // Kein Fenster zu sehen: das minimierte — nicht irgendeines der Liste (Z-AS4-03).
        return taugliche.first(where: \.isVisible) ?? taugliche.first(where: \.isMiniaturized) ?? taugliche.first
    }

    /// Das Fenster für die Frage beim Beenden: die Handlung, die es nach vorn holt — `nil`, wenn es keins
    /// gibt. Nach dem Schließen des letzten Fensters läuft die App weiter (`beendenBeiLetztemFenster`);
    /// die Frage braucht es sichtbar. Aus dem Dock zurück (Z14c3-08, E329).
    static func fensterFuerFrageSuchen() -> (@MainActor () -> Void)? {
        guard let fenster = rueckfragefenster() else { return nil }
        return {
            if fenster.isMiniaturized { fenster.deminiaturize(nil) }
            if !fenster.isVisible {
                NSApp.activate()
                fenster.makeKeyAndOrderFront(nil)
            }
        }
    }

    /// Die Rückfrage, die ein stilles Verlieren verhindert. `nil` heißt: Es
    /// gibt nichts zu fragen, es darf gegangen werden.
    ///
    /// **Ohne Fenster wird nicht gefragt, sondern gegangen:** Die Rückfrage
    /// hängt als Blatt an der Ansicht; fehlte das Fenster, hingen ⌘Q, das Dock
    /// und das Abmelden ohne jede Rückmeldung fest.
    private func verlustfrage() -> (@MainActor () -> Void)? {
        guard !beendenFreigegeben, verlustDroht else { return nil }
        guard let nachVorn = fensterFuerFrage() else { return nil }
        return { [self] in
            nachVorn()
            var text = ""
            if planungsverlustDroht {
                text = "Die Planung ließ sich nicht sichern. Beim Beenden gehen die Änderungen "
                    + "seit der letzten gelungenen Sicherung verloren."
            }
            if let grund = sitzplaene.ungesichert {
                text += (text.isEmpty ? "" : " ") + "Die Sitzpläne ließen sich nicht sichern"
                    + grund.alsGrund + ". Was seit dem letzten gelungenen Schreiben "
                    + "geändert wurde, geht beim Beenden verloren."
            }
            if let grund = lernende.ungesichert {
                text += (text.isEmpty ? "" : " ") + "Die Lernendendaten ließen sich nicht sichern"
                    + grund.alsGrund + ". Was seit dem letzten gelungenen Schreiben "
                    + "geändert wurde, geht beim Beenden verloren."
            }
            if planungsverlustDroht {
                text += "\n\nVorher über „Als JSON sichern …“ (⌘S) exportieren?"
            } else if lernende.ungesichert != nil {
                // Die Lernendendaten rettet der Export, nicht der Sitzplan (Z14b-08).
                text += "\n\nVorher die Lernenden über „Ablage → Lernende exportieren …“ sichern?"
            } else {
                text += "\n\nVorher den Sitzplan im Editor über „Als PDF sichern …“ festhalten?"
            }
            verlustfragen += 1
            let nummer = verlustfragen
            // Mit ihrem Grund für ein Beenden per AppleScript (E327, E328).
            frageStellen(Rueckfrage(text: text, bestaetigung: "Trotzdem beenden", gefahr: true,
                                    skriptgrund: verlustgrundJetzt) { [self] in
                // Scheiterte eine Löschung im Archiv schon vor der Antwort, stand ihre Warnung bei der Entscheidung (Z-AU2-04).
                let archivfehler = archivSchreibfehler
                // Nie im Knopf selbst: Dort hängt das Alert noch, und `beendenErlauben()` kehrte an seiner
                // Sperre um — abgelehnt, und das nächste ⌘Q fragte wieder (Z-AS4-06, wie Z14c3-12).
                nachDerAntwort(immer: true) { [weak self] in
                    // Kam inzwischen eine neue Verlustfrage, gilt deren Antwort — auch ihr „Abbrechen“ (Z-AU2-01).
                    guard let self, nummer == verlustfragen else { return }
                    // Wartet dahinter noch eine bestätigte Handlung, liefe sie mit diesem Beenden nie: nicht beenden,
                    // mit Ton wie in der Lücke — das nächste Beenden fragt wieder (H1-01, Z-AU11-01).
                    guard verschobeneHandlungen == 0 else {
                        systemton()
                        return
                    }
                    // Ist eine bestätigte Löschung, deren Fortsetzung schon lief, noch unterwegs — sie liest abseits, wartet
                    // auf die vorige oder nach dem Lesen hinter einer Frage oder einem ausblendenden Alert (F-02, E962) —,
                    // geschieht sie jetzt, gleichlaufend wie vor dem Beenden (Z-AS2a-07) — bis v88 wäre sie schon geschehen,
                    // und das Beenden entschiede sonst, bevor ihr Scheitern feststeht. Eine, deren Fortsetzung noch aussteht,
                    // bleibt dem Beenden selbst wie bisher (`beendenErlauben`, G1-04).
                    archivloeschungenUnterwegsAusfuehren()
                    // Scheiterte seit der Antwort eine bestätigte Löschung im Archiv, bleibt die App, vorn: Die Warnung
                    // ginge sonst mit ihr; das nächste Beenden fragt wieder (B99, Z-AU2-04, wie Z-AS2a-08).
                    guard archivSchreibfehler == archivfehler else {
                        beendenAmArchivAngehalten = true
                        nachVornFuerFrage()
                        return
                    }
                    // Die Freigabe gilt nur für dieses eine Beenden: Kehrt es zurück, war es abgelehnt — aus
                    // welchem Grund auch immer —, und das nächste fragt wieder (B91, G1-04, E414).
                    beendenFreigegeben = true
                    appBeenden()
                    beendenFreigegeben = false
                }
            })
        }
    }

    /// Antwort auf das Beenden-Ereignis von AppKit — und die letzte Stelle vor
    /// dem Gehen: Hier wird ein letztes Mal gesichert, und was dabei nicht
    /// gelingt, kommt hier noch zur Sprache. Eine über `beenden()` bereits
    /// beantwortete Rückfrage wird nicht wiederholt.
    func beendenErlauben() -> Bool {
        // Eine stehende Rückfrage — oder ein eigener Alert — wartet auf ihre Antwort (E315, B82, Z14c4-10).
        guard !alertSteht else {
            nachVornFuerFrage()
            return false
        }
        // In der Lücke nach einer Antwort: abgelehnt, mit Ton — die Handlung läuft noch (E436).
        guard !frageSperrtBefehl() else { return false }
        // Bestätigte Löschungen im Archiv geschehen noch — hier steht kein Alert mehr (Z-AS2a-07).
        // Scheitert eine, bleibt die App, vorn: Die Warnung wäre sonst mit ihr fort (Z-AS2a-08);
        // ein Skript erfährt den Grund (Z-AS2a-11).
        beendenAmArchivAngehalten = false
        guard archivloeschungenJetztAusfuehren() else {
            beendenAmArchivAngehalten = true
            nachVornFuerFrage()
            return false
        }
        // Was noch in einem Feld steht, gilt zuerst, auch auf dem Weg ohne den Menübefehl, etwa ⌘W am letzten Fenster: Das
        // Schließen nimmt dem Titelfeld einer Kachel die Schreibmarke nicht (gemessen am 20.12.2026, E2226). Kommt das
        // Ereignis aus `beenden()`, hat der Abschluss dort schon gegolten; ein zweiter setzt dieselben Werte.
        Schreibende.abschliessen()
        beimBeendenSichern()
        autoexportAusfuehren()
        guard let fragen = verlustfrage() else { return true }
        fragen()
        return false
    }

    /// Das Sichern eines Beendens (E1921, Z-BP3A-01): Holt es ein offenes Einsetzen nach, läuft dessen Nacharbeit
    /// nicht mehr — ihre Rückfrage stünde sonst, während die App geht.
    private func beimBeendenSichern() {
        sicherung.beendenSichert = true
        jetztSichern()
        sicherung.beendenSichert = false
    }

    /// Solange nicht gesichert werden kann, darf das Schließen des Fensters
    /// die App nicht mitnehmen: Die Rückfrage braucht ein Fenster, in dem sie
    /// stehen kann. Über das Dock-Symbol kommt es zurück — und die Rückfrage
    /// holt es sich selbst zurück, wenn dann beendet wird.
    var beendenBeiLetztemFenster: Bool { !verlustDroht }

    /// Beim Beenden ginge etwas verloren: Die Sicherung liegt still, und die
    /// Platte trägt nicht den Stand der Sitzung — eine Planung über der
    /// Lesegrenze, die seit dem Start niemand geändert hat, liegt dort schon.
    var verlustDroht: Bool {
        // Ein Sitzplan, den die Platte nicht trägt, zählt wie die Planung (B10).
        if sitzplaene.ungesichert != nil { return true }
        if lernende.ungesichert != nil { return true }
        return planungsverlustDroht
    }

    /// Die Planung selbst: Sicherung still und Stand nicht auf der Platte.
    /// Gefragt wird der Zähler der Sicherung, nicht der Zeitstempel — zwei
    /// Änderungen in derselben Millisekunde tragen denselben (N56-02).
    private var planungsverlustDroht: Bool {
        guard let planung, sicherungLiegtStill else { return false }
        return sicherung.ungesichert || planung.geaendert != sicherung.gesicherterStand
    }

    /// Ob der letzte `beenden()`-Aufruf die App auf den Weg gebracht hat — `false`,
    /// solange eine Rückfrage aussteht oder nachdem das Beenden abgelehnt wurde;
    /// `true`: Unterwegs, die Antwort an ein Skript kommt mit dem Ende oder über
    /// `beendenAbgelehnt`.
    private(set) var beendetGleich = false

    /// Ein offenes Blatt hält das Beenden auf — AppKit weist den Befehl ab,
    /// bevor der Delegat davon erfährt. Erst schließen, dann sichern, dann gehen.
    ///
    /// **Freigegeben wird hier nichts:** Das Blatt schreibt beim Verschwinden
    /// noch (`onDisappear`), also hat `beendenErlauben()` das letzte Wort — dort
    /// wird ein letztes Mal gesichert, und erst dort zeigt sich, ob dabei etwas
    /// verlorenginge.
    func beenden() {
        beendetGleich = false
        beendenAmArchivAngehalten = false
        // Steht eine Rückfrage, wartet das Beenden auf ihre Antwort: Die App nimmt
        // sie nie selbst weg und legt keine zweite darüber — SwiftUI schlösse das
        // Alert-Blatt sonst mitten im Layout, was macOS 26 abstürzen ließ (E315, B82, Z14c4-10).
        guard !alertSteht else {
            nachVornFuerFrage()
            return
        }
        // In der Lücke nach einer Antwort prallt es ab, mit Ton; ein erneutes beendet (E436).
        guard !frageSperrtBefehl() else { return }
        // Ein Dialog des Systems hängt am Hauptfenster: Von hier lässt er sich nicht schließen, und AppKit weist das
        // Beenden ab, solange er hängt (nachgestellt gemessen am 12.12.2026). Es prallt ab, mit Ton — ohne die Nachwahl
        // zu verschieben und ohne wartende Rückfragen zu leeren (E2044, Z-BP7C-08). Ein früher zurückgehaltenes Skript
        // erfährt den Grund hier, ein neues über `beendengrundJetzt`.
        guard !Self.beendenPralltAmBogenAb(boegen: Dialogort.systemboegen, haengt: Self.blattHaengt()) else {
            systemton()
            beendenAbgelehnt?(Self.beendengrund(frage: nil, wartete: false, blatt: true))
            return
        }
        // Leitet die App gerade den Schlüssel ab, etwa nach „Ändern“, prallt es ebenso ab: Sie endete sonst, bevor die neue
        // Passphrase gilt, und niemand erführe es (G110-08, E2414). Das nächste beendet.
        guard !schluesselarbeitAussteht else {
            systemton()
            beendenAbgelehnt?(Self.beendengrund(frage: nil, wartete: false, blatt: true))
            return
        }
        // Ungesicherte Änderungen im Vorhaben-Blatt oder im Sitzplan-Editor: erst die Frage wie hinter „Abbrechen“ (A105-01).
        if entwurfsblattBeimBeendenFragen(dann: { [weak self] in self?.beenden() }) { return }
        // Ein geändertes Blatt „Lernende“ fragt zuerst (E300) — geschlossen verlöre es seinen Entwurf.
        if lernendenblattBeimBeendenFragen(dann: { [weak self] in self?.beenden() }) { return }
        // Ebenso die Unterblätter des Stundenplans an ⌘K (3.0.0): geschlossen verlören sie ihre Eingabe.
        if stundenplanbogenBeimBeendenFragen(dann: { [weak self] in self?.beenden() }) { return }
        let warEinBlattOffen = dialogOffen
        // Die Nachwahl käme mit dem Schließen als Blatt wieder und hielte
        // AppKit am Beenden fest — der nächste Start fragt ohnehin erneut.
        nachwahlVerschoben = true
        // Was noch in einem Feld steht, gilt zuerst — auch der Titel einer Kachel im Raster, getippt und nicht mit ⏎
        // bestätigt (VK1, E2212): ⌘Q nimmt dem Feld die Schreibmarke nicht. Die Blätter, die fragen, haben vorher schon
        // abgeschlossen; in einem Formular bleibt die Übergabe im Blatt, das hier schließt.
        Schreibende.abschliessen()
        // Steht „Datei entsperren“ oder folgt es einem Blatt, das gerade schließt, endet auch die Anfrage dieser Datei, wie bei
        // „Abbrechen“ im Blatt. Bleibt die App offen, gälte die Datei sonst bis zum Neustart als offen (G110-08, E2404). Eine
        // gesperrte eigene Planung bleibt gesperrt.
        if offenerDialog == .entsperren || naechsterDialog == .entsperren { entsperrungAbbrechen() }
        // Ebenso das Blatt „Verschlüsselung“: Was nach dem Einrichten folgen sollte, etwa die Sicherungskopie, endet mit ihm (E2424).
        if offenerDialog == .verschluesselung || naechsterDialog == .verschluesselung { verschluesselungVerwerfen() }
        alleDialogeSchliessen()
        beimBeendenSichern()

        if let fragen = verlustfrage() {
            fragen()
            return
        }
        beendetGleich = true

        guard warEinBlattOffen else {
            appBeenden()
            // Zurück heißt abgelehnt — an einer Frage, im Archiv oder an einem Blatt
            // (`applicationShouldTerminate` kennt nur `.terminateNow` und `.terminateCancel`);
            // der AppleEvent-Griff meldet es mit Grund.
            beendetGleich = false
            return
        }
        takt.gleich { [self] in
            await Planungsspeicher.blaetterAbloesenAbwarten()
            // Der Halt im Archiv zählt nur aus diesem Versuch (Z-AU3-05).
            beendenAmArchivAngehalten = false
            appBeenden()
            // Zurück heißt abgelehnt — ein Skript, das auf das Beenden wartet, erfährt hier den Grund (B90, E416);
            // eine Frage ohne eigenen Grund heißt „Eine Rückfrage steht“ (Z-AU3-05).
            beendetGleich = false
            let frage = rueckfrage
            beendenAbgelehnt?(Self.beendengrund(frage: frage, wartete: frage != nil && frage?.skriptgrund == nil,
                                                archiv: beendenAmArchivAngehalten, blatt: true,
                                                handlung: handlungAussteht, aufKlassen: bogenAufKlassen))
        }
    }

    /// Die Fragen nach den ungesicherten Änderungen — am Blatt hinter „Abbrechen“ und beim Beenden dieselben (A105-01).
    static let vorhabenVerwerfenfrage = "Die Änderungen an diesem Vorhaben verwerfen?"
    static let sitzplanVerwerfenfrage = "Die Änderungen am Sitzplan verwerfen?"
    /// An einem offenen Bogen des Blatts „Lernende“ und an den Unterblättern des Stundenplans, nur beim Beenden.
    static let bogenVerwerfenfrage = "Den offenen Bogen verwerfen?"

    /// „Verwerfen“ ist geantwortet, das Beenden geht weiter (A105-01). Gilt nur für dieses eine: Kehrt es um, bevor das
    /// Blatt zugeht, oder entfällt es, fragt das nächste wieder.
    @ObservationIgnored private var entwurfAufgegeben = false

    /// Beim Beenden mit ungesicherten Änderungen im Vorhaben-Blatt oder im Sitzplan-Editor (A105-01, E2122): dieselbe
    /// Frage wie hinter „Abbrechen“. `true`, wenn das Beenden auf die Antwort wartet oder abprallt; nach „Verwerfen“ setzt
    /// `dann` es fort, und das Blatt geht mit den übrigen zu.
    ///
    /// Liegt über dem Blatt ein Dialog des Systems oder das Blatt mit den Materialien, stünde die Frage verdeckt. Das
    /// Beenden prallt dann ab, mit Ton, wie an einem Dialog des Systems am Hauptfenster (E2044).
    func entwurfsblattBeimBeendenFragen(dann: @escaping @MainActor () -> Void) -> Bool {
        guard !entwurfAufgegeben else { return false }
        // Was gerade getippt wird, zählt mit, wie nach einem Klick auf „Abbrechen“ (E2126).
        if vorhabenDialog != nil || offenerDialog == .sitzplan { Schreibende.abschliessen() }
        let ort: Rueckfrageort
        if vorhabenDialog != nil, vorhabenblattVeraendert?() == true {
            ort = .vorhaben
        } else if offenerDialog == .sitzplan, sitzplanblattVeraendert?() == true {
            ort = .sitzplan
        } else {
            return false
        }
        guard ortAngezeigt(ort) else {
            systemton()
            beendenAbgelehnt?(Self.beendengrund(frage: nil, wartete: false, blatt: true))
            return true
        }
        nachVornFuerFrage()
        fragen(ort == .vorhaben ? Self.vorhabenVerwerfenfrage : Self.sitzplanVerwerfenfrage, bestaetigung: "Verwerfen",
               gefahr: true, ort: ort, ablehnung: "Weiter bearbeiten", nachDemSchliessen: true) { [weak self] in
            // Beantwortet: Ein zweites ⌘Q bis dahin fragt nicht erneut. Entfällt das Beenden, fragt das nächste wieder.
            self?.entwurfAufgegeben = true
            self?.nachDerAntwort(entfaellt: { [weak self] in self?.entwurfAufgegeben = false }) { [weak self] in
                defer { self?.entwurfAufgegeben = false }
                dann()
            }
        }
        return true
    }

    /// Prallt „Beenden“ an einem Dialog des Systems am Hauptfenster ab (E2044)? Nur, wenn er gezählt ist und wirklich
    /// ein Bogen hängt: Bliebe der Zähler je stehen, ohne dass etwas hängt, ginge das Beenden sonst nie mehr durch
    /// (RR-BP7C-02; nach einem Druck auf einen echten Drucker steht er wieder auf null, von Hand gemessen, E2107). Rein
    /// entschieden, damit prüfbar.
    nonisolated static func beendenPralltAmBogenAb(boegen: Int, haengt: Bool) -> Bool { boegen > 0 && haengt }

    /// Gleich nach einem abgelehnten `terminate` gemessen: Hing ein Blatt oder ein modales Fenster, fragte
    /// AppKit den Delegaten gar nicht (Z-AS4a-09).
    static func blattHaengt() -> Bool {
        guard let app = NSApp as NSApplication? else { return false }
        return app.windows.contains { $0.attachedSheet != nil } || app.modalWindow != nil
    }

    /// Wartet, bis kein Blatt mehr angeheftet und kein modales Fenster mehr
    /// offen ist — höchstens rund 1,2 s. AppKit weist `terminate` bei
    /// angeheftetem Blatt ab, noch bevor der Delegat gefragt wird; wer ein
    /// Blatt schließt und gleich gehen will, wartet hier. Die eine Stelle
    /// dafür — trüge `beenden()` die Schleife allein, schlössen die
    /// Prüfstände ihre Blätter und gingen ungebremst: `--abbild` bliebe
    /// stehen.
    static func blaetterAbloesenAbwarten() async {
        guard let app = NSApp as NSApplication? else { return }
        for _ in 0..<30 {
            let offen = app.windows.contains { $0.attachedSheet != nil }
            if !offen, app.modalWindow == nil { return }
            try? await Task.sleep(for: .milliseconds(40))  // E561: Zeitgeber (AppKit) — warten, bis AppKit die Blätter abgelöst hat
        }
    }

    /// Was auf ein freies Fenster gewartet hat, kommt, sobald ein Blatt abgelöst ist: das vorgemerkte Blatt, die
    /// Nachwahl, Angebote und Fragen, das Update-Blatt. Die eine Stelle dafür — nach einem Blatt (`Hauptansicht`) und
    /// nach einem Dialog des Systems, der als Bogen am Hauptfenster hing (seit 2.9.8, HP7-03).
    func nachAbgeloestemBlatt() async {
        await Planungsspeicher.blaetterAbloesenAbwarten()
        naechstenDialogOeffnen()
        nachwahlPruefen()
        angeboteUndFragenPruefen()
        updateAnzeigenPruefen()
    }

    /// F-23.3: Beim Start lag Klartext, wo diese App zuletzt selbst verschlüsselt schrieb (gesetzt in `standAufnehmen`).
    private(set) var klartextAlarm = false

    private(set) var meldungen: [Meldung] = []

    var sicherungGestoert: Bool { sicherung.gestoert }

    var letzteSicherung: Date? { sicherung.letzteSicherung }

    /// Das Einrasten steht an dieser einen Stelle, damit Regler, Tastenkürzel
    /// und der wiederhergestellte Wert dieselben Stufen liefern.
    var spaltenbreite: Double {
        didSet {
            let neu = Kennwerte.spalteRasten(spaltenbreite)
            if neu != spaltenbreite { spaltenbreite = neu; return }
            Einstellungen.setzen(neu, Einstellungen.Schluessel.spaltenbreite)
        }
    }

    var erscheinung: Erscheinung {
        didSet { Einstellungen.setzen(erscheinung.rawValue, Einstellungen.Schluessel.erscheinung) }
    }

    // ── Sicherungskopie beim Beenden — geführt im Sicherungsdienst ────────

    var autoexportAktiv: Bool {
        get { sicherung.kopieAktiv }
        set { sicherung.kopieAktiv = newValue }
    }

    /// Leer heißt: noch keiner gewählt. Ein anderer Zielordner ist eine andere
    /// Lage — was für den alten gelesen wurde, gilt nicht mehr (E236, v77).
    var autoexportOrdner: String {
        get { sicherung.kopieOrdner }
        set {
            guard newValue != sicherung.kopieOrdner else { return }
            sicherung.kopieOrdner = newValue
            sitzungsmarke &+= 1
        }
    }

    var letzterAutoexport: Date? { sicherung.letzteKopie }

    // ── Verschlüsselung — geschrieben in Planungsspeicher+Verschluesselung.swift ───

    /// Eine Datei von außen unter fremdem Schlüssel wartet auf ihre Freigabe —
    /// neben der Sitzung: Die Ablage bleibt dabei offen. Die Freigabe der
    /// Ablage selbst steckt in `sitzung` (`.gesperrt`). Geleert wird sie erst
    /// nach dem Blatt — dann holt sie den vorgemerkten Stand nach (B62, v75).
    var dateiEntsperrung: Entsperrung? { didSet { statusNachholenWennFrei() } }

    /// Eine Entsperrung rechnet oder wartet gerade: die Abfrage von Touch ID ebenso wie die Ableitung aus Passphrase
    /// oder Wiederherstellungsschlüssel (gemessen am 10.12.2026, Z-BP3C-07).
    var entsperrungLaeuft = false

    var entsperrungFehler: String?

    var entsperrungsweg: Entsperrungsweg = .passphrase

    /// Das Häkchen „Mit Touch ID öffnen“ im Blatt — wie bei Numbers: Nach der
    /// nächsten Freigabe per Passphrase oder Wiederherstellungsschlüssel bekommt
    /// dieser Mac seine Enklaven-Wicklung, notfalls neu; ohne Häkchen verliert
    /// er sie. Im Speicher, damit der Prüfstand es schalten kann.
    var enklaveMerken = false

    /// Die Wicklung dieses Macs ließ sich nicht öffnen — ein neuer oder neu
    /// aufgesetzter Mac; das Blatt sagt es dazu.
    var enklaveWicklungPasstNicht = false

    /// Trägt der offene Tresor eine Wicklung für diesen Mac? Für den Schalter
    /// unter „Einstellungen“ — beobachtbar, was der Tresor selbst nicht ist.
    var enklaveEingerichtet = false

    /// Nur für Prüfungen: den Enklaven-Schlüssel auch im Prüfstand anlegen.
    /// Das Anlegen fragt nicht nach; erst das Öffnen verlangt die Freigabe.
    var enklaveImPruefstandAnlegen = false

    /// Wartet auf die Antwort zu Klartext-Sitzplänen (E43): das Angleichen der
    /// Wicklung dieses Macs nach dem Entsperren — es liefe sonst als Übergang
    /// über die unbestätigten Pläne, ehe die Frage beantwortet ist (F04).
    /// Beide Antworten holen es nach.
    var nachSitzplanantwort: (@MainActor () -> Void)?

    /// Rettungskopien, die nach einer Übernahme im Klartext neben der versiegelten Planung liegen (E1543): Über sie
    /// entscheidet der Nutzer in einer eigenen Rückfrage (E1547) — nach der zu den Sitzplänen, wenn auch die steht.
    @ObservationIgnored var klartextRettungskopien: [String] = []
    /// A2 (E1859): der Name der gestempelten Kopie der Fassung davor, wenn der Start ohne `planung.json` sie nachweislich
    /// bewahrt hat — sonst `nil`.
    @ObservationIgnored private(set) var fassungDavorBewahrt: String?

    /// Wird erst nach dem bestätigten Wiederherstellungsblatt zum Tresor der Ablage.
    var vorbereitung: Tresor?
    /// Was aus der Wicklung dieses Macs bei der Vorbereitung wurde (E139,
    /// N64-02): angelegt mit welcher Bedingung, nicht verfügbar oder gescheitert
    /// mit Grund — Schritt 2 des Blatts und die Meldung nach dem Einschalten
    /// lesen daraus, nicht aus dem Gerät. `nil`: keine Vorbereitung im Gang.
    var vorbereitungGeraet: Tresor.Geraetewicklung?
    /// Ob auf diesem Mac Biometrie eingerichtet ist — im Augenblick des
    /// Anlegens gefragt (E140, N64-01). Vorgabe: das Gerät; die Prüfungen
    /// spritzen eine Quelle ein und stellen sie im Prozess um.
    var biometrieQuelle: () -> Bool = { Tresor.biometrieEingerichtet }

    /// Woher die Kennung eines kopierten Vorhabens kommt. Vorgabe: Zeit und Zufall. Die Prüfungen geben hier doppelte
    /// vor (G110-20).
    @ObservationIgnored var kennungsquelle: (String) -> String = { Kennung.neu($0) }

    var nachEinrichtung: (@MainActor () -> Void)?

    var freigabegriff: Freigabegriff?

    /// Das Blatt hat abgebrochen, während die Abfrage stand: Das Ende der Abfrage darf
    /// dann kein Blatt mehr öffnen.
    var freigabeStillAbgebrochen = false

    /// Zählt jedes neue Entsperrungsziel und jeden Abbruch: Ein Ergebnis der
    /// Schlüsselableitung, dessen Ziel inzwischen gewechselt hat, wird verworfen.
    var entsperrungsgeneration = 0

    /// Einrichten, Passphrase ändern oder Erneuern rechnet gerade abseits des
    /// Hauptstrangs (PBKDF2, Wicklungen); die Blätter sperren derweil ihre
    /// Knöpfe und nehmen keine zweite Eingabe an.
    var schluesselarbeitLaeuft = false { didSet {
        if schluesselarbeitLaeuft && !oldValue {  // nur der Wechsel zählt (Z-H8N-02)
            schluesselarbeitBegonnen &+= 1
            schluesselarbeitGeneration = schluesselgeneration
        }
        statusNachholenWennFrei()
    } }
    /// Die Schlüsselarbeit läuft, und ihr Ergebnis wird noch gebraucht. Nach „Abbrechen“ rechnet sie zwar zu Ende, wird
    /// aber verworfen: Dann hält sie das Beenden nicht auf (E2414).
    var schluesselarbeitAussteht: Bool { schluesselarbeitLaeuft && schluesselarbeitGeneration == schluesselgeneration }
    /// Der Stand von `schluesselgeneration`, als die laufende Schlüsselarbeit begann.
    @ObservationIgnored private var schluesselarbeitGeneration = 0
    /// Beginnt eine Schlüsselarbeit noch im Klick oder Tastendruck, für die Blätter. Eine gewöhnliche `Task` liefe erst
    /// danach an, und ein ⌘Q, das schon wartet, käme ihr zuvor (ohne Fenster gemessen am 28.12.2026, BY-R-01): Es träfe
    /// ein, bevor `schluesselarbeitLaeuft` steht.
    @discardableResult
    func schluesselarbeitAnstossen(_ arbeit: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        Task.immediate { @MainActor in await arbeit() }
    }
    /// Wie oft eine Schlüsselarbeit begann — ein bleibendes Signal für Prüfungen: `schluesselarbeitLaeuft` ist kurzlebig, unter
    /// Last beginnt und endet eine Arbeit zwischen zwei Abfragen (H-AX9-08, E860).
    @ObservationIgnored private(set) var schluesselarbeitBegonnen = 0

    /// Zählt jedes Verwerfen (Abbrechen, Blatt zu) und jeden Wechsel des
    /// Sitzungsschlüssels: Ein Ergebnis der Schlüsselarbeit, dessen Anlass
    /// inzwischen dahin ist, wird verworfen.
    var schluesselgeneration = 0

    // ── Nachwahl: Zugriff auf bisher genutzte Ordner — geschrieben in Planungsspeicher+Nachwahl.swift ───

    /// Gespeicherte Ordner ohne Lesezeichen — nur im Sandbox; ein Prüflauf hat
    /// keine, sofern er sie nicht vorgibt.
    var ausstehendeFreigaben: [Ordnerfreigabe] = []

    /// „Später“ gilt für diese Sitzung; der nächste Start fragt wieder.
    var nachwahlVerschoben = false

    /// Für Prüfstand und Abbild: das Blatt auch ohne Sandbox.
    var nachwahlProbe = false

    // ── Ersteinrichtung — geschrieben in Planungsspeicher+Ersteinrichtung.swift ───

    var ersteinrichtungsschritt: Ersteinrichtungsschritt = .verschluesselung

    /// Ein anderes Blatt hat die Ersteinrichtung abgelöst, bevor ihre letzte
    /// Frage beantwortet war: Die Ersteinrichtung geht weiter, sobald wieder nichts offen ist
    /// — bei dem Schritt, den sie erreicht hatte (B67, E239, v77). Die Wahl
    /// des Zielordners ohne Schlüssel ist der eine Weg, auf dem das geschieht;
    /// ob die Verschlüsselung danach eingerichtet oder abgebrochen wird,
    /// ändert daran nichts.
    var ersteinrichtungFortsetzen = false

    /// Wie Frage 1 vor der ersten Planung ausging (v84, AT6: D1b, E355, E477 b) — nur in der Sitzung (E536).
    var verschluesselungsfrage: Verschluesselungsfrage = .offen

    /// Eine Übernahme einer versiegelten Planung begann in Frage 1 (E716) — gelingt eine, ist Frage 1 beantwortet (E355).
    /// Fällt erst mit dem Gelingen, nicht mit „Abbrechen“ (Z-AW1bM-01).
    @ObservationIgnored var uebernahmeAusFrage1 = false

    /// Der Hinweis gegen den Rückweg ist gelesen (E286, E297; seit 2.5.0 der
    /// neue Merker, E972) — aus den Einstellungen, im Prüflauf nur hier (dort
    /// schreibt niemand hinein).
    var rueckwegHinweisGezeigt: Bool = Einstellungen.wert(Einstellungen.Schluessel.rueckwegHinweis) ?? false

    // ── Tour durch die Oberfläche — geschrieben in Planungsspeicher+Tour.swift ───

    var tourSchritt: Tourschritt?

    /// Die Beispielzelle („K6a, KW 33“) — vom Raster gesetzt, für den Kartentext.
    var tourZelle = ""

    /// Nach dem Anlegen einer Planung vorgemerkt; gefragt wird, sobald kein
    /// Blatt mehr offen ist (Ersteinrichtung zuerst). Übersteht seit 3.1.0 einen Neustart (G110-07).
    var tourAnbieten: Bool = Einstellungen.wert(Einstellungen.Schluessel.tourAussteht) ?? false {
        didSet { if tourAnbieten != oldValue { Einstellungen.setzen(tourAnbieten, Einstellungen.Schluessel.tourAussteht) } }
    }

    var tourAngebotenInSitzung = false

    // ── Sitzplan — geschrieben in Planungsspeicher+Sitzplan.swift ─────────

    /// Die Klasse, deren Sitzplan der Editor zeigt — der Dialogzustand neben
    /// `offenerDialog`.
    var sitzplanKlasse: String?

    /// Wohin es nach dem Editor zurückgeht (⌘K), sonst ins Hauptfenster.
    var sitzplanRueckweg: Dialogfenster?

    /// Der Entwurf, wie ihn der Editor gerade hält — für ⌘P und ⇧⌘P aus der
    /// Menüleiste, die das Blatt nicht sehen.
    var sitzplanEntwurf: Sitzplan?

    /// Der Verlauf des Sitzplanblatts — der zweite Schauplatz (E82).
    ///
    /// Er liegt hier und nicht im Blatt, weil das Menü ihn erreichen muss: ⌘Z
    /// gehört dem Blatt, solange es offen ist. Den Entwurf selbst trägt das
    /// Blatt; wie er zurückgelegt wird, sagt ihm `sitzplanEntwurfSetzen`.
    let sitzplanverlauf = Ruecknahme<Sitzplan>()

    /// Wie der Entwurf ins Blatt zurückkommt — vom Blatt hereingereicht.
    @ObservationIgnored private var sitzplanEntwurfSetzen: (@MainActor (Sitzplan) -> Void)?

    /// Sagt VoiceOver den Schritt an, den ⌘Z oder ⇧⌘Z am Sitzplan nimmt; die Suite zählt hier nur mit. Der Schritt zählt vorweg als
    /// Fokuswechsel: Nimmt er den gewählten Tisch fort, meldet die Fläche das erst mit dem nächsten Zeichnen.
    @ObservationIgnored var sitzplanschrittAnsagen: @MainActor (String) -> Void = {
        Ansager.gemeinsam.fokusGewechselt()
        Ansager.gemeinsam.ansagen([Ansageeintrag(id: UUID(), warnung: false, text: $0, einzeln: true)])
    }

    /// Ob das Blatt offen ist — daran hängt, wem ⌘Z gehört (E87). Beobachtbar,
    /// damit der Menütitel den Wechsel mitbekommt; der Griff daneben nicht,
    /// denn eine Funktion ändert sich nicht, sie ist nur da.
    private(set) var sitzplanblattOffen = false

    /// Die Kennung des Editors, der gerade angemeldet ist (H2, E2199). `entwurfAendern` im Editor prüft sie zuerst: Was
    /// ein Feld nach dem Schließen seines Editors übergibt, ändert Entwurf und Verlauf des nächsten nicht mehr (gemessen
    /// als SP8 und SP9). Vergeben beim Anmelden, zurückgenommen, sobald `offenerDialog` den Editor verlässt.
    @ObservationIgnored private(set) var sitzplanblattKennung: UUID?

    /// Ob der Sitzplan-Editor ungesicherte Änderungen hält, auch eine getippte Namensliste — danach fragt das Beenden
    /// (A105-01). Vom Blatt hereingereicht, wie am Vorhaben-Blatt.
    @ObservationIgnored private(set) var sitzplanblattVeraendert: (@MainActor () -> Bool)?

    /// Das Blatt tritt an: Ab jetzt gilt sein Verlauf. Zurück kommt die Kennung dieser Anmeldung.
    @discardableResult
    func sitzplanblattUebernimmt(veraendert: (@MainActor () -> Bool)? = nil,
                                 _ setzen: @escaping @MainActor (Sitzplan) -> Void) -> UUID {
        let kennung = UUID()
        sitzplanblattKennung = kennung
        sitzplanEntwurfSetzen = setzen
        sitzplanblattVeraendert = veraendert
        sitzplanblattOffen = true
        return kennung
    }

    /// Das Blatt geht: Sein Verlauf gilt nicht mehr und ist fort.
    func sitzplanblattGibtAb() {
        sitzplanblattKennung = nil
        sitzplanEntwurfSetzen = nil
        sitzplanblattVeraendert = nil
        sitzplanblattOffen = false
        sitzplanverlauf.leeren()
    }

    // ── Lernende — geschrieben in Planungsspeicher+Lernende.swift ────────

    /// Womit das Blatt „Lernende“ aufgeht — gesetzt beim Öffnen, gelesen vom
    /// Blatt beim Erscheinen.
    var lernendenVorgabe: Lernendenvorgabe?

    /// Termine, deren Vorhaben ein Handgriff der Planung nahm — gemerkt für ihr
    /// Widerrufen (E293: Gelöscht gehen immer beide, widerrufen kommen beide).
    /// Nur für die Sitzung, wie der Verlauf.
    @ObservationIgnored var terminablage: [String: Terminablage] = [:]

    /// Der Verlauf des Blatts „Lernende“ — ein eigener Schauplatz wie der
    /// Sitzplan-Editor: Das Blatt arbeitet auf einem Entwurf, „Übernehmen“
    /// schreibt ihn. Hier und nicht im Blatt, weil das Menü ihn erreichen muss.
    let lernendenverlauf = Ruecknahme<Lernendenbestand>()

    /// Wie der Entwurf ins Blatt zurückkommt — vom Blatt hereingereicht.
    @ObservationIgnored private var lernendenEntwurfSetzen: (@MainActor (Lernendenbestand) -> Void)?

    /// Ob das Blatt steht — daran hängt, wem ⌘Z gehört.
    private(set) var lernendenblattOffen = false

    /// Die Kennung des Blatts „Lernende“, das gerade angemeldet ist (N107-07, E2200), wie `sitzplanblattKennung`.
    /// `entwurfAendern` im Blatt prüft sie zuerst: Was ein Feld nach dem Schließen seines Blatts übergibt, meldet im
    /// Verlauf des nächsten keinen Schritt mehr an (gemessen als LE6a). Vergeben beim Anmelden, zurückgenommen, sobald
    /// `offenerDialog` das Blatt verlässt.
    @ObservationIgnored private(set) var lernendenblattKennung: UUID?

    /// Wie oft eine der beiden Kennungen eine Übergabe abgewiesen hat (M107-01, E2201). Nur für den Prüfstand: Daran
    /// zeigt sich in SP9, LE6a und LE6b, dass das alte Feld übergeben hat und die Kennung gefragt wurde. Ohne das könnte
    /// ein Fall grün sein, weil gar nichts übergeben wurde. Ein stehendes Blatt ohne Anmeldung zählte hier auch.
    @ObservationIgnored private(set) var abgewieseneUebergaben = 0

    /// Ein Blatt ohne gültige Anmeldung wollte Entwurf oder Verlauf ändern.
    func uebergabeAbgewiesen() { abgewieseneUebergaben += 1 }

    /// Wie lange eine Rückfrage, die auf eine andere am selben Ort folgt, wartet:
    /// Das Schließen der ersten setzt die Rückfrage dieses Orts zurück — eine
    /// sofort gestellte zweite ginge mit ihr.
    static let folgefrageVerzug = 0.35

    /// Was das offene Blatt für die Fragen beim Beenden hereinreicht (E300, E303).
    @ObservationIgnored var lernendenblattGriff: Lernendenblattgriff?

    /// Eine Planung anderer Herkunft, die ⌘O öffnen will — bis das Blatt entscheidet (E305).
    var schuljahrwechsel: Schuljahrwechsel?

    /// Womit das Blatt „Neue Planung“ aufgeht — nur von Abbildern (`ABBILD_NEUEPLANUNG`, `ABBILD_FELD`) und der
    /// Dialogprobe (E628) gesetzt, gelesen beim Erscheinen (AP14c-2).
    @ObservationIgnored var neuePlanungVorgabe: Neuplanungsvorgabe?

    /// Eine IServ-Datei für den Bogen am Blatt „Neue Planung“ — nur Prüfstand und Abbild setzen sie, wenn das Blatt
    /// steht; das Blatt liest sie ohne Dateiwahl und öffnet den Bogen. Beobachtet: keine Frist im Programm (E610).
    var neuePlanungImportdatei: URL?

    /// Die Lage des Bogens „Lerngruppen zuordnen“ für Prüfstand und Abbild (E629, E630) — gesetzt, wenn das Blatt „Neue
    /// Planung“ oder „Neues Schuljahr öffnen“ steht; das Blatt öffnet den Bogen in dieser Lage und verwirft die Vorgabe.
    /// Beobachtet: keine Frist im Programm (wie E610).
    var zuordnungsbogenVorgabe: Zuordnungslage?

    /// Fragen, die kamen, während eine andere sichtbar stand — sie erscheinen
    /// nach deren Antwort (E317, B82).
    @ObservationIgnored var wartendeRueckfragen: [Rueckfrage] = []

    /// Fortsetzungen nach einer Antwort, die noch ausstehen — solange eine
    /// aussteht, holt die Warteschlange nichts nach: Die Folgefrage der
    /// beantworteten geht jeder wartenden vor (Z14c4-12, E319).
    @ObservationIgnored private(set) var ausstehendeFortsetzungen = 0

    /// Bestätigte Handlungen, die auf das Ende ihres Alerts warten (`nachDemSchliessenAusfuehren`) — nicht die
    /// übrigen Fortsetzungen: Archivlöschungen holt das Beenden selbst nach (Z-AS2a-07), „Trotzdem beenden“ und
    /// das Weiter des Beendens sind selbst das Beenden.
    @ObservationIgnored private(set) var verschobeneHandlungen = 0

    /// Das Alert ist fort, eine verschobene Handlung steht noch aus — die Lücke (AU4c). Befehle, das Beenden
    /// und die Eingaben prallen dann ab (E435–E437). Steht inzwischen eine Frage, wartet die Handlung auf sie,
    /// und die Lücke sperrt nicht mehr — hinter einer Frage, die nicht zu sehen ist, sperrte sie sonst für
    /// immer (Z-AU4c-04).
    var handlungAussteht: Bool { verschobeneHandlungen > 0 && rueckfrage == nil }

    /// Laufen gerade Fortsetzungen? Deren Weiter (Beenden, ⌘Z) geht an der Sperre einer anderen Lücke vorbei:
    /// Die Sperre gilt Eingaben, nicht der App selbst (Z-AU4c-10). Ein Zähler, kein Schalter (Z-AU4c-18).
    @ObservationIgnored private var laufendeFortsetzungen = 0
    private var inFortsetzung: Bool { laufendeFortsetzungen > 0 }

    /// Für den Ereignis-Monitor der App (Z-AU4c-01/-02): In der Lücke prallen Tasten und Klicks ab, mit Ton.
    func eingabeSperrt() -> Bool {
        guard handlungAussteht else { return false }
        gesperrteBefehle += 1
        systemton()
        return true
    }

    /// Der Grund für ein Skript, dessen Beenden zurückkam — gebildet aus dem Zustand jetzt (Z-AU4c-07).
    /// `wartete`: Vor dem Beenden stand ein Alert. Blendete es nur noch aus, steht keine Frage — es gilt
    /// die Lücke (Z-AU4c-06). Die Frage ist die gesetzte oder die unter einem Bogen wartende (Z-AU3-12).
    func beendengrundJetzt(wartete: Bool) -> String {
        Self.beendengrund(frage: frageFuerSkript, wartete: wartete && !handlungAussteht, archiv: beendenAmArchivAngehalten,
                          // Ein gezählter Bogen am Hauptfenster zählt mit: Kommt das Fenster erst aus dem Dock, hängt
                          // noch nichts (RR-BP7C-01). Ebenso, solange die App den Schlüssel ableitet (E2414).
                          blatt: Planungsspeicher.blattHaengt() || Dialogort.systemboegen > 0 || schluesselarbeitAussteht,
                          handlung: handlungAussteht,
                          aufKlassen: bogenAufKlassen)
    }

    /// Für die Knöpfe der Blätter (E437): In der Lücke prallt der Knopf ab wie ein Befehl, mit Ton —
    /// ohne das Blatt im Klick umzubauen (kein `.disabled`, Gattung B88). Die zweite Linie hinter dem Monitor.
    func blattknopf(_ handlung: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        { [weak self] in
            guard self?.frageSperrtBefehl() != true else { return }
            handlung()
        }
    }

    /// Bestätigte Löschungen im Archiv, die auf das Ende ihres Alerts warten — das Beenden
    /// führt sie vorher noch aus (Z-AS2a-07). Geschrieben in `Planungsspeicher+Lernende.swift`.
    /// Eine bleibt hier, bis sie angewandt ist, auch während sie das Archiv abseits liest (F-02);
    /// `loeschen` nimmt, was dabei gelesen wurde — `nil`: Dann liest sie selbst, gleichlaufend.
    @ObservationIgnored var ausstehendeArchivloeschungen: [(kennung: UUID,
                                                            loeschen: @MainActor (Lernendendienst.Archivbefund?) -> Void)] = []

    /// Die letzte Löschung, die das Archiv abseits liest — die nächste liest erst nach ihr; wartet eine hinter einer
    /// Frage oder einem ausblendenden Alert, liest sie danach neu. So schreibt keine einen Stand von vor einer anderen
    /// (F-02, Z-AS2a-02, E962). In `+Lernende.swift`.
    @ObservationIgnored var archivloeschungskette: Task<Void, Never>?

    /// Die Löschungen, deren Fortsetzung schon lief und die jetzt abseits lesen, auf die vorige warten oder nach dem
    /// Lesen hinter einer Frage oder einem ausblendenden Alert warten (F-02, Z-BA3-01, E962) — bis v88 wären sie in
    /// der Fortsetzung gleich geschehen. In `+Lernende.swift`.
    @ObservationIgnored var archivloeschungenUnterwegs: Set<UUID> = []

    /// Wie oft das Archiv sich nicht schreiben ließ — das Beenden sieht daran, ob eine
    /// ausstehende Löschung scheiterte (Z-AS2a-08), auch eine nach „Trotzdem beenden“ (Z-AU2-04).
    /// Geschrieben in `+Lernende.swift`.
    @ObservationIgnored var archivSchreibfehler = 0

    /// Was die Fortsetzung einer Löschung im Archiv eben las — nur, solange sie läuft, und nur für das erste
    /// Schreiben in `dann`, vor jeder anderen Änderung am Archiv: Es nimmt den Befund, statt das Archiv noch
    /// einmal zu entschlüsseln (B94, E454). In `+Lernende.swift`.
    @ObservationIgnored var archivVorgelesen: Lernendendienst.Archivbefund?

    /// Wie oft ein Befehl oder eine Eingabe abprallte — an einer sichtbaren Rückfrage oder in der Lücke danach;
    /// für den Prüfstand (Z14c4-05, AU4c).
    @ObservationIgnored private(set) var gesperrteBefehle = 0

    /// Ob eine Rückfrage als Alert zu sehen ist (E315) — die Prüfungen geben es vor.
    @ObservationIgnored var rueckfrageSichtbar: @MainActor () -> Bool = { Planungsspeicher.alertAngeheftet() }

    /// Das Beenden der App; kehrt es zurück, war es abgelehnt. Die Prüfungen hängen sich ein (E415, E426).
    @ObservationIgnored var appBeenden: @MainActor () -> Void = { NSApp.terminate(nil) }

    /// Ein Skript wartet auf das Beenden: Wird es erst nach dem Schließen der Blätter abgelehnt, erfährt
    /// der AppleEvent-Griff hier den Grund (B90, E416).
    @ObservationIgnored var beendenAbgelehnt: (@MainActor (String) -> Void)?

    /// Das Fenster für die Frage beim Beenden (`fensterFuerFrageSuchen`) — die Prüfungen geben es vor (E425).
    @ObservationIgnored var fensterFuerFrage: @MainActor () -> (@MainActor () -> Void)? = { Planungsspeicher.fensterFuerFrageSuchen() }

    /// Ob an einem Blatt ein Bogen hängt, der kein Alert ist — ein Sichern-, Öffnen- oder
    /// Druckdialog, ein Bogen der Oberfläche (Z-AS3-11). Die Prüfungen geben es vor.
    @ObservationIgnored var bogenSichtbar: @MainActor () -> Bool = { Planungsspeicher.bogenAmBlatt() }

    /// Der Anzeigename einer Datei, wie ihn der Finder zeigt — ohne Endung, wenn er sie ausblendet (Z-AU11-04).
    /// Die Prüfungen geben ihn vor.
    @ObservationIgnored var anzeigenameVon: @MainActor (URL) -> String = { FileManager.default.displayName(atPath: $0.path) }

    /// Das Blatt tritt an. Zurück kommt die Kennung dieser Anmeldung.
    @discardableResult
    func lernendenblattUebernimmt(_ setzen: @escaping @MainActor (Lernendenbestand) -> Void,
                                  griff: Lernendenblattgriff = Lernendenblattgriff()) -> UUID {
        let kennung = UUID()
        lernendenblattKennung = kennung
        lernendenEntwurfSetzen = setzen
        lernendenblattGriff = griff
        lernendenblattOffen = true
        return kennung
    }

    func lernendenblattGibtAb() {
        lernendenblattKennung = nil
        lernendenEntwurfSetzen = nil
        lernendenblattGriff = nil
        lernendenblattOffen = false
        lernendenverlauf.leeren()
    }

    // ── Titel und Einstellungen — geschrieben in Planungsspeicher+Bearbeiten.swift ───

    var titelentwurf: String?

    let titelentpreller = Entpreller()

    // ── Meldungen ─────────────────────────────────────────────────────────

    /// Fängt Meldungen auf, statt sie zu zeigen — solange `neuePlanung` beim Anlegen einschaltet: Wird das Einschalten
    /// zurückgenommen, ersetzt eine Warnung die allgemeine des Übergangs (E478, E529); sonst kommen sie wie gefangen.
    @ObservationIgnored var meldungsfang: [(text: String, art: Meldung.Art)]?

    /// Meldungen, denen eine neuere folgte — im Fuß eines Blatts kommen sie nicht wieder (E856). Am Speicher, nicht an der
    /// Kapsel: Ein neu entstehender Fuß kennte sie sonst nicht (Z-AX9R5-03). Mit der Meldung fällt der Vermerk.
    @ObservationIgnored private(set) var gewicheneMeldungen: Set<UUID> = []

    /// V7 (F103-07, C104-02; E1852): Hier entsteht jede Meldung und mit ihr die Ansage. Steuer- und Richtungszeichen
    /// aus Dateinamen und Systemtexten fallen, wenn die Meldung entsteht (`Meldung.init`, E1949), nicht an jedem
    /// Aufrufer; Zeilenumbrüche bleiben. Auch was der Fang hält, ist bereinigt — er hält Texte, keine Meldungen.
    func melden(_ text: String, _ art: Meldung.Art = .hinweis) {
        if meldungsfang != nil {
            meldungsfang?.append((Planungsdatei.ohneSteuerzeichen(text), art))
            return
        }
        let meldung = Meldung(text: text, art: art)
        gewicheneMeldungen.formUnion(meldungen.map(\.id))
        meldungen.append(meldung)
        fristBeginnen(meldung)
    }

    func meldungSchliessen(_ id: UUID) {
        meldungen.removeAll { $0.id == id }
        gewicheneMeldungen.remove(id)
        gehalteneMeldungen.removeAll { $0 == id }
    }

    /// Meldungen, deren Frist unter einer Rückfrage an der Hauptfläche ablief (RS-D7, E1888): Sie bleiben stehen, und
    /// ihre Frist beginnt neu, sobald die Rückfrage dort nicht mehr steht. Bis 2.9.7 verfielen sie ungelesen — etwa die
    /// Meldungen einer Übernahme unter der Rückfrage zu den Rettungskopien (Z-BN2-02, E1578). Gehalten, nicht neu
    /// gemeldet: Die Meldung behält ihren Platz in der Folge und ihre Kennung. Was die Antwort meldet, steht danach
    /// und ist die jüngste, auch im Fuß eines Blatts, und VoiceOver sagt nichts ein zweites Mal an (der Zug in 2.9.6
    /// meldete neu und scheiterte daran, Z-BN2M-01, -04). In der Folge, in der ihre Fristen abliefen.
    @ObservationIgnored private var gehalteneMeldungen: [UUID] = []

    /// Steht eine Rückfrage an der Hauptfläche, und ist sie dort zu sehen? Nur dann hält der Speicher Meldungen: Eine
    /// Rückfrage an einem Blatt und eine, die nur wartet, halten nichts (Z-BN2M-02). Der Code der Blätter ist
    /// unverändert: Öffnet sich nach der Antwort ein Blatt mit eigener Zeile, zeigt sein Fuß wie bei jeder stehenden
    /// Meldung die jüngste, also auch eine gehaltene mit neu laufender Frist, wenn die Antwort nichts meldete
    /// (Z-BP3D7-01, E1918).
    private var rueckfrageUeberDerHauptflaeche: Bool {
        rueckfrage?.ort == .hauptansicht && ortslage(.hauptansicht) == .sichtbar
    }

    private func fristBeginnen(_ meldung: Meldung) {
        let id = meldung.id
        takt.aufgabe(nach: .milliseconds(meldung.art == .warnung ? 5200 : 2800)) { [weak self] in
            self?.meldungAbgelaufen(id)
        }
    }

    /// Die Frist ist um: Die Meldung geht — außer unter einer Rückfrage an der Hauptfläche (RS-D7). Eine von Hand
    /// geschlossene Meldung steht nicht mehr und wird nicht gehalten.
    private func meldungAbgelaufen(_ id: UUID) {
        guard rueckfrageUeberDerHauptflaeche, meldungen.contains(where: { $0.id == id }) else {
            meldungSchliessen(id)
            return
        }
        if !gehalteneMeldungen.contains(id) { gehalteneMeldungen.append(id) }
    }

    /// Aus den `didSet` von Rückfrage und Blättern (über `vorgemerkteMeldungenZeigen`): Steht die Rückfrage nicht mehr
    /// an der Hauptfläche — beantwortet, entfallen, oder ein Blatt liegt darüber —, beginnt die Frist jeder gehaltenen
    /// Meldung neu, in voller Länge. Die Folge der Meldungen hängt nicht an diesem Aufruf: Sie hält allein, weil
    /// nichts neu gemeldet wird (Z-BP3D7-02). Läuft die neue Frist unter der nächsten Rückfrage ab, wird die Meldung
    /// wieder gehalten.
    private func gehalteneFristenBeginnen() {
        guard !gehalteneMeldungen.isEmpty, !rueckfrageUeberDerHauptflaeche else { return }
        let faellige = gehalteneMeldungen
        gehalteneMeldungen = []
        for meldung in meldungen where faellige.contains(meldung.id) { fristBeginnen(meldung) }
    }

    /// Meldungen, die unter einer Frage oder hinter einem Blatt ungelesen
    /// verfielen — sie erscheinen, sobald nichts davon mehr offen ist; ihre
    /// Uhr läuft erst dann (Z14c4-14, E334). `datei`: die Datei, von der sie sagt,
    /// sie sei nicht geöffnet.
    @ObservationIgnored private var vorgemerkteMeldungen: [(text: String, art: Meldung.Art, datei: URL?)] = []

    /// Keine Frage — auch keine wartende und keine, die eine Fortsetzung noch
    /// stellen kann (Z-AS2-02) —, kein Blatt, auch keins im Kommen, kein Dialog
    /// des Systems am Hauptfenster, als Bogen oder frei (Z-AS2-04): Eine Meldung wäre zu sehen.
    private var meldungZuSehen: Bool {
        rueckfrage == nil && wartendeRueckfragen.isEmpty && ausstehendeFortsetzungen == 0
            && offenerDialog == nil && naechsterDialog == nil && vorhabenDialog == nil
            && Dialogort.systemdialoge == 0
    }

    /// Wie `melden` — steht eine Frage oder ein Blatt, erst danach; derselbe
    /// Text zur selben Datei nur einmal (ein ungeduldiger Doppelklick im Finder).
    func spaeterMelden(_ text: String, _ art: Meldung.Art = .hinweis, datei: URL? = nil) {
        guard !meldungZuSehen else { melden(text, art); return }
        let schluessel = datei.map(Planungsspeicher.dateischluessel)
        // Text und Datei: Zwei Dateien gleichen Namens sind zwei Abweisungen (Z-AS2-11).
        if !vorgemerkteMeldungen.contains(where: { $0.text == text && $0.datei == schluessel }) {
            vorgemerkteMeldungen.append((text, art, schluessel))
        }
    }

    /// Ging die Datei doch noch auf — ein zweites Öffnen derselben Datei, während
    /// das erste fragte —, gilt ihr „nicht geöffnet“ nicht mehr (Z-AS2-01).
    func vorgemerkteMeldungenVerwerfen(datei: URL) {
        let ziel = Planungsspeicher.dateischluessel(datei)
        vorgemerkteMeldungen.removeAll { $0.datei == ziel }
    }

    /// Dieselbe Datei auf jedem Weg — auch über einen Symlink (Z-AS2-12).
    static func dateischluessel(_ url: URL) -> URL { Systemzugriff.vereinheitlicht(url.path) }

    /// Die Datei, deren Öffnen gerade auf eine Entscheidung wartet: ihre Frage
    /// „… wird ersetzt“ (`frage`) oder ihr Blatt „Neues Schuljahr öffnen“.
    @ObservationIgnored var dateiInEntscheidung: (datei: URL, frage: UUID?)?

    /// Steht über diese Datei schon eine Entscheidung an? Dann weist ein zweites
    /// Öffnen still ab — kein „nicht geöffnet“ hinterher, was immer entschieden
    /// wird (Z-AS2-10).
    func entscheidungSteht(ueber url: URL) -> Bool {
        guard let steht = dateiInEntscheidung, steht.datei == Planungsspeicher.dateischluessel(url) else { return false }
        // Das Blatt muss wirklich stehen oder gleich kommen: Ein Sprung schließt es, ohne
        // `schuljahrwechsel` zu leeren (Z-AS2-16).
        guard let frage = steht.frage else {
            return schuljahrwechsel != nil && (offenerDialog == .schuljahrOeffnen || naechsterDialog == .schuljahrOeffnen)
        }
        return rueckfrage?.id == frage || wartendeRueckfragen.contains { $0.id == frage }
    }

    /// Aus den `didSet` von Frage und Blättern, nach einer Fortsetzung und nach
    /// dem letzten Dialog des Systems, frei oder als Bogen (`Dialogort.nachDemSchliessen`). Über eine
    /// Aufgabe wie `statusNachholenWennFrei`: nicht in derselben Änderung — und
    /// erst, wenn ein Wechsel der Blätter vorüber ist (`naechstenDialogOeffnen`
    /// setzt zwei Werte) und die Handlung einer Antwort gelaufen ist.
    func vorgemerkteMeldungenZeigen() {
        // Derselbe Anstoß gilt den Meldungen, die unter einer Rückfrage an der Hauptfläche gehalten sind (RS-D7).
        gehalteneFristenBeginnen()
        guard !vorgemerkteMeldungen.isEmpty, meldungZuSehen else { return }
        takt.gleich { [weak self] in
            guard let self, meldungZuSehen, !vorgemerkteMeldungen.isEmpty else { return }
            let faellige = vorgemerkteMeldungen
            vorgemerkteMeldungen = []
            // Die Zeile zum Verlust kündigt eine dieser Meldungen an — sie geht mit ihr (E779, Z-AX0b-02).
            verlustUnterDerErsteinrichtung = nil
            for meldung in faellige { melden(meldung.text, meldung.art) }
        }
    }

    /// `nachDemSchliessen`: Die Knöpfe bauen die Hauptfläche oder ein Blatt um — ihre Handlungen laufen
    /// erst, wenn das Alert fort ist (B88, B95, E417, E430). Pflicht auch, wenn ein Knopf einen Dialog des Systems
    /// öffnet (seit 2.9.8, RR104-04, E2088): Solange das Alert hängt, nimmt `Dialogort.weg` es als Blatt, der Dialog
    /// findet dort keinen Platz und geht nicht auf. So blieben bis 2.9.7 „Als Klartext sichern“, „Als CSV sichern“ und
    /// „Auswählen …“ aus dem Raster ohne Wirkung (am Fenster gemessen am 13.12.2026).
    func fragen(_ text: String, bestaetigung: String, gefahr: Bool = false,
                ort: Rueckfrageort = .hauptansicht,
                ablehnung: String = "Abbrechen", beiAblehnung: (@MainActor () -> Void)? = nil,
                weitere: String? = nil, weitereGefahr: Bool = false, bestaetigungZuerst: Bool = false,
                ohneAbbrechen: Bool = false,
                beiWeitere: (@MainActor () -> Void)? = nil,
                nachDemSchliessen: Bool = false,
                handlung: @escaping @MainActor () -> Void) {
        assert(!ohneAbbrechen || (weitere == nil && !ablehnung.isEmpty), "ohneAbbrechen: nur mit genau zwei Knöpfen")
        var abgelehnt = beiAblehnung, dritte = beiWeitere
        if nachDemSchliessen, let ab = beiAblehnung { abgelehnt = nachDemSchliessenAusfuehren(ab) }
        if nachDemSchliessen, let weiter = beiWeitere { dritte = nachDemSchliessenAusfuehren(weiter) }
        frageStellen(Rueckfrage(text: text, bestaetigung: bestaetigung, gefahr: gefahr, ort: ort,
                                ablehnung: ablehnung, beiAblehnung: abgelehnt,
                                weitere: weitere, weitereGefahr: weitereGefahr, bestaetigungZuerst: bestaetigungZuerst,
                                ohneAbbrechen: ohneAbbrechen, beiWeitere: dritte,
                                handlung: nachDemSchliessen ? nachDemSchliessenAusfuehren(handlung) : handlung))
    }

    /// Eine Handlung, die erst läuft, wenn das Alert fort ist; hängt keines (mehr), gleich (E431). Kommt eine
    /// andere Frage dazwischen, nach deren Antwort — Bestätigtes geht nicht verloren (Z-AS2a-01).
    func nachDemSchliessenAusfuehren(_ handlung: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        { [weak self] in
            guard let self else { return }
            guard rueckfrageSichtbar() else {
                handlung()
                return
            }
            // Bis sie läuft, prallen Befehle, Beenden und die Knöpfe der Blätter ab (E435–E437).
            verschobeneHandlungen += 1
            nachDerAntwort(immer: true) { [weak self] in
                self?.verschobeneHandlungen -= 1
                handlung()
            }
        }
    }

    /// Der eine Weg, eine Rückfrage zu stellen. Solange ein Alert angeheftet
    /// ist, legt sich keine zweite darüber — SwiftUI schlösse dessen Blatt mitten
    /// im Layout (B82); sie wartet und erscheint danach (E317). Das gilt auch für
    /// eine Frage aus der Handlung der beantworteten: `rueckfrage` ist dann schon
    /// nil, das Alert-Blatt noch da (Z14c4-02). Eine gesetzte, aber nicht
    /// angezeigte weicht nur einer neuen, deren Ort zu sehen ist; die wartenden bleiben.
    ///
    /// Ohne Alert gilt die Lage ihres Orts wie in der Warteschlange (B89, E418):
    /// Gesetzt wird sie nur, wo sie zu sehen ist. Gesetzt hinter einem Blatt oder
    /// unter einem Bogen stünde sie unsichtbar — sie sperrte das Menü still,
    /// hielte zurückgestellte Handlungen samt der Lücke fest (Z-AU4b-05, Z-AU4b-12)
    /// und verdrängte im Grund für ein Skript das Blatt (Z-AU3-12).
    ///
    /// V7 (F103-07, E1852): Jede Rückfrage geht hier durch. Ihr Text ist schon ohne Steuer- und Richtungszeichen —
    /// `Rueckfrage.init` bereinigt ihn (E1949).
    func frageStellen(_ frage: Rueckfrage) {
        if rueckfrageSichtbar() {
            // Aus der Handlung der eben beantworteten: eine Folgefrage — sie geht vor (Z14c4-12).
            if rueckfrage == nil { folgefrageEinreihen(frage) } else { wartendeRueckfragen.append(frage) }
            wartendeNachholen()
            return
        }
        switch ortslage(frage.ort) {
        case .sichtbar:
            rueckfrage = frage
        case .verdeckt:
            // Ein Bogen liegt über ihrem Blatt, oder es ist im Kommen — sie wartet und erscheint danach (Z-AS3-03).
            // Eine Folgefrage aus einer Fortsetzung geht vor, wie unter einem Alert (Z14c4-12, Z-AU5-02).
            if inFortsetzung { folgefrageEinreihen(frage) } else { wartendeRueckfragen.append(frage) }
            wartendeNachholen()
        case .fort:
            // Das Blatt der Frage ist zu, oder über der Hauptfläche liegt eines: Die Frage entfällt — der Ton sofort, der Text,
            // wenn nichts mehr offen ist (E330, E394, Z-AU5-03).
            systemton()
            spaeterMelden(Planungsspeicher.sofortEntfallenhinweis(frage.ort), .warnung)
        }
    }

    /// Ist die Rückfrage beantwortet, kommt die nächste wartende — nach einer
    /// Folgefrage, deren Fortsetzung `folgefrageVerzug` wartet (Z14c4-01), und
    /// erst, wenn kein Alert mehr hängt; nur, wenn bis dahin keine andere steht
    /// (Z14b-11). Eine Kette zugleich — jede weitere liefe neben ihr her (Z-AU5-09).
    private func wartendeNachholen() {
        guard rueckfrage == nil, !wartendeRueckfragen.isEmpty, !nachholenGeplant else { return }
        nachholenGeplant = true
        takt.nach(Planungsspeicher.nachholfrist) { [weak self] in
            guard let self else { return }
            nachholenGeplant = false
            guard rueckfrage == nil, !wartendeRueckfragen.isEmpty else { return }
            // Steht noch ein Alert — der ausblendende oder ein eigener eines Dialogs —, weiter
            // warten: Darüber gelegt, schlösse SwiftUI ihn mitten im Layout (B82, Z14c4-10).
            // Ebenso, solange eine Fortsetzung aussteht (E319).
            if rueckfrageSichtbar() || ausstehendeFortsetzungen > 0 {
                wartendeNachholen()
                return
            }
            // Eine Frage, deren Ort fort ist, entfällt — gesetzt bliebe sie unsichtbar und sperrte
            // das Menü still (Z14c4-06, E330). Gesagt erst nach dem Entfernen, sonst wartete der
            // Hinweis selbst auf die Warteschlange — und je Text einmal (Z-AS3-02).
            var hinweise: [String] = []
            while let naechste = wartendeRueckfragen.first, ortslage(naechste.ort) == .fort {
                wartendeRueckfragen.removeFirst()
                let hinweis = Planungsspeicher.entfallenhinweis(naechste.ort)
                if !hinweise.contains(hinweis) { hinweise.append(hinweis) }
            }
            for hinweis in hinweise { spaeterMelden(hinweis, .warnung) }
            guard let erste = wartendeRueckfragen.first else {
                // Kein Wechsel der Frage folgt — vorgemerkte Meldungen brauchen ihren Anstoß selbst.
                vorgemerkteMeldungenZeigen()
                return
            }
            // Verdeckt oder ihr Blatt im Kommen: später erneut nachsehen, nicht verwerfen (Z-AS3-03).
            guard ortslage(erste.ort) == .sichtbar else {
                wartendeNachholen()
                return
            }
            rueckfrage = wartendeRueckfragen.removeFirst()
        }
    }

    /// Ein Nachsehen der Warteschlange ist geplant (`wartendeNachholen`).
    @ObservationIgnored private var nachholenGeplant = false

    /// Die Folgefragen seit der letzten Antwort — sie stehen vorn, in der Folge ihrer Handlungen (Z-AU5-12).
    @ObservationIgnored private var folgefragenDerWelle: Set<UUID> = []

    /// Eine Folgefrage geht den wartenden vor, hinter die schon eingereihten derselben Antwort (Z14c4-12, Z-AU5-12).
    private func folgefrageEinreihen(_ frage: Rueckfrage) {
        let stelle = wartendeRueckfragen.prefix { folgefragenDerWelle.contains($0.id) }.count
        wartendeRueckfragen.insert(frage, at: stelle)
        folgefragenDerWelle.insert(frage.id)
    }

    /// Setzt nach einer Antwort fort, sobald ihr Alert-Blatt fort ist — und nur,
    /// wenn bis dahin keine andere Frage steht (Z14b-11). Nie in der
    /// Knopf-Handlung selbst: Dort hängt das Alert noch, und `beenden()` kehrte
    /// an seiner Sperre um (Z14c3-12, E319).
    /// `immer`: Steht bis dahin eine andere Frage, wird nicht verworfen, sondern nach
    /// deren Antwort fortgesetzt — für Bestätigtes, das geschehen muss (Z-AS2a-01).
    /// `entfaellt`: läuft, wenn die Fortsetzung ohne `immer` entfällt (Z-AU4a-12).
    func nachDerAntwort(immer: Bool = false, entfaellt: (@MainActor () -> Void)? = nil,
                        _ dann: @escaping @MainActor () -> Void) {
        // Aus Bestätigtem, das eine andere Frage abwartete: Über das Weitere entschied sie (Z14b-11, Z-AU4a-01).
        guard immer || !nachAndererFrage else {
            entfaellt?()
            return
        }
        ausstehendeFortsetzungen += 1
        fortsetzen(dann, nach: Planungsspeicher.folgefrageVerzug, versuch: 0, immer: immer, entfaellt: entfaellt)
    }

    private func fortsetzen(_ dann: @escaping @MainActor () -> Void, nach frist: Double, versuch: Int, immer: Bool,
                            entfaellt: (@MainActor () -> Void)?) {
        takt.nach(frist) { [weak self] in
            guard let self else { return }
            // Blendet das Alert noch aus: 50 ms später erneut, höchstens rund 2,9 s.
            if rueckfrage == nil, rueckfrageSichtbar(), versuch < 50 {
                fortsetzen(dann, nach: 0.05, versuch: versuch + 1, immer: immer, entfaellt: entfaellt)
                return
            }
            ausstehendeFortsetzungen -= 1
            // Auch eine vorgemerkte Meldung wartete auf sie (Z-AS2-02); die Aufgabe sieht erst nach `dann` nach.
            vorgemerkteMeldungenZeigen()
            // Steht inzwischen eine andere Frage, gilt sie — das Beenden wartet auf ein neues ⌘Q.
            // Bestätigtes dagegen geht nach ihrer Antwort weiter (Z-AS2a-01).
            guard rueckfrage == nil else {
                if immer { zurueckgestellt.append(dann) } else { entfaellt?() }
                return
            }
            laufendeFortsetzungen += 1
            defer { laufendeFortsetzungen -= 1 }
            dann()
        }
    }

    /// Bestätigte Handlungen, die eine andere Frage abwarten (Z-AS2a-01) — angestoßen
    /// aus dem `didSet` von `rueckfrage`, kein Takt.
    @ObservationIgnored private var zurueckgestellt: [@MainActor () -> Void] = []

    /// Läuft gerade Bestätigtes, das eine andere Frage abwartete? Eine Fortsetzung, die es anstößt, entfällt dann.
    @ObservationIgnored private var nachAndererFrage = false

    private func zurueckgestellteNachholen() {
        guard rueckfrage == nil, !zurueckgestellt.isEmpty else { return }
        let faellige = zurueckgestellt
        zurueckgestellt = []
        for dann in faellige {
            nachDerAntwort(immer: true) { [weak self] in
                guard let self else { return }
                nachAndererFrage = true
                defer { nachAndererFrage = false }
                dann()
            }
        }
    }

    /// Steht eine Rückfrage sichtbar, tut ein Befehl, der selbst fragen oder
    /// darunter ändern könnte, nichts — mit Systemton (E317, E318). Ebenso in der
    /// Lücke danach, bis die bestätigte Handlung gelaufen ist (E435).
    func frageSperrtBefehl() -> Bool {
        guard alertSteht || handlungAussteht && !inFortsetzung else { return false }
        gesperrteBefehle += 1
        systemton()
        return true
    }

    /// Wie oft ein Systemton fällig war — auch im Prüflauf gezählt, wo er stumm bleibt (Z-AS3-08).
    @ObservationIgnored private(set) var systemtoene = 0

    /// Der Systemton — nie im Prüflauf.
    func systemton() {
        systemtoene += 1
        guard !Ablage.istPruefstand else { return }
        NSSound.beep()
    }

    func rueckfrageBeantworten(_ bestaetigt: Bool) {
        let frage = rueckfrage
        folgefragenDerWelle = []
        rueckfrage = nil
        if bestaetigt { frage?.handlung() } else { frage?.beiAblehnung?() }
    }

    /// Der dritte Knopf einer Rückfrage.
    func rueckfrageWeitere() {
        let frage = rueckfrage
        folgefragenDerWelle = []
        rueckfrage = nil
        frage?.beiWeitere?()
    }

    // ── Suche ─────────────────────────────────────────────────────────────

    private static func zerlegen(_ begriff: String) -> [String] {
        begriff.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Titel, Beschreibung, Hausaufgabe, Kurs, Materialien und Links — alle
    /// Suchworte müssen vorkommen.
    func trifft(_ vorhaben: Vorhaben, klasse: Klasse?) -> Bool {
        guard !suchworte.isEmpty else { return true }
        var heu = vorhaben.titel + " " + vorhaben.text + " " + vorhaben.hausaufgabenText
        heu += " " + (klasse?.name ?? "") + " " + (klasse?.fach ?? "")
        for m in vorhaben.materialien { heu += " " + m.titel + " " + m.pfad }
        for l in vorhaben.links { heu += " " + l.titel + " " + l.adresse }
        let kleingeschrieben = heu.lowercased()
        return suchworte.allSatisfy { kleingeschrieben.contains($0) }
    }

    var sucheLaeuft: Bool { !suchworte.isEmpty }

    // ── Einstellungen ─────────────────────────────────────────────────────

    enum Erscheinung: String, CaseIterable, Identifiable, Sendable {
        case system, hell, dunkel
        var id: String { rawValue }
        var beschriftung: String {
            switch self {
            case .system: "Systemvorgabe"
            case .hell: "Hell"
            case .dunkel: "Dunkel"
            }
        }
    }

    // ── Dienste ───────────────────────────────────────────────────────────

    /// Die laufende Sicherung in der Ablage und die Kopie außer Haus — mit der
    /// hereingereichten Ablage; `Ablage.shared` kennt nur der Delegat.
    let sicherung: Sicherungsdienst

    /// Die Lesezeichen und der Zielordner der Kopie — der Vorrat des
    /// Sicherungsdienstes, für Oberfläche und Prüfstände.
    var zugriff: Ordnerzugriff { sicherung.zugriff }

    /// Die Sitzpläne neben der Planung — unter demselben Schutz wie sie.
    var sitzplaene: Sitzplandienst { sicherung.sitzplaene }
    var lernende: Lernendendienst { sicherung.lernende }

    /// Einwilligung, Frist und Angebot der Prüfung auf Updates.
    let updates: Updatekoordinator

    /// Der Takt der Zeitgeber (AT6f-1, E548) — im Betrieb der Systemtakt; eine Prüfung setzt ihren gleich nach dem
    /// Anlegen. Er gilt mit für das Sichern, den Titel und die Updates.
    @ObservationIgnored var takt: any Taktgeber = Systemtakt.gemeinsam {
        didSet {
            sicherung.takt = takt
            titelentpreller.takt = takt
            updates.takt = takt
        }
    }

    /// Die Erlaubnis für die Materialliste von 3ducation.org — und das Laden.
    let materialliste: Materialkoordinator

    /// Der Stand von der Platte wird genau einmal geladen.
    private var gestartet = false

    /// Für die Werkzeugleiste: Seit wann auch immer — es wird gerade nichts
    /// gesichert, und das muss sichtbar bleiben, nicht nur kurz aufblitzen.
    var sicherungLiegtStill: Bool { sicherung.liegtStill }

    // ── Start ─────────────────────────────────────────────────────────────

    /// Mit hereingereichter Ablage: `Ablage.shared` bringt der Delegat mit,
    /// Prüfungen eine `Ablage(ordner: temp)`. Die Dienste schreiben, der
    /// Speicher spricht — die Rückwege dafür werden hier geknüpft.
    init(ablage: Ablage, vorschau: Bool = false) {
        sicherung = Sicherungsdienst(ablage: ablage, vorschau: vorschau)
        updates = Updatekoordinator(pruefstand: Ablage.istPruefstand)
        materialliste = Materialkoordinator(pruefstand: Ablage.istPruefstand)
        // `didSet` läuft für die Zuweisung im Aufbau nicht — hier selbst rasten.
        let gespeicherteBreite: Double = Einstellungen.wert(Einstellungen.Schluessel.spaltenbreite) ?? 0
        spaltenbreite = gespeicherteBreite > 0
            ? Kennwerte.spalteRasten(gespeicherteBreite) : Kennwerte.spalteStandard
        erscheinung = Erscheinung(
            rawValue: Einstellungen.wert(Einstellungen.Schluessel.erscheinung) ?? "") ?? .system

        sicherung.sitzungsquelle = { [weak self] in
            // Offene Feldeingaben zuerst — sonst ginge das zuletzt Getippte verloren.
            Entpreller.allesUebernehmen()
            return self?.sitzung ?? .leer
        }
        // Eine Meldungssenke für alle Dienste — sie schreiben, der Speicher spricht.
        let senke: @MainActor (String, Meldung.Art) -> Void = { [weak self] text, art in self?.melden(text, art) }
        sicherung.melden = senke
        sicherung.zugriff.melden = senke
        sicherung.sitzplaene.melden = senke
        sicherung.lernende.melden = senke
        sicherung.nachDemEinsetzen = { [weak self] in self?.nebendateienNachUebergang() }
        sicherung.klartextImRegisterLassen = { [weak self] in self?.nebendateienAusstehend ?? false }
        updates.melden = senke
        updates.beiAngebot = { [weak self] in self?.updateAnzeigenPruefen() }
    }

    /// Mit der Ablage des Prozesses — der Sicherungsweg der Prüfungen, die
    /// über `PLANUNGSORDNER` an einem eigenen Ort arbeiten.
    convenience init() {
        self.init(ablage: .shared)
    }

    /// Für Vorschauen und Prüfungen: mit fertiger Planung starten, ohne die
    /// Platte anzufassen. Die Sicherung bleibt gesperrt.
    convenience init(vorschau: Planung?) {
        self.init(ablage: .shared, vorschau: true)
        planung = vorschau
        gestartet = true
        sicherung.gesperrt = true
    }

    /// Den letzten Stand laden. Ist keiner da, fragt die Oberfläche nach einer
    /// neuen Planung.
    func starten(pruefordnerZulaessig: Bool = Ablage.pruefordnerZulaessig) {
        guard !gestartet else { return }
        gestartet = true
        // Ein Prüfordner außerhalb des Containers oder über, auf oder unter der echten Ablage (R97-06): nichts
        // laden, kein Blatt, und nichts schreiben — ohne Prüfstand stünde sonst „Neue Planung“ über einem Ordner,
        // der die echte Ablage sein kann (BJ4-01). Die Schranke vor dem Prüfstand nennt den Grund und beendet.
        guard pruefordnerZulaessig else {
            sicherung.gesperrt = true
            // Auch die Dienste, die selbst schreiben — wie bei einer neueren Fassung (R98-W2-01).
            zugriff.schliessen()
            sitzplaene.schliessen()
            lernende.schliessen()
            melden("PLANUNGSORDNER liegt außerhalb des Containers oder überschneidet sich mit der echten Ablage "
                   + "— ein Prüflauf arbeitet nur in einem eigenen Ordner im Container.", .warnung)
            return
        }
        if let fehler = sicherung.kopielageBeimStart() { melden(fehler, .warnung) }
        standAufnehmen()
    }

    /// Wiederanlauf und Laden — der eine Weg, auf dem ein Stand in die Sitzung
    /// kommt. Er läuft beim Start und noch einmal, wenn der Nutzer eine
    /// Blockade geräumt hat: Der Ordner ist dann ein anderer geworden, und ein
    /// Ausweg, der nur die Sperre nähme, ließe eine leere Sitzung über einem
    /// ungelesenen Stand schreiben (N54-01, E71).
    private func standAufnehmen() {
        // Ein Übergang des Schutzes, der beim letzten Beenden nicht zu Ende kam
        // (E50): vollenden oder verwerfen — vor dem ersten Lesen, ohne Schlüssel.
        // Er allein gibt die Ablage frei.
        guard uebergangWiederanlaufen() else { return }

        switch sicherung.ablageLesen() {
        case .keine:
            // A2 (E1859): Ohne `planung.json` ist die Fassung davor der letzte Stand. Eine Übernahme ließe das erste
            // Sichern danach über sie gehen (M102-04) — darum liegt sie ab jetzt zusätzlich unter einem Stempelnamen.
            fassungDavorBewahrt = sicherung.vorigeFassungBewahren()
            // Beim ersten Start erst die Frage nach der Verschlüsselung (v84, D1b).
            neuePlanungOeffnen()
        case .unlesbar(let fehler):
            unlesbarenStandBehandeln(fehler)
        case .zuGross(let groesse):
            // Über der Decke hat diese App nicht geschrieben: beiseite wie ein
            // beschädigter Stand, mit der Größe im Satz.
            // Liegt er danach noch im Weg, gilt der Weg des unlesbaren Stands: gesperrt, bis er beim Anlegen oder
            // Öffnen beiseiteliegt (BL4b) — die Meldung sagt dann nicht „beiseitegelegt“.
            // Aufgerundet: Abgerundet stünde knapp über der Decke dieselbe Zahl zweimal da (BL4b-1).
            let mb = Ablage.megabyteAufgerundet(groesse), decke = Sicherungsdienst.lesedecke / 1_048_576
            let grund = "\(mb) MB, größer als die Decke der eigenen Ablage von \(decke) MB"
            beschaedigtenStandBehandeln(Ablage.Lesefehler(text: grund),
                                        beschreibung: "mit \(mb) MB größer als die Decke der eigenen Ablage (\(decke) MB)")
        case .daten(let gelesen):
            // Zwischen Schreibgrenze und Decke (ein Bestand aus ≤ v42): geladen —
            // die Sicherung steht, bis die Planung kürzer ist.
            if gelesen.count > Sicherungsdienst.schreibgrenze { sicherung.lageMelden(.zuGross(gelesen.count)) }
            if Tresor.istBehaelter(gelesen), let fehler = Planungsspeicher.behaelterOhnePlanung(gelesen) {
                // E1398 (BL8b): keine Planung — wie ein unlesbarer Stand, mit dem Rettungsweg über die Fassung davor.
                unlesbarenStandBehandeln(fehler, ohnePlanung: true)
            } else if Tresor.istBehaelter(gelesen) {
                // Verschlüsselt: erst entsperren, dann laden. Der Datenschlüssel
                // kommt aus der Enklave (fragt Touch ID) oder aus der Passphrase.
                entsperrungBeginnen(.ablage(gelesen))
            } else if Planungsspeicher.klartextStattBehaelter(zuletztVersiegelt: sicherung.ablage.zuletztVersiegelt,
                                                               vorige: sicherung.vorigeFassungLesen()) {
                if let fehler = Planungsspeicher.lesefehler(gelesen) {
                    // F233-2: Unlesbar ist kein Austausch — die Meldung des Lesers; gerettet wird ebenso nach dem
                    // Entsperren. Eine neuere Fassung bleibt, wie sie ist.
                    if (fehler as? Planungsfehler)?.art == .neuereFassung {
                        geladenAusKlartext(gelesen)
                    } else {
                        unlesbarenStandBehandeln(fehler)
                    }
                } else {
                    // F-23.3 (E1378): lesbarer Klartext, wo diese App zuletzt selbst verschlüsselt schrieb — nicht still
                    // laden, sondern wie einen unlesbaren Stand: sperren, die versiegelte Fassung davor nach dem Entsperren
                    // retten.
                    klartextAlarm = true
                    unlesbarenStandBehandeln(Klartextbefund())
                }
            } else {
                // A6 (F100-04 A, RS-E8; E1863): Diese App schrieb zuletzt verschlüsselt, und die Fassung davor fehlt —
                // der Alarm F-23.3 greift dann nicht. Geladen wird wie bisher; ein stehender Hinweis sagt es, denn eine
                // Meldung verfiele nach 5,2 s und wäre hier die einzige Spur. Einmal: Der Merker geht mit diesem Start.
                let ohneFassungDavor = sicherung.ablage.zuletztVersiegelt && sicherung.vorigeFassungLesen() == nil
                // Klartext ohne Alarm: Ein veralteter Merker überdauert keinen solchen Start (F233-3).
                sicherung.ablage.merkerLoeschen()
                geladenAusKlartext(gelesen)
                if ohneFassungDavor, planung != nil {
                    fragen(Planungsspeicher.klartextOhneFassungDavorText, bestaetigung: "OK", ablehnung: "") {}
                }
            }
        }
        // Die Lesezeichen und die Sitzpläne stehen offen, sobald die Ablage es
        // ist: im Klartext jetzt; hinter einer versiegelten Ablage erst nach dem
        // Entsperren — das holt `entsperrt(mit:)` nach. Steht die Startsperre (ein unlesbarer Stand ohne rettbare Fassung
        // davor) oder ist keine Planung geladen, steht kein Schlüssel fest — auch „kein Schlüssel“ nicht: Die Nebendateien
        // bleiben unberührt, bis eine Planung angelegt oder geöffnet ist (E1456, F100-01; ohne Startsperre seit 2.9.6:
        // E1517, F101-01). Bis 2.9.5 legte der Start ohne Planung versiegelte Sitzpläne hier als fremd beiseite.
        if verschluesselungsstand != .gesperrt {
            if sicherung.startsperre || planung == nil {
                nebendateienZurueckstellen()
            } else {
                nebendateienOeffnen()
            }
        }
    }

    /// Wahr, solange die Nebendateien zurückgestellt sind — ohne Planung oder unter der Startsperre (E1456, E1517). Aus
    /// dem Zustand der Dienste gelesen: Ein Übergang des Schutzes, der die Dateien auf der Platte aufnimmt, beendet das
    /// Zurückstellen selbst, und kein Merker bleibt stehen.
    var nebendateienAusstehend: Bool { sitzplaene.zurueckgestellt || lernende.zurueckgestellt }

    /// Lesezeichen, Sitzpläne und Lernende neben einer offenen Klartext-Ablage — beim Start oder, wenn sie
    /// zurückgestellt waren, sobald eine Planung im Klartext angelegt oder geöffnet ist (E1456).
    func nebendateienOeffnen() {
        lesezeichenNachruesten()
        sitzplaeneLaden()
        sitzplaeneAufraeumen()
        lernendeLaden()
    }

    /// Ohne Planung steht kein Schlüssel fest: Sitzpläne und Lernende werden nicht umbenannt, nicht beiseitegelegt und
    /// nicht überschrieben (E1456, E1517). Die Dienste bleiben dabei fragbar — ein Übergang des Schutzes nimmt die Dateien
    /// auf der Platte unter seinem Schlüssel auf. Bis 2.9.5 standen sie unter der Startsperre auf „zu“, und die Übernahme
    /// einer verschlüsselten Planung scheiterte daran (M102-01).
    private func nebendateienZurueckstellen() {
        sitzplaeneZurueckstellen()
        lernende.zurueckstellen()
    }

    /// Sobald eine Planung im Klartext angelegt oder geöffnet ist: die zurückgestellten Nebendateien jetzt (E1456). Jeder
    /// Weg, der ohne Schlüssel eine Planung in die Sitzung setzt, ruft das — außer dem Start, der danach selbst öffnet.
    func nebendateienNachStartsperre() {
        guard nebendateienAusstehend, !sicherung.startsperre else { return }
        // Hat inzwischen ein Entsperren die Ablage geöffnet, sind die Nebendateien unter dem Schlüssel offen — ohne
        // Schlüssel gelesen, gälten sie als fremd (BM2-11).
        guard tresor == nil else { return }
        nebendateienOeffnen()
    }

    /// Nach einem Übergang des Schutzes, sobald seine Generation eingesetzt ist (E1517): was die Dienste dabei auf der
    /// Platte vorfanden — gemeldet wie nach dem Entsperren. Die Jahresdatei wird erst hier geöffnet (Hülle,
    /// Rettungskopie, Archiv), weil vorher nichts neben der Generation geschrieben werden darf. Danach die Nachwahl: Die
    /// Planung stand schon vor dem Übergang in der Sitzung, die Lesezeichen aus dem Behälter gelten erst jetzt.
    func nebendateienNachUebergang() {
        // Was nach der Übernahme im Register im Klartext liegt (E1543): was sie liegen ließ und was sie selbst als Kopie
        // daneben legte. Festgehalten, bevor das Lesen der Sitzpläne eine eigene Kopie anlegt — die nennt deren
        // Rückfrage selbst. Ein späterer Übergang lässt eine Liste stehen, die noch auf ihre Rückfrage wartet.
        let uebernahme = sicherung.klartextGelassenNehmen()
        if uebernahme {
            klartextRettungskopien = sicherung.ablage.klartextImRegister(hoechstens: Sicherungsdienst.lesedecke)
        }
        sitzplaeneNachUebergang()
        lernendeNachUebergang()
        if let befund = zugriff.aufnahmebefundNehmen() {
            melden(Planungsspeicher.lesezeichenBewahrtText(grund: befund.grund, fremd: befund.fremd, rettung: befund.rettung),
                   .warnung)
        }
        freigabenNachfuehren()
        // Die Rückfrage zu den Rettungskopien (E1547) — nach der zu den Sitzplänen, wenn auch die steht: Deren Antwort
        // stellt sie dann.
        if !sitzplaene.klartextUnbestaetigt { rettungskopienFragen() }
        // A2 (E1859): Der Start ohne `planung.json` hat die Fassung davor unter einem Stempelnamen bewahrt. Liegt diese
        // Kopie nachweislich noch, zieht die App die Fassung davor jetzt sofort nach: Unter `planung-vorher.json` liegt
        // danach der übernommene Stand, versiegelt — bis 2.9.7 blieb dort bis zum ersten Sichern der alte, auch im
        // Klartext (M102-04). Liegt die Kopie nicht, bleibt es beim alten Weg: Der Schritt vollzöge sonst den Verlust.
        if uebernahme, let kopie = fassungDavorBewahrt {
            fassungDavorBewahrt = nil
            sicherung.vorigeFassungNachziehen(bewahrtAls: kopie, tresor: tresor)
        }
    }

    /// E1543, E1547: Rettungskopien, die nach einer Übernahme im Klartext neben der versiegelten Planung liegen, werden
    /// nicht still versiegelt — der Nutzer versiegelt sie oder lässt sie liegen. Gefragt wird einmal, nach der
    /// Übernahme; bleibt die Frage aus, liegen die Dateien weiter im Klartext (E1550). Was liegen bleibt, nennt die
    /// Übersicht der Verschlüsselung — auch Beschädigtes (E1549).
    func rettungskopienFragen() {
        let namen = klartextRettungskopien
        klartextRettungskopien = []
        guard !namen.isEmpty, tresor != nil else { return }
        // Nur für den Wortlaut (A1 d, W1): Was sich nicht lesen lässt, heißt in der Frage nicht „im Klartext“.
        let unlesbar = sicherung.ablage.nichtDeutbar(namen, hoechstens: Sicherungsdienst.lesedecke)
        rettungskopienFragen(namen, unlesbar: unlesbar, ort: .hauptansicht)
    }

    /// Die Frage selbst (E1553): nach der Übernahme an der Hauptfläche; aus der Übersicht der Verschlüsselung an deren
    /// Blatt, über den Knopf „Rettungskopien versiegeln …“ (W8, RS-F12, E1887). Am Knopf lässt sie sich wieder stellen:
    /// Was nach „Liegen lassen“ oder einer entfallenen Frage (E1550) im Klartext im Register liegt, auch aus der App
    /// selbst (RS-E5, RS-E7), lässt sich so nachträglich versiegeln. `unlesbar` gilt nur dem Wortlaut. `danach` läuft
    /// nach „Versiegeln“, wenn die Dateien angefasst sind.
    /// Versiegelt wird unter dem Schlüssel, der beim Antworten gilt (F103-08 (2), A3 a, E1860, E1902): Wechselte der
    /// Schutz, während die Frage steht, läge die Kopie sonst unter einem verworfenen Schlüssel. Ist die
    /// Verschlüsselung beim Antworten aufgehoben, versiegelt die App nichts und meldet es (W2).
    func rettungskopienFragen(_ namen: [String], unlesbar: Set<String>, ort: Rueckfrageort,
                              danach: (@MainActor () -> Void)? = nil) {
        guard !namen.isEmpty, tresor != nil else { return }
        fragen(Planungsspeicher.rettungskopienText(namen, unlesbar: unlesbar), bestaetigung: "Versiegeln", ort: ort,
               ablehnung: "Liegen lassen", nachDemSchliessen: true) { [weak self] in
            guard let self else { return }
            guard let tresor = self.tresor else {
                melden(Planungsspeicher.rettungskopienAufgehobenText, .warnung)
                danach?()
                return
            }
            let bilanz = sicherung.ablage.klartextImRegisterVersiegeln(namen, mit: tresor,
                                                                       hoechstens: Sicherungsdienst.lesedecke)
            let anzahl = bilanz.umgestellt.count
            if anzahl > 0 { melden("\(anzahl) \(anzahl == 1 ? "Rettungskopie ist" : "Rettungskopien sind") jetzt versiegelt.") }
            if !bilanz.vollstaendig { melden(Planungsspeicher.rettungskopienUebrigText(bilanz), .warnung) }
            danach?()
        }
    }

    /// W2 (E1860, E1902, E1910): die Antwort „Versiegeln“, wenn die Verschlüsselung unter der stehenden Frage aufgehoben
    /// wurde. Der Satz sagt, was die App getan hat, und nichts über die Dateien: Unter den genannten kann eine sein, die
    /// sich nicht lesen lässt, und Rettungskopien der Lernenden löscht das Aufheben (E278) — bis E1910 hieß es von allen
    /// „bleibt unverschlüsselt liegen“ (RR-BP2-02). Der Grund steht, sobald beim Antworten kein Schlüssel offen ist.
    nonisolated static let rettungskopienAufgehobenText = "Die App hat nichts versiegelt, weil die Verschlüsselung inzwischen aufgehoben ist."

    /// Der Wortlaut der Rückfrage zu Rettungskopien im Klartext (E1547) — der des Nutzers (E1553). Ist eine Datei
    /// dabei, die sich nicht lesen lässt (`unlesbar`), steht sie in einem eigenen Satz und heißt nicht „im Klartext“
    /// (A1 d, W1, E1858); ohne eine solche bleibt der Wortlaut, wie er war.
    nonisolated static func rettungskopienText(_ namen: [String], unlesbar: Set<String> = []) -> String {
        func liste(_ n: [String]) -> String { n.map { "„\(Pfade.angezeigt($0))“" }.joined(separator: ", ") }
        let lesbare = namen.filter { !unlesbar.contains($0) }, andere = namen.filter { unlesbar.contains($0) }
        let eine = namen.count == 1
        // A27 (E1885, E1886): „Versiegeln“ gibt jeder Datei den Inhalt „Rohdaten“ (V6, E1851). ⌘O öffnet eine so
        // versiegelte Kopie einer Planung nicht mehr, erst nach dem Aufheben der Verschlüsselung wieder. Der Satz
        // steht nur, wenn eine Kopie einer Planung dabei ist, und folgt ihrer Zahl. Eine Kopie, die sich nicht lesen
        // lässt, zählt nicht: Die App öffnet sie auch nach dem Aufheben nicht.
        let planungen = lesbare.filter { $0.hasPrefix("planung-") }.count
        let oeffnen = planungen == 0 ? ""
            : (planungen == 1 ? "Die App öffnet eine versiegelte Kopie" : "Die App öffnet versiegelte Kopien")
              + " einer Planung erst nach dem Aufheben der Verschlüsselung wieder. "
        var erster = ""
        if !lesbare.isEmpty {
            erster = "\(lesbare.count) \(lesbare.count == 1 ? "Rettungskopie liegt" : "Rettungskopien liegen") im Klartext "
                + "neben der versiegelten Planung: \(liste(lesbare)). "
        }
        if !andere.isEmpty {
            let einzeln = andere.count == 1
            erster += lesbare.isEmpty
                ? "\(andere.count) \(einzeln ? "Rettungskopie" : "Rettungskopien") neben der versiegelten Planung "
                  + "\(einzeln ? "lässt" : "lassen") sich nicht lesen: \(liste(andere)). "
                : "\(einzeln ? "Eine weitere lässt" : "\(andere.count) weitere lassen") sich nicht lesen: \(liste(andere)). "
            // Auch beschädigter Klartext lässt sich nicht deuten — der Satz nennt beide Möglichkeiten (Z-BP2-12, E1907).
            erster += "Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt "
                + "\(einzeln ? "ist" : "sind"). "
        }
        let bleibt = andere.isEmpty ? (eine ? "bleibt im Klartext" : "bleiben im Klartext")
                                    : (eine ? "bleibt, wie sie ist" : "bleiben, wie sie sind")
        return erster + "Jetzt versiegeln oder liegen lassen?\n\n"
            + (eine ? "Versiegelt ist sie nur noch mit dem Schlüssel dieser Planung lesbar. " + oeffnen
                      + "Eine liegen gelassene Rettungskopie \(bleibt); "
                    : "Versiegelt sind sie nur noch mit dem Schlüssel dieser Planung lesbar. " + oeffnen
                      + "Liegen gelassene Rettungskopien \(bleibt); ")
            + "die Übersicht der Verschlüsselung unter „Einstellungen“ nennt sie."
    }

    /// Die Sätze, wenn sich nach „Versiegeln“ nicht jede Rettungskopie versiegeln ließ: nach Grund gruppiert, je Grund
    /// ein Satz (A16, E1874) — „„a.json“ und „b.json“ ließen sich nicht versiegeln (nicht mehr da).“ Der Grund steht
    /// nach R14 und R15 (`alsGrund`); bis 2.9.7 standen alle Gründe in den Klammern einer Liste, auch solche mit
    /// Doppelpunkt (M1, E1768). Die Gruppen folgen der Reihenfolge, in der ihr Grund zuerst vorkommt.
    nonisolated static func rettungskopienUebrigText(_ bilanz: Ablage.Nebendateienbilanz) -> String {
        var gruende: [String] = []
        var gruppen: [String: [String]] = [:]
        for uebrig in bilanz.uebrig {
            if gruppen[uebrig.grund] == nil { gruende.append(uebrig.grund) }
            gruppen[uebrig.grund, default: []].append("„\(uebrig.name)“")
        }
        // Namen und Gründe ohne Steuer- und Bidi-Zeichen, wie die Rückfrage davor sie zeigt (R102-W1-07).
        return gruende.map { grund in
            let namen = gruppen[grund] ?? []
            let liste = namen.count < 2 ? namen.joined()
                : namen.dropLast().joined(separator: ", ") + " und " + (namen.last ?? "")
            return Pfade.angezeigt(liste) + (namen.count == 1 ? " ließ" : " ließen") + " sich nicht versiegeln"
                + Pfade.angezeigt(grund).alsGrund + "."
        }.joined(separator: " ")
    }

    /// Der Satz, wenn ein Übergang den Behälter der Lesezeichen auf der Platte nicht aufnehmen konnte und ihn bewahrt hat.
    /// Der Grund kann nennen, was im Kopf der Datei steht — darum ohne Steuer- und Bidi-Zeichen. Der Folgesatz nennt
    /// den Behälter statt „Er“: Ein Grund mit Doppelpunkt steht als eigener Satz davor (L6, E1767).
    nonisolated static func lesezeichenBewahrtText(grund: String, fremd: Bool, rettung: String) -> String {
        (fremd ? "Der bisherige Behälter der Lesezeichen passt nicht zum Schlüssel dieser Planung und liegt"
               : "Der bisherige Behälter der Lesezeichen ließ sich nicht lesen\(Pfade.angezeigt(grund).alsGrund). Der Behälter liegt")
            + " als „\(rettung)“ neben der Planung. Die App kennt die darin gemerkten Ordner nicht mehr."
    }

    // ── Der Ausweg aus einer blockierten Ablage (E67) ─────────────────────

    /// Der Ordner ist blockiert: Der Wiederanlauf konnte keinen stimmigen
    /// Stand feststellen, und seither ändert kein Weg mehr etwas.
    var blockadeOffen: Bool { sicherung.wiederanlaufBlockade != nil }

    /// Ob „Unterbrochenen Übergang beiseitelegen …“ angeboten wird: nur bei einer Blockade aus einem Übergang. Ein
    /// unlesbarer Ordner sperrt ebenso, hat aber nichts beiseitezulegen (W7-14, E1694).
    var blockadeRaeumbar: Bool { blockadeOffen && !sicherung.ordnerUnlesbar }

    /// Die Rückfrage vor dem Räumen — sie zählt auf, was liegt, und sagt, wohin
    /// es geht. Gelöscht wird nichts — alles landet gestempelt im Register
    /// neben der Planung und geht jeden weiteren Wechsel des Schutzes mit.
    func blockadeRaeumenFragen() {
        guard let grund = sicherung.wiederanlaufBlockade, blockadeRaeumbar, !frageSperrtBefehl() else { return }
        let spuren = sicherung.blockadespuren
        var text = "Die Ablage ist gesperrt, weil sich kein stimmiger Stand feststellen ließ"
            + "\(grund.alsGrund).\n\nBeiseitelegen räumt den Weg: "
        text += spuren.isEmpty
            ? "Die App löscht nichts."
            : (spuren.count == 1 ? "Die Datei " : "Die \(spuren.count) Dateien ")
                + spuren.map { "„\($0)“" }.joined(separator: ", ")
                + (spuren.count == 1 ? " wandert" : " wandern")
                + " unter einem Stempelnamen neben die Planung. Die App löscht nichts."
        // Unpersönlich, Wortlaut des Nutzers (E829).
        text += "\n\nDanach schreibt die App wieder. Der Ordner muss für einen späteren Vergleich der "
            + "Dateien vorher gesichert werden."
        fragen(text, bestaetigung: "Beiseitelegen", nachDemSchliessen: true) { [weak self] in
            guard let self else { return }
            switch sicherung.blockadeRaeumen() {
            case .geraeumt(let namen):
                let beiseite = namen.isEmpty
                    ? "Es lag nichts mehr, was beiseitezulegen war."
                    : "\(namen.count == 1 ? "Die Datei liegt" : "\(namen.count) Dateien liegen") als "
                      + "\(namen.map { "„\($0)“" }.joined(separator: ", ")) neben der Planung."
                // Der Ordner ist ein anderer geworden: Wiederanlauf und Laden
                // laufen noch einmal wie bei einem Neustart (N54-01, E71).
                standAufnehmen()
                melden(beiseite + " " + standnachricht())
            case .gescheitert(let grund):
                // Ohne den Schlusspunkt des Grundes — eine Liste endet mit einem Satz
                // (gemessen 05.12.2026: zwei Punkte vor „Bitte“).
                melden(grund.satzanfang.nachVorgangAlsSatz("Die Sperre der Ablage bleibt")
                       + " Bitte im Ordner der Ablage nachsehen.", .warnung)
            }
        }
    }

    // ── Unverschlüsselt im Ordner der Ablage (E1404, E1406) ─────────────────

    /// Für die Übersicht der Verschlüsselung: die unverschlüsselten Dateien unter den eigenen Namen im Ordner der Ablage —
    /// nur, solange die Verschlüsselung an ist (ohne sie ist alles Klartext); abseits des Hauptstrangs gelesen.
    func unverschluesselteDateienErmitteln() async -> [String] {
        await offenliegendeDateienErmitteln().namen
    }

    /// Dieselbe Liste, dazu die Namen daraus, die sich nicht lesen lassen — nur für den Wortlaut der Übersicht
    /// (A1 d, W1, E1858) —, und die Namen daraus, die als Rettungskopie im Register liegen: Für genau sie bietet die
    /// Übersicht den Knopf „Rettungskopien versiegeln …“ (W8, RS-F12, E1887). Die festen Dateien (die Fassung davor,
    /// Lesezeichen, Sitzpläne, Lernende, Archiv) gehören nicht dazu; für sie bleibt es bei ihren eigenen Wegen.
    func offenliegendeDateienErmitteln() async -> (namen: [String], unlesbar: Set<String>, rettungskopien: [String]) {
        guard verschluesselungsstand == .an else { return ([], [], []) }
        let ablage = sicherung.ablage
        let (namen, unlesbar, rettungskopien) = await Task.detached {
            let namen = ablage.unverschluesselteDateien()
            let imRegister = Set(ablage.klartextImRegister(hoechstens: Ablage.formgrenze))
            return (namen, ablage.nichtDeutbar(namen), namen.filter { imRegister.contains($0) })
        }.value
        // Während des Lesens kann der Schutz gewechselt haben (Z-BL8c-02) — ohne Verschlüsselung gilt die Liste nicht.
        return verschluesselungsstand == .an ? (namen, unlesbar, rettungskopien) : ([], [], [])
    }

    /// Die Überschrift der Zeile in der Übersicht (W1): mit einer Datei, die sich nicht lesen lässt, „… oder unlesbar …“.
    nonisolated static func unverschluesseltUeberschrift(unlesbar: Bool) -> String {
        unlesbar ? "Unverschlüsselt oder unlesbar im Ordner der Ablage" : "Unverschlüsselt im Ordner der Ablage"
    }

    /// Die Unterzeile der Übersicht, wenn unten Dateien genannt sind (R100-W3-15, E1434). Mit einer Datei, die sich
    /// nicht lesen lässt, heißt es „… nicht oder nicht erkennbar“: Von ihr sagt die Zeile darunter, die App könne
    /// nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt ist (Z-BP2-09, E1903, E1907).
    nonisolated static func unverschluesseltUnterzeile(unlesbar: Bool) -> String {
        "Eingeschaltet — Ablage, Lesezeichen, Sicherungskopie und Export sind versiegelt, die unten genannten Dateien nicht"
            + (unlesbar ? " oder nicht erkennbar" : "")
    }

    /// Der Wortlaut der Zeile in der Übersicht — am festen Halt vom Nutzer neu gefasst (E1408, Papierkorb E1409); die
    /// Mehrzahl danach. Der mittlere Satz lautet seit E1561 „… nicht von sich aus“: Er stimmt auch für eine
    /// Rettungskopie, die der Nutzer in der Rückfrage liegen ließ (E1543) — bis 2.9.5 hieß es „aufgrund ihrer ungeklärten
    /// Herkunft“. Liegen lesbare und nicht lesbare Dateien zugleich da, heißt er „Die App versiegelt keine der
    /// genannten Dateien von sich aus.“ (E2067, E2081).
    nonisolated static func unverschluesseltText(_ namen: [String], unlesbar: Set<String> = []) -> String {
        func liste(_ n: [String]) -> String { n.map { "„\(Pfade.angezeigt($0))“" }.joined(separator: ", ") }  // F100-09
        // Was sich nicht lesen lässt, steht in einem eigenen Satz und heißt nicht „unverschlüsselt“ (A1 d, W1, E1858).
        let lesbare = namen.filter { !unlesbar.contains($0) }, andere = namen.filter { unlesbar.contains($0) }
        let eine = namen.count == 1
        var anfang = ""
        if !lesbare.isEmpty {
            anfang = lesbare.count == 1 ? "\(liste(lesbare)) liegt unverschlüsselt im Ordner der Ablage."
                                        : "Diese Dateien liegen unverschlüsselt im Ordner der Ablage: \(liste(lesbare))."
        }
        // Liegen lesbare und nicht lesbare Dateien zugleich da, heißt der zweite Satz „Weitere Dateien …“ oder „Eine
        // weitere Datei …“ (das Wort „weitere“ wie in der Rückfrage, deren Satz sonst anders lautet), und der mittlere
        // Satz nennt „keine der genannten Dateien“: Bei je zwei Dateien stünde sonst zweimal „Diese Dateien“ mit
        // verschiedenem Bezug, und das „sie“ danach bliebe offen (R104-W1c-04, E2067). „der genannten“ statt „dieser“,
        // weil sich „dieser Dateien“ auch nur auf eine der zwei Gruppen beziehen ließ (Z-N3-01, E2081).
        let gemischt = !lesbare.isEmpty && !andere.isEmpty
        if !andere.isEmpty {
            let kopf: String
            if gemischt {
                kopf = andere.count == 1 ? "Eine weitere Datei lässt sich nicht lesen: \(liste(andere))."
                                         : "Weitere Dateien lassen sich nicht lesen: \(liste(andere))."
            } else {
                kopf = andere.count == 1 ? "\(liste(andere)) lässt sich nicht lesen."
                                         : "Diese Dateien lassen sich nicht lesen: \(liste(andere))."
            }
            anfang += (anfang.isEmpty ? "" : " ") + kopf
                + (andere.count == 1
                    ? " Die App kann nicht erkennen, ob diese Datei beschädigter Klartext oder schon verschlüsselt ist."
                    : " Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt sind.")
        }
        return anfang + (gemischt ? " Die App versiegelt keine der genannten Dateien von sich aus. "
                                  : " Die App versiegelt sie nicht von sich aus. ")
            // Gelöscht liegt der Klartext im Papierkorb weiter, bis er geleert ist (Z-BL8c-04, E1409). Die Mehrzahl seit v103
            // wie die Einzahl im Passiv, die Klammer beim Finder (W1-20, E1640).
            + (eine ? "Wird sie nicht mehr gebraucht, kann sie im Finder gelöscht und der Papierkorb geleert werden "
                      + "(„Ablage → Ordner der Autosicherung zeigen“)."
                    : "Werden sie nicht mehr gebraucht, können sie im Finder gelöscht werden („Ablage → Ordner der "
                      + "Autosicherung zeigen“); danach kann der Papierkorb geleert werden.")
    }

    // ── Neue Planung ohne Entsperren (E1386, E1387) ───────────────────────

    /// Ob „Neue Planung“ zuerst fragt, ob die Ablage beiseitegehen soll: gesperrt — versiegelt und nicht entsperrt, oder
    /// ohne Kopf, weil eine neuere Fassung der App geschrieben hat (E1402) —, das Blatt der Freigabe nicht offen und
    /// Touch ID nicht im Gang, keine Blockade (die hat ihren eigenen Ausweg, E67). Ob eine Freigabe aussteht
    /// (`entsperrungOffen`), zählt nicht: Das bleibt nach dem Abbrechen wahr, und ohne Kopf steht keine aus.
    nonisolated static func neubeginnMoeglich(stand: Verschluesselungsstand, freigabeOffen: Bool, blockade: Bool) -> Bool {
        stand == .gesperrt && !freigabeOffen && !blockade
    }

    var neubeginnMoeglich: Bool {
        Planungsspeicher.neubeginnMoeglich(stand: verschluesselungsstand,
                                           freigabeOffen: offenerDialog == .entsperren || entsperrungLaeuft,
                                           blockade: blockadeOffen)
    }

    /// Gesperrt ohne Kopf: Eine neuere Fassung der App hat die Planung geschrieben (B04, B07a seit v41) — nichts zu
    /// entsperren. Der Startbildschirm sagt es so (E1405), die Rückfrage hat ihren eigenen Wortlaut (E1402).
    var ausNeuererFassung: Bool { verschluesselungsstand == .gesperrt && sitzung.entsperrung == nil }

    /// Der Wortlaut der Rückfrage, wenn eine neuere Fassung geschrieben hat (E1402) — am festen Halt vom Nutzer neu gefasst
    /// (E1408, einheitlich „Fassung“). Er nennt den Preis: Kehrt die neuere Fassung zurück, findet sie die neue Planung vor.
    /// Die Sicherungskopie wie in `neubeginnText` (E1432), seit der Neubeginn sie ausschaltet (Z-E1430-01).
    nonisolated static func neubeginnTextNeuere() -> String {
        "Die Planung auf diesem Mac stammt aus einer neueren Fassung der App; die hier installierte Fassung kann sie nicht "
            + "lesen.\n\nFür eine neue Planung werden alle Dateien der Ablage unverändert in einen Unterordner "
            + "„neuere-fassung-…“ im Ordner der Ablage verschoben — gelöscht wird nichts. Lernende und Sitzpläne sind "
            + "eingeschlossen; die neue Planung beginnt ohne sie, unverschlüsselt und ohne Sicherungskopie.\n\nWird die "
            + "neuere Fassung der App wieder installiert, findet sie die neue Planung vor; die alte liegt dann im "
            + "Unterordner."
    }

    /// Der Wortlaut der Rückfrage (E1387), am Abbild gesichtet und erweitert festgelegt (E1394, E1395); die Sicherungskopie
    /// seit E1432 — die Meldung danach verfällt unter dem Blatt „Neue Planung“ (H-D1-01); dass sie auch nach der
    /// Übernahme aus bleibt, seit E1439, als Folge gesagt, nicht als Ort der Wahl ihres Ordners (E1444, ZR-E1430-01).
    nonisolated static func neubeginnText(freigabe: String) -> String {
        // `freigabe` steht im Akkusativ („Touch ID oder das Anmeldepasswort“) — wie im gesperrten Leerzustand.
        "Zum Öffnen der verschlüsselten Planung braucht es \(freigabe), die Passphrase oder den "
            + "Wiederherstellungsschlüssel.\n\nFür eine neue Planung wandern alle Dateien der Ablage, wie sie sind, in einen "
            + "Unterordner „versiegelt-…“ im Ordner der Ablage; die App löscht nichts. Lernende und Sitzpläne wandern mit; "
            + "die neue Planung beginnt ohne sie, unverschlüsselt und ohne Sicherungskopie.\n\nMit Passphrase oder "
            + "Wiederherstellungsschlüssel lässt sich die alte Planung später über „Öffnen …“ übernehmen; "
            + "Lernende und Sitzpläne bleiben dabei im Unterordner, die Sicherungskopie bleibt aus."
    }

    /// Die Meldung nach dem Neubeginn (E1387). Nach einem Alarm F-23.3 liegt in `planung.json` die unverschlüsselte Datei,
    /// die ihn auslöste, und die versiegelte Fassung als `planung-vorher.json` (Z-BL7R-02). Der Schluss nennt, was jetzt
    /// aus ist — auch die Sicherungskopie, die `neubeginnAusfuehren` ausschaltet (Z-E1430-01); er gilt auch, wenn danach
    /// Frage 1 die Verschlüsselung anbietet (E1428). Wo Verschlüsselung oder Sicherungskopie vorher nicht eingerichtet
    /// waren, ist das „wieder“ ungenau — vermerkt (Z-E1430-03, ZR-E1430-02). Festgelegt am
    /// Abbild der Handprobe (E1433). Sie erscheint, während sich das Blatt „Neue Planung“ öffnet, und verfällt darunter —
    /// darum nennt schon die Rückfrage die Sicherungskopie (H-D1-01, E1432).
    nonisolated static func neubeginnMeldung(unterordner name: String, nachAlarm: Bool, neuere: Bool = false) -> String {
        (neuere
            ? "Die Dateien der Planung aus der neueren Fassung liegen unverändert im Unterordner „\(name)“ im Ordner der "
              + "Ablage."
            : nachAlarm
            ? "Die Dateien der Ablage liegen unverändert im Unterordner „\(name)“ im Ordner der Ablage — die verschlüsselte "
              + "Fassung als „planung-vorher.json“, die unverschlüsselte Datei, die die Warnung auslöste, als „planung.json“."
            : "Die Dateien der verschlüsselten Planung liegen unverändert im Unterordner „\(name)“ im Ordner der Ablage.")
            + " Verschlüsselung und Sicherungskopie sind jetzt aus; beides lässt sich unter „Einstellungen“ einrichten."
    }

    /// Warum „Neue Planung“ bei gesperrter Ablage gerade nicht fragt — statt des Blatts, das „Planung anlegen“ ablehnte
    /// (Z-BL7-06). Den Fall „neuere Fassung“ gibt es hier seit E1402 nicht mehr: Auch dann fragt sie.
    var neubeginnHinweis: String {
        // Bei jeder Blockade gilt der Sperrhinweis (W1-01, E1784, E2092). Seit E2062 und E2080 kommt `neuePlanungOeffnen`
        // in dieser Lage nicht mehr hierher, weil seine Schranke davor steht (Z-N2-02). Diese Zeile lesen nur noch die
        // Prüfungen (Z-N2B-01).
        if blockadeOffen { return sperrhinweis }
        return "Die Freigabe läuft noch — erst wenn sie beendet oder abgebrochen ist, lässt sich „Neue Planung …“ wählen."
    }

    /// „Neue Planung“ bei versiegelter, nicht entsperrter Ablage (E1387) oder über einer Planung aus einer neueren Fassung
    /// (E1402): erst die Rückfrage. Bestätigt, geht die Ablage beiseite, und der Start läuft wie beim ersten Mal — das Blatt
    /// „Neue Planung“ kommt danach. Das direkte Anlegen bleibt gesperrt (`neuePlanung`): Nur diese Frage legt beiseite.
    func neubeginnFragen() {
        guard neubeginnMoeglich, !frageSperrtBefehl() else { return }
        // Welche Lage gefragt wurde, gilt auch für die Antwort (E1402): versiegelt oder aus einer neueren Fassung.
        let neuere = ausNeuererFassung
        fragen(neuere ? Planungsspeicher.neubeginnTextNeuere()
                      : Planungsspeicher.neubeginnText(freigabe: Tresor.freigabeName(biometrie: geraeteBiometrie)),
               bestaetigung: "Beiseitelegen und neu beginnen", nachDemSchliessen: true) { [weak self] in
            self?.neubeginnAusfuehren(neuere: neuere)
        }
    }

    /// Bestätigt: beiseite, dann der Start wie nach dem Räumen einer Blockade — der Ordner ist ein anderer geworden (E71).
    /// Gelingt das Beiseitelegen nicht, bleibt die Sitzung gesperrt.
    private func neubeginnAusfuehren(neuere: Bool) {
        guard neubeginnMoeglich, ausNeuererFassung == neuere else {
            // Zwischen Frage und Antwort entsperrt, eine Freigabe begonnen oder die Lage eine andere — nie still (Z-BL7-09).
            melden("Es wurde nichts beiseitegelegt — die Lage der Ablage hat sich seit der Frage geändert.")
            return
        }
        switch sicherung.versiegeltBeiseitelegen(vorsatz: neuere ? .neuereFassung : .versiegelt) {
        case .success(let name):
            sitzung = .leer
            // Sitzpläne und Lernende stellt `standAufnehmen` selbst zurück (`laden`); der Ordnerzugriff kennt den Weg aus
            // „zu“ nur hierher.
            zugriff.klartextOeffnen()
            // Der Schalter der Sicherungskopie liegt in den Einstellungen und stünde sonst „an“ — bei versiegelter Ablage
            // ohne Zielordner, der mit den Lesezeichen beiseiteging, und mit einer Nachwahl, die nach dem Anlegen einen
            // Ordner verlangt. Rückfrage und Meldung sagen „aus“ (Z-E1430-01, gemessen 28.11.2026).
            autoexportAktiv = false
            // Der Stand der letzten Kopie galt der beiseitegelegten Planung (F100-08, RS-A3): Bis 2.9.7 nannten die
            // Einstellungen ihn weiter, neben dem ausgeschalteten Schalter.
            sicherung.kopiestandVergessen()
            // Ein Alarm F-23.3 galt der beiseitegelegten Ablage (Z-BL7-03) — die neue beginnt ohne. Die Meldung sagt dann,
            // welche Datei die versiegelte Fassung ist (Z-BL7R-02).
            let nachAlarm = klartextAlarm
            klartextAlarm = false
            standAufnehmen()
            melden(Planungsspeicher.neubeginnMeldung(unterordner: name, nachAlarm: nachAlarm, neuere: neuere))
        case .failure(let fehler):
            melden((neuere ? "Die Planung aus der neueren Fassung ließ sich nicht beiseitelegen"
                           : "Die verschlüsselte Planung ließ sich nicht beiseitelegen")
                   + "\(fehler.localizedDescription.alsGrund). Die Ablage bleibt gesperrt.", .warnung)
        }
    }

    /// Was aus der Ablage geworden ist, nachdem der Ausweg sie geräumt hat —
    /// der Nutzer soll den Vorgang nicht erraten müssen (E71).
    private func standnachricht() -> String {
        if let grund = sicherung.wiederanlaufBlockade {
            // Ohne den Schlusspunkt des Grundes: Eine Liste des Übergangs endet mit einem Satz (L2, E1763).
            return grund.satzanfang.nachVorgangAlsSatz("Die Ablage bleibt gesperrt")
        }
        if verschluesselungsstand == .gesperrt {
            return "Die Planung ist versiegelt und muss noch entsperrt werden."
        }
        if planung != nil {
            return "Der bisherige Stand ist neu eingelesen; die App schreibt wieder."
        }
        return "In der Ablage liegt keine Planung — bitte eine neue anlegen."
    }

    /// Was der Übergabestand beim Start vorfindet (E50, E53): Eine Marke mit
    /// passenden Zwillingen wird eingesetzt; Zwillinge ohne Marke werden
    /// entfernt; was nicht zu vollenden ist, geht über die Vorgänger zurück und
    /// kommt gestempelt ins Register — der bisherige Stand gilt. Nur wenn
    /// nichts einzusetzen und nichts beiseitezulegen war (der Ordner lässt sich
    /// nicht schreiben) oder der Rückweg fehlt (zwei Stände), wird nichts
    /// geladen — `false`.
    private func uebergangWiederanlaufen() -> Bool {
        let befund = sicherung.uebergangWiederanlaufen(stempel: Zeitrechnung.dateistempel())
        // Erst die Lage der Ablage, dann die Meldung: Was nicht freigegeben
        // ist, ändert von hier an niemand mehr — kein Dienst, keine
        // Rettungskopie, kein Nachziehen (E66).
        switch befund {
        case .nichts, .vollendet, .zurueckgenommen, .beiseitegelegt:
            sicherung.wiederanlaufFreigeben()
        case .blockiert(_, let grund), .gesperrt(_, let grund), .gemischt(_, let grund):
            sicherung.wiederanlaufBlockieren(grund)
        case .ordnerUnlesbar(let grund):
            sicherung.wiederanlaufBlockieren(grund, ordnerUnlesbar: true)
            // Auch die Dienste, die selbst schreiben, wie beim unzulässigen Prüfordner (F103-09 Teil 2, E1862): Den
            // Schutz dieser Ablage kennt niemand. Bis 2.9.7 blieben sie offen, und der Ordnerzugriff hätte einen
            // Zielordner der Sicherungskopie im Klartext in die Einstellungen geschrieben. Frei werden sie mit dem
            // Start, der den Ordner lesen kann.
            zugriff.schliessen()
            sitzplaene.schliessen()
            lernende.schliessen()
        }
        switch befund {
        case .nichts:
            break
        case .vollendet(let art):
            melden("\(art.satzanfang) war beim letzten Beenden nicht abgeschlossen und ist jetzt vollendet — "
                   + "die Ablage und ihre Nebendateien sind jetzt auf demselben Stand.")
        case .zurueckgenommen(let art, let grund, let rettung):
            melden("\(art?.satzanfang ?? "Ein Übergang") war beim letzten Beenden nicht abgeschlossen und ließ sich "
                   + "nicht vollenden\(grund.alsGrund). Die App hat zurückgenommen, was schon getauscht war; es gilt "
                   + "der bisherige Stand. Die Dateien des Übergangs liegen als "
                   + "\(rettung.map { "„\($0)“" }.joined(separator: ", ")) neben der Planung. Bitte den Übergang "
                   + "erneut ausführen.", .warnung)
        case .beiseitegelegt(let art, let grund, let rettung):
            melden("\(art?.satzanfang ?? "Ein Übergang") war beim letzten Beenden nicht abgeschlossen und ließ sich "
                   + "nicht vollenden\(grund.alsGrund). Eingesetzt war noch nichts; es gilt der bisherige Stand. Die "
                   + "Dateien des Übergangs liegen als \(rettung.map { "„\($0)“" }.joined(separator: ", ")) neben der "
                   + "Planung. Bitte den Übergang erneut ausführen.", .warnung)
        case .blockiert(let art, let grund):
            melden(grund.satzanfang.nachVorgangAlsSatz(
                       "\(art?.satzanfang ?? "Ein Übergang") war beim letzten Beenden nicht abgeschlossen, und seine "
                       + "Übergangsdatei fehlt oder lässt sich nicht deuten") + " Welche "
                   + "Dateien zu ihm gehören, ist damit nicht zu sagen. Die App lädt nichts, schreibt nichts und ändert "
                   + "nichts. Bitte den Ordner der Ablage sichern und die Dateien von Hand prüfen.", .warnung)
            return false
        case .ordnerUnlesbar(let grund):
            // Kein Übergang, nur ein Ordner, über den nichts zu erfahren ist (W7-14, E1694).
            melden("\(grund.ohneSchlusspunkt.satzanfang). Die App lädt nichts, schreibt nichts und ändert nichts. Bitte "
                   + "prüfen, ob sich der Ordner der Ablage im Finder öffnen lässt, und die App neu starten.", .warnung)
            return false
        case .gesperrt(let art, let grund):
            melden("\(art?.satzanfang ?? "Ein Übergang") war beim letzten Beenden nicht abgeschlossen und ließ sich "
                   + "nicht vollenden\(grund.alsGrund). Bis ein Start den Übergang vollendet, lädt und schreibt die App nichts. "
                   + "Bitte den Ordner der Ablage prüfen und die App neu starten.", .warnung)
            return false
        case .gemischt(let art, let grund):
            melden("\(art?.satzanfang ?? "Ein Übergang") war beim letzten Beenden nicht abgeschlossen und ließ sich "
                   + "weder vollenden noch zurücknehmen\(grund.alsGrund). In der Ablage liegen zwei Stände "
                   + "nebeneinander; die App lädt und schreibt nichts. Bitte den Ordner der Ablage sichern und die "
                   + "Dateien von Hand prüfen; die Dateien des Übergangs liegen unverändert.", .warnung)
            sicherung.gesperrt = true
            return false
        }
        return true
    }

    /// Nicht überschreiben, was sich nur nicht lesen ließ — und, wenn es geht,
    /// die Fassung davor retten. Derselbe Rettungsweg wie beim unlesbaren
    /// JSON: Ohne ihn legte der Nutzer eine neue Planung an, und deren erstes
    /// Schreiben schöbe planung-vorher.json fort — die letzte gute Fassung
    /// wäre dahin. `ohnePlanung`: An der Stelle der Ablage liegt ein Behälter ohne Planung (E1398) — ohne Rettung
    /// bekommt er einen eigenen, kurzen Satz (E1463).
    func unlesbarenStandBehandeln(_ fehler: any Error, ohnePlanung: Bool = false) {
        sicherung.gesperrt = true
        sicherung.startsperre = true
        switch fassungDavorPruefen() {
        case .entsperren(let vorige):
            // Auch die Fassung davor ist verschlüsselt: erst entsperren, dann retten.
            entsperrungBeginnen(.vorige(vorige, fehler.localizedDescription))
            return
        case .lesbar(let gerettet, let bilanz):
            vorigeRettung(gerettet, bilanz: bilanz, grund: fehler.localizedDescription)
            return
        case .keine:
            break
        }
        // Ohne Planung gibt es nichts zu exportieren: Die Störung bleibt vermerkt (Werkzeugleiste), ihre allgemeine
        // Meldung „… schlägt fehl. Bitte über „Export“ …“ entfällt (E1464).
        sicherung.lageMelden(.schreiben, still: true)
        // Der Behälter ohne Planung bekommt einen kurzen Satz: Er steht im Fuß des Blatts „Neue Planungsdatei“, der nur
        // zwei Zeilen zeigt (E1463, E856).
        let satz = ohnePlanung ? "Die Autosicherung enthält keine Planung und bleibt unberührt — bitte die Datei prüfen."
            : (fehler is Klartextbefund ? "Die Autosicherung lag unverschlüsselt in der verschlüsselten Ablage. "
               : "Die Autosicherung ließ sich nicht lesen\(fehler.localizedDescription.alsGrund). ")
                + "Die App überschreibt nichts, bis eine Planung angelegt oder geöffnet ist — bitte die Datei prüfen."
        melden(satz + Planungsspeicher.vorigeKlartextSatz(sicherung.vorigeFassungLesen(), tresorGesetzt: tresor != nil),
               .warnung)
        offenerDialog = .neuePlanung
    }

    /// Was die Fassung davor für eine Rettung taugt (E1456, V2 a): die eine Prüfung für jeden Weg, der sie als Planung
    /// laden würde — der unlesbare, der beschädigte und der zu große Stand. Ein Behälter mit bekanntem Inhalt außer
    /// „planung“ ist keine Fassung davor (E1398, F100-02); ein Behälter ohne Schlüssel wird erst entsperrt, dann gerettet
    /// (F100-01). Bis 2.9.4 prüfte jeder Weg für sich, und keiner auf E1398.
    enum FassungDavor {
        case keine
        case entsperren(Data)
        case lesbar(Planung, Planungsdatei.Verlustbilanz)
    }

    func fassungDavorPruefen() -> FassungDavor {
        guard let vorige = sicherung.vorigeFassungLesen() else { return .keine }
        if Tresor.istBehaelter(vorige) {
            if Planungsspeicher.behaelterOhnePlanung(vorige) != nil { return .keine }
            if tresor == nil { return .entsperren(vorige) }
        }
        guard let klartext = try? sicherung.ablage.entsiegelt(vorige, tresor: tresor),
              let (gerettet, bilanz) = try? Planungsdatei.lesenMitBilanz(klartext) else { return .keine }
        return .lesbar(gerettet, bilanz)
    }

    /// F-23.3 (E1378): Klartext an der Stelle der versiegelten Ablage — der Grund für den Weg des unlesbaren Stands.
    struct Klartextbefund: LocalizedError {
        static let grund = "unverschlüsselt in der verschlüsselten Ablage"
        var errorDescription: String? { Self.grund }
    }

    /// F-23.3 (E1378): Warnen nur, wenn diese App die Ablage zuletzt selbst verschlüsselt geschrieben hat **und** die
    /// Fassung davor noch ein Behälter ist. Jedes eigene Klartext-Schreiben löscht den Merker vorher; ein Aufheben —
    /// auch durch eine ältere Fassung, die den Merker nicht kennt — legt die Fassung davor im Klartext hin, sofern die
    /// Generation sie umstellen konnte. Sonst schützt beim eigenen Aufheben der Merker allein; nach dem Aufheben durch eine
    /// ältere Fassung bliebe dann ein Alarm möglich (F233-7, F233N-7).
    nonisolated static func klartextStattBehaelter(zuletztVersiegelt: Bool, vorige: Data?) -> Bool {
        guard zuletztVersiegelt, let vorige else { return false }
        return Tresor.istBehaelter(vorige)
    }

    /// A6 (W3, E1863): der stehende Hinweis beim Start über Klartext an der Stelle der versiegelten Ablage, wenn die
    /// Fassung davor fehlt.
    static let klartextOhneFassungDavorText = "Die Planung liegt unverschlüsselt im Ordner der Ablage, obwohl die App sie "
        + "zuletzt verschlüsselt gesichert hat. Die Fassung davor fehlt. Wurde die Datei nicht bewusst ersetzt, bitte im "
        + "Ordner der Ablage nachsehen, woher sie stammt („Ablage → Ordner der Autosicherung zeigen“)."

    /// W7 (RS-F9, E1887; neu gefasst nach E1930, Z-BP3A-05): der Grund, wenn eine Datei ankommt, während die Ableitung
    /// einer verlassenen Datei noch läuft. Passphrase und Wiederherstellungsschlüssel gehen denselben Weg (gemessen am
    /// 10.12.2026) — der Satz nennt darum beides.
    nonisolated static func ableitungLaeuftText(_ dateiname: String) -> String {
        "„\(dateiname)“ wurde nicht geöffnet, weil die App gerade noch die Passphrase oder den Wiederherstellungsschlüssel "
            + "prüft. Bitte die Datei erneut öffnen."
    }

    /// F233-2: Warum `daten` keine lesbare Planung ist — `nil`, wenn sie eine ist.
    static func lesefehler(_ daten: Data) -> (any Error)? {
        do {
            _ = try Planungsdatei.lesenMitBilanz(daten)
            return nil
        } catch {
            return error
        }
    }

    /// Der Zusatz, wenn die Fassung davor unverschlüsselt in einer verschlüsselten Ablage liegt — dann rettet die App
    /// sie nicht still (F-23.1), nennt sie aber. Leer in jedem anderen Fall.
    nonisolated static func vorigeKlartextSatz(_ vorige: Data?, tresorGesetzt: Bool) -> String {
        guard tresorGesetzt, let vorige, !Tresor.istBehaelter(vorige) else { return "" }
        return " Die Fassung davor liegt unverschlüsselt in der verschlüsselten Ablage und wurde darum nicht geladen; "
            + "sie bleibt erhalten."
    }

    /// Die gerettete Vorgängerfassung laden und wieder hinlegen.
    func vorigeRettung(_ gerettet: Planung, bilanz: Planungsdatei.Verlustbilanz,
                               grund: String) {
        planung = gerettet
        zurLaufendenWoche()
        // Die Platte trägt den geretteten Stand nicht — `jetztSichern()` legt
        // ihn hin, sobald der unlesbare Stand beiseiteliegt.
        sicherung.standUnbekannt()
        sicherung.startsperreAufheben()
        jetztSichern()
        // F-23.3: Lag statt der versiegelten Ablage Klartext, sagt die Meldung das — lesbar war er ja.
        let klartext = grund == Klartextbefund.grund
        let nachsatz = Planungsspeicher.rettungsnachsatz(klartext: klartext, gesperrt: sicherung.gesperrt)
        // Auch die gerettete Fassung kommt von außen, und das `jetztSichern()`
        // darüber hat sie gekürzt schon hingelegt.
        melden((klartext ? "Die Autosicherung lag unverschlüsselt in der verschlüsselten Ablage — die Fassung davor "
                : "Die Autosicherung ließ sich nicht lesen\(grund.alsGrund). Die Fassung davor ")
               + "(\(Zeitrechnung.zeitpunktLang(gerettet.geaendert))) wurde geladen. "
               + nachsatz + Planungsspeicher.verlusttext(bilanz)
               + Planungsspeicher.unbekannteAngabenText(bilanz.unbekannteAngaben,
                                                        Planungsspeicher.rettungsfundort(gesperrt: sicherung.gesperrt)),
               .warnung)
    }

    /// E1398 (BL8b): Ein Behälter an der Stelle der Ablage, dessen Kopf einen bekannten Inhalt trägt, der keine Planung ist —
    /// etwa „rohdaten“, wie das Nachholen bis 2.9.3 fremden Klartext neben der Ablage versiegelte. Der Lader prüfte den Inhalt
    /// nicht: In
    /// `planung.json` umbenannt, lud der Start ihn still (gemessen 27.11.2026, 12:55). Diese App schreibt die Ablage seit v32
    /// nur mit „planung“ (nachgelesen); ein unbekannter oder fehlender Inhalt (etwa aus einer neueren Fassung) geht den
    /// gewohnten Weg. Der Kopf ist an das Chiffrat gebunden — umgeschrieben öffnet er sich nicht (Prüfung `inhaltGebunden`).
    /// `nil`: nichts spricht dagegen.
    nonisolated static func behaelterOhnePlanung(_ daten: Data) -> Ablage.Lesefehler? {
        guard let kopf = try? Tresor.kopfLesen(daten), let inhalt = Tresor.Inhalt(rawValue: kopf.inhalt),
              inhalt != .planung else { return nil }
        return Ablage.Lesefehler(text: "ein verschlüsselter Behälter, der keine Planung enthält, sondern "
                                 + Planungsspeicher.inhaltImSatz(kopf.inhalt))
    }

    /// Wie der Inhalt eines Behälters im Satz heißt, statt seines inneren Namens („rohdaten“, R100-W1-10). Die Namen sind
    /// die, die lesbare Dateien verwenden; ein unbekannter bleibt in Anführungszeichen stehen. Am Abbild festgelegt (E1435).
    nonisolated static func inhaltImSatz(_ roh: String) -> String {
        switch roh {
        // Derselbe Inhalt trägt die Jahresdatei der Ablage und den Export (Z-E1430-04).
        case "lernende": "Daten der Lernendenverwaltung"
        case "archiv": "ein Archiv der Lernendenverwaltung"
        case "status": "eine Statusdatei der Web App"
        case "sitzplaene": "Sitzpläne"
        case "lesezeichen": "Lesezeichen"
        case "rohdaten": "nachträglich versiegelte Daten unbekannter Art"
        default: "einen Inhalt „\(roh)“"
        }
    }

    /// Der Satz nach „… wurde geladen.“ (F-23.3, E1390): wo der Stand liegt, den die Rettung ersetzte — und nach einem
    /// Alarm, wie eine bewusst ersetzte Datei zurückkommt. Die Rettungskopie bleibt dabei unverschlüsselt (E1396):
    /// Versiegelt unter dem Schlüssel der Ablage, lüde der Start sie, in `planung.json` umbenannt, still (Z-BL8-01).
    nonisolated static func rettungsnachsatz(klartext: Bool, gesperrt: Bool) -> String {
        switch (klartext, gesperrt) {
        case (false, true): "Bis der unlesbare Stand beiseiteliegt, wird nichts geschrieben."
        case (false, false): "Der unlesbare Stand liegt als Rettungskopie daneben."
        case (true, true): "Bis die unverschlüsselte Datei beiseiteliegt, wird nichts geschrieben."
        case (true, false): "Die unverschlüsselte Datei liegt als Rettungskopie daneben. Wurde die Datei bewusst ersetzt, "
            + "lässt sie sich über „Öffnen …“ übernehmen."
        }
    }

    /// Der Klartext der Ablage — gelesen wie bisher, samt Rettungsweg über die
    /// Vorgängerfassung, die ihrerseits ein Behälter sein kann.
    func geladenAusKlartext(_ daten: Data) {
        do {
            let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(daten)
            planung = gelesen
            sicherung.standUebernommen(gelesen.geaendert)
            zurLaufendenWoche()
            // Ersetzte Kennungen wären bei jedem Lesen andere — ein Sitzplan oder eine Bindung an
            // sie ginge beim nächsten Start verloren (B102). Darum erst das Original bewahren, dann
            // einmal schreiben (E456 a) — nur, wenn geschrieben werden kann: Über der Schreibgrenze
            // entstünde sonst bei jedem Start eine Kopie (Z-AV7-02). Misslingt die Kopie oder trägt
            // sie nicht, was gelesen wurde (die Datei zwischen Start und Entsperren ersetzt,
            // Z-AV7-04), bleibt es beim Schreiben mit der nächsten Änderung.
            var kopie: String?
            if bilanz.ersetzteKennungen > 0, sicherung.stoerung == nil, !sicherung.gesperrt,
               let angelegt = sicherung.ablage.dateiKopieren(
                   sicherung.ablage.datei, als: "planung-bereinigt-\(Zeitrechnung.dateistempel()).json") {
                if sicherung.ablage.nebendateiTraegt(angelegt, daten, tresor: tresor) {
                    kopie = angelegt
                    // Das Schreiben rückt planung-vorher.json weiter — die Fassung davor bleibt
                    // gestempelt daneben (Z-AV7-03).
                    sicherung.vorigeFassungMitstempeln()
                    sicherung.standUnbekannt()
                } else {
                    sicherung.ablage.kopieVerwerfen(angelegt)
                }
            }
            // Was der eigene Stand beim Lesen verliert, schriebe die nächste
            // Autosicherung sonst kommentarlos gekürzt zurück.
            let verlust = Planungsspeicher.verlusttext(bilanz)
            // Unbekannte Angaben als eigener Satz (E1079, Z-BE4-R01): „Die Autosicherung wurde geladen.“ trägt nur „Übergangen:“.
            // Mit Kopie sichert der Ladeweg gleich danach (`jetztSichern()` unten) — ohne die Angaben; das Original trägt sie
            // (H3-04, R-BE8-04).
            let unbekannt = Planungsspeicher.unbekannteAngabenText(bilanz.unbekannteAngaben,
                                                                   kopie == nil ? .autosicherung : .gesichert)
            if !verlust.isEmpty || !unbekannt.isEmpty {
                melden((verlust.isEmpty ? String(unbekannt.dropFirst()) : "Die Autosicherung wurde geladen." + verlust + unbekannt)
                       + (kopie.map { " Das Original liegt als „\($0)“ neben der Planung." }
                          ?? " Die Fassung davor liegt als „planung-vorher.json“ daneben."),
                       .warnung)
            }
            // Erst die Planung, dann der Stand vom iPad — er ändert sie.
            statusUebernehmen()
            if kopie != nil { jetztSichern() }
        } catch let fehler as Planungsfehler where fehler.art == .neuereFassung {
            // Eine neuere Fassung hat geschrieben: nichts anfassen, nichts
            // beiseitelegen — die Sitzung bleibt zu, bis die App nachgezogen ist.
            sicherung.gesperrt = true
            sitzung = .gesperrt(.ablage(daten), nil)
            zugriff.schliessen()
            sitzplaene.schliessen()
            lernende.schliessen()
            melden(fehler.text, .warnung)
        } catch {
            // Sonst überschriebe die nächste neue Planung den letzten Rest. Gelingt das Beiseitelegen nicht, gilt der
            // Weg des unlesbaren Stands (BL4b).
            beschaedigtenStandBehandeln(error, beschreibung: "unlesbar")
        }
    }

    /// Ein unlesbarer oder zu großer Stand. Ist die Fassung davor versiegelt und der Schlüssel zu, bleibt der Stand
    /// liegen, bis das Entsperren gelang — derselbe Weg wie mit Merker (`unlesbarenStandBehandeln`): Nach einem Abbruch
    /// fragt auch der nächste Start wieder, und die Nebendateien bleiben zu (E1472, R101-W1-01). Bis dahin legte dieser
    /// Weg den Stand zuerst beiseite; nach Abbruch und Neustart öffnete „Neue Planung“, und versiegelte Sitzpläne galten
    /// als fremd. Sonst beiseite und retten; gelingt das Beiseitelegen nicht, gilt der Weg des unlesbaren Stands (BL4b).
    private func beschaedigtenStandBehandeln(_ fehler: any Error, beschreibung: String) {
        if case .entsperren = fassungDavorPruefen() {
            unlesbarenStandBehandeln(fehler)
        } else if sicherung.ablage.beschaedigtenStandBeiseitelegen(stempel: Zeitrechnung.dateistempel()) {
            beschaedigtenStandRetten(beschreibung: beschreibung, grund: fehler.localizedDescription)
        } else {
            unlesbarenStandBehandeln(fehler)
        }
    }

    /// Nach dem Beiseitelegen: die Fassung davor laden und wieder hinlegen —
    /// ohne brauchbare nach einer neuen Planung fragen. `beschreibung` sagt,
    /// was mit dem Stand war (unlesbar, größer als die Lesegrenze); `grund` steht in der Meldung nach dem Entsperren.
    /// Ist die Fassung davor versiegelt und der Schlüssel noch zu, kommt der Stand nicht hierher, sondern bleibt liegen
    /// (`beschaedigtenStandBehandeln`, E1472).
    private func beschaedigtenStandRetten(beschreibung: String, grund: String) {
        switch fassungDavorPruefen() {
        case .lesbar(let gerettet, let bilanz):
            planung = gerettet
            zurLaufendenWoche()
            // Jetzt, solange keine planung.json daneben liegt: Der übernächste
            // Schreibvorgang schöbe die ungekürzte Vorgängerfassung sonst fort.
            sicherung.vorigeFassungMitstempeln()
            // Die Platte trägt den geretteten Stand nicht — `jetztSichern()` legt
            // ihn als planung.json hin, sonst fände der nächste Start nichts.
            sicherung.standUnbekannt()
            jetztSichern()
            melden("Die letzte Autosicherung war \(beschreibung) — die Fassung davor "
                   + "(\(Zeitrechnung.zeitpunktLang(gerettet.geaendert))) wurde geladen "
                   + "und wieder gesichert. Der beiseitegelegte Stand liegt als "
                   + "Rettungskopie daneben." + Planungsspeicher.verlusttext(bilanz)
                   + Planungsspeicher.unbekannteAngabenText(bilanz.unbekannteAngaben, .gesichert),
                   .warnung)
            return
        case .keine, .entsperren:
            // `.entsperren` kommt nicht hierher (`beschaedigtenStandBehandeln` prüft vorher, E1472); käme es doch, hält
            // B2 die Fassung davor gestempelt und die Ablage zu.
            break
        }
        // B2: Auch ohne Rettung bleibt die Fassung davor gestempelt erhalten — sonst schöbe das zweite Schreiben der
        // neuen Planung sie fort. Unbedenklich, weil die Sitzung keine Planung trägt: Bis zum Anlegen oder Öffnen
        // schreibt nichts (BL2N-1). Aufgerufen nur nach gelungenem Beiseitelegen (BL4b).
        let vorige = sicherung.vorigeFassungLesen()
        sicherung.vorigeFassungMitstempeln()
        // Dieselbe Sperre wie beim unlesbaren Stand: Bis eine Planung angelegt oder geöffnet ist, ist die Ablage nicht offen
        // — die Nebendateien bleiben unberührt (E1456, BM2-02). Das Aufheben findet den Stand schon beiseite.
        sicherung.gesperrt = true
        sicherung.startsperre = true
        melden("Die letzte Autosicherung war \(beschreibung) und wurde als Rettungskopie beiseitegelegt."
               + Planungsspeicher.vorigeKlartextSatz(vorige, tresorGesetzt: tresor != nil),
               .warnung)
        offenerDialog = .neuePlanung
    }


    // ── Ändern und zurücknehmen (E82) ─────────────────────────────────────

    /// **Der Weg, auf dem die Planung geändert wird.** Er nimmt die
    /// Momentaufnahme, wendet die Änderung an, meldet sie beim Verlauf an und
    /// sichert — an einer Stelle, nicht an vierzig.
    ///
    /// `name` ist der Wortlaut fürs Menü („Vorhaben löschen“); `kennung` sagt
    /// der Schreibphase, worauf sich die Handlung bezieht (E88) — sie gehört zu
    /// Eingaben, die fortgesetzt werden (ein Name, den jemand tippt), nicht zu
    /// abgeschlossenen Handgriffen.
    ///
    /// Ändert die Handlung nichts, geschieht nichts: kein Schritt, kein
    /// Schreiben. Das ist keine Sparsamkeit, sondern die Bedingung dafür, dass
    /// ein Widerrufen immer etwas bewirkt.
    @discardableResult
    func aendern(_ name: String, kennung: String? = nil,
                 beiwerk: Ruecknahme<Planung>.Beiwerk? = nil, staendeDavor: Lernendenbestand? = nil,
                 _ handlung: (inout Planung) -> Void) -> Bool {
        guard var stand = planung else { return false }
        let vorher = stand
        handlung(&stand)
        guard stand != vorher else { return false }
        let davor = staendeDavor ?? lernende.bestand
        aufEigenemWeg { planung = stand }
        verlauf.anmelden(name, kennung: kennung, vorher: vorher, nachher: stand,
                         beiwerk: beiwerk ?? hakenBeiwerk(vorher: vorher, nachher: stand, staendeDavor: davor))
        sichern()
        return true
    }

    /// Was das Menü von einem Verlauf liest — gleich, welchen Stand er trägt.
    private struct Verlaufslage {
        let kannZurueck: Bool
        let kannVor: Bool
        let naechsterName: String?
        let wiederholungsName: String?

        @MainActor init<Stand>(_ verlauf: Ruecknahme<Stand>) {
            kannZurueck = verlauf.kannZurueck
            kannVor = verlauf.kannVor
            naechsterName = verlauf.naechsterName
            wiederholungsName = verlauf.wiederholungsName
        }
    }

    /// Welcher Verlauf gerade gilt — der eines Blatts mit eigenem Verlauf,
    /// solange es offen ist (Sitzplan, Lernende).
    private var geltenderVerlauf: Verlaufslage? {
        if sitzplanblattOffen { return Verlaufslage(sitzplanverlauf) }
        if lernendenblattOffen { return Verlaufslage(lernendenverlauf) }
        return nil
    }

    /// **Ein Blatt vor dem Schauplatz (E112, E118).** Das Vorhaben-Blatt
    /// puffert seinen Entwurf; ⌘Z änderte derweil die Planung dahinter, und
    /// „Übernehmen“ schrieb den Entwurf über den zurückgelegten Stand. Solange
    /// ein Blatt offen ist, **ruht** der Hauptverlauf darum — er wird nicht
    /// geleert, er wartet, bis das Blatt zu ist. Ausgenommen der
    /// Sitzplan-Editor: Er führt seinen eigenen Verlauf (E82), und solange das
    /// Blatt ihn führt, gilt der. Das Blatt „Lernende“ führt ebenfalls seinen
    /// eigenen; es zählt hier als Blatt, `geltenderVerlauf` geht vor. Die Seite
    /// „Stundenplan“ in ⌘K nimmt ihre eigenen Schritte aus (`verlaufRuht`). Dieselbe
    /// Regel, nach der `dialogOffen` die Kurzbefehle sperrt; ein Textfeld mit
    /// Schreibmarke behält seine Rücknahme (E87, entschieden in `Befehle`).
    ///
    /// Ein Dialog des Systems als Bogen am Hauptfenster zählt ebenso (seit 2.9.8, E2043, Z-BP7C-01): Am Druckdialog
    /// nahm „Widerrufen“ sonst einen Schritt der Planung dahinter zurück, sobald dort kein Textfeld die Eingabe hatte
    /// (am Fenster gemessen am 12.12.2026). Der Zähler ist nicht beobachtet, das Menü liest beim Griff, und seinen
    /// Titel führt der Anwendungsdelegat vor und nach dem Bogen nach.
    var blattVorDemSchauplatz: Bool {
        vorhabenDialog != nil || (offenerDialog != nil && offenerDialog != .sitzplan) || Dialogort.systemboegen > 0
    }

    /// Ruht der Verlauf der Planung vor diesem Schritt? Hinter einem Blatt immer, außer auf der Seite „Stundenplan“ vor einem
    /// Schritt am Stundenplan (E2302).
    private func verlaufRuht(vor name: String?) -> Bool {
        blattVorDemSchauplatz && !(stundenplanVorn && name.map(Schrittname.stundenplan.contains) == true)
    }

    /// Ein Schritt, der nur Beiwerk trägt — die Planung bleibt, wie sie ist (S6).
    func nurBeiwerkAnmelden(_ name: String, beiwerk: Ruecknahme<Planung>.Beiwerk) {
        guard let stand = planung else { return }
        verlauf.anmelden(name, stand: stand, beiwerk: beiwerk)
    }

    var kannWiderrufen: Bool {
        !systembogenAmBlatt && (geltenderVerlauf?.kannZurueck ?? (!verlaufRuht(vor: verlauf.naechsterName) && verlauf.kannZurueck))
    }
    var kannWiederholen: Bool {
        !systembogenAmBlatt && (geltenderVerlauf?.kannVor ?? (!verlaufRuht(vor: verlauf.wiederholungsName) && verlauf.kannVor))
    }

    /// Ein Bogen auf dem Blatt „Lernende“: ⌘Z und ⇧⌘Z tönen nur (G2-07, E776) — das Menü nennt dann keinen Schritt,
    /// nach derselben Regel wie ein Blatt vor dem Schauplatz (E841).
    var bogenAufDemBlatt: Bool { lernendenblattOffen && lernendenblattGriff?.bogenOffen() == true }

    /// Ein Dialog des Systems als Bogen am Sitzplan-Editor (seit 2.9.8, R104-W1a-02, E2064) oder am Blatt „Lernende“
    /// (Z-N1-06, E2089): Dahinter ruht der Verlauf des Blatts, und das Menü nennt keinen Schritt, wie am Hauptfenster
    /// (E2043). Hat ein Öffnen- oder
    /// Sichern-Dialog die Eingabe, geht der Befehl ohnehin an sein Namensfeld (`Befehle.widerrufen()`, E2033). Am
    /// Druckdialog nahm „Widerrufen“ bis dahin einen Schritt des Blatts zurück (an beiden Blättern am Fenster gemessen am
    /// 13.12.2026). Der Zähler ist nicht beobachtet: Der Befehl liest beim Griff, und der Titel wird nachgeführt, sobald
    /// ein Menü aufgeht (`Hauptansicht`, E841).
    var systembogenAmBlatt: Bool { (sitzplanblattOffen || lernendenblattOffen) && Dialogort.blattbogenHaengt }

    /// „Widerrufen: Vorhaben löschen“ — der Name des Schrittes steht im Menü.
    var widerrufenTitel: String {
        let name = bogenAufDemBlatt || systembogenAmBlatt ? nil
            : geltenderVerlauf?.naechsterName ?? (verlaufRuht(vor: verlauf.naechsterName) ? nil : verlauf.naechsterName)
        return name.map { "Widerrufen: \($0)" } ?? "Widerrufen"
    }

    var wiederholenTitel: String {
        let name = bogenAufDemBlatt || systembogenAmBlatt ? nil
            : geltenderVerlauf?.wiederholungsName ?? (verlaufRuht(vor: verlauf.wiederholungsName) ? nil : verlauf.wiederholungsName)
        return name.map { "Wiederholen: \($0)" } ?? "Wiederholen"
    }

    func widerrufen() {
        guard !frageSperrtBefehl() else { return }
        offeneEingabenVerwerfen()
        if sitzplanblattOffen {
            guard !systembogenAmBlatt else { return }  // hinter dem Bogen ruht der Verlauf (E2064)
            let titel = widerrufenTitel  // vorher gelesen: Danach nennt das Menü schon den nächsten Schritt
            guard let schritt = sitzplanverlauf.zuruecknehmen() else { return }
            sitzplanEntwurfSetzen?(schritt.vorher)
            sitzplanschrittAnsagen(titel)
            return
        }
        if lernendenblattOffen {
            guard !systembogenAmBlatt else { return }  // hinter einem Dialog des Systems ruht der Verlauf (E2089)
            // Ein Bogen auf dem Blatt zeigt eine Kopie des Entwurfs — ⌘Z darunter liefe ihm davon (G2-07, E776, am Lauf
            // gemessen: ohne Schreibmarke im Bogen erreicht ⌘Z das Blatt). Abgewiesen, mit Ton; der Verlauf bleibt.
            guard lernendenblattGriff?.bogenOffen() != true else { systemton(); return }
            guard let naechster = lernendenverlauf.zurueck.last else { return }
            if namenVorDemSchritt(naechster.vorher, dann: { [weak self] in self?.widerrufen() }) { return }
            guard let schritt = lernendenverlauf.zuruecknehmen() else { return }
            lernendenEntwurfSetzen?(schritt.vorher)
            return
        }
        guard !verlaufRuht(vor: verlauf.naechsterName) else { return }
        guard let naechster = verlauf.zurueck.last, beiwerkGeht(naechster, .zurueck) else { return }
        guard let schritt = verlauf.zuruecknehmen() else { return }
        zuruecklegen(schritt.vorher, gegenueber: schritt.nachher, schritt.beiwerk) { $0.zurueck() }
    }

    func wiederholen() {
        guard !frageSperrtBefehl() else { return }
        offeneEingabenVerwerfen()
        if sitzplanblattOffen {
            guard !systembogenAmBlatt else { return }  // wie „Widerrufen“ (E2064)
            let titel = wiederholenTitel
            guard let schritt = sitzplanverlauf.wiederholen() else { return }
            sitzplanEntwurfSetzen?(schritt.nachher)
            sitzplanschrittAnsagen(titel)
            return
        }
        if lernendenblattOffen {
            guard !systembogenAmBlatt else { return }  // wie „Widerrufen“ (E2089)
            guard lernendenblattGriff?.bogenOffen() != true else { systemton(); return }  // wie ⌘Z (G2-07, E776)
            guard let naechster = lernendenverlauf.vor.last else { return }
            if namenVorDemSchritt(naechster.nachher, dann: { [weak self] in self?.wiederholen() }) { return }
            guard let schritt = lernendenverlauf.wiederholen() else { return }
            lernendenEntwurfSetzen?(schritt.nachher)
            return
        }
        guard !verlaufRuht(vor: verlauf.wiederholungsName) else { return }
        guard let naechster = verlauf.vor.last, beiwerkGeht(naechster, .vor) else { return }
        guard let schritt = verlauf.wiederholen() else { return }
        zuruecklegen(schritt.nachher, gegenueber: schritt.vorher, schritt.beiwerk) { $0.vor() }
    }

    /// Erst die Planung, dann das Beiwerk: Ein Sitzplan gehört zu einer Klasse, die es wieder geben muss. Umgekehrt nur, wo das
    /// Beiwerk es verlangt (`ausrichten`, G110-22). `gegenueber` ist die andere Aufnahme des Schritts: Was der Schritt am Haken
    /// eines Termins nicht geändert hat, legt er auch nicht zurück.
    private func zuruecklegen(_ aufnahme: Planung, gegenueber: Planung, _ beiwerk: Ruecknahme<Planung>.Beiwerk?,
                              _ griff: (Ruecknahme<Planung>.Beiwerk) -> Void) {
        fehlendePersonen = [:]
        let vorher = planung
        let stand = Terminabgleich.mitStehendemHaken(aufnahme, gegenueber: gegenueber, jetzt: planung)
        if let beiwerk, let ausrichten = beiwerk.ausrichten {
            griff(beiwerk)
            zurueckAuf(ausrichten(stand))
        } else {
            zurueckAuf(stand)
            if let beiwerk { griff(beiwerk) }
        }
        nachfuehrgrund = nil
        ruecknahmeMelden(ziel: aufnahme, gegenueber: gegenueber, vorher: vorher)
    }

    /// Nähme ein Schritt im Blatt die gewählte Gruppe, ginge eine getippte, nicht
    /// eingetragene Namensliste mit — erst die Frage (E303, offener Punkt 1).
    /// `true`, wenn sie steht; auf „Verwerfen“ folgt der Schritt verzögert.
    private func namenVorDemSchritt(_ ziel: Lernendenbestand, dann: @escaping @MainActor () -> Void) -> Bool {
        guard let griff = lernendenblattGriff, griff.namenOffen(), !griff.gruppeBleibt(ziel) else { return false }
        fragen("Die eingegebenen Namen verwerfen?", bestaetigung: "Verwerfen", gefahr: true, ort: .lernende,
               ablehnung: "Weiter bearbeiten", nachDemSchliessen: true) { [weak self] in
            griff.namenVerwerfen()
            // Steht inzwischen eine andere Frage, gilt sie — nichts überschreibt sie (Z14b-11). Ist das Blatt
            // bis dahin zu, entfällt der Schritt: Er gehörte zu seinem Verlauf, nicht zu dem der Planung (Z-AU4a-01).
            self?.nachDerAntwort { [weak self] in
                guard self?.lernendenblattOffen == true else { return }
                dann()
            }
        }
        return true
    }

    /// Eine Planung in die Sitzung, ohne den Schauplatz zu wechseln — für einen
    /// Übergang, der noch scheitern kann; scheitert er, bleibt der Verlauf (W2-09).
    func planungVorlaeufigSetzen(_ neu: Planung?) {
        aufEigenemWeg { planung = neu }
    }

    /// Der Schauplatz ist gewechselt: Der Verlauf davor gehört zu etwas anderem (E82, E236) — und mit ihm die Ablage der
    /// Termine, die dem Widerrufen dient (E293) und neue Termine aus Dialog und Kopie nur bis zum Nachführen im selben
    /// Handgriff trägt. Sonst blieben Termine gelöschter Vorhaben samt Rückläufen bis zum
    /// Beenden im Arbeitsspeicher (F-03). Ein Weg für jeden Wechsel: die Zuweisung ohne eigenen Weg im `didSet` und der
    /// Schuljahreswechsel, der vorläufig auf dem eigenen Weg setzt (Z-BK4c-01).
    func schauplatzGewechselt() {
        verlauf.leeren()
        sitzungsmarke &+= 1
        terminablage.removeAll()
    }

    /// Ein Schritt, dessen Beiwerk gerade nicht mitkommt, wird nicht genommen —
    /// er bleibt stehen, und der Grund wird gesagt. Sonst käme die Klasse
    /// zurück und ihr Sitzplan nicht.
    private func beiwerkGeht(_ schritt: Ruecknahme<Planung>.Schritt,
                             _ richtung: Ruecknahme<Planung>.Beiwerk.Richtung) -> Bool {
        guard let grund = schritt.beiwerk?.moeglich(richtung) else { return true }
        melden(grund.satzanfang.nachVorgangAlsSatz("„\(schritt.name)“ lässt sich gerade nicht \(richtung == .vor ? "wiederholen" : "zurücknehmen")"), .warnung)
        return false
    }

    /// Was in einem Feld steht und noch nicht geschrieben ist, gehört zu dem
    /// Stand **vor** der Rücknahme. Ließe man es landen, schriebe es die
    /// Rücknahme zurück — und räumte dabei den Weg nach vorn, weil jede neue
    /// Anmeldung ihn leert. Am gebauten Paket gemessen: ⇧⌘Z stellte nichts mehr
    /// her, weil der Titel aus der Fensterleiste 400 ms später nachkam (S7-R3).
    private func offeneEingabenVerwerfen() {
        Entpreller.allesAbbrechen()
        titelentwurf = nil
    }

    /// Eine Rücknahme ist eine gewöhnliche Änderung — sie geht durch `sichern()`
    /// und damit durch Formwächter und Übergangssperre. Ruht das Schreiben,
    /// sagt das die vorhandene Störung — einen Sonderweg gibt es dafür nicht.
    ///
    /// Zurückgelegt wird der Inhalt, nicht die Autorität (N58-01, E109, E120):
    /// Was die Rücknahme an Haken oder Kommentar ändert, trägt danach einen
    /// frischen Statusstempel, und was gleich bleibt, behält den jüngeren, den
    /// es hat — sonst gewänne ein liegengebliebener iPad-Stand gegen das
    /// Widerrufen, auch noch nach einem zweiten (`Statusabgleich.nachRuecknahme`).
    private func zurueckAuf(_ stand: Planung) {
        var neu = stand
        if let bisher = planung {
            Statusabgleich.nachRuecknahme(&neu, gegen: bisher, jetzt: Zeitrechnung.jetztAlsZeitstempel())
        }
        aufEigenemWeg { planung = neu }
        sichern()
    }

    // ── Sichern ───────────────────────────────────────────────────────────
    // Geschrieben wird im Sicherungsdienst; hier bekommt die Planung ihren Stempel.

    /// Der Stempel des Exports (F-06): Buchführung wie in `sichern()`, auf dem eigenen Weg — der Verlauf zum Widerrufen
    /// bleibt stehen, und die Sitzung bleibt dieselbe. Liefert die gestempelte Planung, ohne Planung `nil`.
    func exportStempeln() -> Planung? {
        guard planung != nil else { return nil }
        aufEigenemWeg { planung?.geaendert = Zeitrechnung.jetztAlsZeitstempel() }
        return planung
    }

    /// Nach jeder Änderung aufzurufen; schreibt entprellt — sofort nur, wenn ein
    /// Termin mit seinem Vorhaben ging, zurückkam oder neu entstand oder ⌘Z/⇧⌘Z
    /// seine Personen zurücklegte (`terminfolgeSofort`).
    func sichern() {
        guard planung != nil else { return }
        // Der Stempel ist Buchführung, kein Wechsel des Schauplatzes: Er darf
        // den Verlauf nicht leeren — sonst löschte sich jede Änderung ihren
        // eigenen Schritt (am Lauf gesehen).
        aufEigenemWeg { planung?.geaendert = Zeitrechnung.jetztAlsZeitstempel() }
        sicherung.sichern()
        // Erst nach Stempel und Anmeldung: Ohne die Anmeldung beim Zähler hielte
        // der Dienst die Planung bei gleichem Stempel für gesichert und schriebe
        // nichts (E900, Z-AY9a-01). Die Jahresdatei steht schon auf der Platte —
        // die Planung sofort dazu (H1-01, E896 a); der eben gestellte Auftrag fällt weg.
        if terminfolgeSofort {
            terminfolgeSofort = false
            jetztSichern()
        }
    }

    /// Ohne Entprellung — beim Wegschalten, beim Beenden, wenn die Herkunft der
    /// Planung noch nicht auf der Platte steht (A4), nach „Übernehmen“ im
    /// Blatt „Lernende“ (B109) und wenn ein Termin mit seinem Vorhaben geht,
    /// zurückkommt oder neu entsteht oder ⌘Z/⇧⌘Z seine Personen zurücklegt
    /// (`sichern()`, H1-01, G110-22), durchgängig gleichlaufend.
    func jetztSichern() {
        sicherung.jetztSichern()
        // Auch ein Sitzplan, den die Platte noch nicht trägt (B10) — und die Lernendendaten.
        sitzplaene.nachholen()
        lernende.nachholen()
    }
}

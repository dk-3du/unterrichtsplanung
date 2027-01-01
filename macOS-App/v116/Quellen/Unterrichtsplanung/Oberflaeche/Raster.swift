// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Eigener Typ, damit das Raster fallengelassenen Text nicht mit einem
    /// Vorhaben verwechselt.
    static let vorhabenverweis = UTType(exportedAs: "org.3ducation.unterrichtsplanung.vorhaben")
}

/// Was beim Ziehen mitgereicht wird: eine oder mehrere Kachelkennungen.
struct Vorhabenverweis: Codable, Transferable {
    var ids: [String]

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .vorhabenverweis)
    }
}

/// Das Wochenraster: Ecke, Wochenkopfzeile, Klassenspalte, Rollbereich.
///
/// Beide Köpfe liegen **außerhalb** des Rollbereichs und werden nur verschoben.
/// Die Zeilenhöhen stehen vorab fest (`Zellenmass`) — erst dadurch dürfen die
/// Spalten nachladen.
struct Raster: View {
    @Environment(Planungsspeicher.self) private var speicher

    var body: some View {
        if let planung = speicher.planung {
            inhalt(planung)
        }
    }

    @ViewBuilder
    private func inhalt(_ planung: Planung) -> some View {
        let breite = CGFloat(speicher.spaltenbreite)
        let daten = Rasterdaten.bereitstellen(planung, stand: speicher.planungsstand,
                                              breite: breite)
        Rasteransicht(speicher: speicher, daten: daten, planung: planung,
                      sprung: speicher.sprung)
    }
}

// ── Kopfzeile ─────────────────────────────────────────────────────────────

struct Wochenkopfzeile: View {
    let stand: Wochenstand
    let breite: CGFloat
    /// `laufendeWoche` baut die ganze Wochenliste auf — deshalb einmal von
    /// außen bestimmt statt je Spalte.
    let vonHand: Set<Tag>
    let laufende: Int?

    var body: some View {
        // Kein nachladender Stapel: Beim Rollen ändert sich nur die Verschiebung.
        HStack(spacing: 0) {
            ForEach(stand.wochen) { woche in
                Wochenkopf(woche: woche,
                           lage: stand.lage(woche),
                           schulwoche: stand.schulwoche(woche),
                           vonHand: vonHand.contains(woche.montag),
                           laufend: laufende == woche.nummer)
                    .frame(width: breite)
            }
        }
        .frame(width: breite * CGFloat(stand.wochen.count),
               height: Masse.wochenkopfHoehe, alignment: .topLeading)
    }
}

struct Wochenkopf: View {
    let woche: Woche
    let lage: Wochenlage
    let schulwoche: Int?
    let vonHand: Bool
    let laufend: Bool

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(woche.beschriftung(schulwoche: schulwoche))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(lage.frei ? .secondary : .primary)
                        .lineLimit(1)
                    if laufend {
                        Text("Heute")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(woche.spanne)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if lage.frei || lage.teilweise {
                    Text(lage.teilweise ? "\(lage.name) (\(lage.tage) von 5 Tagen)" : lage.name)
                        .font(.caption2)
                        .foregroundStyle(lage.teilweise ? Color.orange : Color.secondary)
                        .lineLimit(1)
                        .help(lage.teilweise
                              ? Wochenkopf.ausfallhilfe(name: lage.name, tage: lage.tage)
                              : lage.name)
                }
            }
            Spacer(minLength: 0)

            if lage.frei, !vonHand {
                Image(systemName: Zeichen.ferien)
                    .foregroundStyle(Color.accentColor)
                    .help("\(lage.name) — unterrichtsfrei laut Ferienzeitraum (⌘E)")
                    .accessibilityLabel("Woche \(woche.kw): \(lage.name), unterrichtsfrei")
            } else {
                Einblendknopf(sichtbar: ueberfahren || vonHand, handlung: {
                    // Hinter einem offenen Blatt nichts tun: Eine Bedienungshilfe käme vielleicht hierher, die Maus nicht.
                    if !speicher.dialogOffen { speicher.wocheFreiSchalten(woche) }
                }) {
                    Image(systemName: Zeichen.ferien)
                        .foregroundStyle(vonHand ? Color.accentColor : Color.secondary)
                }
                .help(vonHand ? "Wieder als Unterrichtswoche führen"
                              : "Als unterrichtsfrei kennzeichnen")
                .accessibilityLabel(vonHand
                                    ? "Woche \(woche.kw) wieder als Unterrichtswoche führen"
                                    : "Woche \(woche.kw) als unterrichtsfrei kennzeichnen")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            if laufend { Color.accentColor.frame(height: 2) }
        }
        .trennlinie(.trailing)
        .onHover { ueberfahren = $0 }
        .animation(.easeOut(duration: 0.15), value: ueberfahren)
    }
}

extension Wochenkopf {
    /// Die Hilfe einer angeschnittenen Woche (W3-1, v103): „1 von 5 Unterrichtstagen fällt aus“.
    nonisolated static func ausfallhilfe(name: String, tage: Int) -> String {
        "\(name) — \(tage) von 5 Unterrichtstagen \(tage == 1 ? "fällt" : "fallen") aus"
    }
}

struct Ecke: View {
    let wochen: Int

    /// „1 Woche“, „52 Wochen“ (W6-4, v103; der Zwilling in der Web App: W5a-7).
    nonisolated static func wochentext(_ wochen: Int) -> String { "\(wochen) \(wochen == 1 ? "Woche" : "Wochen")" }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Klasse/Kurs").font(.subheadline.weight(.semibold))
            Text(Ecke.wochentext(wochen)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .trennlinie(.trailing)
    }
}

/// Ein Klick öffnet die Datei; alles Weitere steht im Rechtsklickmenü — auch
/// eine andere Datei wählen, wie in ⌘K (E34).
private struct Kursdateiverweis: View {
    let klasse: Klasse
    let art: Kursdateiart

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    private var pfad: String { klasse.pfad(art) }
    private var voll: String { speicher.vollerPfad(pfad) }

    var body: some View {
        Button { speicher.dateiOeffnen(pfad) } label: {
            Verweiszeile(symbol: art.symbolGesetzt, text: Pfade.angezeigt(Pfade.dateiName(pfad)),
                         ueberfahren: ueberfahren)
        }
        .buttonStyle(.plain)
        .onHover { ueberfahren = $0 }
        .help(art.oeffnenHilfe(voll))
        .accessibilityLabel(art.oeffnenBedienung(klasse.name))
        .contextMenu {
            Button("Öffnen") { speicher.dateiOeffnen(pfad) }
            Button("Im Finder zeigen") { speicher.imFinderZeigen(pfad) }
            Button("Vollständigen Pfad kopieren") { speicher.pfadKopieren(pfad) }
            Divider()
            Button("Andere Datei wählen …") {
                speicher.kursdateiWaehlen(klasse: klasse.id, art: art)
            }
            Button("Verweis entfernen", role: .destructive) {
                speicher.kursdateiSetzen(klasse: klasse.id, art: art, pfad: nil)
            }
        }
    }
}

/// Die Verwaltungszeile mit gebundener Lerngruppe (E256): Name, Zahl der
/// Lernenden, offene Anliegen; ein Klick öffnet sie im Blatt „Lernende“.
struct Lerngruppenverweis: View {
    let klasse: Klasse
    let gruppe: Lerngruppe

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    var body: some View {
        let verzeichnis = speicher.lernende.verzeichnis
        let zahl = verzeichnis?.mitgliederzahl(gruppe.id) ?? 0
        let offen = verzeichnis?.offeneAnliegenzahl(der: gruppe.id) ?? 0
        let text = "\(gruppe.name) · \(zahl)" + (offen > 0 ? " · \(offen) offen" : "")
        Button { speicher.lernendenBlattOeffnen(gruppe: gruppe.id) } label: {
            Verweiszeile(symbol: Zeichen.lerngruppe, text: text, ueberfahren: ueberfahren)
        }
        .buttonStyle(.plain)
        .onHover { ueberfahren = $0 }
        .help(Lerngruppenverweis.hilfe(beschriftung: gruppe.beschriftung, zahl: zahl, offen: offen))
        .accessibilityLabel(Lerngruppenverweis.bedienname(gruppe: gruppe.name, klasse: klasse.name,
                                                             zahl: zahl, offen: offen))
        .contextMenu {
            Button("Lernende …") { speicher.lernendenBlattOeffnen(gruppe: gruppe.id) }
            Divider()
            Button("Bindung lösen") {
                if let grund = speicher.lerngruppeLoesen(klasse.id, gruppe: gruppe.id) { speicher.melden(grund, .warnung) }
            }
        }
    }
}

extension Lerngruppenverweis {
    /// Die Hilfe am Verweis (W3-2, v103): „öffnen“ vorn wie in der Bedienhilfe; „1 Person“, „1 offenes Anliegen“.
    nonisolated static func hilfe(beschriftung: String, zahl: Int, offen: Int) -> String {
        "Lerngruppe „\(beschriftung)“ öffnen: \(personen(zahl)), \(offen) \(offen == 1 ? "offenes" : "offene") Anliegen"
    }

    /// Der Name für VoiceOver (W3-2, v103): „1 Person“ bei 1; „1 offenes Anliegen“, „2 offene Anliegen“ (W3-14).
    nonisolated static func bedienname(gruppe: String, klasse: String, zahl: Int, offen: Int) -> String {
        "Lerngruppe \(gruppe) von \(klasse) öffnen, \(personen(zahl)), \(offen) \(offen == 1 ? "offenes Anliegen" : "offene Anliegen")"
    }

    private nonisolated static func personen(_ zahl: Int) -> String { zahl == 1 ? "1 Person" : "\(zahl) Lernende" }
}

/// Die gesetzte Zeile: Symbol und Text auf leiser Fläche, beim Überfahren
/// Akzent — so hoch wie das Angebot, damit `Zellenmass.kopfhoehe` für beide
/// gilt.
private struct Verweiszeile: View {
    let symbol: String
    let text: String
    let ueberfahren: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.caption2)
            Text(text)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(.caption)
        .foregroundStyle(ueberfahren ? Color.accentColor : Color.secondary)
        .padding(.horizontal, 5)
        .frame(height: Zellenmass.hoeheVerwaltungszeile)
        .background(ueberfahren ? Systemfarben.verweiszeileAktiv : Systemfarben.verweiszeile,
                    in: .rect(cornerRadius: 5))
    }
}

/// Was fehlt, steht als Angebot da — in leiser Schrift, beim Überfahren
/// Akzent (E34 (a)).
private struct Angebotszeile: View {
    let text: String
    let ueberfahren: Bool

    var body: some View {
        Text(text)
            .font(.caption)
            .lineLimit(1)
            .foregroundStyle(ueberfahren ? Color.accentColor : Color(nsColor: .tertiaryLabelColor))
            .padding(.horizontal, 5)
            .frame(height: Zellenmass.hoeheVerwaltungszeile)
    }
}

/// Was eine Sonderzeile nicht kann (E161): dieselbe Zeile wie das Angebot,
/// abgeblendet und ohne Klick — die Höhe bleibt, das Raster springt nicht.
private struct Gesperrtezeile: View {
    let text: String
    let klasse: Klasse
    let was: String
    /// `was` mit dem Artikel des Worts verneint — „keine Verwaltungsdatei“, „kein Sitzplan“.
    let verneint: String

    var body: some View {
        Text(text)
            .font(.caption)
            .lineLimit(1)
            .foregroundStyle(Color(nsColor: .quaternaryLabelColor))
            .padding(.horizontal, 5)
            .frame(height: Zellenmass.hoeheVerwaltungszeile)
            .help(Klassenkopf.gesperrtHilfe(zeile: klasse.name, verneint: verneint))
            .accessibilityLabel("\(was) für \(klasse.name) nicht vorgesehen")
    }
}

/// Trägt eine Unterrichtszeile mehrere Lerngruppen — etwa „9a“ und „9b“ an einem Kurs —, steht statt der Lerngruppe das
/// Angebot der einen, die der Sitzplan braucht (E673, E680): „Nur „6a““ behält eine gleichnamige an der Zeile, „+ „6a““
/// verknüpft eine gleichnamige, sonst legt „+ Lerngruppe“ eine eigene an, benannt wie die Klasse/der Kurs. Danach öffnet das
/// Blatt „Lernende“ auf ihr; an dieser Zeile ersetzt sie die übrigen (E676).
private struct Lerngruppenangebot: View {
    let klasse: Klasse
    let gruppen: [Lerngruppe]

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    var body: some View {
        let angebot = speicher.lerngruppenangebot(fuerZeile: klasse.id)
        let text = Planungsspeicher.kurszellentext(angebot, klasse: klasse.name, gruppen: gruppen)
        Button {
            // Das Angebot zur Zeit des Klicks — der Hinweis nennt, wen die Zeile verliert (E700).
            let angebotBeimKlick = speicher.lerngruppenangebot(fuerZeile: klasse.id)
            let vorher = speicher.lerngruppen(fuerZeile: klasse.id)
            let (grund, id) = speicher.lerngruppeFuerZeileAnlegen(klasse.id)
            if let grund {
                speicher.melden(grund, .warnung)
            } else if let id {
                speicher.lernendenBlattOeffnen(gruppe: id)
                let zeile = Lernendenblatt.zeilentitel(speicher.planung)[Zeilenbindung(planung: speicher.planung?.erstellt ?? "",
                                                                                       klasseId: klasse.id)] ?? klasse.name
                if let hinweis = Planungsspeicher.kurszellenhinweis(angebotBeimKlick, gruppen: vorher, zeile: zeile) {
                    speicher.melden(hinweis, .hinweis)
                }
            }
        } label: {
            Angebotszeile(text: text.knopf, ueberfahren: ueberfahren)
        }
        .buttonStyle(.plain)
        .onHover { ueberfahren = $0 }
        .help(text.hilfe)
        .accessibilityLabel(text.bedienung)
    }
}

/// Mehrere Lerngruppen an Klassenleitung oder „Weiteres“ (E670): Der Klick öffnet die erste im Blatt „Lernende“, das
/// Kontextmenü je Lerngruppe „Lernende …“ und „Bindung lösen“ wie ⌘K — ohne Sitzplan braucht die Zeile keine eigene.
private struct Lerngruppenauswahl: View {
    let klasse: Klasse
    let gruppen: [Lerngruppe]

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    var body: some View {
        let namen = gruppen.map(\.name).joined(separator: ", ")
        Button { speicher.lernendenBlattOeffnen(gruppe: gruppen.first?.id) } label: {
            Verweiszeile(symbol: Zeichen.lerngruppe, text: namen, ueberfahren: ueberfahren)
        }
        .buttonStyle(.plain)
        .onHover { ueberfahren = $0 }
        .help("Lerngruppen " + gruppen.map { "„\($0.name)“" }.joined(separator: ", ")
              + ". Ein Klick öffnet „\(gruppen.first?.name ?? "")“, ein Rechtsklick zeigt jede einzeln, auch mit „Bindung lösen“.")
        .accessibilityLabel("Lerngruppen \(namen) von \(klasse.name). Ein Klick öffnet \(gruppen.first?.name ?? ""), das Kontextmenü auch die übrigen")
        .contextMenu {
            ForEach(gruppen) { g in
                Menu("„\(g.name)“") {
                    Button("Lernende …") { speicher.lernendenBlattOeffnen(gruppe: g.id) }
                    Button("Bindung lösen") {
                        if let grund = speicher.lerngruppeLoesen(klasse.id, gruppe: g.id) { speicher.melden(grund, .warnung) }
                    }
                }
            }
        }
    }
}

/// Eine Dateizeile der Kurszelle: was die Zeile nicht kann, abgeblendet (E161); gesetzt der Verweis, sonst das Angebot.
private struct Kursdateizeile: View {
    let klasse: Klasse
    let art: Kursdateiart

    var body: some View {
        if !klasse.erlaubt(art) {
            Gesperrtezeile(text: art.angebot, klasse: klasse, was: art.dateibeschriftung, verneint: art.verneint)
        } else if klasse.hat(art) {
            Kursdateiverweis(klasse: klasse, art: art)
        } else {
            Kursdateiangebot(klasse: klasse, art: art)
        }
    }
}

/// „+ Verwaltungsdatei“, „+ Curriculum“, „+ Leistungsdokumentation“: Ein Klick öffnet den Wähler — der
/// Weg, den sonst nur ⌘K bot (E34, E35 (b), E662).
private struct Kursdateiangebot: View {
    let klasse: Klasse
    let art: Kursdateiart

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    var body: some View {
        Button { speicher.kursdateiWaehlen(klasse: klasse.id, art: art) } label: {
            Angebotszeile(text: art.angebot, ueberfahren: ueberfahren)
        }
        .buttonStyle(.plain)
        .onHover { ueberfahren = $0 }
        .help(art.waehlenHilfe(klasse.name))
        .accessibilityLabel(art.waehlenHilfe(klasse.name))
    }
}

/// Die dritte Zeile: der Sitzplan der Klasse. Gesetzt öffnet ein Klick den
/// Editor, das Rechtsklickmenü sichert das PDF oder entfernt den Plan — mit
/// Rückfrage; ohne Plan das Angebot „+ Sitzplan“ (E34, E36). Gesperrte
/// Sitzpläne nennt der Speicher beim Klick.
private struct Sitzplanverweis: View {
    let klasse: Klasse

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    private var plan: Sitzplan? { speicher.sitzplan(fuer: klasse.id) }

    var body: some View {
        if let plan {
            let plaetze = "\(plan.tische.count) " + (plan.tische.count == 1 ? "Platz" : "Plätze")
            Button { speicher.sitzplanOeffnen(klasse: klasse.id) } label: {
                Verweiszeile(symbol: Zeichen.sitzplanGesetzt, text: "Sitzplan",
                             ueberfahren: ueberfahren)
            }
            .buttonStyle(.plain)
            .onHover { ueberfahren = $0 }
            .help("Sitzplan bearbeiten: " + plaetze)
            .accessibilityLabel("Sitzplan von \(klasse.name) bearbeiten, " + plaetze)
            .contextMenu {
                Button("Bearbeiten …") { speicher.sitzplanOeffnen(klasse: klasse.id) }
                Button(Sitzplandruck.pdfKnopf) {
                    Sitzplandruck.alsPDFSichern(plan, klasse: klasse, speicher: speicher)
                }
                Divider()
                Button("Sitzplan entfernen", role: .destructive) {
                    speicher.sitzplanEntfernen(klasse: klasse.id, ort: .hauptansicht)
                }
            }
        } else {
            Button { speicher.sitzplanOeffnen(klasse: klasse.id) } label: {
                Angebotszeile(text: "+ Sitzplan", ueberfahren: ueberfahren)
            }
            .buttonStyle(.plain)
            .onHover { ueberfahren = $0 }
            .help(speicher.sitzplaene.sperrhinweis
                  ?? ("Sitzplan für \(klasse.name) anlegen"
                      + (speicher.verschluesselt ? ""
                         : ". Die Verschlüsselung ist ausgeschaltet; der Editor zeigt, wie sie sich einschalten lässt (⌘,).")))
            .accessibilityLabel("Sitzplan für \(klasse.name) anlegen")
        }
    }
}

struct Klassenkopf: View {
    let klasse: Klasse
    /// Über der ersten Sonderzeile die kräftigere Linie (E158).
    var sonderzeilenBeginn = false

    /// Der Sitzplan verneint — wie `Kursdateiart.verneint` für die Dateien; ohne Akteur, weil auch ⌘K ihn rein liest.
    nonisolated static let keinSitzplan = "kein Sitzplan"

    /// Die Hilfe an einer gesperrten Zeile (E161), mit dem Artikel des Worts: „keine Verwaltungsdatei“, aber
    /// „kein Sitzplan“ — bis v85 stand überall „kein“.
    nonisolated static func gesperrtHilfe(zeile: String, verneint: String) -> String {
        Kursdateiart.nichtVorgesehen(an: zeile, verneint: verneint)
    }

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    var body: some View {
        let ton = Farbwelt.ton(klasse.farbe)
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(klasse.name.isEmpty ? "Ohne Bezeichnung" : klasse.name)
                    .font(.headline)
                if !klasse.fach.isEmpty {
                    Text(klasse.fach).font(.subheadline).foregroundStyle(.secondary)
                }
                if !klasse.notiz.isEmpty {
                    Text(klasse.notiz).font(.caption).foregroundStyle(.tertiary)
                }
                // Vier Zeilen, immer — gesetzt, als Angebot oder, was die
                // Sonderzeile nicht kann, abgeblendet ohne Klick (E34, E161);
                // `Zellenmass.kopfhoehe` zählt dieselben. Verwaltungsdatei und
                // Curriculum über dem Sitzplan, die Leistungsdokumentation darunter (E662).
                ForEach(Kursdateiart.ueberDemSitzplan) { art in
                    let gruppen = art == .verwaltung ? speicher.lerngruppen(fuerZeile: klasse.id) : []
                    if gruppen.count == 1 {
                        // Gebunden zeigt die Zeile die Lerngruppe statt der Datei (E256);
                        // der Verweis auf die Datei bleibt in der Planung.
                        Lerngruppenverweis(klasse: klasse, gruppe: gruppen[0])
                    } else if gruppen.count > 1 && klasse.erlaubtSitzplan {
                        // Mehrere Lerngruppen an einer Unterrichtszeile (E670): das Angebot einer eigenen (E673) — der
                        // Sitzplan braucht eine (E674).
                        Lerngruppenangebot(klasse: klasse, gruppen: gruppen)
                    } else if gruppen.count > 1 {
                        // Klassenleitung und „Weiteres“ tragen oft mehrere und haben keinen Sitzplan: kein Ersetzen.
                        Lerngruppenauswahl(klasse: klasse, gruppen: gruppen)
                    } else {
                        Kursdateizeile(klasse: klasse, art: art)
                    }
                }
                if klasse.erlaubtSitzplan {
                    Sitzplanverweis(klasse: klasse)
                } else {
                    Gesperrtezeile(text: "+ Sitzplan", klasse: klasse, was: "Sitzplan",
                                   verneint: Klassenkopf.keinSitzplan)
                }
                // Die Leistungsdokumentation trägt jede Zeilenart (E662) — ohne die Weiche der Lerngruppe.
                ForEach(Kursdateiart.unterDemSitzplan) { art in
                    Kursdateizeile(klasse: klasse, art: art)
                }
            }
            Spacer(minLength: 0)
            Einblendknopf(sichtbar: ueberfahren, handlung: {
                if !speicher.dialogOffen { speicher.offenerDialog = .klassen }
            }) {
                Image(systemName: Zeichen.stift).foregroundStyle(.secondary)
            }
            .help("Klassen/Kurse und Fächer bearbeiten")
            .accessibilityLabel("Klasse/Kurs \(klasse.name) bearbeiten")
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Reihenfolge zählt: Aufeinanderfolgende `.background` stapeln nach
        // hinten. Die Tönung muss VOR der deckenden Fläche stehen, sonst
        // verdeckt diese sie vollständig.
        .background(Kursfarben.farbe(ton).opacity(0.12))
        // Deckend, damit beim Rollen nichts durchscheint.
        .background(Systemfarben.fensterflaeche)
        .overlay(alignment: .leading) { Kursfarben.farbe(ton).frame(width: 3) }
        .trennlinie(.trailing)
        .trennlinie(.bottom)
        .overlay(alignment: .top) {
            if sonderzeilenBeginn { Systemfarben.sonderzeilenlinie.frame(height: 2) }
        }
        .onHover { ueberfahren = $0 }
        .animation(.easeOut(duration: 0.15), value: ueberfahren)
    }
}

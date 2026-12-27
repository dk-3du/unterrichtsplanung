// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Was heute ansteht — die Stunden nach dem Stundenplan in der Folge ihres Beginns (3.0.0), darunter alles Weitere, mit einem
/// Haken je Vorhaben. Das Blatt erinnert nicht und sagt nicht, welche Stunde gerade läuft.
///
/// **Kein eigener Stand:** Die Liste kommt je Durchlauf aus
/// `speicher.tagesliste`, der Haken geht über `erledigtUmschalten(_:)` in
/// dieselbe Planung wie der an der Kachel.
struct HeuteDialog: View {
    @Environment(Planungsspeicher.self) private var speicher
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        let liste = speicher.tagesliste
        Dialograhmen(titel: "Heute",
                     // So breit wie das Blatt „Prüfungen“ (E1153, E1156: 744); höchstens 700 hoch (E1151).
                     unterzeile: Self.unterzeile(liste, schulwoche: schulwoche(liste)), breite: Formblatt.breite, hoehe: 700) {
            if liste.istLeer {
                leerbereich(liste)
            } else {
                ForEach(Self.abschnitte(liste), id: \.self) { kasten($0, liste) }
            }
        } fuss: {
            Spacer(minLength: 0)
            Button("Fertig") { schliessen() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    // ── Die Kästen ────────────────────────────────────────────────────────

    @ViewBuilder
    private func kasten(_ abschnitt: Abschnitt, _ liste: Tagesliste) -> some View {
        if let ueberschrift = abschnitt.ueberschrift {
            Section {
                zeilen(abschnitt, liste)
            } header: {
                Text(ueberschrift)
            }
        } else {
            Section { zeilen(abschnitt, liste) }
        }
    }

    /// Die Zeilen eines Kastens; seine Erläuterung gilt allen und steht als letzte (E1122).
    @ViewBuilder
    private func zeilen(_ abschnitt: Abschnitt, _ liste: Tagesliste) -> some View {
        switch abschnitt {
        case .stundenplan:
            ForEach(liste.stunden) { Tagesstundenzeile(stunde: $0) }
            Erlaeuterung("Vorhaben des Stundenplanes in chronologischer Reihenfolge, mit den Prüfungen für den "
                         + "\(liste.tag.deutsch).")
        case .weitere:
            ForEach(liste.amTag) { Tageszeile(posten: $0) }
            Erlaeuterung("Vorhaben und Prüfungen für den \(liste.tag.deutsch) ohne Einordnung im Stundenplan.")
        case .eingetragen:
            ForEach(liste.amTag) { Tageszeile(posten: $0) }
            Erlaeuterung("Vorhaben, die auf den \(liste.tag.deutsch) datiert sind, und "
                         + "Prüfungen, die heute geschrieben werden.")
        case .woche:
            ForEach(liste.inDerWoche) { Tageszeile(posten: $0) }
            Erlaeuterung("Diese Vorhaben stehen in der laufenden Woche, haben aber kein "
                         + "Datum. Vorhaben mit einem anderen Tag als heute stehen nicht "
                         + "hier, ebenso wenig Prüfungen, deren Termin auf einen anderen Tag "
                         + "der Woche fällt.")
        case .hinweis:
            Text("Der Haken ist derselbe wie an der Kachel im Raster und im Dialog des "
                 + "Vorhabens: Es gibt nur einen Stand, und alle drei zeigen ihn an. Ein "
                 + "Klick auf das Vorhaben zeigt es im Raster und schließt "
                 + "diese Liste.")
                .foregroundStyle(.secondary)
        }
    }

    // ── Kopf und Leerzustand ──────────────────────────────────────────────

    private func schulwoche(_ liste: Tagesliste) -> Int? {
        guard let woche = liste.woche else { return nil }
        return speicher.planung?.wochenstand().schulwoche(woche)
    }

    static func unterzeile(_ liste: Tagesliste, schulwoche: Int?) -> String {
        var teile = [liste.tag.wochentagLang + ", " + liste.tag.deutsch]
        if let woche = liste.woche { teile.append(woche.beschriftung(schulwoche: schulwoche)) }
        if let art = liste.wochenart { teile.append(art == .a ? "A-Woche" : "B-Woche") }
        if liste.istLeer {
            teile.append("nichts eingetragen")
        } else if liste.anzahl == 0 {
            teile.append("keine Vorhaben")
        } else {
            teile.append("\(liste.anzahl) Vorhaben · \(liste.offen) offen")
        }
        if let ferientag = liste.ferientag { teile.append("Ferien: " + ferientag) }
        return teile.joined(separator: " · ")
    }

    @ViewBuilder
    private func leerbereich(_ liste: Tagesliste) -> some View {
        Section {
            Text(leertext(liste)).foregroundStyle(.secondary)
            // Nach dem Leertext, im Kasten (E1122).
            Erlaeuterung("Auf dieser Liste steht, was für heute datiert ist, und dazu, was ohne Datum "
                         + "in der laufenden Woche geplant ist. Ein Vorhaben bekommt sein Datum "
                         + "im eigenen Dialog.")
        }
    }

    private func leertext(_ liste: Tagesliste) -> String {
        if liste.woche == nil {
            return "Der heutige Tag liegt außerhalb des Planungszeitraums."
        }
        if let ferientag = liste.ferientag {
            return "Heute sind Ferien („\(ferientag)“) — es steht nichts an."
        }
        if liste.lage.frei {
            return "Diese Woche ist unterrichtsfrei — es steht nichts an."
        }
        return "Für heute ist nichts eingetragen, und in der laufenden Woche steht kein "
            + "Vorhaben ohne festen Tag."
    }
}

// ── Eine Zeile ────────────────────────────────────────────────────────────

private enum Tagesspalten {
    static let zeit: CGFloat = 84
    static let haken: CGFloat = 22
    static let kurs: CGFloat = 168
    static let abstand: CGFloat = 10
}

/// Eine Stunde des Tages: links Beginn und Stunde, dann Klasse und Raum, rechts ihre Vorhaben für heute. Ohne eigene Vorhaben ist
/// die Zeile für die Bedienungshilfen ein Ganzes, sonst fehlte dem Hinweis die Stunde (R-BU7-05).
struct Tagesstundenzeile: View {
    let stunde: Tagesstunde

    var body: some View {
        if let hinweis = HeuteDialog.stundenhinweis(stunde) {
            HStack(alignment: .top, spacing: Tagesspalten.abstand) {
                zeitUndKlasse
                Text(hinweis)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(alignment: .top, spacing: Tagesspalten.abstand) {
                zeitUndKlasse.accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(stunde.posten) { Tageszeile(posten: $0, mitKlasse: false) }
                }
            }
        }
    }

    private var zeitUndKlasse: some View {
        HStack(alignment: .top, spacing: Tagesspalten.abstand) {
            VStack(alignment: .leading, spacing: 2) {
                Text(stunde.beginn.text).monospacedDigit()
                if let stundentext = stunde.stundentext { nebenbei(stundentext) }
            }
            .frame(width: Tagesspalten.zeit, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Kursname(klasse: stunde.klasse)
                if !stunde.raum.isEmpty { nebenbei("Raum: " + stunde.raum) }
            }
            .frame(width: Tagesspalten.kurs, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private func nebenbei(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .truncationMode(.tail)
    }
}

private struct Kursname: View {
    let klasse: Klasse

    var body: some View {
        HStack(spacing: 6) {
            Farbpunkt(ton: Farbwelt.ton(klasse.farbe), groesse: 8)
            Text(klasse.beschriftung).lineLimit(1).truncationMode(.tail)
        }
    }
}

/// Haken links, Vorhaben rechts — **zwei Knöpfe, keine verschachtelten:** Ein
/// Knopf im Knopf bekäme den Klick in AppKit beide Male.
private struct Tageszeile: View {
    let posten: Tagesposten
    /// Unter einer Stunde steht die Klasse schon links.
    var mitKlasse = true

    @Environment(Planungsspeicher.self) private var speicher
    @State private var ueberfahren = false

    private var vorhaben: Vorhaben { posten.vorhaben }

    var body: some View {
        HStack(spacing: Tagesspalten.abstand) {
            Hakenknopf(aktiv: vorhaben.erledigt,
                       breite: Tagesspalten.haken,
                       hilfe: vorhaben.erledigt ? "Haken entfernen"
                                                : "Als durchgeführt kennzeichnen",
                       kennzeichnung: "Durchgeführt — " + posten.klasse.beschriftung
                           + ", " + vorhaben.anzeigeTitel) {
                speicher.erledigtUmschalten(vorhaben.id)
            }

            Button {
                speicher.zeigeVorhaben(vorhaben.id)
            } label: {
                HStack(spacing: Tagesspalten.abstand) {
                    if mitKlasse {
                        Kursname(klasse: posten.klasse)
                            .frame(width: Tagesspalten.kurs, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(vorhaben.anzeigeTitel)
                            .strikethrough(vorhaben.erledigt, color: .secondary)
                            .foregroundStyle(vorhaben.erledigt ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        nebenzeile
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    marken
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect(cornerRadius: 6))
                .background(ueberfahren ? Systemfarben.verweiszeile : .clear,
                            in: .rect(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .onHover { ueberfahren = $0 }
            .help("Im Raster zeigen")
            .accessibilityLabel(bedienungshilfentext)
        }
    }

    /// Prüfung, Hausaufgabe und Kommentar tragen ein Zeichen. „Dringlich“ steht
    /// als Wort in der Nebenzeile — ein Warndreieck läse sich wie ein Fehler.
    @ViewBuilder
    private var marken: some View {
        HStack(spacing: 6) {
            if vorhaben.pruefung {
                Image(systemName: Zeichen.pruefung)
                    .font(.caption)
                    .foregroundStyle(Systemfarben.pruefung)
                    .help(posten.grund.pruefungHeute
                          ? "Prüfung heute" : "als Prüfung geführt")
            }
            if vorhaben.hausaufgabe {
                Image(systemName: Zeichen.hausaufgabe)
                    .font(.caption)
                    .foregroundStyle(Systemfarben.hausaufgabe)
                    .help(vorhaben.hausaufgabenBeschriftung)
            }
            if !vorhaben.kommentar.isEmpty {
                Image(systemName: Zeichen.stift)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(vorhaben.kommentar)
            }
        }
    }

    /// Die zweite Zeile: woher der Posten kommt, und was daran auffällt. Als
    /// `Text`, weil „dringlich“ die Farbe des Kachelrahmens trägt.
    private var nebenzeile: Text {
        var teile: [String] = [posten.grund.beschriftung]
        if let planung = speicher.planung, posten.ausserhalbSeinerWoche(start: planung.start) {
            teile.append("steht in einer anderen Woche")
        }
        if vorhaben.istTermin { teile.append(vorhaben.terminmarke) }
        if vorhaben.hausaufgabe { teile.append(vorhaben.hausaufgabenBeschriftung) }
        if !vorhaben.kommentar.isEmpty { teile.append(vorhaben.kommentar) }

        let rest = Text(teile.joined(separator: " · "))
            // Interpolation statt `+`: Zwei `Text` zu addieren ist seit macOS 26 abgekündigt.
        // Die Marken vorn, in der Folge des Blatts (`HeuteDialog.merkmalwoerter`).
        let vorn: [Text] = HeuteDialog.merkmalwoerter(vorhaben).map { wort in
            switch wort {
            case Vorbereitungsmarke.wort: Vorbereitungsmarke.text
            case Korrekturmarke.wort: Korrekturmarke.text
            default: Dringlichkeitsmarke.text
            }
        }
        return vorn.reversed().reduce(rest) { zeile, marke in Text("\(marke) · \(zeile)") }
    }

    /// Tritt an die Stelle der abgeleiteten Beschriftung — was hier fehlt,
    /// hören die Bedienungshilfen nirgends.
    private var bedienungshilfentext: String {
        var text = posten.klasse.beschriftung + ", " + vorhaben.anzeigeTitel
        text += ", " + posten.grund.beschriftung
        // „Prüfung heute“ steht schon im Grund.
        if vorhaben.pruefung, !posten.grund.pruefungHeute {
            text += ", als Prüfung geführt"
        }
        if let planung = speicher.planung, posten.ausserhalbSeinerWoche(start: planung.start) {
            text += ", steht in einer anderen Woche"
        }
        if vorhaben.erledigt { text += ", durchgeführt" }
        for wort in HeuteDialog.merkmalwoerter(vorhaben) { text += ", " + wort }
        if vorhaben.istTermin { text += ", " + vorhaben.terminmarke }
        if vorhaben.hausaufgabe { text += ", " + vorhaben.hausaufgabenBeschriftung }
        if !vorhaben.kommentar.isEmpty { text += ", Kommentar: " + vorhaben.kommentar }
        return text + " — im Raster zeigen"
    }
}

extension HeuteDialog {
    enum Abschnitt: Hashable {
        case stundenplan, weitere, eingetragen, woche, hinweis

        var ueberschrift: String? {
            switch self {
            case .stundenplan: "Stundenplan"
            case .weitere: "Weitere Vorhaben heute"
            case .eingetragen: "Für heute eingetragen"
            case .woche: "Diese Woche, ohne festen Tag"
            case .hinweis: nil
            }
        }
    }

    /// Die Kästen des Blatts in ihrer Folge. Ohne eine Stunde mit Uhrzeit an diesem Tag sind es die aus 2.9.12 (C6). Der Hinweis
    /// zum Haken steht nur da, wo es einen gibt.
    static func abschnitte(_ liste: Tagesliste) -> [Abschnitt] {
        var abschnitte: [Abschnitt] = []
        if !liste.stunden.isEmpty { abschnitte.append(.stundenplan) }
        if !liste.amTag.isEmpty { abschnitte.append(liste.stunden.isEmpty ? .eingetragen : .weitere) }
        if !liste.inDerWoche.isEmpty { abschnitte.append(.woche) }
        if liste.anzahl > 0 { abschnitte.append(.hinweis) }
        return abschnitte
    }

    /// Was an einer Stunde ohne eigene Vorhaben steht; `nil`, wo Vorhaben stehen.
    static func stundenhinweis(_ stunde: Tagesstunde) -> String? {
        guard stunde.posten.isEmpty else { return nil }
        return stunde.siehe.map { "siehe " + $0 } ?? "kein Vorhaben für heute"
    }

    /// Die Kennzeichnungen vor der Zeile und im Text für die Bedienungshilfen — in der Folge des Blatts: dringlich,
    /// Vorbereitung (v93), Korrektur (Z-BE5-03: als Wert, damit die Folge geprüft ist).
    static func merkmalwoerter(_ vorhaben: Vorhaben) -> [String] {
        (vorhaben.dringend ? ["dringlich"] : []) + (vorhaben.vorbereitung ? [Vorbereitungsmarke.wort] : [])
            + (vorhaben.korrektur ? [Korrekturmarke.wort] : [])
    }
}

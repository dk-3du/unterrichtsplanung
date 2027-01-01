// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// ── Die Frage ─────────────────────────────────────────────────────────────

/// Die Materialliste von 3ducation.org anbieten? Steht in der Ersteinrichtung
/// als vierte Frage, für eine Planung, die es vor dieser Frage schon gab,
/// einmal als eigenes Blatt — und im Material-Blatt selbst, solange keine
/// Erlaubnis vorliegt (E177). Was dabei übertragen wird, steht hier wörtlich,
/// nicht als Verweis: Ohne das lässt sich nicht einwilligen.
struct Materialfrage: View {
    var body: some View {
        Section {
            Text(Materialien.worumEsGeht)
        } header: {
            Text("Worum es geht")
        }

        Section {
            Label {
                Text(Materialien.datenschutzhinweis)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: Zeichen.hinweis)
                    .foregroundStyle(.secondary)
            }
            // Gilt der ganzen Frage: eigene Zeile im letzten Kasten statt Fuß darunter (E1122).
            Erlaeuterung("Jederzeit änderbar unter „\(Materialien.einstellungsort)“.")
        } header: {
            Text("Was dabei übertragen wird")
        }
    }
}

/// Das eigene Blatt für Planungen, die vor der vierten Frage entstanden sind:
/// dieselbe Frage, einmal, beim ersten Öffnen dieser Fassung.
struct MaterialNachfrageDialog: View {
    @Environment(Planungsspeicher.self) private var speicher
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        Dialograhmen(titel: Materialien.titel,
                     unterzeile: "Eine freiwillige Frage — später jederzeit unter „Einstellungen“ änderbar",
                     breite: 640, hoehe: 520, beimSchliessen: { antworten(false) }) {
            Materialfrage()
        } fuss: {
            Button("Nicht jetzt") { antworten(false) }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Einschalten") { antworten(true) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    /// Beantwortet ist beantwortet — auch „Nicht jetzt“; die Frage kommt nicht wieder.
    private func antworten(_ erlaubt: Bool) {
        speicher.materialienErlauben(erlaubt)
        schliessen()
    }
}

// ── Das Blatt ─────────────────────────────────────────────────────────────

/// Was das Material-Blatt gerade zeigt.
enum Materialblattstand: Equatable, Sendable {
    /// Keine Erlaubnis — das Blatt stellt die Frage (E177).
    case frage
    case laedt
    case geladen(Materialkatalog)
    case nichtErreichbar
    case unlesbar(String)
}

/// Die Kacheln der Website im Vorhaben-Dialog (E179, E181): je Kategorie eine
/// Überschrift, die Kacheln in drei Spalten (E654), Suchfeld und Tags wie auf der
/// Startseite (E2431). Ein Klick hinterlegt das Material als Link am Vorhaben, ein
/// zweiter nimmt ihn wieder heraus; „Fertig“ schließt. Geladen wird beim
/// Öffnen, nur mit Erlaubnis — ohne sie steht hier die Frage, und vor
/// „Einschalten“ geht nichts ins Netz. Ein Bogen am Vorhaben-Blatt.
struct MaterialDialog: View {
    /// Die Breite der Frage und die der Liste. Bogen, Regel (`Meldungszeile.ueberDenKnoepfen`) und Prüfung nehmen sie von
    /// hier (R104-W3a-04): Die Regel erkennt die zwei Bögen an ihrer Breite.
    static let fragebreite: CGFloat = 640
    static let listenbreite: CGFloat = 900

    @Binding var entwurf: VorhabenEntwurf
    /// Für Abbilder und Prüfstände: ein Stand, der nicht geladen wird.
    var vorgabe: Materialblattstand?
    /// Die Höhe des Vorhaben-Blatts darunter, wie es sie beim Öffnen festgelegt hat (E1150, R-BG8b-01): Der Bogen bleibt
    /// rundum 40 pt kleiner (E1108) — 740 bei voller Höhe, auf kleinem Bildschirm entsprechend weniger; ebenso die Frage.
    var blatthoehe: CGFloat = VorhabenDialog.blatthoehe

    @Environment(Planungsspeicher.self) private var speicher
    @Environment(\.dismiss) private var schliessen

    @State private var stand: Materialblattstand = .laedt
    /// Zählt die Ladeversuche. Geladen wird allein über `.task(id:)` — an das
    /// Blatt gebunden: Schließt es, endet die Aufgabe; „Erneut laden“ zählt nur
    /// hoch und startet damit dieselbe Aufgabe neu.
    @State private var versuch = 0
    @State private var auswahl = Materialauswahl()

    var body: some View {
        if stand == .frage {
            Dialograhmen(titel: Materialien.titel,
                         unterzeile: "Eine freiwillige Frage — später jederzeit unter „Einstellungen“ änderbar",
                         breite: Self.fragebreite, hoehe: min(520, blatthoehe - 80), beimSchliessen: { schliessen() },
                         meldungsblatt: .vorhaben) {
                Materialfrage()
            } fuss: {
                Button("Nicht jetzt") {
                    speicher.materialienErlauben(false)
                    schliessen()
                }
                .keyboardShortcut(.cancelAction)
                Fussluecke()
                Button("Einschalten") {
                    speicher.materialienErlauben(true)
                    // Der Wechsel auf das breite Blatt startet dessen `.task`, der
                    // lädt — eine zweite Aufgabe hier wäre eine zweite Anfrage.
                    stand = .laedt
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
            }
            .task(id: versuch) { await laden() }
        } else {
            Dialograhmen(titel: Materialien.titel,
                         unterzeile: "Ein Klick hinterlegt das Material als Link am Vorhaben",
                         // 900 × 740 am Vorhaben-Blatt von 980 × 820 (E1108) — rundum je
                         // 40 pt des Blatts sichtbar, Platz genug für die drei Spalten. Fest in beiden Richtungen; der
                         // Körper nimmt, was Kopf und Fuß lassen.
                         breite: Self.listenbreite, hoehe: min(740, blatthoehe - 80),
                         mindesthoehe: min(740, blatthoehe - 80),
                         beimSchliessen: { schliessen() },
                         freierKoerper: true, meldungsblatt: .vorhaben) {
                koerper
            } fuss: {
                Text(zaehler).foregroundStyle(.secondary)
                Fussluecke()
                Button("Fertig") { schliessen() }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .task(id: versuch) { await laden() }
        }
    }

    // ── Laden ─────────────────────────────────────────────────────────────

    /// Die Vorgabe geht vor; sonst der Koordinator — ohne Erlaubnis die Frage.
    private func laden() async {
        if let vorgabe {
            stand = vorgabe
            return
        }
        guard stand == .laedt else { return }
        let befund = await speicher.materialkatalogLaden()
        // Das Blatt ist zu oder ein neuer Versuch läuft: Dieses Ergebnis zählt nicht mehr.
        guard !Task.isCancelled else { return }
        switch befund {
        case .geladen(let katalog): stand = .geladen(katalog)
        case .nichtErreichbar: stand = .nichtErreichbar
        case .unlesbar(let grund): stand = .unlesbar(grund)
        case .keineErlaubnis: stand = .frage
        }
    }

    // ── Körper ────────────────────────────────────────────────────────────

    @ViewBuilder
    private var koerper: some View {
        switch stand {
        case .frage:
            EmptyView()
        case .laedt:
            hinweis("Die Materialliste wird von 3ducation.org geladen …", symbol: nil)
        case .nichtErreichbar:
            hinweis("3ducation.org ist gerade nicht erreichbar — bitte später noch einmal versuchen. "
                    + "Links lassen sich weiterhin von Hand hinterlegen.", symbol: Zeichen.warnung,
                    erneut: true)
        case .unlesbar(let grund):
            hinweis("Die Materialliste ließ sich nicht lesen — vermutlich ist die Website gerade im "
                    + "Umbau. Bitte später noch einmal versuchen.", symbol: Zeichen.warnung,
                    erneut: true, einzelheit: grund)
        case .geladen(let katalog):
            liste(katalog)
        }
    }

    /// Der Grund in einer Zeile, begrenzt — er hilft dem, der die Website pflegt. „Einzelheit …“ setzt der Katalog
    /// davor (`Materialkatalog.Fehler.einzelheit`, J4, E1752).
    static func einzelheit(_ grund: String) -> String {
        let zeile = Materialkatalog.zeile(grund)
        return zeile.count > 200 ? String(zeile.prefix(199)) + "…" : zeile
    }

    private func hinweis(_ text: String, symbol: String?, erneut: Bool = false,
                         einzelheit: String? = nil) -> some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            if let symbol {
                Image(systemName: symbol).font(.largeTitle).foregroundStyle(.orange)
            } else {
                ProgressView()
            }
            Text(text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 480)
                .fixedSize(horizontal: false, vertical: true)
            if let einzelheit, !einzelheit.isEmpty {
                Text(MaterialDialog.einzelheit(einzelheit))
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: 480)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if erneut {
                Button("Erneut laden") {
                    stand = .laedt
                    versuch += 1
                }
            }
            Spacer(minLength: 0)
            datenschutz
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
    }

    private func liste(_ katalog: Materialkatalog) -> some View {
        let gewaehlt = auswahl.gewaehlt(in: katalog)
        let kategorien = auswahl.kategorien(aus: katalog)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Titel, Beschreibung, Fach, Schlagwort", text: $auswahl.suche)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Materialliste durchsuchen")
                if !auswahl.suche.isEmpty {
                    Button { auswahl.suche = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Suche löschen")
                }
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .background(Systemfarben.feldflaeche, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Systemfarben.feldkante.opacity(0.55)))
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            Zeilenumbruch(abstand: 4) {
                ForEach(katalog.tags) { tag in
                    Materialtagknopf(tag: tag, gewaehlt: tag.bereich == gewaehlt) { auswahl.waehlen(tag.bereich) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Bereiche")
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if kategorien.isEmpty {
                        Text(auswahl.suche.isEmpty ? "Die Liste ist leer." : "Nichts passt zu „\(auswahl.suche)“.")
                            .foregroundStyle(.secondary)
                            .padding(.top, 20)
                    }
                    ForEach(kategorien) { kategorie in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(kategorie.titel).font(.title3.weight(.semibold))
                            if !kategorie.beschreibung.isEmpty {
                                Text(kategorie.beschreibung).foregroundStyle(.secondary)
                            }
                            // Drei Spalten (E654 a; auch bei 900 pt Breite, E1108); die Kacheln
                            // einer Zeile oben bündig statt mittig (Nutzer, Handprobe 20.10.2026).
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top),
                                                GridItem(.flexible(), spacing: 10, alignment: .top),
                                                GridItem(.flexible(), alignment: .top)],
                                      alignment: .leading, spacing: 10) {
                                ForEach(kategorie.kacheln) { kachel in
                                    Materialkachelkarte(kachel: kachel,
                                                        hinterlegt: istHinterlegt(kachel)) {
                                        klick(kachel)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            // Ein anderer Bereich beginnt oben, nicht an der Rollstelle des vorigen.
            .id(gewaehlt)
            datenschutz
        }
    }

    private var datenschutz: some View {
        Text(Materialien.datenschutzhinweis)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20)
            .padding(.top, 8)
    }

    // ── Hinterlegen ───────────────────────────────────────────────────────

    private func istHinterlegt(_ kachel: Materialkachel) -> Bool {
        entwurf.links.contains { $0.adresse == kachel.adresse }
    }

    /// Ein Klick hinterlegt, ein zweiter nimmt zurück (E179).
    private func klick(_ kachel: Materialkachel) {
        if istHinterlegt(kachel) {
            speicher.linkEntfernen(adresse: kachel.adresse, in: &entwurf)
        } else {
            speicher.linkAufnehmen(titel: kachel.titel, adresse: kachel.adresse, in: &entwurf)
        }
    }

    /// Wie viele Materialien der Liste am Vorhaben hängen.
    private var zaehler: String {
        guard case .geladen(let katalog) = stand else { return "" }
        let zahl = katalog.hinterlegt(in: entwurf.links)
        switch zahl {
        case 0: return "Noch kein Material hinterlegt."
        case 1: return "1 Material hinterlegt."
        default: return "\(zahl) Materialien hinterlegt."
        }
    }
}

/// Eine Kachel wie auf der Startseite: Titel, Beschreibung, Fach und Lizenz —
/// als Knopf; hinterlegt trägt sie den Haken und den Akzentrahmen.
private struct Materialkachelkarte: View {
    let kachel: Materialkachel
    let hinterlegt: Bool
    let klick: () -> Void

    var body: some View {
        Button(action: klick) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(kachel.titel)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if hinterlegt {
                        Label("Hinterlegt", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .labelStyle(.titleAndIcon)
                    }
                }
                if !kachel.beschreibung.isEmpty {
                    Text(kachel.beschreibung)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    if !kachel.meta.isEmpty { Text(kachel.meta) }
                    if !kachel.meta.isEmpty, !kachel.lizenz.isEmpty { Text("·") }
                    if !kachel.lizenz.isEmpty { Text(kachel.lizenz) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(hinterlegt ? Color.accentColor.opacity(0.12) : Systemfarben.verweiszeile,
                        in: .rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(hinterlegt ? Color.accentColor : Systemfarben.feldkante.opacity(0.6),
                                  lineWidth: hinterlegt ? 1.5 : 1)
            }
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .help(hinterlegt ? "Hinterlegt — ein Klick nimmt den Link wieder heraus: " + kachel.adresse
                         : "Als Link hinterlegen: " + kachel.adresse)
        .accessibilityLabel(kachel.meta.isEmpty ? kachel.titel : "\(kachel.titel), \(kachel.meta)")
        .accessibilityValue(hinterlegt ? "hinterlegt" : "")
        .accessibilityHint(hinterlegt ? "Nimmt den Link wieder heraus" : "Hinterlegt das Material als Link")
    }
}

// ── Die Tags ──────────────────────────────────────────────────────────────

/// Ein Tag der Startseite: Zeichen, Name, Zahl der Inhalte. Der gewählte steht auf grauer Fläche — Blau bleibt der aktiven
/// Eingabe (E1120) und den hinterlegten Kacheln.
private struct Materialtagknopf: View {
    let tag: Materialtag
    let gewaehlt: Bool
    let klick: () -> Void

    var body: some View {
        Button(action: klick) {
            HStack(spacing: 6) {
                // Gleich hoch für jedes Zeichen, sonst rückt ein hohes (der Stapel) seine Zeile nach unten.
                Image(systemName: tag.symbol).frame(height: 16)
                Text(tag.name).fontWeight(.medium).lineLimit(1)
                Text("\(tag.anzahl)").monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 10)
            .background(gewaehlt ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor) : .clear,
                        in: .rect(cornerRadius: 8))
            .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tag.name), \(tag.anzahl) \(tag.anzahl == 1 ? "Inhalt" : "Inhalte")")
        .accessibilityAddTraits(gewaehlt ? .isSelected : [])
    }
}

/// Reiht seine Teile von links nach rechts und bricht um, wo die Breite endet. Kein Teil wird breiter als die Zeile.
struct Zeilenumbruch: Layout {
    let abstand: CGFloat

    /// Jeder Teil in seiner eigenen Größe; nur wer allein schon breiter als die Zeile wäre, bekommt deren Breite angeboten.
    private func vorschlag(_ teil: LayoutSubview, breite: CGFloat) -> ProposedViewSize {
        teil.sizeThatFits(.unspecified).width > breite ? ProposedViewSize(width: breite, height: nil) : .unspecified
    }

    /// Die Lage jedes Teils in der Breite `breite`, dazu die Größe des Ganzen.
    private func anordnen(_ groessen: [CGSize], breite: CGFloat) -> (lagen: [CGPoint], groesse: CGSize) {
        var lagen: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, zeilenhoehe: CGFloat = 0, weiteste: CGFloat = 0
        for groesse in groessen {
            if x > 0, x + groesse.width > breite {
                x = 0
                y += zeilenhoehe + abstand
                zeilenhoehe = 0
            }
            lagen.append(CGPoint(x: x, y: y))
            weiteste = max(weiteste, x + groesse.width)
            x += groesse.width + abstand
            zeilenhoehe = max(zeilenhoehe, groesse.height)
        }
        return (lagen, CGSize(width: weiteste, height: y + zeilenhoehe))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let breite = proposal.width ?? .infinity
        let groesse = anordnen(subviews.map { $0.sizeThatFits(vorschlag($0, breite: breite)) }, breite: breite).groesse
        return CGSize(width: breite.isFinite ? breite : groesse.width, height: groesse.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lagen = anordnen(subviews.map { $0.sizeThatFits(vorschlag($0, breite: bounds.width)) }, breite: bounds.width).lagen
        for (teil, lage) in zip(subviews, lagen) {
            teil.place(at: CGPoint(x: bounds.minX + lage.x, y: bounds.minY + lage.y), anchor: .topLeading,
                       proposal: vorschlag(teil, breite: bounds.width))
        }
    }
}

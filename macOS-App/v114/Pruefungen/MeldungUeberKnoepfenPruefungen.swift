// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// v92 (E1061): In schmalen Bögen am Blatt „Lernende“ steht die jüngste Meldung auf eigener Zeile über den Knöpfen — in der
/// Lücke neben drei Knöpfen blieben im Bogen „Rückmeldungsliste“ nur zwei Wörter. Seit 2.9.8 ebenso im Blatt „Vorhaben“
/// (RS-B11, E1872). Das Blatt „Lernende“ selbst, ⌘K und die zwei Bögen am Blatt „Vorhaben“ (die Frage und die Liste zum
/// Material von 3ducation.org) bleiben, wie sie sind.
@Suite("Meldung im Fuß: in schmalen Bögen am Blatt „Lernende“ und im Blatt „Vorhaben“ auf eigener Zeile (E1061, E1872)")
@MainActor
struct MeldungUeberKnoepfenPruefungen {
    @Test("E1061: schmale Bögen am Blatt „Lernende“ — eigene Zeile; das Blatt selbst und andere Blätter wie bisher")
    func wann() {
        for breite: CGFloat in [520, 560, 640] {
            #expect(Meldungszeile.ueberDenKnoepfen(.lernende, breite: breite), "\(breite)")
        }
        // Der Rand: unter 720 (H1-05).
        #expect(Meldungszeile.ueberDenKnoepfen(.lernende, breite: 719), "719")
        #expect(!Meldungszeile.ueberDenKnoepfen(.lernende, breite: 720), "720")
        #expect(!Meldungszeile.ueberDenKnoepfen(.lernende, breite: 1000), "das Blatt „Lernende“")
        #expect(!Meldungszeile.ueberDenKnoepfen(.vorhaben, breite: MaterialDialog.fragebreite), "die Frage zum Material")
        #expect(!Meldungszeile.ueberDenKnoepfen(.klassen, breite: 720), "„Farbe wählen“ an ⌘K")
        #expect(Meldungszeile.ueberDenKnoepfen(.klassen, breite: UnterrichtsstundeBlatt.breite), "„Wiederkehrendes Vorhaben“ (R-BU3-02)")
        #expect(!Meldungszeile.ueberDenKnoepfen(nil, breite: 520), "ohne eigene Meldungszeile")
    }

    @Test("RS-B11 (V8 a, E1872), R104-W3a-04: Im Blatt „Vorhaben“ selbst steht die Meldung über den Knöpfen — die Bögen mit der Frage und der Liste zum Material bleiben, wie sie sind")
    func rsB11VorhabenBlatt() throws {
        // Z-BP4-03: die Breite, die das Blatt wirklich übergibt — eine Konstante für Blatt und Prüfung.
        #expect(Meldungszeile.ueberDenKnoepfen(.vorhaben, breite: VorhabenDialog.blattbreite - Seitenleistenmass.breite),
                "die Spalte des Blatts, 730 pt")
        let blatt = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/VorhabenDialog.swift")
        #expect(blatt.contains("breite: Self.blattbreite, hoehe: blattmass.wert,"))
        // R104-W3a-04: dieselben zwei Konstanten für die Bögen, die Regel und die Prüfung.
        #expect(!Meldungszeile.ueberDenKnoepfen(.vorhaben, breite: MaterialDialog.fragebreite), "die Frage zum Material")
        #expect(!Meldungszeile.ueberDenKnoepfen(.vorhaben, breite: MaterialDialog.listenbreite), "die Liste zum Material")
        let bogen = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/MaterialDialog.swift")
        #expect(bogen.contains("breite: Self.fragebreite, hoehe:") && bogen.contains("breite: Self.listenbreite, hoehe:"))
        // Was der Fuß des Blatts bekommt: die Breite der Spalte, nicht die des Blatts.
        let rahmen = try HuelltabellePruefungen.quelle("Gestaltung/Seitenleistenrahmen.swift")
        #expect(rahmen.contains("breite: breite - Seitenleistenmass.breite, senkrecht: 12)"))
        #expect(!Meldungszeile.ueberDenKnoepfen(.klassen, breite: VorhabenDialog.blattbreite - Seitenleistenmass.breite),
                "⌘K hat dieselbe Spalte und bleibt")
    }

    @Test("E1061 am Quelltext: Die Meldung steht dann über den Knöpfen, die Lücke im Fuß bleibt leer")
    func verdrahtet() throws {
        let datei = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/Gestaltung/Dialograhmen.swift")
        let text = try String(contentsOf: datei, encoding: .utf8)
        #expect(text.contains("let darueber = eigene && Meldungszeile.ueberDenKnoepfen(meldungsblatt, breite: breite)"))
        #expect(text.contains(".environment(\\.meldungImFuss, eigene && !darueber)"), "die Lücke zeigt dann nichts")
        #expect(text.contains("if darueber, let speicher,"), "die Zeile darüber")
        #expect(text.contains("                Meldungskapseln(kompakt: true, nurJuengste: true)\n"
                              + "                    .environment(speicher)\n"
                              + "                    .frame(maxWidth: .infinity, alignment: .leading)"),
                "dort nur die jüngste Meldung, wie in der Lücke (E856)")
    }
}

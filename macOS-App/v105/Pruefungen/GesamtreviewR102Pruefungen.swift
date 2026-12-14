// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Texte mit Namen aus der Ablage oder aus einer Wahl des Nutzers (Gesamtreview zu 2.9.6) ──────────────
// Vier Sätze nannten einen Namen oder einen Grund roh: zwei der Nachwahl (R102-W2-01), die Restbilanz der
// Rettungskopien (R102-W1-07) und der Satz zu einem bewahrten Behälter der Lesezeichen. Jeder zeigt ihn jetzt über
// `Pfade.angezeigt`; im Modell und auf der Platte bleibt der Name roh.

@Suite("Gesamtreview 2.9.6: Vier Sätze nennen Namen und Gründe ohne Steuer- und Bidi-Zeichen (R102-W2-01, R102-W1-07)")
@MainActor
struct GesamtreviewR102Pruefungen {

    /// Das Umkehrzeichen (U+202E): Dahinter erscheint „fdp.exe“ in der Anzeige als „exe.pdf“.
    private static let umkehr = "\u{202E}"

    @Test("Nachwahl: Der Text des Auswahldialogs nennt den Ordner ohne Umkehrzeichen; ohne Pfad fragt er nach dem Ordner der Sicherungskopie")
    func nachwahlTitel() {
        let titel = Planungsspeicher.nachwahlTitel("/Unterricht/aufgaben_\(Self.umkehr)fdp.exe")
        // Derselbe Wortlaut wie in `Systemzugriff.zugriffWaehlen` (W4-51, E1654; W1-05, E1795).
        #expect(titel == "Zugriff erlauben: „aufgaben_fdp.exe“ oder einen Ordner darüber wählen. Ein Ordner gilt für alles "
                + "darin.",
                "\(titel.unicodeScalars.map(\.value))")
        #expect(Planungsspeicher.nachwahlTitel("") == "Ordner für die Sicherungskopie wählen")
    }

    @Test("Nachwahl: Die Warnung zu einem Ordner, der den Basisordner nicht enthält, nennt ihn ohne Umkehrzeichen")
    func nachwahlWarnung() {
        let warnung = Planungsspeicher.nachwahlOhneBasisordner("/Volumes/Stick/aufgaben_\(Self.umkehr)fdp.exe")
        #expect(warnung == "„aufgaben_fdp.exe“ enthält den Basisordner nicht — die Materialien im Basisordner bleiben "
                + "unerreichbar, bis er selbst oder ein Ordner darüber gewählt ist.",
                "\(warnung.unicodeScalars.map(\.value))")
    }

    @Test("Rettungskopien: Die Restbilanz nach „Versiegeln“ nennt Namen und Grund ohne Umkehrzeichen — die Form bleibt")
    func restbilanz() {
        let bilanz = Ablage.Nebendateienbilanz(umgestellt: [], uebrig: [
            .init(name: "planung-beschaedigt_\(Self.umkehr)fdp.exe", grund: "nicht mehr da"),
            .init(name: "sitzplaene-unerwartet-2026.json", grund: "ge\(Self.umkehr)sperrt"),
        ])
        let text = Planungsspeicher.rettungskopienUebrigText(bilanz)
        // Seit 2.9.8 nach Grund gruppiert, je Grund ein Satz (A16, E1874).
        #expect(text == "„planung-beschaedigt_fdp.exe“ ließ sich nicht versiegeln (nicht mehr da). "
                + "„sitzplaene-unerwartet-2026.json“ ließ sich nicht versiegeln (gesperrt).",
                "\(text.unicodeScalars.map(\.value))")
    }

    @Test("Lesezeichen: Der Satz zu einem bewahrten Behälter nennt den Grund ohne Umkehrzeichen")
    func lesezeichensatz() {
        let text = Planungsspeicher.lesezeichenBewahrtText(grund: "Behälter mit dem Inhalt „les\(Self.umkehr)ezeichen“",
                                                         fremd: false, rettung: "lesezeichen-beschaedigt-2026.json")
        #expect(text == "Der bisherige Behälter der Lesezeichen ließ sich nicht lesen (Behälter mit dem Inhalt „lesezeichen“). Der Behälter liegt als „lesezeichen-beschaedigt-2026.json“ neben der Planung. Die App kennt die darin gemerkten Ordner nicht mehr.",
                "\(text.unicodeScalars.map(\.value))")
    }

    @Test("R15 (L6, E1767): Ein Grund mit Doppelpunkt folgt als eigener Satz — bewahrter Behälter im ganzen Wortlaut")
    func grundMitDoppelpunktAlsSatz() {
        #expect(Planungsspeicher.lesezeichenBewahrtText(grund: "der Kopf ist beschädigt: Fassung 9", fremd: false,
                                                        rettung: "lesezeichen-beschaedigt-2026.json")
                == "Der bisherige Behälter der Lesezeichen ließ sich nicht lesen. Der Kopf ist beschädigt: Fassung 9. Der "
                + "Behälter liegt als „lesezeichen-beschaedigt-2026.json“ neben der Planung. Die App kennt die darin "
                + "gemerkten Ordner nicht mehr.")
    }

    @Test("RS-B10 (H7): Der Text der Nachwahl zu einem Ordner lautet wie der Auswahldialog des Zugriffs, und der Dialog nimmt seinen Text aus derselben Funktion")
    func rsB10NachwahlLautetWieDerZugriffsdialog() throws {
        for pfad in ["/Unterricht/aufgaben_\(Self.umkehr)fdp.exe", "/Volumes/Stick/Klasse 6a", "/Unterricht/Bio.pdf"] {
            #expect(Planungsspeicher.nachwahlTitel(pfad) == Systemzugriff.zugriffNachricht(pfad),
                    "\(pfad.unicodeScalars.map(\.value))")
        }
        #expect(Systemzugriff.zugriffNachricht("/Unterricht/aufgaben_\(Self.umkehr)fdp.exe")
                == "Zugriff erlauben: „aufgaben_fdp.exe“ oder einen Ordner darüber wählen. Ein Ordner gilt für alles darin.")
        // Der Dialog selbst lässt sich in einer Prüfung nicht öffnen: Dass er diesen Text zeigt, steht im Quelltext.
        // Im Rumpf von `zugriffWaehlen` steht genau eine Zuweisung, und sie nimmt den Text aus der Funktion (Z-BP6-04).
        let quelle = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Dienste/Systemzugriff.swift"))
        let anfang = try #require(quelle.range(of: "static func zugriffWaehlen("))
        let ende = try #require(quelle.range(of: "static func zugriffNachricht(", range: anfang.upperBound..<quelle.endIndex))
        let rumpf = String(quelle[anfang.upperBound..<ende.lowerBound])
        #expect(rumpf.components(separatedBy: "dialog.message =").count == 2, "genau eine Zuweisung")
        #expect(rumpf.contains("dialog.message = zugriffNachricht(pfad)"))
    }
}

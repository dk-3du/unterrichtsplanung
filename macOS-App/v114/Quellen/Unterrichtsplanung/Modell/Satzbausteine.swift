// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

/// Bausteine für Gründe in Meldungen.
///
/// Die Bausteine hängen an nichts als der Standardbibliothek und stehen darum
/// in einer eigenen Datei: `tresor_pruefen.py` übersetzt die Ablage ohne den
/// Rest des Modells, und die Ablage setzt ihre Gründe mit `alsGrund` und
/// `ohneSchlusspunkt`. Zuvor standen sie in `Planungsdatei.swift`; als die
/// Ablage nach ihnen griff (v103), hat der volle Lauf das gemeldet.
extension String {
    /// Ein Systemtext in der Klammer eines Nebensatzes — ohne seinen
    /// Schlusspunkt, sonst stünden zwei Punkte hintereinander.
    var ohneSchlusspunkt: String {
        hasSuffix(".") ? String(dropLast()) : self
    }

    /// Ein Baustein als Anfang eines ganzen Satzes, etwa nach einem Doppelpunkt — der erste Buchstabe groß (E585,
    /// E615); im Nebensatz steht derselbe Baustein klein.
    var satzanfang: String {
        prefix(1).uppercased() + dropFirst()
    }

    /// Ein Grund im Rahmen nach R14 (E1690): kurz in Klammern — „ (kein lesbares JSON)“ —; trägt er eine eigene
    /// Klammer oder ist er ein ganzer Satz (mit Schlusspunkt), folgt er einem Doppelpunkt und beginnt groß — „: Der
    /// neue Stand ließ sich nicht anlegen (…)“. Trägt er selbst einen Doppelpunkt, folgt er dem Vorgang als eigener
    /// Satz (R15, E1748–E1750): „Die neue Planung wurde nicht angelegt. Das Archiv lässt sich nicht lesen: …“ — so
    /// trägt kein Satz zwei Doppelpunkte. Ohne Schlusspunkt; den setzt der Rahmen. Seit 2.9.8 gilt auch ein Grund aus
    /// zwei Sätzen als ganzer Satz, wenn ihm der Schlusspunkt schon abgenommen ist (A19, E1877): „Die neue Planung
    /// wurde nicht angelegt: Die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen. Bitte …“ — in der Klammer
    /// stünden sonst zwei Sätze.
    var alsGrund: String {
        let grund = ohneSchlusspunkt
        if grund.contains(": ") { return ". " + grund.satzanfang }
        return hasSuffix(".") || grund.contains("(") || grund.contains(". ") ? ": " + grund.satzanfang
                                                                               : " (" + grund + ")"
    }

    /// Ein Grund hinter einem festen Vorgang mit Doppelpunkt — „Die Ablage ist gesperrt: ‹Grund›“. Trägt der Grund
    /// selbst einen Doppelpunkt, folgt er dem Vorgang als eigener Satz und beginnt groß (R15, E1748–E1750): „Die
    /// Ablage ist gesperrt. Die Übergangsdatei ist nicht lesbar: …“. Sonst steht er wie bisher hinter dem Doppelpunkt,
    /// so, wie er kommt. Anders als `alsGrund` nimmt der Baustein den Schlusspunkt des Grundes nicht ab. Seit 2.9.8
    /// gilt dieser Baustein nur noch für eine Zeile, die bewusst ohne Schlusspunkt steht (die Zeile zur Fassung davor
    /// im Blatt der Sicherung, ihr Aufrufer nimmt den Schlusspunkt vorher ab), und als Kern von `nachVorgangAlsSatz`.
    /// Jede Meldung nimmt den Baustein darunter (A17, RS-B4, E1875).
    func nachVorgang(_ vorgang: String) -> String {
        contains(": ") ? vorgang + ". " + satzanfang : vorgang + ": " + self
    }

    /// Wie `nachVorgang`, als ganzer Satz mit genau einem Schlusspunkt (A17, E1875): Der Baustein nimmt den
    /// Schlusspunkt des Grundes ab und setzt selbst einen. Hinter dem Grund steht so genau ein Punkt, gleich ob der
    /// Grund kurz ist oder ein Systemtext mit eigenem Punkt — „Die Datei konnte nicht geschrieben werden: Die
    /// Lernendenverwaltung ist nicht offen.“ (RS-B5, RS-B9, Form von E619). Was folgt, hängt der Rahmen mit einem
    /// Leerzeichen an. Grenze (Z-BP7-04): Abgenommen wird nur ein Punkt am Ende. Endet der Grund auf „!“, „?“, „…“
    /// oder „.)“, bleibt das Zeichen stehen, und der Punkt folgt.
    func nachVorgangAlsSatz(_ vorgang: String) -> String {
        ohneSchlusspunkt.nachVorgang(vorgang) + "."
    }

    /// Ein Zusatz an einen Grund (H4, E1730): Nach einem ganzen Satz (mit Schlusspunkt) folgt er als eigener Satz —
    /// „Die Nutzlast der Lesezeichen ist beschädigt. Die Rettungskopie ließ sich nicht anlegen.“ —, nach einem kurzen
    /// Grund wie bisher hinter `trenner` — „mit 3 MB ungewöhnlich groß; die Rettungskopie ließ sich nicht anlegen“. So
    /// bleibt ein Satz ein Satz, und `alsGrund` setzt ihn hinter den Doppelpunkt. Tragen Grund und kurzer Zusatz je
    /// einen Doppelpunkt, folgt der Zusatz ebenfalls als eigener Satz (R15, E1748).
    func mitZusatz(_ satz: String, sonst kurz: String, trenner: String = "; ") -> String {
        if hasSuffix(".") { return self + " " + satz }
        return contains(": ") && kurz.contains(": ") ? self + ". " + satz : self + trenner + kurz
    }

    /// „eine Datei ließ sich nicht beiseitelegen“ bzw. „2 Dateien ließen sich nicht beiseitelegen“ — Ein- oder
    /// Mehrzahl nach der Zahl (K3, E1758), klein wie ein Grund; den Satzanfang setzt der Rahmen.
    static func nichtBeiseitegelegt(_ anzahl: Int) -> String {
        anzahl == 1 ? "eine Datei ließ sich nicht beiseitelegen" : "\(anzahl) Dateien ließen sich nicht beiseitelegen"
    }
}

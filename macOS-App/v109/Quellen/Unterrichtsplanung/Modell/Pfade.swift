// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Umgang mit Materialpfaden. Materialien werden **nie kopiert oder
/// verschoben**; hinterlegt wird ein Verweis — relativ zum Basisordner, sofern
/// die Datei darin liegt, sonst als vollständiger Pfad.
enum Pfade {

    /// Eingesetzter Text — ein Pfad, auch in Anführungszeichen, mit `~` oder als `file://`-Adresse — → POSIX-Pfad;
    /// Leerraum am Rand wird geschnitten. Pfade aus dem Ablegen und der Dateiwahl gehen über `ausDemSystem` (E960);
    /// heute geht nur noch der Basisordner beim Anlegen einer Planung hierüber, und der ist leer.
    static func normalisieren(_ roh: String, basis: String) -> String {
        var p = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.isEmpty { return "" }

        if p.lowercased().hasPrefix("file://") {
            if let url = URL(string: p), url.isFileURL {
                p = url.path
            } else {
                let ohneVorsatz = p.ersetzen(muster: #"^file://(localhost)?"#, durch: "")
                p = ohneVorsatz.removingPercentEncoding ?? ohneVorsatz
            }
        }

        if let erstes = p.first, erstes == "\"" || erstes == "'" { p.removeFirst() }
        if let letztes = p.last, letztes == "\"" || letztes == "'" { p.removeLast() }

        if p.hasPrefix("~/") || p == "~" {
            p = heimatOrdner(basis: basis) + String(p.dropFirst())
        }

        var gekuerzt = p
        while gekuerzt.count > 1, gekuerzt.hasSuffix("/") { gekuerzt.removeLast() }
        return gekuerzt.isEmpty ? p : gekuerzt
    }

    /// Ein Pfad, wie ihn das System liefert — aus dem Ablegen oder der Dateiwahl (`URL.path`): unverändert bis auf
    /// Schrägstriche am Ende. Leerraum und Anführungszeichen am Rand gehören dort zum Namen (der Finder erlaubt
    /// „Bericht.pdf “); geschnitten zeigte der Verweis auf eine Datei, die es nicht gibt (E960).
    static func ausDemSystem(_ pfad: String) -> String {
        var gekuerzt = pfad
        while gekuerzt.count > 1, gekuerzt.hasSuffix("/") { gekuerzt.removeLast() }
        return gekuerzt
    }

    /// Der Heimatordner; der Basisordner hat Vorrang, falls dort ein anderes
    /// Benutzerverzeichnis steht (etwa auf einem übertragenen Rechner).
    static func heimatOrdner(basis: String) -> String {
        if let treffer = basis.range(of: #"^/Users/[^/]+"#, options: .regularExpression) {
            return String(basis[treffer])
        }
        return FileManager.default.homeDirectoryForCurrentUser.path
    }

    /// Innerhalb des Basisordners relativ speichern, außerhalb absolut.
    static func relativMachen(_ absoluterPfad: String, basis: String) -> String {
        let ordner = ohneEndschraegstrich(basis)
        guard !ordner.isEmpty else { return absoluterPfad }
        if absoluterPfad.hasPrefix(ordner + "/") {
            return String(absoluterPfad.dropFirst(ordner.count + 1))
        }
        if absoluterPfad == ordner { return "." }
        return absoluterPfad
    }

    static func vollerPfad(_ gespeichert: String, basis: String) -> String {
        if gespeichert.hasPrefix("/") { return gespeichert }
        let ordner = ohneEndschraegstrich(basis)
        return ordner.isEmpty ? gespeichert : ordner + "/" + gespeichert
    }

    static func dateiName(_ pfad: String) -> String {
        let teile = pfad.split(separator: "/", omittingEmptySubsequences: true)
        return teile.last.map(String.init) ?? pfad
    }

    static func istAbsolut(_ pfad: String) -> Bool { pfad.hasPrefix("/") }

    /// Ein Pfad oder Dateiname für die Anzeige — ohne Steuer- und Bidi-Zeichen, die Endung oder Ordner optisch vertauschen
    /// könnten (F100-07). Im Modell bleibt der Pfad roh, damit die Datei auf der Platte gefunden wird (F-14, v99).
    static func angezeigt(_ pfad: String) -> String { Planungsdatei.ohneSteuerzeichen(pfad) }

    /// Nötig, weil ein `..` in einer eingelesenen Datei den Basisordner
    /// verlässt, ohne mit `/` zu beginnen — danach stimmt „↗ außerhalb“ wieder.
    static func zusammenfassen(_ gespeichert: String, basis: String) -> String {
        let voll = vollerPfad(gespeichert, basis: basis)
        guard voll.hasPrefix("/") else { return gespeichert }
        let eindeutig = URL(fileURLWithPath: voll).standardizedFileURL.path
        return relativMachen(eindeutig, basis: basis)
    }

    private static func ohneEndschraegstrich(_ pfad: String) -> String {
        var p = pfad
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        return p == "/" ? "" : p
    }
}

/// Prüfung der Weblinks. Die Adresse wird später geöffnet: Zugelassen sind
/// ausschließlich `http` und `https` — `file:`, `data:` und `javascript:`
/// bleiben draußen, auch beim Import.
enum Weblinks {

    static func pruefen(_ roh: String) -> String? {
        // Alles Weitere an Unicode-Skalaren, wie die Web App an UTF-16-Einheiten: An Zeichen verbände ein kombinierendes
        // Zeichen „<“, „>“, Gegenschrägstrich, „%“, „/“ oder „.“ zu einem anderen, und beide Seiten urteilten verschieden
        // (Z-BK4bN-04).
        var skalare = Array(roh.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars)
        if skalare.first == "<" { skalare.removeFirst() }
        if skalare.last == ">" { skalare.removeLast() }
        // Tabulator und Zeilenumbrüche fallen heraus, wie im URL-Leser der
        // Browser: Prozentkodiert wären sie hier Teil des Pfades und dort
        // ersatzlos fort — dieselbe Adresse zeigte auf zwei Ziele.
        // An Unicode-Skalaren: „\r\n“ ist ein einziges Zeichen und blieb sonst stehen (Z-BK4bN-04).
        skalare.removeAll { $0 == "\t" || $0 == "\n" || $0 == "\r" }
        if skalare.isEmpty { return nil }
        // Ein Gegenschrägstrich steht in keiner Adresse. Der Browser macht
        // daraus stillschweigend einen Schrägstrich; abzuweisen ist enger und
        // hält beide Fassungen beieinander.
        if skalare.contains("\\") { return nil }
        // Eine angebrochene Prozentfolge ist keine Adresse: Der Rückfall unten
        // machte aus „%zz“ ein „%25zz“ — eine andere Adresse als die, die die
        // Web App daraus liest.
        guard prozentfolgenGueltig(skalare) else { return nil }

        let schemaLaenge = schemaVorsatz(skalare)
        let istPort: Bool = {
            guard schemaLaenge > 0 else { return false }
            let rest = skalare[schemaLaenge...]
            let ziffern = rest.prefix { ("0"..."9").contains($0) }
            guard !ziffern.isEmpty else { return false }
            guard let danach = rest.dropFirst(ziffern.count).first else { return true }
            return istTrenner(danach)
        }()
        let hatSchema = schemaLaenge > 0 && !istPort

        var text = String(String.UnicodeScalarView(skalare))
        if !hatSchema {
            // Nur bei erkennbarem Rechnernamen — sonst wird jeder Vertipper zur Adresse.
            let ersterTeil = skalare.prefix { !istTrenner($0) }.prefix { $0 != ":" }
            if !ersterTeil.contains("."), String(String.UnicodeScalarView(ersterTeil)).lowercased() != "localhost" {
                return nil
            }
            text = "https://" + text
        }

        // Ein Nutzerteil („nutzer@“, „nutzer:kennwort@“) gehört in keinen Weblink: Er verbirgt, wohin die Adresse führt
        // („https://3ducation.org@example.org“), und schickte ein Kennwort mit (F-18.2). Gemessen am Text vor dem
        // Rechnernamen, an Unicode-Skalaren wie in der Web App an UTF-16-Einheiten — an Zeichen verbände ein
        // kombinierendes Zeichen „/“ oder „@“ zu einem anderen (Z-BK4b-02). Ein „@“ in Pfad, Abfrage oder Anker bleibt.
        let mitSchema = Array(text.unicodeScalars)
        if let anfang = nachSchema(mitSchema), mitSchema[anfang...].prefix(while: { !istTrenner($0) }).contains("@") {
            return nil
        }

        // Leerzeichen und Steuerzeichen am Ende fallen weg wie im URL-Leser der Browser — erst hier, nach den eigenen
        // Prüfungen, wie in der Web App: „https://a.de/x >“ wird „https://a.de/x“, „localhost >“ bleibt abgewiesen (Z-BL4R-03).
        var bereinigt = mitSchema[...]
        while let letztes = bereinigt.last, letztes.value <= 0x20 { bereinigt = bereinigt.dropLast() }

        // Den Anker trennt die App selbst ab und hängt ihn, kodiert wie im Browser, wieder an (Z-BK4b-01): `URLComponents`
        // nimmt ein zweites „#“ nicht an und kodiert seit macOS 14 dann den ganzen Anker selbst, samt seinen Prozentfolgen
        // („%23“, „%2520“). Zum Öffnen macht `zumOeffnen` daraus eine gültige Form.
        var anker: String?
        if let raute = bereinigt.firstIndex(of: "#") {
            anker = ankerKodiert(bereinigt[(raute + 1)...])
            bereinigt = bereinigt[..<raute]
        }
        text = String(String.UnicodeScalarView(bereinigt))

        guard var teile = zerlegen(text),
              let schema = teile.scheme?.lowercased(),
              schema == "http" || schema == "https",
              let rechner = teile.host, !rechner.isEmpty
        else { return nil }
        // `URLComponents` nimmt jede Zahl als Anschluss an; über 65 535 gibt es
        // keinen. Die Web App weist solche Adressen ab — eine hier zugelassene
        // stünde in der Datei und fehlte dort samt Meldung „1 Link übergangen“.
        if let anschluss = teile.port, anschluss < 0 || anschluss > 65_535 { return nil }
        // Steht nach dem Dekodieren noch ein „%“ im Rechnernamen („a%252eb.de“), weisen ihn die Browser ab. Die App schrieb
        // ihn dekodiert zurück, und beim nächsten Öffnen der Planung stand dort eine andere Adresse (F104-10, seit 2.9.9).
        // Das gilt auch in eckigen Klammern: Die Zonenangabe einer IPv6-Adresse („[fe80::1%25eth0]“) weisen die Browser ab,
        // die App nahm sie an (F105-03).
        if rechner.contains("%") { return nil }
        // Eine IPv4-Adresse am Ende einer IPv6-Adresse lesen die Browser nur als vier Zahlen von 0 bis 255: „[::ffff:127.1]“
        // weisen sie ab, die App nahm sie an (F105-03). Eine führende Null („[::ffff:0177.0.0.1]“) weist WebKit ab, Chrome
        // liest sie als Oktalzahl; nach WHATWG ist es eine Abweisung (gemessen am 16.12.2026). Steht in eckigen Klammern ein
        // Punkt, muss der Teil nach dem letzten Doppelpunkt darum `istIPv4` bestehen.
        if rechner.hasPrefix("["), rechner.contains("."),
           let ipv4 = rechner.dropFirst().dropLast().split(separator: ":", omittingEmptySubsequences: false).last,
           !istIPv4(String(ipv4)) { return nil }
        // Endet der Rechnername auf eine Zahl, liest der URL-Leser der Browser ihn als IPv4-Adresse — „S.12“, „Kap.3“ oder
        // „1.2.3.4.5“ sind keine, die Web App weist sie ab; die App nahm sie an (R100-W2-02). Zugelassen bleibt die
        // gewöhnliche Schreibweise mit vier Zahlen von 0 bis 255. Eine verkürzte wie „192.168.1“ ergänzt der Browser zu
        // „192.168.0.1“; die App weist sie ab. Abweisen ist die sichere Richtung: Die App speichert nur die Schreibweise,
        // die der Browser unverändert lässt.
        if endetAufZahl(rechner), !istIPv4(rechner) { return nil }

        teile.scheme = schema
        teile.host = rechner.lowercased()
        if teile.path.isEmpty { teile.path = "/" }
        if (schema == "http" && teile.port == 80) || (schema == "https" && teile.port == 443) {
            teile.port = nil
        }
        guard let ohneAnker = teile.string else { return nil }
        return anker.map { ohneAnker + "#" + $0 } ?? ohneAnker
    }

    /// Der Anker, kodiert wie im URL-Leser der Browser (WHATWG, „fragment percent-encode set“): Steuerzeichen, Leerzeichen,
    /// `"`, `<`, `>`, `` ` `` und alles jenseits von ASCII als Prozentfolge in UTF-8. `%` bleibt stehen — `prozentfolgenGueltig`
    /// hat jede Folge geprüft —, ebenso ein weiteres „#“ (Z-BK4b-01). Wortgleich mit `weblink_faelle.json`.
    private static func ankerKodiert(_ skalare: ArraySlice<Unicode.Scalar>) -> String {
        let ziffern = Array("0123456789ABCDEF".unicodeScalars)
        var ergebnis = String.UnicodeScalarView()
        for skalar in skalare {
            if skalar.value > 0x20, skalar.value < 0x7F, skalar != "\"", skalar != "<", skalar != ">", skalar != "`" {
                ergebnis.append(skalar)
                continue
            }
            UTF8.encode(skalar) { byte in
                ergebnis.append("%")
                ergebnis.append(ziffern[Int(byte >> 4)])
                ergebnis.append(ziffern[Int(byte & 0x0F)])
            }
        }
        return String(ergebnis)
    }

    /// Pfad und Abfrage kodiert (den Anker hängt `pruefen` selbst an, Z-BK4b-01) — unerlaubte Zeichen, meist ein
    /// Leerzeichen aus einer Textzeile, als Prozentfolge; `%` bleibt stehen, `prozentfolgenGueltig` hat jede Folge schon
    /// geprüft. Seit macOS 14 kodiert `URLComponents(string:)` unerlaubte Zeichen selbst und dabei auch das `%` einer gültigen Folge: „a%20b c“ wurde
    /// „a%2520b%20c“, eine andere Adresse als die, die der Browser liest (F-18.3, gemessen 25.11.2026). Den Rechner lässt
    /// dies stehen; ihn wandelt `URLComponents` (IDNA). Getrennt an Unicode-Skalaren wie die Prüfung auf den Nutzerteil
    /// (Z-BK4b-02). Wortgleich mit `weblink_faelle.json`. Der Browser lässt in Pfad und Abfrage einige Zeichen mehr stehen
    /// (etwa „[]“ und „{}“ in der Abfrage) und kodiert in der Abfrage „'“; das Ziel ist dasselbe, der gespeicherte Text
    /// nicht (Z-BL4R-02, vorgelegt).
    private static func zerlegen(_ text: String) -> URLComponents? {
        var kodiert = text
        let skalare = Array(text.unicodeScalars)
        if let anfang = nachSchema(skalare), let ende = skalare[anfang...].firstIndex(where: istTrenner) {
            var vorne = String.UnicodeScalarView()
            vorne.append(contentsOf: skalare[..<ende])
            var hinten = String.UnicodeScalarView()
            hinten.append(contentsOf: skalare[ende...])
            guard let kodiertHinten = String(hinten).addingPercentEncoding(withAllowedCharacters: erlaubtHinten)
            else { return nil }
            kodiert = String(vorne) + kodiertHinten
        }
        if let teile = URLComponents(string: kodiert) { return teile }
        guard let rueckfall = kodiert.addingPercentEncoding(withAllowedCharacters: erlaubtHinten) else { return nil }
        return URLComponents(string: rueckfall)
    }

    /// Was in Pfad und Abfrage unkodiert bleibt; `%` gehört dazu, weil `prozentfolgenGueltig` jede Folge geprüft hat.
    private static let erlaubtHinten = CharacterSet.urlFragmentAllowed.union(CharacterSet(charactersIn: "%"))

    /// Wo hinter dem ersten „://“ der Rechnerteil beginnt — an Unicode-Skalaren (Z-BK4b-02); `nil` ohne „://“.
    private static func nachSchema(_ skalare: [Unicode.Scalar]) -> Int? {
        guard skalare.count >= 3 else { return nil }
        for stelle in 0...(skalare.count - 3)
        where skalare[stelle] == ":" && skalare[stelle + 1] == "/" && skalare[stelle + 2] == "/" {
            return stelle + 3
        }
        return nil
    }

    /// Wo der Rechnerteil endet: `/`, `?` oder `#`.
    private static func istTrenner(_ skalar: Unicode.Scalar) -> Bool { skalar == "/" || skalar == "?" || skalar == "#" }

    /// Eine geprüfte Adresse zum Öffnen. `pruefen` kodiert den Anker wie der Browser und lässt darum „#“, „[“, „]“, „^“,
    /// „{“, „|“ und „}“ darin stehen; `URL(string:)` nimmt sie nicht an und kodiert dann den ganzen Anker samt seinen
    /// Prozentfolgen neu — aus „#a%20b#c“ wurde „#a%2520b%23c“ (gemessen unter macOS 26), und die Seite spränge an eine
    /// andere Stelle als im Browser (Z-BL4R-01). Kodiert werden nur diese Zeichen; mit beiden Formen des Ankers springt
    /// der Browser zum selben Element (ein Skript, das `location.hash` liest, sähe „%23“ statt „#“). Pfad und Abfrage
    /// kommen aus `URLComponents` und bleiben, wie sie sind.
    static func zumOeffnen(_ adresse: String) -> String {
        var ergebnis = String.UnicodeScalarView()
        var imAnker = false
        for skalar in adresse.unicodeScalars {
            guard imAnker else {
                ergebnis.append(skalar)
                imAnker = skalar == "#"
                continue
            }
            switch skalar {
            case "#": ergebnis.append(contentsOf: "%23".unicodeScalars)
            case "[": ergebnis.append(contentsOf: "%5B".unicodeScalars)
            case "]": ergebnis.append(contentsOf: "%5D".unicodeScalars)
            case "^": ergebnis.append(contentsOf: "%5E".unicodeScalars)
            case "{": ergebnis.append(contentsOf: "%7B".unicodeScalars)
            case "|": ergebnis.append(contentsOf: "%7C".unicodeScalars)
            case "}": ergebnis.append(contentsOf: "%7D".unicodeScalars)
            default: ergebnis.append(skalar)
            }
        }
        return String(ergebnis)
    }

    /// Rechnername ohne „www.“ — die Beschriftung, wenn keine eigene gesetzt ist.
    static func name(_ adresse: String) -> String {
        guard let rechner = URLComponents(string: adresse)?.host else { return adresse }
        return rechner.hasPrefix("www.") ? String(rechner.dropFirst(4)) : rechner
    }

    /// `%` nur als Anfang einer zweistelligen Hexfolge — eine angebrochene
    /// Folge macht die Adresse ungültig. Genau die Prüfung wendet die Web App an,
    /// an UTF-16-Einheiten; hier an Unicode-Skalaren (Z-BK4bN-04).
    private static func prozentfolgenGueltig(_ skalare: [Unicode.Scalar]) -> Bool {
        var stelle = 0
        while stelle < skalare.count {
            guard skalare[stelle] == "%" else {
                stelle += 1
                continue
            }
            guard stelle + 2 < skalare.count, istHexziffer(skalare[stelle + 1]), istHexziffer(skalare[stelle + 2])
            else { return false }
            stelle += 3
        }
        return true
    }

    /// Länge des Schemavorsatzes einschließlich Doppelpunkt, 0 wenn keiner da ist.
    /// Entspricht `/^([a-z][a-z0-9+.\-]*):/i`, an Unicode-Skalaren (Z-BK4bN-04).
    private static func schemaVorsatz(_ skalare: [Unicode.Scalar]) -> Int {
        for (stelle, skalar) in skalare.enumerated() {
            if stelle == 0 {
                guard istBuchstabe(skalar) else { return 0 }
            } else if skalar == ":" {
                return stelle + 1
            } else {
                let erlaubt = istBuchstabe(skalar) || ("0"..."9").contains(skalar)
                    || skalar == "+" || skalar == "." || skalar == "-"
                guard erlaubt else { return 0 }
            }
        }
        return 0
    }

    /// Ob das letzte Glied des Rechnernamens eine Zahl ist, wie der URL-Leser der Browser es prüft („ends in a number“):
    /// Ziffern oder „0x“ mit Hexziffern; ein leeres letztes Glied hinter einem Punkt zählt nicht.
    private static func endetAufZahl(_ rechner: String) -> Bool {
        var glieder = rechner.split(separator: ".", omittingEmptySubsequences: false)
        if glieder.count > 1, glieder.last?.isEmpty == true { glieder.removeLast() }
        guard let letztes = glieder.last, !letztes.isEmpty else { return false }
        if letztes.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }) { return true }
        let skalare = Array(letztes.unicodeScalars)
        return skalare.count >= 2 && skalare[0] == "0" && (skalare[1] == "x" || skalare[1] == "X")
            && skalare.dropFirst(2).allSatisfy(istHexziffer)
    }

    /// Vier Zahlen von 0 bis 255, ohne führende Null und ohne Punkt am Ende — die Schreibweise, die der Browser unverändert
    /// lässt.
    private static func istIPv4(_ rechner: String) -> Bool {
        let glieder = rechner.split(separator: ".", omittingEmptySubsequences: false)
        return glieder.count == 4 && glieder.allSatisfy { glied in
            let skalare = Array(glied.unicodeScalars)
            guard (1...3).contains(skalare.count), skalare.allSatisfy({ ("0"..."9").contains($0) }),
                  skalare.count == 1 || skalare[0] != "0", let wert = Int(String(glied)) else { return false }
            return wert <= 255
        }
    }

    private static func istBuchstabe(_ skalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(skalar) || ("A"..."Z").contains(skalar)
    }

    private static func istHexziffer(_ skalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(skalar) || ("a"..."f").contains(skalar) || ("A"..."F").contains(skalar)
    }
}

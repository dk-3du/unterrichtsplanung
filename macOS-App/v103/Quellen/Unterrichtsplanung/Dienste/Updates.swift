// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// ── Updates ───────────────────────────────────────────────────────────────
// Die App sieht — nur mit Einwilligung, höchstens einmal je Woche — nach, ob
// im Repository ein neueres Release liegt, und zeigt dann ein Blatt. Geladen
// und installiert wird nichts: Der Weg führt über die Release-Seite im Browser.
// Von Hand geht es jederzeit über „Nach Updates suchen …“.

/// Das jüngste veröffentlichte Release, wie die Schnittstelle es liefert
/// (`releases/latest` kennt weder Entwürfe noch Vorabversionen). Gelesen
/// wird nur, was das Blatt braucht; alles Übrige der Antwort bleibt liegen.
struct Veroeffentlichung: Codable, Equatable, Sendable {
    struct Anhang: Codable, Equatable, Sendable {
        let name: String
        let size: Int?
        let digest: String?
        let browserDownloadUrl: String?
    }

    let tagName: String
    let name: String?
    let htmlUrl: String
    let body: String?
    let publishedAt: String?
    let assets: [Anhang]?

    /// Die Zahl hinter dem `v` — das Tag-Schema ist `vNN` = Build der App.
    /// `nil`, wenn das Tag dem Schema nicht folgt; verglichen wird dann nicht.
    var build: Int? { Veroeffentlichung.build(aus: tagName) }

    static func build(aus tag: String) -> Int? {
        let bereinigt = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let erstes = bereinigt.first, erstes == "v" || erstes == "V" else { return nil }
        let ziffern = bereinigt.dropFirst()
        guard !ziffern.isEmpty, ziffern.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(ziffern)
    }

    /// Der Name des Release, ersatzweise das Tag — ohne Steuer- und Bidi-Zeichen, die in der Anzeige täuschen könnten
    /// (F100-07).
    var titel: String {
        let bereinigt = Planungsdatei.ohneSteuerzeichen(name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return bereinigt.isEmpty ? Planungsdatei.ohneSteuerzeichen(tagName) : bereinigt
    }

    /// Wo die Release-Seiten liegen — nur dort öffnet „Zum Download“ (F-13).
    static let seitenpfad = "/dk-3du/unterrichtsplanung/releases/"

    /// Die Liste der Releases im eigenen Repository — wohin „Zum Download“ führt, wenn `seite` die Adresse der Antwort
    /// abweist (Z-BK4a-04). Bis 2.9.2 geschah dann still nichts.
    static let releaseliste = URL(string: "https://github.com/dk-3du/unterrichtsplanung/releases")!

    /// Ob „Zum Download“ wählbar ist: sobald ein Release angeboten wird — führt `seite` nicht, dann die Liste der Releases
    /// (R99-W1-01). Bis zum Nachfassen sperrte der Knopf genau dann, wenn der Ersatzweg greifen sollte.
    static func downloadMoeglich(_ release: Veroeffentlichung?) -> Bool { release != nil }

    /// Die gemeinsame Schranke für `seite` und die Verweise der Notizen (RR99-03): nur HTTPS, genau dieser Rechner, kein
    /// Nutzerteil, kein fremder Anschluss, kein `..`, und der Pfad wie verlangt. Die Segmente an Skalaren, nicht an
    /// Zeichen: Ein kombinierendes Zeichen hinter „/“ verschmilzt sonst mit ihm zu einem Zeichen, und ein „..“ davor bliebe
    /// unerkannt, während der Browser es auflöst (F100-03, wie Z-BK4bN-04 bei den Weblinks).
    /// Seit 2.9.6 auch kein Gegenschrägstrich und kein „.“-Segment (F101-02). Geprüft wird der entschlüsselte Pfad: Dort
    /// steht ein roher Gegenschrägstrich ebenso wie `%5C` und `%5c`, und `%2E` ist dort ein Punkt. Die Weblinks weisen nur
    /// den rohen Gegenschrägstrich ab; hier soll auch keine Rolle spielen, ob ein Rechner dazwischen den kodierten als
    /// Trenner liest. Entschlüsselt wird einmal: Ein doppelt kodierter Gegenschrägstrich (`%255C`) ist dort der Text
    /// „%5C“ und geht durch; geöffnet wird er wieder doppelt kodiert, nie als Gegenschrägstrich (eine Prüfung hält es).
    /// Ebenso ein einfach kodierter in einer Adresse mit einem unerlaubten Zeichen, etwa einem Leerzeichen:
    /// `URLComponents` kodiert dort auch das `%` neu (gemessen am 02.12.2026).
    static func sicher(_ teile: URLComponents, rechner: String, pfad: (String) -> Bool) -> Bool {
        let skalare = teile.path.unicodeScalars
        return teile.scheme?.lowercased() == "https" && teile.host?.lowercased() == rechner
            && (teile.port == nil || teile.port == 443) && teile.user == nil && teile.password == nil
            && !skalare.contains("\\")
            && !skalare.split(separator: "/").contains {
                $0.elementsEqual("..".unicodeScalars) || $0.elementsEqual(".".unicodeScalars)
            }
            && pfad(teile.path)
    }

    /// Ein Verweis aus den Notizen eines Releases geht nur ins eigene Repository auf github.com — auch auf seine Wurzel
    /// ohne Schrägstrich — oder zur eigenen Web App, die jede Release-Beschreibung nennt (F-13, R99-W1-02, RR99-01).
    /// Sonst führte eine gefälschte Antwort über einen Verweis auf eine fremde Seite.
    static func notizverweisErlaubt(_ adresse: URL) -> Bool {
        guard let teile = URLComponents(url: adresse, resolvingAgainstBaseURL: false) else { return false }
        let imRepository = sicher(teile, rechner: "github.com", pfad: {
            $0 == "/dk-3du/unterrichtsplanung" || $0.hasPrefix("/dk-3du/unterrichtsplanung/")
        })
        return imRepository || sicher(teile, rechner: "3ducation.org", pfad: { $0.hasPrefix("/upapp/") })
    }

    /// Die Notizen gesetzt (Markdown, nur Zeilenauszeichnung). Ein Verweis, der nicht geöffnet würde, verliert seine
    /// Verknüpfung und bleibt lesbarer Text — er soll nicht aussehen, als ließe er sich anklicken (RR99-01).
    static func notizenGesetzt(_ text: String) -> AttributedString? {
        guard var gesetzt = try? AttributedString(
            markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else { return nil }
        let fremd = gesetzt.runs.compactMap { lauf in lauf.link.flatMap { notizverweisErlaubt($0) ? nil : lauf.range } }
        for bereich in fremd { gesetzt[bereich].link = nil }
        return gesetzt
    }

    /// Die Release-Seite — nur über HTTPS, nur auf github.com im eigenen Repository, ohne Nutzerteil, ohne fremden
    /// Anschluss und ohne `..`, seit 2.9.6 auch ohne Gegenschrägstrich und „.“-Segment (F101-02), sonst gar nicht.
    /// Bis 2.9.2 galt jede HTTPS-Adresse der Antwort (F-13).
    var seite: URL? {
        guard let teile = URLComponents(string: htmlUrl),
              Veroeffentlichung.sicher(teile, rechner: "github.com", pfad: { $0.hasPrefix(Veroeffentlichung.seitenpfad) }),
              let url = teile.url
        else { return nil }
        return url
    }

    var veroeffentlicht: Date? {
        publishedAt.flatMap { ISO8601DateFormatter().date(from: $0) }
    }

    /// Die Release-Notizen mit einheitlichen Zeilenenden, ohne Steuer- und Bidi-Zeichen (F100-07); leer, wenn keine da sind.
    var notizen: String {
        Planungsdatei.ohneSteuerzeichen((body ?? "").replacingOccurrences(of: "\r\n", with: "\n"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func lesen(_ daten: Data) throws -> Veroeffentlichung {
        let leser = JSONDecoder()
        leser.keyDecodingStrategy = .convertFromSnakeCase
        return try leser.decode(Veroeffentlichung.self, from: daten)
    }

    /// Für Abbilder und Prüfstände: ein Release, das es nicht gibt.
    static let probe = Veroeffentlichung(
        tagName: "v9999",
        name: "Unterrichtsplanung 99.9 (9999)",
        htmlUrl: "https://github.com/dk-3du/unterrichtsplanung/releases/tag/v9999",
        body: "Eine erfundene Fassung für den Prüfstand.\n\n**Neu:** ein Blatt, das dieses "
            + "Release ankündigt — mit Notizen, Datum und dem Weg zur Release-Seite.\n"
            + "**Unverändert:** Dateiformat, Tresor, Web App.",
        publishedAt: "2026-12-24T10:00:00Z",
        assets: [Anhang(name: "Unterrichtsplanung-99.9-9999.dmg", size: 3_200_000,
                        digest: nil, browserDownloadUrl: nil)])
}

/// Was eine Prüfung ergab.
enum Updatebefund: Equatable, Sendable {
    /// Nichts Neueres — mit dem Release, das die Schnittstelle nannte.
    case aktuell(Veroeffentlichung)
    case neu(Veroeffentlichung)
    /// Neuer, aber vom Nutzer übersprungen — von Hand wird es trotzdem gezeigt.
    case uebersprungen(Veroeffentlichung)
    /// Keine Verbindung, Zeitüberschreitung, eine andere Antwort als 200 oder 304.
    case nichtErreichbar
    /// Eine Antwort, die sich nicht lesen ließ — kein JSON, Tag außerhalb des Schemas.
    case unlesbar
}

/// Der Befund samt dem, was sich für die nächste Anfrage merken lässt: das
/// ETag und die Antwort dazu — mit `If-None-Match` antwortet GitHub bei
/// unverändertem Stand mit 304, und das zählt nicht gegen das Kontingent.
struct Updateergebnis: Equatable, Sendable {
    let befund: Updatebefund
    let etag: String?
    let antwort: Data?
}

/// Fragt die Quelle und vergleicht. Ohne Zustand im Speicher: Was zu merken
/// ist, kommt als Ergebnis zurück.
struct Updatepruefer: Sendable {
    static let schnittstelle =
        URL(string: "https://api.github.com/repos/dk-3du/unterrichtsplanung/releases/latest")!
    static let wochenfrist: TimeInterval = 7 * 24 * 60 * 60
    static let zeitueberschreitung: TimeInterval = 10

    let quelle: URL
    /// `CFBundleVersion` der laufenden App.
    let installiert: Int
    var uebersprungen: Int? = nil
    var etag: String? = nil
    /// Die Antwort zum ETag — ohne sie hilft ein 304 nichts.
    var gemerkt: Data? = nil
    var sitzung: URLSession = Updatepruefer.standardSitzung
    /// Wie lange die Anfrage auf Daten wartet. Im Betrieb die 10 s oben; die
    /// Prüfungen, die eine Anfrage festhalten, setzen mehr (B66, v76).
    var zeitgrenze: TimeInterval = Updatepruefer.zeitueberschreitung

    /// Mehr als das ist keine Antwort, die diese App deuten will — das
    /// Release-JSON der Schnittstelle liegt unter 200 KB.
    static let antwortHoechstens = 1024 * 1024

    /// Eine Sitzung für alle Prüfungen — je Prüfung eine neue bliebe stehen,
    /// bis die App endet.
    static let standardSitzung = sitzung()

    /// Flüchtig und ohne Cookies: Die Anfrage soll nichts hinterlassen und
    /// nichts mitbringen.
    static func sitzung(_ konfiguration: URLSessionConfiguration = .ephemeral,
                        zeitgrenze: TimeInterval = zeitueberschreitung) -> URLSession {
        konfiguration.timeoutIntervalForRequest = zeitgrenze
        konfiguration.timeoutIntervalForResource = zeitgrenze * 2
        konfiguration.waitsForConnectivity = false
        konfiguration.httpCookieAcceptPolicy = .never
        konfiguration.httpShouldSetCookies = false
        konfiguration.urlCache = nil
        konfiguration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: konfiguration)
    }

    /// Woher die Antwort kommt: `UPDATE_QUELLE` — nur eine Datei (`file:`-URL
    /// oder absoluter Pfad), für Prüfstand und Abbild —, sonst die
    /// Schnittstelle. Alles andere in der Umgebung wird übergangen. Im
    /// Prüfstand ohne Datei: gar nicht; keine Prüfung geht ins Netz.
    static func quelle(umgebung: [String: String], pruefstand: Bool) -> URL? {
        if let wert = umgebung["UPDATE_QUELLE"], !wert.isEmpty {
            if let url = URL(string: wert), url.isFileURL { return url }
            if wert.hasPrefix("/") { return URL(fileURLWithPath: wert) }
        }
        return pruefstand ? nil : schnittstelle
    }

    /// Beim Öffnen nur mit Einwilligung und nur, wenn die letzte Prüfung eine
    /// Woche zurückliegt — auch eine gescheiterte; von Hand immer.
    static func faellig(erlaubt: Bool, zuletzt: Date?, jetzt: Date = .now,
                        erzwungen: Bool) -> Bool {
        if erzwungen { return true }
        guard erlaubt else { return false }
        guard let zuletzt else { return true }
        // Eine Prüfung in der Zukunft — die Uhr stand falsch — sperrt nicht.
        if zuletzt > jetzt { return true }
        return jetzt.timeIntervalSince(zuletzt) >= wochenfrist
    }

    /// Größer als der eigene Build und nicht übersprungen ⇒ neu. Ein späteres
    /// Release hebt das Überspringen von selbst auf.
    static func befund(_ release: Veroeffentlichung, installiert: Int,
                       uebersprungen: Int?) -> Updatebefund {
        guard let build = release.build else { return .unlesbar }
        if build <= installiert { return .aktuell(release) }
        if build == uebersprungen { return .uebersprungen(release) }
        return .neu(release)
    }

    /// Was die Anfrage trägt — und damit alles, was übertragen wird: die
    /// Fassung der App im User-Agent, das ETag der letzten Antwort. Die
    /// Sprache steht fest, sonst setzte `URLSession` die des Systems ein.
    var anfrage: URLRequest {
        var anfrage = URLRequest(url: quelle)
        anfrage.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        anfrage.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        anfrage.setValue("Unterrichtsplanung/\(installiert)", forHTTPHeaderField: "User-Agent")
        anfrage.setValue("de", forHTTPHeaderField: "Accept-Language")
        if let etag, gemerkt != nil {
            anfrage.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        anfrage.cachePolicy = .reloadIgnoringLocalCacheData
        anfrage.timeoutInterval = zeitgrenze
        return anfrage
    }

    /// Wirft nie — jeder Fehler ist ein Befund. Bei einer Datei als Quelle
    /// gibt es keinen HTTP-Status: Gelesen wird, was da ist.
    func pruefen() async -> Updateergebnis {
        var daten = Data()
        let antwort: URLResponse
        do {
            // Weiterleitungen nur zum selben Rechner über https (`Weiterleitung`).
            let (bytes, empfangen) = try await sitzung.bytes(for: anfrage, delegate: Weiterleitung.waechter)
            antwort = empfangen
            // Gebunden gelesen: an `Content-Length`, wo vorhanden, und an der
            // Bytezahl — was darüber liegt, wird weder gedeutet noch gemerkt.
            let grenze = Updatepruefer.antwortHoechstens
            guard antwort.expectedContentLength <= Int64(grenze) else {
                return Updateergebnis(befund: .unlesbar, etag: nil, antwort: nil)
            }
            for try await byte in bytes {
                daten.append(byte)
                guard daten.count <= grenze else {
                    return Updateergebnis(befund: .unlesbar, etag: nil, antwort: nil)
                }
            }
        } catch {
            return Updateergebnis(befund: .nichtErreichbar, etag: etag, antwort: gemerkt)
        }

        var neuesEtag = etag
        var inhalt = daten
        if let http = antwort as? HTTPURLResponse {
            switch http.statusCode {
            case 200:
                neuesEtag = http.value(forHTTPHeaderField: "ETag")
            case 304:
                guard let gemerkt else {
                    return Updateergebnis(befund: .nichtErreichbar, etag: nil, antwort: nil)
                }
                inhalt = gemerkt
            default:
                return Updateergebnis(befund: .nichtErreichbar, etag: etag, antwort: gemerkt)
            }
        }
        guard let release = try? Veroeffentlichung.lesen(inhalt) else {
            return Updateergebnis(befund: .unlesbar, etag: nil, antwort: nil)
        }
        return Updateergebnis(
            befund: Updatepruefer.befund(release, installiert: installiert,
                                         uebersprungen: uebersprungen),
            etag: neuesEtag, antwort: inhalt)
    }
}

/// Was die Oberfläche über die laufende App und die Prüfung sagt.
enum Updates {
    static let menuebefehl = "Nach Updates suchen …"

    /// `CFBundleVersion` der laufenden App — 0 außerhalb eines Pakets.
    static var installierterBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    /// „1.2.4 (34)“ — wie der Über-Dialog; außerhalb eines Pakets (Prüflauf)
    /// ohne Zahlen.
    static var installierteFassung: String {
        let angaben = Bundle.main.infoDictionary
        guard let fassung = angaben?["CFBundleShortVersionString"] as? String,
              let stufe = angaben?["CFBundleVersion"] as? String else { return "diese Fassung" }
        return "\(fassung) (\(stufe))"
    }

    /// Steht wörtlich in der Frage der Ersteinrichtung, im eigenen Blatt für
    /// bestehende Planungen und unter „Einstellungen“ — der Grund, warum die
    /// Prüfung eine Einwilligung braucht.
    static let datenschutzhinweis =
        "Die Prüfung ist eine Anfrage an api.github.com (GitHub, Inc., USA), höchstens "
        + "einmal je Woche. Dabei überträgt die App nur die IP-Adresse dieses Rechners, die "
        + "Versionsnummer der App und das Kennzeichen der zuletzt gesehenen Antwort "
        + "(ETag), aber keine Planungsdaten, keine Gerätekennung und keine Cookies. "
        + "Ist die Prüfung ausgeschaltet, geht beim Öffnen nichts ins Netz."
}

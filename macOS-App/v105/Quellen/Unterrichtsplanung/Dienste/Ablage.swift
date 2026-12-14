// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Die drei Handgriffe des Merkers „zuletzt selbst verschlüsselt geschrieben“ (F-23.3) — `UserDefaults` hat sie.
/// Nicht `Einstellungsspeicher`: `tresor_pruefen.py` übersetzt diese Datei ohne den Rest des Modells (F233-1,
/// F233-7).
protocol Merkerspeicher: AnyObject, Sendable {
    func string(forKey defaultName: String) -> String?
    func set(_ value: Any?, forKey defaultName: String)
    func removeObject(forKey defaultName: String)
}

extension UserDefaults: Merkerspeicher {}

/// Die laufende Sicherung auf der Festplatte — geschrieben atomar, die vorige
/// Fassung bleibt als `planung-vorher.json` liegen. Bewusst kein Akteur,
/// sondern eine Sperre: Ein `await` beim Beenden ließe die App hängen.
///
/// Hier wird die Planung versiegelt: Jeder Schreibvorgang bekommt den
/// Schlüssel der Sitzung mit und geht damit als Behälter auf die Platte —
/// hereingereicht wird Klartext, den Schlüssel hält der Speicher
/// (`Planungssitzung`), nicht die Ablage. Lesezeichen und Sitzpläne versiegeln
/// ihre Dienste selbst; die Ablage liest und schreibt sie nur roh. Gelesen wird
/// roh — das Öffnen braucht unter Umständen eine Freigabe, also entscheidet
/// der Aufrufer.
final class Ablage: @unchecked Sendable {
    static let shared = Ablage()

    let ordner: URL
    let datei: URL
    let vorherigeFassung: URL
    /// Der Behälter der Lesezeichen neben der Planung — nur bei eingeschalteter
    /// Verschlüsselung. Ihn schreibt der Ordnerzugriff; `nebendateien()`
    /// erfasst nur seine Rettungskopien.
    let lesezeichen: URL
    /// Die Sitzpläne neben der Planung — Klartext oder Behälter, wie die
    /// Planung selbst. Die Datei schreibt der Sitzplandienst; `nebendateien()`
    /// erfasst nur ihre Rettungskopien.
    let sitzplaene: URL
    /// Die Jahresdatei der Lernendenverwaltung und das Archiv der Vorjahre (v80)
    /// — nur Behälter, nie Klartext (E249), geschrieben vom Lernendendienst;
    /// `nebendateien()` erfasst nur ihre Rettungskopien.
    let lernende: URL
    let archiv: URL
    /// Wo der Merker „zuletzt selbst verschlüsselt geschrieben“ liegt (F-23.3): die Einstellungen des Nutzers, im
    /// Prüflauf keine (`merkerVorgabe`); Prüfungen reichen eine Attrappe herein.
    private let merker: (any Merkerspeicher)?

    private let sperre = NSLock()

    // ── Das Tor der Schreibsperre (E62) ───────────────────────────────────
    // Ein übergebener Übergang, dessen Einsetzen nicht zu Ende kam, lässt
    // nichts an sich vorbeischreiben (E54). Die Frage hing bisher an drei
    // Diensten; die Ablage ändert daneben selbst Dateien, die in der
    // Generation stehen können — Rettungskopien, Beiseitelegen, Entfernen,
    // das Nachziehen der Nebendateien (N52-03, B25). Die Ablage fragt jetzt
    // selbst, an jeder Stelle, die etwas ändert.
    //
    // Eine Ausnahme: `schreiben` fragt nicht. Dort hat die Sicherungsfolge
    // schon nachgeholt und hält ihre eigene Sperre — eine zweite Frage liefe
    // in sie hinein. Gefragt wird stets vor `sperre.withLock`: Das Nachholen
    // greift auf denselben Ordner zu.
    private let torsperre = NSLock()
    private var tor: (@Sendable () -> String?)?

    /// Vor jeder Änderung gefragt: Ein offener Übergang wird zuerst nachgeholt;
    /// bleibt er offen, nennt sie den Grund, und nichts wird angerührt.
    /// Gesetzt vom Sicherungsdienst.
    var schreibsperre: (@Sendable () -> String?)? {
        get { torsperre.withLock { tor } }
        set { torsperre.withLock { tor = newValue } }
    }

    /// `nil`, wenn geändert werden darf — sonst der Grund.
    private func gesperrt() -> String? { schreibsperre?() }

    /// Nichts geändert, weil ein Übergang übergeben, aber nicht eingesetzt ist.
    struct Uebergangssperre: LocalizedError {
        let grund: String
        var errorDescription: String? { grund }
    }

    /// Keine Rettungskopie geschrieben, weil ihr Name und alle Namen mit Zähler bis „-99“ belegt sind (E1916). Der Text
    /// ist ein Grund für einen Rahmen: klein, ohne Schlusspunkt.
    struct KeinFreierName: LocalizedError {
        var errorDescription: String? { "kein freier Name für die Rettungskopie" }
    }

    /// Läuft die App an einem verlegten Ablageort, also in einem Prüflauf?
    /// Ein Prüflauf darf nichts außerhalb seines Ordners hinterlassen — weder in
    /// der Planung noch in den Einstellungen des Nutzers. Das Prüfziel von
    /// `swift test` zählt immer dazu, auch ohne `PLANUNGSORDNER`.
    static let istPruefstand: Bool = {
        let eigener = ProcessInfo.processInfo.environment["PLANUNGSORDNER"] ?? ""
        return !eigener.isEmpty || imPruefziel
    }()

    /// Läuft dieser Prozess als Prüfziel (`swift test`, Xcode)? Dann gibt es
    /// ohne `PLANUNGSORDNER` einen eigenen Ordner je Prozess — nie die echte
    /// Ablage in Application Support.
    /// Die Regel selbst steht im Modell (`Pruefziel`), weil die `Pruefuhr` sie
    /// dort auch braucht und die Modellschicht an nichts darüber hängen darf.
    static var imPruefziel: Bool { Pruefziel.ja }

    /// Der Ablageort aus seinen zwei Quellen, damit die Regel prüfbar ist.
    static func ablageort(umgebung: String, imPruefziel: Bool) -> URL {
        if !umgebung.isEmpty { return URL(fileURLWithPath: umgebung, isDirectory: true) }
        if imPruefziel {
            return URL.temporaryDirectory.appending(
                component: "Unterrichtsplanung-Pruefziel-\(ProcessInfo.processInfo.processIdentifier)",
                directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory
            .appending(component: "Unterrichtsplanung", directoryHint: .isDirectory)
    }

    /// Der Container der App im App Sandbox — `nil`, wenn die App ohne Sandbox
    /// läuft (das Prüfziel von `swift test`, ein ungesiegelter Bau). Im Sandbox
    /// ist das Benutzerverzeichnis des Prozesses der Container.
    static let container: URL? = {
        let heimat = NSHomeDirectory()
        guard ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
                || heimat.contains("/Library/Containers/")
        else { return nil }
        return URL(fileURLWithPath: heimat, isDirectory: true)
    }()

    /// Im Sandbox darf ein Prüflauf nur im Container arbeiten — anderswo käme
    /// er nicht an seine Ablage, und ein leerer Ordner öffnete „Neue Planung“ —
    /// und nie über, auf oder unter der echten Ablage (R97-06).
    static let pruefordnerZulaessig: Bool = pruefordnerZulaessig(
        ProcessInfo.processInfo.environment["PLANUNGSORDNER"] ?? "", container: container)

    /// Die Regel ohne ihre zwei Quellen, damit sie prüfbar ist: im Container — und nie auf der echten Ablage, die
    /// selbst im Container liegt. Ein Prüfordner darf sie weder sein noch enthalten noch in ihr liegen, sonst arbeitete
    /// ein Prüfstand an der echten Planung (R97-06, E1312). Symlinks sind aufgelöst: Ein Alias auf die Ablage ist die
    /// Ablage.
    static func pruefordnerZulaessig(_ pfad: String, container: URL?) -> Bool {
        guard !pfad.isEmpty, let container else { return true }
        // Kein `..`: `standardizedFileURL` fasst es textlich zusammen, der Kern löst es erst hinter einem Symlink auf —
        // `tmp/alias/../Unterrichtsplanung` ist dann die echte Ablage (BJ4-04). Ein Prüfordner braucht keines.
        guard !pfad.split(separator: "/").contains("..") else { return false }
        guard imContainer(pfad, container: container) else { return false }
        // Ein toter Alias im Pfad: Wohin er zeigt, lässt sich nicht auflösen — abgewiesen; das weist nur mehr ab
        // (RR98-W2-03).
        guard !enthaeltTotenAlias(pfad) else { return false }
        // Ohne Unterscheidung der Schreibung: APFS trennt sie in der Regel nicht (BJ4-03). Das weist nur mehr ab.
        let ordner = vergleichbarTief(pfad).lowercased()
        let echt = vergleichbarTief(echteAblage(im: container).path).lowercased()
        return !(ordner == echt || ordner.hasPrefix(echt + "/") || echt.hasPrefix(ordner + "/"))
    }

    /// Liegt `pfad` im Container oder ist er dessen Wurzel? Die Regel der Prüfordner bis 2.9.1 — für das Ziel eines
    /// Abbilds gilt sie weiter (`Selbstabbild.abbildziel`). Ohne Pfad oder ohne Sandbox: ja.
    static func imContainer(_ pfad: String, container: URL?) -> Bool {
        guard !pfad.isEmpty, let container else { return true }
        let ordner = vergleichbar(pfad)
        let wurzel = vergleichbar(container.path)
        return ordner == wurzel || ordner.hasPrefix(wurzel + "/")
    }

    /// Wo die echte Ablage im Container liegt — dort, wohin `ablageort` ohne Prüfordner im Sandbox zeigt.
    static func echteAblage(im container: URL) -> URL {
        container.appending(path: "Library/Application Support/Unterrichtsplanung", directoryHint: .isDirectory)
    }

    /// Ein Pfad in der Form, in der er sich mit anderen vergleichen lässt:
    /// ohne `..`, ohne Endschrägstrich, Symlinks aufgelöst — und ohne das
    /// `/private`, das Foundation je nachdem, ob der Ort existiert, vor
    /// `/var`, `/tmp` und `/etc` stehen lässt oder nicht.
    static func vergleichbar(_ pfad: String) -> String {
        var p = URL(fileURLWithPath: pfad).standardizedFileURL.resolvingSymlinksInPath().path
        for kurz in ["/var", "/tmp", "/etc"] where p == "/private" + kurz || p.hasPrefix("/private" + kurz + "/") {
            p = String(p.dropFirst("/private".count))
        }
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        return p
    }

    /// Wie `vergleichbar`, auch für einen Pfad, dessen Ende es noch nicht gibt: Der vorhandene Anfang wird aufgelöst,
    /// der Rest angehängt — sonst bliebe ein Alias im Anfang unsichtbar, und `tmp/alias/Unterrichtsplanung` mit
    /// einem Alias auf Application Support wäre zulässig (R98-W2-09). Nur für die Schranke der Prüfordner;
    /// `imContainer` und damit `Selbstabbild.abbildziel` bleiben bei `vergleichbar`.
    static func vergleichbarTief(_ pfad: String) -> String {
        var anfang = URL(fileURLWithPath: pfad).standardizedFileURL
        var rest: [String] = []
        while anfang.path != "/", !FileManager.default.fileExists(atPath: anfang.path) {
            rest.insert(anfang.lastPathComponent, at: 0)
            anfang.deleteLastPathComponent()
        }
        let ganz = rest.reduce(anfang.resolvingSymlinksInPath()) { $0.appending(component: $1) }
        return vergleichbar(ganz.path)
    }

    /// Liegt auf dem Weg zu `pfad` ein Symlink, dessen Ziel es nicht gibt?
    static func enthaeltTotenAlias(_ pfad: String) -> Bool {
        var stelle = URL(fileURLWithPath: pfad).standardizedFileURL
        while stelle.path != "/" {
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: stelle.path)) != nil,
               !FileManager.default.fileExists(atPath: stelle.path) {
                return true
            }
            stelle.deleteLastPathComponent()
        }
        return false
    }

    /// Die Enklave auch im Prüfstand — nur für `--entsperrtest enklave|tot`
    /// (`ENTSPERRPROBE_ENKLAVE`) und für Prüfungen, die eine absichtlich
    /// unbrauchbare Wicklung vorlegen. Kein `swift test` darf je in einen
    /// Touch-ID-Dialog laufen.
    static let enklaveImPruefstand: Bool =
        ProcessInfo.processInfo.environment["ENTSPERRPROBE_ENKLAVE"] != nil

    convenience init() {
        // Ohne `PLANUNGSORDNER` arbeiten Prüfstände am gebauten Paket an der
        // echten Planung — darum die Schranke vor jedem; das Prüfziel bekommt
        // seinen eigenen Ordner.
        self.init(ordner: Ablage.ablageort(
            umgebung: ProcessInfo.processInfo.environment["PLANUNGSORDNER"] ?? "",
            imPruefziel: Ablage.imPruefziel))
    }

    /// Für Prüfungen, die den Schreibweg untersuchen, ohne `shared` zu berühren.
    init(ordner: URL, merker: (any Merkerspeicher)? = Ablage.merkerVorgabe) {
        self.ordner = ordner
        self.merker = merker
        datei = ordner.appendingPathComponent("planung.json", isDirectory: false)
        vorherigeFassung = ordner.appendingPathComponent("planung-vorher.json", isDirectory: false)
        lesezeichen = ordner.appendingPathComponent("lesezeichen.json", isDirectory: false)
        sitzplaene = ordner.appendingPathComponent("sitzplaene.json", isDirectory: false)
        lernende = ordner.appendingPathComponent("lernende.json", isDirectory: false)
        archiv = ordner.appendingPathComponent("archiv.json", isDirectory: false)
    }

    /// Was am Schreiben scheitert, bevor ein Byte auf der Platte ist: Die Datei
    /// läge über der Grenze, die der Aufrufer hereinreicht — Byte, die sie hätte.
    struct Schreibfehler: LocalizedError {
        let groesse: Int
        let grenze: Int
        var errorDescription: String? {
            "Die Planung ist mit \(Ablage.megabyteAufgerundet(groesse)) MB größer als die Lesegrenze "
                + "(\(grenze / 1024 / 1024) MB) und wurde nicht geschrieben."
        }
    }

    /// Nimmt Klartext entgegen — versiegelt unter `tresor`; `nil` heißt Klartext.
    /// Über `grenze` wird nicht geschrieben (`Schreibfehler`): Was diese App
    /// nicht mehr liest, legt sie auch nicht hin — der letzte Stand bleibt
    /// liegen. Liefert die Byte auf der Platte.
    @discardableResult
    func schreiben(_ daten: Data, tresor: Tresor?, hoechstens grenze: Int = .max) throws -> Int {
        try sperre.withLock {
            let auszuschreiben = try tresor.map {
                try $0.versiegeln(daten, inhalt: .planung, ziel: .ablage)
            } ?? daten
            guard auszuschreiben.count <= grenze else {
                throw Schreibfehler(groesse: auszuschreiben.count, grenze: grenze)
            }
            if let sperre = Ablage.formwaechter(datei, tresor: tresor) { throw sperre }
            // F-23.3: vor jedem Klartext — über einen Behälter kommt er ohnehin nicht (Formwächter, E72).
            if tresor == nil { merkerLoeschen() }
            let dateiverwaltung = FileManager.default
            try dateiverwaltung.createDirectory(at: ordner, withIntermediateDirectories: true)

            letzteVorgaengerStoerung = dateiverwaltung.fileExists(atPath: datei.path)
                ? vorigeFassungFortschreiben(dateiverwaltung) : nil
            try auszuschreiben.write(to: datei, options: [.atomic])
            if tresor != nil { merkerSetzen() }
            return auszuschreiben.count
        }
    }

    /// Der Schlüssel des Merkers in den Einstellungen (`Einstellungen.Schluessel.ablageVersiegelt`).
    static let merkerSchluessel = "unterrichtsplanung.ablage.versiegelt"

    /// Dieselbe Schranke wie `Einstellungen.speicher`: im Prüflauf kein Speicher, sonst die Einstellungen des Nutzers.
    /// Eigens hier, weil `tresor_pruefen.py` diese Datei ohne den Rest des Modells übersetzt (F233-1).
    static let merkerVorgabe: (any Merkerspeicher)? = istPruefstand ? nil : UserDefaults.standard

    /// Ganze MB, aufgerundet — für Sätze, in denen eine Größe neben der Zahl ihrer Grenze steht: Abgerundet stünde
    /// knapp darüber dieselbe Zahl zweimal da (BL4b-1, BL4bN-2).
    static func megabyteAufgerundet(_ byte: Int) -> Int { (byte + 1_048_575) / 1_048_576 }

    // ── Der Merker „zuletzt selbst verschlüsselt geschrieben“ (F-23.3, E1378) ──
    // Gelöscht vor jedem eigenen Klartext, unter der Sperre, unter der geschrieben wird: in `schreiben` unter der der
    // Ablage, beim Übergang unter der der Sicherungsfolge unmittelbar vor dem Einsetzen (F233-3). Gesetzt nach jedem
    // eigenen Behälter. Nach jedem eingesetzten oder zurückgenommenen Übergang folgt er der Platte, auch im Wiederanlauf
    // beim Start (F233N-1). Bricht etwas dazwischen ab, fehlt höchstens eine Warnung. Er liegt in den Einstellungen, nicht im
    // Schlüsselbund (keine Systemabfrage); wer im Container schreiben kann, ändert auch ihn.

    /// Ob diese App die Ablage zuletzt selbst verschlüsselt geschrieben hat.
    var zuletztVersiegelt: Bool {
        merker?.string(forKey: Ablage.merkerSchluessel) == ordner.standardizedFileURL.path
    }

    func merkerSetzen() {
        guard !zuletztVersiegelt else { return }
        merker?.set(ordner.standardizedFileURL.path, forKey: Ablage.merkerSchluessel)
    }

    func merkerLoeschen() {
        guard zuletztVersiegelt else { return }
        merker?.removeObject(forKey: Ablage.merkerSchluessel)
    }

    /// Der Merker folgt der Platte — nach dem Einsetzen im Lauf (`uebergangEinsetzen`), nach dem nachgeholten Einsetzen
    /// (`nachholenGesperrt`) und nach Vollenden oder Rücknahme im Wiederanlauf (F233-3, F233-4, F233N-1, F233NNN-2).
    func merkerAngleichen() {
        switch Ablage.formAufDerPlatte(datei) {
        case .behaelter: merkerSetzen()
        case .klartext: merkerLoeschen()
        default: break
        }
    }

    /// Warum die Vorgängerfassung beim letzten Schreiben nicht fortgeschrieben
    /// wurde — `nil`, wenn sie es wurde oder nichts fortzuschreiben war. Die
    /// Hauptdatei ist davon unberührt; der Sicherungsdienst sagt es einmal.
    var vorgaengerStoerung: String? { sperre.withLock { letzteVorgaengerStoerung } }
    private var letzteVorgaengerStoerung: String?

    /// Erst in eine Nebendatei kopieren, dann atomar darübertauschen: Beim
    /// Löschen-dann-Kopieren stand zwischendurch keine Vorgängerfassung da, und
    /// ein voller Datenträger ließ sie ersatzlos verschwinden. Liefert den
    /// Grund, wenn es nicht ging — die ältere Fassung davor bleibt dann liegen.
    private func vorigeFassungFortschreiben(_ verwaltung: FileManager) -> String? {
        let nebendatei = ordner.appendingPathComponent("planung-vorher.json.neu",
                                                       isDirectory: false)
        try? verwaltung.removeItem(at: nebendatei)
        do {
            try verwaltung.copyItem(at: datei, to: nebendatei)
            if verwaltung.fileExists(atPath: vorherigeFassung.path) {
                _ = try verwaltung.replaceItemAt(vorherigeFassung, withItemAt: nebendatei)
            } else {
                try verwaltung.moveItem(at: nebendatei, to: vorherigeFassung)
            }
        } catch {
            try? verwaltung.removeItem(at: nebendatei)
            return error.localizedDescription
        }
        return nil
    }

    enum Bestand {
        case keine
        case daten(Data)
        /// Liegt da, ist aber größer als die Lesegrenze — nicht gelesen; die
        /// Größe in Byte. Was so groß ist, hat diese App nicht geschrieben.
        case zuGross(Int)
        /// Liegt da, ließ sich aber nicht lesen — darf nicht überschrieben werden.
        case unlesbar(any Error)
    }

    /// Was am Lesen scheitert, bevor ein Byte gelesen ist.
    struct Lesefehler: LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    /// Roh, wie es auf der Platte liegt — Klartext oder Behälter. Die Grenze
    /// reicht der Aufrufer herein (`Planungsdatei.hoechstgroesse`): Diese
    /// Datei wird von `tresor_pruefen.py` ohne den Rest des Modells übersetzt
    /// und kennt das Modell nicht.
    func lesen(hoechstens grenze: Int) -> Bestand {
        sperre.withLock { bestand(datei, hoechstens: grenze) }
    }

    private func bestand(_ url: URL, hoechstens grenze: Int) -> Bestand {
        Ablage.gebundenLesen(url, hoechstens: grenze)
    }

    /// Der Grund eines Systemfehlers auf Deutsch (E1623): `strerror` spricht Englisch („Permission denied“). Die
    /// drei häufigen Fälle mit Namen, sonst die Nummer — etwa „Fehler 62“. Seit 2.9.7 auch beim Schreiben und
    /// Ersetzen im Übergang; darum heißt EIO „Fehler der Platte“, nicht mehr „Lesefehler der Platte“ (E1696).
    static func grund(errno nummer: Int32) -> String {
        switch nummer {
        case EACCES: "keine Berechtigung"
        case EPERM: "nicht erlaubt"
        case EIO: "Fehler der Platte"
        default: "Fehler \(nummer)"
        }
    }

    /// Der eine Leseweg für alles mit Grenze — Ablage, Fassung davor,
    /// Lesezeichen, Nebendateien, Import, Statusdatei: Die Datei wird geöffnet,
    /// Art und Größe am geöffneten Deskriptor gemessen (nicht am Pfad, der
    /// zwischen Messen und Lesen ein anderes Objekt bekommen kann), dann
    /// höchstens `grenze + 1` Byte gelesen. Wächst die Datei nach dem Messen,
    /// endet das Lesen an der Grenze. Ein Symlink führt zu seinem Ziel, und
    /// gemessen wird das Ziel; eine Pipe blockiert nicht und ist keine reguläre
    /// Datei. `nachDemMessen` ist der Haken der Prüfungen.
    static func gebundenLesen(_ url: URL, hoechstens grenze: Int,
                              nachDemMessen: () -> Void = {}) -> Bestand {
        let name = url.lastPathComponent
        let deskriptor = Darwin.open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard deskriptor >= 0 else {
            let nummer = errno  // gleich gemerkt: Jeder weitere Aufruf darf errno ändern (Z-BO2-09)
            if nummer == ENOENT { return .keine }
            return .unlesbar(Lesefehler(text: "„\(name)“ ließ sich nicht öffnen (\(Ablage.grund(errno: nummer)))."))
        }
        let griff = FileHandle(fileDescriptor: deskriptor, closeOnDealloc: false)
        defer { try? griff.close() }
        var status = stat()
        guard fstat(deskriptor, &status) == 0 else {
            return .unlesbar(Lesefehler(text: "Die Größe von „\(name)“ ließ sich nicht bestimmen."))
        }
        guard (status.st_mode & S_IFMT) == S_IFREG else {
            return .unlesbar(Lesefehler(text: "„\(name)“ ist keine reguläre Datei."))
        }
        let gemessen = Int(status.st_size)
        guard gemessen <= grenze else { return .zuGross(gemessen) }
        nachDemMessen()
        let hoechstens = grenze < .max ? grenze + 1 : .max
        var daten = Data(capacity: gemessen)
        do {
            while daten.count < hoechstens {
                guard let stueck = try griff.read(upToCount: min(1 << 20, hoechstens - daten.count)),
                      !stueck.isEmpty else { break }
                daten.append(stueck)
            }
        } catch {
            return .unlesbar(error)
        }
        guard daten.count <= grenze else {
            // Nach dem Messen gewachsen: so groß, wie sie jetzt ist.
            let jetzt = fstat(deskriptor, &status) == 0 ? Int(status.st_size) : 0
            return .zuGross(max(jetzt, daten.count))
        }
        return .daten(daten)
    }

    // ── Der Formwächter (E72, E75, E76) ───────────────────────────────────
    // Was auf der Platte liegt, hat eine Form: Klartext oder Behälter unter
    // einer Schlüsselkennung. Wer sie ersetzt, muss dieselbe Form mitbringen —
    // sonst schriebe eine Sitzung ohne Schlüssel Klartext über einen Behälter,
    // und der Schutz wäre fort, ohne dass jemand ihn aufgehoben hätte. Der
    // Übergang des Schutzes ist ausgenommen: Er schreibt Zwillinge und tauscht
    // sie, er ersetzt nichts unmittelbar (N53-01, N54-01).
    //
    // Zwei Regeln aus N55-01, beide teuer gelernt:
    // 1. Der Wächter deutet nach derselben Regel wie der Leser. In v55 erkannte
    //    er den Behälter am Byte-Vorsatz, der Leser am Feld `typ` — ein
    //    umformatierter Behälter galt dem einen als Schutz, dem anderen als
    //    Klartext. Zwei Erkenner derselben Sache laufen auseinander; das ist
    //    dieselbe Klasse wie N54-02 („gibt es den Ordner?“).
    // 2. Unsicherheit heißt nicht schreiben. Ein Fehlschlag beim Öffnen, Messen
    //    oder Lesen ist kein „da liegt nichts“ — in v55 war er genau das, und
    //    eine nicht einsehbare Datei wurde ersetzt.

    /// Nicht geschrieben, weil die Platte eine andere Form trägt als die Sitzung
    /// — oder weil sich nicht feststellen ließ, welche sie trägt (N55-01).
    struct Formsperre: LocalizedError {
        enum Anlass: Equatable {
            /// Dort liegt Schutz, den diese Sitzung nicht mitbringt.
            case fremderSchutz
            /// Was dort liegt, war nicht einzusehen. Unsicherheit heißt nicht schreiben.
            case ungewiss
            /// Dort liegt ein Behälter, den der Leser abweist — was er nicht
            /// öffnet, ersetzt er auch nicht (N57-01).
            case unbrauchbar
        }
        let anlass: Anlass
        let grund: String
        var errorDescription: String? { grund }
    }

    /// So viel liest der Wächter zuerst. Passt die Datei ganz hinein, ist sie
    /// damit gedeutet; sonst liest er sie bis zur Grenze — der Kopf ist kein
    /// eigener Erkenner (N55-01, E107).
    static let formkopf = 4096

    /// So weit deutet der Wächter eine Datei, wenn der Kopf nicht entscheidet.
    /// Darüber sperrt er, statt zu raten — was so groß ist, hat diese App nicht
    /// geschrieben. Die Zahl muss mindestens die Decke erreichen, bis zu der die
    /// App ihre eigene Ablage noch liest (`Sicherungsdienst.lesedecke`, das
    /// Vierfache der Schreibgrenze): Einen Stand, den die App gerade geladen
    /// hat, darf der Wächter nicht für ungewiss halten — `deutgrenzeDecktDieLesedecke`
    /// hält beide zusammen. (Die Zahl steht hier und nicht im Modell:
    /// `tresor_pruefen.py` übersetzt diese Datei ohne den Rest des Modells.)
    static let formgrenze = 4 * 32 * 1024 * 1024

    /// Die Form auf der Platte — `nil` als Kennung heißt: ein Behälter, dessen
    /// Kennung nicht zu lesen war. Dann wird nicht geschrieben.
    enum Form: Equatable {
        case nichts
        case klartext
        /// Ein Behälter, den der Leser öffnen **würde**, mit der Kennung, unter
        /// der er liegt. Die Kennung kommt aus `Tresor.kopfLesen`, nie aus
        /// einer Abkürzung: Erkennen ist nicht Erlauben (N57-01).
        case behaelter(String)
        /// Dort liegt ein Behälter, den der Leser **abweist** — eine Fassung,
        /// die diese App nicht kennt, ein unbekanntes Verfahren, ein
        /// abgeschnittener oder beschädigter Rumpf. Mit dem Wortlaut des
        /// Lesers: Er sagt zu, die Datei bleibe unangetastet (N57-01, E90).
        case unbrauchbar(String)
        /// Es ließ sich nicht feststellen, was dort liegt — mit dem Grund im
        /// Klartext. Der Wächter sperrt dann (E76): Ein Lesefehlschlag ist kein
        /// „da liegt nichts“ (N55-01).
        case unklar(String)
    }

    /// Was der Kopf einer Datei hergibt.
    enum Kopfbefund {
        /// An der Stelle liegt nichts (ENOENT) — wie `Bestand.keine`.
        case nichts
        /// Die ersten Byte; `ganz`, wenn die Datei damit zu Ende war.
        case kopf(Data, ganz: Bool)
        /// Öffnen, Messen oder Lesen schlug fehl, oder es ist keine reguläre Datei.
        case unklar(String)
    }

    /// Die ersten Byte einer Datei, am geöffneten Deskriptor gemessen wie in
    /// `gebundenLesen` — und mit derselben Unterscheidung: „liegt nicht“ ist
    /// ENOENT, alles andere bleibt ungewiss.
    static func kopf(_ url: URL, byte: Int = formkopf) -> Kopfbefund {
        let deskriptor = Darwin.open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard deskriptor >= 0 else {
            let nummer = errno  // gleich gemerkt (Z-BO2-09)
            if nummer == ENOENT { return .nichts }
            return .unklar(Ablage.grund(errno: nummer))
        }
        let griff = FileHandle(fileDescriptor: deskriptor, closeOnDealloc: false)
        defer { try? griff.close() }
        var status = stat()
        guard fstat(deskriptor, &status) == 0 else { return .unklar("die Art ließ sich nicht bestimmen") }
        guard (status.st_mode & S_IFMT) == S_IFREG else { return .unklar("keine reguläre Datei") }
        let gelesen: Data
        do { gelesen = try griff.read(upToCount: byte) ?? Data() }
        catch { return .unklar(error.localizedDescription) }
        return .kopf(gelesen, ganz: gelesen.count < byte)
    }

    /// Was auf der Platte liegt — nach derselben Regel, nach der der Leser es
    /// öffnen würde (E75, E107): `Tresor.deuten` an der ganzen Datei, bis zur
    /// Grenze gelesen. Der Kopf ist keine Abkürzung mehr, nur der erste Griff:
    /// Passt die Datei hinein, ist sie damit ganz gelesen. Ein zweites Lesen
    /// kostet weniger als ein zweiter Erkenner (N55-01, nachgemessen: 0,3 ms
    /// bei 1 MB).
    static func formAufDerPlatte(_ url: URL) -> Form {
        switch kopf(url) {
        case .nichts:
            return .nichts
        case .unklar(let grund):
            return .unklar("„\(url.lastPathComponent)“ ließ sich nicht einsehen\(grund.alsGrund)")
        case .kopf(let kopf, let ganz):
            if ganz { return gedeutet(kopf, name: url.lastPathComponent) }
            switch gebundenLesen(url, hoechstens: formgrenze) {
            case .keine: return .nichts
            case .daten(let roh): return gedeutet(roh, name: url.lastPathComponent)
            case .zuGross(let groesse):
                return .unklar("„\(url.lastPathComponent)“ ist mit \(groesse / 1024 / 1024) MB größer, "
                               + "als diese App lesen kann")
            case .unlesbar(let fehler):
                return .unklar("„\(url.lastPathComponent)“ ließ sich nicht einsehen"
                               + fehler.localizedDescription.alsGrund)
            }
        }
    }

    /// **Erkennen ist nicht Erlauben (N57-01, E89).** Bis v57 sprach der Kopf
    /// die Freigabe aus, sobald er Wort für Wort der eigene war und die Kennung
    /// nannte — damit belegte er die *Herkunft*, nicht die *Brauchbarkeit*. Bis
    /// v59 sagte ein Erkenner, der an Byte schnüffelte, „kein Behälter“ — und
    /// daraus wurde „Klartext, darf ersetzt werden“, auch für einen
    /// umformatierten, abgeschnittenen Behälter (N57-01 Rest) und für
    /// unversehrte Behälter in anderer Schreibweise (B28). Die Freigabe hing an
    /// der Schreibweise, nicht an der Sache.
    ///
    /// Jetzt entscheidet **eine** Regel an der ganzen Datei (`Tresor.deuten`,
    /// E107), und sie kennt drei Antworten (E108): Klartext darf beschrieben
    /// werden; ein Behälter geht an `kopfLesen` — was es annimmt, trägt seine
    /// Kennung, was es abweist, ist unbrauchbar und bleibt liegen, mit dem
    /// Wortlaut des Lesers; **was sich nicht deuten lässt, ist ungewiss** und
    /// sperrt — wie ein Lesefehlschlag (E76). Nur die leere Datei ist ein
    /// Klartext, der noch nichts sagt.
    ///
    /// Kosten: Klartext wird jetzt ganz gedeutet statt nur durchsucht —
    /// gemessen (v60): 0,47 ms je 200 KB Klartext (vorher 0,05 ms), der ganze
    /// Wächter 0,52 ms; ein Behälter von 267 KB 0,76 ms (deuten 0,32 ms, dann
    /// `kopfLesen` 0,37 ms). Gegen 700 ms Entprellung und ≈ 5 ms für das
    /// Schreiben selbst. **Die einzige Stelle, die eine Freigabe belegt.**
    private static func gedeutet(_ roh: Data, name: String) -> Form {
        switch Tresor.deuten(roh) {
        case .klartext:
            return .klartext
        case .undeutbar:
            // Ohne Gedankenstrich (V-BP4-4, E1946): Der Grund steht in den Diensten hinter einem Doppelpunkt.
            return .unklar("„\(name)“ lässt sich weder als Planung noch als Behälter deuten")
        case .behaelter:
            do { return .behaelter(try Tresor.kopfLesen(roh).kennungHex) }
            catch { return .unbrauchbar(error.localizedDescription) }
        }
    }

    /// Der zweite Satz des Grunds „ungewiss“ (RS-B8, A19, E1877).
    static let ungewissZusatz = "Es ist unklar, ob die Datei verschlüsselt ist."

    /// Der Grund „ungewiss“ ohne seinen zweiten Satz — für die Störung der Autosicherung, deren Rahmen die
    /// Unklarheit selbst sagt (V-BP4-3, E1945). Jeder andere Text bleibt, wie er ist.
    static func ohneUngewissZusatz(_ grund: String) -> String {
        grund.hasSuffix(" " + ungewissZusatz) ? String(grund.dropLast(ungewissZusatz.count + 1)) : grund
    }

    /// `nil`, wenn geschrieben werden darf — sonst die Sperre mit ihrem Grund
    /// (E72, E75, E76).
    static func formwaechter(_ ziel: URL, tresor: Tresor?) -> Formsperre? {
        let name = ziel.lastPathComponent
        switch formAufDerPlatte(ziel) {
        case .nichts, .klartext:
            return nil
        case .unklar(let grund):
            // RS-B8 (A19, E1877): Die Gründe sagen nicht mehr „die App schreibt nichts“ — der Rahmen sagt es. Dieser
            // Grund sind zwei ganze Sätze, darum mit Schlusspunkt (`alsGrund` setzt ihn dann hinter den Doppelpunkt).
            return Formsperre(anlass: .ungewiss, grund: grund.ohneSchlusspunkt + ". " + ungewissZusatz)
        case .unbrauchbar(let grund):
            return Formsperre(anlass: .unbrauchbar,
                              // Ohne den Schlusspunkt des Lesers (Z-BP4-01): Bis 2.9.7 endete der Grund auf „Die App
                              // schreibt nichts“ ohne Punkt, und die kurzen Rahmen hängen „. “ an.
                              grund: "„\(name)“ ist ein Behälter, den diese App nicht lesen kann: "
                                     + grund.ohneSchlusspunkt)
        case .behaelter(let kennung):
            guard let tresor else {
                return Formsperre(anlass: .fremderSchutz,
                                  grund: "„\(name)“ ist verschlüsselt, und diese Sitzung hat keinen "
                                         + "Schlüssel dafür")
            }
            guard kennung == tresor.kennungHex else {
                return Formsperre(anlass: .fremderSchutz,
                                  grund: "„\(name)“ ist mit einem anderen Schlüssel verschlüsselt als dem dieser "
                                         + "Sitzung")
            }
            return nil
        }
    }

    /// Ob unter dem Pfad etwas liegt — gemessen am Pfad selbst, ohne einem Verweis zu folgen (F100-12 b, 2.9.8):
    /// `fileExists` folgt ihm und hält einen Verweis, dessen Ziel fehlt, für „nichts“.
    private func liegt(_ url: URL) -> Bool {
        var status = stat()
        return lstat(url.path, &status) == 0
    }

    /// Ob unter dem Pfad ein Verweis liegt. Die App legt im Ordner der Ablage nie einen an (A104-01).
    private func istVerweis(_ url: URL) -> Bool {
        var status = stat()
        return lstat(url.path, &status) == 0 && (status.st_mode & S_IFMT) == S_IFLNK
    }

    /// Der erste freie Name im Ordner der Ablage: `name` selbst, sonst mit „-2“, „-3“ … bis „-99“ vor der Endung; `nil`,
    /// wenn auch der letzte belegt ist. Belegt ist ein Name auch durch einen Verweis ohne Ziel.
    private func freierName(_ name: String) -> String? {
        let endung = (name as NSString).pathExtension, stamm = (name as NSString).deletingPathExtension
        var frei = name
        var nummer = 2
        while nummer <= 99, liegt(ordner.appendingPathComponent(frei, isDirectory: false)) {
            frei = stamm + "-\(nummer)" + (endung.isEmpty ? "" : "." + endung)
            nummer += 1
        }
        return liegt(ordner.appendingPathComponent(frei, isDirectory: false)) ? nil : frei
    }

    /// Verschieben statt löschen; `nil`, wenn danach noch etwas im Weg liegt. Trägt eine Rettungskopie derselben Sekunde
    /// schon den Namen, bekommt die neue „-2“, „-3“ … bis „-99“, danach `nil` — bis 2.9.4 ersetzte sie die ältere
    /// (F100-12 b). Gemeldet wird der zurückgegebene Name; erkannt werden die Kopien am Anfang des Namens.
    /// Seit 2.9.8 ohne einem Verweis zu folgen: Ein Verweis ohne Ziel als Quelle wird selbst beiseitegelegt (bis dahin
    /// hieß es „beiseitegelegt“, und er lag weiter da); als Ziel belegt er den Namen, und die Kopie weicht aus.
    private func beiseitelegen(_ quelle: URL, als name: String) -> String? {
        guard liegt(quelle) else { return name }
        guard let frei = freierName(name) else { return nil }
        try? FileManager.default.moveItem(at: quelle, to: ordner.appendingPathComponent(frei, isDirectory: false))
        return liegt(quelle) ? nil : frei
    }

    /// `nil`, wenn keine liegt, sie zu groß ist oder sich nicht lesen lässt.
    func vorigeFassungLesen(hoechstens grenze: Int) -> Data? {
        sperre.withLock {
            if case .daten(let daten) = bestand(vorherigeFassung, hoechstens: grenze) { daten } else { nil }
        }
    }

    /// Klartext aus dem, was auf der Platte liegt: Ein Behälter wird mit
    /// `tresor` geöffnet, Klartext geht nur ohne Tresor durch. Ohne Tresor
    /// fragt der Aufrufer nach der Freigabe, nicht diese Klasse. Bei gesetztem
    /// Tresor wird Klartext abgewiesen (F-23.1): Die Generation versiegelt
    /// Vorgängerfassung und Nebendateien beim Einschalten neu; Klartext an dieser
    /// Stelle stammt dann von außen oder aus seltenen Lagen (Einschalten bei
    /// unlesbarer planung.json, Altbestand vor dem Nachholen). Die Rettungswege
    /// laden ihn dann nicht still, sondern nennen ihn (`vorigeKlartextSatz`).
    func entsiegelt(_ roh: Data, tresor: Tresor?) throws -> Data {
        guard Tresor.istBehaelter(roh) else {
            guard tresor == nil else {
                throw Tresorfehler(art: .beschaedigt,
                                   text: "Die Datei liegt unverschlüsselt in einer verschlüsselten Ablage.")
            }
            return roh
        }
        guard let tresor else {
            throw Tresorfehler(art: .abgebrochen,
                               text: "Die Ablage ist verschlüsselt und noch nicht entsperrt.")
        }
        return try tresor.oeffnen(roh)
    }

    /// Zeitpunkt und Byte der Ablage auf der Platte — `nil`, wenn keine liegt.
    func stand() -> (zeitpunkt: Date?, groesse: Int?) {
        sperre.withLock {
            let werte = try? Ablage.frisch(datei).resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return (werte?.contentModificationDate, werte?.fileSize)
        }
    }

    /// Ein `URL`-Wert merkt sich seine Ressourcenwerte: Wer nach dem Schreiben
    /// über denselben Wert die Größe fragt, bekommt die alte (nachgemessen).
    /// `datei` und `vorherigeFassung` leben so lange wie die Ablage — darum
    /// vor jeder Abfrage der Vorrat weg.
    private static func frisch(_ url: URL) -> URL {
        var frisch = url
        frisch.removeAllCachedResourceValues()
        return frisch
    }

    /// `true`, wenn danach keine `planung.json` mehr im Weg liegt — erst dann
    /// darf wieder geschrieben werden. Ohne `@discardableResult`: Zweimal ging das Ergebnis still verloren (BL4b).
    func beschaedigtenStandBeiseitelegen(stempel: String) -> Bool {
        guard gesperrt() == nil else { return false }
        // Der Zeitanteil trennt zwei Störungen desselben Tages.
        return sperre.withLock { beiseitelegen(datei, als: "planung-beschaedigt-\(stempel).json") != nil }
    }

    /// Für eine neue Planung, wenn sich die versiegelte nicht entsperren lässt (E1387) oder eine neuere Fassung der App sie
    /// geschrieben hat (E1402): Jede Datei unmittelbar im Ordner — auch versteckte und Verweise; nur Unterordner bleiben —
    /// geht, wie sie ist, in einen gestempelten Unterordner `<Vorsatz>-<Stempel>` im Ordner der Ablage (`versiegelt-…`
    /// bzw. `neuere-fassung-…`): verschoben, nicht kopiert, nichts gelöscht, in fester Folge (nach Namen).
    /// Der Unterordner liegt außerhalb des Registers (`nebendateien`): Kein Wechsel des Schutzes fasst ihn an; was darin
    /// versiegelt liegt, trägt den alten Schlüssel — aus einer neueren Fassung kann es auch Klartext sein (E1402). Scheitert
    /// eine Datei, gehen die schon verschobenen zurück. Danach liegt nichts mehr, was diese App verschlüsselt geschrieben
    /// hätte — der Merker geht mit (F-23.3). Gibt den Namen des Unterordners.
    func versiegeltenStandBeiseitelegen(stempel: String, vorsatz: Beiseite = .versiegelt) throws -> String {
        if let grund = gesperrt() { throw Uebergangssperre(grund: grund) }
        let name = try sperre.withLock { () throws -> String in
            let verwaltung = FileManager.default
            var name = "\(vorsatz.rawValue)-\(stempel)", folge = 2
            while verwaltung.fileExists(atPath: ordner.appendingPathComponent(name, isDirectory: true).path) {
                name = "\(vorsatz.rawValue)-\(stempel)-\(folge)"
                folge += 1
            }
            let ziel = ordner.appendingPathComponent(name, isDirectory: true)
            let dateien = try verwaltung.contentsOfDirectory(at: ordner,
                                                             includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                .filter { url in
                    // Ein Verweis wandert als Verweis — auch einer auf einen Ordner; nur nachweislich echte Unterordner
                    // bleiben (Z-BL7-05, Z-BL7R-06): Was sich nicht bestimmen lässt, wandert mit.
                    let werte = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    return !(werte?.isDirectory == true && werte?.isSymbolicLink != true)
                }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            try verwaltung.createDirectory(at: ziel, withIntermediateDirectories: false)
            var verschoben: [URL] = []
            do {
                for datei in dateien {
                    try verwaltung.moveItem(at: datei,
                                            to: ziel.appendingPathComponent(datei.lastPathComponent, isDirectory: false))
                    verschoben.append(datei)
                }
            } catch {
                // Zurück, was schon drüben liegt — nichts soll halb beiseiteliegen.
                var uebrig: [String] = []
                for datei in verschoben.reversed() {
                    do {
                        try verwaltung.moveItem(at: ziel.appendingPathComponent(datei.lastPathComponent, isDirectory: false),
                                                to: datei)
                    } catch {
                        uebrig.append(datei.lastPathComponent)
                    }
                }
                // Nur der eben angelegte Ordner, und nur nachweislich leer — `removeItem` löschte sonst mit (Z-BL7-07).
                if uebrig.isEmpty, (try? verwaltung.contentsOfDirectory(atPath: ziel.path))?.isEmpty == true {
                    try? verwaltung.removeItem(at: ziel)
                }
                guard uebrig.isEmpty else {
                    throw Beiseitelegefehler(errorDescription: Ablage.teilscheiternText(
                        grund: error.localizedDescription, unterordner: name, uebrig: uebrig))
                }
                throw error
            }
            return name
        }
        merkerLoeschen()
        return name
    }

    /// Der Vorsatz des Unterordners beim Beiseitelegen für eine neue Planung: versiegelt und nicht entsperrt (E1387) oder
    /// aus einer neueren Fassung der App (E1402).
    enum Beiseite: String, Sendable {
        case versiegelt
        case neuereFassung = "neuere-fassung"
    }

    /// Ein Beiseitelegen, das halb gelang — der Grund nennt, was schon drüben liegt.
    struct Beiseitelegefehler: LocalizedError {
        let errorDescription: String?
    }

    /// Der Grund, wenn der Rückweg nicht alles zurückbrachte: welche Dateien wo liegen und wohin zurück (Z-BL7-08). Den
    /// Schlusspunkt nimmt der Code von Hand; `ohneSchlusspunkt` stünde ebenso bereit (`Modell/Satzbausteine.swift`,
    /// das `tresor_pruefen.py` mit übersetzt).
    nonisolated static func teilscheiternText(grund: String, unterordner: String, uebrig: [String]) -> String {
        var grund = grund
        if grund.hasSuffix(".") { grund.removeLast() }
        // Je ein eigener Satz für den Ort und für die Bitte (A19, RS-B8, E1877).
        let einzahl = uebrig.count == 1
        return grund + ". " + uebrig.sorted().map { "„\($0)“" }.joined(separator: ", ")
            + " \(einzahl ? "liegt" : "liegen") noch im Unterordner „\(unterordner)“. Bitte diese "
            + "\(einzahl ? "Datei" : "Dateien") zurück in den Ordner der Ablage legen."
    }

    // ── Die Lesezeichen als Behälter ──────────────────────────────────────
    // Roh gelesen und geschrieben; versiegelt und geöffnet wird im
    // Ordnerzugriff, der den Datenschlüssel der Sitzung bekommt.

    func lesezeichenLesen(hoechstens grenze: Int) -> Bestand {
        sperre.withLock { bestand(lesezeichen, hoechstens: grenze) }
    }

    func lesezeichenSchreiben(_ behaelter: Data) throws {
        if let grund = gesperrt() { throw Uebergangssperre(grund: grund) }
        try sperre.withLock {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            try behaelter.write(to: lesezeichen, options: [.atomic])
        }
    }

    /// Beim Aufheben der Verschlüsselung: Der Behälter trägt nur Chiffrat,
    /// er darf weg.
    @discardableResult
    func lesezeichenEntfernen() -> String? {
        if let grund = gesperrt() { return grund }
        sperre.withLock { try? FileManager.default.removeItem(at: lesezeichen) }
        return nil
    }

    /// Der Name der Rettungskopie — `fremd` für einen Behälter unter einem
    /// anderen Schlüssel, der nicht beschädigt ist; `nil`, wenn der Behälter
    /// noch im Weg liegt.
    func lesezeichenBeiseitelegen(stempel: String, fremd: Bool) -> String? {
        guard gesperrt() == nil else { return nil }
        return sperre.withLock {
            beiseitelegen(lesezeichen, als: "lesezeichen-\(fremd ? "fremd" : "beschaedigt")-\(stempel).json")
        }
    }

    // ── Die Sitzpläne ─────────────────────────────────────────────────────
    // Roh gelesen und geschrieben; Klartext oder Behälter entscheidet der
    // Sitzplandienst, der den Datenschlüssel der Sitzung bekommt.

    func sitzplaeneLesen(hoechstens grenze: Int) -> Bestand {
        sperre.withLock { bestand(sitzplaene, hoechstens: grenze) }
    }

    func sitzplaeneSchreiben(_ daten: Data) throws {
        if let grund = gesperrt() { throw Uebergangssperre(grund: grund) }
        try sperre.withLock {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            try daten.write(to: sitzplaene, options: [.atomic])
        }
    }

    /// Ohne Sitzpläne liegt keine Datei — beim letzten Entfernen und bei der
    /// Rücknahme eines Behälters.
    @discardableResult
    func sitzplaeneEntfernen() -> String? {
        if let grund = gesperrt() { return grund }
        sperre.withLock { try? FileManager.default.removeItem(at: sitzplaene) }
        return nil
    }

    /// Der Name der Rettungskopie — `fremd` für einen Behälter unter einem
    /// anderen Schlüssel oder neben einer Klartext-Planung; `nil`, wenn die
    /// Datei noch im Weg liegt.
    func sitzplaeneBeiseitelegen(stempel: String, fremd: Bool) -> String? {
        sitzplaeneBeiseitelegen(als: "sitzplaene-\(fremd ? "fremd" : "beschaedigt")-\(stempel).json")
    }

    /// Beiseitelegen unter eigenem Namen — Klartext neben der versiegelten
    /// Planung, den der Nutzer nicht übernehmen will (E43).
    func sitzplaeneBeiseitelegen(als name: String) -> String? {
        guard gesperrt() == nil else { return nil }
        return sperre.withLock { beiseitelegen(sitzplaene, als: name) }
    }

    /// Eine Kopie der Sitzplandatei, wie sie liegt — bevor eine
    /// verlustbehaftete Bereinigung beim nächsten Schreiben darüber geht
    /// (B14). `nil`, wenn keine liegt oder das Kopieren scheitert. Liegt unter dem Namen schon eine Kopie, bekommt die
    /// neue einen Zähler wie beim Beiseitelegen; bis 2.9.7 ersetzte sie die ältere (F103-06). Zurück kommt der Name,
    /// unter dem die Kopie liegt.
    func sitzplaeneKopieren(als name: String) -> String? {
        guard gesperrt() == nil else { return nil }
        return sperre.withLock { kopieren(sitzplaene, als: name) }
    }

    private func kopieren(_ quelle: URL, als name: String) -> String? {
        let verwaltung = FileManager.default
        guard verwaltung.fileExists(atPath: quelle.path), let frei = freierName(name) else { return nil }
        do {
            try verwaltung.copyItem(at: quelle, to: ordner.appendingPathComponent(frei, isDirectory: false))
            return frei
        } catch {
            return nil
        }
    }

    /// Verwaiste Pläne in eine eigene Rettungskopie im Register — Klartext
    /// oder Behälter, wie der Dienst sie reicht (E41). Liegt unter dem Namen schon eine Kopie, bekommt die neue einen
    /// Zähler wie beim Beiseitelegen; bis 2.9.7 ersetzte sie die ältere (F103-06, E1908): Wurde eine Datei geöffnet,
    /// während die Startsperre neben einer geretteten Fassung davor stand, entfernten zwei Aufräumläufe unter demselben
    /// Stempel je einen Plan (seit RR-BP2-06 b, E1914, räumt dort nur noch ein Lauf auf; der Zähler bleibt als Netz).
    /// Zurück kommt der Name, unter dem die Kopie liegt. Ist kein Name bis „-99“ frei, wirft der Weg
    /// `KeinFreierName` — der Aufrufer entfernt dann nichts, und der Grund steht im Rahmen von W6 (E1916; bis dahin
    /// der Text des Systems, im Prüfstand englisch gemessen). Grenze (RR2-BP2-01, E1915, dokumentiert): Geschrieben
    /// wird über eine Hilfsdatei, die auf den gewählten Namen umbenannt wird — legt ein Schreiber außerhalb der App
    /// genau dazwischen eine Datei dieses Namens an, wird sie ersetzt.
    func sitzplaeneRettungSchreiben(_ daten: Data, als name: String) throws -> String {
        if let grund = gesperrt() { throw Uebergangssperre(grund: grund) }
        return try sperre.withLock {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            guard let frei = freierName(name) else { throw KeinFreierName() }
            try daten.write(to: ordner.appendingPathComponent(frei, isDirectory: false), options: [.atomic])
            return frei
        }
    }

    // ── Jahresdatei und Archiv der Lernendenverwaltung (v80) ──────────────
    // Roh gelesen und geschrieben wie die Sitzpläne; versiegelt und geöffnet
    // wird im Lernendendienst. Dieselben Wege für beide Dateien.

    func dateiLesen(_ ziel: URL, hoechstens grenze: Int) -> Bestand {
        sperre.withLock { bestand(ziel, hoechstens: grenze) }
    }

    /// Atomar; das Tor der Schreibsperre gilt (E62).
    func dateiSchreiben(_ daten: Data, nach ziel: URL) throws {
        if let grund = gesperrt() { throw Uebergangssperre(grund: grund) }
        try sperre.withLock {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            try daten.write(to: ziel, options: [.atomic])
        }
    }

    /// Beiseitelegen unter eigenem Namen; `nil`, wenn die Datei im Weg bleibt.
    func dateiBeiseitelegen(_ ziel: URL, als name: String) -> String? {
        guard gesperrt() == nil else { return nil }
        return sperre.withLock { beiseitelegen(ziel, als: name) }
    }

    /// A2 (E1859): die Fassung davor zusätzlich unter einem Stempelnamen bewahren — das erste Sichern nach einer Übernahme
    /// ersetzt `planung-vorher.json` sonst ersatzlos (M102-04, F103-08 (1)). Keine neue Kopie, wenn eine bytegleiche
    /// schon im Register liegt: Sonst legte jeder Start ohne `planung.json` eine weitere an. Der Name der Kopie, wenn sie
    /// nachweislich liegt — zurückgelesen, Byte für Byte —, sonst `nil`. Einem Verweis folgt die App dabei nicht.
    func vorigeFassungBewahren(stempel: String, hoechstens grenze: Int) -> String? {
        guard gesperrt() == nil else { return nil }
        return sperre.withLock {
            guard !istVerweis(vorherigeFassung),
                  case .daten(let roh) = Ablage.gebundenLesen(vorherigeFassung, hoechstens: grenze), !roh.isEmpty else { return nil }
            func gleich(_ url: URL) -> Bool {
                guard !istVerweis(url), case .daten(let kopie) = Ablage.gebundenLesen(url, hoechstens: grenze) else { return false }
                return kopie == roh
            }
            let vorsatz = "planung-vorher-"
            if let schon = ((try? nebendateien()) ?? []).first(where: { $0.lastPathComponent.hasPrefix(vorsatz) && gleich($0) }) {
                return schon.lastPathComponent
            }
            guard let name = kopieren(vorherigeFassung, als: "\(vorsatz)\(stempel).json") else { return nil }
            return gleich(ordner.appendingPathComponent(name, isDirectory: false)) ? name : nil
        }
    }

    /// A2 (E1859): schiebt den Stand von `planung.json` unter den Namen der Fassung davor — derselbe Schritt, den jedes
    /// Sichern geht, ohne `planung.json` neu zu schreiben. Gleich nach einer Übernahme: Die Sicherungsfolge schreibt
    /// einen unveränderten Stand nicht noch einmal, und bis zum ersten Sichern bliebe die alte Fassung davor liegen, auch
    /// im Klartext (M102-04). Der Grund, wenn es nicht ging; die ältere Fassung davor bleibt dann liegen.
    func vorigeFassungNachziehen() -> String? {
        if let grund = gesperrt() { return grund }
        return sperre.withLock {
            let verwaltung = FileManager.default
            guard verwaltung.fileExists(atPath: datei.path) else { return "„\(datei.lastPathComponent)“ liegt nicht" }
            return vorigeFassungFortschreiben(verwaltung)
        }
    }

    /// Ob die Datei `name` im Ordner der Ablage trägt, was die Fassung davor gerade trägt (A2, E1859): bytegleich — oder
    /// beide sind Behälter und tragen unter `tresor` denselben Klartext, denn ein Übergang versiegelt die Kopie neu.
    /// Falsch, wenn eine von beiden fehlt, leer ist, ein Verweis ist oder sich nicht lesen lässt.
    func traegtFassungDavor(_ name: String, tresor: Tresor?, hoechstens grenze: Int) -> Bool {
        let kopie = ordner.appendingPathComponent(name, isDirectory: false)
        let gelesen: (Data, Data)? = sperre.withLock {
            guard !istVerweis(kopie), !istVerweis(vorherigeFassung),
                  case .daten(let a) = Ablage.gebundenLesen(kopie, hoechstens: grenze), !a.isEmpty,
                  case .daten(let b) = Ablage.gebundenLesen(vorherigeFassung, hoechstens: grenze), !b.isEmpty else { return nil }
            return (a, b)
        }
        guard let (a, b) = gelesen else { return false }
        if a == b { return true }
        guard let tresor, Tresor.istBehaelter(a), Tresor.istBehaelter(b),
              let klarA = try? entsiegelt(a, tresor: tresor), let klarB = try? entsiegelt(b, tresor: tresor) else { return false }
        return klarA == klarB
    }

    /// Eine Kopie, wie die Datei liegt — bevor eine verlustbehaftete
    /// Bereinigung darüber geht. `nil`, wenn keine liegt oder es scheitert. Mit Zähler bei belegtem Namen, wie
    /// `sitzplaeneKopieren` (F103-06); zurück kommt der Name, unter dem die Kopie liegt.
    func dateiKopieren(_ ziel: URL, als name: String) -> String? {
        guard gesperrt() == nil else { return nil }
        return sperre.withLock { kopieren(ziel, als: name) }
    }

    /// Ob die Nebendatei `name` den Klartext `klartext` trägt — entsiegelt unter `tresor`, wenn sie
    /// ein Behälter ist. Für eine Kopie, die das Gelesene bewahren soll (Z-AV7-04).
    func nebendateiTraegt(_ name: String, _ klartext: Data, tresor: Tresor?) -> Bool {
        // Gebunden wie jedes Lesen der Ablage (R86-05): keine benannte Pipe unter der Sperre, nur eine reguläre Datei,
        // mit Obergrenze — die Kopie entsteht nur unter der Schreibgrenze (Z-AV7-02), `formgrenze` deckt die Lesedecke.
        let ziel = ordner.appendingPathComponent(name, isDirectory: false)
        guard case .daten(let roh) = sperre.withLock({ bestand(ziel, hoechstens: Ablage.formgrenze) }) else { return false }
        return (try? entsiegelt(roh, tresor: tresor)) == klartext
    }

    /// Eine eben angelegte Kopie wieder fort, die nicht trägt, was sie bewahren sollte — das, wovon
    /// sie stammt, liegt noch unverändert da.
    func kopieVerwerfen(_ name: String) {
        sperre.withLock { try? FileManager.default.removeItem(at: ordner.appendingPathComponent(name, isDirectory: false)) }
    }

    /// Eine eben angelegte Kopie der Sitzplandatei wieder fort — nur solange die Sitzplandatei selbst Byte für Byte so
    /// liegt wie die Kopie (RS-D1 Teil 3, E1888). Liefert, ob die Kopie entfernt wurde; weicht etwas ab oder lässt
    /// sich etwas nicht lesen, bleibt sie liegen. Gelesen wird gebunden wie jedes Lesen der Ablage (R86-05): nur eine
    /// reguläre Datei und nur bis zur Formgrenze — eine größere Kopie bleibt darum ebenfalls liegen, ebenso eine,
    /// die ein Verweis ist oder neben einem Verweis liegt (Z-BP7-01, wie `traegtFassungDavor`).
    @discardableResult
    func sitzplaeneKopieVerwerfen(_ name: String) -> Bool {
        kopieVerwerfenWennGleich(name, wie: sitzplaene)
    }

    /// Dasselbe für den Behälter der Lesezeichen (V-BP7-1, E1995): Die eben angelegte Kopie wieder fort, solange
    /// „lesezeichen.json“ Byte für Byte so liegt wie sie.
    @discardableResult
    func lesezeichenKopieVerwerfen(_ name: String) -> Bool {
        kopieVerwerfenWennGleich(name, wie: lesezeichen)
    }

    /// Eigener Name, damit kein Aufruf ohne das zweite Etikett still bei `kopieVerwerfen(_:)` landet, das ohne
    /// Vergleich entfernt (Z-BP7B-06).
    private func kopieVerwerfenWennGleich(_ name: String, wie datei: URL) -> Bool {
        guard gesperrt() == nil else { return false }
        return sperre.withLock {
            let kopie = ordner.appendingPathComponent(name, isDirectory: false)
            guard !istVerweis(kopie), !istVerweis(datei),
                  case .daten(let original) = bestand(datei, hoechstens: Ablage.formgrenze),
                  case .daten(let bewahrt) = bestand(kopie, hoechstens: Ablage.formgrenze),
                  original == bewahrt else { return false }
            return (try? FileManager.default.removeItem(at: kopie)) != nil
        }
    }

    // ── Altbestände: überschreiben, nie löschen ───────────────────────────
    // Löschen ließe den Klartext im Papierkorb liegen. Klartext ungeklärter Herkunft versiegelt die App seit 2.9.4 nicht
    // still (E1399); die Übersicht der Verschlüsselung nennt ihn und rät, ihn im Finder zu löschen.

    /// Was beim Versiegeln oder Entsiegeln der Nebendateien herauskam. Was
    /// übrig blieb, wird benannt — die Meldung soll nicht mehr versprechen, als
    /// auf der Platte liegt.
    struct Nebendateienbilanz: Sendable, Equatable {
        struct Uebrig: Sendable, Equatable {
            let name: String
            let grund: String
            /// Die Datei stammt aus einer neueren Fassung der App. Diese Fassung kann sie nie umstellen (ZR-BO9WX-09).
            var ausNeuererFassung = false

            /// Eine Datei, die sich nicht umstellen ließ, mit dem Grund aus dem Fehler.
            static func wegen(_ fehler: Error, name: String) -> Uebrig {
                Uebrig(name: name, grund: Nebendateienbilanz.grund(fehler),
                       ausNeuererFassung: (fehler as? Tresorfehler)?.art == .neuereFassung)
            }
        }
        var umgestellt: [String] = []
        var uebrig: [Uebrig] = []
        var vollstaendig: Bool { uebrig.isEmpty }
        var beschreibung: String {
            uebrig.map { "„\($0.name)“ (\($0.grund.ohneSchlusspunkt))" }.joined(separator: ", ")
        }

        /// Der Rat hinter der Liste, in der Meldung nach einem Übergang und beim Start (ZR-BO9WX-09). Im Ordner
        /// nachzusehen hilft bei einer Datei aus einer neueren Fassung nicht. Diese Fassung kann sie nie lesen und
        /// lässt sie liegen, wie sie ist (Altbestände: überschreiben, nie löschen). Ob eine neuere Fassung sie lesen
        /// kann, sagt der Rat nicht, denn bei einer Kopie, die mit einem früheren Schlüssel versiegelt ist, wäre das
        /// nicht sicher.
        var rat: String {
            let neuere = uebrig.filter(\.ausNeuererFassung).count
            var saetze: [String] = []
            if neuere > 0 {
                saetze.append("Diese Fassung der App kann " + (neuere == 1 ? "die Datei" : "die Dateien")
                              + " aus einer neueren Fassung nicht lesen und lässt sie unverändert liegen.")
            }
            if neuere < uebrig.count { saetze.append("Bitte im Ordner der Ablage nachsehen.") }
            return saetze.joined(separator: " ")
        }

        /// Der Grund einer übrigen Datei für die Klammer der Liste (R14). Bei einer Datei aus einer neueren Fassung
        /// kurz und ohne den Satz des Tresors („… bleibt unangetastet — bitte die App aktualisieren“), wie bei den
        /// Rettungskopien der Lesezeichen und Sitzpläne (E1821); sonst der Text des Systems.
        static func grund(_ fehler: Error) -> String {
            (fehler as? Tresorfehler)?.art == .neuereFassung ? "aus einer neueren Fassung der App"
                : fehler.localizedDescription
        }
    }

    /// Das Register dessen, was neben der Ablage versiegelt liegt und keinen
    /// eigenen Schreiber hat: die Vorgängerfassung, ihre gestempelten Kopien,
    /// die Rettungskopien der Planung (auch das Original vor ersetzten Kennungen,
    /// `planung-bereinigt-<Stempel>.json`, B102), der Lesezeichen und der Sitzpläne —
    /// darunter, was ein nicht vollendbarer Übergang beiseitelegte
    /// (`…-uebergang-<Stempel>.json`) und was er an Vorgängern hinterließ
    /// (`…-vorgaenger-<Stempel>.json`, E60). Jeder Wechsel der Hülle geht über
    /// diese Liste — nichts daneben wird von Hand nachgezogen; Klartext darin
    /// bleibt seit 2.9.4 liegen, außer beim Einschalten (E1399, E1403).
    /// Ein Ordner, der sich nicht lesen lässt, ist ein Fehler, keine leere Liste. Ein Ordner, den es noch nicht gibt,
    /// hat nichts daneben: Vor dem ersten Schreiben auf einem neuen Mac meldete die Übernahme sonst den Ordner selbst
    /// als Rest „Ordner nicht lesbar“ (N2 a, E1894).
    func nebendateien() throws -> [URL] {
        var status = stat()
        if lstat(ordner.path, &status) != 0, errno == ENOENT { return [] }
        let namen = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        return namen.filter {
            $0.hasSuffix(".json") && ($0.hasPrefix("planung-vorher") || $0.hasPrefix("planung-beschaedigt-")
                                      || $0.hasPrefix("planung-uebergang-") || $0.hasPrefix("planung-vorgaenger-")
                                      || $0.hasPrefix("planung-bereinigt-")
                                      || $0.hasPrefix("lesezeichen-") || $0.hasPrefix("sitzplaene-")
                                      // Rettungskopien der Lernendenverwaltung (v80, E278).
                                      || $0.hasPrefix("lernende-") || $0.hasPrefix("archiv-"))
        }.sorted().map { ordner.appendingPathComponent($0, isDirectory: false) }
    }

    /// Die Dateien, die diese App beim Namen führt — die festen außer `planung.json` (E1410) und das Register
    /// (`nebendateien`) —, soweit sie nicht leer und kein Behälter sind (E1549): Klartext und auch, was der Leser nicht
    /// deuten kann, etwa eine beschädigte Rettungskopie. Bis 2.9.5 zählte nur, was er als Klartext deutet; leere zählen
    /// weiter nicht (E1404, E1406: Z-BL8b-09). Was die Rückfrage zu den Rettungskopien nennt (`klartextImRegister`),
    /// nennt auch die Übersicht (E1553). Umgekehrt gilt es nicht: Die Rückfrage lässt die festen Dateien und die Fassung
    /// davor aus, seit 2.9.8 auch einen symbolischen Verweis, dem diese Liste folgt (A104-01, E1866).
    /// Bei verschlüsselter Ablage liegt dort, was nach E1399 nicht still versiegelt wird — etwa die Rettungskopie nach
    /// F-23.3 — und was eine Übernahme liegen ließ (E1543). Nur lesend; ein Behälter, auch unter fremdem Schlüssel oder
    /// einer, den der Leser abweist, und was sich nicht einsehen lässt, zählen nicht;
    /// Unterordner und fremde Namen auch nicht. Ein Ordner, der sich nicht lesen lässt, ergibt die festen Dateien allein.
    func unverschluesselteDateien() -> [String] {
        var gesehen = Set<String>()
        // Ohne `planung.json` (E1410, Z-BL8c-05, gemessen): Die laufende Sitzung ersetzt sie beim nächsten Sichern; ein
        // hingelegter Klartext steht danach als Fassung davor in der Liste.
        return ([vorherigeFassung, lesezeichen, sitzplaene, lernende, archiv] + ((try? nebendateien()) ?? []))
            .filter { url in
                // Jedes Mal von der Platte gelesen, gebunden wie jedes Lesen der Ablage — eine erst leere, dann
                // beschriebene Datei bleibt so nicht verschwiegen (Z-BL8c-01). Was sich nicht lesen lässt oder die
                // Grenze übersteigt, zählt nicht: Es steht nicht fest, dass es unverschlüsselt ist.
                guard gesehen.insert(url.lastPathComponent).inserted,
                      case .daten(let roh) = Ablage.gebundenLesen(url, hoechstens: Ablage.formgrenze) else { return false }
                return !roh.isEmpty && !Tresor.istBehaelter(roh)
            }
            .map(\.lastPathComponent).sorted()
    }

    /// Welche der genannten Dateien im Ordner der Ablage sich nicht lesen lassen: nicht leer, kein Behälter und kein
    /// Klartext, den die App deuten kann — ein abgeschnittener Behälter etwa. Nur für den Wortlaut von Rückfrage und
    /// Übersicht (A1 d, W1, E1858): Was sich versiegeln lässt und was die Übersicht nennt, entscheidet es nicht.
    func nichtDeutbar(_ namen: [String], hoechstens grenze: Int = Ablage.formgrenze) -> Set<String> {
        Set(namen.filter { name in
            guard case .daten(let roh) = Ablage.gebundenLesen(ordner.appendingPathComponent(name, isDirectory: false),
                                                              hoechstens: grenze), !roh.isEmpty else { return false }
            return Tresor.deuten(roh) == .undeutbar
        })
    }

    /// Der Grund in einer Bilanz, wenn sich der Ordner der Ablage nicht lesen lässt (A16, E1874): ohne Doppelpunkt und
    /// ohne den Text des Systems, damit er in der Klammer einer Liste stehen kann (R1a-03). Bis 2.9.7 hieß es „Ordner
    /// nicht lesbar: ‹Systemtext›“.
    static let ordnerUnlesbarGrund = "der Ordner der Ablage lässt sich nicht lesen"

    /// Eine Nebendatei, gebunden gelesen wie die Ablage selbst — oder der
    /// Grund, warum nicht: zu groß oder keine reguläre Datei heißt übrig, nie gelesen.
    private func nebendatei(_ url: URL, hoechstens grenze: Int) throws -> Data {
        switch bestand(url, hoechstens: grenze) {
        case .daten(let roh): return roh
        case .keine: throw Lesefehler(text: "nicht mehr da")
        case .zuGross(let groesse): throw Lesefehler(text: "mit \(groesse / 1024 / 1024) MB ungewöhnlich groß, nicht gelesen")
        case .unlesbar(let fehler): throw fehler
        }
    }

    /// Versiegelt die Behälter des Registers unter `tresor` neu, an Ort und Stelle —
    /// das Nachholen beim Start: ein Behälter unter einer älteren Hülle. **Klartext
    /// nie** (E1399): Was neben einer versiegelten Ablage im Klartext liegt, stammt
    /// nicht nachweislich vom Nutzer — fremd hingelegt oder eine Rettungskopie;
    /// auch eigene Reste („übrig“ beim Einschalten, ein abgebrochener Übergang)
    /// bleiben liegen, als Grenze vermerkt (R100-W1-01, E1423). Unter seinem Schlüssel versiegelt, lüde er, in
    /// `planung.json` umbenannt, still (gemessen 27.11.2026, 12:55 und 13:06).
    /// Er bleibt, wie er ist, und zählt nicht — außer er lässt sich nicht lesen (dann
    /// übrig wie jede Datei, Z-BL8b-11). Mit `nurAbweichende` bleibt liegen,
    /// was schon Schlüssel und Hülle der Sitzung trägt — und nur das: Ein Behälter
    /// unter fremdem Schlüssel oder älterer Hülle wird angefasst und, wenn er sich
    /// nicht öffnen lässt, als übrig gezählt.
    /// (Der frühere Name `nurKlartext` versprach mehr Ruhe, als der Schalter
    /// hält — N52-03.) Kein Fehler wird verschluckt: Jede Datei, die nicht
    /// umgestellt wurde, steht in der Bilanz. Die Übergänge selbst schreiben
    /// nicht hier — sie nehmen die Nebendateien in ihre Generation
    /// (`generationErzeugen`); und solange einer offen ist, wird hier nichts
    /// angefasst (E62).
    @discardableResult
    func altbestaendeVersiegeln(mit tresor: Tresor, nurAbweichende: Bool = false,
                                hoechstens grenze: Int) -> Nebendateienbilanz {
        if let grund = gesperrt() {
            var gesperrteBilanz = Nebendateienbilanz()
            gesperrteBilanz.uebrig.append(.init(name: ordner.lastPathComponent, grund: grund))
            return gesperrteBilanz
        }
        return sperre.withLock {
            var bilanz = Nebendateienbilanz()
            let dateien: [URL]
            do { dateien = try nebendateien() } catch {
                bilanz.uebrig.append(.init(name: ordner.lastPathComponent, grund: Ablage.ordnerUnlesbarGrund))
                return bilanz
            }
            for url in dateien {
                let name = url.lastPathComponent
                do {
                    let roh = try nebendatei(url, hoechstens: grenze)
                    guard Tresor.istBehaelter(roh) else { continue }  // E1399: Klartext nie still versiegeln
                    if nurAbweichende, let kopf = try? Tresor.kopfLesen(roh),
                       tresor.passt(zu: kopf), tresor.huelleGleich(kopf, ziel: .ablage) { continue }
                    guard let neu = try umgestellt(roh, name: name, neu: tresor, alter: nil) else { continue }
                    try neu.write(to: url, options: [.atomic])
                    bilanz.umgestellt.append(name)
                } catch {
                    bilanz.uebrig.append(.wegen(error, name: name))
                }
            }
            return bilanz
        }
    }

    // ── Die Generation eines Übergangs (E47) ──────────────────────────────
    // Nichts wird hier geschrieben: Die Inhalte gehen als Zwillinge an den
    // Übergangsdienst, der sie neben die Originale legt und nach der Marke
    // einsetzt.

    /// Die Ablage unter `tresor` (Klartext bei `nil`), wie `schreiben` sie
    /// hinlegte — als Data, ohne zu schreiben. Über `grenze`: `Schreibfehler`.
    func planungErzeugen(_ daten: Data, tresor: Tresor?, hoechstens grenze: Int) throws -> Data {
        let auszuschreiben = try tresor.map { try $0.versiegeln(daten, inhalt: .planung, ziel: .ablage) } ?? daten
        guard auszuschreiben.count <= grenze else {
            throw Schreibfehler(groesse: auszuschreiben.count, grenze: grenze)
        }
        return auszuschreiben
    }

    /// Eine Datei unter dem neuen Schutz: Ein Behälter wird mit `neu` oder
    /// `alter` geöffnet und unter `neu` neu versiegelt, Klartext versiegelt;
    /// beim Aufheben (`neu == nil`) kommt ein Behälter in den Klartext, und
    /// Klartext bleibt, wie er ist (`nil`: nichts zu tun).
    private func umgestellt(_ roh: Data, name: String, neu: Tresor?, alter: Tresor?) throws -> Data? {
        if Tresor.istBehaelter(roh) {
            let kopf = try Tresor.kopfLesen(roh)
            let oeffner: Tresor
            if let neu, neu.passt(zu: kopf) {
                oeffner = neu
            } else if let alter, alter.passt(zu: kopf) {
                oeffner = alter
            } else {
                throw Tresorfehler(art: .falscherSchluessel, text: "mit einem anderen Schlüssel versiegelt")
            }
            let klartext = try oeffner.oeffnen(kopf: kopf)
            guard let neu else { return klartext }
            return try neu.versiegeln(klartext, inhalt: Tresor.Inhalt(rawValue: kopf.inhalt) ?? .rohdaten, ziel: .ablage)
        }
        guard let neu else { return nil }
        // Die Fassungen davor (auch gestempelt) und das Original vor ersetzten Kennungen sind Planungen — ⌘O
        // öffnet sie auch versiegelt (Z-AV7-05, I1-01).
        let inhalt: Tresor.Inhalt = name.hasPrefix("planung-vorher") || name.hasPrefix("planung-bereinigt-") ? .planung : .rohdaten
        return try neu.versiegeln(roh, inhalt: inhalt, ziel: .ablage)
    }

    /// Die Nebendateien des Registers und die Vorgängerfassung für die
    /// Generation eines Übergangs: je Name der Inhalt unter `neu` (Klartext
    /// bei `nil`). Die Vorgängerfassung entsteht aus der Ablage selbst — so,
    /// wie `schreiben` sie beim nächsten Schreiben fortschriebe —, sofern eine
    /// `planung.json` liegt. Was nicht umzustellen ist (fremder Schlüssel,
    /// unlesbar, zu groß), bleibt außerhalb der Generation und steht in der
    /// Bilanz; Klartext beim Aufheben braucht nichts.
    /// `klartextBleibt` (E1543): Der Übergang nimmt eine Planung in eine Ablage ohne eigene. Klartext im Register stammt
    /// dann nicht aus ihr — er bleibt liegen wie neben einer versiegelten Ablage, und der Nutzer entscheidet danach.
    func generationErzeugen(neu: Tresor?, alter: Tresor?, hoechstens grenze: Int, klartextBleibt: Bool = false)
        -> (dateien: [String: Data], bilanz: Nebendateienbilanz) {
        sperre.withLock {
            var dateien: [String: Data] = [:]
            var bilanz = Nebendateienbilanz()
            var quellen: [(name: String, url: URL)]
            do {
                quellen = try nebendateien().map { ($0.lastPathComponent, $0) }
            } catch {
                bilanz.uebrig.append(.init(name: ordner.lastPathComponent, grund: Ablage.ordnerUnlesbarGrund))
                return ([:], bilanz)
            }
            let vorher = vorherigeFassung.lastPathComponent
            if FileManager.default.fileExists(atPath: datei.path) {
                quellen.removeAll { $0.name == vorher }
                quellen.append((vorher, datei))
            }
            for (name, url) in quellen {
                // Beim Aufheben bleiben die Rettungskopien der Lernendendaten versiegelt, wo sie liegen: Das Aufheben
                // löscht sie nach der Rückfrage (E278); entsiegelt standen sie bis 2.9.2 bis dahin im Speicher und
                // kämen auf die Platte, wenn das zweite Lesen des Ordners scheiterte (F-12).
                if neu == nil, name.hasPrefix("lernende-") || name.hasPrefix("archiv-") { continue }
                do {
                    let roh = try nebendatei(url, hoechstens: grenze)
                    // E1399: Ist die Ablage schon versiegelt (`alter`), stammt Klartext daneben nicht nachweislich vom
                    // Nutzer — ein Wechsel des Schutzes versiegelt ihn nicht still, er bleibt, wie er ist. Beim Einschalten
                    // (`alter == nil`) ist es die eigene, bis dahin unverschlüsselte Ablage — die wird versiegelt.
                    // Ebenso bei der Übernahme in eine Ablage ohne eigene Planung (`klartextBleibt`, E1543).
                    if alter != nil || klartextBleibt, !Tresor.istBehaelter(roh) { continue }
                    guard let neuerInhalt = try umgestellt(roh, name: name, neu: neu, alter: alter) else { continue }
                    dateien[name] = neuerInhalt
                    bilanz.umgestellt.append(name)
                } catch {
                    bilanz.uebrig.append(.wegen(error, name: name))
                }
            }
            return (dateien, bilanz)
        }
    }

    /// Was im Register im Klartext liegt (E1543) — nach der Regel der Generation: kein Behälter, auch wenn der Leser die
    /// Datei nicht deuten kann. Ohne leere Dateien, wie in der Übersicht (E1406), und ohne die Fassung davor: Über
    /// `planung-vorher.json` geht das nächste Sichern. Nur lesend; was sich nicht lesen lässt, zählt nicht. Ein Verweis
    /// zählt auch nicht: „Versiegeln“ ersetzte sonst den Verweis durch einen Behälter, und sein Ziel bliebe im Klartext
    /// (A104-01, F100-09).
    func klartextImRegister(hoechstens grenze: Int) -> [String] {
        sperre.withLock {
            let vorher = vorherigeFassung.lastPathComponent
            return ((try? nebendateien()) ?? []).filter { url in
                guard url.lastPathComponent != vorher, !istVerweis(url),
                      let roh = try? nebendatei(url, hoechstens: grenze) else { return false }
                return !roh.isEmpty && !Tresor.istBehaelter(roh)
            }.map(\.lastPathComponent)
        }
    }

    /// Versiegelt die genannten Dateien des Registers unter `tresor`, an Ort und Stelle — nur auf die Antwort des Nutzers
    /// (E1543, E1547). Angefasst wird nur, was im Register steht und noch im Klartext liegt; die Fassung davor nie. Was
    /// sich nicht versiegeln ließ, steht als übrig in der Bilanz. Solange ein Übergang offen ist, wird nichts
    /// angefasst (E62) — dann steht jede genannte Datei mit diesem Grund in der Bilanz.
    func klartextImRegisterVersiegeln(_ namen: [String], mit tresor: Tresor, hoechstens grenze: Int) -> Nebendateienbilanz {
        if let grund = gesperrt() {
            var gesperrteBilanz = Nebendateienbilanz()
            gesperrteBilanz.uebrig = namen.map { .init(name: $0, grund: grund) }
            return gesperrteBilanz
        }
        return sperre.withLock {
            var bilanz = Nebendateienbilanz()
            // Lässt sich der Ordner nicht lesen, steht nicht fest, dass die Dateien fort sind (RS-B6, A16): Jede genannte
            // bleibt übrig, mit diesem Grund statt „nicht mehr da“.
            guard let liegend = try? nebendateien() else {
                bilanz.uebrig = namen.map { .init(name: $0, grund: Ablage.ordnerUnlesbarGrund) }
                return bilanz
            }
            // Ohne Verweise (A104-01): Liegt inzwischen einer unter dem Namen, ist die genannte Datei nicht mehr da.
            let register = Set(liegend.filter { !istVerweis($0) }.map(\.lastPathComponent))
                .subtracting([vorherigeFassung.lastPathComponent])
            for name in namen {
                guard register.contains(name) else {
                    bilanz.uebrig.append(.init(name: name, grund: "nicht mehr da"))
                    continue
                }
                let url = ordner.appendingPathComponent(name, isDirectory: false)
                do {
                    let roh = try nebendatei(url, hoechstens: grenze)
                    // Inzwischen versiegelt oder geleert: nichts zu tun. Eine leere Datei würde sonst zum Behälter
                    // ohne Inhalt (F103-08 (3)); leere zählen auch in der Rückfrage nicht.
                    guard !roh.isEmpty, !Tresor.istBehaelter(roh) else { continue }
                    // Immer als Rohdaten (V6, E1851): Den Inhalt „Planung“ trägt nur, was die App selbst als Planung
                    // geschrieben hat. Bis 2.9.7 bekam ihn hier auch Klartext unter dem Namen einer Fassung davor, und
                    // in `planung.json` umbenannt lud der nächste Start ihn (F103-01). Das Einschalten bleibt (E1403).
                    let versiegelt = try tresor.versiegeln(roh, inhalt: .rohdaten, ziel: .ablage)
                    try versiegelt.write(to: url, options: [.atomic])
                    bilanz.umgestellt.append(name)
                } catch {
                    bilanz.uebrig.append(.wegen(error, name: name))
                }
            }
            return bilanz
        }
    }
}

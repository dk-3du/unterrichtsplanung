// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Wo ein Druck- oder Dateidialog aufgeht (E114–E116, v61).
///
/// **Der Befund.** Der Druckdialog des Sitzplan-Editors ging als freies
/// Fenster über dem Blatt auf — gemessen: Fensterebene 8, Rahmen 780 × 941
/// über einem Blatt von 1000 × 720, 32–38 ms auf dem Schirm, bevor er
/// gezeichnet war; sein durchscheinender Rand lag auf zwei verschieden hellen
/// Untergründen und flackerte. Dasselbe galt für jeden Sichern- und
/// Öffnen-Dialog aus einem Blatt.
///
/// **Die Regel.** Eine, nicht eine Liste von Aufrufstellen: Ist das
/// Schlüsselfenster ein Blatt, wird der Dialog ein **Bogen an diesem Blatt**;
/// sonst wird er ein **Bogen am Hauptfenster** (seit 2.9.8, HP7-03, E2024).
/// Bis 2.9.7 stand er dort als freies Fenster: Er wanderte nicht mit dem
/// Fenster der Planung, und hinter ihm waren die Menüpunkte der App grau
/// (HP7-01). Frei steht er nur noch als Netz, wenn kein Hauptfenster einen
/// Bogen tragen kann. Dieselben Funktionen dienen beiden Seiten — die Kursdatei wird
/// aus dem Klassen-Blatt und aus der Kurszelle gewählt, ⌘P trifft den
/// Sitzplan-Editor über die Menüleiste —, darum entscheidet der Ort zur
/// Laufzeit, nicht der Aufrufer.
///
/// **Das Ziel ist das oberste Blatt der Kette.** Wenn der Dialog aufgeht, kann
/// eine Rückfrage — selbst ein Bogen — noch auf dem Blatt liegen. Die Rückfragen
/// der App, deren Knopf einen Dialog öffnet, warten seit 2.9.8 ihr Schließen ab
/// (E2088). Von `keyWindow` aus wird über
/// `sheetParent` aufgestiegen, bis der Elternteil selbst keinen mehr hat: Das
/// ist das Blatt, an dem der Nutzer arbeitet, und der Elternteil ohne
/// Elternteil ist das Hauptfenster.
///
/// **Rückrufe, nie anwendungsmodal am Bogen (E115).** Die Form der
/// abgewickelten 1.6.1 — `beginSheetModal` und dazu `NSApp.runModal(for:)`,
/// damit die Aufrufstellen synchron bleiben — ließ den Sichern-Dialog zweimal
/// am Bildschirm stehen. Hier bekommt jeder Dialog einen Abschluss: am Blatt
/// über `beginSheetModal(for:completionHandler:)`, ohne Blatt ebenso am
/// Hauptfenster. Nur das Netz ohne Hauptfenster läuft über `runModal()` mit
/// sofortigem Abschluss.
@MainActor
enum Dialogort {

    enum Weg: Equatable {
        /// Als Bogen an diesem Blatt.
        case bogen(NSWindow)
        /// Kein Blatt hat die Eingabe: als Bogen am Hauptfenster (seit 2.9.8, HP7-03) — frei nur ohne Hauptfenster.
        case ohneBlatt
    }

    /// Der Weg für ein Schlüsselfenster. `elternVon` ist im Betrieb
    /// `sheetParent`; die Prüfungen stellen die Kette selbst — AppKit hängt
    /// im Prüfziel keine Bögen an.
    static func weg(fuer schluessel: NSWindow?,
                    elternVon: (NSWindow) -> NSWindow? = { $0.sheetParent }) -> Weg {
        guard var blatt = schluessel, var eltern = elternVon(blatt) else { return .ohneBlatt }
        while let darueber = elternVon(eltern) {
            blatt = eltern
            eltern = darueber
        }
        return .bogen(blatt)
    }

    /// Wie viele Dialoge gerade frei stehen (`runModal()`, `run()`) — seit 2.9.8
    /// nur noch das Netz ohne Hauptfenster (HP7-03). Hinter ihnen läuft die Hauptschleife im Modalmodus weiter —
    /// und mit ihr jede Aufgabe des Hauptakteurs, auch die Übernahme nach dem
    /// Aufwachen (am Lauf gemessen, v76). Das gilt für einen Dialog, den die
    /// Ereignisschleife öffnet (Menü, Knopf, Zeitgeber). Öffnet ihn eine Aufgabe
    /// des Hauptakteurs selbst, läuft dahinter keine weitere, bis er schließt
    /// (gemessen am 12.12.2026, Z-BP7B-08). Die Übernahme wartet darum auf null
    /// (B64, E227); ein Bogen am Blatt braucht das nicht, dort ist das Blatt offen.
    private(set) static var freieDialoge = 0

    /// Wie viele Dialoge des Systems gerade als Bogen am Hauptfenster hängen (seit 2.9.8, HP7-03, E2024). Solange
    /// einer hängt, zählt er wie ein offenes Blatt (`Planungsspeicher.dialogOffen`): Die Menübefehle der App greifen
    /// nicht ins Raster, und ⌘X, ⌘C, ⌘V und ⌘A gehen an den Dialog. Ohne diese Sperre wählte ⌘A hinter dem Dialog das
    /// Raster aus, und ⌘N legte ein Blatt hinter ihn (an einer Versuchskopie gemessen am 12.12.2026). Ein Bogen an
    /// einem Blatt zählt hier nicht, dort ist das Blatt offen.
    private(set) static var systemboegen = 0

    /// Dialoge des Systems aus dem Hauptfenster, als Bogen oder frei: Hinter ihnen warten Meldungen und Ansagen.
    static var systemdialoge: Int { freieDialoge + systemboegen }

    /// Wie viele Dialoge des Systems gerade als Bogen an einem Blatt hängen (seit 2.9.8, R104-W1a-02, E2064). Am
    /// Sitzplan-Editor und am Blatt „Lernende“ (E2089) ruht dahinter der Verlauf des Blatts, wie der Verlauf der Planung
    /// hinter einem Bogen am Hauptfenster (E2043): Bis dahin nannte das Menü dort weiter einen Schritt, und am Druckdialog nahm „Widerrufen“
    /// ihn zurück (am Fenster gemessen am 13.12.2026, Gegenprobe G1230). `systemboegen` zählt diese Bögen nicht, dort
    /// ist das Blatt offen.
    private(set) static var blattboegen = 0

    /// Das Blatt, an dem der zuletzt gezählte Bogen hängt. Im Prüfziel hängt AppKit keinen an, dort gilt der Zähler allein.
    private static weak var blattbogenTraeger: NSWindow?
    private static var blattbogenTraegerGemerkt = false

    /// Ein Bogen an einem Blatt, gezählt, solange er hängt: `blattbogenAuf(an:)` vor dem Anhängen, `blattbogenZu()` in
    /// seinem Abschluss. Nicht `private`: Die Prüfungen stellen den Bogen damit nach, ohne Blatt.
    static func blattbogenAuf(an blatt: NSWindow? = nil) {
        blattboegen += 1
        blattbogenTraeger = blatt
        blattbogenTraegerGemerkt = blatt != nil
    }

    /// Ein zweiter Abschluss zum selben Bogen zählt nicht unter null.
    static func blattbogenZu() {
        guard blattboegen > 0 else { return }
        blattboegen -= 1
        if blattboegen == 0 {
            blattbogenTraeger = nil
            blattbogenTraegerGemerkt = false
        }
    }

    /// Hängt gerade ein Dialog des Systems an einem Blatt? Gezählt und, wo ein Blatt gemerkt ist, wirklich angehängt:
    /// Bliebe der Zähler je stehen, ohne dass etwas hängt, ruhte der Verlauf des Blatts sonst weiter (wie E2044,
    /// RR-BP7C-02; der Rückruf nach einem Druck auf einen echten Drucker ist nicht gemessen).
    static var blattbogenHaengt: Bool {
        guard blattboegen > 0 else { return false }
        guard blattbogenTraegerGemerkt else { return true }
        return blattbogenTraeger?.attachedSheet != nil
    }

    /// Ein Bogen am Hauptfenster, gezählt, solange er hängt: `systembogenAuf()` vor dem Anhängen, `systembogenZu()` in
    /// seinem Abschluss. Nicht `private`: Die Prüfungen stellen den Bogen damit nach, AppKit hängt im Prüfziel keinen an.
    static func systembogenAuf() {
        systemboegen += 1
        vorDemBogen?()
    }

    /// Bevor ein Dialog des Systems als Bogen ans Hauptfenster kommt: beendet, was kein Blatt über sich verträgt — die
    /// Tour (E2042). Für ein Blatt tut das die Oberfläche an `dialogOffen`, für den Bogen ist `dialogOffen` nicht
    /// beobachtet. Gesetzt vom Anwendungsdelegaten.
    static var vorDemBogen: (@MainActor () -> Void)?

    /// Ein zweiter Abschluss zum selben Bogen zählt nicht unter null.
    static func systembogenZu() {
        guard systemboegen > 0 else { return }
        systemboegen -= 1
        if systemdialoge == 0 { nachDemSchliessen?() }
    }

    /// Nach dem Schließen des letzten Dialogs des Systems aus dem Hauptfenster, als Bogen oder frei: holt nach, was
    /// gewartet hat — jede Bedingung braucht ihren Anstoß (B62). Gesetzt vom
    /// Anwendungsdelegaten.
    static var nachDemSchliessen: (@MainActor () -> Void)?

    /// Ein freier Dialog, gezählt, solange er steht.
    static func frei<T>(_ zeigen: () -> T) -> T {
        freieDialoge += 1
        defer {
            freieDialoge -= 1
            if systemdialoge == 0 { nachDemSchliessen?() }
        }
        return zeigen()
    }

    /// Der Weg, den ein Dialog jetzt nähme. Ohne Anwendung (im Prüfziel gibt
    /// es kein `NSApp`) hat kein Blatt die Eingabe — `NSApp` ist implizit entpackt und wäre
    /// dort ein Absturz.
    static var aktuell: Weg { weg(fuer: (NSApp as NSApplication?)?.keyWindow) }

    /// Das Fenster der Planung, wenn es jetzt einen Bogen tragen kann: sichtbar oder im Dock, selbst kein Bogen und
    /// kein Panel, ohne Bogen. Liegt es im Dock, nennt AppKit kein Hauptfenster (`mainWindow` ist `nil`, gemessen am
    /// 12.12.2026) — dann das Fenster, das dort liegt.
    static var hauptfenster: NSWindow? {
        guard let app = NSApp as NSApplication? else { return nil }
        func traegt(_ fenster: NSWindow) -> Bool { fenster.sheetParent == nil && !(fenster is NSPanel) }
        let fenster = app.mainWindow.flatMap { traegt($0) ? $0 : nil }
            ?? app.windows.first { $0.isVisible && $0.canBecomeMain && traegt($0) }
            ?? app.windows.first { $0.isMiniaturized && traegt($0) }
        guard let fenster, fenster.isVisible || fenster.isMiniaturized, fenster.attachedSheet == nil else { return nil }
        return fenster
    }

    /// Hängt einen Dialog des Systems als Bogen ans Hauptfenster und zählt ihn (HP7-03). Liegt das Fenster im Dock,
    /// kommt es erst hervor (E2032): höchstens zwei Sekunden. Liegt es dann noch im Dock oder trägt es inzwischen einen
    /// anderen Bogen, hängt nichts an: Der Bogen verhallte, und der Zähler bliebe stehen (B107, Z-BP7C-07) — der Zähler
    /// geht zurück, mit Ton, und `sonst` schließt ab wie nach „Abbrechen“. Gezählt wird ab sofort — in der Lücke soll
    /// kein Menübefehl ein Blatt ans Fenster legen. `false`: Kein Hauptfenster kann einen Bogen tragen, der Aufrufer
    /// nimmt das Netz.
    private static func alsBogenAmHauptfenster(_ anhaengen: @escaping @MainActor (NSWindow) -> Void,
                                               sonst: @escaping @MainActor () -> Void) -> Bool {
        guard let haupt = hauptfenster else { return false }
        systembogenAuf()
        guard haupt.isMiniaturized else {
            anhaengen(haupt)
            return true
        }
        haupt.deminiaturize(nil)
        Task { @MainActor in
            var versuche = 0
            while !haupt.isVisible, versuche < 40 {
                try? await Task.sleep(for: .milliseconds(50))  // E561: Zeitgeber (AppKit) — warten, bis das Fenster aus dem Dock zurück ist (E2032)
                versuche += 1
            }
            guard haupt.isVisible, haupt.attachedSheet == nil else {
                systembogenZu()
                ton()
                sonst()
                return
            }
            anhaengen(haupt)
        }
        return true
    }

    /// Hat ein Öffnen- oder Sichern-Dialog die Eingabe (E2033)? Er läuft in einem eigenen Prozess: Sein Namensfeld
    /// ist kein Feldeditor dieser App, und ⌘Z und ⇧⌘Z erreichen es nur als `undo:` und `redo:` über die
    /// Verantwortungskette (`Befehle.widerrufen()`). Die Regel gilt am Hauptfenster wie an einem Blatt. Für den
    /// Druckdialog ist sie nicht gemessen und gilt dort nicht.
    static func dateidialogVorn(_ schluessel: NSWindow? = (NSApp as NSApplication?)?.keyWindow) -> Bool {
        schluessel is NSSavePanel
    }

    /// Ein Sichern- oder Öffnen-Dialog (`NSOpenPanel` erbt von `NSSavePanel`):
    /// am Blatt als Bogen mit Abschluss, ohne Blatt als Bogen am Hauptfenster
    /// (seit 2.9.8, HP7-03). Nur im Netz ohne Hauptfenster steht er frei — dann
    /// kommt der Abschluss sofort, noch aus diesem Aufruf heraus.
    static func zeigen(_ dialog: NSSavePanel,
                       _ abschluss: @escaping @MainActor (NSApplication.ModalResponse) -> Void) {
        switch aktuell {
        case .bogen(let blatt):
            Task { @MainActor in
                await bogenFrei(blatt)
                if Ablage.istPruefstand, let probe = inDerLuecke { await probe(blatt) }
                // Noch belegt: Der Bogen verhallte und ließe sein Zusatzfenster verwaist stehen (B107,
                // E459); in der Lücke gegangen: Er hinge am schließenden Blatt (G2-01) — dann nichts, mit Ton,
                // und der Abschluss sagt „abgebrochen“. Das Zusatzfenster steht schon, seit das Zusatzfeld
                // gesetzt ist; erst ein leeres Zusatzfeld nimmt es fort (gemessen: `close`, `cancel` und
                // `orderOut` am Dialog lassen es stehen).
                guard anhaengbar(belegt: blatt.attachedSheet != nil, sichtbar: blatt.isVisible,
                                 amHauptfenster: blatt.sheetParent != nil) else {
                    dialog.accessoryView = nil
                    ton()
                    abschluss(.cancel)
                    return
                }
                breiteAngleichen(dialog, an: blatt)
                // Gezählt, solange er hängt (E2064). Erst der Zähler, dann der Abschluss, wie am Hauptfenster.
                blattbogenAuf(an: blatt)
                dialog.beginSheetModal(for: blatt) { antwort in
                    blattbogenZu()
                    abschluss(antwort)
                }
            }
        case .ohneBlatt:
            let amFenster = alsBogenAmHauptfenster { haupt in
                breiteAngleichen(dialog, an: haupt)
                dialog.beginSheetModal(for: haupt) { antwort in
                    // Erst der Zähler, dann der Abschluss: Eine Meldung aus dem Abschluss wäre sonst nicht zu sehen
                    // (`Planungsspeicher.meldungZuSehen`) — dieselbe Reihenfolge wie im Netz.
                    systembogenZu()
                    abschluss(antwort)
                }
            } sonst: {
                // Wie am Blatt: Das Zusatzfenster stünde sonst verwaist (B107, E459).
                dialog.accessoryView = nil
                abschluss(.cancel)
            }
            if !amFenster { abschluss(frei { dialog.runModal() }) }
        }
    }

    /// Darf ein Dialog jetzt als Bogen an `blatt` hängen? Nach dem Warten auf ein freies Blatt (B107) kann es noch
    /// belegt sein — oder in der Lücke gegangen sein (G2-01): nicht mehr sichtbar, nicht mehr am Hauptfenster. Rein
    /// entschieden, damit prüfbar (E784).
    nonisolated static func anhaengbar(belegt: Bool, sichtbar: Bool, amHauptfenster: Bool) -> Bool {
        !belegt && sichtbar && amHauptfenster
    }

    /// Nur im Prüfstand gesetzt: läuft in der Lücke zwischen dem freien Blatt und dem Anhängen — der Prüfweg
    /// schließt dort das Blatt (G2-01, E784). Im Betrieb nie gesetzt.
    static var inDerLuecke: (@MainActor (NSWindow) async -> Void)?

    /// Ein Fenster trägt genau einen Bogen. Geht der Dialog aus der Antwort auf
    /// eine Rückfrage auf, die ohne `nachDemSchliessen` gestellt ist, hängt die
    /// Rückfrage in diesem Augenblick noch am Blatt (die Rückfragen der App warten
    /// seit E2088 ihr Schließen ab, das Warten hier ist das Netz) — ein zweiter
    /// `beginSheetModal` verhallte dann (am gebauten Paket gemessen: kein Bogen,
    /// nur das verwaiste Zusatzfenster des Sichern-Dialogs). Also erst warten,
    /// bis das Blatt frei ist; länger als zwei Sekunden nie — ist es dann noch
    /// belegt, hängen `zeigen` und `drucken` nichts an (B107).
    private static func bogenFrei(_ blatt: NSWindow) async {
        var versuche = 0
        while blatt.attachedSheet != nil, versuche < 40 {
            try? await Task.sleep(for: .milliseconds(50))  // E561: Zeitgeber (AppKit) — warten, bis das Blatt frei ist (B107)
            versuche += 1
        }
    }

    // Ein Öffnen- oder Sichern-Dialog kommt mit der Breite, die zuletzt von Hand
    // gezogen wurde (gemerkt unter `NSNavPanelExpandedSizeForOpenMode` bzw.
    // `…ForSaveMode`, Vorgabe 924 Punkt) — beim Nutzer um 1370, weit über jedem
    // Blatt (E627). `zeigen` setzt ihn darum vor dem Anhängen auf die Breite des
    // Blatts (`bogenbreite`), nie unter seine Mindestbreite: Die ist 924 (am
    // gebauten Paket gemessen, --dialogtest, E627). Schmalere Blätter — etwa
    // „Neue Planung“ (720; ⌘K misst seit v95 980, E1136) — überragt er darum weiter
    // beidseitig zentriert: das Verhalten des Systems für jeden Bogen, der
    // breiter ist als sein Fenster, und kein freies Fenster. Er hängt, er
    // flackert nicht. Benannt, nicht bekämpft.

    /// Wie breit ein Öffnen- oder Sichern-Dialog als Bogen an einem Blatt sein soll (E627) — seit 2.9.8 ebenso am
    /// Hauptfenster (HP7-03): nicht breiter als das
    /// Blatt — er kommt mit der Breite, die zuletzt von Hand gezogen wurde, und stünde sonst weit über —, nie
    /// schmaler als seine Mindestbreite. Rein gerechnet, damit prüfbar.
    nonisolated static func bogenbreite(dialog: CGFloat, mindest: CGFloat, blatt: CGFloat) -> CGFloat {
        max(mindest, min(dialog, blatt))
    }

    /// Vor dem Anhängen auf die Bogenbreite (E627); die Höhe bleibt, der Rahmen bleibt mittig.
    private static func breiteAngleichen(_ dialog: NSSavePanel, an blatt: NSWindow) {
        let breite = bogenbreite(dialog: dialog.frame.width, mindest: dialog.minSize.width, blatt: blatt.frame.width)
        guard breite < dialog.frame.width - 0.5 else { return }
        var rahmen = dialog.frame
        rahmen.origin.x += (rahmen.width - breite) / 2
        rahmen.size.width = breite
        dialog.setFrame(rahmen, display: false)
    }

    /// Wie oft das Netz tönte — auch im Prüflauf gezählt, wo der Ton stumm bleibt.
    private(set) static var toene = 0

    /// Der Ton des Netzes — wie `Planungsspeicher.systemton`, nie im Prüflauf.
    private static func ton() {
        toene += 1
        guard !Ablage.istPruefstand else { return }
        NSSound.beep()
    }

    /// Ein Druckvorgang: am Blatt dokumentmodal als Bogen (AppKit-eigen), ohne
    /// Blatt ebenso am Hauptfenster (seit 2.9.8, HP7-03). Auf beiden Wegen meldet
    /// `Druckende` sein Ende, damit der Zähler stimmt (am Blatt seit E2064). Über `run()` läuft er nur
    /// im Netz ohne Hauptfenster. Ein Abschluss wird hier nicht gebraucht — der
    /// Druck selbst ist die Handlung, und nichts wartet auf ihn.
    static func drucken(_ vorgang: NSPrintOperation) {
        switch aktuell {
        case .bogen(let blatt):
            Task { @MainActor in
                await bogenFrei(blatt)
                if Ablage.istPruefstand, let probe = inDerLuecke { await probe(blatt) }
                guard anhaengbar(belegt: blatt.attachedSheet != nil, sichtbar: blatt.isVisible,
                                 amHauptfenster: blatt.sheetParent != nil) else {
                    ton()
                    return
                }
                // Gezählt wie der Sichern-Dialog (E2064): `Druckende` meldet das Ende auch hier.
                blattbogenAuf(an: blatt)
                vorgang.runModal(for: blatt, delegate: Druckende.gemeinsam,
                                 didRun: #selector(Druckende.amBlattGelaufen(_:success:contextInfo:)), contextInfo: nil)
            }
        case .ohneBlatt:
            let amFenster = alsBogenAmHauptfenster { haupt in
                vorgang.runModal(for: haupt, delegate: Druckende.gemeinsam,
                                 didRun: #selector(Druckende.gelaufen(_:success:contextInfo:)), contextInfo: nil)
            } sonst: {}
            if !amFenster { _ = frei { vorgang.run() } }
        }
    }
}

/// Meldet das Ende eines Druckvorgangs, der als Bogen am Hauptfenster oder an einem Blatt hing (seit 2.9.8, HP7-03,
/// E2064; am Blatt gemessen nach „Abbrechen“ am Druckdialog des Sitzplan-Editors, Lauf `--dialogtest`). Kein
/// Druckvorgang der App setzt `canSpawnSeparateThread`, der Rückruf kommt auf dem Hauptthread (Z-N1-08). AppKit ruft
/// `gelaufen` nach dem Druck (gemessen im Lauf `dialogkuerzel` an einem Druck in eine Datei) und nach dem Schließen
/// des Druckdialogs (dort am Dialog gemessen, von Hand mit „Abbrechen“ am 12.12.2026), und der Zähler der Bögen geht
/// zurück.
final class Druckende: NSObject {
    @MainActor static let gemeinsam = Druckende()

    @objc func gelaufen(_ vorgang: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        MainActor.assumeIsolated { Dialogort.systembogenZu() }
    }

    /// Dasselbe für einen Druckvorgang, der als Bogen an einem Blatt hing (R104-W1a-02, E2064).
    @objc func amBlattGelaufen(_ vorgang: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        MainActor.assumeIsolated { Dialogort.blattbogenZu() }
    }
}

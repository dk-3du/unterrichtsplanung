// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Der Rollbereich des Rasters — ein `NSCollectionView` statt zweier
/// ineinanderliegender nachladender Stapel von SwiftUI.
///
/// In SwiftUI kostete das Rollen 10,0 ms je Bild (verfügbar sind bei ProMotion
/// 8,3 ms), auch mit auf ein Rechteck reduzierten Zellen noch 5,7 ms — es war
/// die Bauweise, nicht der Inhalt — zwei Versuche innerhalb von SwiftUI
/// scheiterten daran, darum AppKit.
struct Rasteransicht: NSViewRepresentable {
    let speicher: Planungsspeicher
    let daten: Rasterdaten
    let planung: Planung
    /// Wohin gesprungen werden soll — `nil`, wenn nichts ansteht.
    let sprung: Rastersprung?

    func makeCoordinator() -> Rasterkoordinator { Rasterkoordinator(speicher: speicher) }

    func makeNSView(context: Context) -> Rasterbuehne {
        let koordinator = context.coordinator
        let buehne = Rasterbuehne(frame: .zero)

        let sammelblatt = Rastersammelblatt()
        sammelblatt.ziehenAufraeumen = { [weak koordinator] in koordinator?.ziehenAufraeumen() }
        let anordnung = Rasterlayout()
        anordnung.daten = daten
        sammelblatt.collectionViewLayout = anordnung
        sammelblatt.dataSource = koordinator
        sammelblatt.delegate = koordinator
        sammelblatt.isSelectable = false
        sammelblatt.allowsMultipleSelection = false
        // Deckender Untergrund: sonst kopiert der Rollbereich beim Rollen nicht.
        sammelblatt.backgroundColors = [.windowBackgroundColor]
        sammelblatt.register(Zellenelement.self, forItemWithIdentifier: Zellenelement.kennung)
        // Das eigene Verschieben und, von außen, Dateien und Links (v88, AZ3; E904, E905) — keine Dateiversprechen (E913).
        sammelblatt.registerForDraggedTypes(
            [NSPasteboard.PasteboardType(UTType.vorhabenverweis.identifier)] + Ziehinhalt.typen)
        sammelblatt.setDraggingSourceOperationMask(.move, forLocal: true)

        buehne.roller.documentView = sammelblatt
        // Erst das Dokument, dann die Roller: Zuweisen stellt die Rollbalken neu ein.
        buehne.roller.hasVerticalScroller = true
        buehne.roller.hasHorizontalScroller = true
        buehne.roller.autohidesScrollers = true
        buehne.roller.drawsBackground = true
        buehne.roller.backgroundColor = .windowBackgroundColor
        buehne.roller.contentView.postsBoundsChangedNotifications = true

        koordinator.sammelblatt = sammelblatt
        koordinator.buehne = buehne
        koordinator.daten = daten
        koordinator.anordnung = anordnung
        koordinator.rollenBeobachten()
        koordinator.tastaturAnmelden()
        koordinator.groesseNachfuehren()
        koordinator.tourAnmelden()
        return buehne
    }

    func updateNSView(_ buehne: Rasterbuehne, context: Context) {
        context.coordinator.uebernehmen(daten: daten, planung: planung, sprung: sprung)
    }

    static func dismantleNSView(_ buehne: Rasterbuehne, coordinator: Rasterkoordinator) {
        coordinator.aufhoeren()
        coordinator.tourAbmelden()
    }
}

/// Ein Sammelblatt, das sich nicht schmaler machen lässt als sein Inhalt — und
/// das den Zeiger für alle seine Zellen verfolgt.
///
/// `NSCollectionView` klemmt seine Breite auf die des Sichtfensters und geht von
/// senkrechtem Rollen aus: Bei 52 Wochenspalten ließ sich **waagerecht gar nicht
/// rollen**. Von außen gesetzte Größen nimmt es beim nächsten Anordnen zurück —
/// deshalb steht die Untergrenze hier, wo beschnitten wird.
final class Rastersammelblatt: NSCollectionView {

    // ── Nach dem Ziehen aufräumen (E924, Z-AZ3-01) ────────────────────────
    // `collectionView(_:draggingExited:)` gibt es im Delegaten nicht — AppKit riefe es nie. Verlässt ein Ziehen das Raster
    // oder endet es (auch mit ⎋), räumt der Koordinator Zielring, Einfügestrich und Hervorhebung der Kachel auf.
    var ziehenAufraeumen: () -> Void = {}

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        super.draggingExited(sender)
        ziehenAufraeumen()
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        super.draggingEnded(sender)
        ziehenAufraeumen()
    }

    // ── Tastatur (3.1.0, G110-34) ─────────────────────────────────────────
    // Das Raster hält die Tastatur, nicht die einzelne Zelle, wie eine Tabelle von macOS. Beim Rollen und beim Neuaufbau blendet
    // AppKit Zellen aus und reicht ihre Tastatur weiter; die gewählte Zelle spränge dabei (gemessen am 29.12.2026).

    var taste: (Rastertaste) -> Bool = { _ in false }
    /// Die gewählte Zelle oder die Kachel des einen gewählten Vorhabens, wenn sie im Bild ist.
    var gewaehltes: () -> NSView? = { nil }
    var naechstes: () -> Kachelansicht? = { nil }
    var voriges: () -> Kachelansicht? = { nil }
    /// Öffnet das Kontextmenü an einer Ansicht — in der App AppKit selbst, in der Suite nur gezählt.
    var menueAn: (NSView, Any?) -> Void = { ansicht, sender in ansicht.showContextMenuForSelection(sender) }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with ereignis: NSEvent) {
        guard let gedrueckt = Rastertaste(ereignis), taste(gedrueckt) else {
            super.keyDown(with: ereignis)
            return
        }
    }

    /// ⇥ und ⇧⇥ gehen von der gewählten Zelle oder dem gewählten Vorhaben aus, sonst wie von AppKit bestimmt.
    override var nextValidKeyView: NSView? { naechstes() ?? super.nextValidKeyView }
    override var previousValidKeyView: NSView? { voriges() ?? super.previousValidKeyView }

    /// Das Tastaturkürzel von macOS für Kontextmenüs (⌃⏎) gilt der gewählten Zelle oder dem gewählten Vorhaben.
    override func showContextMenuForSelection(_ sender: Any?) {
        guard let ansicht = gewaehltes() else {
            super.showContextMenuForSelection(sender)
            return
        }
        menueAn(ansicht, sender)
    }

    /// VoiceOver steht damit auf der gewählten Zelle oder Kachel statt auf dem ganzen Raster.
    override var accessibilityFocusedUIElement: Any? {
        // AppKit bindet diese Eigenschaft nicht an den Hauptakteur, fragt sie aber auf dem Hauptthread ab.
        guard Thread.isMainThread, let ansicht = MainActor.assumeIsolated({ gewaehltes() }) else {
            return super.accessibilityFocusedUIElement
        }
        return ansicht
    }

    // ── Wo der Zeiger steht ───────────────────────────────────────────────
    // Ein Verfolgungsbereich fürs ganze Raster: `mouseExited` bleibt beim Rollen aus.

    private var beobachtung: NSTrackingArea?
    private weak var ueberfahreneZelle: Zellenkoerper?
    private weak var ueberfahreneKachel: Kachelansicht?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let beobachtung { removeTrackingArea(beobachtung) }
        let neue = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self)
        addTrackingArea(neue)
        beobachtung = neue
    }

    override func mouseMoved(with ereignis: NSEvent) {
        zeigerNachfuehren(convert(ereignis.locationInWindow, from: nil))
    }

    override func mouseExited(with ereignis: NSEvent) { zeigerNachfuehren(nil) }

    /// Nach dem Rollen steht der Zeiger über einer anderen Zelle, ohne sich
    /// bewegt zu haben.
    func zeigerNachsehen() { Messzaehler.messen("zeiger") { zeigerNachsehenJetzt() } }

    private func zeigerNachsehenJetzt() {
        guard let fenster = window, fenster.isKeyWindow else {
            zeigerNachfuehren(nil)
            return
        }
        let imFenster = fenster.mouseLocationOutsideOfEventStream
        let punkt = convert(imFenster, from: nil)
        zeigerNachfuehren(visibleRect.contains(punkt) ? punkt : nil)
    }

    private func zeigerNachfuehren(_ punkt: NSPoint?) {
        var zelle: Zellenkoerper?
        var kachel: Kachelansicht?
        if let punkt, let getroffen = hitTest(convert(punkt, to: superview)) {
            var lauf: NSView? = getroffen
            while let a = lauf {
                if let k = a as? Kachelansicht, kachel == nil { kachel = k }
                if let z = a as? Zellenkoerper { zelle = z; break }
                lauf = a.superview
            }
        }
        if ueberfahreneZelle !== zelle {
            ueberfahreneZelle?.ueberfahrenSetzen(false)
            zelle?.ueberfahrenSetzen(true)
            ueberfahreneZelle = zelle
        }
        if ueberfahreneKachel !== kachel {
            ueberfahreneKachel?.ueberfahrenSetzen(false)
            kachel?.ueberfahrenSetzen(true)
            ueberfahreneKachel = kachel
        }
    }

    override func setFrameSize(_ neue: NSSize) {
        guard let inhalt = collectionViewLayout?.collectionViewContentSize,
              inhalt.width > 0 || inhalt.height > 0 else {
            super.setFrameSize(neue)
            return
        }
        super.setFrameSize(NSSize(width: max(neue.width, inhalt.width),
                                  height: max(neue.height, inhalt.height)))
    }
}

// ── Koordinator ───────────────────────────────────────────────────────────

@MainActor
final class Rasterkoordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
    private let speicher: Planungsspeicher
    fileprivate var sammelblatt: NSCollectionView?
    /// Die Kachel, die als Ziel eines Ablegens von außen hervorgehoben ist (v88, AZ3).
    private weak var ablagekachel: Kachelansicht?
    /// Was die Zwischenablage eines Ziehens bringt, je Ziehen einmal gelesen (Z-AZ3-05); beim Ablegen frisch.
    private var gelesen: (nummer: Int, inhalt: (dateien: [URL], links: [String]))?
    fileprivate var buehne: Rasterbuehne?
    fileprivate var anordnung: Rasterlayout?
    fileprivate var daten: Rasterdaten?

    private var beobachter: (any NSObjectProtocol)?
    private var letzterStand = -1
    private var letzteBreite: CGFloat = -1
    private var letzteAuswahl: Set<String> = []
    private var letzteZielzelle: Zellenort?
    private var letzterSprung: Rastersprung?
    private var zielelement: IndexPath?
    private var letzteHoehen: [CGFloat] = []
    private var letzteSpalten = -1
    private var letzteSuche: [String] = []
    private var treffer: Set<String>?
    /// Einmal gebaut und behalten — sonst vierzehn Abschlüsse je ausgegebener
    /// Zelle, achtzigfach je Rollbild.
    private lazy var gemerkteGriffe: Zellenkoerper.Griffe = griffe()

    init(speicher: Planungsspeicher) {
        self.speicher = speicher
        super.init()
    }

    // ── Aktualisieren ─────────────────────────────────────────────────────

    func uebernehmen(daten neueDaten: Rasterdaten, planung: Planung, sprung: Rastersprung?) {
        let hielt = tastaturkachel()?.stand?.vorhaben.id
        daten = neueDaten
        buehne?.koepfeSetzen(
            kopf: Wochenkopfzeile(stand: neueDaten.wochenstand,
                                  breite: neueDaten.spaltenbreite, vonHand: planung.frei,
                                  laufende: planung.laufendeWoche(in: neueDaten.wochen)),
            spalte: Kursspalte(zeilen: neueDaten.zeilen),
            ecke: Ecke(wochen: planung.wochen),
            breite: neueDaten.spaltenbreite, gesamtbreite: neueDaten.gesamtbreite)

        if neueDaten.stand != letzterStand || neueDaten.spaltenbreite != letzteBreite {
            // Trefferliste hängt auch an den Daten, nicht nur am Suchbegriff.
            if speicher.sucheLaeuft { treffer = trefferBestimmen(planung) }

            // Spaltenzahl in den Vergleich: Ein größerer Zeitraum ändert keine Zeilenhöhe.
            let anordnungGilt = neueDaten.spaltenbreite == letzteBreite
                && neueDaten.hoehenkennung == letzteHoehen
                && neueDaten.spaltenzahl == letzteSpalten
            letzterStand = neueDaten.stand
            letzteBreite = neueDaten.spaltenbreite
            letzteHoehen = neueDaten.hoehenkennung
            letzteSpalten = neueDaten.spaltenzahl
            anordnung?.daten = neueDaten
            groesseNachfuehren()

            if anordnungGilt {
                // Die Anordnung steht; `reloadData()` risse alles ab: 70 statt 20 ms.
                sichtbareBelegen(neueDaten)
            } else {
                sammelblatt?.reloadData()
            }
        }

        if speicher.suchworte != letzteSuche {
            letzteSuche = speicher.suchworte
            treffer = trefferBestimmen(planung)
            sichtbareBelegen(neueDaten)
        }

        let auswahl = speicher.auswahl
        let zielzelle = speicher.zielzelle
        if auswahl != letzteAuswahl || zielzelle != letzteZielzelle {
            letzteAuswahl = auswahl
            letzteZielzelle = zielzelle
            auswahlNachfuehren()
        }
        tastaturNachfuehren(hielt: hielt)

        if let sprung, sprung != letzterSprung {
            letzterSprung = sprung
            springen(zu: sprung.woche)
        }
    }

    /// `nil`, wenn nicht gesucht wird — dann entfällt jede Prüfung an der Zelle.
    private func trefferBestimmen(_ planung: Planung) -> Set<String>? {
        guard speicher.sucheLaeuft else { return nil }
        var gefunden = Set<String>()
        for eintrag in planung.eintraege
        where speicher.trifft(eintrag, klasse: planung.klasse(eintrag.klasseId)) {
            gefunden.insert(eintrag.id)
        }
        return gefunden
    }

    /// Muss von Hand gesetzt werden, jedes Mal wenn sich die Anordnung ändert
    /// (siehe `Rastersammelblatt`).
    func groesseNachfuehren() {
        guard let sammelblatt, let anordnung else { return }
        let groesse = anordnung.collectionViewContentSize
        if sammelblatt.frame.size != groesse {
            sammelblatt.setFrameSize(groesse)
        }
        if let roller = sammelblatt.enclosingScrollView, !roller.hasHorizontalScroller {
            roller.hasHorizontalScroller = true
        }
    }

    private func sichtbareBelegen(_ daten: Rasterdaten) {
        guard let sammelblatt else { return }
        for element in sammelblatt.visibleItems() {
            guard let zelle = element as? Zellenelement,
                  let pfad = sammelblatt.indexPath(for: element),
                  daten.zeilen.indices.contains(pfad.section) else { continue }
            let ort = Zellenort(klasse: daten.zeilen[pfad.section].klasse.id, woche: pfad.item)
            zelle.koerper.setzen(daten: daten, zeile: pfad.section, woche: pfad.item,
                                 angewaehlt: speicher.zielzelle == ort,
                                 auswahl: speicher.auswahl, treffer: treffer,
                                 griffe: gemerkteGriffe)
        }
    }

    private func auswahlNachfuehren() {
        guard let sammelblatt, let daten else { return }
        for element in sammelblatt.visibleItems() {
            guard let zelle = element as? Zellenelement,
                  let pfad = sammelblatt.indexPath(for: element),
                  let zeile = daten.zeilen[safe: pfad.section] else { continue }
            let ort = Zellenort(klasse: zeile.klasse.id, woche: pfad.item)
            zelle.koerper.auswahlSetzen(letzteAuswahl, zelleAngewaehlt: letzteZielzelle == ort)
        }
    }

    private func springen(zu woche: Int) {
        rollen(zu: woche, zeile: sprungzeile(woche))
    }

    /// `zeile` nur, wenn sie nicht ohnehin im Bild steht.
    private func rollen(zu woche: Int, zeile: Int?) {
        guard let buehne, let daten else { return }
        let roller = buehne.roller
        let sichtbar = roller.contentView.bounds
        // Die Kursspalte liegt außerhalb des Rollbereichs — kein Versatz nötig.
        // Obergrenze nötig: `NSClipView.scroll(to:)` klemmt nicht von sich aus,
        // sonst bliebe hinter der letzten Spalte leere Fläche stehen.
        let x = min(max(0, CGFloat(woche) * daten.spaltenbreite),
                    max(0, daten.gesamtbreite - sichtbar.width))
        var y = sichtbar.origin.y
        if let zeile = zeile.flatMap({ daten.zeilen[safe: $0] }),
           zeile.oben < sichtbar.minY || zeile.oben + zeile.hoehe > sichtbar.maxY {
            y = min(max(0, zeile.oben), max(0, daten.gesamthoehe - sichtbar.height))
        }
        roller.contentView.scroll(to: NSPoint(x: x, y: y))
        roller.reflectScrolledClipView(roller.contentView)
        buehne.mitziehen()
    }

    // ── Tour: die Beispielzelle ───────────────────────────────────────────

    private weak var tourzelle: Zellenkoerper?

    func tourAnmelden() {
        Tourfuehrer.shared.zellenanker = { [weak self] schritt in self?.touranker(schritt) }
        Tourfuehrer.shared.zelleFreigeben = { [weak self] in self?.tourzelleFreigeben() }
    }

    func tourAbmelden() {
        Tourfuehrer.shared.zellenanker = nil
        Tourfuehrer.shared.zelleFreigeben = nil
        tourzelleFreigeben()
    }

    /// Erste Zeile, erste Woche mit Unterricht: dorthin rollen, die Zelle mit
    /// ihren beiden Knöpfen zeigen, die Stelle für die Karte nennen. `nil`,
    /// solange das Sammelblatt die Zelle noch nicht angelegt hat — der Führer
    /// fragt dann noch einmal.
    private func touranker(_ schritt: Planungsspeicher.Tourschritt) -> Tourfuehrer.Anker? {
        guard let stelle = schritt.rasterstelle, let sammelblatt, let daten,
              let zeile = daten.zeilen.first else { return nil }
        let woche = daten.wochen.indices.first { !daten.lage($0).frei } ?? 0
        rollen(zu: woche, zeile: 0)
        if stelle == .klassenkopf {
            // Die Kurszelle liegt außerhalb des Rollbereichs — kein Element des
            // Sammelblatts; die Karte hängt an der Kursspalte der Bühne.
            tourzelleFreigeben()
            buehne?.layoutSubtreeIfNeeded()
            speicher.tourZelle = zeile.klasse.name
            return buehne?.klassenkopfAnker(hoehe: zeile.hoehe)
        }
        sammelblatt.layoutSubtreeIfNeeded()
        let pfad = IndexPath(item: woche, section: 0)
        guard let element = sammelblatt.item(at: pfad) as? Zellenelement else { return nil }
        let koerper = element.koerper
        if tourzelle !== koerper { tourzelle?.hervorheben(false) }
        tourzelle = koerper
        koerper.hervorheben(true)
        koerper.layoutSubtreeIfNeeded()
        speicher.tourZelle = "\(zeile.klasse.name), KW \(daten.wochen[safe: woche]?.kw ?? 0)"
        // Die Zelle ist gekippt: `maxY` ist unten.
        let rahmen: NSRect = switch stelle {
        case .anlegenknopf: koerper.anlegenknopfRahmen
        case .freiknopf: koerper.freiknopfRahmen
        case .klassenkopf, .zelle, .kacheln: koerper.bounds
        }
        return .init(ansicht: koerper, rahmen: rahmen,
                     kante: stelle == .zelle ? .maxX : .maxY)
    }

    private func tourzelleFreigeben() {
        tourzelle?.hervorheben(false)
        tourzelle = nil
    }

    /// Welche Zeile der Sprung meint — der Sprung selbst führt nur die Woche.
    /// Die Anwahl steht zu diesem Zeitpunkt schon (`zeigeVorhaben`); liegt sie
    /// in einer anderen Woche, gehört sie nicht zum Sprung.
    private func sprungzeile(_ woche: Int) -> Int? {
        guard let daten else { return nil }
        if let ziel = speicher.zielzelle, ziel.woche == woche {
            return daten.zeilen.firstIndex { $0.klasse.id == ziel.klasse }
        }
        for id in speicher.auswahl {
            if let stelle = daten.stelle(vorhaben: id), stelle.woche == woche {
                return stelle.zeile
            }
        }
        return nil
    }

    // ── Rollstand melden ──────────────────────────────────────────────────

    func rollenBeobachten() {
        guard let buehne, beobachter == nil else { return }
        beobachter = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: buehne.roller.contentView, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.buehne?.mitziehen()
                (self?.sammelblatt as? Rastersammelblatt)?.zeigerNachsehen()
            }
        }
    }

    func aufhoeren() {
        if let beobachter { NotificationCenter.default.removeObserver(beobachter) }
        beobachter = nil
    }

    // ── Inhalt ────────────────────────────────────────────────────────────

    func numberOfSections(in sammelblatt: NSCollectionView) -> Int {
        daten?.zeilenzahl ?? 0
    }

    func collectionView(_ sammelblatt: NSCollectionView,
                        numberOfItemsInSection abschnitt: Int) -> Int {
        daten?.spaltenzahl ?? 0
    }

    func collectionView(_ sammelblatt: NSCollectionView,
                        itemForRepresentedObjectAt pfad: IndexPath) -> NSCollectionViewItem {
        Messzaehler.messen("ausgeben") { ausgeben(sammelblatt, pfad) }
    }

    private func ausgeben(_ sammelblatt: NSCollectionView, _ pfad: IndexPath) -> NSCollectionViewItem {
        let element = Messzaehler.messen("dequeue") {
            sammelblatt.makeItem(withIdentifier: Zellenelement.kennung, for: pfad)
        }
        guard let zelle = element as? Zellenelement, let daten,
              daten.zeilen.indices.contains(pfad.section) else { return element }
        let ort = Zellenort(klasse: daten.zeilen[pfad.section].klasse.id, woche: pfad.item)
        Messzaehler.messen("setzen") {
            zelle.koerper.setzen(daten: daten, zeile: pfad.section, woche: pfad.item,
                                 angewaehlt: speicher.zielzelle == ort,
                                 auswahl: speicher.auswahl, treffer: treffer,
                                 griffe: gemerkteGriffe)
        }
        return element
    }

    // ── Fallenlassen ──────────────────────────────────────────────────────

    func collectionView(_ sammelblatt: NSCollectionView,
                        validateDrop info: any NSDraggingInfo,
                        proposedIndexPath pfad: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
                        dropOperation art: UnsafeMutablePointer<NSCollectionView.DropOperation>)
    -> NSDragOperation {
        guard Self.vonAussen(info) else {
            art.pointee = .on
            zielZeigen(pfad.pointee as IndexPath, ort: info.draggingLocation)
            return .move
        }
        // Von außen (v88, AZ3): nur auf eine Kachel, mit Planung und ohne Blatt davor; sonst kein „+“ (E904, E908).
        // Die Art nach der Quelle: kopieren, sonst allgemein oder verknüpfen (Z-AZ3-06).
        let maske = info.draggingSourceOperationMask
        let annahme: NSDragOperation = maske.contains(.copy) ? .copy : maske.contains(.generic) ? .generic
            : maske.contains(.link) ? .link : []
        guard let ziel = ablageziel(info), !annahme.isEmpty else {
            kachelZeigen(nil)
            return []
        }
        pfad.pointee = ziel.pfad as NSIndexPath
        art.pointee = .on
        kachelZeigen(ziel.kachel)
        return annahme
    }

    /// Ruft das Raster beim Verlassen und am Ende jedes Ziehens (E924).
    func ziehenAufraeumen() {
        zielZeigen(nil)
        kachelZeigen(nil)
        gelesen = nil
    }

    func collectionView(_ sammelblatt: NSCollectionView, acceptDrop info: any NSDraggingInfo,
                        indexPath pfad: IndexPath,
                        dropOperation art: NSCollectionView.DropOperation) -> Bool {
        // Von außen (v88, AZ3): Dateien und Links an das Vorhaben unter dem Zeiger, ein Schritt (E905–E907, E916).
        guard !Self.vonAussen(info) else {
            kachelZeigen(nil)
            guard let ziel = ablageziel(info) else { return false }
            let inhalt = Ziehinhalt.lesen(info.draggingPasteboard)
            speicher.ablegen(dateien: inhalt.dateien, links: inhalt.links, auf: ziel.id)
            return true
        }
        // Vor dem Aufräumen: Die Einfügestelle steht in der Zelle unter dem Zeiger.
        let vor = (sammelblatt.item(at: pfad) as? Zellenelement).flatMap { element in
            element.koerper.einfuegestelle(
                bei: element.koerper.convert(info.draggingLocation, from: nil)).vorId
        }
        zielZeigen(nil)
        guard let daten, daten.zeilen.indices.contains(pfad.section),
              let rohdaten = info.draggingPasteboard.data(
                forType: NSPasteboard.PasteboardType(UTType.vorhabenverweis.identifier)),
              let verweis = try? JSONDecoder().decode(Vorhabenverweis.self, from: rohdaten),
              let planung = speicher.planung else { return false }
        let gezogen = planung.eintraege.filter { verweis.ids.contains($0.id) }
        guard !gezogen.isEmpty else { return false }
        let ziel = Zellenort(klasse: daten.zeilen[pfad.section].klasse.id, woche: pfad.item)
        speicher.versetzen(gezogen, nach: ziel, verschieben: true, vor: vor)
        return true
    }

    /// Ein Ziehen von außen: nicht von einer eigenen Kachel mit dem Verweis auf Vorhaben (R89-02).
    private static func vonAussen(_ info: any NSDraggingInfo) -> Bool {
        vonAussen(quelle: info.draggingSource, typen: info.draggingPasteboard.types ?? [])
    }

    /// Von innen ist nur ein Ziehen, dessen Quelle eine eigene Kachel ist und das den Verweis trägt — erkannt an der Quelle,
    /// nicht am Typ (R89-02, v90): Ein fremdes Programm, das den Typ der Vorhaben und ihre Kennungen kennt, verschiebt so
    /// nichts. Rein, damit die Suite es prüft.
    static func vonAussen(quelle: Any?, typen: [NSPasteboard.PasteboardType]) -> Bool {
        !(quelle is Kachelansicht && typen.contains(NSPasteboard.PasteboardType(UTType.vorhabenverweis.identifier)))
    }

    /// Die Kachel, auf die ein Ziehen von außen fiele — `nil`, wenn keine Planung offen ist, ein Blatt vor dem Raster
    /// steht, der Punkt auf keiner Kachel liegt (nach ihrem Rahmen, nicht nach der Einfügestelle) oder weder eine Datei
    /// noch eine http(s)-Adresse kommt (E904, E908, E913).
    private func ablageziel(_ info: any NSDraggingInfo) -> (kachel: Kachelansicht, id: String, pfad: IndexPath)? {
        guard let sammelblatt, speicher.planung != nil, !speicher.blattVorDemSchauplatz,
              sammelblatt.window?.attachedSheet == nil,
              let pfad = sammelblatt.indexPathForItem(at: sammelblatt.convert(info.draggingLocation, from: nil)),
              let element = sammelblatt.item(at: pfad) as? Zellenelement,
              let kachel = element.koerper.kachel(bei: element.koerper.convert(info.draggingLocation, from: nil)),
              let id = kachel.stand?.vorhaben.id else { return nil }
        let inhalt: (dateien: [URL], links: [String])
        if let gemerkt = gelesen, gemerkt.nummer == info.draggingSequenceNumber {
            inhalt = gemerkt.inhalt
        } else {
            inhalt = Ziehinhalt.lesen(info.draggingPasteboard)
            gelesen = (info.draggingSequenceNumber, inhalt)
        }
        guard !inhalt.dateien.isEmpty || !inhalt.links.isEmpty else { return nil }
        return (kachel, id, pfad)
    }

    private func kachelZeigen(_ kachel: Kachelansicht?) {
        if ablagekachel !== kachel { ablagekachel?.ablagezielSetzen(false) }
        ablagekachel = kachel
        kachel?.ablagezielSetzen(true)
    }

    private func zielZeigen(_ pfad: IndexPath?, ort: NSPoint? = nil) {
        guard let sammelblatt else { return }
        // Über alle sichtbaren Zellen: `item(at:)` liefert nach dem Rollen nichts mehr.
        for element in sammelblatt.visibleItems() {
            guard let zelle = element as? Zellenelement else { continue }
            if sammelblatt.indexPath(for: element) != pfad { zelle.koerper.zielSetzen(false) }
        }
        zielelement = pfad
        if let pfad, let element = sammelblatt.item(at: pfad) as? Zellenelement {
            let marke = ort.map {
                element.koerper.einfuegestelle(bei: element.koerper.convert($0, from: nil)).stelle
            }
            element.koerper.zielSetzen(true, marke: marke)
        }
    }

    // ── Griffe für Zelle und Kachel ───────────────────────────────────────

    private func griffe() -> Zellenkoerper.Griffe {
        var g = Zellenkoerper.Griffe()
        g.zelleAnwaehlen = { [weak self] zeile, woche in
            guard let self, let id = self.daten?.zeilen[safe: zeile]?.klasse.id else { return }
            // Die Tastatur geht mit, sonst öffnete ⏎ das Vorhaben, das zuvor gewählt war. Sie geht voraus: Ein offenes Titelfeld
            // gäbe sie seiner Kachel zurück, und die wählte sich an.
            self.tastaturAnsRaster()
            self.speicher.anwaehlen(zelle: Zellenort(klasse: id, woche: woche))
        }
        g.vorhabenAnlegen = { [weak self] zeile, woche in
            guard let self, let id = self.daten?.zeilen[safe: zeile]?.klasse.id else { return }
            self.speicher.vorhabenOeffnen(klasse: id, woche: woche)
        }
        g.freiUmschalten = { [weak self] zeile, woche in
            guard let self, let daten = self.daten,
                  let klasse = daten.zeilen[safe: zeile]?.klasse.id,
                  let w = daten.wochen[safe: woche] else { return }
            self.speicher.zelleFreiSchalten(klasse: klasse, woche: w)
        }
        g.zellenmenue = { [weak self] zeile, woche in self?.zellenmenue(zeile, woche) }
        g.kachel.gesperrt = { [weak self] in self?.speicher.dialogOffen ?? true }
        g.kachel.wandern = { [weak self] id, taste in
            guard let self, let stelle = self.daten?.stelle(vorhaben: id) else { return }
            self.wandern(stelle.zeile, stelle.woche, taste)
        }

        g.kachel.anwaehlen = { [weak self] id, tasten in
            guard let self else { return }
            if tasten.contains(.shift) {
                self.speicher.anwaehlenBis(vorhaben: id)
            } else {
                self.speicher.anwaehlen(vorhaben: id, erweitern: tasten.contains(.command))
            }
        }
        g.kachel.istAngewaehlt = { [weak self] id in self?.speicher.istAngewaehlt(id) ?? false }
        g.kachel.oeffnen = { [weak self] id in self?.speicher.vorhabenOeffnen(id: id) }
        g.kachel.erledigtUmschalten = { [weak self] id in self?.speicher.erledigtUmschalten(id) }
        g.kachel.titelSetzen = { [weak self] id, titel in
            self?.speicher.titelSetzen(vorhaben: id, titel: titel)
        }
        g.kachel.menue = { [weak self] id, hoch, runter in
            self?.kachelmenue(id, kannHoch: hoch, kannRunter: runter)
        }
        g.kachel.ziehnutzlast = { [weak self] id in
            guard let self else { return [id] }
            return self.speicher.istAngewaehlt(id) && self.speicher.auswahl.count > 1
                ? Array(self.speicher.auswahl) : [id]
        }
        g.kachel.materialZeigen = { [weak self] pfad in self?.speicher.imFinderZeigen(pfad) }
        g.kachel.materialOeffnen = { [weak self] pfad in self?.speicher.dateiOeffnen(pfad) }
        g.kachel.adresseOeffnen = { adresse in Systemzugriff.adresseOeffnen(adresse) }
        g.kachel.vollerPfad = { [weak self] pfad in self?.speicher.vollerPfad(pfad) ?? pfad }
        return g
    }

    // ── Mit der Tastatur durch die Zellen (3.1.0, G110-34) ────────────────

    func tastaturAnmelden() {
        guard let blatt = sammelblatt as? Rastersammelblatt else { return }
        blatt.taste = { [weak self] in self?.gedrueckt($0) ?? false }
        blatt.gewaehltes = { [weak self] in self?.gewaehltes() }
        blatt.naechstes = { [weak self] in self?.nachbarkachel(1) }
        blatt.voriges = { [weak self] in self?.nachbarkachel(-1) }
    }

    private func tastaturAnsRaster() {
        if let sammelblatt, sammelblatt.window?.firstResponder !== sammelblatt { sammelblatt.window?.makeFirstResponder(sammelblatt) }
    }

    private func tastaturkachel() -> Kachelansicht? {
        guard let sammelblatt, let kachel = sammelblatt.window?.firstResponder as? Kachelansicht,
              kachel.isDescendant(of: sammelblatt) else { return nil }
        return kachel
    }

    /// ⏎, ⌥⏎ und Pfeiltasten gelten dem, was als gewählt hervorgehoben ist. Gibt es die Kachel mit der Tastatur nicht mehr, zeigt
    /// sie ein anderes Vorhaben oder ist jetzt etwas anderes gewählt, hält das Raster die Tastatur weiter. Bis 3.0.5 öffnete ⏎
    /// nach ⌥⌘↓ das Vorhaben, das an die Stelle nachrückte (gemessen am 29.12.2026).
    private func tastaturNachfuehren(hielt: String?) {
        guard let hielt, let fenster = sammelblatt?.window else { return }
        guard let jetzt = tastaturkachel()?.stand?.vorhaben.id else {
            if fenster.firstResponder === fenster { tastaturAnsRaster() }
            return
        }
        let anderesGewaehlt = !speicher.istAngewaehlt(jetzt) && (speicher.zielzelle != nil || !speicher.auswahl.isEmpty)
        if jetzt != hielt || anderesGewaehlt { tastaturAnsRaster() }
    }

    private func rahmen(_ zeile: Int, _ woche: Int) -> NSRect? {
        guard let daten, let z = daten.zeilen[safe: zeile], daten.wochen.indices.contains(woche) else { return nil }
        return NSRect(x: CGFloat(woche) * daten.spaltenbreite, y: z.oben, width: daten.spaltenbreite, height: z.hoehe)
    }

    private func zielstelle() -> (zeile: Int, woche: Int)? {
        guard let ziel = speicher.zielzelle, let zeile = daten?.zeilen.firstIndex(where: { $0.klasse.id == ziel.klasse }) else { return nil }
        return (zeile, ziel.woche)
    }

    private func gewaehlteZelle() -> Zellenkoerper? {
        guard let sammelblatt, let ziel = zielstelle() else { return nil }
        let pfad = IndexPath(item: ziel.woche, section: ziel.zeile)
        return (sammelblatt.visibleItems().first { sammelblatt.indexPath(for: $0) == pfad } as? Zellenelement)?.koerper
    }

    /// Das eine gewählte Vorhaben und seine Stelle.
    private func einVorhaben() -> (id: String, stelle: (zeile: Int, woche: Int))? {
        guard speicher.auswahl.count == 1, let id = speicher.auswahl.first, let stelle = daten?.stelle(vorhaben: id) else { return nil }
        return (id, (stelle.zeile, stelle.woche))
    }

    private func gewaehltes() -> NSView? {
        if let zelle = gewaehlteZelle() { return zelle }
        guard let eins = einVorhaben() else { return nil }
        return kachelnImBild().first { $0.kachel.stand?.vorhaben.id == eins.id }?.kachel
    }

    /// Die Kachel im Bild vor (−1) oder nach (1) dem gewählten Vorhaben, für ⇥ und ⇧⇥; von einer gewählten Zelle aus zählen ihre
    /// eigenen als folgende. Nach der letzten beginnt ⇥ wieder bei der ersten, wie es AppKit auch von einer Kachel aus hält.
    private func nachbarkachel(_ schritt: Int) -> Kachelansicht? {
        let kacheln = kachelnImBild()
        if zielstelle() == nil, let eins = einVorhaben(),
           let stelle = kacheln.firstIndex(where: { $0.kachel.stand?.vorhaben.id == eins.id }) {
            return kacheln[safe: stelle + schritt]?.kachel
        }
        guard let ab = zielstelle() ?? einVorhaben()?.stelle else { return nil }
        return schritt > 0 ? kacheln.first { ($0.zeile, $0.woche) >= ab }?.kachel : kacheln.last { ($0.zeile, $0.woche) < ab }?.kachel
    }

    /// Die Kacheln im Bild, in der Reihenfolge der Zeilen.
    private func kachelnImBild() -> [(zeile: Int, woche: Int, kachel: Kachelansicht)] {
        guard let sammelblatt else { return [] }
        let zellen = sammelblatt.visibleItems().compactMap { element -> (Int, Int, Zellenkoerper)? in
            guard let pfad = sammelblatt.indexPath(for: element), let k = (element as? Zellenelement)?.koerper else { return nil }
            return (pfad.section, pfad.item, k)
        }
        return zellen.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
            .flatMap { zelle in zelle.2.gezeigteKacheln.map { (zelle.0, zelle.1, $0) } }
    }

    private func gedrueckt(_ taste: Rastertaste) -> Bool {
        if taste == .titel {
            guard let kachel = gewaehltes() as? Kachelansicht else { return false }
            kachel.titelBearbeiten()   // wie ⌥⏎ an der Kachel
            return true
        }
        if taste == .anlegen {
            if let ziel = zielstelle(), let id = daten?.zeilen[safe: ziel.zeile]?.klasse.id {
                speicher.vorhabenOeffnen(klasse: id, woche: ziel.woche)
            } else if speicher.auswahl.count == 1, let id = speicher.auswahl.first {
                speicher.vorhabenOeffnen(id: id)   // wie ⏎ an der Kachel
            } else { return false }
            return true
        }
        // Bei mehreren gewählten Vorhaben ab dem ersten.
        let ab = zielstelle() ?? speicher.auswahl.compactMap { daten?.stelle(vorhaben: $0) }.map { ($0.zeile, $0.woche) }.min(by: <)
        if let ab { wandern(ab.0, ab.1, taste) } else { ersteImBildWaehlen() }
        return true
    }

    /// Eine Pfeiltaste wählt die nächste Zelle an und holt sie ins Bild. Am Rand geschieht nichts.
    private func wandern(_ zeile: Int, _ woche: Int, _ taste: Rastertaste) { waehlen(zeile + taste.schritt.zeilen, woche + taste.schritt.wochen) }

    /// Ist noch nichts gewählt, beginnt die erste Pfeiltaste an der ersten Zelle, die ganz im Bild ist.
    private func ersteImBildWaehlen() {
        guard let sammelblatt, let daten, daten.spaltenbreite > 0 else { return }
        let bild = sammelblatt.visibleRect
        let woche = min(Int((bild.minX / daten.spaltenbreite).rounded(.up)), max(0, daten.spaltenzahl - 1))
        waehlen(daten.zeilen.firstIndex { $0.oben >= bild.minY } ?? 0, woche)
    }

    private func waehlen(_ zeile: Int, _ woche: Int) {
        guard let sammelblatt, let id = daten?.zeilen[safe: zeile]?.klasse.id, let r = rahmen(zeile, woche) else { return }
        tastaturAnsRaster()
        speicher.anwaehlen(zelle: Zellenort(klasse: id, woche: woche))
        sammelblatt.scrollToVisible(r)
        sammelblatt.layoutSubtreeIfNeeded()
        NSAccessibility.post(element: gewaehlteZelle() ?? sammelblatt, notification: .focusedUIElementChanged)
    }

    // ── Menüs ─────────────────────────────────────────────────────────────
    // Erst beim Rechtsklick gebaut: `contextMenu(menuItems:)` wertete sonst bei jeder Änderung aus.

    private func zellenmenue(_ zeile: Int, _ woche: Int) -> NSMenu? {
        guard let daten, let zeilendaten = daten.zeilen[safe: zeile] else { return nil }
        let klasse = zeilendaten.klasse.id
        let menue = NSMenu()
        menue.addItem(Self.eintrag("Vorhaben anlegen") { [weak self] in
            self?.speicher.vorhabenOeffnen(klasse: klasse, woche: woche)
        })
        if let inhalt = speicher.ablage {
            let was = inhalt.vorhaben.count == 1 ? "" : " (\(inhalt.vorhaben.count))"
            let titel = (inhalt.verschieben ? "Hierher verschieben" : "Hier einfügen") + was
            menue.addItem(Self.eintrag(titel) { [weak self] in
                self?.speicher.anwaehlen(zelle: Zellenort(klasse: klasse, woche: woche))
                self?.speicher.einfuegen()
            })
        }
        // Die Lerngruppe der Zeile (E256) — ohne Bindung das Blatt ohne Vorwahl;
        // ohne Verschlüsselung der Hinweis. Trägt die Zeile mehrere (E670), je eine im Untermenü.
        if zeilendaten.klasse.erlaubt(.verwaltung) {
            let gruppen = speicher.lerngruppen(fuerZeile: klasse)
            menue.addItem(.separator())
            if gruppen.count > 1 {
                let unter = NSMenu()
                for g in gruppen {
                    let id = g.id
                    unter.addItem(Self.eintrag(g.name) { [weak self] in self?.speicher.lernendenBlattOeffnen(gruppe: id) })
                }
                let element = NSMenuItem(title: "Lernende", action: nil, keyEquivalent: "")
                element.submenu = unter
                menue.addItem(element)
            } else {
                let gruppe = gruppen.first?.id
                menue.addItem(Self.eintrag("Lernende …") { [weak self] in
                    self?.speicher.lernendenBlattOeffnen(gruppe: gruppe)
                })
            }
        }
        // Der einzige andere Weg dorthin ist der Knopf in der Zelle, den nur
        // der Mauszeiger hervorholt.
        if !daten.lage(woche).frei, let w = daten.wochen[safe: woche] {
            menue.addItem(.separator())
            menue.addItem(Self.schalter(zeilendaten.einzelfrei.contains(woche),
                                   ein: "Wieder als Unterricht führen",
                                   aus: "Als unterrichtsfrei kennzeichnen") { [weak self] in
                self?.speicher.zelleFreiSchalten(klasse: klasse, woche: w)
            })
        }
        return menue
    }

    private func kachelmenue(_ id: String, kannHoch: Bool, kannRunter: Bool) -> NSMenu? {
        let menue = NSMenu()
        let betroffen = speicher.istAngewaehlt(id) ? max(1, speicher.auswahl.count) : 1
        func zusatz(_ titel: String) -> String {
            betroffen == 1 ? titel : "\(titel) (\(betroffen))"
        }

        if betroffen == 1 {
            menue.addItem(Self.eintrag("Öffnen") { [weak self] in self?.speicher.vorhabenOeffnen(id: id) })
            menue.addItem(Self.eintrag("Titel ändern") { [weak self] in self?.titelBearbeiten(id) })
            let vorhanden = speicher.planung?.eintraege.first { $0.id == id }
            // Zuerst wie im Vorhaben-Blatt; bis 3.0.5 ging es an der Kachel nur mit dem Haken, den der Mauszeiger hervorholt (G110-34).
            menue.addItem(Self.schalter(vorhanden?.erledigt == true, ein: "Als noch offen führen",
                                        aus: "Als durchgeführt kennzeichnen") { [weak self] in
                self?.speicher.erledigtUmschalten(id)
            })
            for zeile in Rasterkoordinator.merkmalzeilen(vorhanden, termineMoeglich: speicher.termineMoeglich) {
                menue.addItem(Self.schalter(zeile.gesetzt, ein: zeile.ein, aus: zeile.aus,
                                       gesperrt: zeile.gesperrt) { [weak self] in
                    switch zeile.merkmal {
                    case .pruefung: self?.speicher.pruefungUmschalten(id)
                    case .dringlich: self?.speicher.dringlichUmschalten(id)
                    case .korrektur: self?.speicher.korrekturUmschalten(id)
                    case .vorbereitung: self?.speicher.vorbereitungUmschalten(id)
                    case .termin:
                        if zeile.gesetzt {
                            self?.speicher.terminkennzeichnungEntfernenFragen(id)
                        } else {
                            self?.speicher.vorhabenOeffnen(id: id, alsTermin: true)
                        }
                    }
                })
            }
            // Der Wochentag (E655): „Mo.“ … „Fr.“ in der Woche des Vorhabens; ein Klick setzt den Tag, einer auf den
            // gesetzten nimmt ihn — ein Schritt mit ⌘Z. Nach den Merkmalen, die ihn mitbestimmen (Termin, Prüfung).
            let wochenmontag = speicher.planung.flatMap { p in
                vorhanden.map { p.start.montagDerWoche.plus(tage: $0.woche * 7) }
            }
            let unterrichtstage = vorhanden.flatMap { v in
                wochenmontag.flatMap { speicher.planung?.unterrichtstage(klasse: v.klasseId, inWocheVon: $0) }
            } ?? []
            let tage = Self.tagmenue(Rasterkoordinator.wochentagzeilen(vorhanden, wochenmontag: wochenmontag,
                                                                  unterrichtstage: unterrichtstage)) { [weak self] tag in
                self?.speicher.wochentagUmschalten(id, tag)
            }
            let wochentag = NSMenuItem(title: "Wochentag", action: nil, keyEquivalent: "")
            wochentag.submenu = tage
            menue.addItem(wochentag)
            // Mit Auslassungspunkten: Hinzufügen öffnet das Blatt auf dem Reiter „Hausaufgabe“ (E653);
            // Entfernen bleibt ein Schritt ohne Blatt.
            menue.addItem(Self.schalter(vorhanden?.hausaufgabe == true,
                                   ein: "Hausaufgabe entfernen",
                                   aus: "Hausaufgabe hinzufügen …") { [weak self] in
                if vorhanden?.hausaufgabe == true {
                    self?.speicher.hausaufgabeUmschalten(id)
                } else {
                    self?.speicher.vorhabenOeffnen(id: id, alsHausaufgabe: true)
                }
            })
            menue.addItem(.separator())
            if kannHoch {
                menue.addItem(Self.eintrag("Nach oben") { [weak self] in
                    self?.speicher.reihen(id, nachOben: true)
                })
            }
            if kannRunter {
                menue.addItem(Self.eintrag("Nach unten") { [weak self] in
                    self?.speicher.reihen(id, nachOben: false)
                })
            }
            if kannHoch || kannRunter { menue.addItem(.separator()) }
        }
        menue.addItem(Self.eintrag(zusatz("Kopieren")) { [weak self] in
            self?.sicherstellenAngewaehlt(id)
            self?.speicher.kopieren()
        })
        menue.addItem(Self.eintrag(zusatz("Verschieben")) { [weak self] in
            self?.sicherstellenAngewaehlt(id)
            self?.speicher.verschiebenVormerken()
        })
        if let inhalt = speicher.ablage, let ort = speicher.planung?.eintraege
            .first(where: { $0.id == id })
            .map({ Zellenort(klasse: $0.klasseId, woche: $0.woche) }) {
            menue.addItem(Self.eintrag(inhalt.verschieben ? "Hierher verschieben" : "Hier einfügen") {
                [weak self] in
                self?.speicher.anwaehlen(zelle: ort)
                self?.speicher.einfuegen()
            })
        }
        menue.addItem(.separator())
        menue.addItem(Self.eintrag(zusatz("Löschen")) { [weak self] in
            self?.sicherstellenAngewaehlt(id)
            self?.speicher.auswahlLoeschen()
        })
        return menue
    }

    private func sicherstellenAngewaehlt(_ id: String) {
        if !speicher.istAngewaehlt(id) { speicher.anwaehlen(vorhaben: id) }
    }

    /// Die Kachel selbst muss das Feld aufmachen — sie weiß, wo sie liegt.
    private func titelBearbeiten(_ id: String) {
        guard let sammelblatt, let daten, let stelle = daten.stelle(vorhaben: id) else { return }
        let pfad = IndexPath(item: stelle.woche, section: stelle.zeile)
        guard let element = sammelblatt.item(at: pfad) as? Zellenelement else { return }
        for kachel in element.koerper.subviews.compactMap({ $0 as? Kachelansicht })
        where kachel.stand?.vorhaben.id == id {
            kachel.titelBearbeiten()
        }
    }

    /// Die Schalter für Dringlichkeit, Vorbereitung, Korrektur, Prüfung und Termin im
    /// Rechtsklickmenü — als Werte, damit sich die Regel prüfen lässt: Ein Vorhaben
    /// ist entweder Prüfung, Korrektur, Vorbereitung oder Termin (E293, E1075); der
    /// Eintrag der jeweils anderen ist ausgegraut, statt still etwas wegzunehmen.
    enum Merkmal { case pruefung, dringlich, vorbereitung, korrektur, termin }

    struct Merkmalzeile: Equatable {
        let merkmal: Merkmal
        let gesetzt: Bool
        let ein: String
        let aus: String
        let gesperrt: Bool
    }

    /// `termineMoeglich`: Die Lernendenverwaltung dieser Planung ist offen —
    /// sonst lässt sich ein Vorhaben nicht als Termin kennzeichnen (E296).
    static func merkmalzeilen(_ vorhaben: Vorhaben?, termineMoeglich: Bool = true) -> [Merkmalzeile] {
        // Die Reihenfolge des Vorhaben-Blatts, von oben nach unten — wer dort
        // etwas umstellt, stellt es hier mit um.
        [
            Merkmalzeile(merkmal: .dringlich, gesetzt: vorhaben?.dringend == true,
                         ein: "Nicht mehr als dringlich führen", aus: "Als dringlich kennzeichnen",
                         gesperrt: false),
            // Zwischen dringlich und Korrektur (E1074); Lösen bleibt frei — auch neben einem Termin aus einer
            // fremden Datei (E1080, Z-BE3-04).
            Merkmalzeile(merkmal: .vorbereitung, gesetzt: vorhaben?.vorbereitung == true,
                         ein: "Nicht mehr als Vorbereitung führen", aus: "Als Vorbereitung kennzeichnen",
                         gesperrt: vorhaben?.vorbereitung != true && (vorhaben?.pruefung == true
                             || vorhaben?.korrektur == true || vorhaben?.istTermin == true)),
            Merkmalzeile(merkmal: .korrektur, gesetzt: vorhaben?.korrektur == true,
                         ein: "Nicht mehr als Korrektur führen", aus: "Als Korrektur kennzeichnen",
                         gesperrt: vorhaben?.korrektur != true && (vorhaben?.pruefung == true
                             || vorhaben?.vorbereitung == true || vorhaben?.istTermin == true)),
            Merkmalzeile(merkmal: .pruefung, gesetzt: vorhaben?.pruefung == true,
                         ein: "Nicht mehr als Prüfung führen", aus: "Als Prüfung führen",
                         gesperrt: vorhaben?.pruefung != true && (vorhaben?.korrektur == true
                             || vorhaben?.vorbereitung == true || vorhaben?.istTermin == true)),
            // Mit Auslassungspunkten: Kennzeichnen öffnet den Dialog (Personen), Entfernen fragt.
            Merkmalzeile(merkmal: .termin, gesetzt: vorhaben?.istTermin == true,
                         ein: "Nicht mehr als Termin führen …", aus: "Als Termin führen …",
                         // Lösen geht immer, auch neben einem Merkmal aus einer fremden Datei (v93, R-BE8-02).
                         gesperrt: vorhaben?.istTermin != true && (vorhaben?.pruefung == true
                             || vorhaben?.korrektur == true || vorhaben?.vorbereitung == true || !termineMoeglich)),
        ]
    }

    /// Eine Zeile des Untermenüs „Wochentag“ (E655) — als Wert, damit sich die Regel prüfen lässt. `unterricht` sagt,
    /// ob der Tag ein Unterrichtstag der Zeile ist; wie das hervorgehoben wird, entscheidet E781 (`tagmenue`).
    struct Wochentagzeile: Equatable {
        let tag: Wochentag
        let titel: String
        let gesetzt: Bool
        let unterricht: Bool
        let gesperrt: Bool
    }

    /// „Mo.“ … „Fr.“ in der Woche des Vorhabens (`wochenmontag`). Gesetzt ist der Tag, auf dem sein Datum in dieser Woche
    /// steht — ein Datum außerhalb der Woche (nur aus einer fremden oder von Hand geänderten Datei) kreuzt hier keinen
    /// an; das Blatt kreuzt nach dem Wochentag an (Z-GR2-02). Ein Klick setzt das Datum dann in die Woche des
    /// Vorhabens. Gesperrt ist der gesetzte Tag eines Termins:
    /// Ein Termin braucht einen Tag (E293), er wechselt ihn nur. Ohne Vorhaben oder Woche ist nichts wählbar.
    static func wochentagzeilen(_ vorhaben: Vorhaben?, wochenmontag: Tag?,
                                unterrichtstage: Set<Wochentag>) -> [Wochentagzeile] {
        Wochentag.allCases.map { tag in
            let datum = wochenmontag.map { tag.datum(inWocheVon: $0) }
            let gesetzt = datum != nil && vorhaben?.datum == datum
            return Wochentagzeile(tag: tag, titel: tag.kurz, gesetzt: gesetzt, unterricht: unterrichtstage.contains(tag),
                                  gesperrt: vorhaben == nil || datum == nil || (gesetzt && vorhaben?.istTermin == true))
        }
    }

    /// Das Untermenü „Wochentag“: je Tag ein Eintrag, mit Häkchen, wenn gesetzt; die Unterrichtstage der Zeile
    /// (`zeile.unterricht`) stehen halbfett (E781 a, nach der Handprobe). Rein und ohne Fenster gebaut, damit die Suite das
    /// Menü selbst prüft.
    static func tagmenue(_ zeilen: [Wochentagzeile], _ handlung: @escaping (Wochentag) -> Void) -> NSMenu {
        let tage = NSMenu()
        for zeile in zeilen {
            let punkt = schalter(zeile.gesetzt, ein: zeile.titel, aus: zeile.titel, gesperrt: zeile.gesperrt) {
                handlung(zeile.tag)
            }
            // Ein Menüeintrag kennt kein Gewicht, nur einen gesetzten Text: die Menüschrift in ihrer Größe, halbfett.
            if zeile.unterricht {
                punkt.attributedTitle = NSAttributedString(string: zeile.titel, attributes: [.font: halbfett])
            }
            // Den Bedienungshilfen den ganzen Tag geben, wie an den Kästchen der Unterrichtstage (Z-GR2-03); was VoiceOver
            // davon spricht, prüft die Hand (Z-AX9N-08).
            punkt.setAccessibilityLabel(zeile.tag.lang)
            tage.addItem(punkt)
        }
        return tage
    }

    /// Die Schrift der Unterrichtstage im Untermenü „Wochentag“ (E781 a).
    private static var halbfett: NSFont {
        NSFont.systemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .semibold)
    }

    private static func schalter(_ gesetzt: Bool, ein: String, aus: String, gesperrt: Bool = false,
                          _ handlung: @escaping () -> Void) -> NSMenuItem {
        let punkt = eintrag(gesetzt ? ein : aus, handlung)
        punkt.state = gesetzt ? .on : .off
        // Ohne Handlung graut AppKit den Eintrag aus.
        if gesperrt {
            punkt.action = nil
            punkt.target = nil
        }
        return punkt
    }

    private static func eintrag(_ titel: String, _ handlung: @escaping () -> Void) -> NSMenuItem {
        let element = NSMenuItem(title: titel, action: #selector(Menuebote.ausloesen), keyEquivalent: "")
        let bote = Menuebote(handlung)
        element.target = bote
        element.representedObject = bote   // hält den Boten am Leben
        return element
    }
}

/// `NSMenuItem` will ein Ziel und einen Auswahlnamen; ein Abschluss allein
/// genügt ihm nicht.
private final class Menuebote: NSObject {
    private let handlung: () -> Void
    init(_ handlung: @escaping () -> Void) { self.handlung = handlung }
    @objc func ausloesen() { handlung() }
}

/// Was das Raster mit der Tastatur kann (3.1.0, G110-34): mit den Pfeiltasten durch die Zellen, mit ⏎ ein Vorhaben anlegen, mit
/// ⌥⏎ den Titel des gewählten Vorhabens ändern.
enum Rastertaste: Equatable {
    case links, rechts, oben, unten, anlegen, titel

    /// Ohne ⌘, ⌥, ⌃ und ⇧. Pfeiltasten tragen von sich aus `.function` und `.numericPad`.
    init?(_ ereignis: NSEvent) {
        if ereignis.modifierFlags.intersection([.command, .option, .control, .shift]) == .option, [36, 76].contains(ereignis.keyCode) {
            self = .titel
            return
        }
        guard ereignis.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) else { return nil }
        switch ereignis.keyCode {
        case 123: self = .links
        case 124: self = .rechts
        case 125: self = .unten
        case 126: self = .oben
        case 36, 76: self = .anlegen
        default: return nil
        }
    }

    var schritt: (zeilen: Int, wochen: Int) {
        switch self {
        case .links: (0, -1)
        case .rechts: (0, 1)
        case .oben: (-1, 0)
        case .unten: (1, 0)
        case .anlegen, .titel: (0, 0)
        }
    }
}

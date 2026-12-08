import Cocoa

// NBA Scores: an NBA logo key on the left of the Touch Bar. Tap it to see today's NBA games
// (score and quarter once started, tip-off time before), from ESPN's free scoreboard. ✕ closes it.

// MARK: - Private Touch Bar calls (same ones Pock/MTMR-style apps use)

enum PrivateTouchBar {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)

    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ on: Bool) {
        guard let sym = dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        typealias F = @convention(c) (CFString, Bool) -> Void
        unsafeBitCast(sym, to: F.self)(id.rawValue as CFString, on)
    }

    static func showCloseBox(_ on: Bool) {
        guard let sym = dlsym(dfr, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        typealias F = @convention(c) (Bool) -> Void
        unsafeBitCast(sym, to: F.self)(on)
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        let sel = NSSelectorFromString("addSystemTrayItem:")
        guard let m = class_getClassMethod(NSTouchBarItem.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBarItem.self, sel, item)
    }

    static func present(_ bar: NSTouchBar, trayId: NSTouchBarItem.Identifier) {
        let sel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        guard let m = class_getClassMethod(NSTouchBar.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBar, NSString) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBar.self, sel, bar, trayId.rawValue as NSString)
    }

    static func minimize(_ bar: NSTouchBar) {
        let sel = NSSelectorFromString("minimizeSystemModalTouchBar:")
        guard let m = class_getClassMethod(NSTouchBar.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBar.self, sel, bar)
    }
}

// MARK: - Today's games

struct NBAGame {
    let id: String
    let away: String, home: String
    let awayScore: String, homeScore: String
    let awayLogo: String, homeLogo: String   // picture links from ESPN
    let state: String        // "pre", "in" or "post"
    let status: String       // "10:00 PM", "6:45 - 2nd", "Final"
    var start: Date? = nil   // tip-off time
}

final class NBAScores {
    private(set) var games: [NBAGame] = []
    private(set) var message = "Loading today's games..."
    var onChange: (() -> Void)?
    private var loading = false

    /// "Today" = your Mac's date, but until 6 AM it stays on last night's games, so a game that
    /// runs past midnight doesn't disappear while it's still being played.
    func refresh() {
        if let n = Self.mockCount {
            if games.isEmpty { games = Self.ordered(Self.mockGames(n)); loadLogos(games); message = n == 0 ? "No NBA games today" : ""; onChange?() }
            return
        }
        guard !loading else { return }
        loading = true
        let day = DateFormatter()
        day.dateFormat = "yyyyMMdd"
        let url = URL(string: "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard?limit=100&dates=" + day.string(from: Date().addingTimeInterval(-6 * 3600)))!
        // Always ask ESPN, never a saved copy.
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            let parsed = data.flatMap(Self.parse).map(Self.ordered)
            DispatchQueue.main.async {
                guard let self else { return }
                self.loading = false
                if let parsed {
                    self.noteScoreChanges(old: self.games, new: parsed)
                    self.games = parsed
                    self.loadLogos(parsed)
                    self.message = parsed.isEmpty ? "No NBA games today" : ""
                } else if self.games.isEmpty {
                    self.message = "Couldn't load scores · trying again soon"
                }
                self.onChange?()
            }
        }.resume()
    }

    /// Live games first (left), then games still to come from soonest to latest tip-off,
    /// then finished games (right). Ties keep ESPN's order.
    static func ordered(_ games: [NBAGame]) -> [NBAGame] {
        let rank = ["in": 0, "pre": 1, "post": 2]
        return games.enumerated().sorted { x, y in
            let a = x.element, b = y.element
            let ra = rank[a.state] ?? 1, rb = rank[b.state] ?? 1
            if ra != rb { return ra < rb }
            if ra == 1, let ta = a.start, let tb = b.start, ta != tb { return ta < tb }
            return x.offset < y.offset
        }.map(\.element)
    }

    /// Test mode: `--mock N` shows N made-up games instead of ESPN's (see mock.sh).
    static let mockCount: Int? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--mock"), i + 1 < args.count else { return nil }
        return Int(args[i + 1])
    }()

    /// Made-up games covering the tricky cases: the Pelicans' wide logo, three-digit scores,
    /// overtime, not started yet and final.
    static func mockGames(_ n: Int) -> [NBAGame] {
        let teams = [("GS", "gs", "NO", "no"), ("MIA", "mia", "IND", "ind"), ("CHA", "cha", "TOR", "tor"),
                     ("BKN", "bkn", "CHI", "chi"), ("LAL", "lal", "BOS", "bos"), ("NY", "ny", "PHI", "phi"),
                     ("DEN", "den", "PHX", "phx"), ("DAL", "dal", "SA", "sa"), ("MIL", "mil", "CLE", "cle"),
                     ("OKC", "okc", "UTAH", "utah"), ("MEM", "mem", "WSH", "wsh"), ("SAC", "sac", "POR", "por"),
                     ("HOU", "hou", "MIN", "min"), ("ATL", "atl", "DET", "det"), ("LAC", "lac", "ORL", "orl")]
        let looks: [(String, String, String, String)] = [   // state, status, away score, home score
            ("in", "6:51 - 1st", "9", "9"), ("in", "10:48 - 3rd", "72", "76"), ("pre", "10:30 PM", "", ""),
            ("in", "2:31 - OT", "118", "121"), ("post", "Final", "112", "108"), ("in", "Halftime", "55", "61"),
            ("pre", "7:00 PM", "", ""), ("post", "Final/OT", "130", "127")]
        let logo = { (code: String) in "https://a.espncdn.com/i/teamlogos/nba/500/\(code).png" }
        return (0..<max(0, min(n, teams.count))).map { i in
            let t = teams[i], l = looks[i % looks.count]
            // Upcoming test games get a real tip-off time today, so they sort like real ones.
            let f = DateFormatter(); f.dateFormat = "h:mm a"; f.locale = Locale(identifier: "en_US_POSIX")
            let tip = l.0 == "pre" ? f.date(from: l.1).map { t -> Date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: t)
                return Calendar.current.date(bySettingHour: c.hour ?? 0, minute: c.minute ?? 0, second: 0, of: Date()) ?? Date()
            } : nil
            return NBAGame(id: "mock\(i)", away: t.0, home: t.2, awayScore: l.2, homeScore: l.3,
                           awayLogo: logo(t.1), homeLogo: logo(t.3), state: l.0, status: l.1, start: tip)
        }
    }

    /// A team just scored: which side, how many points, and when (drives the gold flash).
    struct Flash { let home: Bool; let team: String; let points: Int; let at: Double }
    static var flashes: [String: Flash] = [:]
    static let flashSeconds = 2.5

    private func noteScoreChanges(old: [NBAGame], new: [NBAGame]) {
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let now = CACurrentMediaTime()
        for g in new {
            guard let o = before[g.id], let a0 = Int(o.awayScore), let h0 = Int(o.homeScore),
                  let a1 = Int(g.awayScore), let h1 = Int(g.homeScore) else { continue }
            // Both sides can change between two checks; flash the bigger jump.
            if a1 - a0 > 0 || h1 - h0 > 0 {
                let home = h1 - h0 > a1 - a0
                Self.flashes[g.id] = Flash(home: home, team: home ? g.home : g.away, points: home ? h1 - h0 : a1 - a0, at: now)
            }
        }
    }

    /// Team pictures, loaded once each and kept while the app runs.
    static var logos: [String: NSImage] = [:]
    private var logosLoading = Set<String>()

    private func loadLogos(_ games: [NBAGame]) {
        for link in Set(games.flatMap { [$0.awayLogo, $0.homeLogo] }) where !link.isEmpty
            && Self.logos[link] == nil && !logosLoading.contains(link) {
            guard let url = URL(string: link) else { continue }
            logosLoading.insert(link)
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                let img = data.flatMap(Self.trimmed)
                DispatchQueue.main.async {
                    self?.logosLoading.remove(link)
                    if let (img, ink) = img { Self.logos[link] = img; Self.ink[link] = ink; self?.onChange?() }
                }
            }.resume()
        }
    }

    /// Cuts away the see-through border around a logo so every team's logo comes out the same size.
    /// ESPN's pictures have different amounts of empty space around them (the Pelicans' a lot).
    /// How much of each logo's (trimmed) rectangle is actually filled in, from 0 to 1.
    static var ink: [String: CGFloat] = [:]

    static func trimmed(_ data: Data) -> (NSImage, CGFloat)? {
        guard let rep = NSBitmapImageRep(data: data) else { return NSImage(data: data).map { ($0, 0.75) } }
        let w = rep.pixelsWide, h = rep.pixelsHigh
        var minX = w, minY = h, maxX = -1, maxY = -1, filled = 0
        for y in 0..<h {
            for x in 0..<w where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 1) > 0.05 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                filled += 1
            }
        }
        guard maxX >= minX, maxY >= minY,
              let cg = rep.cgImage?.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
        else { return NSImage(data: data).map { ($0, 0.75) } }
        let ink = CGFloat(filled) / CGFloat((maxX - minX + 1) * (maxY - minY + 1))
        // Kept at its own shape: a wide logo (like the Pelicans') can then use extra width when a box has room.
        // Shrink once to about what the Touch Bar shows (2x for its sharp screen), so drawing stays cheap.
        let scale = min(1, 96 / CGFloat(max(cg.width, cg.height)))
        let pw = max(1, Int(CGFloat(cg.width) * scale)), ph = max(1, Int(CGFloat(cg.height) * scale))
        if scale < 1, let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: pw, height: ph))
            if let small = ctx.makeImage() { return (NSImage(cgImage: small, size: NSSize(width: pw, height: ph)), ink) }
        }
        return (NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)), ink)
    }

    private static func parse(_ data: Data) -> [NBAGame]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = root["events"] as? [[String: Any]] else { return nil }
        let isoNoSec = DateFormatter()          // ESPN sends "2026-12-04T03:00Z"
        isoNoSec.locale = Locale(identifier: "en_US_POSIX")
        isoNoSec.dateFormat = "yyyy-MM-dd'T'HH:mmX"
        let iso = ISO8601DateFormatter()
        let clock = DateFormatter()
        clock.dateFormat = "h:mm a"
        return events.compactMap { e in
            guard let comp = (e["competitions"] as? [[String: Any]])?.first,
                  let teams = comp["competitors"] as? [[String: Any]],
                  let type = (comp["status"] as? [String: Any])?["type"] as? [String: Any] else { return nil }
            func side(_ s: String) -> (String, String, String) {
                let t = teams.first { $0["homeAway"] as? String == s }
                let team = t?["team"] as? [String: Any]
                return (team?["abbreviation"] as? String ?? "?", t?["score"] as? String ?? "", team?["logo"] as? String ?? "")
            }
            let (a, aS, aL) = side("away"), (h, hS, hL) = side("home")
            let state = type["state"] as? String ?? "pre"
            var status = type["shortDetail"] as? String ?? ""
            let tip = (e["date"] as? String).flatMap { isoNoSec.date(from: $0) ?? iso.date(from: $0) }
            if state == "pre", let t = tip {
                status = clock.string(from: t)   // tip-off in your own time zone
            }
            return NBAGame(id: e["id"] as? String ?? "\(a)@\(h)", away: a, home: h, awayScore: aS, homeScore: hS, awayLogo: aL, homeLogo: hL, state: state, status: status, start: tip)
        }
    }
}

// MARK: - The badge: a red and blue pill with a white basketball (in the spirit of the league logo)

enum Badge {
    static let red = NSColor(srgbRed: 0.79, green: 0.06, blue: 0.18, alpha: 1)
    static let blue = NSColor(srgbRed: 0.11, green: 0.26, blue: 0.54, alpha: 1)

    static func image(height h: CGFloat) -> NSImage {
        let w = round(h * 0.62)
        return NSImage(size: NSSize(width: w, height: h), flipped: false) { r in
            let pill = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: w * 0.3, yRadius: w * 0.3)
            NSGraphicsContext.saveGraphicsState()
            pill.addClip()
            blue.setFill(); NSRect(x: 0, y: 0, width: w / 2, height: h).fill()
            red.setFill(); NSRect(x: w / 2, y: 0, width: w / 2, height: h).fill()
            // The ball, with its seams.
            let d = w * 0.72
            let ball = NSRect(x: (w - d) / 2, y: (h - d) / 2, width: d, height: d)
            NSColor.white.setFill(); NSBezierPath(ovalIn: ball).fill()
            let seam = NSBezierPath()
            seam.lineWidth = max(1, d * 0.07)
            seam.move(to: NSPoint(x: ball.midX, y: ball.minY)); seam.line(to: NSPoint(x: ball.midX, y: ball.maxY))
            seam.move(to: NSPoint(x: ball.minX, y: ball.midY)); seam.line(to: NSPoint(x: ball.maxX, y: ball.midY))
            seam.appendArc(withCenter: NSPoint(x: ball.minX - d * 0.18, y: ball.midY), radius: d * 0.55, startAngle: -50, endAngle: 50)
            seam.move(to: NSPoint(x: ball.maxX + d * 0.18 + d * 0.55 * cos(.pi * 130 / 180), y: ball.midY + d * 0.55 * sin(.pi * 130 / 180)))
            seam.appendArc(withCenter: NSPoint(x: ball.maxX + d * 0.18, y: ball.midY), radius: d * 0.55, startAngle: 130, endAngle: 230)
            NSColor(white: 0.1, alpha: 1).setStroke(); seam.stroke()
            NSGraphicsContext.restoreGraphicsState()
            NSColor(white: 1, alpha: 0.9).setStroke()
            pill.lineWidth = 1; pill.stroke()
            return true
        }
    }
}

// MARK: - Opening / closing animation

/// Slides a view sideways and fades it (Core Animation on its layer). `keep` holds the end state.
func slideFade(_ v: NSView, dx: (CGFloat, CGFloat), alpha: (Float, Float), delay: Double, duration: Double, spring: Bool, keep: Bool = false) {
    v.wantsLayer = true
    guard let l = v.layer else { return }
    let t0 = CACurrentMediaTime() + delay
    let move: CABasicAnimation
    if spring {
        let sp = CASpringAnimation(keyPath: "transform.translation.x")
        sp.damping = 13; sp.stiffness = 260; sp.mass = 0.8; sp.initialVelocity = 0
        sp.duration = sp.settlingDuration
        move = sp
    } else {
        move = CABasicAnimation(keyPath: "transform.translation.x")
        move.duration = duration
        move.timingFunction = CAMediaTimingFunction(name: .easeIn)
    }
    move.fromValue = dx.0; move.toValue = dx.1
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = alpha.0; fade.toValue = alpha.1; fade.duration = duration
    for a in [move, fade] as [CAAnimation] {
        a.beginTime = t0
        a.fillMode = keep ? .both : .backwards
        a.isRemovedOnCompletion = !keep
    }
    l.add(move, forKey: "slide"); l.add(fade, forKey: "fade")
    if !keep { l.opacity = alpha.1 }
}

func resetAnimation(_ v: NSView) {
    v.layer?.removeAnimation(forKey: "slide"); v.layer?.removeAnimation(forKey: "fade"); v.layer?.opacity = 1
}

// MARK: - The bar: one box per game, swipe sideways when they don't all fit

final class ScoresView: NSView, NSScrubberDataSource, NSScrubberFlowLayoutDelegate {
    let scores: NBAScores
    private let scrubber = NSScrubber()
    private let label = NSTextField(labelWithString: "")
    private let badge = NSButton()
    var onBadgeTap: (() -> Void)?
    private static let itemId = NSUserInterfaceItemIdentifier("game")
    /// How wide our part of the Touch Bar is: everything up to the Control Strip on the right.
    static let barWidth: CGFloat = 680
    /// Room for the game boxes: the bar minus the ✕ key (56) and the gap after it (8).
    static let gamesRoom: CGFloat = barWidth - 56 - 8
    static let spacing: CGFloat = 6
    /// Each box's width. When there are more games than fit, the games are split into pages of
    /// whole boxes and each page is stretched to fill the row exactly, so nothing is ever cut off.
    private var widths: [CGFloat] = []
    /// The first game of each page; a swipe always comes to rest on one of these.
    private var pageStarts: [Int] = [0]

    init(scores: NBAScores) {
        self.scores = scores
        super.init(frame: .zero)
        scrubber.translatesAutoresizingMaskIntoConstraints = false
        scrubber.dataSource = self
        scrubber.delegate = self
        scrubber.mode = .free
        scrubber.showsAdditionalContentIndicators = false   // its edge fade dimmed the logos at both ends; the logo key shows the game count instead
        let layout = NSScrubberFlowLayout()
        layout.itemSpacing = Self.spacing
        scrubber.scrubberLayout = layout
        scrubber.register(GameItemView.self, forItemIdentifier: Self.itemId)
        addSubview(scrubber)
        badge.translatesAutoresizingMaskIntoConstraints = false
        // A grey ✕ key in the same spot as the NBA logo key: tap it to close the scores.
        badge.image = Self.closeKey(NSSize(width: 56, height: 30))
        badge.isBordered = false
        badge.target = self
        badge.action = #selector(badgeTapped)
        badge.widthAnchor.constraint(equalToConstant: 56).isActive = true
        addSubview(badge)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        addSubview(label)
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: leadingAnchor),
            badge.centerYAnchor.constraint(equalTo: centerYAnchor),
            scrubber.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 8),
            scrubber.widthAnchor.constraint(equalToConstant: Self.gamesRoom),
            scrubber.topAnchor.constraint(equalTo: topAnchor),
            scrubber.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 10),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        reload()
    }
    required init?(coder: NSCoder) { fatalError() }

    static func closeKey(_ size: NSSize) -> NSImage {
        NSImage(size: size, flipped: false) { r in
            NSColor(white: 1, alpha: 0.2).setFill()
            NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
            let x = NSBezierPath()
            let c = NSPoint(x: r.midX, y: r.midY), d: CGFloat = 6
            x.move(to: NSPoint(x: c.x - d, y: c.y - d)); x.line(to: NSPoint(x: c.x + d, y: c.y + d))
            x.move(to: NSPoint(x: c.x - d, y: c.y + d)); x.line(to: NSPoint(x: c.x + d, y: c.y - d))
            x.lineWidth = 2.2
            x.lineCapStyle = .round
            NSColor.white.setStroke()
            x.stroke()
            return true
        }
    }
    @objc private func badgeTapped() { onBadgeTap?() }

    private func visibleItems() -> [NSView] {
        (0..<scores.games.count).compactMap { scrubber.itemViewForItem(at: $0) }.filter { !$0.isHidden && $0.frame.minX < scrubber.bounds.maxX + 400 }
    }

    /// The ✕ slides in where the logo was, then the games cascade in one after another with a little bounce.
    func animateIn() {
        layoutSubtreeIfNeeded()
        slideFade(badge, dx: (-18, 0), alpha: (0, 1), delay: 0, duration: 0.18, spring: true)
        slideFade(label, dx: (-24, 0), alpha: (0, 1), delay: 0.06, duration: 0.2, spring: true)
        for (i, v) in visibleItems().enumerated() {
            slideFade(v, dx: (-34, 0), alpha: (0, 1), delay: 0.06 + Double(i) * 0.07, duration: 0.2, spring: true)
        }
    }

    /// The games slide back out (last one first), then the ✕ fades; `done` runs when it's finished.
    func animateOut(_ done: @escaping () -> Void) {
        let items = visibleItems()
        for (i, v) in items.reversed().enumerated() {
            slideFade(v, dx: (0, -30), alpha: (1, 0), delay: Double(i) * 0.04, duration: 0.14, spring: false, keep: true)
        }
        let total = Double(items.count) * 0.04 + 0.12
        slideFade(badge, dx: (0, -12), alpha: (1, 0), delay: total - 0.06, duration: 0.12, spring: false, keep: true)
        slideFade(label, dx: (0, -12), alpha: (1, 0), delay: 0, duration: 0.12, spring: false, keep: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + total + 0.1) { [weak self] in
            guard let self else { return }
            done()
            ([self.badge, self.label] + items).forEach(resetAnimation)
        }
    }

    /// Redraws the boxes ~30 times a second while something moves (a live dot or a score flash),
    /// and only while the scores are on the Touch Bar.
    private var animation: Timer?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        animation?.invalidate()
        animation = nil
        guard window != nil else { return }
        animation = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(animation!, forMode: .common)
    }

    private func tick() {
        let now = CACurrentMediaTime()
        for (i, g) in scores.games.enumerated() {
            let flashing = NBAScores.flashes[g.id].map { now - $0.at < NBAScores.flashSeconds + 0.1 } ?? false
            // Only a box with a basket flash needs redrawing every frame; the live dot pulses on its own.
            if flashing { scrubber.itemViewForItem(at: i)?.needsDisplay = true }
        }
    }

    /// The games currently in the row, so a score update doesn't rebuild it (rebuilding jumps
    /// the row back to the first game while you're scrolled to another one).
    private var shownIds: [String] = []

    func reload() {
        label.stringValue = scores.message
        label.isHidden = scores.message.isEmpty
        let ids = scores.games.map(\.id)
        guard ids == shownIds else {
            shownIds = ids
            (widths, pageStarts) = Self.layout(for: scores.games)
            scrubber.reloadData()
            return
        }
        // Same games: update each box in place and keep the scroll position.
        for (i, g) in scores.games.enumerated() {
            (scrubber.itemViewForItem(at: i) as? GameItemView)?.game = g
        }
        scrubber.scrubberLayout.invalidateLayout()   // a box can get wider when a score gains a digit
        let l = Self.layout(for: scores.games)
        if l.widths != widths || l.pages != pageStarts { (widths, pageStarts) = l; scrubber.scrubberLayout.invalidateLayout() }
    }

    static func layout(for games: [NBAGame]) -> (widths: [CGFloat], pages: [Int]) {
        let n = games.map { ceil(GameItemView.width(of: $0)) }
        guard !n.isEmpty else { return ([], [0]) }
        func used(_ r: Range<Int>) -> CGFloat { n[r].reduce(0, +) + spacing * CGFloat(r.count - 1) }
        // Everything fits: spread the boxes out a little, but never more than 1.35x (1 game stays normal-looking).
        if used(0..<n.count) <= gamesRoom {
            let extra = (gamesRoom - used(0..<n.count)) / CGFloat(n.count)
            return (n.map { floor(min($0 + extra, $0 * 1.35)) }, [0])
        }
        // Too many: the fewest pages of whole boxes, games spread as evenly as possible across them.
        var pageCount = 2
        while true {
            var groups: [Range<Int>] = [], start = 0
            for p in 0..<pageCount {
                let size = (n.count - start + (pageCount - p) - 1) / (pageCount - p)
                groups.append(start..<min(n.count, start + size)); start += size
            }
            if pageCount >= n.count || groups.allSatisfy({ !$0.isEmpty && used($0) <= gamesRoom }) {
                var w = n
                for g in groups where !g.isEmpty {
                    let extra = max(0, gamesRoom - used(g)) / CGFloat(g.count)
                    for i in g { w[i] = n[i] + extra }
                }
                return (w, groups.filter { !$0.isEmpty }.map(\.lowerBound))
            }
            pageCount += 1
        }
    }

    /// After a swipe, line the row up on a whole box and trim the end, so no box is left cut off.
    func didFinishInteracting(with scrubber: NSScrubber) { snapToPage() }
    func didCancelInteracting(with scrubber: NSScrubber) { snapToPage() }

    /// After a swipe, slide to the nearest page, so the row always shows whole boxes edge to edge.
    private func snapToPage() {
        guard !widths.isEmpty else { return }
        var starts: [CGFloat] = [], x: CGFloat = 0
        for w in widths { starts.append(x); x += w + Self.spacing }
        // How far the row is scrolled: where a visible box should be, minus where it is on screen.
        guard let i = (0..<widths.count).first(where: { i in
                  guard let v = scrubber.itemViewForItem(at: i) else { return false }
                  return !v.isHidden && v.superview != nil }),
              let v = scrubber.itemViewForItem(at: i), let sv = v.superview else { return }
        let offset = starts[i] - scrubber.convert(v.frame, from: sv).minX
        let page = pageStarts.min { abs(starts[$0] - offset) < abs(starts[$1] - offset) } ?? 0
        guard abs(starts[page] - offset) > 0.5 else { return }   // already lined up
        // Glide to the page by animating only the scroll position (animating the boxes themselves made
        // recycled boxes slide in from old spots). Falls back to a plain jump if the scroll view isn't found.
        if let clip = Self.scrollView(in: scrubber)?.contentView {
            let target = NSPoint(x: starts[page], y: clip.bounds.origin.y)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                clip.animator().setBoundsOrigin(target)
            }
        } else {
            scrubber.scrollItem(at: page, to: .leading)
        }
    }

    private static func scrollView(in v: NSView) -> NSScrollView? {
        for sub in v.subviews {
            if let s = sub as? NSScrollView { return s }
            if let s = scrollView(in: sub) { return s }
        }
        return nil
    }

    func numberOfItems(for scrubber: NSScrubber) -> Int { scores.games.count }

    func scrubber(_ scrubber: NSScrubber, viewForItemAt index: Int) -> NSScrubberItemView {
        let v = scrubber.makeItem(withIdentifier: Self.itemId, owner: nil) as? GameItemView ?? GameItemView()
        v.game = scores.games[index]
        return v
    }

    func scrubber(_ scrubber: NSScrubber, layout: NSScrubberFlowLayout, sizeForItemAt index: Int) -> NSSize {
        NSSize(width: index < widths.count ? widths[index] : ceil(GameItemView.width(of: scores.games[index])), height: 30)
    }
}

final class GameItemView: NSScrubberItemView {
    var game: NBAGame? { didSet { needsDisplay = true } }
    /// The breathing red "live" dot is its own little layer, animated by the graphics chip, so the
    /// whole box doesn't have to be redrawn 30 times a second (that made boxes flicker while scrolling).
    private let dot = CALayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        dot.backgroundColor = Self.liveRed.cgColor
        dot.cornerRadius = 2.5
        dot.isHidden = true
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1; pulse.toValue = 0.35
        pulse.duration = 0.8; pulse.autoreverses = true; pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.isRemovedOnCompletion = false
        dot.add(pulse, forKey: "pulse")
        layer?.addSublayer(dot)
    }
    required init?(coder: NSCoder) { fatalError() }
    // Scoreboard look: logo on each side, clock on top, score underneath. No team names (saves room).
    private static let scoreFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)
    private static let statusFont = NSFont.systemFont(ofSize: 9.5, weight: .semibold)
    private static let timeFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    private static let pad: CGFloat = 3, logo: CGFloat = 27, gap: CGFloat = 2, dash: CGFloat = 14
    private static let dotRoom: CGFloat = 8

    private static func width(_ s: String, _ f: NSFont) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: f]).size().width
    }
    private static func scoreW(_ g: NBAGame) -> CGFloat { max(width(g.awayScore, scoreFont), width(g.homeScore, scoreFont), width("00", scoreFont)) }

    static func width(of g: NBAGame) -> CGFloat {
        let middle = g.state == "pre"
            ? width(g.status, timeFont)
            : max(scoreW(g) * 2 + dash, width(g.status, statusFont) + (g.state == "in" ? dotRoom : 0))
        let away = slot(logoSize(g.awayLogo)), home = slot(logoSize(g.homeLogo))
        return ceil(middle + away + home) + 2 * (pad + gap)
    }

    /// Every logo is sized so it covers about the same amount of the bar, whatever its shape:
    /// a round logo fills a square, while a wide, thin one (the Pelicans') gets more width.
    static func logoSize(_ link: String) -> NSSize {
        guard let img = NBAScores.logos[link], img.size.width > 0, img.size.height > 0 else {
            return NSSize(width: logo, height: logo)
        }
        let aspect = img.size.width / img.size.height
        let ink = max(NBAScores.ink[link] ?? 0.75, 0.35)
        let target = logo * logo * 0.8                       // how much logo should show, in square points
        var h = (target / ink / aspect).squareRoot(), w = h * aspect
        let k = min(1, 28 / h, 44 / w)                        // never taller than 28 (the bar is 30) or wider than 44
        h *= k; w *= k
        return NSSize(width: w, height: h)
    }
    /// The width a logo takes up in the box (at least the usual square).
    static func slot(_ size: NSSize) -> CGFloat { max(logo, ceil(size.width)) }

    static let gold = NSColor(srgbRed: 1, green: 0.8, blue: 0.25, alpha: 1)
    static let liveOrange = NSColor(srgbRed: 1, green: 0.62, blue: 0.2, alpha: 1)
    static let liveRed = NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1)

    private func text(_ s: String, _ f: NSFont, _ c: NSColor, centerX: CGFloat, y: CGFloat) {
        let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c])
        a.draw(at: NSPoint(x: centerX - a.size().width / 2, y: y))
    }

    /// Shows the live dot at `r`; every redraw hides it first, so only live games keep it.
    private func placeDot(_ r: NSRect) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        dot.frame = r; dot.isHidden = false
        CATransaction.commit()
    }

    override func draw(_ dirtyRect: NSRect) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        dot.isHidden = true
        CATransaction.commit()
        guard let g = game else { return }
        let now = CACurrentMediaTime()
        // 1 right after a basket, fading to 0 over flashSeconds.
        let flash = NBAScores.flashes[g.id]
        let glow = flash.map { max(0, 1 - (now - $0.at) / NBAScores.flashSeconds) } ?? 0

        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: 7, yRadius: 7)
        NSColor(white: 1, alpha: 0.14).setFill()
        box.fill()

        // Logos: away on the left, home on the right. The team that just scored glows gold.
        let awayImg = NBAScores.logos[g.awayLogo], homeImg = NBAScores.logos[g.homeLogo]
        let aS = Self.logoSize(g.awayLogo), hS = Self.logoSize(g.homeLogo)
        let aSlot = Self.slot(aS), hSlot = Self.slot(hS)
        let awayR = NSRect(x: Self.pad + (aSlot - aS.width) / 2, y: (bounds.height - aS.height) / 2, width: aS.width, height: aS.height)
        let homeR = NSRect(x: bounds.maxX - Self.pad - hSlot + (hSlot - hS.width) / 2, y: (bounds.height - hS.height) / 2,
                           width: hS.width, height: hS.height)
        if let flash, glow > 0 {
            let r = (flash.home ? homeR : awayR).insetBy(dx: -1.5, dy: -1.5)
            let ring = NSBezierPath(ovalIn: r)
            Self.gold.withAlphaComponent(0.28 * glow).setFill(); ring.fill()
            Self.gold.withAlphaComponent(glow).setStroke(); ring.lineWidth = 1.5; ring.stroke()
        }
        awayImg?.draw(in: awayR)
        homeImg?.draw(in: homeR)

        // The clock and score sit centered in the space between the two logos.
        let mid = ((Self.pad + aSlot + Self.gap) + (bounds.maxX - Self.pad - hSlot - Self.gap)) / 2
        if g.state == "pre" {
            // Before tip-off: just the time, between the two logos.
            text(g.status, Self.timeFont, NSColor(white: 1, alpha: 0.85), centerX: mid, y: (bounds.height - 15) / 2)
            return
        }

        // Score line: away score, a dash, home score. The scorer's number lights up gold.
        let sw = Self.scoreW(g)
        let awayX = mid - Self.dash / 2 - sw / 2, homeX = mid + Self.dash / 2 + sw / 2
        let lit = NSColor.white.blended(withFraction: glow, of: Self.gold) ?? Self.gold
        let awayC = (flash.map { !$0.home } ?? false) && glow > 0 ? lit : NSColor.white
        let homeC = (flash.map { $0.home } ?? false) && glow > 0 ? lit : NSColor.white
        text(g.awayScore, Self.scoreFont, awayC, centerX: awayX, y: 1)
        text("–", Self.scoreFont, NSColor(white: 1, alpha: 0.45), centerX: mid, y: 1)
        text(g.homeScore, Self.scoreFont, homeC, centerX: homeX, y: 1)

        // Top line: "+2" over the team that just scored, otherwise the clock / Final.
        if let flash, glow > 0 {
            text("+\(flash.points)", Self.statusFont, Self.gold, centerX: flash.home ? homeX : awayX, y: 17)
        } else {
            let color = g.state == "in" ? Self.liveOrange : NSColor(white: 1, alpha: 0.75)
            let tw = Self.width(g.status, Self.statusFont) + (g.state == "in" ? Self.dotRoom : 0)
            var x = mid - tw / 2
            if g.state == "in" {
                placeDot(NSRect(x: x, y: 20.5, width: 5, height: 5))
                x += Self.dotRoom
            }
            NSAttributedString(string: g.status, attributes: [.font: Self.statusFont, .foregroundColor: color]).draw(at: NSPoint(x: x, y: 17))
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarDelegate {
    let trayId = NSTouchBarItem.Identifier("com.nbascores.tray")
    let stageId = NSTouchBarItem.Identifier("com.nbascores.stage")
    let emptyId = NSTouchBarItem.Identifier("com.nbascores.empty")
    let scores = NBAScores()
    /// One bar for both states (the NBA logo alone, or today's games). Switching inside it lets us
    /// animate the change ourselves instead of macOS sliding a whole new bar in.
    var bar: NSTouchBar!
    let stage = NSView()
    private(set) var showingScores = false
    var scoresView: ScoresView!
    var logoButton: NSButton!
    var trayButton: NSButton!
    var timer: Timer?
    /// The league logo from ESPN, once it has loaded.
    var leagueLogo: NSImage?
    /// The logo key grows to fit its text ("12 games today" is wider than "4 games today").
    var keyWidth: NSLayoutConstraint!

    func applicationDidFinishLaunching(_ n: Notification) {
        scoresView = ScoresView(scores: scores)
        scoresView.widthAnchor.constraint(equalToConstant: ScoresView.barWidth).isActive = true   // up to the Control Strip
        scoresView.onBadgeTap = { [weak self] in self?.showHome() }
        scores.onChange = { [weak self] in self?.scoresView.reload(); self?.updateLogoKey() }

        logoButton = NSButton(image: Badge.image(height: 28), target: self, action: #selector(showScores))
        logoButton.isBordered = false
        logoButton.imageScaling = .scaleProportionallyDown
        keyWidth = logoButton.widthAnchor.constraint(equalToConstant: 72)
        keyWidth.isActive = true

        stage.translatesAutoresizingMaskIntoConstraints = false
        for v in [logoButton!, scoresView!] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; stage.addSubview(v) }
        NSLayoutConstraint.activate([
            stage.widthAnchor.constraint(equalToConstant: ScoresView.barWidth), stage.heightAnchor.constraint(equalToConstant: 30),
            logoButton.leadingAnchor.constraint(equalTo: stage.leadingAnchor), logoButton.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            scoresView.leadingAnchor.constraint(equalTo: stage.leadingAnchor), scoresView.topAnchor.constraint(equalTo: stage.topAnchor),
            scoresView.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
        ])
        scoresView.isHidden = true
        bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [stageId]
        bar.escapeKeyReplacementItemIdentifier = emptyId   // no ✕ where the Esc key would be

        // A Control Strip button too: it brings the logo back if something covers it.
        // Having one also keeps brightness/volume showing on the right.
        let tray = NSCustomTouchBarItem(identifier: trayId)
        trayButton = NSButton(image: Badge.image(height: 24), target: self, action: #selector(showHome))
        trayButton.isBordered = false
        trayButton.imageScaling = .scaleProportionallyDown
        tray.view = trayButton
        PrivateTouchBar.addSystemTrayItem(tray)
        PrivateTouchBar.setControlStripPresence(trayId, true)

        // The official league logo, from ESPN (loaded when the app runs, not shipped inside it).
        URLSession.shared.dataTask(with: URL(string: "https://a.espncdn.com/i/teamlogos/leagues/500/nba.png")!) { data, _, _ in
            guard let data, let logo = NSImage(data: data) else { return }
            logo.size = NSSize(width: 30, height: 30)
            DispatchQueue.main.async {
                self.leagueLogo = logo
                self.updateLogoKey()
                self.trayButton.image = logo
            }
        }.resume()


        scores.refresh()
        // ESPN updates live scores about every 10 s (measured), so check every 5 s while a game is
        // live, and once a minute otherwise.
        var lastCheck = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            guard let self else { return }
            let live = self.scores.games.contains { $0.state == "in" }
            if live || Date().timeIntervalSince(lastCheck) >= 60 {
                lastCheck = Date()
                self.scores.refresh()
            }
        }
        // macOS doesn't bring a bar back once something covers it, so put the logo back on every app
        // switch and screen unlock (what MTMR does too).
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(restoreHome), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(restoreHome), name: .init("com.apple.screenIsUnlocked"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(pause), name: .init("com.nbascores.pause"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(resume), name: .init("com.nbascores.resume"), object: nil)
        showHome()
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: id)
        switch id {
        case stageId: item.view = stage
        case emptyId:
            let empty = NSView(frame: NSRect(x: 0, y: 0, width: 0, height: 30))
            empty.isHidden = true
            item.view = empty
        default: return nil
        }
        return item
    }

    /// A wide grey key with the logo filling its height (the logo is tall and thin, so on its own it's tiny).
    /// Redraws the logo key with today's count: how many games, and how many are live right now.
    func updateLogoKey() {
        let games = scores.games
        let live = games.filter { $0.state == "in" }.count
        // Top: how many games are live right now. Underneath: how many games there are today.
        let line1 = games.isEmpty ? "" : "\(live) live"
        let line2 = games.isEmpty ? "" : "\(games.count) \(games.count == 1 ? "game" : "games") today"
        // Logo + gap take ~27 points (more for the stand-in badge before ESPN's logo loads), then the text, then a margin.
        let textW = max(Self.textWidth(line1, Self.keyTop) + (live > 0 ? 8 : 0), Self.textWidth(line2, Self.keySmall))
        let lead: CGFloat = leagueLogo != nil ? 27 : 6 + Badge.image(height: 22).size.width + 6
        let w = line1.isEmpty ? 72 : ceil(lead + textW + 9)
        keyWidth.constant = w
        logoButton.image = Self.key(with: leagueLogo, line1: line1, line2: line2, live: live > 0,
                                    size: NSSize(width: w, height: 30))
    }

    static let keyTop = NSFont.systemFont(ofSize: 11, weight: .semibold)
    static let keySmall = NSFont.systemFont(ofSize: 9.5, weight: .semibold)
    static func textWidth(_ s: String, _ f: NSFont) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: f]).size().width
    }

    /// A grey key: the league logo on the left and the day's count beside it.
    static func key(with logo: NSImage?, line1: String, line2: String, live: Bool, size: NSSize) -> NSImage {
        NSImage(size: size, flipped: false) { r in
            NSColor(white: 1, alpha: 0.2).setFill()
            NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
            let h = r.height - 4
            var textX: CGFloat = 8
            if let logo {
                // The ESPN picture has empty space around the logo (500x500, logo at x 149-351, y 20-479).
                let crop = NSRect(x: 149, y: 20, width: 203, height: 460)
                let w = h * crop.width / crop.height
                logo.draw(in: NSRect(x: 8, y: 2, width: w, height: h),
                          from: NSRect(x: crop.minX / 500 * logo.size.width, y: crop.minY / 500 * logo.size.height,
                                       width: crop.width / 500 * logo.size.width, height: crop.height / 500 * logo.size.height),
                          operation: .sourceOver, fraction: 1)
                textX = 8 + w + 7
            } else {
                let b = Badge.image(height: 22)
                b.draw(in: NSRect(x: 6, y: (r.height - 22) / 2, width: b.size.width, height: 22))
                textX = 6 + b.size.width + 6
            }
            let top = keyTop, small = keySmall
            guard !line1.isEmpty else { return true }   // still loading
            // Live count on top, with a red dot when any game is on.
            var x = textX
            if live {
                GameItemView.liveRed.setFill()
                NSBezierPath(ovalIn: NSRect(x: x, y: 19, width: 5, height: 5)).fill()
                x += 8
            }
            NSAttributedString(string: line1, attributes: [.font: top,
                .foregroundColor: live ? GameItemView.liveOrange : NSColor(white: 1, alpha: 0.6)])
                .draw(at: NSPoint(x: x, y: 14.5))
            // Today's total underneath.
            NSAttributedString(string: line2, attributes: [.font: small, .foregroundColor: NSColor.white])
                .draw(at: NSPoint(x: textX, y: 2))
            return true
        }
    }

    /// Back to just the NBA logo: the games slide out, then the logo key slides back in.
    @objc func showHome() {
        if !bar.isVisible { present(bar) }
        guard showingScores else { return }
        showingScores = false
        scoresView.animateOut { [weak self] in
            guard let self else { return }
            self.scoresView.isHidden = true
            self.logoButton.isHidden = false
            slideFade(self.logoButton, dx: (-18, 0), alpha: (0, 1), delay: 0, duration: 0.18, spring: true)
        }
    }

    /// Tap the logo: it slides away, the ✕ takes its place and today's games cascade in.
    @objc func showScores() {
        scores.refresh()
        if !bar.isVisible { present(bar) }
        guard !showingScores else { return }
        showingScores = true
        slideFade(logoButton, dx: (0, -14), alpha: (1, 0), delay: 0, duration: 0.12, spring: false, keep: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.showingScores else { return }
            self.logoButton.isHidden = true
            resetAnimation(self.logoButton)
            self.scoresView.isHidden = false
            self.scoresView.animateIn()
        }
    }

    private func present(_ bar: NSTouchBar) {
        PrivateTouchBar.showCloseBox(false)
        PrivateTouchBar.present(bar, trayId: trayId)
        DispatchQueue.main.async { Self.hideCloseButtons() }
    }

    /// Another app can ask NBA Scores not to come back on top for a while (say, while it shows
    /// something you need to answer): post "com.nbascores.pause", then "com.nbascores.resume".
    private var paused = false
    @objc private func pause() { paused = true }
    @objc private func resume() { paused = false }

    /// Puts the logo back if nothing of ours is showing.
    @objc func restoreHome() {
        guard !paused, !bar.isVisible else { return }
        present(bar)
    }

    /// The close-box setting alone doesn't remove every ✕, so hide any that's left.
    static func hideCloseButtons() {
        guard let cls = NSClassFromString("NSFunctionRow") as? NSObject.Type else { return }
        let sel = NSSelectorFromString("_topLevelFunctionRowViews")
        guard cls.responds(to: sel), let views = cls.perform(sel)?.takeUnretainedValue() as? [NSView] else { return }
        func strip(_ v: NSView) {
            if let b = v as? NSButton {
                let title = b.title.lowercased(), img = b.image?.name() ?? ""
                if title == "x" || title == "esc" || img.contains("close") || img.contains("dismiss") || b.action == NSSelectorFromString("dismiss:") {
                    b.isHidden = true
                    b.frame = .zero
                }
            }
            v.subviews.forEach(strip)
        }
        views.forEach(strip)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

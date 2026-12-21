import SwiftUI
import UIKit

/// Everything that decides what the keys look like. When it changes, the surface redraws; otherwise typing costs no drawing at all.
struct KeySurfaceState: Equatable {
    var layout: KeyLayout = .latin
    var layer: KeyLayer = .letters
    var shift: ShiftState = .off
    var globe = false
    /// "send", "search"… from the app being typed in; nil shows the return arrow.
    var returnTitle: String?
    /// The small letters in the corner of the space bar.
    var badge = ""
    var material = Materials.system
    var canMoveCursor = false

    var uppercase: Bool { layer == .letters && shift != .off && KeyLayouts.hasCase(layout) }
    func display(_ s: String) -> String { uppercase ? s.uppercased() : s }
}

/// The keys. One view handles every touch, so there are no dead gaps between keys and
/// fast typing with two thumbs never drops or swaps a letter.
final class KeySurfaceView: UIView {
    var onAction: (KeyAction) -> Void = { _ in }
    var onTouchDown: () -> Void = {}
    var onCursor: (Int) -> Void = { _ in }
    /// Gives the globe key its system behaviour (tap to switch, hold for the list). Only the keyboard extension can.
    var configureGlobe: ((UIButton) -> Void)?

    private(set) var state = KeySurfaceState()
    private(set) var rows: [[KeyCapView]] = []
    private var presses: [ObjectIdentifier: Press] = [:]
    private var laidOutSize = CGSize.zero

    private final class Press {
        var cap: KeyCapView?
        let origin: CGPoint
        /// Its key has already done its job; lifting the finger does nothing more.
        var fired = false
        var fromLayerKey = false
        var timer: Timer?
        var callout: CalloutView?
        var options: OptionsView?
        var cursorX: CGFloat?
        init(cap: KeyCapView, origin: CGPoint) { self.cap = cap; self.origin = origin }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        // Keys sit where Apple puts them, even when the iPhone is set to a right-to-left language.
        semanticContentAttribute = .forceLeftToRight
        // iOS sends no touches to fully transparent parts of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.005)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: KeySurfaceView, _: UITraitCollection) in view.recolor() }
        build()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Drawing

    func apply(_ new: KeySurfaceState) {
        guard new != state else { return }
        let old = state
        state = new
        if new.layout != old.layout || new.layer != old.layer || new.globe != old.globe {
            build()
            if window != nil, !UIAccessibility.isReduceMotionEnabled { rise() }
        } else {
            recolor()
        }
    }

    private func build() {
        rows.joined().forEach { $0.removeFromSuperview() }
        for press in presses.values { letGo(press); press.cap = nil }
        rows = KeyLayouts.rows(layout: state.layout, layer: state.layer, globe: state.globe).map { row in
            row.map { key in
                let cap = KeyCapView(key: key)
                cap.onActivate = { [weak self] in self?.onAction(key.action) }
                addSubview(cap)
                if key.action == .globe {
                    let button = UIButton()
                    button.accessibilityLabel = "Next keyboard"
                    cap.host(button)
                    configureGlobe?(button)
                }
                return cap
            }
        }
        laidOutSize = .zero
        recolor()
        setNeedsLayout()
    }

    private func recolor() {
        for cap in rows.joined() { cap.dress(for: state, traits: traitCollection) }
    }

    /// The caps come up from below in a quick wave when the layer changes.
    private func rise() {
        layoutIfNeeded()
        for (r, row) in rows.enumerated() {
            for (c, cap) in row.enumerated() {
                cap.pressDown(animated: false)
                cap.springUp(delay: Double(r) * 0.012 + Double(c) * 0.008)
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize, bounds.width > 0 else { return }
        laidOutSize = bounds.size
        let gapX: CGFloat = 6, edge: CGFloat = 3.6
        let unit = (bounds.width - edge * 2) / KeyLayouts.units(layout: state.layout, layer: state.layer)
        let rowHeight = bounds.height / CGFloat(rows.count)
        let gapY: CGFloat = rowHeight < 46 ? 6 : 9.5
        let scale = max(traitCollection.displayScale, 1)
        let snap = { (v: CGFloat) in (v * scale).rounded() / scale }
        for (r, row) in rows.enumerated() {
            var x = edge
            for cap in row {
                x += cap.key.before * unit
                let left = snap(x + gapX / 2), right = snap(x + cap.key.width * unit - gapX / 2)
                cap.frame = CGRect(x: left, y: snap(CGFloat(r) * rowHeight + gapY / 2), width: right - left, height: snap(rowHeight - gapY))
                x += cap.key.width * unit
            }
        }
    }

    /// The nearest key, so a touch between two keys still counts.
    private func cap(at p: CGPoint) -> KeyCapView? {
        guard !rows.isEmpty, bounds.height > 0 else { return nil }
        let r = min(max(Int(p.y / (bounds.height / CGFloat(rows.count))), 0), rows.count - 1)
        let distance = { (cap: KeyCapView) in max(cap.frame.minX - p.x, p.x - cap.frame.maxX, 0) }
        return rows[r].min { distance($0) < distance($1) }
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            guard let cap = cap(at: point) else { continue }
            // Typing with two thumbs: the next key going down finishes the one before it, in the right order.
            for other in presses.values where !other.fired && other.options == nil && other.cursorX == nil {
                if let key = other.cap?.key, key.typesText { finish(other) }
            }
            let press = Press(cap: cap, origin: point)
            presses[ObjectIdentifier(touch)] = press
            onTouchDown()
            down(press)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let press = presses[ObjectIdentifier(touch)] else { continue }
            let point = touch.location(in: self)
            if let options = press.options {
                options.select(x: point.x)
            } else if let last = press.cursorX {
                let steps = Int((point.x - last) / 8)
                if steps != 0 {
                    onCursor(steps)
                    press.cursorX = last + CGFloat(steps) * 8
                }
            } else if press.fired, !press.fromLayerKey {
                continue
            } else if press.cap?.key.action == .space {
                if state.canMoveCursor, abs(point.x - press.origin.x) > 12 { startCursor(press, at: point.x) }
            } else if press.fromLayerKey || press.cap?.isLetter == true {
                // Sliding onto another letter picks that letter instead.
                guard let next = cap(at: point), next !== press.cap, next.isLetter else { continue }
                letGo(press)
                press.cap = next
                press.fired = false
                down(press)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let press = presses.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            finish(press)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let press = presses.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            if press.cursorX != nil { dimLegends(false) }
            letGo(press)
        }
    }

    private func down(_ press: Press) {
        guard let cap = press.cap else { return }
        cap.pressDown(animated: true)
        switch cap.key.action {
        case .char:
            showCallout(press)
            if !cap.key.alternates.isEmpty { after(0.34, press) { [weak self] in self?.openOptions(press) } }
        case .delete:
            press.fired = true
            onAction(.delete)
            after(0.4, press) { [weak self] in self?.repeatDelete(press, count: 0) }
        case .shift:
            press.fired = true
            onAction(.shift)
        case .layer:
            press.fired = true
            press.fromLayerKey = true
            onAction(cap.key.action)
        case .space:
            if state.canMoveCursor { after(0.4, press) { [weak self] in self?.startCursor(press, at: press.origin.x) } }
        case .deleteWord, .returnKey, .emoji, .globe:
            break
        }
    }

    /// The finger lifted, or the next key went down.
    private func finish(_ press: Press) {
        let cap = press.cap
        let picked = press.options?.selected
        if press.cursorX != nil {
            dimLegends(false)
            press.fired = true
        }
        letGo(press)
        guard !press.fired, let cap else { return }
        press.fired = true
        onAction(picked.map { KeyAction.char($0) } ?? cap.key.action)
        // Slid from the numbers key to a number: type it and go straight back to letters.
        if press.fromLayerKey, state.layer != .letters { onAction(.layer(.letters)) }
    }

    private func letGo(_ press: Press) {
        press.timer?.invalidate()
        press.callout?.removeFromSuperview()
        press.options?.removeFromSuperview()
        press.timer = nil
        press.callout = nil
        press.options = nil
        press.cap?.springUp()
    }

    private func after(_ seconds: TimeInterval, _ press: Press, _ work: @escaping () -> Void) {
        press.timer?.invalidate()
        press.timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in work() }
    }

    /// Letter by letter at first, then whole words.
    private func repeatDelete(_ press: Press, count: Int) {
        let words = count >= 18
        onTouchDown()
        onAction(words ? .deleteWord : .delete)
        after(words ? 0.26 : 0.085, press) { [weak self] in self?.repeatDelete(press, count: count + 1) }
    }

    private func showCallout(_ press: Press) {
        guard let cap = press.cap, case .char(let c) = cap.key.action else { return }
        let callout = CalloutView(text: KeyLayouts.legend(state.display(c)), cap: cap, colors: state.material.key, area: bounds, traits: traitCollection)
        addSubview(callout)
        callout.pop()
        press.callout = callout
    }

    private func openOptions(_ press: Press) {
        guard let cap = press.cap, case .char(let c) = cap.key.action else { return }
        press.callout?.removeFromSuperview()
        press.callout = nil
        let options = OptionsView(options: ([c] + cap.key.alternates).map(state.display), cap: cap, material: state.material, area: bounds, traits: traitCollection)
        addSubview(options)
        options.pop()
        press.options = options
        onTouchDown()
    }

    private func startCursor(_ press: Press, at x: CGFloat) {
        press.timer?.invalidate()
        press.cursorX = x
        onTouchDown()
        dimLegends(true)
    }

    private func dimLegends(_ on: Bool) {
        UIView.animate(withDuration: 0.18) { self.rows.joined().forEach { $0.legendAlpha = on ? 0.12 : 1 } }
    }

    // MARK: Demonstration (onboarding)

    /// Presses a letter as a finger would, without typing anything.
    func demonstrate(_ character: Character) {
        let action = character == " " ? KeyAction.space : .char(String(character))
        guard let cap = rows.joined().first(where: { $0.key.action == action }) else { return }
        let press = Press(cap: cap, origin: .zero)
        cap.pressDown(animated: true)
        showCallout(press)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in self?.letGo(press) }
    }
}

private extension KeyDef {
    var isModifier: Bool {
        switch action {
        case .char(let c): return KeyLayouts.legend(c) != c
        case .space: return false
        default: return true
        }
    }

    var typesText: Bool {
        switch action {
        case .char, .space: return true
        default: return false
        }
    }
}

// MARK: - One key

final class KeyCapView: UIView {
    static let travel: CGFloat = 4
    static let radius: CGFloat = 8.5

    let key: KeyDef
    var onActivate: () -> Void = {}
    var legendAlpha: CGFloat = 1 { didSet { [legend, icon, badge].forEach { $0.alpha = legendAlpha } } }
    var isLetter: Bool { if case .char = key.action { return true } else { return false } }

    private final class Face: UIView {
        override class var layerClass: AnyClass { CAGradientLayer.self }
        var gradient: CAGradientLayer { layer as! CAGradientLayer }
    }

    private let face = Face()
    private let legend = UILabel()
    private let icon = UIImageView()
    private let badge = UILabel()

    init(key: KeyDef) {
        self.key = key
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        for l in [layer, face.layer] {
            l.cornerRadius = Self.radius
            l.cornerCurve = .continuous
        }
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: 2)
        face.layer.borderWidth = 0.5
        legend.textAlignment = .center
        legend.adjustsFontSizeToFitWidth = true
        legend.minimumScaleFactor = 0.6
        legend.baselineAdjustment = .alignCenters
        icon.contentMode = .center
        badge.font = .systemFont(ofSize: 12, weight: .medium)
        badge.textAlignment = .right
        addSubview(face)
        [legend, icon, badge].forEach(face.addSubview)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Lets a real button sit on this key (the globe needs one).
    func host(_ button: UIButton) {
        isUserInteractionEnabled = true
        isAccessibilityElement = false
        button.frame = bounds
        button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(button)
    }

    override func accessibilityActivate() -> Bool {
        onActivate()
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: Self.radius).cgPath
        let size = CGSize(width: bounds.width, height: bounds.height - Self.travel)
        face.bounds = CGRect(origin: .zero, size: size)
        face.center = CGPoint(x: size.width / 2, y: size.height / 2)
        legend.frame = face.bounds.insetBy(dx: 2, dy: 0)
        icon.frame = face.bounds
        badge.frame = CGRect(x: 0, y: size.height - 20, width: size.width - 9, height: 16)
    }

    /// Colours the key and prints what's on it.
    func dress(for state: KeySurfaceState, traits: UITraitCollection) {
        let arabic = state.layout == .arabic
        var colors = key.isModifier ? state.material.modifier : state.material.key
        var text: String?, symbol: String?, size: CGFloat = 16, spoken = ""
        switch key.action {
        case .char(let c):
            text = KeyLayouts.legend(state.display(c))
            size = arabic && state.layer == .letters ? 25 : 24
            spoken = state.display(c)
        case .shift:
            symbol = state.shift == .locked ? "capslock.fill" : state.shift == .on ? "shift.fill" : "shift"
            spoken = state.shift == .locked ? "Caps lock on" : "Shift"
        case .delete, .deleteWord:
            symbol = arabic ? "delete.right" : "delete.left"
            spoken = "Delete"
        case .layer(let l):
            text = KeyLayouts.layerTitle(l, layout: state.layout)
            spoken = l == .letters ? "Letters" : l == .numbers ? "Numbers" : "Symbols"
        case .emoji:
            symbol = "face.smiling"
            spoken = "Emoji"
        case .globe:
            symbol = "globe"
        case .space:
            spoken = "Space"
        case .returnKey:
            if let title = state.returnTitle {
                text = title
                colors = state.material.accent
            } else {
                symbol = arabic ? "arrow.turn.down.right" : "return"
            }
            spoken = state.returnTitle ?? "Return"
        }
        layer.backgroundColor = colors.side.resolvedColor(with: traits).cgColor
        face.gradient.colors = [colors.top, colors.bottom].map { $0.resolvedColor(with: traits).cgColor }
        face.layer.borderColor = UIColor.white.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.10 : 0.5).cgColor
        legend.text = text
        legend.font = .systemFont(ofSize: size, weight: isLetter && !arabic ? .regular : .medium)
        legend.textColor = colors.legend
        icon.image = symbol.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)) }
        icon.tintColor = colors.legend
        badge.text = key.action == .space ? state.badge : nil
        badge.textColor = colors.legend.withAlphaComponent(0.4)
        accessibilityLabel = spoken
    }

    func pressDown(animated: Bool) {
        let move = { self.face.transform = CGAffineTransform(translationX: 0, y: Self.travel) }
        if animated {
            UIView.animate(withDuration: 0.04, delay: 0, options: [.beginFromCurrentState, .curveEaseOut], animations: move)
        } else {
            move()
        }
    }

    func springUp(delay: TimeInterval = 0) {
        if UIAccessibility.isReduceMotionEnabled {
            face.transform = .identity
        } else {
            UIView.animate(withDuration: 0.34, delay: delay, usingSpringWithDamping: 0.42, initialSpringVelocity: 9,
                           options: [.beginFromCurrentState, .allowUserInteraction]) { self.face.transform = .identity }
        }
    }
}

// MARK: - The enlarged letter above a pressed key

private final class CalloutView: UIView {
    init(text: String, cap: KeyCapView, colors: CapColors, area: CGRect, traits: UITraitCollection) {
        let key = cap.frame
        let width = max(key.width + 22, 50), height: CGFloat = 50
        let x = min(max(key.midX - width / 2, 2), area.width - width - 2)
        let box = CGRect(x: x, y: key.minY - height - 2, width: width, height: key.maxY - key.minY + height + 2)
        super.init(frame: box)
        isUserInteractionEnabled = false
        let head = CGRect(x: 0, y: 0, width: width, height: height)
        let stem = key.offsetBy(dx: -box.minX, dy: -box.minY)
        let shape = CAShapeLayer()
        shape.path = Self.outline(head: head, stem: stem)
        shape.fillColor = colors.top.resolvedColor(with: traits).cgColor
        shape.shadowColor = UIColor.black.cgColor
        shape.shadowOpacity = 0.35
        shape.shadowRadius = 5
        shape.shadowOffset = CGSize(width: 0, height: 2)
        layer.addSublayer(shape)
        let label = UILabel(frame: head.insetBy(dx: 4, dy: 0))
        label.text = text
        label.font = .systemFont(ofSize: 33)
        label.adjustsFontSizeToFitWidth = true
        label.textAlignment = .center
        label.textColor = colors.legend
        addSubview(label)
        // Grows out of the key itself.
        layer.anchorPoint = CGPoint(x: stem.midX / box.width, y: 1)
        frame = box
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func pop() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        transform = CGAffineTransform(scaleX: 0.86, y: 0.72)
        UIView.animate(withDuration: 0.2, delay: 0, usingSpringWithDamping: 0.62, initialSpringVelocity: 6) { self.transform = .identity }
    }

    /// A rounded head that narrows smoothly into the key it came from.
    private static func outline(head h: CGRect, stem s: CGRect) -> CGPath {
        let p = CGMutablePath(), r: CGFloat = 12, q = KeyCapView.radius
        let shoulder = h.maxY - 13, neck = s.minY + 7
        p.move(to: CGPoint(x: h.minX + r, y: h.minY))
        p.addLine(to: CGPoint(x: h.maxX - r, y: h.minY))
        p.addQuadCurve(to: CGPoint(x: h.maxX, y: h.minY + r), control: CGPoint(x: h.maxX, y: h.minY))
        p.addLine(to: CGPoint(x: h.maxX, y: shoulder))
        p.addCurve(to: CGPoint(x: s.maxX, y: neck), control1: CGPoint(x: h.maxX, y: h.maxY), control2: CGPoint(x: s.maxX, y: h.maxY - 6))
        p.addLine(to: CGPoint(x: s.maxX, y: s.maxY - q))
        p.addQuadCurve(to: CGPoint(x: s.maxX - q, y: s.maxY), control: CGPoint(x: s.maxX, y: s.maxY))
        p.addLine(to: CGPoint(x: s.minX + q, y: s.maxY))
        p.addQuadCurve(to: CGPoint(x: s.minX, y: s.maxY - q), control: CGPoint(x: s.minX, y: s.maxY))
        p.addLine(to: CGPoint(x: s.minX, y: neck))
        p.addCurve(to: CGPoint(x: h.minX, y: shoulder), control1: CGPoint(x: s.minX, y: h.maxY - 6), control2: CGPoint(x: h.minX, y: h.maxY))
        p.addLine(to: CGPoint(x: h.minX, y: h.minY + r))
        p.addQuadCurve(to: CGPoint(x: h.minX + r, y: h.minY), control: CGPoint(x: h.minX, y: h.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Letters offered by a held key (slide to choose, lift to type)

private final class OptionsView: UIView {
    private(set) var selected: String
    private let options: [String]
    private let cells: [UILabel]
    private let marker = UIView()
    private let legend: UIColor
    private let chosen: UIColor

    init(options: [String], cap: KeyCapView, material: KeyMaterial, area: CGRect, traits: UITraitCollection) {
        // Grows towards the side with more room, always starting from the key itself.
        let rightward = cap.frame.midX < area.midX
        self.options = rightward ? options : options.reversed()
        selected = options[0]
        legend = material.key.legend
        chosen = material.accent.legend
        cells = self.options.map { text in
            let label = UILabel()
            label.text = KeyLayouts.legend(text)
            label.font = .systemFont(ofSize: 25)
            label.textAlignment = .center
            return label
        }
        let pad: CGFloat = 5
        let cell = min(max(cap.frame.width + 4, 36), (area.width - 4 - pad * 2) / CGFloat(options.count))
        let width = cell * CGFloat(options.count) + pad * 2
        let start = rightward ? cap.frame.midX - cell / 2 - pad : cap.frame.midX + cell / 2 + pad - width
        super.init(frame: CGRect(x: min(max(start, 2), area.width - width - 2), y: cap.frame.minY - 56, width: width, height: 52))
        isUserInteractionEnabled = false
        backgroundColor = material.key.top.resolvedColor(with: traits)
        layer.cornerRadius = 13
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.4
        layer.shadowRadius = 7
        layer.shadowOffset = CGSize(width: 0, height: 3)
        marker.backgroundColor = material.accent.top
        marker.layer.cornerRadius = 9
        marker.layer.cornerCurve = .continuous
        addSubview(marker)
        for (i, label) in cells.enumerated() {
            label.frame = CGRect(x: pad + CGFloat(i) * cell, y: pad, width: cell, height: 52 - pad * 2)
            addSubview(label)
        }
        highlight()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func select(x: CGFloat) {
        guard let first = cells.first else { return }
        let i = min(max(Int((x - frame.minX - first.frame.minX) / first.frame.width), 0), cells.count - 1)
        guard options[i] != selected else { return }
        selected = options[i]
        UIView.animate(withDuration: 0.16, delay: 0, options: [.beginFromCurrentState, .curveEaseOut], animations: highlight)
    }

    private func highlight() {
        for (i, label) in cells.enumerated() {
            let on = options[i] == selected
            label.textColor = on ? chosen : legend
            if on { marker.frame = label.frame }
        }
    }

    func pop() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        transform = CGAffineTransform(translationX: 0, y: 14).scaledBy(x: 0.92, y: 0.8)
        UIView.animate(withDuration: 0.26, delay: 0, usingSpringWithDamping: 0.68, initialSpringVelocity: 5) { self.transform = .identity }
    }
}

// MARK: - SwiftUI

struct KeySurface: UIViewRepresentable {
    let state: KeySurfaceState
    var onAction: (KeyAction) -> Void = { _ in }
    var onTouchDown: () -> Void = {}
    var onCursor: (Int) -> Void = { _ in }
    var configureGlobe: ((UIButton) -> Void)?

    func makeUIView(context: Context) -> KeySurfaceView { KeySurfaceView() }

    func updateUIView(_ view: KeySurfaceView, context: Context) {
        view.onAction = onAction
        view.onTouchDown = onTouchDown
        view.onCursor = onCursor
        view.configureGlobe = configureGlobe
        view.apply(state)
    }
}

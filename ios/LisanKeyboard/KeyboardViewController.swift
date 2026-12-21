import UIKit
import SwiftUI

final class KeyboardViewController: UIInputViewController {
    private var model: KeyboardModel!
    private var height: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        // Without Full Access iOS keeps the shared settings from the keyboard, so it also keeps its own copy.
        let settings = LisanSettings(store: AppGroup.defaults, mirror: UserDefaults.standard)
        model = KeyboardModel(settings: settings)
        model.proxy = { [weak self] in self?.textDocumentProxy }

        let root = KeyboardRootView(model: model, settings: settings, passes: model.passes) { [weak self] button in
            guard let self else { return }
            // Tap to switch keyboards, hold for the list. iOS handles both.
            button.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        }
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.safeAreaRegions = []
        addChild(host)
        view.addSubview(host.view)
        height = view.heightAnchor.constraint(equalToConstant: 0)
        height.priority = .init(999)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height,
        ])
        host.didMove(toParent: self)
        fitHeight()
        registerForTraitChanges([UITraitVerticalSizeClass.self]) { (self: Self, _: UITraitCollection) in self.fitHeight() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.hasFullAccess = hasFullAccess
        model.needsGlobe = needsInputModeSwitchKey
        model.settings.markKeyboardSeen(fullAccess: hasFullAccess)
        model.appear()
        matchAppearance()
        fitHeight()
    }

    /// Lower keys when the iPhone is on its side, so the message stays in view.
    private func fitHeight() {
        height.constant = KeyboardMetrics.bar + (traitCollection.verticalSizeClass == .compact ? KeyboardMetrics.lowKeys : KeyboardMetrics.keys)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if model.needsGlobe != needsInputModeSwitchKey { model.needsGlobe = needsInputModeSwitchKey }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        model.textDidChange()
        matchAppearance()
    }

    /// Some apps ask for a dark keyboard even when the iPhone is in light mode.
    private func matchAppearance() {
        let style: UIUserInterfaceStyle = textDocumentProxy.keyboardAppearance == .dark ? .dark : .unspecified
        if overrideUserInterfaceStyle != style { overrideUserInterfaceStyle = style }
    }
}

enum KeyboardMetrics {
    static let bar: CGFloat = 52
    static let keys: CGFloat = 216
    static let lowKeys: CGFloat = 160
}

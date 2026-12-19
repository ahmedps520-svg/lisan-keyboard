import UIKit
import SwiftUI

final class KeyboardViewController: UIInputViewController {
    private var model: KeyboardModel!
    private var host: UIHostingController<KeyboardRootView>?
    private var heightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Without Full Access iOS keeps the shared settings from the keyboard, so it also keeps its own copy.
        let settings = LisanSettings(store: AppGroup.defaults, mirror: UserDefaults.standard)
        model = KeyboardModel(settings: settings)
        model.controller = self

        let root = KeyboardRootView(model: model, settings: settings)
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
        self.host = host

        let h = view.heightAnchor.constraint(equalToConstant: KeyboardMetrics.totalHeight)
        h.priority = .init(999)
        h.isActive = true
        heightConstraint = h
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.hasFullAccess = hasFullAccess
        model.needsGlobe = needsInputModeSwitchKey
        model.settings.markKeyboardSeen(fullAccess: hasFullAccess)
        model.prepareFeedback()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        model.needsGlobe = needsInputModeSwitchKey
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        model.textDidChange()
    }

    /// Return key label from the host app ("Send", "Search", "Go"…).
    var returnKeyTitle: String {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .send: return "send"
        case .search, .google, .yahoo: return "search"
        case .go: return "go"
        case .done: return "done"
        case .next: return "next"
        case .join: return "join"
        default: return "return"
        }
    }
}

enum KeyboardMetrics {
    static let toolbarHeight: CGFloat = 44
    static let composerHeight: CGFloat = 58
    static let keysHeight: CGFloat = 216
    static var totalHeight: CGFloat { toolbarHeight + composerHeight + keysHeight }
}

/// The globe key has to be a real UIKit control so iOS can show its keyboard list on long-press.
struct GlobeKey: UIViewRepresentable {
    weak var controller: KeyboardViewController?
    let tint: UIColor
    let background: UIColor

    func makeUIView(context: Context) -> UIButton {
        let b = UIButton(type: .system)
        let cfg = UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
        b.setImage(UIImage(systemName: "globe", withConfiguration: cfg), for: .normal)
        b.tintColor = tint
        b.backgroundColor = background
        b.layer.cornerRadius = 8
        b.layer.cornerCurve = .continuous
        if let c = controller {
            b.addTarget(c, action: #selector(UIInputViewController.handleInputModeList(from:with:)), for: .allTouchEvents)
        }
        return b
    }

    func updateUIView(_ b: UIButton, context: Context) {
        b.tintColor = tint
        b.backgroundColor = background
    }
}

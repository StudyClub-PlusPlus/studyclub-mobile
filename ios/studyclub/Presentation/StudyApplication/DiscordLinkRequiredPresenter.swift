import SafariServices
import UIKit

@MainActor
final class DiscordLinkRequiredPresenter: NSObject, SFSafariViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private weak var hostViewController: UIViewController?
    private weak var activeSafari: SFSafariViewController?
    private var activeSafariSessionToken: UUID?
    private var didTriggerSafariRecheck = false
    private var dismissPollTask: Task<Void, Never>?
    private var onRecheck: ((UUID?) -> Void)?

    deinit {
        dismissPollTask?.cancel()
    }

    func present(
        guidance: String,
        sessionToken: UUID?,
        from host: UIViewController,
        animated: Bool = true,
        onRecheck: @escaping (UUID?) -> Void
    ) {
        guard !Self.hasPresentedModalInHierarchy(from: host) else { return }
        self.hostViewController = host
        self.onRecheck = onRecheck

        let alert = UIAlertController(
            title: "Discord 계정 연동이 필요해요",
            message: guidance,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "웹에서 Discord 연결하기", style: .default) { [weak self] _ in
            self?.openDiscordWeb(sessionToken: sessionToken)
        })
        alert.addAction(UIAlertAction(title: "연동 확인 다시 시도", style: .default) { [weak self] _ in
            self?.onRecheck?(sessionToken)
        })
        alert.addAction(UIAlertAction(title: "닫기", style: .cancel))
        host.present(alert, animated: animated)
    }

    func presentFailure(message: String, from host: UIViewController, onRetry: @escaping () -> Void) {
        guard !Self.hasPresentedModalInHierarchy(from: host) else { return }
        let alert = UIAlertController(
            title: "Discord 연동을 확인하지 못했어요",
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "다시 시도", style: .default) { _ in onRetry() })
        alert.addAction(UIAlertAction(title: "닫기", style: .cancel))
        host.present(alert, animated: true)
    }

    private func openDiscordWeb(sessionToken: UUID?) {
        let safari = SFSafariViewController(url: AuthDocuments.discordLinkWebURL)
        openSafari(safari, sessionToken: sessionToken)
    }

    func openSafari(_ safari: SFSafariViewController, sessionToken: UUID?, animated: Bool = true) {
        guard let host = hostViewController, !Self.hasPresentedModalInHierarchy(from: host) else { return }
        dismissPollTask?.cancel()
        dismissPollTask = nil
        activeSafariSessionToken = sessionToken
        didTriggerSafariRecheck = false
        safari.delegate = self
        safari.presentationController?.delegate = self
        activeSafari = safari
        host.present(safari, animated: animated)
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        guard controller === activeSafari else { return }
        // Wait until dismissal finishes (`presentingViewController == nil`) before rechecking once.
        if controller.presentingViewController == nil {
            fireSafariRecheckOnce(for: controller)
            return
        }
        if let coordinator = controller.transitionCoordinator {
            let scheduled = coordinator.animate(alongsideTransition: nil) { [weak self, weak controller] context in
                guard !context.isCancelled, let controller else { return }
                if controller.presentingViewController == nil {
                    self?.fireSafariRecheckOnce(for: controller)
                } else {
                    self?.waitForSafariDismissal(controller)
                }
            }
            if !scheduled {
                waitForSafariDismissal(controller)
            } else {
                // Fallback if UIKit never delivers the coordinator completion block.
                waitForSafariDismissal(controller)
            }
        } else if !controller.isBeingDismissed {
            controller.dismiss(animated: true) { [weak self, weak controller] in
                guard let controller else { return }
                if controller.presentingViewController == nil {
                    self?.fireSafariRecheckOnce(for: controller)
                } else {
                    self?.waitForSafariDismissal(controller)
                }
            }
        } else {
            waitForSafariDismissal(controller)
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard let safari = presentationController.presentedViewController as? SFSafariViewController,
              safari === activeSafari else {
            return
        }
        if safari.presentingViewController == nil {
            fireSafariRecheckOnce(for: safari)
        } else {
            waitForSafariDismissal(safari)
        }
    }

    private func waitForSafariDismissal(_ controller: SFSafariViewController) {
        guard controller === activeSafari, !didTriggerSafariRecheck else { return }
        dismissPollTask?.cancel()
        dismissPollTask = Task { @MainActor [weak self, weak controller] in
            for _ in 0..<60 {
                guard let self, let controller,
                      self.activeSafari === controller,
                      !self.didTriggerSafariRecheck,
                      !Task.isCancelled else {
                    return
                }
                if controller.presentingViewController == nil {
                    self.fireSafariRecheckOnce(for: controller)
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            self?.dismissPollTask = nil
        }
    }

    private func fireSafariRecheckOnce(for controller: SFSafariViewController) {
        guard controller === activeSafari,
              !didTriggerSafariRecheck,
              controller.presentingViewController == nil,
              let token = activeSafariSessionToken else {
            return
        }
        didTriggerSafariRecheck = true
        activeSafari = nil
        activeSafariSessionToken = nil
        dismissPollTask?.cancel()
        dismissPollTask = nil
        onRecheck?(token)
    }

    private static func hasPresentedModalInHierarchy(from host: UIViewController) -> Bool {
        var current: UIViewController? = host
        while let controller = current {
            if controller.presentedViewController != nil {
                return true
            }
            current = controller.parent
        }
        return false
    }
}

import ManagedSettings
import ManagedSettingsUI
import UIKit

final class ShieldAppearance: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        design(allowsItemRequest: true)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        design(allowsItemRequest: false)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        design(allowsItemRequest: true)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        design(allowsItemRequest: false)
    }

    private func design(allowsItemRequest: Bool) -> ShieldConfiguration {
        let ink = UIColor(white: 0.10, alpha: 1)
        let paper = UIColor(white: 0.97, alpha: 1)
        return ShieldConfiguration(
            backgroundColor: paper,
            icon: UIImage(systemName: "circle.lefthalf.filled")?.withTintColor(ink, renderingMode: .alwaysOriginal),
            title: .init(text: "You’re focusing", color: ink),
            subtitle: .init(
                text: allowsItemRequest
                    ? "If you need this now, request a break and review it in OffGrid."
                    : "This item is part of a blocked category. Open OffGrid if you need emergency access.",
                color: UIColor(white: 0.29, alpha: 1)
            ),
            primaryButtonLabel: .init(text: "Back to focus", color: paper),
            primaryButtonBackgroundColor: ink,
            secondaryButtonLabel: allowsItemRequest ? .init(text: "Request 5 minutes", color: ink) : nil
        )
    }
}

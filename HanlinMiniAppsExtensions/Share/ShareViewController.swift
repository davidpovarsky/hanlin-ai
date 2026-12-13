import HanlinExtensionContracts
import HanlinMiniAppShareUI

final class ShareViewController: HanlinMiniAppShareViewController {
    override var hostConfiguration: HanlinExtensionHostConfiguration { .miniapps }
}

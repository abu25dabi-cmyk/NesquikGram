load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "NesquikGramMod",
    module_name = "NesquikGramMod",
    srcs = glob(["Sources/**/*.swift"]),
    visibility = ["//visibility:public"],
)

swift_library(
    name = "Contacts",
    module_name = "NesquikGramContacts",
    srcs = glob(["Contacts/**/*.swift"]),
    deps = [
        ":NesquikGramMod",
        "//submodules/AccountContext",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramCore",
        "//submodules/TelegramPresentationData",
        "//submodules/TelegramStringFormatting",
    ],
    visibility = ["//visibility:public"],
)

swift_library(
    name = "Money",
    module_name = "NesquikGramMoney",
    srcs = glob(["Money/**/*.swift"]),
    deps = [
        ":NesquikGramMod",
        ":Contacts",
        "//submodules/AccountContext",
        "//submodules/ComponentFlow",
        "//submodules/Display",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramCore",
        "//submodules/TelegramPresentationData",
        "//submodules/TelegramStringFormatting",
        "//submodules/TelegramUI/Components/Premium/PremiumDiamondComponent",
        "//submodules/TelegramUI/Components/Wallet/WalletCardComponent",
        "//submodules/TelegramUI/Components/Wallet/WalletSendKeyboardComponent",
        "//submodules/WalletContext",
    ],
    visibility = ["//visibility:public"],
)

swift_library(
    name = "Gifts",
    module_name = "NesquikGramGifts",
    srcs = glob(["Gifts/**/*.swift"]),
    deps = [
        ":NesquikGramMod",
        ":Contacts",
        "//submodules/AccountContext",
        "//submodules/ComponentFlow",
        "//submodules/Display",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramCore",
        "//submodules/TelegramPresentationData",
        "//submodules/TelegramUI/Components/Gifts/GiftItemComponent",
    ],
    visibility = ["//visibility:public"],
)

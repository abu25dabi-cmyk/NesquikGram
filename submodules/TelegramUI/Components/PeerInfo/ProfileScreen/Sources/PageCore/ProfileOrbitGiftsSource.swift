import Foundation
import UIKit
import NesquikGramMod
import NesquikGramGifts
import SwiftSignalKit
import TelegramCore
import AccountContext
import ProfileModel

/// The gifts on orbits around a peer's avatar (slice 8a, P §0, §1.1): its pinned collectibles, without the one it wears
/// as its emoji status, up to `stargifts_pinned_to_top_limit` (6), as its gifts context and its status change. Shared by
/// the profile (`ProfileScreen`) and Settings v2 (`SettingsScreen`); a move out of the profile's subscription.
func profileOrbitGiftsSignal(context: AccountContext, giftsContext: ProfileGiftsContext, peerId: EnginePeer.Id) -> Signal<[ProfileGiftOrbitsView.Gift], NoError> {
    let limit = (context.currentAppConfiguration.with({ $0 }).data?["stargifts_pinned_to_top_limit"] as? Double).map { Int($0) } ?? 6
    // The gift the peer wears as its emoji status leaves the orbits (a user's or a channel's, P §5 #6).
    let worn = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    |> map { peer -> Int64? in
        if case let .starGift(id, _, _, _, _, _, _, _, _) = peer?.emojiStatus?.content {
            return id
        }
        return nil
    }
    |> distinctUntilChanged
    let local: Signal<[ProfileGiftOrbitsView.Gift], NoError>
    if peerId == context.account.peerId {
        let account = context.account.id.int64
        local = Signal { subscriber in
            let read = {
                var pinned: [ProfileGiftOrbitsView.Gift] = []
                for (id, item) in NGGiftLibrary.cover(NGStore.shared.read(account)) {
                    let key = "local:" + id.uuidString
                    switch item.gift {
                    case let .unique(gift):
                        var model: TelegramMediaFile?
                        var pattern: TelegramMediaFile?
                        var color: UIColor = .white
                        for attribute in gift.attributes {
                            switch attribute {
                            case let .model(_, file, _, _): model = file
                            case let .pattern(_, file, _): pattern = file
                            case let .backdrop(_, _, inner, _, _, _, _): color = UIColor(rgb: UInt32(bitPattern: inner))
                            default: break
                            }
                        }
                        if let model {
                            pinned.append(ProfileGiftOrbitsView.Gift(id: key, title: gift.title, number: gift.number, model: model, pattern: pattern, color: color))
                        }
                    case let .generic(gift):
                        pinned.append(ProfileGiftOrbitsView.Gift(id: key, title: gift.title ?? "Подарок", number: 0, model: gift.file, pattern: nil, color: .white))
                    }
                }
                subscriber.putNext(pinned)
            }
            let observation = NGObservation { note in
                if note.userInfo?["id"] as? Int64 == account, note.userInfo?["gifts"] as? Bool == true { read() }
            }
            read()
            return ActionDisposable { withExtendedLifetime(observation) {} }
        } |> distinctUntilChanged
    } else {
        local = .single([])
    }
    return combineLatest(queue: Queue.mainQueue(), giftsContext.state, worn, local)
    |> map { state, wornId, pinned -> [ProfileGiftOrbitsView.Gift] in
        var details: [String: ProfileGiftOrbitsView.Gift] = [:]
        var candidates: [ProfileOrbitGiftCandidate] = []
        for item in state.gifts {
            guard case let .unique(gift) = item.gift else {
                candidates.append(ProfileOrbitGiftCandidate(id: "", isPinned: item.pinnedToTop, uniqueId: nil))
                continue
            }
            var model: TelegramMediaFile?
            var pattern: TelegramMediaFile?
            var color = UIColor.white
            for attribute in gift.attributes {
                switch attribute {
                case let .model(_, file, _, _):
                    model = file
                case let .pattern(_, file, _):
                    pattern = file
                case let .backdrop(_, _, innerColor, _, _, _, _):
                    color = UIColor(rgb: UInt32(bitPattern: innerColor))
                default:
                    break
                }
            }
            guard let model else {
                continue
            }
            candidates.append(ProfileOrbitGiftCandidate(id: gift.slug, isPinned: item.pinnedToTop, uniqueId: gift.id))
            details[gift.slug] = ProfileGiftOrbitsView.Gift(id: gift.slug, title: gift.title, number: gift.number, model: model, pattern: pattern, color: color)
        }
        let originals = profileOrbitGifts(candidates, wornGiftId: wornId, limit: limit).compactMap { details[$0] }
        return Array((pinned + originals).prefix(max(0, limit)))
    }
}

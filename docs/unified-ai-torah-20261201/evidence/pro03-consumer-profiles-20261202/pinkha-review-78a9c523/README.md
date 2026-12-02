# Pinkha foreground successor — independent source review

The exact six-file successor 78a9c52383823453c90c6f44e23e72e711cd7bfb is CLEAR for the reviewed foreground/onAppear availability gap on the original retained scene. This is a bounded source review, not a native execution or whole-Pinkha acceptance.

## What changed

ApplicationCoordinator now supplies the current scene phase on appearance and records inactivity on disappearance. The actual SpaceHub appearance/disappearance is a separate witness. The retained window owner requires home, visible hub and active window together; a later scene-phase event alone cannot revive a hidden Home.

PinkhaHanlinExternalSceneOwner now retains an availability task/epoch chain. Returning to foreground joins preceding original suspension and calls setAvailability(.visible) on the same HanlinBridgeHostScene. It checks current scene/key/epoch, activity, disposal and cancellation before resuming. Inactivity still invokes the original suspension synchronously. Replacement/disposal cancel and join availability together with the original throwing retirement; failed native retirement remains a barrier. Source-change completion cannot resume a superseded visibility epoch.

The coherent producer's original HanlinBridgeHostScene implementation was read directly at public99cee455. Its visible transition waits for the retained suspension and revalidates original epoch/cancellation/installation; its suspension and terminal retirement retain original cleanup. The successor does not create a second factory, client, dispatcher, credential registry or Session route on foreground.

## Verification and limits

The parent is exact892e649d; complete tree c9b4e0a9bf73cb2d41c9926a9e5d7c295cecda56. Six changed paths and their complete diff/body identities are in REVIEW.json. The full owner and production window adapter were inspected, including current native UIWindow/account/source checks. Existing configuration source remains unchanged.

The test file now declares thirteen unparameterized methods, eleven retained and two newly authored foreground controls. The new controls use the actual owner and original P3 scene; they exercise reconnect admission after foreground and stale foreground across background/replacement/disposal with a held original factory. They do not directly assign the original scene's availability. All thirteen remain NOT_RUN in this intake; no Swift parser, compiler, native app, live gateway or UIKit lifecycle run was performed.

The earlier892 review remains immutable and historically scoped. This addendum resolves its subsequently reported source availability gap. Production authenticated configuration/issuer/client/resource/redirect/account mapping, real system authorization, canonical shared renderer/store, atomic source quote, App Groups, actual iPad appearance and four-app/native acceptance remain separate open gates. No TestFlight or unlimited background operation is claimed.

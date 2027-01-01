# Navigation and Windows

A navigation stack with bars, view-controller transitions, a drawer that replaces `NSDrawer`, alerts
built from actions, heads-up bezels, a panel docked to a screen edge, open and save panel configurations,
and the document launch window.

## Navigation stack — `NSNavigationController`

Push and pop with an animated transition, a navigation bar with a back button, a bottom toolbar, and
trackpad swipe-back. Any `NSViewController` can be a page, `NSHostingController` included.

**Replaces**: a hand-rolled stack of child view controllers switched with
`transition(from:to:options:)`; a tabless `NSTabView` or an `NSPageController` used for drill-down; a
custom header view with a `chevron.backward` back button and a title label; swipe-back built on
`scrollWheel` + `trackSwipeEvent`.

```bash
rg -n -e 'transition\(from:[^)]*to:[^)]*options:' -e 'transitionFromViewController:toViewController:options:' \
      -e 'NSPageController' -e 'selectTabViewItem' -e 'trackSwipeEvent' -e 'chevron\.(backward|left)'
```

```swift
let libraryPage = LibraryViewController()
libraryPage.navigationItem.title = "Library"
libraryPage.navigationItem.trailingBarButtonItems = [
    NSBarButtonItem(image: NSImage(systemSymbolName: "plus", accessibilityDescription: "Add")!,
                    style: .plain, target: self, action: #selector(addItem(_:))),
]
libraryPage.toolbarItems = [
    NSBarButtonItem(title: "Edit", style: .plain, target: self, action: #selector(edit(_:))),
    NSBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
    NSBarButtonItem(title: "Share", style: .plain, target: self, action: #selector(share(_:))),
]

let navigationController = NSNavigationController(rootViewController: libraryPage)
navigationController.delegate = self
addChild(navigationController)
containerView.addSubview(navigationController.view)

navigationController.pushViewController(DetailViewController(), animated: true)
navigationController.popViewController(animated: true)
```

The bars float over the page and are part of its safe area (0.7.0+): lay content out against
`view.safeAreaLayoutGuide`, and a scroll view that keeps `automaticallyAdjustsContentInsets` starts
below the navigation bar and scrolls under it — no inset code. A document view in such a scroll view
starts at its top only when it or the clip view is flipped; `NSScrollViewController` takes care of that.

Transparent pages on a sidebar's glass (0.26.0+): a navigation controller whose view lies inside
an `NSGlassEffectView` or `NSVisualEffectView` — a split view's sidebar or inspector, a popover —
clips the page underneath during a push or pop, so the page on top shows the glass itself instead of
the other page, and its shadow and dimming stay outside it. No delegate is needed for that; delete a
`navigationController(_:willShow:)` that puts a colour, a material or a copy of the glass under the
pages for the transition. `coveredPageClipping` (`.automatic`, `.always`, `.never`) overrides it:

```swift
navigationController.coveredPageClipping = .always   // transparent pages over the controller's own background
```

The default parallax, `.navigationParallax`, `.appStoreParallax` and the swipe back clip; `.slide`
never overlaps the pages; `.zoomingCrossfade`, the zoom transition and a delegate's animator are left
alone. Objective-C: `coveredPageClipping`, `NSNavigationControllerCoveredPageClippingAlways`.

A page can name the view that takes keyboard focus when it appears, and finish loading before its
transition starts:

```swift
final class DetailViewController: NSViewController {
    override var preferredFirstResponder: NSResponder? { tableView }   // already so for NSTableViewController

    override func prepareForTransition(withContext context: (any NSViewControllerContextTransitioning)?,
                                       completion: @escaping () -> Void) {
        loadContent { completion() }
    }
}
```

Also: `setViewControllers(_:animated:)`, `popToRootViewController(animated:)`,
`setNavigationBarHidden(_:animated:)`, `navigationItem.leadingBarButtonItems`, and the delegate's
`navigationController(_:didShow:)`,
`navigationController(_:shouldBeginInteractivePopFrom:to:)` and
`navigationController(_:animationControllerFor:from:to:)`.

Objective-C: `-initWithRootViewController:`, `-pushViewController:animated:`,
`-popViewControllerAnimated:`, `-setViewControllers:animated:`; on `NSViewController`:
`navigationController`, `navigationItem`, `toolbarItems`, `preferredFirstResponder`,
`-prepareForTransitionWithContext:completion:`.

**Adopting**: delete the child-controller juggling, the header view with its back button and the
swipe tracking. Rename the app's own view-controller properties that already use a name the
navigation API now provides (`navigationController`, `navigationItem`, `toolbarItems`, `toolbar`,
`accessory`).

## Zoom transition — `preferredTransition` (0.22.0+)

iOS 18's zoom: set on a page, it makes `NSNavigationController` grow the page out of a view on the page
underneath when pushing it, and shrink it back into that view when popping it. On the zoomed page the
user can go back with the trackpad — two fingers toward the trailing edge or downward, or pinching in —
and the page follows the fingers. Same spelling as UIKit's.

**Replaces**: snapshot views animated between a grid item and a pushed page; a navigation delegate
returning a hand-written zoom or hero animator; trackpad tracking that shrinks the page back.

```bash
rg -n -e 'animationControllerFor' -e 'snapshotView|cacheDisplay\(in' -e 'magnify\(with' -e 'hero'
```

```swift
detailPage.preferredTransition = .zoom { context in
    let detail = context.zoomedViewController as! DetailViewController
    return gridPage.cellView(for: detail.itemIdentifier)   // asked again when the pop starts
}
navigationController.pushViewController(detailPage, animated: true)

// Line a part of the page up with the cell, and keep the trackpad dismissal off while editing.
let options = NSViewController.Transition.ZoomOptions()
options.alignmentRectProvider = { context in (context.zoomedViewController as? DetailViewController)?.heroFrame }
options.interactiveDismissShouldBegin = { _ in !detailPage.isEditing }
detailPage.preferredTransition = .zoom(options: options) { _ in gridPage.selectedCellView }
```

The page's zoom comes before the navigation delegate, which is not asked for an animation or
interaction controller for that push or pop. The trackpad dismissal is turned off only through
`interactiveDismissShouldBegin` — not `interactivePopGestureRecognizer`. A push or pop that is not
animated does not zoom.

Objective-C: `+[NSViewControllerTransition zoomWithOptions:sourceViewProvider:]`,
`NSZoomTransitionOptions`, `NSViewController.preferredTransition`.

**Adopting**: delete the delegate's zoom animator and the snapshot code; set `preferredTransition` on
the page before pushing it and return the cell from the provider.

## Transitions — `NSNavigationParallaxTransition` and the transition controllers

**Replaces**: hand-written `NSViewControllerPresentationAnimator`s that slide a view controller in,
and custom slide code inside container controllers.

```bash
rg -n -e 'NSViewControllerPresentationAnimator' -e 'animatePresentation\(of' -e 'animateDismissal\(of'
```

```swift
// A push-style transition within one pane, without a navigation stack.
present(detailViewController, animator: NSNavigationParallaxTransition())
dismiss(detailViewController)

// The macOS App Store's variant.
present(detailViewController, animator: NSNavigationParallaxTransition.appStoreStyle())
```

Inside a navigation stack the controller animates push and pop itself, with UXKit's parallax, which
also follows the trackpad swipe back. A page can prefer one of the navigation controller's other
transitions (0.22.0+); it pushes and pops with it, and the delegate is not asked:

```swift
detailPage.preferredTransition = .navigationParallax   // UIKit's look
// also .appStoreParallax, .slide, .zoomingCrossfade, and .parallax (the default)
navigationController.pushViewController(detailPage, animated: true)
```

Objective-C: `+[NSViewControllerTransition navigationParallaxTransition]` and its siblings.

For an animation of your own, return an `NSViewControllerAnimatedTransitioning` from
`navigationController(_:animationControllerFor:from:to:)` for pages without a preferred transition:
it implements `transitionDuration(using:)` and `animateTransition(using:)`, reads the two controllers
with `viewController(forKey: .from)` / `.to`, and ends with `completeTransition(_:)`.

**Adopting**: a delegate that only returned `NSNavigationParallaxTransitionController` (removed in 0.20.0) or a
hand-written UIKit-style slide becomes `preferredTransition = .navigationParallax` on the pages; keep a
genuinely custom animator's code inside `animateTransition(using:)`.

### A custom animator that follows a gesture — `NSPercentDrivenInteractiveTransition` (0.24.0+)

**Replaces**: gesture handlers that move the pages frame by frame for a custom push or pop and then animate the
rest by hand; custom transitions that can only run on their own.

Return `NSPercentDrivenInteractiveTransition` from the delegate while a gesture drives the transition, and feed
it the gesture's progress. It works with an unchanged `animateTransition(using:)` that uses `NSView.animate`;
`interruptibleAnimator(using:)` gives it an `NSViewPropertyAnimator` to scrub instead, which also keeps the
animator's own timing for the finish.

```swift
final class NavigationDelegate: NSObject, NSNavigationControllerDelegate {
    let interactor = NSPercentDrivenInteractiveTransition()
    var gestureIsDriving = false

    func navigationController(_ navigationController: NSNavigationController,
                              animationControllerFor operation: NSNavigationTransitionOperation,
                              from fromViewController: NSViewController,
                              to toViewController: NSViewController) -> NSViewControllerAnimatedTransitioning? {
        SlideAnimator(operation: operation)
    }

    func navigationController(_ navigationController: NSNavigationController,
                              interactionControllerFor animationController: NSViewControllerAnimatedTransitioning)
        -> NSViewControllerInteractiveTransitioning? {
        gestureIsDriving ? interactor : nil
    }
}

// In the gesture handler:
//   began:   delegate.gestureIsDriving = true; navigationController.popViewController(animated: true)
//   changed: delegate.interactor.update(progress)
//   ended:   progress > 0.5 ? delegate.interactor.finish() : delegate.interactor.cancel()
//            delegate.gestureIsDriving = false
```

Only plain and spring `NSView.animate` calls that `animateTransition(using:)` makes itself are scrubbed; keyframe
and transition animations, `NSAnimationContext` groups and Core Animation run on their own. Alongside animations
registered with the coordinator before the gesture starts move with it, and `isInterruptible` tells them apart.
The finish runs over the rest of the duration divided by `completionSpeed`, on `timingCurve`, a set
`completionCurve`, or a critically damped spring. A finish or cancel made while a page still prepares
(`prepareForTransition(withContext:completion:)`) is applied when the transition starts; one made with no
transition waiting does nothing.

## Custom presentation — `presentAsCustom(_:)` and `NSPresentationController` (0.24.0+)

**Replaces**: a card, panel or overlay added over the window's content by hand — with its own dimming view, a view
that swallows clicks underneath and focus moved in and back — and hand-written `NSViewControllerPresentationAnimator`s
that do the same; UIKit code that presents with `modalPresentationStyle = .custom` and a transitioning delegate.

```bash
rg -n -e 'NSViewControllerPresentationAnimator' -e 'addSubview\(.*(overlay|dimming|card)' -i
```

UIKit's custom presentation, presented the way AppKit presents a sheet: `presentAsCustom(_:)` sits beside
`presentAsSheet(_:)`, AppKit records the presentation (`presentingViewController`, `presentedViewControllers`), and
`dismiss(_:)` / `dismiss(_ sender:)` dismiss it. The presented view controller's `transitioningDelegate` supplies an
`NSPresentationController` and the animators, with UIKit's method names.

```swift
final class CardTransitioningDelegate: NSObject, NSViewControllerTransitioningDelegate {
    func presentationController(forPresented presented: NSViewController, presenting: NSViewController?,
                                source: NSViewController) -> NSPresentationController? {
        CardPresentationController(presentedViewController: presented, presenting: presenting)
    }
    func animationController(forPresented presented: NSViewController, presenting: NSViewController,
                             source: NSViewController) -> (any NSViewControllerAnimatedTransitioning)? {
        CardAnimator(isPresenting: true)    // adds view(forKey: .to) to containerView at finalFrame(for:)
    }
    func animationController(forDismissed dismissed: NSViewController) -> (any NSViewControllerAnimatedTransitioning)? {
        CardAnimator(isPresenting: false)   // animates view(forKey: .from) away
    }
}

final class CardPresentationController: NSPresentationController {
    override var frameOfPresentedViewInContainerView: CGRect {
        containerView?.bounds.insetBy(dx: 80, dy: 60) ?? .zero
    }
    override func presentationTransitionWillBegin() {
        // add a dimming view to containerView; fade it with presentedViewController.transitionCoordinator
    }
}

card.transitioningDelegate = cardTransitioningDelegate   // weak; keep it alive
presentAsCustom(card)
dismiss(card)
```

- With no delegate the presented view fills the window's content view and cross-fades in and out.
- The container covers the window's content view; `shouldPresentInFullscreen` returning `false` covers only the
  presenting view controller's view — one pane of a split view, say.
- `interactionControllerForDismissal(using:)` can return an `NSPercentDrivenInteractiveTransition` for a dismissal that
  follows a gesture; a cancelled one leaves the presentation as it was.
- A dismissal that slides the presented view out of sight moves its layer with an explicit Core Animation animation and
  leaves the frame where it is: AppKit stops drawing a view whose frame lies wholly outside a view that clips (split
  views and the window frame do), so a frame animated past the edge loses its text on the way out. A percent-driven
  interaction drives only `NSView.animate` frame changes; to make such a slide follow a gesture, return an interaction
  controller of your own that pauses the container's layer time (`speed = 0`) and sets `timeOffset` from the gesture.
- While a dismissal runs, AppKit has already cleared `presentingViewController`; `presentationController` and its
  `presentingViewController` stay set until it ends.
- Closing the window dismisses the presentation without animation.

### A presentation that leaves the rest usable — `containerIgnoresMouseEvents` (0.24.0+)

**Replaces**: an inline banner or toast added over an editor by hand — a view laid on top whose `hitTest(_:)` is
overridden to let clicks through, and code that keeps or puts back the editor's focus.

```swift
final class BannerPresentationController: NSPresentationController {
    override init(presentedViewController: NSViewController, presenting: NSViewController?) {
        super.init(presentedViewController: presentedViewController, presenting: presenting)
        containerIgnoresMouseEvents = true      // clicks, drags, scrolling outside the banner reach the editor
    }
    override var shouldPresentInFullscreen: Bool { false }           // cover only the editor
    override var frameOfPresentedViewInContainerView: CGRect { /* top centre */ }
}

editorViewController.presentAsCustom(banner)                       // several at once stack
```

- Only what lands on the container itself passes; the presented view and views the presentation controller adds
  (a dimming view) still take clicks.
- No transition blocks input, and keyboard focus stays where it is.

## Drawers — `NSModernDrawer`

`NSDrawer`'s command set on a modern child window, with configurable effect, shape and animation.

**Replaces**: `NSDrawer` (deprecated since macOS 10.13) and `NSDrawerDelegate`.

```bash
rg -n -e '\bNSDrawer\b' -e 'NSDrawerDelegate' -e 'drawer(Should|Will|Did)(Open|Close)' -e 'NSDrawer(Will|Did)(Open|Close)Notification'
rg -n '<drawer ' -g '*.xib'
```

| `NSDrawer` | `NSModernDrawer` |
|---|---|
| `init(contentSize:preferredEdge:)` | same, or `init(contentSize:preferredEdge:configuration:)` |
| `parentWindow`, `contentView`, `open()`, `open(on:)`, `close()`, `toggle(_:)`, `edge`, `contentSize`, `minContentSize`, `maxContentSize`, `leadingOffset`, `trailingOffset` | same names |
| `state` (`Int`) | `state` (`NSModernDrawerState`: `.closed`, `.opening`, `.open`, `.closing`) |
| `drawerShouldOpen(_:)`, `drawerShouldClose(_:)`, `drawerWillResizeContents(_:to:)` | `modernDrawerShouldOpen(_:)`, `modernDrawerShouldClose(_:)`, `modernDrawer(_:willResizeContentsTo:)` |
| `drawerWillOpen(_:)` and the other notification methods | `modernDrawerWillOpen(_:)` and so on |
| `NSDrawer.willOpenNotification` and the others | `NSModernDrawer.willOpenNotification` and so on |
| `window.drawers` | `window.modernDrawers`, `window.firstModernDrawer(on:)` |

```swift
let configuration = NSModernDrawerConfiguration.inspector()     // .default(), .sidebar(), .hud(), .glass()
configuration.acceptsKeyEvents = true                            // for drawers with text fields
let drawer = NSModernDrawer(contentSize: NSSize(width: 240, height: 400), preferredEdge: .maxX,
                            configuration: configuration)
drawer.contentView = inspectorView
drawer.delegate = self
drawer.parentWindow = window
self.inspectorDrawer = drawer
drawer.open(on: .maxX)
```

`open(on:completion:)` and `close(completion:)` report when the animation ends; `async` forms exist
too. Objective-C: `+defaultConfiguration`, `+inspectorConfiguration` and the other presets,
`-initWithContentSize:preferredEdge:configuration:`.

**Dimming the parent, closing on an outside click (0.27.0+)**: in place of an overlay view laid over
the parent window and an `NSEvent` monitor that closes the drawer, set them on the configuration.

```swift
configuration.dimsParentWhenOpen = true          // dims the parent's content area; the dim takes its clicks
configuration.parentDimColor = .black.withAlphaComponent(0.25)   // nil: 15% black
configuration.closesOnOutsideClick = true        // a click in the parent's content area closes it once the click is over
```

The click still reaches the parent's control, so a button whose action is `toggle(_:)` closes the drawer
once; `modernDrawerShouldClose(_:)` can keep it open. Both take effect at once when set on an open drawer.

**Adopting**: rename per the table, keep the drawer in a stored property, and move drawers defined
in a nib into code.

## Alerts — `NSAlertAction` and `present(for:)` (0.25.0+)

Each alert button as an action with a title, a style and a handler, as `UIAlertAction` gives a
`UIAlertController`; and an `async` presentation that returns the action the user chose.

**Replaces**: buttons added with `addButton(withTitle:)` and a `switch` over the return code that has
to stay in step with the order they were added in; `keyEquivalent` set on alert buttons by hand;
`runModal()` called from a `Task` or other async code, or where work on the main queue must go on while
the alert is up.

```bash
rg -n -e 'addButton\(withTitle:' -e 'addButtonWithTitle:' -e 'alertFirstButtonReturn' -e 'NSAlertFirstButtonReturn' -e '\.runModal\(\)' -e 'beginSheetModal\(for:'
```

| Button | Style |
|---|---|
| the action the alert asks about — Save, Replace, Continue | `.default`; the first button added is the default button, answering Return, unless it is a cancel or destructive action's |
| the button that closes the alert and does nothing | `.cancel` — answers Escape whatever its title, and goes where macOS puts Cancel |
| an action that deletes data or cannot be undone | `.destructive` — marked as destructive, never answers Return |

```swift
// Before
let alert = NSAlert()
alert.messageText = "Delete “\(document.name)”?"
alert.addButton(withTitle: "Delete")
alert.addButton(withTitle: "Cancel")
alert.buttons[0].hasDestructiveAction = true
alert.buttons[0].keyEquivalent = ""
if alert.runModal() == .alertFirstButtonReturn { library.delete(document) }

// After, in async code
let alert = NSAlert()
alert.messageText = "Delete “\(document.name)”?"
alert.addAction(NSAlertAction(title: "Delete", style: .destructive) { _ in library.delete(document) })
alert.addAction(NSAlertAction(title: "Cancel", style: .cancel, handler: nil))
await alert.present()   // app-modal; present(for: window) shows it as a sheet
```

A handler runs after the alert has closed, when its button ended the alert — however the alert was
shown: `present(for:)`, `runModal()` or `beginSheetModal(for:)`. An alert ended in code runs none,
unless the code ending it is an action button's return code, which counts as choosing that action.
`present(for:)` shows a sheet on the window you pass, or an app-modal alert without one, and returns the
action chosen, or `nil`; an action needs no handler when the caller acts on what `present(for:)`
returns. Unlike `runModal()`, an app-modal `present(for:)` leaves the main actor running while the
alert is up. Cancelling the task that awaits it closes the alert and returns `nil`, running no handler.
`preferredAction` gives Return, and the accent colour, to another action's button; a preferred cancel
action answers Return instead of Escape, and a preferred destructive action leaves the alert with no
default button. An alert has at most one cancel action. Setting `isEnabled` on an action enables or disables its button while the alert is
on screen. Objective-C: `+[NSAlertAction actionWithTitle:style:handler:]`, `-[NSAlert addAction:]`,
`preferredAction`, `-presentForWindow:completionHandler:`.

**Adopting**: turn each `addButton(withTitle:)` and its `case` into an action, give the Cancel button
`.cancel` and a destructive one `.destructive`, delete the key equivalents set by hand, and await
`present(for:)` where the code awaited or ran the alert.

## Heads-up bezels — `NSBezelAlertPanel` (0.26.0+)

The bezel Xcode shows for "Build Succeeded" or when a search wraps around: an icon and a short message
over the screen or over a view, removed again after a few seconds. It never takes focus, ignores the
mouse and shows one at a time. From macOS 26 it is Liquid Glass sized to its content; on macOS 14 and 15
it is a 200-point square of HUD material (110 points without a message).

**Replaces**: a borderless window or panel made by hand for a transient message — `ignoresMouseEvents`,
a clear background, an `NSVisualEffectView` with a rounded mask, a timer that fades `alphaValue` and
orders it out; a toast view added over a window's content; UIFoundation's `SystemHUD`.

```bash
rg -n -e 'styleMask: *\.borderless' -e 'NSWindowStyleMaskBorderless' -e '\.hudWindow' -e 'SystemHUD' -e 'ignoresMouseEvents *= *true'
```

```swift
// Before
let hud = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
hud.isOpaque = false
hud.backgroundColor = .clear
hud.ignoresMouseEvents = true
hud.level = .floating
hud.contentView = makeBlurredSquare(symbol: "checkmark.circle", title: "Copied")
hud.orderFront(nil)
Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in
    NSAnimationContext.runAnimationGroup({ $0.duration = 0.5; hud.animator().alphaValue = 0 }) { hud.orderOut(nil) }
}

// After
let symbol = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: nil)?
    .withSymbolConfiguration(.init(pointSize: 64, weight: .regular))
NSBezelAlertPanel(icon: symbol, message: "Copied", parentWindow: nil, duration: 1.5).orderFront(nil)

// Centred on a view, owned by its window — Xcode's "wrapped around" bezel
NSBezelAlertPanel(icon: wrapSymbol, message: nil, controlView: editorView, duration: 0.5).orderFront(nil)
```

The panel keeps itself alive while it shows, so there is nothing to store. `duration` is how long it
stays fully visible; then it removes itself with its exit animation (`orderOut(_:)`), or at once with
`orderOutImmediately()`. Ordering a panel front removes the one already showing at once; ordering a
showing panel front again shows it for a full `duration`. With a parent window the panel is that
window's child while it shows, so it moves with it; centred on the screen it sits near the bottom. The
icon is drawn as a template image, tinted for the material, from a copy of the image you pass; give a
symbol a large point size so it reads well on both systems. Objective-C:
`-initWithIcon:message:parentWindow:duration:`, `-initWithIcon:message:controlView:duration:`,
`-orderOutImmediately`.

**Adopting**: delete the hand-made window, its effect view and mask, the timer and the fade; create an
`NSBezelAlertPanel` where the message was shown and call `orderFront(nil)`.

## Screen edge panels — `NSScreenEdgePanelController` (0.28.0+)

A panel docked to the left or right edge of a screen, above every window: a slim strip that grows into
a panel when clicked and shrinks back. Clicks outside the visible glass reach the apps below, and the
panel takes the keyboard only when the user clicks it, giving it back as it collapses. Liquid Glass from
macOS 26, a popover-material blur on 14 and 15. You give it two view controllers — the strip's content
and the panel's — and it owns the window, the glass and the animation between them.

**Replaces**: a borderless, nonactivating `NSPanel` at the floating level built by hand to sit at a
screen edge — `ignoresMouseEvents` toggled from mouse-moved monitors, a global monitor that collapses it
on clicks elsewhere, `orderOut` followed by `orderFrontRegardless` to hand the keyboard back, a window
resized or a glass view morphed between a strip and a sidebar; a status item menu nested several levels
deep that would be easier to use as a panel that stays open.

```bash
rg -n -e 'nonactivatingPanel' -e 'NSWindowStyleMaskNonactivatingPanel' -e 'addGlobalMonitorForEvents' \
      -e 'ignoresMouseEvents *= *(true|false|YES|NO)' -e 'orderFrontRegardless' -e 'canJoinAllSpaces'
```

```swift
// Before: a hand-made sidecar window
let sidecar = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
sidecar.level = .floating
sidecar.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
sidecar.isOpaque = false
sidecar.backgroundColor = .clear
NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { _ in /* toggle ignoresMouseEvents */ }
NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { _ in /* collapse, give the keyboard back */ }

// After
let panelController = NSScreenEdgePanelController(
    collapsedViewController: StripViewController(),
    expandedViewController: PanelViewController()
)
panelController.edge = .left                       // default .right
panelController.screen = chosenScreen              // nil: the screen with the menu bar
panelController.showWindow(nil)                    // on screen, collapsed, not key

stripButton.target = panelController
stripButton.action = #selector(NSScreenEdgePanelController.expand(_:))
collapseButton.target = panelController
collapseButton.action = #selector(NSScreenEdgePanelController.collapse(_:))
```

Each content is sized by its view controller's `preferredContentSize` (its view's `fittingSize` while
that is zero); set `preferredContentSize` while the panel shows and the glass springs to the new size. A
panel taller than the screen is clamped and its content scrolls on its own. The expanded panel stays
centred as its height changes, both edges moving; for content that changes height step by step —
questions answered in a row, the pages of a form — set `resizeAnchor = .top` (0.31.0+) and, once
expanded, its top edge stays put and only the bottom moves. The controller places each
content's root view by frame and owns its `hidden` and `alphaValue`: constrain the subviews inside it,
not the root view to anything outside. The first click on the
strip or on a button in the panel acts at once, so the content's views need no `acceptsFirstMouse`
override, and its controls draw as active whether or not the panel is key.

Collapsing on its own: `collapsesOnOutsideClick` (default on — a click in another app or in another of
your windows), `collapsesOnPointerExit` (default off — a moment after the pointer leaves the expanded
glass), and Escape that reaches the window. The delegate's
`screenEdgePanelControllerShouldCollapse(_:)` can refuse any of these; `collapse(_:)`,
`toggleExpanded(_:)` and `setExpanded(_:animated:)` are your own decision and never ask. Turn both
switches off for a panel that closes only from its own button.

```swift
panelController.collapsesOnOutsideClick = false
panelController.delegate = self

func screenEdgePanelControllerShouldCollapse(_ controller: NSScreenEdgePanelController) -> Bool {
    !replyField.isEditing
}
```

The keyboard stays where the user is: `showWindow(nil)` and expanding never make the panel key, a click
on it does, and collapsing gives the keyboard back to the app the user was in before the glass has
finished shrinking. Call `relinquishKeyboardFocus()` to give it back while the panel stays open — after
an action that takes the user to another app, say. `close()` takes the panel off screen. The delegate
hears `willExpand` / `didExpand` and `willCollapse` / `didCollapse`. Objective-C:
`-initWithCollapsedViewController:expandedViewController:`, `-expand:`, `-collapse:`,
`-toggleExpanded:`, `-setExpanded:animated:`, `-relinquishKeyboardFocus`.

**Adopting**: move the strip's and the panel's views into two view controllers, delete the hand-made
window, its event monitors, the `ignoresMouseEvents` bookkeeping and the keyboard hand-back, create one
`NSScreenEdgePanelController`, keep it, and call `showWindow(nil)` where the window was ordered front.
Persist the chosen screen in the app and set `screen` again when it reconnects.

## Open and save panels — `NSOpenPanel.Configuration` (0.24.0+)

A panel's settings as a value you keep, copy and compare, with presets for the common tasks.
`makePanel()` creates a panel with them; `apply(to:)` writes them to a panel you already have.

**Replaces**: an `NSOpenPanel` or `NSSavePanel` configured property by property at every place it is
shown.

```bash
rg -n -e 'NSOpenPanel\(\)' -e 'NSSavePanel\(\)' -e 'openPanel\]' -e 'savePanel\]' -e '\.(canChooseDirectories|canChooseFiles|allowedContentTypes|nameFieldStringValue|canCreateDirectories) = '
```

| Task | Preset |
|---|---|
| File > Open…, several documents | `NSOpenPanel.Configuration.documents(contentTypes:)` |
| one file to import or attach | `.file(contentTypes:)` |
| one folder | `.folder()` |
| files and folders together | `.filesAndFolders(contentTypes:)` |
| an application | `.application()` |
| save a document of one type | `NSSavePanel.Configuration.document(contentType:)` |
| export in one of several formats | `.export(contentTypes:)` — the format pop-up needs macOS 15 |

```swift
// Before
let panel = NSOpenPanel()
panel.canChooseDirectories = true
panel.canChooseFiles = false
panel.directoryURL = projectURL
panel.message = "Choose the folder to export to."

// After
var configuration = NSOpenPanel.Configuration.folder()
configuration.directoryURL = projectURL
configuration.message = "Choose the folder to export to."
let panel = configuration.makePanel()
if await panel.beginSheetModal(for: window) == .OK, let folderURL = panel.url { … }
```

Keep a configuration shown in several places as a static property, and set what changes per use — the
file name, the starting folder — on a copy. The settings keep AppKit's names. A `nil` setting, and
`showsHiddenFiles = false`, leaves the panel's own value, so a configuration can be applied after other
setup, and an `identifier` still restores the folder the user last used. The configuration sets
`canChooseFiles` and `canChooseDirectories` itself, after the allowed types: set
`canChooseDirectories = true` when the allowed types include folders. The panel's `delegate` and
`accessoryView` are set on the panel after `makePanel()`. Objective-C: `NSOpenPanelConfiguration` and
`NSSavePanelConfiguration`, `+folderConfiguration` and the other presets, `-makePanel`,
`-applyToPanel:`.

**Adopting**: move each panel's fixed settings into a configuration, delete the property-by-property
setup, and present the panel `makePanel()` returns exactly as before.

## Document launch window — `NSDocumentController.launchOptions`

An Xcode-style welcome window for document-based apps — shown at launch and whenever no document is
open, closed when one opens — plus a view controller bound to one document.

**Replaces**: a welcome-window controller shown from `applicationDidFinishLaunching` together with
`applicationShouldOpenUntitledFile` returning `false`; an `NSDocumentController` subclass
overriding `openUntitledDocumentAndDisplay` or `newDocument` for that purpose; a recent-documents list
built from `recentDocumentURLs`; `makeWindowControllers` code that wires the window title and undo
manager by hand.

```bash
rg -n -e 'applicationShouldOpenUntitledFile|applicationOpenUntitledFile' -e 'recentDocumentURLs' \
      -e '[Ww]elcome\w*(Window|Controller)' -e 'openUntitledDocumentAndDisplay' -e 'override func newDocument'
```

```swift
func applicationWillFinishLaunching(_ notification: Notification) {
    let launchOptions = NSDocumentController.LaunchOptions()
    launchOptions.title = "My App"
    launchOptions.style = .translucent   // .classic (Xcode 14), .rounded (Xcode 15), .translucent (Xcode 26, the default)
    launchOptions.primaryAction = NSDocumentLaunchAction(
        title: "New Document", subtitle: nil,
        image: NSImage(systemSymbolName: "plus.square", accessibilityDescription: nil)
    ) { _ in NSDocumentController.shared.newDocument(nil) }
    launchOptions.secondaryAction = NSDocumentLaunchAction(title: "Open…", image: nil) { _ in
        NSDocumentController.shared.openDocument(nil)
    }
    NSDocumentController.launchOptions = launchOptions
}

final class TextDocument: NSDocument {
    override func makeWindowControllers() {
        addWindowController(NSDocumentWindowController(documentViewController: TextViewController(document: self)))
    }
}

final class TextViewController: NSDocumentViewController {
    override func documentDidOpen() {
        super.documentDidOpen()
        // fill the UI from the document
    }
}
```

`NSDocumentViewController` keeps the window title and represented URL in step with the document and
answers `undoManager` with the document's. Objective-C: `+[NSDocumentController setLaunchOptions:]`,
`NSDocumentControllerLaunchOptions`, `-[NSDocumentWindowController initWithDocumentViewController:]`.

`style` (0.26.0+) picks which generation of Xcode's welcome window it looks like:
`.classic` is a titled window whose rows show each action's subtitle, with a "Show this window when
<app> launches" checkbox; `.rounded` and `.translucent` are borderless windows whose rows show the
title only. The checkbox stores its state under
`NSDocumentController.LaunchOptions.showsWindowAtLaunchDefaultsKey` (0.26.0+) — while it is off,
the window is not shown at launch but still is when the last document closes — so an app can bind its
own preference to the same key. `showsLaunchCheckbox` (0.37.0+) puts the checkbox in the other two
styles as well, or takes it out of `.classic`. Options are read when the window is built: after
changing one, assign `NSDocumentController.launchOptions` again (the same object will do).
In the recent documents, a double-click or Return (0.37.0+) opens the selected one. Tab leads to the
actions, where the arrow keys move the focus ring and Space or Return performs the action it is on (0.37.0+).

**Adopting**: set the launch options in `applicationWillFinishLaunching`, then delete the welcome
window controller, the `applicationShouldOpenUntitledFile` override and the `NSDocumentController`
overrides that existed only for it. Code that created a blank document by calling
`openUntitledDocumentAndDisplay(_:)` calls `newDocument(nil)` instead.

### The window on its own — `NSDocumentLaunchWindowController` (0.37.0+)

The same window, for an app that decides itself when it shows: one without documents, one that shows
something else at launch, or one whose windows UIFoundation's `WindowLifecycleController` looks after.
It never shows or closes by itself, and leaves `NSDocumentController` as it is. Use it instead of
`NSDocumentController.launchOptions`, not beside it.

```swift
let launchOptions = NSDocumentController.LaunchOptions()
launchOptions.showsLaunchCheckbox = true
launchOptions.primaryAction = …

let welcomeWindowController = NSDocumentLaunchWindowController(launchOptions: launchOptions)
welcomeWindowController.window?.contentView?.addInteraction(NSDropInteraction(delegate: self))   // files dropped on it
welcomeWindowController.showWindow(nil)

// What the checkbox stores is yours to read, at launch only; a missing value means true.
let key = NSDocumentController.LaunchOptions.showsWindowAtLaunchDefaultsKey
let showsWindowAtLaunch = UserDefaults.standard.object(forKey: key) == nil || UserDefaults.standard.bool(forKey: key)
```

Keep the controller; a closed window can be shown again, and reads the recent documents anew each time.
They open through `NSDocumentController.shared`. The options are read once: for others, make another
controller. The window's `delegate` is yours. With `WindowLifecycleController`, return
`.welcomeWindow(welcomeWindowController)` as the presentation, and it closes when a document's window
opens. Objective-C: `-[NSDocumentLaunchWindowController initWithLaunchOptions:]`.

## Debugging the responder chain — `NSResponderDebugPanel` (0.24.0+)

A floating panel that shows how AppKit routes events and actions in the app, and never becomes the key or the main
window, so showing it and clicking it leave the key window and its first responder as they were. Use it in place of
`po [[NSApp keyWindow] firstResponder]` and hand-written `nextResponder` or `nextKeyView` walks.

```swift
// A Debug menu item, or a breakpoint action: `expr NSResponderDebugPanel.shared.orderFront(nil)`
@objc func toggleResponderDebugPanel(_ sender: Any?) {
    let panel = NSResponderDebugPanel.shared
    if panel.isVisible { panel.orderOut(sender) } else { panel.orderFront(sender) }
}

// Trace an action no main menu item sends — a toolbar item's or a button's with a nil target
NSResponderDebugPanel.shared.actionSelector = #selector(MyEditor.formatDocument(_:))
```

Its three sections:

- **Chain** — the key window, the main window and the first responder, then every object AppKit asks for a nil-targeted
  action in AppKit's order — the key window's chain with the window's delegate, window controller, content view
  controller and document, the main window's chain, `NSApp` and its delegate, the shared document controller if the
  app has one — with the handler of the chosen action marked and the target `targetForAction(_:to:from:)` resolves.
  The pop-up lists the
  main menu's nil-target actions; `actionSelector` traces any other.
- **Key View Loop** — the views Tab visits from the first responder, with the reason each skipped view is passed over
  (hidden, refuses first responder, needs Full Keyboard Access).
- **Under Mouse** — the view a click at the pointer would hit and its superviews, outlined in its window.

The `⋯` menu writes each section to the console. Objective-C: `NSResponderDebugPanel.sharedPanel`,
`sharedPanelExists`, `actionSelector`. Check `sharedPanelExists` instead of reading `shared` where merely asking must
not create the panel.

---
name: appkit-app-modernization
description: Use when writing, reviewing or migrating AppKit UI code in a project that depends on AppKitPlus (`import AppKitPlus`, AppKitPlus-Release) — use its API instead of hand-rolling, and inventory legacy code for migration. Covers NSOutlineViewDiffableDataSource, NSTableViewDiffableReorderableDataSource, NSBrowserDiffableDataSource, NSBoardView, NSNodeGraphView, NSDependencyMapView, cell registrations, NSListContentConfiguration, NSBackgroundConfiguration, NSViewAccessory, NSAction, NSButton.Configuration, NSView.animate, NSTraitCollection, NSLayerBackedView/NSShape, NSStructuredLayoutView, NSContentUnavailableConfiguration, NSTableViewController, NSConfigurableTableHeaderView, NSHostingConfiguration, updateProperties, bind(_:from:to:), NSGraphicsImageRenderer, NSEffectView, NSNavigationController, NSScreenEdgePanelController, drag/drop, NSCursorInteraction, NSFindInteraction, NSCanvasClipView/ControlsInteraction, NSControlFlowGraphView, NSPopUpPathControl, NSTabBar, NSFilterSearchField/TokenField/ControlBar.
---

# Modernising an AppKit App with AppKitPlus

AppKitPlus adds the APIs AppKit is missing — most of them UIKit's, spelled the AppKit way
(`UIListContentConfiguration` → `NSListContentConfiguration`, `UIView.animate` →
`NSView.animate`, `UICollectionView.CellRegistration` → `NSTableView.CellRegistration`).

**Treat every AppKitPlus type as part of AppKit.** Import it next to AppKit and use it exactly the
way you would use AppKit's own classes:

```swift
import AppKit
import AppKitPlus
```

## Step 0 — confirm the dependency and find its headers

```bash
rg -l 'AppKitPlus-Release|AppKitPlus\.xcframework|import AppKitPlus' \
   --glob 'Package.swift' --glob 'Package.resolved' --glob '*.pbxproj' --glob '*.swift'
```

A package may also reach it through a trait (`traits: ["AppKitPlus"]` on UIFoundation or RxAppKit).
The version is the `AppKitPlus-Release` pin in `Package.resolved`. New dependencies take the latest
release, which is the release this skill describes:

```swift
.package(url: "https://github.com/AppKitSupportProgram/AppKitPlus-Release", from: "0.37.0")
// target dependency: .product(name: "AppKitPlus", package: "AppKitPlus-Release")
```

**Linking it statically (0.26.0+).** `AppKitPlusStatic`, the package's second macOS product, is
the same framework as a static library — for a command-line tool, a plugin, or an app that ships a
single executable. It is still imported as `AppKitPlus`; only the product name changes:

```swift
// target dependency: .product(name: "AppKitPlusStatic", package: "AppKitPlus-Release")
```

Depend on one of the two products, and link AppKitPlus into only one binary of a process: a second
copy registers the same classes again. A target that uses nothing of AppKitPlus but category methods
(`NSView.animate`, …) references no symbol that brings the library in, so it also needs `-ObjC` in
Other Linker Flags. Crash reports name AppKitPlus's functions from your app's own dSYM, without line
numbers. A command-line tool has no Frameworks directory for the framework's resources, so
`NSObjectGridGraph` stays empty there.

**SwiftUI content is a product of its own (0.26.0+).** `NSHostingConfiguration` and the trait
bridge into SwiftUI (`NSTraitBridgedEnvironmentKey`, `EnvironmentValues.hostTraitCollection`,
`resolvedTraitCollection`) live in `AppKitPlusSwiftUI`, so that AppKitPlus itself never links SwiftUI.
Its product brings AppKitPlus along; a file that uses them writes `import AppKitPlusSwiftUI` beside
`import AppKitPlus`. With `AppKitPlusStatic`, depend on `AppKitPlusSwiftUIStatic` instead:

```swift
// target dependency: .product(name: "AppKitPlusSwiftUI", package: "AppKitPlus-Release")
// or, linked statically: .product(name: "AppKitPlusSwiftUIStatic", package: "AppKitPlus-Release")
```

**macOS 14.0 is the minimum (0.24.0+).** A target built for less cannot `import AppKitPlus`, and
SwiftPM rejects a package declaring less that depends on AppKitPlus-Release: raise the deployment target,
or the package's `platforms`, to `.macOS(.v14)`. Below macOS 13.3, Swift could not cast to or adopt the
framework's Objective-C protocols correctly, so older releases had silent failures there.

**The installed headers are the reference.** Every public declaration documents its contract in its
doc comment — defaults, call order, threading, availability — the way Apple's headers do. Read the
doc comment of an API before using it; where this skill and a header disagree, the header wins.

```
<artifacts>/appkitplus-release/AppKitPlus/AppKitPlus.xcframework/macos-arm64_arm64e_x86_64/AppKitPlus.framework/
├── Headers/                                   # one header per type
├── Modules/AppKitPlus.swiftmodule/*.swiftinterface   # the Swift overlay
└── Resources/Info.plist                       # CFBundleShortVersionString = installed version
```

`<artifacts>` is `<scratch path>/artifacts` for a SwiftPM build (`.build/` unless the project passes
`--scratch-path`) and `<DerivedData>/SourcePackages/artifacts` for an Xcode build.

To see a header the way Swift imports it — every public header is a submodule named after the
header, with `+` written as `_`:

```bash
FRAMEWORK_DIRECTORY=<artifacts>/appkitplus-release/AppKitPlus/AppKitPlus.xcframework/macos-arm64_arm64e_x86_64
xcrun swift-synthesize-interface -module-name AppKitPlus.NSView_Animation \
    -F "$FRAMEWORK_DIRECTORY" -target arm64-apple-macos14 -sdk "$(xcrun --sdk macosx --show-sdk-path)"
# -module-name AppKitPlus gives the Swift-only overlay (registrations, configuration structs, …)
```

This skill describes the newest release. An API marked with a version — **0.6.0+** — first shipped in
that release, and a project pinned to an older one does not have it; on an older pin, check the
installed headers before using anything here.

## How to work

**New code — AppKitPlus by default.** Before writing any pattern in the left column of the table
below, use the AppKitPlus API in the middle column.

**Existing code — inventory first, never rewrite on sight.**

1. Run the sweep below, then the detection searches of each area you care about (in the reference
   files).
2. Give the user a list grouped by area: `file:line`, the current pattern, the AppKitPlus
   replacement, and anything the user would see change.
3. Migrate only what the user picks, **one area per change**, keeping visible behaviour identical
   unless the user asked for the new behaviour. Do not touch neighbouring code that belongs to
   another area.
4. Build and run the project's tests after each area.

**The project also uses UIFoundation with its `AppKitPlus` trait?** UIFoundation's own types already
sit on AppKitPlus (`LayerBackedView` inherits `NSLayerBackedView`). Use those as the
`uifoundation-widgets` skill describes, and reach for AppKitPlus directly for everything UIFoundation
does not wrap.

### First sweep

```bash
rg -n -e 'NSOutlineViewDataSource|NSTableViewDataSource|NSBrowserDelegate|NSTreeController' \
      -e 'makeView\(withIdentifier:|makeItem\(withIdentifier:|makeViewWithIdentifier:|makeItemWithIdentifier:' \
      -e 'drawSelection\(in|drawBackground\(in|drawSelectionInRect:|drawBackgroundInRect:' \
      -e 'viewDidChangeEffectiveAppearance|accessibilityDisplayOptionsDidChange' \
      -e 'NSAnimationContext\.runAnimationGroup|\.animator\(\)|CA(Basic|Spring|Keyframe)Animation\(|CATransition\(\)' \
      -e 'lockFocus|NSBitmapImageRep\(bitmapDataPlanes|CGPDFContextCreate' \
      -e 'transition\(from:[^)]*to:[^)]*options:|NSPageController' \
      -e '\bNSDrawer\b|applicationShouldOpenUntitledFile' \
      -e 'registerForDraggedTypes|beginDraggingSession\(with|momentumPhase|menuNeedsUpdate' \
      -e 'addCursorRect|resetCursorRects|NSTrackingArea\(|updateTrackingAreas' \
      -e '\.action\s*=\s*#selector|\.bezelStyle\s*=|setButtonType\(' \
      -e 'documentView\s*=|NSScrollView\(\)|NSTableColumn\(identifier:|outlineTableColumn\s*=' \
      -e 'constrainBoundsRect|setMagnification\(|otherMouseDragged|openHand|closedHand' \
      -e 'NSTableHeaderCell|NSTableHeaderView|headerView\?*\.frame' \
      -e 'resizeSubviews\(withOldSize:|resizeSubviewsWithOldSize:|preferredMaxLayoutWidth'
```

## Instead of this, use that

| About to write | Use | Reference |
|---|---|---|
| `NSOutlineViewDataSource` walking a node tree; `reloadData` / `insertItems(at:inParent:)` after model changes; `NSTreeController` | `NSOutlineViewDiffableDataSource`, `NSOutlineViewDiffableSectionDataSource`, `NSDiffableDataSourceSectionSnapshot` | [lists-and-cells](references/lists-and-cells.md) |
| `NSTableViewDataSource` with hand-written drag reordering or `sortDescriptorsDidChange` | `NSTableViewDiffableReorderableDataSource` | lists-and-cells |
| a table or outline data source — often a diffable data source subclass — or a collection view or browser delegate implementing `pasteboardWriterForRow` / `pasteboardWriterForItem(At:)`, `validateDrop` and `acceptDrop` to drag rows or items out or take drops in; UIKit code using `UITableView` / `UICollectionView` `dragDelegate` / `dropDelegate` | `dragDelegate` / `dropDelegate` on `NSTableView`, `NSOutlineView`, `NSCollectionView` and `NSBrowser` (0.24.0+) | [interactions-and-controls](references/interactions-and-controls.md) |
| `enumerateDraggingItems` in a table, outline or collection view's `draggingSession(_:willBeginAt:…)` to restyle the dragging images; `animatesToDestination` with frames written in `acceptDrop`; UIKit code using the drop coordinator's `drop(_:toRowAt:)` / `drop(_:toItemAt:)` or `dragPreviewParametersForRowAt` / `dropPreviewParametersForRowAt` | the drop coordinator's `drop(_:toRow:)`, `drop(_:intoRow:rect:)`, `drop(_:to:)` and `NSDragAnimating`; `NSDragPreviewParameters` from `dragPreviewParametersForRow` / `dropPreviewParametersForRow`; `NSDragItem.previewProvider` (0.24.0+) | [interactions-and-controls](references/interactions-and-controls.md) |
| a dummy row or item inserted into the model while a dropped item's data loads, removed again afterwards; UIKit code using `UITableViewDropPlaceholder` / `UICollectionViewDropPlaceholder` | the drop coordinator's `drop(_:to:)` with `NSTableViewDropPlaceholder`, `NSOutlineViewDropPlaceholder` or `NSCollectionViewDropPlaceholder`, and the context's `commitInsertion(dataSourceUpdates:)` (0.24.0+) | [interactions-and-controls](references/interactions-and-controls.md) |
| `NSBrowserDelegate` with `NSBrowserCell` subclasses | `NSViewBasedBrowser` + `NSBrowserDiffableDataSource` | lists-and-cells |
| a board of columns built by hand — collection or table views side by side in a horizontal `NSScrollView`, one data source per column, selection synced across them, cards moved between columns with `pasteboardWriter…` / `validateDrop` / `acceptDrop`; a Kanban or GitHub Projects–style board | `NSBoardView` + `NSBoardViewDiffableDataSource`, or a plain `NSBoardViewDataSource` with `insertItems(at:)` / `performBatchUpdates`; `NSBoardCardView` with its accessory rows, `NSBoardColumnHeaderView` (0.27.0+) | lists-and-cells |
| a Cover Flow or 3D carousel of covers built by hand — a SwiftUI `ScrollView` of covers turned with `rotation3DEffect`, layers transformed with `CATransform3D`; ImageKit's private `IKImageFlowView`; a cover view above a table or outline view in a split view, selection synced by hand | `NSCoverFlowView` with `NSCoverFlowViewDataSource` / `NSCoverFlowViewDelegate`; `NSCoverFlowViewController` for Finder's covers-above-outline layout (0.28.0+) | lists-and-cells |
| `makeView(withIdentifier:owner:) as? MyCell`, `register(_:forIdentifier:)`, `makeItem(withIdentifier:for:)` | `NSTableView.CellRegistration`, `NSOutlineView.CellRegistration`, `NSCollectionView.ItemRegistration` + `dequeueConfigured…` | lists-and-cells |
| `reloadData(forRowIndexes:columnIndexes:)`, `reloadItem(_:)` or `reloadItems(at:)` only so that rows or items show their model's new values, often followed by `noteHeightOfRows(withIndexesChanged:)`; `snapshot.reloadItems(_:)` for the same reason | `NSTableView.reconfigureRows(at:)`, `NSOutlineView.reconfigureItems(_:)`, `NSCollectionView.reconfigureItems(at:)`; `snapshot.reconfigureItems(_:)` (0.24.0+) | lists-and-cells |
| an `NSTableHeaderCell` subclass drawing its own background, separators, title font or colour; an `NSTableHeaderView` subclass overriding `draw(_:)`; `font` / `textColor` set on a column's `headerCell`; a header height set on its frame followed by `tile()`; buttons or pop-ups laid over a column header | `NSConfigurableTableHeaderView` + `NSTableColumnHeaderConfiguration`, `configurationUpdateHandler`, `setAccessories(_:for:)` (0.27.0+) | lists-and-cells |
| a view controller that builds `NSScrollView` + `NSTableView` / `NSOutlineView` / `NSCollectionView` / `NSBrowser` in `loadView`, adds the column, wires `dataSource` / `delegate`, overrides `preferredFirstResponder` | `NSTableViewController`, `NSOutlineViewController`, `NSCollectionViewController`, `NSBrowserViewController` (0.7.0+) | lists-and-cells |
| an Auto Layout view (often an `NSStackView`) in an `NSScrollView` with hand-written width and height constraints, a flipped wrapper view or `NSClipView` subclass, `contentInsets` arithmetic | `NSScrollViewController(documentView:)` (0.7.0+) | lists-and-cells |
| `cell.textField?.stringValue = …`, `cell.imageView?.image = …`; cell subclasses laying out a title, subtitle and icon | `NSListContentConfiguration` through `contentConfiguration` | lists-and-cells |
| a search result row whose match disappears behind the trailing "…"; a line shortened around its match by hand — `prefix` / `suffix` by a number of characters, `size()` or `boundingRect(with:)` in a loop, redone when the column resizes | `NSLabel.focusedRange`, or `truncated(toWidth:maximumNumberOfLines:focusedOn:)` for the text of an `NSTextField` (0.31.0+) | lists-and-cells |
| `drawSelection(in:)` / `drawBackground(in:)` overrides; restyling in `isSelected` / `backgroundStyle` overrides; hover tracking areas in cells | `NSBackgroundConfiguration`; `configurationUpdateHandler` / `updateConfiguration(using:)` with the configuration state | lists-and-cells |
| info buttons (and their popovers), checkmarks, count badges, pop-up chevrons, hover "…" buttons re-creating the row's context menu, status symbols and spinners, switches, steppers and small buttons, built into cells | `accessories` (`NSViewAccessory`: `.detail(popover:)`, `.actionMenu`, `.image`, `.progress`, `.badge`, `.avatar` (0.27.0+), `.switch`, `.stepper`, `.button`, `.slider` (0.20.0+), …) | lists-and-cells |
| an `NSHostingView` embedded in a cell by hand | `NSHostingConfiguration` (`import AppKitPlusSwiftUI`, 0.26.0+) | lists-and-cells |
| empty-state and loading overlays toggled with `isHidden` | `contentUnavailableConfiguration` on the view controller or on the view it covers (`NSContentUnavailableConfiguration`) | lists-and-cells |
| list icons drawn by hand — a coloured rounded square with a letter, Xcode style; an image swapped for a white version in selected rows or faded in a background window; a menu image redrawn for the highlighted item | `NSIcon` (Xcode's code symbol, language and stack frame icons, or an `NSGeneratedIconSpecification` of your own) shown in `NSIconView`; `NSMenuItem.icon` (0.15.0+) | lists-and-cells |
| `viewDidChangeEffectiveAppearance`; accessibility display, key/main window, screen and backing-scale notifications; walking up to the enclosing table for its style | `traitCollection` + `registerForTraitChanges` | [view-environment](references/view-environment.md) |
| environment values pushed down the view tree by hand | a custom `NSTraitDefinition` + `traitOverrides` | view-environment |
| `perform(_:with:afterDelay: 0)` coalescing, `withObservationTracking` loops, `didSet { updateUI() }` | `updateProperties()` + `setNeedsUpdateProperties()` | view-environment |
| an action method that copies a control's value into the model, plus `didSet`, KVO or `observe {}` code copying the model back into the control with a flag against the echo; Cocoa bindings (`bind(_:to:withKeyPath:options:)`, Interface Builder bindings) to an `NSObjectController` or `@objc dynamic` properties | `bind(_:from:to:)` on the control with an `@Observable` model — `format:` or `conversion:` when the types differ; `NSControlValueBinding` for a key-value observed model (0.26.0+) | [interactions-and-controls](references/interactions-and-controls.md) |
| `wantsLayer = true` boilerplate, first-layout / first-appear flags, per-container padding properties | `NSLayerBackedView`, `NSLayerBackedViewController`; `NSLayerBackedControl`, `NSLayerBackedTableCellView`, `NSLayerBackedCollectionViewItem` (0.9.0+); layout margins and the same hooks without the layer defaults through `NSPlusView` / `NSPlusViewController` (0.18.0+) | view-environment |
| `layer?.cornerRadius` / `backgroundColor` / `borderWidth` / `borderColor` / `shadow…` written from outside the view, `.cgColor` taken from a dynamic colour | `cornerRadius`, `cornerCurve`, `backgroundColor`, `borderColor` / `borderWidth` / `borderPositions` / `borderLocation` / `borderInsets`, `shadowProperties` on `NSLayerBackedView` and its two siblings (0.24.0+); `clipsToBounds` for `masksToBounds` | view-environment |
| a corner radius recomputed as `height / 2` on every resize; `layer.maskedCorners` or a `CAShapeLayer` mask written for a tag, pill, avatar or card; `drawFocusRingMask` / `focusRingMaskBounds` overridden to round a control's focus ring | `shape` — an `NSShape`: `.capsule`, `.circle`, `.rect(cornerRadius:cornerCurve:maskedCorners:)`, `.path`, or your own `NSShapeProvider` — on `NSLayerBackedView` and its two siblings, with `clipsHitTestingToShape`; `NSShape.resolve(in:isFlipped:)` for a path to draw (0.25.0+) | view-environment |
| centre arithmetic, `layer?.setAffineTransform`, `addSubview(_:positioned:relativeTo:)` | `center`, `transform`, `contentMode`, `bringSubview(toFront:)`, `insertSubview(_:aboveSubview:)` | view-environment |
| `NSVisualEffectView` / `NSGlassEffectView` behind `#available` branches | `NSEffectView` + `NSVisualEffect` / `NSGlassEffect` | view-environment |
| a bridging header declaring `NSGlassEffectView`'s private `_variant` / `_subvariant` / `_interactionState`; `setValue(_:forKey: "_variant")` on a glass view, or an effect view's backing glass dug out to set it | `NSGlassEffect._variant`, `._subvariant` and the other glass settings through `import AppKitPlus.SPI` (0.26.0+) | view-environment |
| a container that swaps its own backdrop view per style; a backdrop no stock effect covers | an `NSEffect` subclass + `NSEffectHandler` (`import AppKitPlus.NSEffectSubclass`), shown through `NSEffectView` | view-environment |
| a sizing view plus a temporary width constraint to read `fittingSize` at a given width; KVC strings or bridging-header declarations reaching AppKit's private `NSView` members (`"ignoreHitTest"`) | `systemLayoutSizeFitting(_:withHorizontalFittingPriority:verticalFittingPriority:)`, `ignoreHitTest`, `mask`, … through `import AppKitPlus.SPI` (0.15.0+) | view-environment |
| frames set by hand in `layout()` or `resizeSubviews(withOldSize:)`; a parent measuring its labels with `sizeThatFits` / `preferredMaxLayoutWidth` after every change to size itself; constraints rebuilt to fit a row's icon, wrapping title and badges | `NSStructuredLayoutView` with `NSStructuredLayoutTextField` / `NSStructuredLayoutImageView`, `@NSView.Invalidating(.structuredLayout)` (0.23.0+) | view-environment |
| global styling singletons applied in `awakeFromNib` | `appearance()` proxies | view-environment |
| `NSAnimationContext.runAnimationGroup` + `animator()`; hand-built `CABasicAnimation` / `CASpringAnimation` / `CATransition` on a view | the `NSView.animate` family (macOS 15; macOS 14 (0.24.0+)) | [animation-and-drawing](references/animation-and-drawing.md) |
| a drag or scroll handler that sets `layer.speed` / `timeOffset` to scrub an animation, or rebuilds frames per event and animates the rest by hand | `NSViewPropertyAnimator` — pause, `fractionComplete`, `isReversed`, `continueAnimation(withTimingParameters:durationFactor:)` (0.24.0+) | animation-and-drawing |
| `scrollWheel(with:)` overrides or event monitors that turn two-finger swipes into progress, with hand-measured release velocity and momentum filtering; a pan recognizer that finishes or reverses a drawer by distance | `NSAnimationScrubbingInteraction` driving an `NSViewPropertyAnimator` (0.24.0+) | animation-and-drawing |
| `NSImage.lockFocus`, `NSBitmapImageRep` + `NSGraphicsContext`, `CGPDFContextCreate` | `NSGraphicsImageRenderer`, `NSGraphicsPDFRenderer` | animation-and-drawing |
| a `CATiledLayer` whose tiles show blank and fade in, `drawLayer(_:in:)` drawing the context's clip box; a long list, document or table drawn into one huge layer or view; a hand-made cache of bitmaps for parts of a large view | `NSTiledLayer` (0.27.0+) | animation-and-drawing |
| a UIKit-compatibility `extension NSBezierPath` (`addLine(to:)`, `byRoundingCorners:`) | the AppKitPlus `NSBezierPath` construction API | animation-and-drawing |
| an app's own `CGRect.inset(by: NSEdgeInsets)`, `NSEdgeInsets: Equatable`, `NSStringFromCGRect` shims; `NSValue(bytes:objCType:)` for transforms | the `UIGeometry.h` helpers (0.6.0+) | animation-and-drawing |
| porting `UILabel` code; text that shrinks to fit | `NSLabel` | animation-and-drawing |
| a hand-rolled view-controller stack on `transition(from:to:options:)`; custom back buttons | `NSNavigationController` + `navigationItem` / `NSBarButtonItem` | [navigation-and-windows](references/navigation-and-windows.md) |
| pages on an `NSNavigationController` inset by hand for the navigation bar — `contentInsets` set from `topLayoutGuide.length`, content pinned to `topLayoutGuide` only to clear the bar | nothing: the bars are in the page's safe area, so `safeAreaLayoutGuide` and scroll views that adjust their insets clear them (0.7.0+) | navigation-and-windows |
| hand-written `NSViewControllerPresentationAnimator` slides | `NSNavigationParallaxTransition`, the transition controllers | navigation-and-windows |
| a panel, card or overlay added over the window's content by hand — its own dimming view, a view that blocks clicks underneath, focus moved in and back, a hand-written `NSViewControllerPresentationAnimator`; UIKit code using `modalPresentationStyle = .custom` | `presentAsCustom(_:)` with a `transitioningDelegate` and an `NSPresentationController` subclass (0.24.0+); an inline banner over an editor that must stay usable sets `containerIgnoresMouseEvents` (0.24.0+) | navigation-and-windows |
| a navigation delegate returning a UIKit-style, slide or cross-fade animator for every push and pop | `preferredTransition = .navigationParallax` / `.slide` / `.zoomingCrossfade` on the pages (0.22.0+) | navigation-and-windows |
| a custom push or pop that cannot follow a gesture; gesture code that sets page frames per event and animates the rest by hand | the delegate's animator plus `NSPercentDrivenInteractiveTransition` from `navigationController(_:interactionControllerFor:)`, optionally `interruptibleAnimator(using:)` (0.24.0+) | navigation-and-windows |
| a page that grows out of the cell it was opened from: snapshot views animated between a grid item and a pushed page, a navigation delegate returning a hand-written zoom animator, trackpad code that shrinks the page back | `preferredTransition = .zoom { … }` on the pushed page (0.22.0+) | navigation-and-windows |
| `NSDrawer` | `NSModernDrawer` | navigation-and-windows |
| a borderless `NSWindow` or `NSPanel` built by hand to flash "Copied" or "Build Succeeded" and fade it out on a timer; an `NSVisualEffectView` HUD square or a toast view laid over the content; UIFoundation's `SystemHUD` | `NSBezelAlertPanel` (0.26.0+) | navigation-and-windows |
| a borderless, nonactivating `NSPanel` docked to a screen edge by hand — `ignoresMouseEvents` toggled from a mouse-moved monitor, a global monitor that closes it on outside clicks, `orderOut` + `orderFrontRegardless` to give the keyboard back, a strip that grows into a sidebar; an `NSStatusItem` menu nested so deep it should be a panel that stays open | `NSScreenEdgePanelController` (0.28.0+) | navigation-and-windows |
| `po [[NSApp keyWindow] firstResponder]` and `nextResponder` walks in lldb; logging the responder chain or `nextKeyView` by hand; AppKit's hidden Debug menu (`_NS_4445425547`) | `NSResponderDebugPanel.shared.orderFront(nil)` (0.24.0+) | navigation-and-windows |
| a welcome window shown from `applicationDidFinishLaunching`; `applicationShouldOpenUntitledFile` tricks | `NSDocumentController.launchOptions`, or `NSDocumentLaunchWindowController` where the app decides when it shows (0.37.0+), + `NSDocumentViewController` / `NSDocumentWindowController` | navigation-and-windows |
| `addButton(withTitle:)` followed by a `switch` over `.alertFirstButtonReturn`, `.alertSecondButtonReturn`, …; an alert button's `keyEquivalent` set by hand so Escape cancels or Return skips a destructive button; `runModal()` called from a `Task` or other async code | `NSAlertAction` (`.default` / `.cancel` / `.destructive`) with `addAction(_:)` and `preferredAction`, and `await alert.present(for:)` (0.25.0+) | navigation-and-windows |
| an `NSOpenPanel` / `NSSavePanel` set up property by property — `canChooseDirectories`, `allowedContentTypes`, `nameFieldStringValue`, `prompt` — and the same setup repeated wherever that panel is shown | `NSOpenPanel.Configuration` / `NSSavePanel.Configuration` and their presets (`.folder()`, `.documents(contentTypes:)`, `.document(contentType:)`, `.export(contentTypes:)`, …), then `makePanel()` (0.24.0+) | navigation-and-windows |
| `registerForDraggedTypes` + `NSDraggingDestination` overrides; `beginDraggingSession` from `mouseDragged` | `NSDropInteraction`, `NSDragInteraction`, `NSSpringLoadedInteraction` | [interactions-and-controls](references/interactions-and-controls.md) |
| `string(forType: .string)`, `readObjects(forClasses:)`, `clearContents()` + `writeObjects(_:)` for one value; `availableType(from:)` checks enabling Paste; a `UIPasteboard`-style `extension NSPasteboard` | `NSPasteboard.string` / `url` / `image` / `color`, their plurals, and `hasStrings` / `hasURLs` / `hasImages` / `hasColors` (0.7.0+) | interactions-and-controls |
| overlay chevron buttons paging a horizontal scroll view | `NSScrollPagingInteraction` | interactions-and-controls |
| `addCursorRect(_:cursor:)` in `resetCursorRects`; `NSCursor.set()` / `push()` from `mouseEntered` or `mouseMoved`; a `.cursorUpdate` tracking area | `NSCursorInteraction` (0.6.0+) | interactions-and-controls |
| hover highlights on a hand-made `NSTrackingArea` — `mouseEntered` / `mouseExited` plus `updateTrackingAreas` | `NSHoverAppearanceInteraction` (0.6.0+) | interactions-and-controls |
| snapping driven by `momentumPhase` or `didEndLiveScrollNotification` | `NSScrollBehaviorInteraction` + `NSScrollBehavior` | interactions-and-controls |
| a nested `NSScrollView` whose `scrollWheel(with:)` hands the event to `nextResponder` or `enclosingScrollView` when it cannot scroll; an outer scroll view overriding `wantsForwardedScrollEvents(for:)` so the nested one gives scrolls up | `NSScrollView.forwardsScrollEventsAtEdges` (0.22.0+) | interactions-and-controls |
| an `NSScroller` subclass drawing lines for errors, search matches or changes in its track; a strip view beside or over the vertical scroller doing the same; a scroller's `mouseDown(with:)` comparing the click with positions it drew | `NSMarkedScroller` (0.31.0+) | interactions-and-controls |
| a canvas, diagram or node editor in an `NSScrollView` with a huge fixed document so scrolling rarely meets an edge; an `NSClipView` subclass that shifts the document back to the middle near an edge or centres a small one in `constrainBoundsRect(_:)`; `keyDown` / `mouseDown` overrides, gesture recognizers or event monitors for Space-drag and middle-button panning, Z-key zoom or Command-scroll zoom, with hand-pushed hand cursors | `NSCanvasClipView` as the scroll view's `contentView`; `NSCanvasNavigationInteraction` added to the scroll view, its `zoomIn(_:)` / `zoomOut(_:)` / `zoomToActualSize(_:)` as menu actions (0.30.0+) | interactions-and-controls |
| a floating bar of zoom buttons over a scroll view — minus, a percentage, plus, fit — placed by hand in `viewDidLayout`, with key-value observing of `magnification`, `additionalSafeAreaInsets` to keep the content clear of it and a `hitTest(_:)` override; dragging a canvas by hand in `mouseDragged` | `NSCanvasControlsInteraction` added to the scroll view (0.34.0+) | interactions-and-controls |
| a disassembler's control flow graph: Graphviz `dot` output shown as SVG, PNG or in a web view; a Graphviz, OGDF or ELK dependency placing basic blocks; block views placed by hand with arrows drawn between them; hand-written rubber-band selection or arrow-key moves between boxes; a block limit that keeps large functions from being laid out on the main thread; token highlighting by recolouring and reloading, names shortened to keep blocks narrow, hit testing on edges | `NSControlFlowGraphView`, given blocks and successors by a data source, in `scrollableControlFlowGraphView()`; `reloadDataInBackground()` for large functions (0.30.0+); `highlightingAttributeName`, `maximumBlockWidth`, `zoomToFit(_:)`, `edge(at:)` and `mouseDidMoveOverEdge` (0.31.0+) | interactions-and-controls |
| async menu loading in `menuNeedsUpdate` with a "Loading…" item | `NSDeferredMenuItem` (macOS 14) | interactions-and-controls |
| an `NSMenuItem.view` that redraws the item's title, check mark and highlight by hand to put a switch, slider, lock, badge or colour row beside them; `mouseUp` in a menu item's view calling `performActionForItem(at:)` and `cancelTracking()` | `NSAccessoryMenuItem` with `accessories` (0.20.0+) | interactions-and-controls |
| a search field put into an `NSMenu`, or key handling that hides menu items as the user types (`menuHasKeyEquivalent`, Carbon menu events, a `DVTFilteringMenu`-style subclass) | `NSMenu.filtersItemsWhileTyping` (0.16.0+, macOS 15) | interactions-and-controls |
| an `NSPathControl` with `pathStyle = .popUp` or a menu built per component; a breadcrumb of pop-up buttons rebuilt by hand when the selection changes | `NSPopUpPathControl` + `NSPopUpPathItem` on the model objects (0.8.0+); `navigationPresentationStyle = .popover` for searchable popovers instead of menus (0.18.0+) | interactions-and-controls |
| an `NSTableView` and a search field in an `NSPopover` built by hand to pick one of many items — a scheme, target or destination chooser; an `NSMenu` with an `NSSearchField` in a custom view; a pop-up button whose menu grew too long to scan | `NSNavigationPopoverController` + `NSNavigationPopoverItem` (0.18.0+) | interactions-and-controls |
| an `NSSearchField` with toggle buttons or a spinner laid over it; a hand-drawn "filter is on" background; a match count drawn next to the text | `NSFilterSearchField` (`addFilterButton(with:…)`, `progress`, `numberOfMatches`) (0.9.0+) | interactions-and-controls |
| an `NSTokenField` whose delegate parses `key:value` text into model objects, draws its own tokens, builds a completion popover, or saves recent filters; a search field meant to filter like Xcode's navigators (`loo*`, Begins With / Ends With) | `NSFilterTokenField` + `NSFilterToken` / `NSFilterTokenType` (0.9.0+); value marks and the delegate's token text for the navigators' text tokens (0.18.0+) | interactions-and-controls |
| a navigator-style bar under a list — a filter field with menu or action buttons beside it, laid out by hand; an `NSGlassEffectView` wrapped around a search field | `NSFilterControlBar` + `NSFilterControlBarItem` (0.10.0+); `NSFilterControlBarItemGroup` for buttons sharing one capsule (0.14.0+) | interactions-and-controls |
| a strip of buttons, labels and fields above or below an editor: an `NSStackView` with separator boxes between groups of controls, `setVisibilityPriority(_:for:)` or a width check in `layout()` hiding controls in a narrow window | `NSControlBar` + `NSControlBarItem` with `leadingItemGroups` / `trailingItemGroups` and `widthMode` (0.31.0+) | interactions-and-controls |
| a table or text view listing the calls of a crash, a sample or a paused thread, with library code hidden by hand and an "open" button per row | `NSBacktraceView` with `NSBacktraceThread` / `NSBacktraceFrame` (0.32.0+) | interactions-and-controls |
| a table of the callers of a function, search results or other calls that is not a whole backtrace: a cell with an icon, a number, a name and a dimmed library or file and line, built from labels and constraints | `NSBacktraceFrameContentConfiguration`, in an `NSBacktraceFrameCellView` for long lists (0.33.0+) | interactions-and-controls |
| a find field that builds an `NSRegularExpression` from typed text by hand; "digits" or "any word" offered as options beside the field; a find and replace pair where the user types `$1` | `NSFindPatternSearchField` + `NSFindPatternComponents` (0.13.0+) | interactions-and-controls |
| an `NSTextFinder` kept by hand; `performTextFinderAction(_:)` / `performFindPanelAction(_:)` overrides forwarding the sender's tag; an `NSTextFinderClient` with `stringAtIndex(_:effectiveRange:endsWithSearchBoundary:)`, `contentView(at:effectiveCharacterRange:)`, `rects(forCharacterRange:)` | `NSFindInteraction` + `NSTextProvidingFindSession` / `NSTextProviding`, or `NSTextSearchingFindSession` / `NSTextSearching` for content that searches itself (0.14.0+) | interactions-and-controls |
| a row of buttons or a custom view drawn as tabs, with hand-written close buttons, hover tracking and drag reordering; an `NSSegmentedControl` or an `NSTabView` tab strip standing in for closable tabs; UIFoundation's `TabBar` with its data source | `NSTabBar` + `NSTabBarItem` and `NSTabBarDelegate` (0.25.0+) | interactions-and-controls |
| an `NSTabViewController`, or a hand-written container that swaps child view controllers as tabs are selected, makes every document's controller up front and keeps a tab strip and its model in step; UIKit code using `UITabBarController` with `UITab` / `UITabGroup` | `NSTabBarController` with `NSTab` and `NSTabGroup` (0.25.0+) | interactions-and-controls |
| an `NSSlider` subclass or custom `NSSliderCell` drawing a thin progress track; a knob drawn over or hidden by hand; a progress bar animated to grow on mouse down; a SwiftUI `Slider` hosted only for a media time bar; an `NSProgressIndicator` with a click recognizer standing in for a playback scrubber | `NSPlaybackSlider` (0.18.0+) | interactions-and-controls |
| a font shown in a text field beside a Fonts… button calling `orderFrontFontPanel(_:)`; `changeFont(_:)` overrides converting a selection's fonts; family and style pop-ups filled from `availableFontFamilies` with a size stepper | `NSFontTextField` + `convert(_:)` (0.22.0+) | interactions-and-controls |
| an `NSButton` laid over a text field; an `NSTextFieldCell` subclass shrinking its text rect to make room for an image | `NSButtonTextField` (0.22.0+) | interactions-and-controls |
| an `NSTextField` with an `NSStepper` beside it for one number; a `mouseDragged` override or pan recognizer changing a number while dragging over a label; a number formatter that evaluates typed arithmetic | `NSStepperTextField` (0.22.0+) | interactions-and-controls |
| `target = self` / `action = #selector(…)` per control; closure trampolines | `NSAction` (`addAction`, `primaryAction`) | interactions-and-controls |
| a node editor built by hand — node views with port dots in an `NSScrollView`, connections drawn with `CAShapeLayer` or `NSBezierPath`, `mouseDown` / `mouseDragged` overrides for moving nodes, wiring ports and rubber-band selection, a text field per port label; a shader, automation or audio graph editor | `NSNodeGraphView` with an `NSNodeGraphSnapshot`, `NSNodeGraphView.NodeRegistration` and `NSNodeGraphViewDelegate` (0.30.0+) | interactions-and-controls |
| in a node editor: a tracking area and a hand-anchored `NSPopover` per port to show its value, a detachable popover window to keep it open; a timer redrawing marching-ants borders on executing nodes; `draggingEntered` / `performDragOperation` on the editor's document view to drop files or library items onto it; elbow points placed by hand for right-angled wires | `NSNodeGraphView`'s `hoveredPort`, `nodeGraphView(_:viewControllerForInspecting:)` and `showInspector(for:)`; `setState(_:forNodesWithIdentifiers:)`; `dropDelegate`; `connectionStyle = .orthogonal` and `nodeGraphView(_:isDashedConnection:)` (0.31.0+) | interactions-and-controls |
| a treemap drawn by hand — a custom view dividing its bounds by size; a dependency or architecture diagram of nested boxes built from a SwiftUI `Canvas` or `GeometryReader` with `Path` arrows, Graphviz clusters, or a JavaScript library in a web view | `NSDependencyMapView` with an `NSDependencyMapSnapshot`, `contentProvider` and `NSDependencyMapViewDelegate` (0.31.0+) | interactions-and-controls |
| a graph of objects and their references drawn by hand — a custom view laying nodes out in columns with `CAShapeLayer` arrows; a web view running a JavaScript graph library | `NSObjectGridGraph`, the graph view of Xcode's Debug Memory Graph (0.15.0+) | interactions-and-controls |
| an `NSObjectGridGraph` whose scrolling is rewritten by a `scrollWheel` override or an event monitor; zoom commands sent to it from hidden menu items or a `keyDown` override | `NSObjectGridGraph.interactionConfiguration`, `zoomToFit()`, `returnToHomePivot()` (0.16.0+) | interactions-and-controls |
| a graph or dependency tree drawn top to bottom by hand — a rotated graph view, an org chart view | `NSObjectGridGraph` with `layoutOrientation = .vertical` (0.17.0+) | interactions-and-controls |
| an Expand All command for a graph written by hand — walking the model to expand each node in turn; an outline view standing in for a graph to get `expandItem(nil, expandChildren: true)` | `NSObjectGridGraph.expandAll(_:)`, `collapseAll(_:)` (0.17.0+) | interactions-and-controls |
| a second target or a block per control event — a hand-kept target list, a trampoline per `mouseDown` / `mouseUp` override | `NSControl.addAction(_:for:)` and the rest of `UIControl`'s event-handler API (0.7.0+) | interactions-and-controls |
| imperative button styling (`bezelStyle`, `setButtonType`, `bezelColor`, `NSButtonCell` subclasses) | `NSButton.Configuration` | interactions-and-controls |
| `NSDatePicker` in calendar style; hand-built day grids | `NSCalendarView` | interactions-and-controls |
| an `NSColorWell` beside a pop-up of colour names; pop-up items carrying swatch images drawn by hand; a "Default" or "No Color" faked with a sentinel colour; `changeColor(_:)` overrides or colour panel observers guessing whether a change is theirs | `NSColorPickerPopUpButton` (0.22.0+) | interactions-and-controls |
| `sysctlbyname("hw.model")`, IOKit battery or serial-number queries | `NSDevice.current` | interactions-and-controls |
| `event.keyCode == 53`, `kVK_…` constants | `event.key?.keyCode` compared with `NSVirtualKey` | interactions-and-controls |

Each reference file lists, per area, what it replaces with the searches that find it, the
replacement in Swift with the Objective-C selectors, and the adoption steps — what to delete from the
old code once the new API is in.

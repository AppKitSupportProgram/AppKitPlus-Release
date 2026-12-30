# Interactions and Controls

Drag and drop, pasteboard values, scroll paging and snapping, marks in the scroller, infinite canvases, zoom controls, node graphs, dependency maps, deferred menu items, control bars, tab bars, closure actions, two-way value bindings,
button configurations, and a few smaller replacements.

## Drag and drop — `NSDragInteraction`, `NSDropInteraction`, `NSSpringLoadedInteraction`

Interactions attached to a view with `addInteraction(_:)`, driven by a delegate — the UIKit model.

**Replaces**: a view subclass overriding `draggingEntered` / `draggingUpdated` / `draggingExited` /
`prepareForDragOperation` / `performDragOperation` / `concludeDragOperation` together with
`registerForDraggedTypes`; `mouseDragged` starting `beginDraggingSession(with:event:source:)` with an
`NSDraggingSource`; `NSSpringLoadingDestination` methods.

```bash
rg -n -e 'registerForDraggedTypes' -e 'func dragging(Entered|Updated|Exited|Ended)' -e '(prepareFor|perform|conclude)DragOperation' \
      -e 'beginDraggingSession\(with' -e 'NSDraggingSource' -e 'springLoading(Activated|HighlightChanged|Entered|Updated|Exited)'
```

```swift
final class SwatchView: NSView, NSDragInteractionDelegate, NSDropInteractionDelegate {
    func installInteractions() {
        addInteraction(NSDragInteraction(delegate: self))

        let dropInteraction = NSDropInteraction(delegate: self)
        dropInteraction.supportedTypes = [.string, .fileURL]
        addInteraction(dropInteraction)

        addInteraction(NSSpringLoadedInteraction { interaction, context in self.openFolder() })
    }

    func dragInteraction(_ interaction: NSDragInteraction, itemsForBeginning session: any NSDragSession) -> [NSDragItem] {
        [NSDragItem(itemProvider: NSItemProvider(object: colorName as NSString))]
    }

    func dropInteraction(_ interaction: NSDropInteraction, canHandle session: any NSDropSession) -> Bool {
        session.canLoadObjects(ofClass: NSString.self)
    }

    func dropInteraction(_ interaction: NSDropInteraction, sessionDidUpdate session: any NSDropSession) -> NSDropProposal {
        NSDropProposal(operation: .copy)
    }

    func dropInteraction(_ interaction: NSDropInteraction, performDrop session: any NSDropSession) {
        _ = session.loadObjects(ofClass: NSString.self) { objects in self.apply(objects) }
    }
}
```

Set `supportedTypes` before adding the drop interaction. A custom interaction conforms to
`NSViewInteraction` (`view`, `willMove(from:to:)`, `didMove(from:to:)` (0.8.0+); up to 0.7.0
the two methods are `willMove(to:)` and `didMove(to:)`).

Objective-C: `-initWithDelegate:`, `-[NSView addInteraction:]`,
`-dragInteraction:itemsForBeginningSession:`, `-dropInteraction:canHandleSession:`,
`-dropInteraction:sessionDidUpdate:`, `-dropInteraction:performDrop:`,
`-[NSDropSession loadObjectsOfClass:completion:]`, `-[NSSpringLoadedInteraction initWithActivationHandler:]`.

**Adopting**: delete the view's `NSDraggingDestination` / `NSDraggingSource` overrides and its
`registerForDraggedTypes` call once the interactions are in. Table and outline views take the
delegates below instead of interactions; collection views keep their delegate's drag methods.

### AppKit's own drag features (0.24.0+)

What an `NSDraggingSession` or `NSDraggingInfo` did in the overrides being replaced has a place on the
interactions:

| AppKit, in the code being replaced | AppKitPlus |
|---|---|
| `NSDraggingItem.draggingFrame` / `imageComponentsProvider`, `NSTableCellView.draggingImageComponents` | `dragItem.previewProvider = { NSDragPreview(view: cellView) }` — or `NSDragPreview(image:frame:)`, `NSDragPreview(frame:imageComponentsProvider:)` |
| `NSDraggingSession.draggingFormation`, `animatesToStartingPositionsOnCancelOrFail`, `draggingLeaderIndex` | the same properties on the drag session, settable while providing the items |
| `ignoreModifierKeys(for:)` | `session.ignoresModifierKeys = true` |
| `NSDraggingInfo.draggingSourceOperationMask` | `dropSession.draggingSourceOperationMask` |
| `NSDraggingInfo.numberOfValidItemsForDrop` | `proposal.numberOfValidItemsForDrop` |
| `NSDraggingInfo.draggingFormation` while over the view | `dropSession.draggingFormation` |
| `updateDraggingItemsForDrag(_:)` | `dropInteraction(_:previewForHovering:session:)` |
| `animatesToDestination` with frames set in `performDragOperation` | `dropInteraction(_:previewForDropping:session:)`, answered after `performDrop` |
| anything else | `session.draggingSession` / `dropSession.draggingInfo` |

```swift
func dragInteraction(_ interaction: NSDragInteraction, itemsForBeginning session: any NSDragSession) -> [NSDragItem] {
    session.draggingFormation = .list
    return selectedCellViews.map { cellView in
        let item = NSDragItem(itemProvider: NSItemProvider(object: cellView.objectValue as! NSURL))
        item.previewProvider = { NSDragPreview(view: cellView) }
        return item
    }
}

func dropInteraction(_ interaction: NSDropInteraction, sessionDidUpdate session: any NSDropSession) -> NSDropProposal {
    let operation: NSDragOperation = session.draggingSourceOperationMask.contains(.link) ? .link : .copy
    let proposal = NSDropProposal(operation: operation)
    proposal.numberOfValidItemsForDrop = importableCount(session.items)
    return proposal
}

func dropInteraction(_ interaction: NSDropInteraction, previewForDropping item: NSDragItem, session: any NSDropSession) -> NSDragPreview? {
    insertedRowView(for: item).map { NSDragPreview(view: $0) }
}
```

A drop interaction takes a drag when its delegate's `dropInteraction(_:canHandle:)` says so; a drag it
does not take reaches the view's own destination methods, so an interaction for images can sit on a text
view that keeps taking text. Without `canHandle`, the interaction leaves to the view only drags that carry
one of the view's own registered types and none of `supportedTypes`.

The drag session's formation, leader, slide-back, modifier keys, `draggingSession`, the drop session's
mask, formation and `draggingInfo`, the proposal's badge and a drag item's `previewProvider` work the
same in the table, outline and collection view drag and drop delegates. The two preview questions are for
the interactions; a table, outline or collection view lands a drop through its drop coordinator and
shapes its images with preview parameters instead — see
[Drop animations and preview parameters](#drop-animations-and-preview-parameters--drop_torow-nsdragpreviewparameters-next-release).

Objective-C: `-[NSDragPreview initWithView:]`, `-initWithImage:frame:`,
`-initWithFrame:imageComponentsProvider:`, `NSDragItem.previewProvider`,
`-dropInteraction:previewForHoveringItem:session:`, `-dropInteraction:previewForDroppingItem:session:`.
`-dragInteraction:previewForLiftingItem:session:` still works and is soft-deprecated: it can only drag
one image over the whole view.

## Table and outline drag and drop — `dragDelegate`, `dropDelegate` (0.24.0+)

UIKit's `UITableView.dragDelegate` / `dropDelegate` on `NSTableView`, with rows in place of index paths,
and the same pair addressed by item on `NSOutlineView`. Drag and drop no longer goes through the data
source, so a diffable data source stays as it is. AppKit's own behaviour stays: the rows a drag picks
up, the dragging image, the insertion line and row highlight, autoscrolling and spring loading.

**Replaces**: data-source drag methods — `pasteboardWriterForRow` / `pasteboardWriterForItem`,
`draggingSession(_:willBeginAt:…)`, `validateDrop`, `acceptDrop`, `setDropRow(_:dropOperation:)` /
`setDropItem(_:dropChildIndex:)` — and the data-source subclasses written only to hold them.

```bash
rg -n -e 'pasteboardWriterFor(Row|Item)' -e 'validateDrop' -e 'acceptDrop' -e 'setDrop(Row|Item)' \
      -e 'dragDelegate' -e 'dropDelegate'
```

```swift
final class LibraryViewController: NSViewController, NSTableViewDragDelegate, NSTableViewDropDelegate {
    private var dataSource: NSTableViewDiffableDataSource<Section, Song>!

    override func viewDidLoad() {
        super.viewDidLoad()
        dataSource = NSTableViewDiffableDataSource(tableView: tableView) { /* cells */ }
        tableView.dragDelegate = self
        tableView.dropDelegate = self
    }

    func tableView(_ tableView: NSTableView, itemsForBeginning session: any NSDragSession, row: Int) -> [NSDragItem] {
        guard let song = dataSource.itemIdentifier(forRow: row) else { return [] }
        return [NSDragItem(itemProvider: NSItemProvider(object: song.fileURL as NSURL))]
    }

    func tableView(_ tableView: NSTableView, dropSessionDidUpdate session: any NSDropSession,
                   withDestinationRow destinationRow: Int) -> NSTableViewDropProposal {
        NSTableViewDropProposal(operation: .copy, intent: .insertAtDestinationRow)
    }

    func tableView(_ tableView: NSTableView, performDropWith coordinator: any NSTableViewDropCoordinator) {
        let row = coordinator.destinationRow
        _ = coordinator.session.loadObjects(ofClass: NSURL.self) { urls in self.insertSongs(at: urls, before: row) }
    }
}
```

The drag delegate is asked once per dragged row — the clicked row, or the whole selection when the
clicked row is selected — and AppKit drags one item per row, the first one returned. The intent says
where the drop goes: `.insertAtDestinationRow` draws the insertion line, `.insertIntoDestinationRow`
highlights the row, `.automatic` lets the table choose by the pointer's position, `.unspecified`
highlights the whole table. The coordinator's `destinationRow` is the resolved row, and each item's
`sourceRow` tells a drag from this table apart. An outline view's delegates adopt
`NSOutlineViewDragDelegate` / `NSOutlineViewDropDelegate`, take the item under the pointer, and their
coordinator gives `destinationItem` and `destinationChildIndex`.

While either delegate is set, `tableView.dataSource` reads back an AppKitPlus object that forwards to
yours; keep your own reference to the data source. Setting a drop delegate registers the common
dragged types (strings, URLs, file URLs, TIFF, PNG, file promises); register any other with
`registerForDraggedTypes(_:)`. A drag the data source accepts itself stays with it, so
`NSTableViewDiffableReorderableDataSource` and `NSOutlineViewDiffableDataSource` keep reordering while the
drop delegate takes drops from elsewhere; on the drag side their rows carry the delegate's item and the
data source's own types together. While a drag the view began is in flight, `hasActiveDrag` is `true`
and the dragged rows' cells and row views report `dragState == .dragging` in their configuration state.

Objective-C: `dragDelegate`, `dropDelegate`, `dragInteractionEnabled`, `hasActiveDrag`, `hasActiveDrop`,
`-tableView:itemsForBeginningDragSession:row:`, `-tableView:dropSessionDidUpdate:withDestinationRow:`,
`-tableView:performDropWithCoordinator:`, `-outlineView:itemsForBeginningDragSession:item:`,
`-outlineView:dropSessionDidUpdate:withDestinationItem:`, `-outlineView:performDropWithCoordinator:`,
`-[NSTableViewDropProposal initWithDropOperation:intent:]`.

**Adopting**: move the data-source drag methods into the two delegates, then delete them and any
data-source subclass that existed only for them; delete the `registerForDraggedTypes` call for the
common types.

### Drop animations and preview parameters — `drop(_:toRow:)`, `NSDragPreviewParameters` (0.24.0+)

UIKit's drop coordinator animations and preview parameters, on the table, outline and collection view
delegates: a dropped item's image lands in the row it was inserted as, in part of an existing row, or
anywhere in the window, and a row is dragged and dropped as the part of it you choose.

**Replaces**: `enumerateDraggingItems(options:for:classes:searchOptions:using:)` in
`draggingSession(_:willBeginAt:forRowIndexes:)` / `…forItems:` / `…forItemsAt:` to restyle the dragging
images; `animatesToDestination` with frames and image components written in `acceptDrop`; in UIKit code,
`coordinator.drop(_:toRowAt:)`, `drop(_:intoRowAt:rect:)`, `drop(_:to:)` and
`dragPreviewParametersForRowAt` / `dropPreviewParametersForRowAt`.

```swift
func tableView(_ tableView: NSTableView, performDropWith coordinator: any NSTableViewDropCoordinator) {
    let row = coordinator.destinationRow == -1 ? tableView.numberOfRows : coordinator.destinationRow
    for (offset, dropItem) in coordinator.items.enumerated() {
        names.insert(dropItem.dragItem.localObject as? String ?? "Untitled", at: row + offset)
        tableView.insertRows(at: IndexSet(integer: row + offset), withAnimation: .effectFade)
        coordinator.drop(dropItem.dragItem, toRow: row + offset)
            .addCompletion { _ in tableView.scrollRowToVisible(row + offset) }
    }
}

// The rows are dragged, and land, as rounded cards.
func tableView(_ tableView: NSTableView, dragPreviewParametersForRow row: Int) -> NSDragPreviewParameters? {
    cardParameters(for: tableView.rect(ofRow: row).size)
}

func tableView(_ tableView: NSTableView, dropPreviewParametersForRow row: Int) -> NSDragPreviewParameters? {
    cardParameters(for: tableView.rect(ofRow: row).size)
}

func cardParameters(for rowSize: NSSize) -> NSDragPreviewParameters {
    let parameters = NSDragPreviewParameters()
    parameters.visiblePath = NSBezierPath(roundedRect: NSRect(origin: .zero, size: rowSize).insetBy(dx: 6, dy: 2),
                                          xRadius: 8, yRadius: 8)
    parameters.backgroundColor = .controlBackgroundColor
    return parameters
}
```

Call the coordinator's methods before `performDropWith` returns, after inserting the rows: AppKit reads
where each image goes as the drop delegate returns, and runs its 0.3-second ease-out drop animation.
`drop(_:toRow:)` turns the image into the row as it lands; `drop(_:intoRow:rect:)` scales it into a
rect of the row's `NSTableRowView` — a folder row's icon; `drop(_:to:)` lands it in
`NSDragPreviewTarget(container:frame:)` anywhere in the window, and the drop item's `previewSize` gives
the frame the image's aspect ratio. Each returns an `NSDragAnimating`: `addAnimations(_:)` runs your
changes alongside the drop animation, `addCompletion(_:)` runs when it ends. An item with no request
disappears where it was dropped. A drop the drop delegate performs ends 0.3 seconds after it returns, so
a drag delegate's `dragSessionDidEnd` comes that much later. The images move and scale; they do not
rotate.

Preview parameters are in the coordinate system of the row's `NSTableRowView` (a collection view item's
`view`): `visiblePath` is the part that shows — the drag or landing image is the size of its bounds —
and `backgroundColor`, clear by default, fills behind it. `NSDragPreviewParameters(textLineRects:)` outlines
lines of text the way UIKit does, and `NSDragPreview(view:parameters:)` makes the same kind of preview for
a drag interaction. A drag item's own `previewProvider` wins over the drag delegate's parameters for its row.

An outline view's coordinator has `drop(_:toItem:)` and `drop(_:intoItem:rect:)`, and its delegates
`outlineView(_:dragPreviewParametersForItem:)` / `outlineView(_:dropPreviewParametersForItem:)`.

Objective-C: `-dropItem:toRow:`, `-dropItem:intoRow:rect:`, `-dropItem:toTarget:`, `-dropItem:toItem:`,
`-dropItem:intoItem:rect:`, `previewSize`, `-tableView:dragPreviewParametersForRow:`,
`-tableView:dropPreviewParametersForRow:`, `-outlineView:dragPreviewParametersForItem:`,
`-outlineView:dropPreviewParametersForItem:`, `NSDragPreviewParameters`, `-[NSDragPreviewParameters
initWithTextLineRects:]`, `-[NSDragPreview initWithView:parameters:]`,
`-[NSDragPreviewTarget initWithContainer:frame:]`, `-[NSDragAnimating addAnimations:]`,
`-addCompletion:`.

**Adopting**: move the `enumerateDraggingItems` restyling into the two preview parameter methods or a
`previewProvider`, and the `acceptDrop` frames into the coordinator's methods; delete the
`animatesToDestination` assignment.

### Drop placeholders — `drop(_:to:)` with a placeholder (0.24.0+)

UIKit's drop placeholders on the table, outline and collection view drop delegates: when a dropped item's
data arrives after `performDropWith` returns — a file promise, a download, a slow item provider — a
placeholder row or item shows at the drop location at once, without touching your data source, and is
replaced by the real row once the data is in.

**Replaces**: inserting a dummy row into the model while the data loads and removing it again, or inserting
nothing until the load finishes; in UIKit code, `coordinator.drop(_:to: UITableViewDropPlaceholder)` and
`UICollectionViewDropPlaceholder`.

```swift
func tableView(_ tableView: NSTableView, performDropWith coordinator: any NSTableViewDropCoordinator) {
    let row = coordinator.destinationRow == -1 ? documents.count : coordinator.destinationRow
    for dropItem in coordinator.items {
        let placeholder = NSTableViewDropPlaceholder(insertionRow: row, reuseIdentifier: .loadingCell, rowHeight: 0)
        placeholder.cellUpdateHandler = { cellView in
            guard let cellView = cellView as? NSTableCellView else { return }
            var content = cellView.defaultContentConfiguration()
            content.text = "Loading…"
            cellView.contentConfiguration = content
        }
        let context = coordinator.drop(dropItem.dragItem, to: placeholder)
        _ = dropItem.dragItem.itemProvider.loadDataRepresentation(for: .fileURL) { data, _ in
            DispatchQueue.main.async {
                guard let document = data.flatMap(Document.init(fileURLData:)) else {
                    context.deletePlaceholder()
                    return
                }
                context.commitInsertion { insertionRow in
                    self.documents.insert(document, at: insertionRow)
                }
            }
        }
    }
}
```

Inside `commitInsertion` insert one element into your model at `insertionRow`; the table view inserts the
row itself. Inserting it yourself there — `insertRows(at:withAnimation:)`, or applying a diffable data
source's snapshot that has the new item at that row — works too. `deletePlaceholder()` removes it, and both
return `false` once the placeholder is gone. `setNeedsCellUpdate()` runs the handler again, to show
progress. The context is an `NSDragAnimating`: the dropped image lands in the placeholder's cell view, or in
the part `previewParametersProvider` leaves visible.

While placeholders show, the table view's own rows — `numberOfRows`, `row(for:)`, `selectedRowIndexes`,
`clickedRow` — count them; the rows you pass to `insertRows`, `removeRows`, `moveRow` and `reloadData(forRowIndexes:)`,
and the rows your data source and delegate are asked about, are your data source's. Convert with
`tableView.dataSourceRow(forPresentationRow:)` (`-1` for a placeholder) and
`presentationRow(forDataSourceRow:)`; `hasUncommittedUpdates` says whether any placeholder shows. Your
updates, a diffable data source's snapshots and `reloadData` keep each placeholder where it was. While a
drop delegate is set, `tableView.delegate` reads back an AppKitPlus object as well; keep your own
reference. The placeholder's cell view comes from `makeView(withIdentifier:owner:)` — an empty
`NSTableCellView` with the identifier when nothing is registered — in `tableColumn`, the first by default.

An outline view's placeholder is `NSOutlineViewDropPlaceholder(insertionChildIndex:ofItem:reuseIdentifier:rowHeight:)`,
a child of `ofItem` (nil for the root) in the outline column; the placeholder object is its row's item, so
`item(atRow:)` returns it. Its commit block gets a child index, and
`presentationChildIndex(forDataSourceChildIndex:ofItem:)` / `dataSourceChildIndex(forPresentationChildIndex:ofItem:)`
convert. A collection view's is `NSCollectionViewDropPlaceholder(insertionIndexPath:reuseIdentifier:)` —
register the identifier first — with `presentationIndexPath(forDataSourceIndexPath:)` and
`dataSourceIndexPath(forPresentationIndexPath:)`, and batch updates keep working around it.

Objective-C: `-dropItem:toPlaceholder:`, `NSTableViewDropPlaceholder`, `NSOutlineViewDropPlaceholder`,
`NSCollectionViewDropPlaceholder`, `-commitInsertionWithDataSourceUpdates:`, `-deletePlaceholder`,
`-setNeedsCellUpdate`, `hasUncommittedUpdates`, `-presentationRowForDataSourceRow:`,
`-dataSourceRowForPresentationRow:`, `-presentationChildIndexForDataSourceChildIndex:ofItem:`,
`-presentationIndexPathForDataSourceIndexPath:`.

**Adopting**: delete the dummy model entries and their cleanup; insert a placeholder per dropped item and
commit it when the item's data has loaded.

## Collection view drag and drop — `dragDelegate`, `dropDelegate` (0.24.0+)

UIKit's `UICollectionView.dragDelegate` / `dropDelegate` on `NSCollectionView`, index paths and all, with
the same shape as the table and outline delegates. Drag and drop no longer has to live in the collection
view's delegate beside selection and the flow layout's sizes. AppKit's own behaviour stays: the items a
drag picks up, the dragging image, the item highlight and the gap indicator, and autoscrolling.

**Replaces**: `NSCollectionViewDelegate` drag methods — `collectionView(_:pasteboardWriterForItemAt:)`,
`collectionView(_:draggingSession:willBeginAt:forItemsAt:)`, `collectionView(_:validateDrop:proposedIndexPath:dropOperation:)`,
`collectionView(_:acceptDrop:indexPath:dropOperation:)` — when they exist only to drag items out or take drops in.

```bash
rg -n -e 'pasteboardWriterForItemAt' -e 'validateDrop' -e 'acceptDrop' -e 'proposedIndexPath' \
      -e 'dragDelegate' -e 'dropDelegate'
```

```swift
final class PhotosViewController: NSViewController, NSCollectionViewDragDelegate, NSCollectionViewDropDelegate {
    private var dataSource: NSCollectionViewDiffableDataSource<Section, Photo>!

    override func viewDidLoad() {
        super.viewDidLoad()
        dataSource = NSCollectionViewDiffableDataSource(collectionView: collectionView) { /* items */ }
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
    }

    func collectionView(_ collectionView: NSCollectionView, itemsForBeginning session: any NSDragSession,
                        at indexPath: IndexPath) -> [NSDragItem] {
        guard let photo = dataSource.itemIdentifier(for: indexPath) else { return [] }
        return [NSDragItem(itemProvider: NSItemProvider(object: photo.fileURL as NSURL))]
    }

    func collectionView(_ collectionView: NSCollectionView, dropSessionDidUpdate session: any NSDropSession,
                        withDestinationIndexPath destinationIndexPath: IndexPath?) -> NSCollectionViewDropProposal {
        NSCollectionViewDropProposal(operation: .copy, intent: .insertAtDestinationIndexPath)
    }

    func collectionView(_ collectionView: NSCollectionView, performDropWith coordinator: any NSCollectionViewDropCoordinator) {
        guard let indexPath = coordinator.destinationIndexPath else { return }
        _ = coordinator.session.loadObjects(ofClass: NSURL.self) { urls in self.insertPhotos(at: urls, before: indexPath) }
    }
}
```

The drag delegate is asked once per dragged item — the clicked item, or the whole selection when the
clicked item is selected — and AppKit drags one item per index path, the first one returned. The
destination index path is the item under the pointer, or where AppKit would insert between items. The
intent says where the drop goes: `.insertAtDestinationIndexPath` shows the gap indicator,
`.insertIntoDestinationIndexPath` highlights the item, `.automatic` keeps AppKit's own choice (into an
item, between items in a gap), `.unspecified` shows nothing and still performs the drop. Over an item,
`.insertAtDestinationIndexPath` takes the gap on the nearer side of it. The coordinator's
`destinationIndexPath` is the resolved index path — `nil` for `.unspecified` — and each item's
`sourceIndexPath` tells a drag from this collection view apart. Over a section header or footer AppKit
proposes no drop, and the drop delegate is not asked; a move AppKit sees as leaving the items where they
are is not performed.

While either delegate is set, `collectionView.delegate` reads back an AppKitPlus object that forwards to
yours; keep your own reference to the delegate. Setting a drop delegate registers the common dragged
types (strings, URLs, file URLs, TIFF, PNG, file promises); register any other with
`registerForDraggedTypes(_:)`. A drag the collection view's own delegate accepts in its
`validateDrop` stays with it. A drag the drag delegate provides may be copied into other applications
unless `dragSessionIsRestrictedToDraggingApplication` answers `true`. While a drag the view began is in
flight, `hasActiveDrag` is `true` and the dragged items report `dragState == .dragging`; AppKit hides
those items until the drag ends, so a `.dragging` appearance does not show in a collection view.

Objective-C: `dragDelegate`, `dropDelegate`, `dragInteractionEnabled`, `hasActiveDrag`, `hasActiveDrop`,
`-collectionView:itemsForBeginningDragSession:atIndexPath:`,
`-collectionView:dropSessionDidUpdate:withDestinationIndexPath:`, `-collectionView:performDropWithCoordinator:`,
`-[NSCollectionViewDropProposal initWithDropOperation:intent:]`.

A collection view lands drops the same way as a table view
([Drop animations and preview parameters](#drop-animations-and-preview-parameters--drop_torow-nsdragpreviewparameters-next-release)),
in index paths (0.24.0+): `coordinator.drop(_:toItemAt:)`, `drop(_:intoItemAt:rect:)` with the rect in
the item's `view`, `drop(_:to:)`, the drop item's `previewSize`, and
`collectionView(_:dragPreviewParametersForItemAt:)` / `collectionView(_:dropPreviewParametersForItemAt:)` in
the item view's coordinate system. Apply the snapshot that inserts an item before `drop(_:toItemAt:)`.
Objective-C: `-dropItem:toItemAtIndexPath:`, `-dropItem:intoItemAtIndexPath:rect:`, `-dropItem:toTarget:`,
`-collectionView:dragPreviewParametersForItemAtIndexPath:`, `-collectionView:dropPreviewParametersForItemAtIndexPath:`.

**Adopting**: move the delegate's drag and drop methods into the two new delegates, then delete them;
delete the `registerForDraggedTypes` call for the common types and the
`setDraggingSourceOperationMask(_:forLocal: false)` call that let items leave the app.

## Browser drag and drop — `dragDelegate`, `dropDelegate` (0.24.0+)

The same delegates on `NSBrowser`, shaped like the outline view's: a drag is asked for by item, and a drop
is proposed against the item under the pointer and its column. The browser keeps `NSBrowserDiffableDataSource`
or any delegate of yours, and AppKit's own behaviour stays: which rows a drag picks up, the insertion line,
the row highlight and the column outline, opening a folder the pointer rests on, and scrolling sideways.
The drop delegate works from macOS 14, the drag delegate from macOS 27; both need an item-based browser.

**Replaces**: `NSBrowserDelegate` drag methods — `browser(_:pasteboardWriterForRow:column:)`,
`browser(_:writeRowsWith:inColumn:to:)`, `browser(_:validateDrop:proposedRow:column:dropOperation:)`,
`browser(_:acceptDrop:atRow:column:dropOperation:)` — when they exist only to drag rows out or take drops in.

```bash
rg -n -e 'pasteboardWriterForRow' -e 'writeRowsWith' -e 'validateDrop' -e 'acceptDrop' -e 'proposedRow' \
      -e 'dragDelegate' -e 'dropDelegate'
```

```swift
final class FoldersViewController: NSViewController, NSBrowserDragDelegate, NSBrowserDropDelegate {
    private var dataSource: NSBrowserDiffableDataSource<Folder>!

    override func viewDidLoad() {
        super.viewDidLoad()
        dataSource = NSBrowserDiffableDataSource(browser: browser) { /* row views */ }
        browser.dropDelegate = self
        if #available(macOS 27, *) {
            browser.dragDelegate = self
        }
    }

    func browser(_ browser: NSBrowser, itemsForBeginning session: any NSDragSession, item: Any) -> [NSDragItem] {
        guard let folder = item as? Folder else { return [] }
        return [NSDragItem(itemProvider: NSItemProvider(object: folder.url as NSURL))]
    }

    func browser(_ browser: NSBrowser, dropSessionDidUpdate session: any NSDropSession,
                 withDestinationItem destinationItem: Any?, inColumn column: Int) -> NSBrowserDropProposal {
        NSBrowserDropProposal(operation: .copy, intent: .insertIntoDestinationItem)
    }

    func browser(_ browser: NSBrowser, performDropWith coordinator: any NSBrowserDropCoordinator) {
        let parent = coordinator.destinationItem as? Folder
        _ = coordinator.session.loadObjects(ofClass: NSURL.self) { urls in self.add(urls, to: parent) }
    }
}
```

`destinationItem` is the item in the row under the pointer — `nil` below a column's last row — and `column`
is the column under the pointer, `-1` outside the columns. The intent says where the drop goes:
`.insertIntoDestinationItem` highlights the row, or outlines the whole column below its last row and drops
into the item that column shows the children of; `.insertAtDestinationChildIndex` draws an insertion line
before or after the row; `.automatic` keeps AppKit's own choice; `.unspecified` outlines the whole browser.
Outside the columns every intent is unspecified. The coordinator's `destinationItem` is the parent the new
children go into, or the item dropped into; `destinationChildIndex` is the insertion index, `-1`
otherwise; `destinationColumn` is the column, `-1` for unspecified; each item's `sourceItem` tells a drag
from this browser apart. Reload the changed column, or apply a new snapshot, in `performDropWith`.

While either delegate is set, `browser.delegate` reads back an AppKitPlus object that forwards to yours;
keep your own reference to it. Setting the first delegate on a browser that already shows columns reloads
them, keeping the selection: set the delegates before the browser first appears. A drag the browser's own
delegate accepts in its `validateDrop` stays with it. A browser drag does not use a drag item's
`previewProvider`, and has no drop animations or placeholders.

Objective-C: `dragDelegate`, `dropDelegate`, `dragInteractionEnabled`, `hasActiveDrag`, `hasActiveDrop`,
`-browser:itemsForBeginningDragSession:item:`, `-browser:dropSessionDidUpdate:withDestinationItem:inColumn:`,
`-browser:performDropWithCoordinator:`, `-[NSBrowserDropProposal initWithDropOperation:intent:]`.

**Adopting**: move the delegate's drag and drop methods into the two new delegates, then delete them;
delete the `registerForDraggedTypes` call for the common types.

## Pasteboard values — `NSPasteboard.string`, `url`, `image`, `color` (0.7.0+)

`UIPasteboard`'s convenience properties, on `NSPasteboard`.

**Replaces**: `string(forType: .string)`, `readObjects(forClasses: [NSURL.self], options: nil)?.first`,
`NSImage(pasteboard:)`, `NSColor(from:)`; `clearContents()` followed by `writeObjects(_:)` or
`setString(_:forType:)` to put one value on the pasteboard; `availableType(from:)` /
`canReadObject(forClasses:options:)` checks that decide whether Paste is enabled; an app's own
`UIPasteboard`-style `extension NSPasteboard`.

```bash
rg -n -e 'string\(forType: *\.string\)' -e 'readObjects\(forClasses:' -e 'NSImage\(pasteboard:' -e 'NSColor\(from:' \
      -e 'canReadObject\(forClasses:' -e 'availableType\(from:' -e 'extension NSPasteboard'
```

```swift
@IBAction func paste(_ sender: Any?) {
    let pasteboard = NSPasteboard.general
    if let url = pasteboard.url {
        insertLink(to: url)
    } else if let text = pasteboard.string {
        insertText(text)
    }
}

func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    guard menuItem.action == #selector(paste(_:)) else { return true }
    return NSPasteboard.general.hasURLs || NSPasteboard.general.hasStrings
}

NSPasteboard.general.string = selectedText            // replaces the contents with one item
NSPasteboard.general.images = selection.map(\.image)  // one item per image
```

`string`, `url`, `image` and `color` are the first item's value; `strings`, `urls`, `images` and `colors`
collect every item's, skipping items without one. `hasStrings`, `hasURLs`, `hasImages` and `hasColors`
answer from the item types without reading any data. Setting a property replaces the pasteboard's
contents, and setting `nil` clears it. Objective-C: `string`, `strings`, `URL`, `URLs`, `image`, `images`,
`color`, `colors` with their setters, and `hasStrings`, `hasURLs`, `hasImages`, `hasColors`.

**Adopting**: delete any `NSPasteboard` extension or category of the app's own that declares these
names. Enable Paste commands from the `has…` properties rather than by reading the values.

## Scroll paging arrows — `NSScrollPagingInteraction`

The previous / next arrows that appear over a horizontal shelf on hover, as in the App Store and
Music.

**Replaces**: chevron `NSButton`s layered over an `NSScrollView`, a tracking area fading them in, and
click handlers scrolling with `contentView.animator().setBoundsOrigin` + `reflectScrolledClipView`.

```bash
rg -n -e 'chevron\.(left|right)' -e 'setBoundsOrigin' -e 'reflectScrolledClipView'
```

```swift
let pagingInteraction = NSScrollPagingInteraction()
pagingInteraction.arrowVisibility = .automatic
pagingInteraction.delegate = self                 // optional: adjust the landing origin
scrollView.addInteraction(pagingInteraction)
```

Also: `boundaryBehavior`, `orientation`, `arrowInsets`, `canPage(in:)`, `page(in:animated:)`; delegate
`scrollPagingInteraction(_:adjustedScrollOriginFor:direction:)` and `visualCenterOffset(for:)`.

**Adopting**: delete the overlay buttons, their tracking area and the scroll code.

## Scroll snapping — `NSScrollBehavior`, `NSScrollBehaviorInteraction`

Where momentum scrolling comes to rest on one axis: by page, or at named detents.

**Replaces**: `scrollWheel(with:)` overrides reading `momentumPhase` to snap;
`didEndLiveScrollNotification` observers animating to the nearest page; hand-written snapping math.

```bash
rg -n -e 'momentumPhase' -e 'didEndLiveScrollNotification' -e 'targetContentOffset\(forProposedContentOffset'
```

```swift
let pagingBehavior = NSScrollBehavior.pagingBehavior(
    with: .horizontal, pagingOrigin: 0, pageOffset: scrollView.contentView.bounds.width,
    decelerationRate: .fast, allowsFlickAcrossMultiplePages: false)
scrollView.addInteraction(NSScrollBehaviorInteraction(behavior: pagingBehavior))

let detentsBehavior = NSScrollBehavior.detentsBehavior(with: .vertical, detents: [
    NSScrollDetent(identifier: "top", offset: 0, availableForScrollingGesture: true),
    NSScrollDetent(identifier: "middle", offset: 300, availableForScrollingGesture: true),
], intrinsicContentOffset: 0)

// Without the interaction, e.g. inside a collection-view layout:
let landingOffset = detentsBehavior.adjustedTargetContentOffset(
    forProposedTargetContentOffset: proposedOffset, velocity: velocity,
    currentContentOffset: currentOffset, decelerationRate: nil)
```

Objective-C: `+pagingBehaviorWithOrientation:pagingOrigin:pageOffset:decelerationRate:allowsFlickAcrossMultiplePages:`,
`+detentsBehaviorWithOrientation:detents:intrinsicContentOffset:`, `+normalBehaviorWithOrientation:`,
`-[NSScrollBehaviorInteraction initWithBehavior:]`.

**Adopting**: delete the snapping code and its observers.

## Nested scroll views — `NSScrollView.forwardsScrollEventsAtEdges` (0.22.0+)

A scroll view inside another one hands on the scroll events it can no longer use — scrolling down over a
row that scrolls sideways, or on past the end of a nested text view — so the enclosing scroll view scrolls
instead.

**Replaces**: `scrollWheel(with:)` overrides that compare the deltas with the content's edges and call
`nextResponder?.scrollWheel(with:)` or `enclosingScrollView?.scrollWheel(with:)`; outer scroll-view
subclasses overriding `wantsForwardedScrollEvents(for:)`; key-value coding on the private
`autoforwardsScrollWheelEvents` key.

```bash
rg -n -e 'nextResponder\??\.scrollWheel' -e 'nextResponder scrollWheel' -e 'enclosingScrollView\??\.scrollWheel' \
   -e 'wantsForwardedScrollEvents' -e 'autoforwardsScrollWheelEvents'
```

```swift
cardRowScrollView.forwardsScrollEventsAtEdges = true   // on the nested scroll view, not the page
```

Objective-C: `forwardsScrollEventsAtEdges`.

**Adopting**: set it on the nested scroll view and delete the override with its edge checks.

## Marks in the scroller — `NSMarkedScroller` (0.31.0+)

The scroller of Xcode's source editor: a vertical scroller with coloured marks in its track, showing where
in the document the errors, warnings and changes are. The mark nearest the pointer grows and the others
dim; clicking one hands its tag to the delegate instead of paging. The marks of an overlay scroller come,
go and widen with its knob, and the knob is the system's own, glass included.

**Replaces**: an `NSScroller` subclass drawing lines in `drawKnobSlot(in:highlight:)` or
`draw(_:)`; a strip view laid beside or over the vertical scroller to show problems, search matches or
changed lines; a `mouseDown(with:)` override comparing the click with positions it drew.

```bash
rg -n -e ': NSScroller\b' -e 'drawKnobSlot' -e 'isCompatibleWithOverlayScrollers' -e 'rect\(for: \.knobSlot\)' -e 'rectForPart:'
```

```swift
let scroller = NSMarkedScroller()
scroller.delegate = self
scrollView.verticalScroller = scroller
scrollView.hasVerticalScroller = true

// A location is a fraction of the document's height, 0 at the top. Issues and changes are refreshed apart.
scroller.removeNormalMarks()
for issue in issues {
    scroller.addMark(atLocation: issue.fractionOfDocument, tag: issue.lineNumber, type: .error)
}
scroller.removeDiffMarks()
for change in changes {
    scroller.addMark(atLocation: change.fractionOfDocument, tag: change.lineNumber, type: .diff)
}

func markedScroller(_ scroller: NSMarkedScroller, didClickMarkWithTag tag: Int) {
    scrollToLine(tag)
}
```

The types, from the one drawn at the bottom to the one drawn on top: `.accent`, `.diff`, `.diffConflict`,
`.analyzer`, `.warning`, `.runtimeIssue`, `.error`, `.highlight`. Each has a default colour;
`setColor(_:for:)` changes it and `nil` brings it back. Objective-C: `addMarkAtLocation:tag:type:`,
`addMarkAtLocation:type:`, `removeNormalMarks`, `removeDiffMarks`, `setColor:forMarkType:`,
`-[NSMarkedScrollerDelegate markedScroller:didClickMarkWithTag:]`.

**Adopting**: give the scroll view an `NSMarkedScroller`, delete the drawing and the hit testing, and add
the marks again wherever the document's length changes. A subclass overrides
`isCompatibleWithOverlayScrollers` to return `true`, as any `NSScroller` subclass does.

## Infinite canvases — `NSCanvasClipView`, `NSCanvasNavigationInteraction` (0.30.0+)

A design tool's canvas. `NSCanvasClipView` keeps the scroll view away from the edges of its document — near an edge it
moves the visible area back to the middle of the document without anything moving on screen — and centres a document
smaller than what it shows. `NSCanvasNavigationInteraction` adds the canvas gestures to any scroll view: hold Space and
drag, or drag with the middle button, to pan; hold Z and click to zoom in a step, Option-click to zoom out, or drag out
a rectangle to zoom to it; scroll with Command held to zoom around the pointer. Each works without the other: a node
editor that only wants a centred document turns `scrollsInfinitely` off, and the interaction works whatever the clip
view.

**Replaces**: a document view sized "big enough" (100 000 points square) so that scrolling rarely runs out; an
`NSClipView` subclass that shifts the document's bounds origin back to the middle near an edge, or centres a small
document in `constrainBoundsRect(_:)`; `keyDown(with:)` / `keyUp(with:)` overrides or a local event monitor watching
Space or Z; `mouseDown` / `mouseDragged` / `otherMouseDragged` overrides or a pan gesture recognizer moving the clip view
by `deltaX / magnification`; `NSCursor.openHand.push()`, `disableCursorRects()`; a `scrollWheel(with:)` override calling
`setMagnification(_:centeredAt:)` while Command is held.

```bash
rg -n -e 'constrainBoundsRect' -e ':\s*NSClipView\b' -e 'NSCursor\.(openHand|closedHand)' -e 'disableCursorRects' \
      -e 'setMagnification\(|magnify\(toFit' -e 'otherMouseDragged' -e 'addLocalMonitorForEvents'
```

```swift
let scrollView = NSScrollView(frame: frame)
scrollView.allowsMagnification = true
scrollView.minMagnification = 0.25
scrollView.maxMagnification = 8
scrollView.contentView = NSCanvasClipView(frame: scrollView.contentView.frame)   // before the document view
let documentSize = NSCanvasClipView.minimumDocumentSize(
    forInfiniteScrollingWithMinimumMagnification: scrollView.minMagnification)
scrollView.documentView = CanvasView(frame: NSRect(origin: .zero, size: documentSize))

let navigation = NSCanvasNavigationInteraction()
scrollView.addInteraction(navigation)

// View menu items: the interaction is not in the responder chain, so it is their target.
zoomInMenuItem.target = navigation
zoomInMenuItem.action = #selector(NSCanvasNavigationInteraction.zoomIn(_:))
```

The document size covers the largest attached screen at the smallest magnification; the clip view never resizes the
document view itself. To save and restore a scroll position, read the document view's `visibleRect` (or the scroll
view's `documentVisibleRect`) and call `documentView.scroll(_:)` — the clip view's own bounds origin changes each time
the canvas recentres, the document's coordinates do not.

Also: `scrollsInfinitely` and `centersDocumentView` on the clip view (both default to `true`); `enabledInputs`
(`.spaceDrag`, `.middleButtonDrag`, `.zoomKey`, `.commandScrollZoom`, all on by default, and `.primaryButtonDrag`, off by
default, which pans with a plain drag (0.34.0+)), `activeInput` (key-value observable), `canZoomIn` / `canZoomOut` and
`zoomOut(_:)` / `zoomToActualSize(_:)` / `zoomToFit(_:)` (0.34.0+) on the interaction, which validates
menu items targeting it. Objective-C: `+[NSCanvasClipView minimumDocumentSizeForInfiniteScrollingWithMinimumMagnification:]`,
`NSCanvasNavigationInputSpaceDrag` and the other `NSCanvasNavigationInput…` values, `zoomIn:`, `zoomOut:`,
`zoomToActualSize:`.

**Adopting**: set the canvas clip view before the document view and size the document with the class method; delete
the edge-shifting and centring code, the key and mouse overrides or monitors with their cursor pushes, and the
Command-scroll override. Turn an input off with `enabledInputs` instead of keeping an override that fights it.

## Zoom controls over a scroll view — `NSCanvasControlsInteraction` (0.34.0+)

A floating capsule over the bottom of a scroll view: zoom out, the magnification as a percentage, which goes back to 100 %
when clicked, zoom in and zoom to fit. With it come the gestures of `NSCanvasNavigationInteraction` and panning by dragging
the canvas with the primary button; clicks still reach the content, and controls, editable text and views that handle
drags themselves keep theirs. Glass on macOS 26 and later, a translucent material before.

**Replaces**: a hand-built bar of zoom buttons placed in `viewDidLayout`, or beside the scroll view so that scrolling over
it does nothing; key-value observing of `magnification` and `minMagnification` to refresh it; `additionalSafeAreaInsets`
set by hand to keep the content clear of it; a `hitTest(_:)` override that lets clicks beside the capsule through; a
`mouseDown` / `mouseDragged` pair or pan gesture recognizer that drags the canvas.

```bash
rg -n -e 'Zoom(Controls|Bar|HUD)' -e '\\\.(min)?[mM]agnification' -e 'plus\.magnifyingglass|minus\.magnifyingglass' \
      -e 'additionalSafeAreaInsets\.bottom' -e 'NSPanGestureRecognizer'
```

```swift
scrollView.allowsMagnification = true
scrollView.minMagnification = 0.25
scrollView.maxMagnification = 4

let controls = NSCanvasControlsInteraction()
scrollView.addInteraction(controls)

controls.areControlsHidden = document.isEmpty          // the room for them stays
zoomToFitMenuItem.target = controls.navigationInteraction
zoomToFitMenuItem.action = #selector(NSCanvasNavigationInteraction.zoomToFit(_:))
```

An `NSCanvasNavigationInteraction` already on the scroll view — `NSControlFlowGraphView.scrollableControlFlowGraphView()`
adds one, and an `NSNodeGraphView`'s is `navigationInteraction`, whose `view` is the graph's scroll view — is used rather
than a second one. Zoom to fit sends a document view's own `zoomToFit(_:)` when it has one, and otherwise shows the whole
document view, at its actual size at most.

Also: `pansWithPrimaryButton` and `adjustsSafeArea` (both default to `true`). For a document view that overrides
`mouseDragged(with:)` but wants some drags to pan, set `controls.navigationInteraction?.delegate` and implement
`canvasNavigationInteraction(_:shouldBeginPrimaryButtonDragWith:in:)`. Objective-C: `controlsHidden`,
`NSCanvasNavigationInputPrimaryButtonDrag`, `canvasNavigationInteraction:shouldBeginPrimaryButtonDragWithEvent:inView:`.

**Adopting**: add the interaction to the scroll view and delete the bar, its layout, its observations and the insets made
for it. Add to the scroll view's `additionalSafeAreaInsets` rather than assigning it while the controls are there: the
bottom inset holds their 60 points.

## Control flow graphs — `NSControlFlowGraphView` (0.30.0+)

A disassembler's control flow graph, drawn the way Hopper Disassembler draws one: a function's basic blocks as rounded
boxes of text, laid out top to bottom in ranks from the entry block, joined by straight-segment arrows — green for the
taken branch of a conditional, red for the other, blue for everything else, grey dashes for an exception edge — with the
back edge of a loop leaving the top of its block and entering the bottom of the loop's head. A data source gives the
blocks and their successors by index, the way a table view's data source gives its rows; the view lays the graph out
itself (a layered layout in the manner of Graphviz's `dot`), on the main thread or in the background, so there is no
graph library to link. Edges can carry labels, and a run of a block's text carrying `NSLinkAttributeName` is a link the
user clicks to follow.

**Replaces**: a WebView or image rendering Graphviz output; a Graphviz, OGDF or ELK dependency driven from the app to
place nodes; an `NSView` that places block views by hand and draws its own arrows; hand-written rubber-band selection,
arrow-key navigation between boxes, zoom-dependent level-of-detail drawing, and the hit testing that turns a click
on a block's text into a jump to the symbol under it; and (0.31.0+) token highlighting done by recolouring the
text and reloading, names shortened to keep blocks narrow, a fixed minimum magnification, and hit testing on edges.

```bash
rg -n -e 'gvLayout|agopen|graphviz|\bdot\b.*-T(svg|png|json)' -e 'ELK|OGDF' -e 'basic ?block' -e 'controlFlowGraph|CFG'
```

```swift
let scrollView = NSControlFlowGraphView.scrollableControlFlowGraphView()
let graphView = scrollView.documentView as! NSControlFlowGraphView
graphView.dataSource = self
graphView.delegate = self
graphView.reloadData()

// NSControlFlowGraphViewDataSource
func numberOfBlocks(in controlFlowGraphView: NSControlFlowGraphView) -> Int { function.blocks.count }

func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, contentsOfBlockAt blockIndex: Int) -> NSAttributedString {
    function.blocks[blockIndex].disassembly   // ranges without a font or colour take the view's font and text colour
}

func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, numberOfSuccessorsOfBlockAt blockIndex: Int) -> Int {
    function.blocks[blockIndex].successors.count
}

func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, successor successorIndex: Int, ofBlockAt blockIndex: Int) -> Int {
    function.blocks[blockIndex].successors[successorIndex]   // for a conditional branch: the target first, the fall-through second
}
```

Block 0 is the entry block. The view sizes itself to the graph plus a 40-point margin on every `reloadData()`; it is a
scroll view's document view, like a table view, and `scrollableControlFlowGraphView()` builds one with an
`NSCanvasClipView` and `NSCanvasNavigationInteraction` attached, so it pans and zooms like a canvas, and scrolls across and up or
down at once. Zoomed out until a
character is 3 points wide or less, blocks are drawn as outlines; the view redraws itself whenever the magnification
changes. Size it only through `reloadData()` — no constraints or autoresizing mask on the view. A click selects a block,
Shift-click adds one, Option-click toggles one, and dragging out a rectangle on empty space selects the blocks it
touches; Command-drag on empty space pans. The arrow keys move up or down a rank and along it, Home goes to the entry
block and End through the exit blocks, and Page Up / Page Down page the scroll view. Assistive apps see a layout area
whose items are the blocks. For View menu items, send `zoomIn(_:)`, `zoomOut(_:)` and `zoomToActualSize(_:)` to the
`NSCanvasNavigationInteraction` in the scroll view's `interactions`, and `zoomToFit(_:)` (0.31.0+) to the graph
view.

The optional data source methods and the delegate carry what a disassembler knows about its graph:

```swift
// Edge kinds: an edge into a landing pad is drawn as grey dashes, and laid out like any other edge.
func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, kindOfEdgeToSuccessor successorIndex: Int,
                          ofBlockAt blockIndex: Int) -> NSControlFlowGraphView.EdgeKind {
    switch function.blocks[blockIndex].edges[successorIndex].kind {
    case .exception: .exception
    case .taken: .trueBranch
    case .notTaken: .falseBranch
    default: .unconditional
    }
}

// Labels: drawn on the edge's right, halfway down; once any edge has one, every edge spans two ranks to make room.
func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, labelOfEdgeToSuccessor successorIndex: Int,
                          ofBlockAt blockIndex: Int) -> NSAttributedString? {
    function.blocks[blockIndex].edges[successorIndex].caseValues.map { NSAttributedString(string: "case \($0)") }
}

// Back edges: the loops you already found from dominance are the ones drawn upside down.
func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, isBackEdgeToSuccessor successorIndex: Int,
                          ofBlockAt blockIndex: Int) -> Bool {
    function.blocks[blockIndex].edges[successorIndex].isBackEdge
}

// Links: put .link on the call target in the block's text; a click selects the block, then asks the delegate.
func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, clickedOnLink link: Any, at characterIndex: Int,
                          inBlockAt blockIndex: Int) -> Bool {
    guard let symbol = link as? String else { return false }   // false: an NSURL link opens with NSWorkspace
    navigate(toSymbol: symbol)
    return true
}
```

Without `isBackEdgeToSuccessor`, the view finds back edges itself, depth first from block 0; with it, the edges you mark
are turned round first and any cycle left over — an irreducible loop — is broken the same way. The pointer is the
pointing hand over a link while text is drawn, a modified click or a drag on a link only selects, and assistive apps see
each link as a link element they can press. `characterIndex(at:ofBlock:)` gives the character under any point, for a
context menu or a tooltip of your own.

For a function of any size, load in the background:

```swift
let finished = await graphView.reloadDataInBackground()   // false when a later reload replaced this one
```

The data source is still asked on the main thread before the call returns, and `numberOfBlocks` and the selection are the
new graph's at once; the text is measured and the graph laid out in the background, and the view sets its frame when the
layout lands. Meanwhile it draws only its background, `rect(ofBlock:)` and `block(at:)` find nothing, and
`selectBlockIndexes(_:byExtendingSelection:)` and `scrollBlockToVisible(_:)` work — the scroll waits for the layout.
`reloadDataInBackground(completionHandler:)` is the same with a closure.

Four aids for reading a large graph, as Hopper Disassembler has them (0.31.0+):

```swift
// Highlighting: put an attribute on every register, address and number whose value names it; a click on a token
// highlights every run with an equal value in every block. Give x8 and w8 one value and they highlight together.
graphView.highlightingAttributeName = .disassemblyToken
graphView.highlightedAttributeValue = selectedToken   // set it to follow a selection elsewhere; key-value observable

// Block width: a block wider than this, padding included, is narrowed and its lines are cut off at the right.
graphView.maximumBlockWidth = 640   // points; 0, the default, for no limit

// Edges: the one at a point, and the one the mouse moves over, as the block it leaves and its successor index.
func controlFlowGraphView(_ controlFlowGraphView: NSControlFlowGraphView, mouseDidMoveOverEdge edge: NSControlFlowGraphView.Edge) {
    guard edge.blockIndex >= 0 else { return previewPopover.close() }   // both fields are -1 off every edge
    showPreview(of: function.blocks[edge.blockIndex].successors[edge.successorIndex])
}
```

The highlight is drawn under the text, on screen only and while text is drawn; changing it redraws without laying the
graph out again, so it costs nothing on a large function. A click in a block sets `highlightedAttributeValue` from the
character under it, `nil` where there is none. A cut-off character cannot be clicked or highlighted, and a block's
accessibility label is still its whole text. `edge(at:)` finds an edge within 8 points of a point on screen, at any
magnification; the edge under the mouse is drawn thicker while the window is key, and a click on it selects the block
at its far end and scrolls to it. `zoomToFit(_:)` shows the whole graph, never above its actual size, animated.
`scrollableControlFlowGraphView()` turns on `fitsGraphAtMinimumMagnification`, so zooming out stops where the whole graph
fits — at 1 for a graph that fits at its actual size; turn it off and set `minMagnification` for a fixed minimum, and
lower the minimum that way before setting a `maxMagnification` below 1.

A look of your own (0.35.0+): one value holds every colour and measure the view draws with.

```swift
var configuration = NSControlFlowGraphView.Configuration()   // the look the view starts with
configuration.backgroundColor = .underPageBackgroundColor    // the scroll view's goes along
configuration.blockFillColor = .textBackgroundColor
configuration.blockBorderColor = .separatorColor
configuration.blockCornerRadius = 9
configuration.additionalBlockPadding = CGSize(width: 8, height: 6)
configuration.selectedBlockBorderColor = .controlAccentColor
configuration.trueBranchEdgeColor = .systemMint
configuration.edgeLineWidth = 1.5
configuration.edgeCornerRadius = 40                          // edges bend in arcs instead of corners
graphView.configuration = configuration
```

Dynamic colours follow the appearance. A block's own colour, from `controlFlowGraphView(_:colorOfBlockAt:)`, takes the place
of `blockFillColor`; `selectedBlockFillColor`, `nil` by default, takes the place of either while a block is selected.
Changing the padding or `textColor` lays the graph out again, as changing `font` does; anything else only redraws.

Also: `font` (defaults to the user's fixed-pitch font at 11 points; changing it lays the graph out again without asking
the data source, in the background when the graph came from `reloadDataInBackground()`), `allowsMultipleSelection`,
`selectedBlockIndexes` / `selectedBlock`, `selectBlockIndexes(_:byExtendingSelection:)`, `selectAll(_:)` / `deselectAll(_:)`,
`scrollBlockToVisible(_:)`, `rect(ofBlock:)` / `block(at:)`, `clickedBlock` for the view's context menu,
`controlFlowGraphView(_:colorOfBlockAt:)`, and on the delegate `controlFlowGraphViewSelectionDidChange(_:)` (also posted as
`NSControlFlowGraphView.selectionDidChangeNotification`) and `controlFlowGraphView(_:didDoubleClickBlockAt:)`.
Objective-C: `+[NSControlFlowGraphView scrollableControlFlowGraphView]`, `NSControlFlowGraphViewDataSource` /
`NSControlFlowGraphViewDelegate`, `NSControlFlowGraphEdgeKindTrueBranch` and the other kinds (`…Exception` included),
`rectOfBlock:`, `blockAtPoint:`, `characterIndexAtPoint:ofBlock:`, `reloadDataInBackgroundWithCompletionHandler:`,
`controlFlowGraphView:isBackEdgeToSuccessor:ofBlockAtIndex:`, `controlFlowGraphView:labelOfEdgeToSuccessor:ofBlockAtIndex:`,
`controlFlowGraphView:clickedOnLink:atIndex:inBlockAtIndex:`; and (0.31.0+) `highlightingAttributeName`,
`highlightedAttributeValue`, `maximumBlockWidth`, `fitsGraphAtMinimumMagnification`, `zoomToFit:`, `edgeAtPoint:`
returning an `NSControlFlowGraphEdge`, `controlFlowGraphView:mouseDidMoveOverEdge:`; and (0.35.0+) `configuration`, an
`NSControlFlowGraphConfiguration`: the view gives and takes copies, so change one and set it again.

**Adopting**: give the view your function's blocks through the data source and call `reloadData()` whenever they change —
`reloadDataInBackground()` once a function runs to a thousand blocks or more, since `reloadData()` lays out on the main
thread; delete the layout dependency, the hand-placed block views, the edge drawing, a block-count limit that held large
functions back, and the click-to-symbol hit testing. Put the attribute your tokens already carry in
`highlightingAttributeName` instead of recolouring and reloading, give full names and a `maximumBlockWidth` instead of
shortening them, and drive edge previews from `controlFlowGraphView(_:mouseDidMoveOverEdge:)`.

## Cursors and hover — `NSCursorInteraction`, `NSHoverAppearanceInteraction` (0.6.0+)

A view's cursor, and its hover highlight, each from one `addInteraction(_:)`.

**Replaces**: `addCursorRect(_:cursor:)` in `resetCursorRects` with `invalidateCursorRects(for:)` calls;
`NSCursor.set()` / `push()` / `pop()` from `mouseEntered`, `mouseExited` or `mouseMoved`;
`cursorUpdate(with:)` overrides; hover tracking areas rebuilt in `updateTrackingAreas`, with
`mouseEntered` / `mouseExited` toggling a highlight, and the code that clears the highlight when the view
scrolls, hides or is reused.

```bash
rg -n -e 'addCursorRect|resetCursorRects|invalidateCursorRects' \
      -e 'NSCursor\.\w+\.(set|push)\(\)|NSCursor\.pop\(\)' \
      -e 'func (cursorUpdate|mouseEntered|mouseExited|updateTrackingAreas)\('
```

```swift
cardView.addInteraction(NSCursorInteraction(cursor: .pointingHand))

let hover = NSHoverAppearanceInteraction { _, isHovered in
    highlightView.alphaValue = isHovered ? 1 : 0     // a view property, so the fade animates
}
hover.animationDuration = 0.15
cardView.addInteraction(hover)
```

Also: `cursor` and `isEnabled` on the cursor interaction; `isHovered` (key-value observable), `isEnabled`
and `activeScope` (`.always`, `.inKeyWindow`, `.inActiveApp`) on the hover interaction. Objective-C:
`-[NSCursorInteraction initWithCursor:]`, `-[NSHoverAppearanceInteraction initWithAppearanceHandler:]`.

**Adopting**: delete the cursor rectangles, the tracking area and its `updateTrackingAreas` override, the
`mouseEntered` / `mouseExited` / `cursorUpdate` overrides, and the code resetting the highlight on scroll,
hide or cell reuse. Keep the resting appearance in the view's own setup — the handler runs only when the
hover state changes. A table or collection cell that already has a `configurationUpdateHandler` reads
hover from its configuration state instead ([lists-and-cells](lists-and-cells.md)).

## Menu items filled on demand — `NSDeferredMenuItem` (macOS 14)

A menu item that shows a disabled "Loading…" placeholder when its menu opens and is replaced in place
by the items its provider delivers, synchronously or later.

**Replaces**: `menuNeedsUpdate(_:)` / `menuWillOpen(_:)` starting async work and patching the menu
afterwards; delegate-built menus (`numberOfItems(in:)` + `menu(_:update:at:shouldCancel:)`); a
"Loading…" item managed by hand.

```bash
rg -n -e 'menuNeedsUpdate' -e 'menuWillOpen' -e 'numberOfItems\(in menu' -e 'menu\(_ menu: NSMenu, update' -e 'Loading(…|\.\.\.)'
```

```swift
menu.addItem(NSDeferredMenuItem { completion in
    Task { completion(await loadRecentItems()) }                 // asked once, then cached
})
menu.addItem(NSDeferredMenuItem.uncached { completion in
    completion(currentWindowItems())                             // asked every time the menu opens
})

// Items supplied by whatever is in focus when the menu opens:
menu.addItem(NSDeferredMenuItem.usingFocus(identifier: NSUserInterfaceItemIdentifier("recent"), shouldCacheItems: false))

final class DocumentPageViewController: NSViewController {
    override func provider(for deferredMenuItem: NSDeferredMenuItem) -> NSDeferredMenuItem.Provider? {
        guard deferredMenuItem.identifier == NSUserInterfaceItemIdentifier("recent") else {
            return super.provider(for: deferredMenuItem)
        }
        return NSDeferredMenuItem.Provider { completion in completion(recentItems()) }
    }
}
```

`title` changes the placeholder text. Objective-C: `+itemWithProvider:`, `+itemWithUncachedProvider:`,
`+itemUsingFocusWithIdentifier:shouldCacheItems:`, `-[NSResponder providerForDeferredMenuItem:]`,
`+[NSDeferredMenuItemProvider providerWithElementProvider:]`.

**Adopting**: delete the menu delegate code that existed only to load items late.

## Menu items with accessories beside their title — `NSAccessoryMenuItem` (0.20.0+)

A menu item that keeps its title, subtitle, image, check mark, key equivalent and badge, and shows at the end of its
row the same `NSViewAccessory` values a table cell takes — a switch, a stepper, a button, a slider, a lock image, a
spinner, a badge, a view of yours — and a view of yours above or below the row, while it highlights and is chosen like
the items around it.

**Replaces**: an `NSMenuItem.view` that redraws the item's title, check mark, image and selection highlight by hand
to put a control next to them, the way Finder's tag row does; `mouseUp(with:)` in a menu item's view calling
`performActionForItem(at:)` and `cancelTracking()`; a label in the view kept in step with the item's title.

```bash
rg -n -e 'enclosingMenuItem' -e 'performActionForItem\(at' -e 'cancelTracking\(\)' -e 'selectedMenuItemTextColor' -e '\.view = '
```

```swift
let wiFi = NSAccessoryMenuItem(title: "Wi-Fi", action: #selector(openNetworkSettings(_:)), keyEquivalent: "")
wiFi.subtitle = "Home Network"
wiFi.accessories = [.switch(isOn: wiFiModel.isOn) { wiFiModel.isOn = $0 }]  // assign again to show a new state

let network = NSAccessoryMenuItem(title: "Café Guest", action: #selector(join(_:)), keyEquivalent: "")
network.accessories = [.image(NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Secured")!)]

let tags = NSAccessoryMenuItem(title: "Tags…", action: #selector(showTags(_:)), keyEquivalent: "")
tags.accessoryView = TagColorRow()          // clicks on it stay its own
tags.accessoryPlacement = .top              // .bottom (the default) or .top
```

Display-only accessories — `.image`, `.progress`, `.badge`, `.label`, `.checkmark` — take no clicks: a click on one
chooses the item, and they turn white with the highlight. Controls keep their own clicks and neither choose the item
nor close the menu; call `cancelTracking()` from one that should. `.whenHovered` means while the item is highlighted,
by the pointer or the arrow keys. A menu shows no leading custom view, `.popUpMenu` or `.actionMenu`, and `.detail`
calls its handler without a popover. The item's own `badge` is shown as AppKit shows it.

Objective-C: `accessories` (an array of `NSViewAccessory`), `accessoryView`, `accessoryPlacement`
(`NSAccessoryMenuItemPlacementBottom` / `Top`), `subtitle`.

**Adopting**: put the title, subtitle, image and state back on the item; turn the controls beside the title into
accessories — a view of your own becomes `.customView(configuration:)`, with `maintainsFixedSize: true` when its frame
sizes it; keep a row of your own above or below as the `accessoryView`; delete the view's highlight drawing and the
`mouseUp` that sent the action.

## Type to filter a menu — `NSMenu.filtersItemsWhileTyping` (0.16.0+, macOS 15)

Typing while a pop-up or context menu is open brings up a search field at the top of the menu, and the
menu keeps only the items with a word beginning with the typed text — the menus of Xcode's jump bar.

**Replaces**: a search field put into an `NSMenu` as a custom view item; key handling in a menu delegate
or a Carbon event handler that hides items as the user types; a `DVTFilteringMenu`-style subclass.

```bash
rg -n -e 'FilteringMenu' -e 'menuHasKeyEquivalent' -e 'GetMenuTrackingData' -e 'HIMenuGetContentView' -e '_handleCarbonEvents'
```

```swift
let menu = NSMenu()
menu.filtersItemsWhileTyping = true    // and on each submenu that should filter as well
```

Objective-C: `filtersItemsWhileTyping`. `NSPopUpPathControl` turns it on for every menu it opens on macOS 15
and later.

**Adopting**: delete the search item and the key handling; leave the items as they are.

## Jump bars — `NSPopUpPathControl` (0.8.0+)

A path bar whose every component opens a menu of the items that could take its place, lined up under
the pointer, as in the jump bar of an Xcode editor. Rows with children open submenus that list them
when they open. Choosing a row selects it, tells the delegate and sends the control's action. Typing
in any of these menus filters it (0.16.0+).

**Replaces**: `NSPathControl` with `pathStyle = .popUp`, or one built from `NSPathControlItem`s with a
menu assembled per click (`pathControl(_:willPopUp:)`); a row of `NSPopUpButton`s acting as a
breadcrumb, rebuilt by hand whenever the selection or the model changes.

```bash
rg -n -e 'NSPathControl' -e 'pathStyle' -e 'willPopUp' -e 'NSPathComponentCell' -e 'pathItems' -e 'breadcrumb'
```

```swift
// The model objects themselves adopt the item protocol — there is no item class to fill in.
final class FolderItem: NSObject, NSPopUpPathItem {
    let url: URL
    weak var parentItem: (any NSPopUpPathItem)?

    init(url: URL, parent: FolderItem?) {
        self.url = url
        self.parentItem = parent
    }

    var pathComponentName: String { FileManager.default.displayName(atPath: url.path) }
    var pathComponentIcon: NSImage? { NSWorkspace.shared.icon(forFile: url.path) }
    var representedFileURL: URL? { url }                       // Command-click shows the enclosing folders
    var isLeaf: Bool { !url.hasDirectoryPath }                  // keeps childItems lazy
    var childItems: [any NSPopUpPathItem]? { loadChildren() }   // asked when a menu or submenu opens
}

let jumpBar = NSPopUpPathControl()
jumpBar.rootItems = [projectRoot]          // the first component's menu
jumpBar.selectedItem = currentFile         // the path is its parentItem chain up to a root item
jumpBar.delegate = self
jumpBar.target = self
jumpBar.action = #selector(jumpBarChanged(_:))

func popUpPathControl(_ pathControl: NSPopUpPathControl, didSelect item: any NSPopUpPathItem) {
    open(item)
}
```

Return the same item objects every time — the path and the menus compare them by identity. Make
`pathComponentName` and `pathComponentIcon` KVO-compliant (`@objc dynamic`) and the bar follows
renames and icon changes by itself; call `invalidateContent()` after anything else changes, such as an
item moving to another parent. An SF Symbol icon is drawn the way Xcode's jump bar draws one (0.22.0+): configured at the
control's font size and the Medium weight on top of the image's own configuration, so palette colours
stay, and never cut at 16 points — pass the symbol itself, not a fixed-size copy. `popUpMenuForComponent(at:)` opens a component's menu from a keyboard
shortcut. The delegate customises the menus: `menuItemFor:defaultMenuItem:`,
`shouldSeparateDisplayOfChildItemsFor:` (inline children), `shouldEnableSelectionOf:`. Appearance:
`lastComponentFillsWidth`, `wantsCapsuleHighlights`, `selectsComponentsOneAtATime`, `controlSize`.
Objective-C: `-[NSPopUpPathControlDelegate popUpPathControl:didSelectItem:]`, `-popUpMenuForComponentAtIndex:`.

**Popovers instead of menus** (0.18.0+): set `navigationPresentationStyle = .popover` and each
component shows its peers in a searchable `NSNavigationPopoverController` under it — what Xcode's jump bar
does under its navigation popover setting. A row whose item has children shows a chevron and pushes them
in, with a back button; `.singleLevelPopover` lists one level and selects whatever is chosen.
`preferredPopoverEdge` picks the side. `popUpPathControl(_:navigationPopoverItemFor:defaultNavigationPopoverItem:)`
changes a row, the way `menuItemFor:defaultMenuItem:` changes a menu row, and
`popUpPathControl(_:willPresent:for:)` hands over the controller before it shows — for footer rows, a
width, or rows loaded asynchronously with `insertItems(_:at:animated:)` while `expectsMoreItems` spins.
Objective-C: `-[NSPopUpPathControlDelegate popUpPathControl:willPresentNavigationPopoverController:forItem:]`.

**Adopting**: delete the per-click menu assembly and the breadcrumb rebuilding; let the model objects
adopt `NSPopUpPathItem`.

## Filter fields — `NSFilterSearchField`, `NSFilterTokenField` (0.9.0+)

The filter fields of Xcode's navigators and debug console. `NSFilterSearchField` is a search field with
a filter icon and filter toggle buttons at its trailing end; the whole field turns active while any
filter is on, and it shows a spinner or a match count. `NSFilterTokenField` turns `kind:error` into a
two-part token whose key opens a menu to change its type or comparison; with two or more tokens a
capsule on the filter icon switches between matching all and any; completions pop up as you type,
sectioned by type; the icon's menu keeps recent and sample filters; the whole filter saves to data and
comes back from it.

**Replaces**: an `NSSearchField` with toggle buttons or a progress indicator laid over it, a hand-drawn
"filter is on" background, a match count drawn beside the text; an `NSTokenField` whose delegate parses
`key:value` strings into model objects, draws its own tokens, builds a completion popover by hand, or
saves recent filters to user defaults.

```bash
rg -n -e 'NSSearchField' -e 'NSTokenField' -e 'searchMenuTemplate' -e 'representedObjectForEditingString' -e 'completionsForSubstring' -e 'tokenField\('
```

```swift
let searchField = NSFilterSearchField()
searchField.delegate = self                                   // menu(for:) gives the filter icon a menu
let recentButton = searchField.addFilterButton(
    with: NSImage(systemSymbolName: "clock", accessibilityDescription: nil)!,
    alternateImage: NSImage(systemSymbolName: "clock.fill", accessibilityDescription: nil),
    toolTip: "Show Only Recent Files",
    accessibilityLabel: "Recent Files")
recentButton.target = self
recentButton.action = #selector(toggleRecentFiles(_:))
searchField.progress = NSFilterFieldProgressIndeterminate     // while filtering in the background
searchField.numberOfMatches = matches.count                   // -1 hides it

let messageType = NSFilterTokenType(identifier: "message", title: "Message")
let kindType = NSFilterTokenType(identifier: "kind", title: "Kind")
let isType = NSFilterTokenComparisonType(identifier: "is", title: "is", exclusion: false)
let isNotType = NSFilterTokenComparisonType(identifier: "isNot", title: "is not", exclusion: true)
let tokenField = NSFilterTokenField()
tokenField.tokenTypes = [messageType, kindType]
tokenField.comparisonTypes = [isType, isNotType]
tokenField.defaultTokenType = messageType                     // free text becomes a Message token
tokenField.defaultComparisonType = isType
tokenField.recentFiltersEnabled = true
tokenField.delegate = self

func filterTokenFieldDidChangeFilter(_ tokenField: NSFilterTokenField) {
    applyFilter(tokens: tokenField.filterTokens, text: tokenField.editingString, combining: tokenField.globalOperator)
}

func filterTokenField(_ tokenField: NSFilterTokenField, completionsFor string: String) async -> [NSFilterToken]? {
    await messageIndex.completions(matching: string)
}

UserDefaults.standard.set(tokenField.encodedState, forKey: "consoleFilter")
try tokenField.restoreState(from: savedState)
```

Typing `kind:error` makes a `KIND error` token, `kind!:error` the excluding one, and the other words
join into a token of `defaultTokenType`; implement `filterTokenField(_:tokensFor:)` to parse text your
own way. Tokens are immutable values: set `filterTokens` to change them. The delegate hears each change
of the filter once — typed text after a 0.2-second pause. `operatorDisplayMode`, `defaultGlobalOperator`
and `globalOperatorThreshold` tune the all / any capsule; `sampleFilterTokens` and
`additionalIconMenuItems` fill the icon's menu; `presentsPopUpsAboveField = false` opens the completion
list and the menu below the field. Both fields have `addFilterButton(with:alternateImage:toolTip:accessibilityLabel:)`,
`progress`, `borderDisplayMode`, and take `drawsBackground` with `backgroundColor` as a fill of your own. Both take
every `controlSize`, `.mini` through `.extraLarge`, as `NSSearchField` does — the icon, the buttons, the tokens and the
completion list follow it, and the token field is as tall as a search field of the same size.
Objective-C: `-[NSFilterSearchFieldDelegate menuForFilterSearchField:]`,
`-[NSFilterTokenFieldDelegate filterTokenFieldDidChangeFilter:]`,
`-filterTokenField:completionsForString:completionHandler:`, `-filterTokenField:tokensForString:`,
`-filterTokenField:editingStringForToken:` (0.18.0+), `-[NSFilterTokenField restoreStateFromData:error:]`.

**Text tokens, as in Xcode's navigators** (0.18.0+): the Project navigator's filter turns typed text
into tokens whose key shows only a menu arrow, switching between Contains, Does Not Contain, Begins With
and Ends With, with Begins With drawn as `loo ⋯` and Ends With as `⋯ loo`. Give the field one type whose
`title` is empty and those four comparison types; `valuePrefix` / `valueSuffix` put the marks on the value.
A token whose comparison type is not among `comparisonTypes` — a wildcard pattern your parser makes — gets
no comparison items, and with no types to choose, no menu and no arrow. Parse `loo*` and `*loo` in
`filterTokenField(_:tokensFor:)`, and give each token back the text it parses from in
`filterTokenField(_:editingStringFor:)`: a double click, `stringValue`, VoiceOver and copied text all read
it. The navigators combine every token with AND, so set `operatorDisplayMode = .never`.

```swift
let textType = NSFilterTokenType(identifier: "text", title: "")         // the key shows only the arrow
let contains = NSFilterTokenComparisonType(identifier: "contains", title: "Contains", exclusion: false)
let doesNotContain = NSFilterTokenComparisonType(identifier: "doesNotContain", title: "Does Not Contain", exclusion: true)
let beginsWith = NSFilterTokenComparisonType(identifier: "beginsWith", title: "Begins With", exclusion: false,
                                             valuePrefix: nil, valueSuffix: "⋯")
let endsWith = NSFilterTokenComparisonType(identifier: "endsWith", title: "Ends With", exclusion: false,
                                           valuePrefix: "⋯", valueSuffix: nil)
navigatorField.tokenTypes = [textType]
navigatorField.comparisonTypes = [contains, doesNotContain, beginsWith, endsWith]
navigatorField.defaultTokenType = textType
navigatorField.defaultComparisonType = contains
navigatorField.operatorDisplayMode = .never

func filterTokenField(_ tokenField: NSFilterTokenField, editingStringFor token: NSFilterToken) -> String? {
    switch token.comparisonType {
    case beginsWith: token.value + "*"
    case endsWith: "*" + token.value
    default: nil                                                          // the field's own form
    }
}
```

**Adopting**: delete the overlay buttons, the background drawing and the match-count label; replace the
token field delegate's parsing, display strings and completion popover with token types and the two
delegate methods; drop hand-kept recent filters for `recentFiltersEnabled` and `encodedState`.

## Find fields with patterns — `NSFindPatternSearchField` (0.13.0+)

The find field of Xcode's find navigator. Besides text, the user inserts patterns — Digits, Any
Characters, Email Address, twelve in all — as capsules, with Control-Option-Command-P or an Insert
Pattern menu item; the field's content becomes a regular expression in which the text matches itself.
Paired with a replace field, a find token double-clicked into the replace field stands there for what it
matched, as a backreference.

**Upgrading from 0.12.0**: there the field was `NSSearchPatternField` (cell `NSSearchPatternFieldCell`),
the model `NSSearchPattern` and `NSSearchPatternComponents`, the content `searchPatternComponents`.
Rename each to the name used here; there are no aliases, and the pasteboard type changed with them.

**Replaces**: a search field whose text is escaped into an `NSRegularExpression` by hand; checkboxes or
a pop-up for "digits", "whitespace" or "any word" beside the field; a replace field where the user has to
type `$1`.

```bash
rg -n -e 'escapedPattern\(for' -e 'NSRegularExpression\(pattern' -e 'stringByReplacingMatches' -e 'withTemplate'
```

```swift
let findField = NSFindPatternSearchField()
let replaceField = NSFindPatternSearchField()
findField.replaceField = replaceField                       // replaceField.findField points back
findField.searchesImmediatelyAfterInsertingPattern = false  // search on Return only, as Xcode does
findField.allowsPatternInsertion = searchesText             // Xcode allows patterns in text queries only
findField.delegate = self                                   // menu(for:) supplies the magnifying glass's menu
findField.target = self
findField.action = #selector(find(_:))

func menu(for searchField: NSFilterSearchField) -> NSMenu? {
    let field = searchField as! NSFindPatternSearchField
    let menu = NSMenu()
    if field.allowsPatternInsertion {                       // Xcode leaves the item out rather than disable it
        menu.addItem(field.insertPatternMenuItem())
        menu.addItem(.separator())
    }
    for query in recentQueries {                            // property lists you keep yourself
        guard let components = NSFindPatternComponents(propertyListRepresentation: query) else { continue }
        let item = menu.addItem(withTitle: components.plainText, action: #selector(restoreQuery(_:)), keyEquivalent: "")
        item.attributedTitle = components.attributedString(font: menu.font, textColor: nil)  // tokens as in the field
        item.representedObject = query
    }
    return menu
}

@objc func find(_ sender: NSFindPatternSearchField) {
    let components: NSFindPatternComponents = sender.findPatternComponents   // not stringValue: tokens are U+FFFC there
    guard let expression = try? components.regularExpression(matchingType: .contains, caseSensitive: false) else { return }
    let template = replaceField.findPatternComponents.replacementTemplate(searchComponents: components)
    recentQueries.insert(components.propertyListRepresentation, at: 0)
    …
}

let custom = NSFindPattern(regularExpression: #"\d+(?:\.\d+)*"#, title: "Version Number", tokenTitle: "Version")
findField.patternGroups = NSFindPattern.standardPatternGroups + [[custom]]
for case .pattern(let pattern) in components.components { … }   // components is [.text(String) / .pattern(NSFindPattern)]
```

Text is escaped; each token of a pattern with backreferences is a capture group the first time it appears
and a backreference after that. `regularExpressionPattern(escapingText: false)` is for a field the user
types regular expression syntax into. A replace field's menu offers the patterns that have a
`replacementString` (Tab, Line Break) and the find field's tokens. The field edits in a TextKit 1 field
editor of its own, one per window, that copies and pastes tokens — also from Xcode's find field — so the
window delegate's `windowWillReturnFieldEditor(_:to:)` is not asked for it. The field is an
`NSFilterSearchField` with `usesFilterAppearance` off and no placeholder; it is active while it holds text
or tokens. With `allowsPatternInsertion` off the key equivalent and `insertPattern(_:)` insert nothing and
the menu item validates as disabled, while the tokens already in the field stay and pasting still works.
`NSSearchField`'s recent searches keep `stringValue` and lose the tokens — keep
`propertyListRepresentation` instead, and show a query with `attributedString(font:textColor:)`, which draws
its tokens as the field does. Objective-C: `-insertPattern:`, `-insertPatternMenuItem`,
`-regularExpressionWithMatchingType:caseSensitive:error:`, `-replacementTemplateWithSearchComponents:`,
`-attributedStringWithFont:textColor:`, `-[NSFindPattern patternWithIdentifier:]`.

**Adopting**: delete the escaping and the option checkboxes; read `findPatternComponents` where the code
read `stringValue`; store recent queries as property lists and title them with
`attributedString(font:textColor:)`; build the replacement template from the two fields instead of
letting the user type group numbers.

## Find bar — `NSFindInteraction`, `NSTextProvidingFindSession`, `NSTextSearchingFindSession` (0.14.0+)

AppKit's own find bar — Find, Find Next and Previous, Use Selection for Find, Replace and Replace All, every match
highlighted as the user types — for any view inside a scroll view, from one `addInteraction(_:)`, with no
`NSTextFinderClient` to write.

**Replaces**: an `NSTextFinder` kept by hand with its `client` and `findBarContainer` wiring;
`performTextFinderAction(_:)` / `performFindPanelAction(_:)` overrides that forward the sender's tag and the
`validateUserInterfaceItem(_:)` cases for them; `NSTextFinderClient` implementations — `string`,
`stringAtIndex(_:effectiveRange:endsWithSearchBoundary:)`, `stringLength`, `firstSelectedRange`,
`contentView(at:effectiveCharacterRange:)`, `rects(forCharacterRange:)`, `drawCharacters(in:forContentView:)` — and
the `noteClientStringWillChange()` calls around content changes.

```bash
rg -n -e 'NSTextFinder\b|NSTextFinderClient|performTextFinderAction|performFindPanelAction' \
      -e 'stringAtIndex|endsWithSearchBoundary|contentView\(at:|noteClientStringWillChange'
```

```swift
final class LogViewController: NSViewController, NSFindInteractionDelegate, NSTextProviding {
    @IBOutlet var tableView: NSTableView!
    var rows: [[String]] = []                                   // two columns
    private lazy var findSession = NSTextProvidingFindSession(textProvider: self)

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.addInteraction(NSFindInteraction(sessionDelegate: self))
    }

    func findInteraction(_ interaction: NSFindInteraction, sessionFor view: NSView) -> NSFindSession? {
        findSession
    }

    var numberOfProvidedStrings: Int { rows.count * 2 }        // one string per cell

    func providedString(at stringIndex: Int) -> String {
        rows[stringIndex / 2][stringIndex % 2]
    }

    func viewForProvidedString(at stringIndex: Int) -> NSView? {
        let cellView = tableView.view(atColumn: stringIndex % 2, row: stringIndex / 2, makeIfNecessary: true)
        return (cellView as? NSTableCellView)?.textField      // a text field: rectangles are measured for you
    }

    var visibleProvidedStringIndexes: IndexSet {
        let visibleRows = tableView.rows(in: tableView.visibleRect)
        return IndexSet(integersIn: visibleRows.location * 2 ..< NSMaxRange(visibleRows) * 2)
    }

    func scrollRangeToVisible(_ range: NSProvidedTextRange) {
        tableView.scrollRowToVisible(range.stringIndex / 2)
    }

    func reload(_ newRows: [[String]]) {
        rows = newRows
        tableView.reloadData()
        findSession.noteProvidedTextChanged()
    }
}
```

Content that searches itself — millions of rows, pages loaded on demand, an existing search engine — adopts
`NSTextSearching` (UIKit's `UITextSearching`, with `NSTextRange`s whose `NSTextLocation`s it defines) and returns
`NSTextSearchingFindSession(searchableObject:)`; adopting `NSFoundTextLocating` as well lets the find bar mark the
matches itself, otherwise the content decorates them in `decorate(foundTextRange:document:usingStyle:)`.

In Swift, `NSTextProviding` is a Swift protocol whose optional members have default implementations (0.22.0+):
the view of a string defaults to the interaction's view and a match is scrolled into view for you. A text field
showing the string is measured for you; content drawn some other way adopts `NSProvidedTextLocating` and returns the
rectangles of a range from `rects(for:)` (0.22.0+). `selectedProvidedTextRange` is `nil` when there is no
selection, and `NSProvidedTextRange` is `Hashable` (0.22.0+).

Also: `presentFindNavigator(showingReplace:)`, `dismissFindNavigator()`, `findNext()`, `findPrevious()`,
`searchText`, `isFindNavigatorVisible` and `activeFindSession` on the interaction; `resultCount` and
`highlightedResultIndex` on a session; `NSFindInteraction.rects(forCharacterRange:in:)` for ranges in text fields;
`selectedProvidedTextRange`, `selectProvidedTextRange(_:)` and the replacement members on `NSTextProviding`.
Objective-C: `-[NSFindInteraction initWithSessionDelegate:]`, `-[NSTextProvidingFindSession initWithTextProvider:]`,
`-[NSTextSearchingFindSession initWithSearchableObject:]`.

**Adopting**: delete the text finder, its client, the two action overrides and their validation, and the
string-index bookkeeping behind `stringAtIndex`; keep the lookup that finds a row's text field. Report content
changes after they happen with `noteProvidedTextChanged()` instead of `noteClientStringWillChange()` before them.

## Filter bar — `NSFilterControlBar` (0.10.0+)

The bar at the bottom of an Xcode navigator: a filter field across the middle and buttons on either side
of it — pull-down menus, or buttons that send an action — sized together by one `controlSize`. Under the macOS 26 design, from macOS 27, at
`.large` and `.extraLarge` the field and each button sit on their own capsule of interactive Liquid Glass,
as in Xcode 27. The field is an `NSFilterSearchField` until you set another — an `NSFilterTokenField` or
any `NSTextField`.

**Replaces**: a hand-built bar under a sidebar or list — a search field and menu or action buttons laid out by
frame or constraints, the field's height and insets picked per control size; an `NSGlassEffectView`
wrapped around a search field, or around a pair of buttons, by hand.

```bash
rg -n -e 'NSGlassEffectView' -e 'pullsDown' -e 'pullDownButton' -e 'addBottomAlignedAccessoryViewController'
```

```swift
let optionsMenu = NSMenu(title: "Filter Options")
optionsMenu.addItem(withTitle: "", action: nil, keyEquivalent: "")   // item 0: the pull-down's face, not listed
optionsMenu.addItem(withTitle: "Show Only Recent Files", action: #selector(toggleRecentFiles(_:)), keyEquivalent: "")
let optionsItem = NSFilterControlBarItem(
    image: NSImage(systemSymbolName: "line.3.horizontal.decrease.circle", accessibilityDescription: nil),
    menu: optionsMenu)
optionsItem.toolTip = "Filter Options"
let clearItem = NSFilterControlBarItem(              // no menu: pressing it sends the action
    image: NSImage(systemSymbolName: "xmark.circle", accessibilityDescription: nil),
    target: self, action: #selector(clearFilter(_:)))
clearItem.toolTip = "Clear Filter"

let filterBar = NSFilterControlBar(frame: .zero)
filterBar.controlSize = .large                       // Xcode's navigators; glass from macOS 27
filterBar.leadingItems = [optionsItem]
filterBar.trailingItems = [clearItem]                // after the field
filterBar.filterField.target = self
filterBar.filterField.action = #selector(filterChanged(_:))

// Two buttons on one capsule of glass instead of a circle each (0.14.0+):
let recentItem = NSFilterControlBarItem(
    image: NSImage(systemSymbolName: "clock", accessibilityDescription: nil),
    target: self, action: #selector(toggleRecent(_:)))
let filterGroup = NSFilterControlBarItemGroup(subitems: [recentItem, clearItem])
filterGroup.title = "Filters"                        // what VoiceOver calls the group
filterBar.trailingItems = [filterGroup]

// At the bottom of a sidebar, with the list fading out under it as in Xcode:
let accessory = NSSplitViewItemAccessoryViewController()
accessory.view = filterBar
accessory.preferredScrollEdgeEffectStyle = .soft    // macOS 26.1
sidebarItem.addBottomAlignedAccessoryViewController(accessory)
```

Each `NSFilterControlBarItem` shows its `image` and pops its `menu` up when pressed as a pull-down
`NSPopUpButton` does (0.11.0+): below the button, or above it when there is no room below, and
without item 0, the pull-down's face — so start the menu with an empty item, or its first entry goes
missing. A menu of a single item performs that item instead. A symbol image is sized to the field's symbols and keeps its
hierarchical or palette colours (0.10.1+) — an item has no tint, so swap in an accent-coloured symbol
to show that a filter it controls is on. An item without a menu sends its `action` to its `target`, from
the bar's button — show a popover from the sender. Items lay out in array order — the first leading item outermost,
the first trailing item next to the field — and swap sides in a right-to-left layout. An
`NSFilterControlBarItemGroup` (0.14.0+) is an item too, put in either array: on glass its `subitems`
abut in one capsule, each as wide as a lone item's circle; off glass it looks exactly like its subitems
put in one by one. A group's `isEnabled = false` disables every subitem; its own image, menu, target,
action and tool tip are not used, and a group cannot hold another group. The bar sets the
field's `controlSize` and frame, and its own intrinsic height follows: 44 points at `.large` under the
macOS 26 design. While the field is on glass the bar keeps the filter field's background and border off;
configure everything else — target and action, delegate, filter buttons — on the field directly.
Objective-C: `-[NSFilterControlBarItem initWithImage:menu:]`, `-[NSFilterControlBarItem initWithImage:target:action:]`,
`-[NSFilterControlBarItemGroup initWithSubitems:]`, `NSFilterControlBar.filterField`.

**Adopting**: delete the hand-made bar view, its layout and per-size metrics, and any glass wrapped around
the field; move each menu button's menu, or each plain button's target and action, into an
`NSFilterControlBarItem`, and buttons that shared one piece of glass into an `NSFilterControlBarItemGroup`.
A pull-down `NSPopUpButton`'s menu already starts with its face; a menu popped up by hand needs one put in
front.

## Control bars — `NSControlBar` (0.31.0+)

A row of controls like the bars above and below Xcode's editor: groups of items at the leading and the trailing
edge, with a separator between two groups. An item can take the room the others leave, and when the bar gets too
narrow the trailing items are hidden from the middle outwards. Use it for the controls of an editor or a document
pane; for the bar under a list — one filter field across the middle, buttons beside it, glass from
macOS 27 — use `NSFilterControlBar` above.

**Replaces**: a hand-built strip of buttons, labels and fields above or below an editor — an `NSStackView` with
separator boxes between its gravity areas, `setVisibilityPriority(_:for:)` or a width check in `layout()` that hides
controls in a narrow window, separators shown and hidden along with their neighbours.

```bash
rg -n -e 'setVisibilityPriority' -e 'boxType = \.separator' -e 'addView\(.*in: \.(leading|trailing)\)'
```

```swift
let controlBar = NSControlBar(frame: .zero)

let splitButton = NSButton(image: splitImage, target: self, action: #selector(splitEditor(_:)))
splitButton.isBordered = false                            // a fixed item keeps its view's size; Xcode's:
splitButton.setFrameSize(NSSize(width: 30, height: controlBar.intrinsicContentSize.height))
let splitItem = NSControlBarItem(view: splitButton)

let pathItem = NSControlBarItem(view: pathControl)        // an NSPopUpPathControl, a label, …
pathItem.widthMode = .fitting                             // its content's width, or the room left when that is less

let filterItem = NSControlBarItem(view: filterField)
filterItem.widthMode = .filling                           // the room left …
filterItem.minimumWidth = 60                              // … hidden below this
filterItem.maximumWidth = 180

controlBar.leadingItemGroups = [[relatedItem], [backItem, forwardItem, pathItem]]
controlBar.trailingItemGroups = [[filterItem], [splitItem, minimapItem]]
controlBar.setAccessibilityLabel("Editor Bar")
controlBar.translatesAutoresizingMaskIntoConstraints = false
container.addSubview(controlBar)
NSLayoutConstraint.activate([                             // the height is the bar's own
    controlBar.leadingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.leadingAnchor),
    controlBar.trailingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.trailingAnchor),
    controlBar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
])

minimapItem.isHidden = true                               // the others close up
```

Groups and their items are listed in visual order: the first leading group is at the leading edge, the last trailing
group at the trailing one, and a right-to-left layout mirrors the bar. The items that fit or fill give way first,
from their width down to `minimumWidth`; then the trailing ones of a fixed width are hidden, the farthest from the edge
first. The leading ones of a fixed width always stay, so put the controls that must be reachable there. Set the size of
a fixed item's view before the item goes on the bar; a view laid out by constraints goes into an
`NSStructuredLayoutAutolayoutWrapperView`. Hide an item with its own `isHidden`, not its view's. `leadingMargin` and
`trailingMargin` keep room beside one item, `separatorMargin` beside every separator, and `contentInsets` at the bar's
edges. A label that fits is measured again when its text changes, and setting new groups leaves the views of the items
that stay in place, focus included. The intrinsic height is 36 points in the macOS 26 design and 27 before it; on
macOS 26 and later the items keep clear of the window's rounded corners. The bar draws no background: put it over the
view that has one.
Objective-C: `-[NSControlBarItem initWithView:]`, `NSControlBarItemWidthModeFitting` / `NSControlBarItemWidthModeFilling`,
`controlBar.leadingItemGroups = @[@[relatedItem], @[backItem, forwardItem, pathItem]];`.

**Adopting**: delete the stack view, its separator boxes and the code that hides controls as the window narrows; wrap
each control in an `NSControlBarItem`, keeping its target and action, and set what the user can turn off through the
item's `isHidden`.

## Tab bars — `NSTabBar` (0.25.0+)

The bar macOS shows under the title bar of tabbed windows, as a view you place anywhere — above an
editor, in a sidebar, in a title bar accessory. Tabs share the bar's width and, when there are too
many, keep a minimum width and fold into piles at both ends, the selected tab staying in view; a close
button shows on the tab under the pointer, and after one close the remaining tabs keep their widths
until the pointer leaves, so the next close button lands under it. Tabs can be dragged to reorder and
to pin, pinned tabs show only their icon, a "+" button asks for a new tab, a tab can carry accessory
views at its end, and content dropped on a tab or on the bar is handed to the delegate. It draws the
Liquid Glass design on macOS 26 and later and the earlier design on macOS 14 and 15 and in apps that
keep the earlier look, and is 28 points tall.

**Replaces**: a row of buttons or a custom view drawn as tabs, with close buttons, hover tracking and
drag reordering written by hand; an `NSSegmentedControl` standing in for closable tabs; an `NSTabView`
kept only for its tab strip; UIFoundation's `TabBar` with its `TabBar.DataSource` and
`TabBar.Delegate`; tab bar packages such as KPCTabsControl.

```bash
rg -n -e 'TabBar\b' -e 'TabBar\.(DataSource|Delegate)' -e 'TabButton' -e 'KPCTabsControl' -e 'NSSegmentedControl' -e 'tabViewType'
```

```swift
let tabBar = NSTabBar()                       // 28 points tall; give it the width it may use
tabBar.delegate = self
tabBar.showsNewTabButton = true
tabBar.items = documents.map { document in
    let item = NSTabBarItem(title: document.displayName, image: document.icon)
    item.representedObject = document
    return item
}
tabBar.selectedItem = tabBar.items.first

func tabBar(_ tabBar: NSTabBar, didSelect item: NSTabBarItem) {
    show(item.representedObject as! Document)
}

func tabBar(_ tabBar: NSTabBar, shouldClose item: NSTabBarItem) -> Bool {
    let document = item.representedObject as! Document
    guard document.hasUnsavedChanges else { return true }
    confirmClosing(document) {                                // close it later yourself
        tabBar.removeItem(item, animated: true)               // selects nothing in its place
        tabBar.selectedItem = tabBar.items.last
    }
    return false
}

func tabBarDidRequestNewTab(_ tabBar: NSTabBar) {
    let item = NSTabBarItem(title: "Untitled", image: nil)
    tabBar.insertItem(item, at: tabBar.items.count, animated: true)
    tabBar.selectedItem = item
}
```

```objc
NSTabBar *tabBar = [[NSTabBar alloc] initWithFrame:NSZeroRect];
tabBar.delegate = self;
tabBar.showsNewTabButton = YES;
NSTabBarItem *item = [[NSTabBarItem alloc] initWithTitle:@"README.md" image:documentIcon];
[tabBar insertItem:item atIndex:tabBar.items.count animated:YES];
tabBar.selectedItem = item;
```

The bar selects and closes tabs by itself: a click selects, the close button or a middle click closes
and then selects the tab after it — the one before it when it was the last — and the delegate is asked
first (`tabBar(_:shouldSelect:)`, `tabBar(_:canClose:)`, `tabBar(_:shouldClose:)`,
`tabBar(_:itemToSelectAfterClosing:)`) and told after (`tabBar(_:didSelect:)`, `tabBar(_:didClose:)`,
`tabBar(_:didMove:from:to:)`). Changes you make in code — `items`, `setItems(_:animated:)`,
`insertItem(_:at:animated:)`, `removeItem(_:animated:)`, `moveItem(_:to:animated:)`, `selectedItem` —
never call the delegate, so the model can drive the bar without guarding against callbacks. Changing a
property of an item updates its tab at once. Set `isPinned` on an item to pin it, and allow pinning by
dragging with `tabBar(_:canPin:)`; `placeholderTitle` fills the space after the tabs when every tab is
pinned. A context menu comes from `tabBar(_:menuFor:event:)`, with `nil` for empty space. To take
drops, call `registerForDraggedTypes(_:)` on the bar and implement `tabBar(_:validateDrop:on:)` and
`tabBar(_:acceptDrop:on:)`, where `on:` is the tab under the pointer or `nil` for a new tab;
`isSpringLoaded` selects a tab a drag rests on. In a nib, set the view's class to `NSPLTabBar`.
Objective-C: `-[NSTabBarDelegate tabBar:didSelectItem:]`, `-tabBar:shouldCloseItem:`,
`-tabBarDidRequestNewTab:`, `-insertItem:atIndex:animated:`.

**In a window with colours of its own** — a terminal or an editor with themes — give the bar a
configuration (0.36.0+). It then draws a flat capsule instead of glass, with your backgrounds and
colours, the same on every system; without one it keeps the look of the system.

```swift
var configuration = NSTabBar.Configuration()               // the system's semantic colours
configuration.trackBackground.backgroundColor = theme.track
configuration.selectedTabBackground.backgroundColor = theme.selection
configuration.hoveredTabBackground.backgroundColor = theme.hover
configuration.titleColor = theme.secondaryText
configuration.selectedTitleColor = theme.text
configuration.separatorColor = theme.separator
configuration.buttonColor = theme.secondaryText            // "+" and the close buttons
tabBar.configuration = configuration                       // again with every other theme; nothing moves
```

The three backgrounds are `NSBackgroundConfiguration` values, so they can have a stroke, a shadow, other
corners or a `customView` too. Objective-C: `NSTabBarConfiguration`, `-[NSTabBar setConfiguration:]`.

**Adopting**: delete the hand-drawn tab views, their hover and close-button tracking, the drag
reordering and the width arithmetic; keep one `NSTabBarItem` per open document, with the document as
its `representedObject`, and move the code that ran on selection and closing into the delegate. Coming
from UIFoundation's `TabBar`, a data source reload becomes `setItems(_:animated:)` with the same item
objects kept for the tabs that stay.

## Tab bar controllers — `NSTabBarController` (0.25.0+)

A container view controller with an `NSTabBar` along its top and, below it, the view controller of the
selected tab — UIKit's tab-based `UITabBarController` design. Each `NSTab` names itself with an
identifier and makes its view controller the first time it is shown, so a window with many tabs makes
only the controllers the user looks at; the controller keeps them as children while their tabs are in
it, and closing, reordering, pinning and the "+" button keep the tabs in step without any code. With
`NSTabGroup` objects as its tabs, the bar shows one group at a time, Safari-style: selecting a group,
or a tab of another group, replaces the whole bar, and each group remembers its selected tab.

**Replaces**: an `NSTabViewController` used for documents rather than settings panes; a container
that adds and removes child view controllers by hand as an `NSTabBar` or a segmented control changes;
code that creates every document's view controller when the window opens; UIKit's
`UITabBarController(tabs:)` with `UITab` and `UITabGroup`.

```bash
rg -n -e 'NSTabViewController' -e 'addChild\(' -e 'tabBar\(_:didSelect' -e 'UITabBarController' -e 'UITab\b' -e 'UITabGroup'
```

```swift
let tabBarController = NSTabBarController(tabs: documents.map { document in
    NSTab(title: document.displayName, image: document.icon, identifier: document.fileURL.absoluteString) { _ in
        EditorViewController(document: document)          // made when the tab is first shown
    }
})
tabBarController.delegate = self
tabBarController.tabBar.showsNewTabButton = true
window.contentViewController = tabBarController

func tabBarController(_ tabBarController: NSTabBarController, newTabIn group: NSTabGroup?) -> NSTab? {
    let document = Document.untitled()
    return NSTab(title: document.displayName, image: nil, identifier: document.identifier) { _ in
        EditorViewController(document: document)          // added at the end of the bar and selected
    }
}

func tabBarController(_ tabBarController: NSTabBarController, didSelectTab selectedTab: NSTab, previousTab: NSTab?) {
    window.title = selectedTab.title
}

// Groups: the bar shows the tabs of the current group; switch groups from your own UI.
tabBarController.tabs = [
    NSTabGroup(title: "Work", image: nil, identifier: "work", children: workTabs),
    NSTabGroup(title: "Home", image: nil, identifier: "home", children: homeTabs),
]
tabBarController.selectedTab = tabBarController.tab(forIdentifier: "home")
```

```objc
NSTab *tab = [[NSTab alloc] initWithTitle:@"README.md" image:documentIcon identifier:@"readme"
                   viewControllerProvider:^NSViewController *(NSTab *tab) {
    return [[EditorViewController alloc] initWithDocument:document];
}];
NSTabBarController *tabBarController = [[NSTabBarController alloc] initWithTabs:@[tab]];
tabBarController.delegate = self;
```

Set `tabs` (or a group's `children`) to add and remove tabs: tabs are matched by identity, and when the
selected tab leaves, the tab with its identifier is selected, otherwise the first. Change a tab's
`title`, `image`, `isPinned`, `toolTip` or `accessoryViews` and its tab in the bar follows; configure
the bar's behaviour on `tabBar` (`showsNewTabButton`, `placeholderTitle`, `allowsReordering`,
`registerForDraggedTypes(_:)`), but leave its items, selection and delegate to the controller —
changing them raises. `tabBarController(_:didSelectTab:previousTab:)` is called for every change of
the selection, in code or by the user; `tabBarController(_:shouldSelectTab:)` only for the user. The
delegate decides closing (`tabBarController(_:canCloseTab:)`, `tabBarController(_:shouldCloseTab:)` —
return `false` to ask about unsaved changes and remove the tab from `tabs` later — and
`tabBarController(_:didCloseTab:)`), pinning by dragging (`tabBarController(_:canPinTab:)`), the
context menu and drops. `setTabBarHidden(_:animated:)` hides the bar; `selectNextTab(_:)` and
`selectPreviousTab(_:)` answer the Window menu's Show Next / Previous Tab. Inside a tab's view
controller, `tab` and `tabBarController` lead back to the tab and the controller — every view
controller has these two properties, so a subclass cannot declare stored properties of those names.
Objective-C: `-[NSTabBarControllerDelegate tabBarController:didSelectTab:previousTab:]`,
`-tabBarController:newTabInGroup:`, `-setTabs:animated:`.

**Adopting**: turn each open document into an `NSTab` whose provider makes its view controller, drop
the code that added, removed and swapped child view controllers and that mapped bar items back to
documents, and move what ran on selection and closing into the delegate. A window that already uses
window tabs keeps them: the next and previous tab actions go to the window while it has window tabs.

## Playback scrubbers — `NSPlaybackSlider` (0.18.0+)

The time slider of the Music app's full-screen player: a thin capsule with no knob, its elapsed part
drawn brighter and added onto the dark backdrop behind it. Pressing anywhere moves the value to the
pointer and grows the bar to the full height of the slider with a spring; dragging scrubs; letting go
shrinks it back. It is an `NSSlider` in every other respect — value, range, target and action,
bindings, the keyboard and accessibility work as for any slider.

**Replaces**: an `NSSlider` subclass or a custom `NSSliderCell` drawing a thin track; a knob hidden by
drawing over it, or through a private `hidesKnob`; a progress bar animated by hand to grow on mouse
down; a SwiftUI `Slider` with a custom style hosted in an AppKit window only for this look; an
`NSProgressIndicator` with a click recognizer standing in for a scrubber.

```bash
rg -n -e 'NSSliderCell' -e 'drawBar' -e 'drawKnob' -e 'hidesKnob' -e 'knobThickness' -e 'scrubb' -e 'NSProgressIndicator' -e 'SliderStyle'
```

```swift
let timeSlider = NSPlaybackSlider()          // 16 points tall, continuous, linear
timeSlider.minValue = 0
timeSlider.maxValue = duration
timeSlider.doubleValue = currentTime
timeSlider.target = self
timeSlider.action = #selector(scrub(_:))
timeSlider.scrubbingDelegate = self

// Stop following playback while the user drags; seek when they let go.
func playbackSliderDidBeginScrubbing(_ playbackSlider: NSPlaybackSlider) {
    isScrubbing = true
}

func playbackSliderDidEndScrubbing(_ playbackSlider: NSPlaybackSlider) {
    isScrubbing = false
    player.seek(to: playbackSlider.doubleValue)
}
```

Put it on a dark backdrop, as Music's player is. Its frame is its alignment rectangle, so time labels
6 points below the slider's `bottomAnchor` sit where Music puts them. Objective-C:
`-[NSPlaybackSliderDelegate playbackSliderDidBeginScrubbing:]`, `-playbackSliderDidEndScrubbing:`.

**Adopting**: delete the custom track drawing, the knob hiding and the press animation, and make the
slider an `NSPlaybackSlider` — in a nib, setting the slider's class is enough; its cell follows.

## Font fields — `NSFontTextField` (0.22.0+)

The font field of Xcode's inspectors. It names the font it edits — "System Regular", "Text Style - Body",
"Label 10", "Helvetica Neue 13", "Multiple Fonts at 13" for a selection — and the button at its end opens a
popover with a menu of presets (the system font at its three sizes, the text styles, AppKit's interface
fonts), the family, the style and the size, with Font Panel… to hand over to the shared font panel. Every
change converts the field's fonts and sends its action once; in the action, convert each of your own fonts
with `convert(_:)`, the way a text view handles `changeFont(_:)`. The field answers the font panel while it
has the focus.

**Replaces**: a text field showing `font.displayName` with a Fonts… button calling `orderFrontFontPanel(_:)`;
`changeFont(_:)` overrides that convert a selection's fonts; `NSFontManager.shared.target` or
`setSelectedFont(_:isMultiple:)` set by hand; family and style pop-ups filled from `availableFontFamilies` /
`availableMembers(ofFontFamily:)` with a size field and stepper beside them.

```bash
rg -n -e 'orderFrontFontPanel' -e 'func changeFont' -e 'changeFont:' -e 'NSFontManager\.shared(FontManager)?\.(target|setSelectedFont)' \
   -e 'availableFontFamilies' -e 'availableMembers\(ofFontFamily' -e 'availableMembersOfFontFamily'
```

```swift
let fontField = NSFontTextField()
fontField.controlSize = .small
fontField.fontValues = selectedLabels.compactMap(\.font)   // one font, or one per selected object
fontField.target = self
fontField.action = #selector(fontFieldChanged(_:))

@objc func fontFieldChanged(_ sender: NSFontTextField) {
    for label in selectedLabels {
        label.font = sender.convert(label.font ?? .systemFont(ofSize: 13))
    }
}
```

`fontValue` reads and writes a single font. Setting the fonts sends no action. Objective-C: `fontValues`,
`-convertFont:`.

**Adopting**: replace the font display and its Fonts… button with the field, move the per-object font
changes into its action, and delete the `changeFont(_:)` override and the hand-built pop-ups.

## Text fields with a button inside — `NSButtonTextField` (0.22.0+)

A text field with one image button at its leading or trailing end. The button has its own target and
action; the text, drawn and edited, keeps clear of it, the pointer over it is an arrow, and VoiceOver sees
it as a button named by the image's accessibility description.

**Replaces**: an `NSButton` added as a subview of a text field or laid over it with constraints; an
`NSTextFieldCell` subclass shrinking `drawingRect(forBounds:)` or `titleRect(forBounds:)` to make room for an
image; cursor rects patched to leave the button an arrow.

```bash
rg -n -e 'NSTextFieldCell' -e 'drawingRect\(forBounds' -e 'titleRect\(forBounds' -e 'addSubview\(.*[Bb]utton' -e 'resetCursorRects'
```

```swift
let addressField = NSButtonTextField(string: "")
addressField.image = NSImage(systemSymbolName: "arrow.right.circle", accessibilityDescription: "Open")
addressField.imagePosition = .imageTrailing
addressField.buttonTarget = self
addressField.buttonAction = #selector(openAddress(_:))   // sent with the field as its sender
```

Objective-C: `image`, `imagePosition`, `buttonTarget`, `buttonAction`. Its cell, `NSButtonTextFieldCell`, is
public for cell-based tables and for subclasses that move the button (`imageRect(forBounds:)`).

**Adopting**: delete the overlaid button and the rect overrides, make the field an `NSButtonTextField` — in a
nib, setting the field's class is enough; its cell follows — and move the button's action to `buttonAction`.

## Number fields that drag and step — `NSStepperTextField` (0.22.0+)

The number field of Xcode's inspectors. Dragging the number left or right changes it by 1% of the value the
drag started from per point (100% with Option), clicking it edits it — typed arithmetic such as `2*8` is
evaluated — and − and + buttons inside the field step it, as do ⌘⌥↑ and ⌘⌥↓ while it has the focus. Every
change is clamped to the limits and sends the action, a drag on every event.

**Replaces**: an `NSTextField` with an `NSStepper` beside it, kept in step by hand or through a shared binding;
a `mouseDragged(with:)` override, an `NSPanGestureRecognizer` or a cursor rect turning a label into a scrubber;
an `NSNumberFormatter` subclass that evaluates arithmetic or adds a unit to the displayed number.

```bash
rg -n -e 'NSStepper\b' -e 'NSPanGestureRecognizer' -e 'resizeLeftRight' \
   -e 'func mouseDragged' -e 'NSExpression\(format' -e 'expressionWithFormat'
```

```swift
let rotationField = NSStepperTextField(frame: NSRect(x: 0, y: 0, width: 86, height: 19))
rotationField.controlSize = .small                 // also sets the monospaced-digit system font
rotationField.minValue = -360
rotationField.maxValue = 360                       // buttons step a hundredth of the range
rotationField.doubleValue = shape.rotation
rotationField.target = self
rotationField.action = #selector(rotationChanged(_:))
(rotationField.cell as? NSStepperTextFieldCell)?.suffix = "°"   // shown, not edited

@objc func rotationChanged(_ sender: NSStepperTextField) {
    shape.rotation = sender.doubleValue
}
```

`increment` fixes the step; `integerValues` rounds every value; `hasButtons` hides − and +. For a selection
whose values differ, set `objectValue = nil` and a placeholder, and `allowsUnsetValue` to let the user clear
it — the action then reads `objectValue` as `nil`. Objective-C: `minValue`, `maxValue`, `increment`,
`integerValues`, `allowsUnsetValue`, `hasButtons`; the cell's `prefix`, `suffix`.

**Adopting**: replace the field and its stepper with one `NSStepperTextField` — in a nib, set the field's
class; its cell follows and its formatter is kept — move both actions into the field's, and delete the drag
handling and the formatter subclass.

## Choosers in a popover — `NSNavigationPopoverController` (0.18.0+)

The searchable list Xcode's toolbar opens for its scheme and run destination: a transient popover with
a filter field on top that keeps the keyboard focus while Up Arrow, Down Arrow and Return work the
list. Rows carry icons, a key equivalent column and indentation, or are headers, separators and bold
headings that float as the list scrolls; footer rows sit under the list and are pinned to the bottom
when everything does not fit on the screen. Rows can arrive after the popover opened, with a spinner
by the filter field; a chosen row can keep the popover open with a spinner of its own while the work
finishes. Pressing on the anchor, dragging in and letting go chooses, as in a pop-up menu, and a row
can lead to more rows with a back button.

**Replaces**: an `NSTableView` and an `NSSearchField` in an `NSPopover` built by hand — the filtering,
the arrow keys forwarded from the field to the table, the hover selection, the sizing to the content;
an `NSMenu` with a search field in a custom `NSMenuItem.view`; a pop-up button whose menu is too long
to scan.

```bash
rg -n -e 'NSPopover' -e 'contentViewController' -e 'controlTextDidChange' -e 'doCommandBy' -e 'moveDown' -e 'NSMenuItem.*view'
```

```swift
let items = schemes.map { scheme -> NSNavigationPopoverItem in
    let item = NSNavigationPopoverItem(title: scheme.name)
    item.image = NSImage(systemSymbolName: "app", accessibilityDescription: nil)
    item.representedObject = scheme
    return item
}
let chooser = NSNavigationPopoverController(items: items, footerItems: [manageItem], title: "Filter")
chooser.delegate = self
chooser.resizingBehavior = [.grows, .shrinks, .keepsTopStable]   // follow the filter, top edge still
chooser.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY, animated: true)

func navigationPopoverController(_ controller: NSNavigationPopoverController, didSelect item: NSNavigationPopoverItem) -> Bool {
    select(item.representedObject as! Scheme)
    return true                                              // close
}
```

Filtering keeps the rows whose title contains the typed text, ignoring case; implement
`navigationPopoverController(_:filterStringDidChange:)` and set `filteredItems` to filter yourself. Grow
the list while it is open with `insertItems(_:at:animated:)` and `expectsMoreItems`; keep it open after a
choice with `indicateMoreTimeNeededForSelectedItem()`; show the rows a row leads to with
`pushItems(_:footerItems:title:animated:)`, with `hierarchyStyle = .pushNavigation` set before showing for
the back button. Objective-C: `-showRelativeToRect:ofView:preferredEdge:animated:`,
`-[NSNavigationPopoverControllerDelegate navigationPopoverController:didSelectItem:]`.

**Adopting**: delete the hand-built table, field and popover glue — the arrow-key forwarding, the
hover tracking area, the size computation — and turn the model objects into items.

## Object graphs — `NSObjectGridGraph` (0.15.0+)

The graph view of Xcode's Debug Memory Graph. One object, the pivot, sits in the middle; the objects
referencing it fan out to the left a generation at a time, the objects it references to the right,
joined by right-angle arrows. Several references between the same two objects become one line with a
count badge that lists them. Buttons beside each node expand or collapse its neighbors; the view
pans, zooms and gives VoiceOver every node and line.

**Replaces**: a custom `NSView` that lays nodes out in columns and draws arrows with `CAShapeLayer` or
`NSBezierPath`; a web view running a JavaScript graph library; an outline view standing in for a graph.

```bash
rg -n -e 'CAShapeLayer' -e 'graphviz' -e 'dagre' -e 'cytoscape' -e 'WKWebView' -e 'class \w*Graph\w*View'
```

```swift
// Describe the graph by identifier: nodes by NSObjectGridGraph.NodeIdentifier, a structure wrapping a 32-bit integer
// (NodeIdentifier(8), .rawValue, and .none for no node), references by NSObjectGridGraph.ReferenceIdentifier, which
// wraps a 64-bit integer the same way. The graph asks only for the part it shows.
final class ReferenceGraphViewController: NSViewController, NSObjectGridGraphDataSource, NSObjectGridGraphDelegate {
    private let graph = NSObjectGridGraph()
    private let store: ReferenceStore   // your model
    // One image object for every node that looks alike: the graph draws a texture of up to a megabyte for each image
    // object it is given, and NSImage(systemSymbolName:accessibilityDescription:) makes a new one on every call.
    private let objectIcon = NSImage(systemSymbolName: "shippingbox", accessibilityDescription: nil)

    init(store: ReferenceStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        graph.dataSource = self
        graph.delegate = self
        graph.gridCellSize = NSSize(width: 150, height: 100)   // Xcode's; the shorter side is 50 pt at zoom level 1
        view = graph
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        // The graph frames itself from its size when the pivot is set: set the first one once it has a size.
        if graph.pivotNodeIdentifier == .none && !graph.bounds.isEmpty {
            graph.setPivotNodeIdentifier(store.rootIdentifier, maintainingCoordinates: nil)
        }
    }

    func objectGridGraph(_ graph: NSObjectGridGraph,
                         enumerateIncomingReferencesForNode node: NSObjectGridGraph.NodeIdentifier,
                         using block: (NSObjectGridGraph.ReferenceIdentifier, NSObjectGridGraph.NodeIdentifier,
                                       NSObjectGridGraph.NodeIdentifier, Double, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop: ObjCBool = false
        for edge in store.edges(into: node) where !stop.boolValue {
            block(edge.identifier, edge.source, node, 0, &stop)
        }
    }

    func objectGridGraph(_ graph: NSObjectGridGraph,
                         enumerateOutgoingReferencesForNode node: NSObjectGridGraph.NodeIdentifier,
                         using block: (NSObjectGridGraph.ReferenceIdentifier, NSObjectGridGraph.NodeIdentifier,
                                       NSObjectGridGraph.NodeIdentifier, Double, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop: ObjCBool = false
        for edge in store.edges(outOf: node) where !stop.boolValue {
            block(edge.identifier, node, edge.destination, 0, &stop)
        }
    }

    func objectGridGraph(_ graph: NSObjectGridGraph, willDisplay node: any NSObjectGridNode) {
        node.label = store.typeName(of: node.identifier)
        node.icon = objectIcon   // a symbol takes the label color
    }

    func objectGridGraph(_ graph: NSObjectGridGraph, willDisplay reference: any NSObjectGridReference) {
        reference.label = store.name(of: reference.identifier)
        reference.style = store.isWeak(reference.identifier) ? .light : .default
    }
}
```

The graph keeps no copy of your data: it asks again whenever it lays a node's neighbors out, so the
answers must stay the same until you set the pivot again — which is also how you show changed data
(`setPivotNodeIdentifier(graph.pivotNodeIdentifier, maintainingCoordinates: graph.selectedNode)` keeps
the selected node where it is). A double click makes a node the pivot, keeping it in place; implement
`objectGridGraph(_:didDoubleClick:)` to do something else. Other delegate methods: `didClick` /
`didCommandClick` for nodes and references, `contextMenuFor`, and two to hide the pivot frame and the
arrows pointing at an off-screen selection. Group nodes — Xcode's reference cycles — come from the
data source's `memberNodeCountForGroupNode` and `enumerateMemberNodesOfGroupNode`; report every reference
between a member and an object outside the group as a reference of the group's identifier, at both ends,
and only the references among members under the members' identifiers — the graph does not gather a group's
references from its members.

`layoutMode = .exploration` shows only some neighbors of an expanded node — the referrers on a path to
a root, and the first referenced nodes in your order — and turns the buttons beside a node into a
popover that lists every neighbor with a checkbox. Give it details through
`objectGridGraph(_:neighborDetailsForNodesWithIncomingEdges:toNode:)` and its outgoing twin (objects
adopting `NSObjectGridNeighborDetails`: `identifier`, optional `isOnPathToRoot` and `title`), and
columns through `objectGridGraph(_:filteringTableColumnsFor:showsIncomingEdges:)` — `NSTableColumn`s
whose `identifier` is a key path into your details.

Objective-C: `-objectGridGraph:enumerateIncomingReferencesForNode:usingBlock:`,
`-objectGridGraph:willDisplayNode:`, `-setPivotNodeIdentifier:maintainingCoordinates:`,
`NSObjectGridNodeIdentifierNone`.

**Adopting**: keep the model, drop the layout and drawing code; implement the two enumeration methods
and the two `willDisplay` methods, then set a pivot.

### Panning, zooming and shortcuts — `interactionConfiguration` (0.16.0+)

By default the graph behaves as Xcode's: two fingers on a trackpad pan, a mouse's scroll wheel zooms,
Shift makes scrolling zoom, pinching zooms, dragging pans, and the keyboard does nothing.
`interactionConfiguration` — a value type in Swift, so assigning through the property writes back —
changes each of these and adds keyboard shortcuts:

```swift
// Scrolling pans with a mouse too; Command and scroll zooms, as in a design tool.
graph.interactionConfiguration.scrollWheelAction = .pan
graph.interactionConfiguration.zoomingScrollModifierFlags = .command
graph.interactionConfiguration.zoomInShortcut = NSObjectGridGraph.KeyboardShortcut(keyEquivalent: "=", modifierFlags: .command)
graph.interactionConfiguration.zoomToFitShortcut = NSObjectGridGraph.KeyboardShortcut(keyEquivalent: "9", modifierFlags: .command)
graph.interactionConfiguration.returnToHomePivotShortcut = NSObjectGridGraph.KeyboardShortcut(keyEquivalent: "h", modifierFlags: [.command, .shift])
graph.interactionConfiguration.arrowKeyPanDistance = 40

graph.zoomToFit()          // every shown node in view, zooming in no further than the actual size
graph.returnToHomePivot()  // back to where you last laid the graph out afresh, framed as setting it did
```

The home pivot moves only when you lay the graph out afresh around another node —
`setPivotNodeIdentifier(_:maintainingCoordinates: nil)`. Setting the current pivot again (new data, a
`layoutMode` change) and moving while keeping a node in place (a "Focus on" menu item, like a double
click) leave it where it was.

Also there: `gestureScrollAction`, `panningScrollModifierFlags`, `scrollWheelLineScroll` (points per
line a wheel pans), `scrollZoomSensitivity`, `reversesScrollZoomDirection`, `allowsMagnification`,
`panningButtonMask`, `zoomOutShortcut`, `actualSizeShortcut`; `.none` as a scroll action passes the
scroll up the responder chain. Shortcuts match as menu key equivalents do and work only while the
graph is first responder: with any keyboard control configured, the graph takes the focus when
clicked and draws a focus ring (turn it off with `focusRingType = .none`); with none, it never takes
the focus, as Xcode's does.

**Replaces**: a `scrollWheel(with:)` override or local event monitor rewriting the graph's scroll
events; hidden menu items or a `keyDown(with:)` override sending zoom commands to the graph.

### Top to bottom — `layoutOrientation` (0.17.0+)

`layoutOrientation = .vertical` lays the graph out from the top down: the referrers in rows above the
pivot, the objects it references in rows below, each generation left to right in your order. Lines
leave a node under its label and come into the next one at the top of its icon. The default,
`.horizontal`, is Xcode's.

```swift
graph.gridCellSize = NSSize(width: 140, height: 175)   // taller than wide: a label and the line under it
graph.layoutOrientation = .vertical
```

`gridCellSize` still means the distance between columns × the distance between rows, so give a
vertical graph cells taller than wide: with Xcode's 150 × 100 the rows of a zoomed-out graph stand 6
points apart. Labels show in a vertical graph once rows are 100 points apart, against 70 across.
Changing the orientation lays the graph out again around the pivot, animated; what is expanded, the
selection, the home pivot and the zoom stay.

**Replaces**: a rotated layer or view turning a graph on its side; a hand-drawn tree or org chart
view for a top-down layout next to the graph.

### Expand and collapse everything — `expandAll(_:)`, `collapseAll(_:)` (0.17.0+)

`expandAll(.referencedNodes)` expands the objects the pivot references, then the ones they
reference, a generation at a time, until every object reachable that way is shown.
`collapseAll(.referencedNodes)` goes back to the pivot's own neighbors, each collapsed. Pass
`.referrers` for the other side, or both.

```swift
expandAllButton.addAction(NSAction { [weak self] _ in self?.graph.expandAll(.referencedNodes) })
collapseAllButton.addAction(NSAction { [weak self] _ in self?.graph.collapseAll(.referencedNodes) })
```

The graph is a tree drawn from the pivot, so expanding nodes one by one shows an object referenced
from several shown objects under each of them. Expanding all shows every object once instead, in its
place nearest the pivot, and leaves it off — with the line to it — under the other objects
referencing it: 600 libraries with 7,000 links between them show 600 nodes rather than 7,000, and
cycles end. An object whose neighbors are all shown elsewhere stays collapsed; one whose neighbors
are partly shown elsewhere shows the rest, and its button then opens the neighbor filtering popover
to add the others, as every node's does in exploration mode — Option-click collapses it. The view
stays where it is; call `zoomToFit()` to see the whole graph. In exploration mode each node shows,
of the neighbors its button shows at first, those shown nowhere else.

Thousands of nodes — a graph expanded by hand, or one with that many objects — stay responsive as
long as the icons are shared image objects (see the sample above). The icon set in `willDisplay`
is drawn once for all the places of a node; an image object made anew for every node is drawn once
for each.

**Replaces**: walking your model to expand the graph's nodes one at a time; an outline view standing
in for a graph to get Expand All.

## Node graphs — `NSNodeGraphView` (0.30.0+)

An editable node graph. Nodes carry input and output ports, and connections run from an output to an input; the
user selects nodes by clicking or dragging out a rectangle, drags them around, drags from a port to connect or
reconnect, deletes, and groups nodes under a comment whose title bar carries them along. Zoomed out below
`overviewMagnification` (0.5 by default) the graph draws a simplified overview, so a thousand nodes scroll and zoom
smoothly. The graph draws each node itself — title bar, icon, port rows and dots — and shows a view of yours inside
it when you give one. It scrolls on an `NSCanvasClipView` and pans and zooms with an `NSCanvasNavigationInteraction`
(see Infinite canvases above), and gives VoiceOver every node and port. For a read-only graph of references laid out
for you, use `NSObjectGridGraph` instead.

You describe the whole graph with a snapshot keyed by identifier, and the graph reports back in two ways. A
**gesture edit** — moving nodes or comments, resizing a comment, connecting or reconnecting, renaming a comment — is
already shown when the delegate hears of it, once per gesture: record it in your model and register one undo. A
**command** — Delete, the primary action (double-click or Return), a double-click on the background, a new
connection released over empty space — changes nothing in the view: change your model, then apply a new snapshot.

**Replaces**: an `NSView` subclass per node with a view per port dot and a text field per label; connections drawn
with `CAShapeLayer` or `NSBezierPath` and recomputed whenever a node moves; `mouseDown` / `mouseDragged` overrides for
moving nodes, dragging wires out of ports and rubber-band selection; hand-written hit testing against port rectangles;
a huge document view with hand-written zoom; a web view running a JavaScript node editor.

```bash
rg -n -e 'CAShapeLayer' -e 'class \w*(Node|Patch|Port|Wire|Connection)\w*View' -e 'rubberBand|rubber_band' \
      -e 'mouseDragged' -e 'NSBezierPath\(\).*curve'
```

```swift
import AppKit
import AppKitPlus

final class ShaderGraphViewController: NSViewController, NSNodeGraphViewDelegate {
    private let graphView = NSNodeGraphView()
    private var graph: ShaderGraph   // your model: nodes, positions, connections

    init(graph: ShaderGraph) {
        self.graph = graph
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        graphView.delegate = self
        graphView.setAccessibilityLabel("Shader graph")
        // Make a registration once and keep it: a registration made inside the provider reuses nothing.
        let registration = NSNodeGraphView.NodeRegistration<NSNodeGraphNodeView> { [weak self] nodeView, identifier in
            guard let node = self?.graph.node(identifier) else { return }
            nodeView.title = node.title
            nodeView.image = NSImage(systemSymbolName: node.symbolName, accessibilityDescription: nil)
            for port in node.inputs + node.outputs {
                nodeView.setTitle(port.title, forPortWithIdentifier: port.identifier)
                nodeView.setColor(port.valueType.color, forPortWithIdentifier: port.identifier)
            }
            nodeView.contentView = node.makeEditorView()   // optional: a slider, a colour well, a preview
        }
        graphView.nodeProvider = { graphView, identifier in
            graphView.dequeueConfiguredReusableNode(using: registration, for: identifier)
        }
        view = graphView
        graphView.apply(graph.snapshot, animatingDifferences: false)
    }

    // Gesture edits: the view already shows them. Record them and register one undo.
    func nodeGraphView(_ graphView: NSNodeGraphView, didMoveNodesWithIdentifiers nodeIdentifiers: [NSNodeGraphView.NodeIdentifier],
                       commentIdentifiers: [NSNodeGraphView.CommentIdentifier]) {
        commitEdit(named: "Move") { graph in
            for identifier in nodeIdentifiers {
                graph.setPosition(graphView.positionOfNode(withIdentifier: identifier), ofNode: identifier)
            }
            for identifier in commentIdentifiers {
                graph.setFrame(graphView.frameOfComment(withIdentifier: identifier), ofComment: identifier)
            }
        }
    }

    func nodeGraphView(_ graphView: NSNodeGraphView, didChangeConnectionsByAdding addedConnections: [NSNodeGraphConnection],
                       removing removedConnections: [NSNodeGraphConnection]) {
        commitEdit(named: addedConnections.isEmpty ? "Disconnect" : "Connect") { graph in
            graph.deleteConnections(removedConnections)
            graph.addConnections(addedConnections)
        }
    }

    func nodeGraphView(_ graphView: NSNodeGraphView, canConnect outputPort: NSNodeGraphPort, to inputPort: NSNodeGraphPort) -> Bool {
        graph.valueType(of: outputPort) == graph.valueType(of: inputPort)
    }

    // Commands: the view changed nothing. Change the model, then apply the new snapshot.
    func nodeGraphView(_ graphView: NSNodeGraphView, didRequestDeletionOfNodes nodeIdentifiers: [NSNodeGraphView.NodeIdentifier],
                       comments commentIdentifiers: [NSNodeGraphView.CommentIdentifier], connections: [NSNodeGraphConnection]) {
        commitEdit(named: "Delete", appliesSnapshot: true) { graph in
            graph.deleteConnections(connections)
            graph.deleteComments(commentIdentifiers)
            graph.deleteNodes(nodeIdentifiers)
        }
    }

    private func commitEdit(named name: String, appliesSnapshot: Bool = false, _ change: (inout ShaderGraph) -> Void) {
        let previousGraph = graph
        change(&graph)
        if appliesSnapshot { graphView.apply(graph.snapshot) }
        registerUndo(restoring: previousGraph, named: name)
    }

    private func registerUndo(restoring previousGraph: ShaderGraph, named name: String) {
        undoManager?.registerUndo(withTarget: self) { controller in
            let replacedGraph = controller.graph
            controller.graph = previousGraph
            controller.graphView.apply(previousGraph.snapshot)
            controller.registerUndo(restoring: replacedGraph, named: name)   // redo
        }
        undoManager?.setActionName(name)
    }
}

extension ShaderGraph {
    // NSNodeGraphView.NodeIdentifier, PortIdentifier and CommentIdentifier wrap strings: NodeIdentifier(uuid.uuidString).
    var snapshot: NSNodeGraphSnapshot {
        var snapshot = NSNodeGraphSnapshot()
        for node in nodes {
            snapshot.appendNode(node.identifier, at: node.position,
                                inputs: node.inputs.map(\.identifier), outputs: node.outputs.map(\.identifier))
        }
        snapshot.addConnections(wires.map { wire in
            NSNodeGraphConnection(from: .output(wire.sourcePort, of: wire.sourceNode),
                                  to: .input(wire.destinationPort, of: wire.destinationNode))
        })
        snapshot.appendComments(comments)   // NSNodeGraphComment(identifier:frame:title:color:)
        return snapshot
    }
}
```

Points, frames and positions are in graph coordinates: those of `graphView.canvasView`, flipped, with a node's
position at the top-left corner of its frame. Convert with `convert(_:from:)` against `canvasView`, and anchor a
popover — a node picker opened from `nodeGraphView(_:connectionFrom:didEndAt:)`, say — to it. Applying a snapshot
compares it with the one shown by identifier: a node whose position alone changed moves without being configured
again; call `reconfigureNodes(_:)` on the snapshot to run the registration's handler again when a node's look
changes. A snapshot that names a missing node or port raises (in Swift, a precondition failure) and applies nothing.

The selection is the view's, not the snapshot's: `selectedNodeIdentifiers`, `selectedCommentIdentifiers` and
`selectedConnections` are settable, and `nodeGraphViewSelectionDidChange(_:)` reports every change. The context menu
methods — `menuForNodeWithIdentifier`, `menuFor` a connection, `menuForCommentWithIdentifier`, `menuForBackgroundAt` —
are asked on a secondary click; the graph selects what was clicked before the menu's items are validated, so a Delete
item aimed at the first responder (`#selector(NSNodeGraphView.delete(_:))`) deletes it. `isEditable = false` turns
off every edit and Delete but keeps selection, navigation, menus, the primary action and background double-clicks.

Also: `connectionStyle` (`.curved` or `.straight`; `.orthogonal` is below), `gridSize` (no snapping by default),
`allowsMultipleConnectionsPerInput` (by default a new connection replaces the input's old one, reported in the same
callback), `overviewMagnification` and key-value observable `showingOverview`, `magnification` with its limits,
`zoomToFit(_:)`, `zoomToFitNodes(withIdentifiers:animated:)`, `scrollToNodes(withIdentifiers:animated:)`,
`location(of:)` for a port, `nodeIdentifier(at:)`, and the delegate's `colorFor` a connection. Space-drag,
middle-button drag, Z and Command-scroll come from `navigationInteraction`; turn one off with its `enabledInputs`.
A node view keeps no state of its own between uses — the graph reuses node views as they scroll in and out, so keep
values in your model and set them in the handler; the content view leaves and rejoins the window as that happens.
Subclass `NSNodeGraphNodeView` and override `draw(_:)` to draw nodes differently; the overview uses the standard
drawing.

Objective-C: `+[NSNodeGraphNodeRegistration registrationWithNodeClass:configurationHandler:]`,
`-dequeueConfiguredReusableNodeWithRegistration:forNodeIdentifier:`, `-applySnapshot:animatingDifferences:`,
`-appendNodeWithIdentifier:position:inputPortIdentifiers:outputPortIdentifiers:`,
`+[NSNodeGraphPort outputPortWithIdentifier:ofNodeWithIdentifier:]`, `-[NSNodeGraphConnection initWithSourcePort:destinationPort:]`,
`-nodeGraphView:didChangeConnectionsByAdding:removing:`, `-nodeGraphView:canConnectPort:toPort:`,
`-nodeGraphView:didRequestDeletionOfNodes:comments:connections:`.

**Adopting**: keep your model and give each node, port and comment a stable string identifier; build a snapshot from
the model and apply it after every change you make yourself. Delete the node and port views, the connection layers,
the mouse overrides, the hit testing, the rubber band and the zoom code; move undo registration into the delegate's
gesture-edit callbacks, and point the Delete menu item at the first responder.

### Orthogonal and dashed connections — `.orthogonal`, `isDashedConnection` (0.31.0+)

`connectionStyle = .orthogonal` draws connections as horizontal and vertical segments joined by rounded corners, the
way circuit diagrams are drawn. A connection running right turns halfway across; one running back to the left leaves
its output to the right, passes through the gap between the two nodes — or below both when they overlap vertically —
and enters its input from the left, so it never crosses either node. Connections are hit and selected in the shape they
are drawn in, and the connection the user is drawing takes the same style.

Return `true` from `nodeGraphView(_:isDashedConnection:)` to draw a connection dashed, in any style: a feedback loop, a
connection that carries no value yet. The graph asks right after `nodeGraphView(_:colorFor:)`, when a snapshot is
applied and when the user's editing changes the connections, so apply the snapshot again to change the answer.

```swift
graphView.connectionStyle = .orthogonal

func nodeGraphView(_ graphView: NSNodeGraphView, isDashedConnection connection: NSNodeGraphConnection) -> Bool {
    graph.isFeedback(connection)
}
```

**Replaces**: a routing pass that places elbow points for each wire; a second shape layer per wire to dash it.

Objective-C: `NSNodeGraphConnectionStyleOrthogonal`, `-nodeGraphView:isDashedConnection:`.

### Running, failed and disabled nodes — `setState(_:forNodesWithIdentifiers:)` (0.31.0+)

A node state shows what a running graph is doing without changing the snapshot. `.active` draws a flowing dashed green
ring around the node (the dashes stand still under Reduce Motion), `.failed` a red ring and a warning triangle in its title bar,
`.disabled` — disabled or bypassed — the whole node at half opacity with stripes over its body. The flags combine: a
node both active and failed has a flowing red ring. The overview draws the rings and the disabled look too.

```swift
graphView.setState(.active, forNodesWithIdentifiers: executingNodes)
graphView.setState([], forNodesWithIdentifiers: finishedNodes)
graphView.setState(graphView.stateOfNode(withIdentifier: mix).union(.failed), forNodesWithIdentifiers: [mix])
```

`setState(_:forNodesWithIdentifiers:)` replaces every flag the nodes had. It configures and measures nothing again,
so call it as often as the graph runs — many times a second. A node keeps its state across applied snapshots while it
is in them; a node a snapshot removes loses it. Each node view reports its state as `state`, key-value observable, to
change the content view along with it — disable a disabled node's controls, show progress while it runs. VoiceOver
reads the state as the node's value.

**Replaces**: reconfiguring nodes or applying a snapshot to change a border colour while the graph runs; a timer that
redraws nodes to animate a marching-ants border.

Objective-C: `-setState:forNodesWithIdentifiers:`, `-stateOfNodeWithIdentifier:`, `NSNodeGraphNodeStateActive`,
`NSNodeGraphNodeStateFailed`, `NSNodeGraphNodeStateDisabled`, `-[NSNodeGraphNodeView state]`.

### Port hover and value inspectors — `hoveredPort`, `viewControllerForInspecting` (0.31.0+)

While the pointer rests on a port, `hoveredPort` (key-value observable) names it and the graph draws the port's
connections above the nodes, opaque and in their own colours, with a ring at each end — so a connection running under
other nodes can be followed to where it goes. Hovering changes neither the selection nor the snapshot, and no port is
hovered while a drag the drop delegate takes part in is over the graph.

Give a port a value inspector by returning a view controller from `nodeGraphView(_:viewControllerForInspecting:)`.
Resting the pointer on the port for half a second shows its view in a popover beside the port's dot, under a header
naming the port; the popover closes once the pointer has left both the port and the popover, and on a click
elsewhere, Escape, a scroll or a zoom. The header's pin button, Keep Open, moves the same controller into a floating
panel titled "node — port" that stays open until the user closes it, a snapshot removes the port, or the graph leaves
its window. Your controller shows the value and keeps it up
to date; the graph never reads it, and holds the controller only while the popover or panel shows.

```swift
func nodeGraphView(_ graphView: NSNodeGraphView, viewControllerForInspecting port: NSNodeGraphPort) -> NSViewController? {
    guard port.direction == .output, graph.hasValue(at: port) else { return nil }
    return PortValueViewController(model: graph, port: port)   // shows and refreshes the value itself
}
```

`showInspector(for:)` opens the same popover without the pointer — from a node's context menu, say — and it stays
until the user clicks elsewhere or presses Escape. A port with an inspector offers a Show Value accessibility action
that does the same.

**Replaces**: a tracking area per port dot; an `NSPopover` anchored to a port by hand with a hover timer;
`popoverShouldDetach(_:)` and `detachableWindow(for:)` for an inspector that can be kept open.

Objective-C: `hoveredPort`, `-showInspectorForPort:`, `-nodeGraphView:viewControllerForInspectingPort:`.

### Drops onto the canvas — `dropDelegate` (0.31.0+)

Set a `dropDelegate` and files, images, text, or rows dragged from a node library land on the graph, the same way a
table or collection view takes drops (see Collection view drag and drop above). Setting it registers the common
dragged types (strings, URLs, file URLs, TIFF, PNG, file promises); register any other on `canvasView` with
`registerForDraggedTypes(_:)`. While the drag moves, the delegate gets the pointer in graph coordinates and the topmost
node under it, and proposes an operation and an intent: `.atLocation` drops at the pointer — a new node there —,
`.intoNode` drops into the node under the pointer, which the graph rings in the accent colour, and `.unspecified`
shows nothing. On the drop, the coordinator carries the items, the `location` and, for `.intoNode`, the
`destinationNodeIdentifier`; change your model and apply a snapshot — the graph changes nothing itself.

```swift
graphView.dropDelegate = self
graphView.canvasView.registerForDraggedTypes([.color]) // colors are not among the default types

func nodeGraphView(_ graphView: NSNodeGraphView, dropSessionDidUpdate session: any NSDropSession,
                   at point: NSPoint, nodeIdentifier: NSNodeGraphView.NodeIdentifier?) -> NSNodeGraphViewDropProposal {
    if session.canLoadObjects(ofClass: NSColor.self), let nodeIdentifier, graph.acceptsColor(nodeIdentifier) {
        return NSNodeGraphViewDropProposal(operation: .copy, intent: .intoNode)
    }
    return NSNodeGraphViewDropProposal(operation: .copy, intent: .atLocation)
}

func nodeGraphView(_ graphView: NSNodeGraphView, performDropWith coordinator: any NSNodeGraphViewDropCoordinator) {
    guard let item = coordinator.items.first else { return }
    if let destination = coordinator.destinationNodeIdentifier {
        _ = coordinator.session.loadObjects(ofClass: NSColor.self) { colors in
            if let color = colors.first as? NSColor { self.setColor(color, of: destination) }
        }
        coordinator.drop(item, intoNode: destination)
    } else {
        let addedNode = addNode(for: item, at: coordinator.location)   // changes the model and applies a snapshot
        coordinator.drop(item, intoNode: addedNode)
    }
}
```

Without `dropSessionDidUpdate`, a drag from the graph itself is refused and any other is copied `.atLocation`.
`canHandle`, `dropSessionDidEnter`, `dropSessionDidExit` and `dropSessionDidEnd` are optional, as on a collection
view. Dragging near an edge of the visible area scrolls the canvas, and `hasActiveDrop` says whether a drag the
delegate takes part in is over the graph.

**Replaces**: `registerForDraggedTypes(_:)` on a node editor's document view with `draggingEntered(_:)` /
`performDragOperation(_:)` overrides; converting the drop point into the graph's coordinates and finding the node
under it by hand.

Objective-C: `dropDelegate`, `hasActiveDrop`, `-nodeGraphView:dropSessionDidUpdate:atPoint:nodeIdentifier:`,
`-nodeGraphView:performDropWithCoordinator:`, `-[NSNodeGraphViewDropProposal initWithDropOperation:intent:]`,
`-dropItem:intoNodeWithIdentifier:`, `-dropItem:toTarget:`.

## Backtraces — `NSBacktraceView` (0.32.0+)

The calls of one or more threads, the way Xcode's organizer shows a crash: one line per call with an icon for its
library, the call that failed on a coloured background, and library code folded away behind dashed lines. It shows
whatever has a stack: a crash report, a sample, a paused process.

**Replaces**: a table, an outline or a monospaced text view that lists the frames of a thread; code that filters out
system libraries; a button in every row that opens the source.

```bash
rg -n -i -e 'callStackSymbols' -e 'stackFrame|backtrace' -g '*View*.{swift,m}'
```

```swift
let backtraceView = NSBacktraceView(frame: .zero)          // scrolls by itself; no scroll view around it
backtraceView.delegate = self
backtraceView.foldsLibraryFrames = true

backtraceView.threads = report.threads.map { thread in
    NSBacktraceThread(id: "\(report.id)#\(thread.index)", title: "Thread \(thread.index) Crashed", frames: thread.calls.map { call in
        var frame = NSBacktraceFrame(title: call.functionName, libraryName: call.libraryName)
        frame.libraryPath = call.libraryPath               // decides the icon
        frame.sourceDescription = "Loader.swift:41"
        frame.isUserCode = call.isInApp                    // darker, and never folded away
        frame.isSymbolicated = call.hasName
        frame.isBlamed = call.isWhereItFailed
        frame.isOpenable = call.hasSource                  // an arrow while the mouse is over the row
        return frame
    }, isInitiallyExpanded: thread.isCrashed)
}

func backtraceView(_ backtraceView: NSBacktraceView, openFrameAt indexPath: IndexPath) {
    open(report.threads[indexPath.section].calls[indexPath.item])
}
```

Set `threads` again whenever something changed. Threads that keep their `id` stay open or closed, and the selection
and what is on screen stay too; with other identifiers throughout, the view starts at the top. When calls may be
inserted before others — inlined functions found later, a thread that was sampled again — give each frame an
`identifier` as well; without one, a call is known by its position. The number before a call
is its position in `frames`, and the index path the delegate gets has that number too, also while calls are folded.
Return opens the selected call, and Copy puts the selected rows on the pasteboard — the row of a thread stands for all
of its calls. `backtraceView(_:menuForFrameAt:)` makes the context menu.
Objective-C: `-[NSBacktraceFrame initWithTitle:libraryName:]`, `-[NSBacktraceThread initWithIdentifier:title:frames:]`,
`-backtraceView:openFrameAtIndexPath:`.

**Adopting**: delete the table, its cells and the code that filters frames; map your frames to `NSBacktraceFrame` in one
place, and open the source from the delegate method.

## Rows of calls — `NSBacktraceFrameContentConfiguration` (0.33.0+)

The line `NSBacktraceView` shows a call in, for a table or an outline of your own: the callers of a function, the
results of a search, anything that is a list of calls and not a whole backtrace. Only the name is required; an icon, a
number, a library before the name, a dimmed text after it and an arrow that appears under the pointer are there when you
give them, and take no room when you do not.

**Replaces**: a cell view of an image view and labels with constraints; `NSListContentConfiguration` with two lines per
call; an "open" button in every row; a tracking area per row.

```swift
private lazy var cellRegistration = NSTableView.CellRegistration<NSBacktraceFrameCellView, Caller> { [unowned self] cell, _, row, caller in
    var configuration = NSBacktraceFrameContentConfiguration(text: caller.name)
    configuration.icon = icon(forLibraryAt: caller.libraryPath)      // make each once and give out the same object
    configuration.reservesIconSpace = true                            // rows without an icon stay aligned
    configuration.number = row
    configuration.largestNumber = callers.count - 1                   // the same in every row: the width of the column
    configuration.secondaryText = caller.isInThisLibrary ? nil : caller.libraryName
    configuration.prominence = caller.isRuntimeCall ? .reduced : .standard
    configuration.openHandler = { [unowned self] in open(caller) }
    cell.configuration = configuration
}

tableView.rowHeight = NSBacktraceFrameContentConfiguration.standardRowHeight
```

`NSBacktraceFrameCellView` is the cell view for long lists. In a short one any host will do:
`cell.contentConfiguration = configuration`. Both follow the selection and the pointer by themselves; the double click,
Return and typing to select a row (`tableView(_:typeSelectStringFor:row:)`) stay with your table.

While results are still coming in, do not reload the table for each batch: `reloadData()` makes every visible cell view
anew. Give the ones that are there their new content instead:

```swift
tableView.noteNumberOfRowsChanged()
tableView.reconfigureRows(at: IndexSet(integersIn: Range(tableView.rows(in: tableView.visibleRect))!))
```

A name that is cut off shows whole in a tool tip. To give the cell view a `toolTip` of its own, set
`showsExpansionTextWhenTruncated` to `false`. Objective-C: `-[NSBacktraceFrameContentConfiguration initWithText:]`.

## Dependency maps — `NSDependencyMapView` (0.31.0+)

A read-only map of nested items that depend on each other: the modules, folders and files of a code base, the
packages of a product, the parts of a build. Each item is a box inside the box of the item that holds it, the boxes of
one container share it by weight, and an arrow leads from each box to those beside it that it depends on. The items of a
container are in the order of their dependencies, so most arrows run down or to the right; dependencies in a cycle are
red. The map fills the view, showing as many levels as there is room for, and lays itself out again at every size. It
follows the mouse, selects one item by click or arrow key, slides from one state to the next and gives VoiceOver every
box.

You describe the items with a snapshot keyed by identifier, and a content provider gives the title, image and
colours of the boxes that are shown. A dependency may join any two items; the map draws it between the two boxes
that hold them in the innermost container they share. For a graph the user edits, use `NSNodeGraphView`; for the
references around one object, `NSObjectGridGraph`; for basic blocks, `NSControlFlowGraphView`.

**Replaces**: a treemap view that divides its bounds by hand and fills rectangles in `draw(_:)`; an architecture or
dependency diagram made of a SwiftUI `Canvas` or `GeometryReader` boxes with `Path` arrows; Graphviz clusters or a
JavaScript treemap or graph library in a web view.

```bash
rg -n -i -e 'treemap' -e 'squarif' -e 'dependency(Graph|Diagram|Map)View' -e 'architectureView' -e 'subgraph cluster' \
      -e 'd3\.(treemap|hierarchy)'
```

```swift
import AppKit
import AppKitPlus

final class ArchitectureViewController: NSViewController, NSDependencyMapViewDelegate {
    private let mapView = NSDependencyMapView()
    private var project: Project   // your model: modules, files, what imports what
    // What the map shows, to look things up in; mapView.snapshot() copies all of it each time.
    private var snapshot: NSDependencyMapSnapshot

    init(project: Project) {
        self.project = project
        snapshot = project.makeSnapshot()
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        mapView.delegate = self
        mapView.setAccessibilityLabel("Architecture")
        // Asked once for each box when it is first shown.
        mapView.contentProvider = { [weak self] _, item in
            guard let entry = self?.project.entry(item) else { return .init(title: item.rawValue) }
            return .init(title: entry.name,
                         image: NSImage(systemSymbolName: entry.isFolder ? "folder.fill" : "swift", accessibilityDescription: nil),
                         imageTintColor: entry.isFolder ? .systemBlue : nil,
                         titleFontDesign: entry.isFolder ? .default : .monospaced)
        }
        view = mapView
        mapView.apply(snapshot, animatingDifferences: false)
    }

    func projectDidChange(to project: Project) {
        self.project = project
        snapshot = project.makeSnapshot()   // first: the delegate may be called while it is applied
        mapView.apply(snapshot)   // boxes that are in both slide, the others fade
    }

    // A double-click or Return: fill the map with what is inside the item.
    func dependencyMapView(_ dependencyMapView: NSDependencyMapView,
                           performPrimaryActionForItemWithIdentifier identifier: NSDependencyMapView.ItemIdentifier) {
        guard !snapshot.children(of: identifier).isEmpty else { return }
        dependencyMapView.setDisplayedItemIdentifier(identifier, animated: true)
    }

    func dependencyMapViewSelectionDidChange(_ dependencyMapView: NSDependencyMapView) {
        showDetails(of: dependencyMapView.selectedItemIdentifier)
    }

    // The path to the box under the mouse, nil once it is over none.
    func dependencyMapView(_ dependencyMapView: NSDependencyMapView,
                           mouseDidMoveOverItemWithIdentifier identifier: NSDependencyMapView.ItemIdentifier?) {
        showPath(identifier.map { snapshot.ancestors(of: $0) + [$0] } ?? [])
    }

    // While the user types, what does not match fades and every box stays where it is; on Return what is left fills the map.
    func search(for text: String, isTyping: Bool) {
        let matches = project.items(matching: text)   // Set<NSDependencyMapView.ItemIdentifier>
        mapView.highlightedItemIdentifiers = text.isEmpty ? [] : matches
        mapView.setVisibleItemIdentifiers(text.isEmpty ? nil : matches, reservingSpaceForHiddenItems: isTyping, animated: true)
    }
}

extension Project {
    // NSDependencyMapView.ItemIdentifier wraps a string: ItemIdentifier(file.path).
    func makeSnapshot() -> NSDependencyMapSnapshot {
        var snapshot = NSDependencyMapSnapshot()
        for module in modules {
            snapshot.append([module.identifier])
            for file in module.files {
                snapshot.append(file.identifier, weight: Double(file.numberOfLines), to: module.identifier)
            }
        }
        for reference in references {   // once every item is in
            snapshot.addDependency(from: reference.source, to: reference.destination)
        }
        return snapshot
    }
}
```

An item without a weight weighs what its children do together, or 1 when it has none; a container may be given a weight
of its own. `NSDependencyMapSnapshot` is a `Sendable` value, so build a large one off the main thread and apply it on
it. When an item's title, image or colours change, mark it with `reconfigure(_:)` on the snapshot you apply next.
`fillColor` in the content replaces the grey of one box.

`displayedItemIdentifier` is the item whose children fill the map, `nil` for the top level; set it to lead back out, from a
path control for instance. It is key-value observable, as are `selectedItemIdentifier`, `hoveredItemIdentifier` and
`contentFits`. `contentFits` turns `false` when not even the outermost boxes fit: show an `NSContentUnavailableView` over the
map then. Give the view a `menu` for a context menu, and let its actions apply to `clickedItemIdentifier`; asking for it
leaves the selection alone.

Also: `omitsRedundantDependencies` (`true`: no arrow from A to C when one leads from A to B and one from B to C),
`rectOfItem(_:)` to anchor a popover, `itemIdentifier(at:)`, `showsChildren(of:)`, `backgroundColor`, and
`directionalLayoutMargins` for the space around the map.

Objective-C: `NSDependencyMapSnapshot` with `-appendItemsWithIdentifiers:toItemWithIdentifier:`,
`-setWeight:ofItemWithIdentifier:`, `-addDependencyFromItemWithIdentifier:toItemWithIdentifier:`,
`-ancestorIdentifiersOfItemWithIdentifier:`, `-reconfigureItemsWithIdentifiers:`;
`-[NSDependencyMapItemContent initWithTitle:image:]`, returned from the `contentProvider` block;
`-applySnapshot:animatingDifferences:completion:`, `-setDisplayedItemIdentifier:animated:`,
`-setVisibleItemIdentifiers:reservingSpaceForHiddenItems:animated:`, `-rectOfItemWithIdentifier:`,
`-itemIdentifierAtPoint:`; the delegate's `-dependencyMapView:performPrimaryActionForItemWithIdentifier:` and
`-dependencyMapView:mouseDidMoveOverItemWithIdentifier:`.

**Adopting**: keep the model and the analysis that finds the dependencies, give each item a stable string identifier, and
build a snapshot from them. Delete the code that divides rectangles, orders the items, draws and routes the arrows and
hit-tests the boxes. Keep your search field and path control: hand the matches to the map, and set
`displayedItemIdentifier` from the path.

## Closure actions — `NSAction`

**Replaces**: `target = self` / `action = #selector(…)` with an `@objc` handler method per control;
home-made closure trampolines kept alive with `objc_setAssociatedObject`.

```bash
rg -n -e '\.target\s*=\s*self' -e '\.action\s*=\s*#selector' -e 'target:\s*self,\s*action:\s*#selector' \
      -e 'class \w*(Trampoline|ClosureTarget|BlockTarget)' -e 'objc_setAssociatedObject'
```

```swift
openMenuItem.primaryAction = NSAction { [weak self] _ in self?.openSelection() }
refreshButton.addAction(NSAction(identifier: NSAction.Identifier("refresh")) { [weak self] _ in self?.refresh() })
refreshButton.removeAction(identifiedBy: NSAction.Identifier("refresh"))
```

`NSAction` is a class, as `UIAction` is. Subclass it to carry state the handler needs:
`MyAction(handler:)` returns a `MyAction`, and a subclass with an initializer of its own calls
`super.init(identifier:handler:)`.

Available on `NSControl`, `NSMenuItem` and `NSToolbarItem`. Objective-C: `+actionWithHandler:`,
`+actionWithIdentifier:handler:`, `-initWithIdentifier:handler:`, `-addAction:`, `-removeAction:`,
`-removeActionForIdentifier:`, `primaryAction`.

### Per control event — `addAction(_:for:)` (0.7.0+)

**Replaces**: a second target kept alongside `target` / `action`; a closure trampoline per
`mouseDown(with:)` / `mouseUp(with:)` override, just to react to a control being pressed or released.

```bash
rg -n -e 'override func mouse(Down|Up)\(with' -e 'addTarget\(.*for:' -e '\.sendAction\(.*to:'
```

```swift
slider.addAction(NSAction(identifier: NSAction.Identifier("preview")) { [weak self] _ in self?.updatePreview() },
                 for: .trackingEndedInside)
slider.removeAction(identifiedBy: NSAction.Identifier("preview"), for: .trackingEndedInside)

if #available(macOS 27, *) {
    button.addAction(NSAction { [weak self] _ in self?.save() }, for: .primaryActionTriggered)
}

button.enumerateEventHandlers { action, targetAction, events, stop in /* … */ }
button.sendActions(for: NSControl.Events(rawValue: 1 << 24))   // the .applicationReserved range
```

`UIControl`'s whole event-handler API, with its Swift names: `addAction(_:for:)`, `removeAction(_:for:)`,
`removeAction(identifiedBy:for:)`, `allTargets`, `allControlEvents`, `actions(forTarget:forControlEvent:)`,
`enumerateEventHandlers(_:)`, `sendAction(_:)` (override it to observe or suppress), `sendActions(for:)`.
It shares one table with AppKit's `addTarget(_:action:for:)`, and builds against SDKs older than macOS 27
too. Objective-C: `-addAction:forControlEvents:`, `-removeAction:forControlEvents:`,
`-removeActionForIdentifier:forControlEvents:`, `allTargets`, `allControlEvents`,
`-actionsForTarget:forControlEvent:`, `-enumerateEventHandlers:`, `-sendAction:`,
`-sendActionsForControlEvents:`.

**Adopting**: move the extra targets and the press / release trampolines onto control events; keep the
control's own `target` / `action` (or `addAction(_:)`) for its primary action.

**Adopting**: delete the `@objc` handler methods and trampolines. Actions sent up the responder chain
— nil-targeted menu items such as `copy:` and `undo:`, and items enabled through `validateMenuItem(_:)`
— stay target/action.

## Two-way value bindings — `bind(_:from:to:)` (0.26.0+)

**Replaces**: an action method per control that copies its value into the model, plus `didSet`, KVO or
`observe {}` code that copies the model back into the control and a flag that stops the echo; Cocoa
bindings — `bind(_:to:withKeyPath:options:)`, Interface Builder bindings to an `NSObjectController` or
`@objc dynamic` properties — and their `NSValueTransformer`s and formatters.

```bash
rg -n -e '\.bind\(\s*(\.value|NSBindingName|\.title|\.enabled)' -e 'withKeyPath:' -e 'NSObjectController|NSValueTransformer' \
      -e '@objc dynamic var' -e '(stringValue|doubleValue|integerValue|state)\s*=\s*(model|viewModel|settings)\.' \
      -e '(model|viewModel|settings)\.\w+\s*=\s*sender\.(stringValue|doubleValue|integerValue|state)'
```

```swift
@Observable final class DocumentSettings {
    var title = ""
    var volume = 0.5
    var price: Decimal = 0
    var isLocked = false
}

titleField.bind(settings, from: \.title, to: \.stringValue)
volumeSlider.bind(settings, from: \.volume, to: \.doubleValue)
priceField.bind(settings, from: \.price, to: \.stringValue, format: .currency(code: "USD"))
lockedCheckbox.bind(settings, from: \.isLocked, to: \.state, conversion: .buttonState)
searchField.bind(search, from: \.query, to: \.stringValue, options: .continuouslyUpdatesValue)

titleField.unbind(\.stringValue)
```

The model comes first and its key path after it, so the editor completes the model's properties. The
model must be `Observable`: a change to the bound property reaches the control in its next properties
pass, after the control's own `updateProperties()`. The user's change reaches the model before the
control's action is sent, so a target reading the model sees the new value — keep the target/action for
what should happen next, not for copying the value. A text field writes back when editing ends, or on
every change with `.continuouslyUpdatesValue`, and is not overwritten while the user types.
`NSControlValueBinding.Conversion(controlValue:modelValue:)` converts between two types; return `nil`
from `modelValue` to reject a value. Other state that follows the model — `isEnabled`, `isHidden` — goes
in `updateProperties()` (see view-environment).

Objective-C, and a model that is key-value observed rather than `Observable`: build the binding from
two blocks and call `setNeedsUpdate` when the model changes.

```objc
__weak typeof(self) weakSelf = self;
NSControlValueBinding *binding = [[NSControlValueBinding alloc] initWithUpdateControlHandler:^(NSTextField *field) {
    if (![field.stringValue isEqualToString:weakSelf.document.title]) {
        field.stringValue = weakSelf.document.title;
    }
} updateModelHandler:^BOOL(NSTextField *field) {
    weakSelf.document.title = field.stringValue;
    return YES;
}];
[titleField addValueBinding:binding forKey:@"stringValue"];
// in the document's observer:
[[titleField valueBindingForKey:@"stringValue"] setNeedsUpdate];
```

**Adopting**: bind a control before anything key-value observes it. Remove the Cocoa binding of a
property before binding it here, and delete the copy-in action methods, the copy-out observers and the
echo flags. One control property has one binding: binding it again, from Swift or Objective-C, replaces
the earlier one.

## Button styling — `NSButton.Configuration`

**Replaces**: imperative styling spread across `bezelStyle`, `setButtonType`, `isBordered`,
`bezelColor`, `contentTintColor`, `imagePosition`, `attributedTitle`, `alternateTitle` /
`alternateImage`; `NSButtonCell` subclasses restyling on press.

```bash
rg -n -e '\.bezelStyle\s*=' -e 'setButtonType\(' -e '\.bezelColor\s*=' -e '\.imagePosition\s*=' \
      -e '\.alternate(Title|Image)\s*=' -e 'class \w+\s*:\s*NSButtonCell'
```

```swift
var configuration = NSButton.Configuration.push()
configuration.title = "Save"
configuration.image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)
saveButton.configuration = configuration

saveButton.configurationUpdateHandler = { button in
    var updatedConfiguration = button.configuration
    updatedConfiguration?.title = button.isHighlighted ? "Saving…" : "Save"
    button.configuration = updatedConfiguration
}
```

Styles: `.push()`, `.flexiblePush()`, `.toolbar()`, `.accessoryBar()`, `.accessoryBarAction()`,
`.smallSquare()`, `.badge()`, `.checkbox()`, `.radio()`, `.disclosure()`, `.pushDisclosure()`,
`.circular()`, `.help()`, `.togglePush()`, `.toggleToolbar()`, `.automatic()` (macOS 14),
`.glass()` (macOS 26). Also `automaticallyUpdatesConfiguration`, `setNeedsUpdateConfiguration()`.
Objective-C: `+pushButtonConfiguration` and the other `+…Configuration` styles,
`-updatedConfigurationForButton:`.

**Adopting**: move the scattered styling into one configuration, and state-dependent styling into
`configurationUpdateHandler`; delete the `NSButtonCell` subclasses that existed for press styling.

## Calendars — `NSCalendarView`

A month calendar with single-date, multi-date and week-of-year selection and per-day decorations.

**Replaces**: `NSDatePicker` in calendar style used to pick days; hand-built day grids for
multi-selection, week selection or per-day markers.

```bash
rg -n -e 'clockAndCalendar' -e 'NSClockAndCalendarDatePickerStyle'
```

```swift
let calendarView = NSCalendarView()
calendarView.calendar = Calendar(identifier: .gregorian)
calendarView.selectionBehavior = NSCalendarSelectionSingleDate(delegate: self)   // or MultiDate, WeekOfYear
calendarView.delegate = self
calendarView.wantsDateDecorations = true

func calendarView(_ calendarView: NSCalendarView, decorationFor dateComponents: DateComponents) -> NSCalendarViewDecoration? {
    hasEvents(on: dateComponents) ? .color(.systemRed, size: .small) : nil
}
```

Selections arrive as `DateComponents` through the selection behaviour's delegate.

## Named colour pop-ups — `NSColorPickerPopUpButton` (0.22.0+)

The colour pop-up of Xcode's inspectors and Interface Builder. It shows the colour's swatch and name, and
its menu offers a "Default", "No Color", "Multiple Values" for a selection that disagrees, a grid of the
colours recently chosen anywhere in the app, the colours of the `NSColorList`s you give it under their
names ("systemRedColor" reads "System Red Color"), and Custom…, which opens the shared colour panel and sends
the action for every change made there. The panel passes between the button and your colour wells the way it
passes between two wells. Option-drag the button to drag its colour out; drop a colour on it to choose that
colour.

**Replaces**: an `NSColorWell` with a pop-up of colour names beside it; an `NSPopUpButton` whose items carry
swatch images drawn by hand; a "Default" or "No Color" entry faked with a sentinel colour;
`changeColor(_:)` overrides, `NSColorPanel` targets or `NSColorPanel.colorDidChangeNotification` observers
that guess whether the panel's change is theirs; a recent-colours list kept in user defaults by hand.

```bash
rg -n -e 'NSColorPanel' -e 'func changeColor' -e 'changeColor:' -e 'colorDidChangeNotification' \
   -e 'NSColorWell' -e 'NSColorList' -e 'orderFrontColorPanel'
```

```swift
let textColorPicker = NSColorPickerPopUpButton()
textColorPicker.controlSize = .small
textColorPicker.defaultColorMode = .color         // .noColor: "Default" stands for no colour
textColorPicker.defaultColor = .labelColor
textColorPicker.colorLists = [brandColors] + [NSColorList(named: "System")].compactMap { $0 }
textColorPicker.color = label.textColor
textColorPicker.target = self
textColorPicker.action = #selector(textColorChanged(_:))

@objc func textColorChanged(_ sender: NSColorPickerPopUpButton) {
    label.textColor = sender.color ?? .labelColor   // nil: no colour, or "Default" in .noColor mode
}
```

Set `isShowingMultipleValues` while the selected objects' colours differ; choosing a colour turns it
off. `supportsNilColor` adds "No Color"; `colorSwatchAppearance` draws the swatches, and hands dynamic
colours to the panel, in another appearance. Setting `color` sends no action. Objective-C: `color`,
`defaultColorMode` (`NSColorPickerDefaultColorModeNone`, `…Color`, `…NoColor`), `showingMultipleValues`
(getter `isShowingMultipleValues`).

**Adopting**: replace the well and its names pop-up with the button, give it your colours as an
`NSColorList`, move the colour changes into its action, and delete the `changeColor(_:)` override, the
panel notification observers and the hand-kept recent colours.

## Device information — `NSDevice`

**Replaces**: `sysctlbyname("hw.model")` and friends, IOKit queries for the serial number or the
battery, `IOPSCopyPowerSourcesInfo`, `Host.current()`.

```bash
rg -n -e 'sysctlbyname\("hw\.' -e 'machdep\.cpu\.brand_string' -e 'IOPlatformSerialNumber|IOPlatformExpertDevice' \
      -e 'AppleSmartBattery|IOPSCopyPowerSourcesInfo' -e 'Host\.current\(\)'
```

`NSDevice.current` hands out readings grouped by area (0.18.0+): `model`, `system`, `processor`,
`memory`, `storage`, and `battery`, which is nil on a Mac without one. Each reading is immutable and read at
one moment; `model` and `processor` are read once per process, the others again on every access. In Swift
each reading is a `Sendable` struct nested in `NSDevice` — `NSDevice.Battery`, `NSDevice.Drive` (0.21.0+;
up to 0.20.0 they were classes, so code comparing readings with `===` or holding them as `AnyObject` needs
rewriting). A type only one reading uses is nested in it: `NSDevice.Battery.ChargingPauseReason` (0.21.0+;
`NSDevice.BatteryChargingPauseReason` up to 0.20.0), `NSDevice.Drive.SMARTStatus` and
`NSDevice.Drive.Interconnect`.

```swift
let device = NSDevice.current
let summary = "\(device.model.marketingName) (\(device.model.identifier)), \(device.processor.name)"
if let battery = device.battery {
    showBattery(level: battery.level, state: battery.state, health: battery.health)
    if battery.isChargingPaused { explainPause(battery.chargingPauseReason) }  // .chargeLimit, .optimizedCharging
}
```

`battery.state` means what `UIDevice.batteryState` means: plugged in and not full is `.charging`, also while
the system holds the battery at a charge limit, which `isChargingPaused` and `chargingPauseReason` report.
The battery also has `cycleCount`, `designCapacity` and `fullChargeCapacity` (mAh), `temperature`, `voltage`,
`amperage`, `timeToEmpty`, `timeToFullCharge` and `adapterWattage`; `system` has `version`, `computerName`,
`uptime` and `thermalState`, and `kernelVersion`, `bootVolumeName` and `isBootedInSafeMode` (0.21.0+);
`model` has `serialNumber`, `icon` and `symbolName`, and `modelNumber`, `firmwareVersion`,
`osLoaderVersion`, `hardwareUUID` and `isVirtualMachine` (0.21.0+); `processor` has
`superCoreCount` (0.21.0+), `performanceCoreCount` and `efficiencyCoreCount`, which together make up
`physicalCoreCount`; `memory` has `physicalMemory`, and `type` and `manufacturer` (0.21.0+).
`graphicsProcessors` (0.21.0+) lists each GPU with its `name`, `vendorName`, `coreCount` and
`isRemovable`; its `registryID` is the `MTLDevice.registryID` to look the Metal device up by.
`displays` (0.21.0+) lists each online display with its `productName`, `vendorNumber`,
`modelNumber`, `manufactureYear` / `manufactureWeek`, `nativePixelSize`, `isBuiltIn` and `edid`; its
`displayID` reaches the `NSScreen` (`NSScreenNumber`) and the `CGDisplay…` functions for the rest.
`drives` (0.21.0+) lists each drive with media — `name`, `revision`, `capacity`, `interconnect`
(`.appleFabric`, `.pciExpress`, `.usb`…), `isInternal`, `isSolidState`, `supportsTRIM`,
`smartStatus` (`.verified`, `.failing`, `.notSupported`, `.unknown`) — and its mounted `volumes`.
`usbDevices` (0.21.0+) is the USB tree: each device's `name`, `vendorName`, `vendorID`,
`productID`, `linkSpeed`, `allocatedCurrent` (mA) and `isRemovable`, with hubs' devices in `children`.
`pciDevices` (0.21.0+) lists every PCI device but the bridges: the IDs, `classCode`, PCIe
`linkSpeed` (GT/s) and `linkWidth`, `slotName`, `isBuiltIn` and `isTunnelled` (over Thunderbolt).
`powerAdapter` (0.21.0+, nil without one) has the adapter's `name`, `manufacturer`, `watts`,
`current` (mA), `serialNumber`, `hardwareVersion` and `firmwareVersion`.

Up to 0.17.0 these were flat properties on `NSDevice` itself (`modelIdentifier`, `batteryLevel`,
`batteryHealth`, `thermalState`, `diskAvailableCapacity`, …).

## Key codes — `NSEvent.key`, `NSVirtualKey`

**Replaces**: comparing `event.keyCode` with numbers or Carbon `kVK_…` constants.

```bash
rg -n -e 'keyCode\s*==\s*[0-9]' -e 'kVK_' -e 'Carbon\.HIToolbox'
```

```swift
override func keyDown(with event: NSEvent) {
    guard let key = event.key else { return super.keyDown(with: event) }
    switch key.keyCode {
    case .keyEscape: cancelOperation(nil)
    case .keyReturnOrEnter: confirm()
    default: super.keyDown(with: event)
    }
}
```

`NSKey` also carries `characters`, `charactersIgnoringModifiers` and `modifierFlags`.

**Adopting**: delete the Carbon import and the numeric constants.

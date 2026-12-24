# Lists and Cells

Data sources, cell registration, and the configuration system that styles cells, rows, section
headers and collection items. The pieces compose: a diffable data source's cell provider dequeues
through a registration, and the registration's handler sets a content and a background
configuration. The last section is the Xcode-style icons a list row shows.

## Outline views — `NSOutlineViewDiffableDataSource`

**Replaces**: an `NSOutlineViewDataSource` walking a hand-kept node tree; `reloadData()`,
`reloadItem(_:reloadChildren:)` or hand-computed `insertItems(at:inParent:)` / `removeItems` /
`moveItem` after model changes; `NSTreeController` with bindings; lazy loading in
`outlineViewItemWillExpand`; hand-written drag reordering (`pasteboardWriterForItem` /
`validateDrop` / `acceptDrop`).

```bash
rg -n -e 'NSOutlineViewDataSource' -e 'numberOfChildrenOfItem' -e 'isItemExpandable' -e 'NSTreeController' \
      -e '(insertItems|removeItems|moveItem)\(at:.*inParent' -e '(insert|remove)ItemsAtIndexes:.*inParent' \
      -e 'pasteboardWriterForItem' -e 'validateDrop.*proposedItem' -e 'outlineViewItemWillExpand'
```

```swift
struct FileNode: Hashable, Sendable {
    let id: UUID
    let name: String
    let isDirectory: Bool
}

final class FilesViewController: NSViewController {
    let outlineView = NSOutlineView()
    private var dataSource: NSOutlineViewDiffableDataSource<FileNode>!

    private lazy var cellRegistration = NSOutlineView.CellRegistration<NSTableCellView, FileNode> { cell, _, _, node in
        var content = cell.defaultContentConfiguration()
        content.text = node.name
        content.image = NSImage(systemSymbolName: node.isDirectory ? "folder" : "doc", accessibilityDescription: nil)
        cell.contentConfiguration = content
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        dataSource = NSOutlineViewDiffableDataSource<FileNode>(outlineView: outlineView) { [unowned self] outlineView, column, row, node in
            outlineView.dequeueConfiguredReusableCellView(using: cellRegistration, ofColumn: column, forRow: row, item: node)
        }

        var sectionSnapshotHandlers = NSOutlineViewDiffableDataSource<FileNode>.SectionSnapshotHandlers()
        sectionSnapshotHandlers.shouldExpandItem = { node in node.isDirectory }
        sectionSnapshotHandlers.snapshotForExpandingParent = { parent, currentChildren in
            guard currentChildren.items.isEmpty else { return currentChildren }
            var loadedChildren = NSDiffableDataSourceSectionSnapshot<FileNode>()
            loadedChildren.append(loadChildren(of: parent))
            return loadedChildren
        }
        dataSource.sectionSnapshotHandlers = sectionSnapshotHandlers

        var reorderingHandlers = NSOutlineViewDiffableDataSource<FileNode>.ReorderingHandlers()
        reorderingHandlers.canReorderItem = { _ in true }
        reorderingHandlers.didReorder = { movedNode in /* write the move back to the model */ }
        dataSource.reorderingHandlers = reorderingHandlers
    }

    func show(root: FileNode, children: [FileNode]) {
        var snapshot = NSDiffableDataSourceSectionSnapshot<FileNode>()
        snapshot.append([root])
        snapshot.append(children, to: root)
        snapshot.expand([root])
        dataSource.apply(snapshot, animatingDifferences: true)
    }
}
```

Reading back: `itemIdentifier(forRow:)`, `itemIdentifier(forOutlineViewItem:)`, `row(forItemIdentifier:)`,
`snapshot()`. `applySnapshotUsingReloadData(_:)` reloads without diffing. `rowViewProvider` supplies
row views.

**Sections** — `NSOutlineViewDiffableSectionDataSource<Section, Item>(outlineView:cellProvider:)`.
Apply an `NSDiffableDataSourceSnapshot<Section, Item>` for the section order, then one section
snapshot per section with `apply(_:to:animatingDifferences:)`; read one back with
`snapshot(for:)`. `sectionHeaderViewProvider = { outlineView, row, section in … }` builds the header
rows. Its `ReorderingHandlers` pass an `NSDiffableDataSourceTransaction<Section, Item>`.

Objective-C: `-initWithOutlineView:cellProvider:`, `-applySnapshot:animatingDifferences:completion:`,
`-applySnapshot:toSection:animatingDifferences:`, `-applySnapshotUsingReloadData:`,
`-snapshotForSection:`, `sectionSnapshotHandlers`, `reorderingHandlers`, `rowViewProvider`,
`sectionHeaderViewProvider`.

**Adopting**

- Delete the `NSOutlineViewDataSource` conformance and its methods. Keep your `NSOutlineViewDelegate`
  and assign it to `outlineView.delegate` as before, in any order; the cell provider replaces
  `outlineView(_:viewFor:item:)`.
- Every mutation of the model becomes "build a snapshot, apply it". Expansion lives in the snapshot
  (`expand` / `collapse`); lazy children move into `snapshotForExpandingParent`.
- Item identifiers must be unique across the whole tree. Use distinct types for sections and items.
- Hand-written reordering moves into `reorderingHandlers`; `didReorder` is where the model is updated.
- Keep the data source in a stored property.

## Tables — `NSTableViewDiffableReorderableDataSource`

AppKit's `NSTableViewDiffableDataSource` plus drag-and-drop reordering and column sorting. Switching
to it is a type-name change: it has every member of AppKit's class.

**Replaces**: `NSTableViewDataSource` with `numberOfRows(in:)`; hand-written reordering
(`pasteboardWriterForRow` + `validateDrop` + `acceptDrop` + `moveRow(at:to:)`); your own
`tableView(_:sortDescriptorsDidChange:)`; a subclass of AppKit's diffable data source adding those
methods.

```bash
rg -n -e 'NSTableViewDataSource' -e 'numberOfRows\(in' -e 'pasteboardWriterForRow' -e 'acceptDrop.*dropOperation' \
      -e 'moveRow\(at' -e 'moveRowAtIndex:' -e 'sortDescriptorsDidChange' -e 'NSTableViewDiffableDataSource<'
```

```swift
private var dataSource: NSTableViewDiffableReorderableDataSource<Section, Contact>!

dataSource = NSTableViewDiffableReorderableDataSource<Section, Contact>(tableView: tableView) { [unowned self] tableView, column, row, contact in
    tableView.dequeueConfiguredReusableCellView(using: cellRegistration, ofColumn: column, forRow: row, item: contact)
}

var reorderingHandlers = NSTableViewDiffableReorderableDataSource<Section, Contact>.ReorderingHandlers()
reorderingHandlers.canReorderItem = { _ in true }
reorderingHandlers.didReorder = { transaction in /* update the model from transaction.difference */ }
dataSource.reorderingHandlers = reorderingHandlers

dataSource.sortDescriptorsDidChange = { [unowned self] tableView, oldDescriptors in
    applySorted(by: tableView.sortDescriptors)
}
dataSource.apply(snapshot, animatingDifferences: true)
```

Objective-C: `reorderingHandlers`, `sortDescriptorsDidChangeHandler`,
`-applySnapshotUsingReloadData:completion:`.

**Adopting**: delete the drag and sort data source methods; the reorder handlers receive the
before/after snapshots and a per-section transaction. To also drag rows out or accept drops from
elsewhere, set the table view's `dragDelegate` / `dropDelegate` (0.24.0+, see
[interactions-and-controls](interactions-and-controls.md)); the reordering stays with the data source.

## Column headers — `NSConfigurableTableHeaderView` (0.27.0+)

A table header styled by a configuration value, column by column and state by state: background, column
separators, bottom line, title font, colour and alignment, an image, padding and the sort indicator, with a
different look for a pressed, selected, sorted, dragged or inactive column. Clicking, sorting, reordering and
resizing columns stay AppKit's, and so do the dragging images and accessibility.

**Replaces**: an `NSTableHeaderCell` subclass drawing its own background, separators, title or sort triangle; an
`NSTableHeaderView` subclass overriding `draw(_:)`; `font` / `textColor` set on a column's `headerCell`; the header
height set on its frame followed by `tile()`; buttons, pop-ups or badges laid over a column header by hand.

```bash
rg -n -e 'NSTableHeaderCell' -e 'NSTableHeaderView' -e 'headerCell\.(font|textColor|attributedStringValue)' \
      -e 'headerView\??\.frame' -e 'drawSortIndicator'
```

```swift
let headerView = NSConfigurableTableHeaderView()
tableView.headerView = headerView                 // or give the nib's header view this class
headerView.frame.size.height = 34                 // the scroll view lays itself out again

var configuration = NSTableColumnHeaderConfiguration.plain()
configuration.background?.backgroundColor = .windowBackgroundColor   // an NSBackgroundConfiguration
configuration.titleTextProperties.font = .systemFont(ofSize: 12, weight: .semibold)
configuration.sortIndicatorColor = .controlAccentColor
configuration.showsSecondarySortIndicators = true // numbered indicators on the secondary sort columns
headerView.configuration = configuration

headerView.configurationUpdateHandler = { column, state, configuration in
    var configuration = configuration
    if column.identifier.rawValue == "size" { configuration.titleTextProperties.alignment = .right }
    if state.isHighlighted { configuration.background?.backgroundColor = .selectedContentBackgroundColor }
    return configuration
}
headerView.setAccessories([.badge(count: rows.count)], for: nameColumn)
headerView.setAccessories([.detail(popover: { _ in SizeHelpViewController() })], for: sizeColumn)
```

The background is a full `NSBackgroundConfiguration`, shown under the titles, separators and sort indicators:

```swift
configuration.background?.image = gradientImage                     // stretched over each column header

let material = NSVisualEffect(material: .headerView)
material.blendingMode = .withinWindow                                // blurs the rows scrolling beneath
configuration.background?.backgroundColor = .clear
configuration.background?.visualEffect = material

headerView.configurationUpdateHandler = { column, _, configuration in  // a view of its own in every column
    var configuration = configuration
    configuration.background?.backgroundColor = .clear                // the colour is drawn over the view
    configuration.background?.customView = columnBackgroundViews[column.identifier]  // the same view every time
    return configuration
}
```

**Two looks, chosen by the base `configuration`.** `.automatic()` (the default) keeps AppKit's translucent header —
AppKit draws the background, separators and pressed fill, and the configuration sets the title, image, padding and
sort indicator; their colours blend with the material behind the header, like AppKit's own titles. Setting
`background` (an `NSBackgroundConfiguration`), `separatorColor` or `bottomSeparatorColor` on the base configuration
makes the header custom-drawn: it shows each column's background, separators, bottom line, title and sort indicators
in views of its own, every colour exactly as configured, the titles laid out as AppKit lays them out. The background
decides whether the header is opaque — one that is not, such as a material or a colour with transparency, shows the
rows scrolling beneath it — and with only separators or a bottom line AppKit's opaque fill stays. `.plain()` starts
there with colours close to the system look, its background a `.clear()` configuration filled with the
opaque grey AppKit's own opaque header uses, and a pressed column gets `tertiarySystemFillColor` over that
colour. Choose per header, not per column: a configuration returned from
`configurationUpdateHandler` can change those members only on a header that is already custom-drawn. A custom view
shows in one column only, so hand each column its own from the handler; backgrounds take no clicks.

The state carries `isHighlighted` (pressed or dragged), `isSelected`, `isDisabled`, `sortDirection`, `sortPriority`
(`nil` when unsorted, 0 for the primary column), `isSortable`, `isReordering` and the traits, among them
`activeAppearance` for an inactive window. Call `setNeedsUpdateConfiguration()` when the handler reads state from
outside the header; a change of the table's `sortDescriptors` redraws every column without it, and a new `title` of a
column redraws its header (0.33.0+); on an older release call it after changing one. `updated(for:)`
updates the background for the same state, so a background that follows selection elsewhere follows it here too.

The header replaces each column's plain `NSTableHeaderCell` with its own, keeping the title — attributed titles
included — alignment, indicator image, tag, represented object and menu, and gives the columns plain cells back when
it is taken off the table. Read `headerCell` again after setting the header, and set the cell's other settings, a
formatter for one, after it. Give a column header an image with the configuration's `image`. A header cell subclass of
your own stays and draws as before, and while a column has one, AppKit's opaque fill stays behind the header. Accessories are the same `NSViewAccessory` values a cell takes, every
kind but `.actionMenu`: the title is truncated before them and the sort indicator moves inside them, and a click on
one that acts on it does not sort the column.

Objective-C: `NSConfigurableTableHeaderView` (`configuration`, `configurationUpdateHandler`,
`-setNeedsUpdateConfiguration`, `-setAccessories:forTableColumn:`, `-accessoriesForTableColumn:`),
`NSTableColumnHeaderConfiguration` (`+automaticConfiguration`, `+plainConfiguration`, `-updatedConfigurationForState:`,
`background`, `titleTextProperties`), `NSTableColumnHeaderTextProperties`,
`NSTableColumnHeaderConfigurationState`, `NSTableColumnHeaderSortDirection`.

**Adopting**: delete the header cell subclass and the code that assigned it to every column, the `draw(_:)` override
and the `tile()` after setting the height; move the drawing into the configuration — per-column and per-state
differences into `configurationUpdateHandler` — and the views laid over the header into `setAccessories(_:for:)`.

## Browsers — `NSViewBasedBrowser` + `NSBrowserDiffableDataSource`

Rows that are real `NSView`s, the way Finder's column view has them, fed by a snapshot.

**Replaces**: `NSBrowserDelegate` (item-based or matrix-based), custom `NSBrowserCell` drawing, and
`loadColumnZero()` / `reloadColumn(_:)` after model changes.

```bash
rg -n -e 'NSBrowserDelegate' -e 'NSBrowserCell' -e 'willDisplayCell.*atRow' -e 'numberOfRowsInColumn' \
      -e 'isLeafItem' -e 'loadColumnZero' -e 'reloadColumn'
```

```swift
let browser = NSViewBasedBrowser()
private var dataSource: NSBrowserDiffableDataSource<FileNode>!

dataSource = NSBrowserDiffableDataSource<FileNode>(browser: browser) { browser, _, column, node in
    let rowView = (browser as? NSViewBasedBrowser)?
        .makeView(withIdentifier: NSUserInterfaceItemIdentifier("Row"), owner: nil, inColumn: column) as? NSTableCellView
        ?? NSTableCellView()
    var content = rowView.defaultContentConfiguration()
    content.text = node.name
    rowView.contentConfiguration = content
    return rowView
}
dataSource.delegate = self                      // your NSBrowserDelegate callbacks arrive here
dataSource.leafItemProvider = { node in !node.isDirectory }
browser.rowHeight = 28
dataSource.apply(snapshot, animatingDifferences: false)
```

Objective-C: `-initWithBrowser:cellProvider:`, `delegate`, `leafItemProvider`, `rowViewProvider`,
`branchViewProvider`, `headerViewControllerProvider`, `previewViewControllerProvider`,
`-itemIdentifierAtRow:inColumn:`, `-indexPathForItemIdentifier:`;
`-[NSViewBasedBrowser makeViewWithIdentifier:owner:inColumn:]`.

**Adopting**: replace the `NSBrowser` with `NSViewBasedBrowser`, delete the item / matrix delegate
methods, and route the delegate methods you keep through `dataSource.delegate`.

## Boards — `NSBoardView` + `NSBoardViewDiffableDataSource` (0.27.0+)

A board of columns of cards — GitHub Projects' Board layout, Reminders' columns view: each column scrolls
vertically on its own, the board scrolls horizontally, and the user drags cards within a column and between
columns. One snapshot feeds it: each section is a column, each item a card. Cards are `NSBoardCardView`s
(or subclasses) — a background, a top row of accessories, content, and a wrapping bottom row of accessories —
dequeued through an `NSBoardView.CardRegistration`; headers are `NSBoardColumnHeaderView`s, which host a
content configuration and accessories. No collection view type appears in the board's API.

**Replaces**: collection or table views laid side by side in a horizontal `NSScrollView` or stack view, one
data source per column; selection kept in step across the columns by hand; `pasteboardWriterForItemAt` /
`validateDrop` / `acceptDrop` moving cards between columns, with hand-computed deletes and inserts; a nested
scroll view that swallows horizontal swipes; column headers rebuilt to update a count.

```bash
rg -n -e 'NSStackView.*(NSCollectionView|NSTableView)' -e 'columns?CollectionViews?' -e 'kanban|Kanban' \
      -e 'pasteboardWriterForItemAt' -e 'validateDrop.*proposedIndexPath' -e 'wantsForwardedScrollEvents'
```

```swift
private var dataSource: NSBoardViewDiffableDataSource<Phase, Issue.ID>!   // keep it: the board holds it weakly

boardView.columnWidth = 260
boardView.allowsMultipleSelection = true
boardView.delegate = self

let cardRegistration = NSBoardView.CardRegistration<NSBoardCardView, Issue.ID> { [unowned self] card, _, identifier in
    guard let issue = store.issue(withIdentifier: identifier) else { return }
    var content = card.defaultContentConfiguration()          // .cell() with unlimited lines
    content.text = issue.title
    card.contentConfiguration = content
    card.topLeadingAccessories = [.image(issue.statusImage), .label(text: "#\(issue.number)")]
    card.topTrailingAccessories = [.avatar(initials: issue.assignee.initials,
                                           options: .init(tintColor: issue.assignee.color, name: issue.assignee.name))]
    card.bottomAccessories = [.badge(text: issue.status, options: .init(tintColor: .systemOrange))]
}
dataSource = NSBoardViewDiffableDataSource<Phase, Issue.ID>(boardView: boardView) { boardView, indexPath, identifier in
    boardView.dequeueConfiguredReusableCard(using: cardRegistration, for: indexPath, item: identifier)
}

let headerRegistration = NSBoardView.ColumnHeaderRegistration<NSBoardColumnHeaderView, Phase> { [unowned self] header, _, phase in
    var content = header.defaultContentConfiguration()
    content.text = phase.title
    header.contentConfiguration = content
    header.accessories = [.badge(count: dataSource.snapshot().numberOfItems(inSection: phase))]
}
dataSource.columnHeaderProvider = { boardView, column, _ in
    boardView.dequeueConfiguredReusableColumnHeader(using: headerRegistration, for: column)
}

dataSource.reorderingHandlers.canReorderItem = { _ in true }
dataSource.reorderingHandlers.didReorder = { [unowned self] transaction in
    for sectionTransaction in transaction.sectionTransactions {     // write the move back to the model
        let phase = sectionTransaction.sectionIdentifier
        store.setIdentifiers(transaction.finalSnapshot.itemIdentifiers(inSection: phase), in: phase)
    }
}

var snapshot = NSDiffableDataSourceSnapshot<Phase, Issue.ID>()
snapshot.appendSections(Phase.allCases)
for phase in Phase.allCases { snapshot.appendItems(store.identifiers(in: phase), toSection: phase) }
dataSource.apply(snapshot, animatingDifferences: false)

// NSBoardViewDelegate: double-click or Return on a card.
func boardView(_ boardView: NSBoardView, performPrimaryActionForItemAt indexPath: IndexPath) {
    guard let identifier = dataSource.itemIdentifier(for: indexPath) else { return }
    store.open(identifier)
}
```

- **Index paths are board index paths**: `section` is the column, `item` the card's place in it — for the
  provider, the registration handlers, the delegate, selection and scrolling alike.
- **Dequeue only inside the providers** — or inside `boardView(_:cardForItemAt:)` and
  `boardView(_:headerViewForColumn:)` of a plain data source — with the index path or column they were given,
  and create each registration once. Return the card the dequeue gave you.
- **A card measures itself**: as wide as the column less 16 pt, as tall as its margins (10 pt by default),
  accessory rows and content need. Content is `contentConfiguration` or views a subclass constrains to the four
  edges of `contentView`. Its background defaults to `.boardCard()`: continuous corner radius 10,
  `quaternaryLabelColor` fill, an accent-colour stroke while selected.
- **Card state**: override `updateConfiguration(using:)` or set `configurationUpdateHandler`; the
  `NSBoardCardConfigurationState` carries `isSelected`, `dragState`, `isHovered`. Reset subclass state in
  `prepareForReuse()`. `cardForItem(at:)`, `indexPath(for:)` and `headerView(forColumn:)` answer for what is
  on screen.
- **Headers follow the snapshot by themselves**: after every apply the board calls `columnHeaderProvider`
  again for the headers it has, and the dequeue hands back the existing header for the registration handler
  to configure — so a count read from `dataSource.snapshot()` there stays current.
- **One selection across columns**: `selectionIndexPaths`, `isSelectable`, `allowsMultipleSelection`,
  `allowsEmptySelection`, and the delegate's `shouldSelectItemsAt` / `didSelectItemsAt` family. Left and
  right arrows move between columns.
- **Dragging**: nothing drags until `reorderingHandlers.canReorderItem` is set. A drop moves the cards in the
  data source's snapshot and applies it animated, then calls `didReorder` — write the move back to your
  model there, or the next snapshot you build puts the cards back. Redirect or refuse a drop with the
  delegate's `boardView(_:targetIndexPathForMoveOfItemsAt:toProposedIndexPath:)`; its index paths name the
  gap between cards. Drags stay inside the board.
- **Scrolling**: `scrollToItems(at:scrollPosition:)` brings the column into view, then the card into its
  column; `NSBoardView.ScrollPosition` has `.leading` / `.centeredHorizontally` / `.trailing` for the column
  and `.top` / `.centeredVertically` / `.bottom` for the card. Animated inside an `NSAnimationContext` group with
  `allowsImplicitAnimation`.

Objective-C: `-initWithBoardView:cardProvider:`, `columnHeaderProvider`,
`-applySnapshot:animatingDifferences:completion:`, `reorderingHandlers` (`canReorderItemHandler`,
`willReorderHandler`, `didReorderHandler` — read, change and set back), `-itemIdentifierForIndexPath:`,
`-indexPathForItemIdentifier:`, `-sectionIdentifierForIndex:`, `-indexForSectionIdentifier:`;
`+[NSBoardCardRegistration registrationWithCardClass:configurationHandler:]`,
`+[NSBoardColumnHeaderRegistration registrationWithHeaderClass:configurationHandler:]`,
`-[NSBoardView dequeueConfiguredReusableCardWithRegistration:forIndexPath:item:]`,
`-dequeueConfiguredReusableColumnHeaderWithRegistration:forColumn:`, `-cardForItemAtIndexPath:`,
`-indexPathForCard:`, `-headerViewForColumn:`, `-scrollToItemsAtIndexPaths:scrollPosition:` with
`NSBoardViewScrollPosition`; `+[NSBackgroundConfiguration boardCardConfiguration]`;
`NSViewAccessoryAvatar` (`-initWithInitials:`, `-initWithImage:`, `diameter`, `name`).

**Without diffable — `NSBoardViewDataSource` (0.27.0+)**: to decide every change yourself, adopt
`NSBoardViewDataSource` the way `NSCollectionViewDataSource` is adopted, set it as `boardView.dataSource` (held
weakly), and tell the board each change with the same-named update methods.

```swift
func numberOfColumns(in boardView: NSBoardView) -> Int { columns.count }
func boardView(_ boardView: NSBoardView, numberOfItemsInColumn column: Int) -> Int { columns[column].count }
func boardView(_ boardView: NSBoardView, cardForItemAt indexPath: IndexPath) -> NSBoardCardView {
    boardView.dequeueConfiguredReusableCard(using: cards, for: indexPath, item: columns[indexPath.section][indexPath.item])
}

boardView.animator().performBatchUpdates {                 // through animator() to animate
    columns[0].insert(issue, at: 0)
    boardView.insertItems(at: [IndexPath(item: 0, section: 0)])
    boardView.moveItem(at: IndexPath(item: 2, section: 1), to: IndexPath(item: 0, section: 2))
}
```

- UICollectionView's batch rules: deletes and reloads name positions before the batch, inserts positions after
  it, a move goes from before to after. Afterwards the board asks the counts again and raises
  `NSInternalInconsistencyException` when they disagree. `insertColumns(_:)`, `deleteColumns(_:)`,
  `reloadColumns(_:)`, `moveColumn(_:toColumn:)`, `insertItems(at:)`, `deleteItems(at:)`, `reloadItems(at:)`,
  `reconfigureItems(at:)`, `moveItem(at:to:)`; each outside a batch is a batch of its own. `reloadData()` asks
  for everything again without animation and clears the selection.
- Animated only through `animator()` or inside a group with `allowsImplicitAnimation`; otherwise every card on
  screen is dequeued again, as for a snapshot applied without animation.
- Headers: implement `boardView(_:headerViewForColumn:)`. A plain data source has no section identifiers, so a
  `ColumnHeaderRegistration`'s section is the column's position — make `Section` `Int`.
- Dragging: implement `boardView(_:canMoveItemAt:)` and `boardView(_:moveItemsAt:to:)`. The board calls the
  latter on a drop with the cards' index paths before the move and the first card's after it; move your model
  there only — the board moves the cards itself.
- A diffable data source is the board's `dataSource` while it fills the board; the update methods raise then.

**Adopting**: move each column's content into one snapshot with a section per column, turn the per-column
cell code into one card registration — labels and badges become accessories of the card's rows — and replace the column views, their scroll views and the code
syncing them with one `NSBoardView`. Delete the hand-written drag methods; keep the model update they made
in `didReorder`.

## Cover Flow — `NSCoverFlowView`, `NSCoverFlowViewController` (0.28.0+)

OS X Finder's Cover Flow: covers standing on a floor, the selected one facing the viewer and the others turned away
on both sides, each with its reflection, and the selected cover's title under the floor. Changing the selection turns
the covers and slides them across with OS X 10.9's curves; the arrow keys, a click, the scroll wheel and a trackpad
swipe change it. The view draws with Metal. `NSCoverFlowViewController` is Finder's whole Cover Flow view: the covers
above an outline view, a draggable divider between them, the selection the same in both.

**Replaces**: a SwiftUI `ScrollView` of covers turned with `rotation3DEffect` / `scaleEffect` and mirrored for
reflections; a carousel of layers transformed with `CATransform3D` by hand; ImageKit's private `IKImageFlowView`
(an `NSOpenGLView`), and `IKImageBrowserView` used as a cover browser; an `NSSplitView` with a cover view above a
table or outline view, with selection syncing written both ways.

```bash
rg -n -e 'IKImageFlowView|imageFlow:|numberOfItemsInImageFlow|IKImageBrowserView' \
      -e 'rotation3DEffect|CATransform3DRotate' -e '[Cc]over ?[Ff]low|[Cc]arousel'
```

```swift
final class AlbumsViewController: NSViewController, NSCoverFlowViewDataSource, NSCoverFlowViewDelegate {
    private let coverFlowView = NSCoverFlowView()
    private var albums: [Album] = []

    override func loadView() { view = coverFlowView }

    override func viewDidLoad() {
        super.viewDidLoad()
        coverFlowView.dataSource = self                 // weak
        coverFlowView.delegate = self                   // weak
        coverFlowView.style = .bluish                   // Finder's background; .solid paints backgroundColor (black)
        albums = library.albums
        coverFlowView.reloadData()
    }

    func numberOfItems(in coverFlowView: NSCoverFlowView) -> Int { albums.count }
    func coverFlowView(_ coverFlowView: NSCoverFlowView, imageForItemAt index: Int) -> NSImage? { albums[index].artwork }
    func coverFlowView(_ coverFlowView: NSCoverFlowView, titleForItemAt index: Int) -> String? { albums[index].title }
    func coverFlowView(_ coverFlowView: NSCoverFlowView, subtitleForItemAt index: Int) -> String? { albums[index].artist }

    func coverFlowView(_ coverFlowView: NSCoverFlowView, didSelectItemAt index: Int) { showDetails(of: albums[index]) }
    func coverFlowView(_ coverFlowView: NSCoverFlowView, performPrimaryActionForItemAt index: Int) { play(albums[index]) }
}

coverFlowView.setSelectedIndex(12, animated: true)      // tells the delegate; `selectedIndex = 12` moves at once, silently
coverFlowView.reloadItems(at: [3])                      // a new image cross-fades in
let index = coverFlowView.indexOfItem(at: point)        // -1 when no cover is under the point
```

- **Images**: any `NSImage` — bitmap, PDF, symbol, drawing handler. The view asks only for covers in or near view,
  draws each at the size its cover has on screen (on a background queue; an image drawn by a handler is drawn on the
  main thread, so the handler may use main-actor state), and keeps it until `reloadData()` or
  `reloadItems(at:)`; answer the same until you call one of them. `nil` shows a placeholder.
- **Selection**: `selectedIndex` is -1 with no covers. `didSelectItemAt` is sent for user changes and
  `setSelectedIndex(_:animated:)`, not for the property setter or a reload. `coverFlowViewWillStabilize(_:)` and
  `coverFlowViewDidStabilize(_:)` say when the covers are coming to rest and have.
- **Dragging out and deleting**: answer `coverFlowView(_:pasteboardWriterForItemAt:)` to let the selected cover be
  dragged; implement `coverFlowView(_:removeItemsAt:)` for Delete and Backspace, then remove the items and call
  `reloadData()`.
- **Look**: `style` (`.solid` with `backgroundColor`, which may be translucent; `.bluish`), `showsSubtitles`
  (default `true`), `showsResizeHandle` (default `false`) with the delegate's `coverFlowView(_:startResizingWith:)`
  to resize whatever holds the view. A scroller shows under the title while the system shows scroll bars at all
  times.
- **In SwiftUI**: wrap it in an `NSViewRepresentable` and make the coordinator the data source and delegate.

**Finder's layout — `NSCoverFlowViewController`**: subclass it as you would `NSOutlineViewController`. Cover `i` is
outline row `i`, so expanding an item adds its children to the covers. Implement the outline view's data source and
delegate (or install an `NSOutlineViewDiffableDataSource` in `viewDidLoad`), then the covers' image and title methods
for the item at that row. In Swift every one of them is an `override`.

```swift
final class FolderBrowserViewController: NSCoverFlowViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        splitView.autosaveName = "FolderBrowser"        // keep the divider where the user leaves it
        // coverFlowView starts Finder-style: .bluish, no subtitles, resize handle shown.
    }

    override func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { … }
    override func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { … }

    override func coverFlowView(_ coverFlowView: NSCoverFlowView, imageForItemAt index: Int) -> NSImage? {
        (outlineView.item(atRow: index) as? FileNode)?.icon           // the same NSImage each time: reloads do not flicker
    }
    override func coverFlowView(_ coverFlowView: NSCoverFlowView, titleForItemAt index: Int) -> String? {
        (outlineView.item(atRow: index) as? FileNode)?.name
    }
}
```

- The covers start 255 pt tall and keep their height while the window grows; the outline view takes the rest.
- Selecting a row moves the covers; selecting a cover selects that row alone and scrolls it into view.
- The outline view the controller builds reports its row changes — reloads, inserts, removes, moves, expanding,
  collapsing, diffable snapshots — and the covers follow on the next turn of the run loop, keeping the images of
  items still there. With an outline view from a nib, call `reloadCoverFlow()` after changing its rows.
- An override of `coverFlowView(_:didSelectItemAt:)` or `coverFlowView(_:startResizingWith:)` calls `super` to keep
  the selection sync and the divider dragging. The controller implements only those two and the two required data
  source methods: do not call `super` from the title, subtitle, dragging, deleting or stabilizing methods.

Objective-C: `NSCoverFlowViewDataSource` (`-numberOfItemsInCoverFlowView:`, `-coverFlowView:imageForItemAtIndex:`,
`-coverFlowView:titleForItemAtIndex:`, `-coverFlowView:subtitleForItemAtIndex:`,
`-coverFlowView:pasteboardWriterForItemAtIndex:`, `-coverFlowView:removeItemsAtIndexes:`),
`NSCoverFlowViewDelegate` (`-coverFlowView:didSelectItemAtIndex:`, `-coverFlowView:performPrimaryActionForItemAtIndex:`,
`-coverFlowViewWillStabilize:`, `-coverFlowViewDidStabilize:`, `-coverFlowView:startResizingWithEvent:`);
`-[NSCoverFlowView setSelectedIndex:animated:]`, `-reloadItemsAtIndexes:`, `-indexOfItemAtPoint:`, `style` with
`NSCoverFlowViewStyleSolid` / `NSCoverFlowViewStyleBluish`; `NSCoverFlowViewController`'s `coverFlowView`,
`splitView`, `-reloadCoverFlow`.

```objc
@interface AlbumsViewController : NSViewController <NSCoverFlowViewDataSource, NSCoverFlowViewDelegate>
@end

@implementation AlbumsViewController

- (void)loadView {
    NSCoverFlowView *coverFlowView = [[NSCoverFlowView alloc] initWithFrame:NSZeroRect];
    coverFlowView.dataSource = self;
    coverFlowView.delegate = self;
    coverFlowView.style = NSCoverFlowViewStyleBluish;
    self.view = coverFlowView;
}

- (NSInteger)numberOfItemsInCoverFlowView:(NSCoverFlowView *)coverFlowView {
    return (NSInteger)self.albums.count;
}

- (nullable NSImage *)coverFlowView:(NSCoverFlowView *)coverFlowView imageForItemAtIndex:(NSInteger)index {
    return self.albums[(NSUInteger)index].artwork;
}

- (nullable NSString *)coverFlowView:(NSCoverFlowView *)coverFlowView titleForItemAtIndex:(NSInteger)index {
    return self.albums[(NSUInteger)index].title;
}

- (void)coverFlowView:(NSCoverFlowView *)coverFlowView performPrimaryActionForItemAtIndex:(NSInteger)index {
    [self playAlbum:self.albums[(NSUInteger)index]];
}

@end
```

**Adopting**: replace the carousel view and its per-frame transform code with one `NSCoverFlowView`, turn the
model-to-cover code into the data source's image and title methods, and call `reloadData()` where the carousel was
rebuilt. For a cover view above a list, subclass `NSCoverFlowViewController`, move the list's data source into it,
and delete the split view and the selection syncing.

## List and scroll view controllers — `NSTableViewController` and friends (0.7.0+)

`UITableViewController` and `UICollectionViewController` for AppKit, plus outline and browser
counterparts. Each builds the scroll view, the list view and its column, makes itself the `dataSource`
and `delegate` before `viewDidLoad`, and hands keyboard focus to the list when an
`NSNavigationController` shows the page.

**Replaces**: `loadView` / `viewDidLoad` code that creates an `NSScrollView`, a table or outline view, an
`NSTableColumn` (and `outlineTableColumn`), sets `headerView = nil`, `documentView`, `dataSource` and
`delegate`; `override var preferredFirstResponder: NSResponder? { tableView }`; an `NSStackView` form
in a scroll view with width constraints, a flipped wrapper or flipped `NSClipView` subclass, and inset
bookkeeping.

```swift
final class LibraryViewController: NSOutlineViewController {
    private var dataSource: NSOutlineViewDiffableDataSource<LibraryItem>!

    init() { super.init(style: .sourceList) }
    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func viewDidLoad() {
        super.viewDidLoad()
        outlineView.floatsGroupRows = false
        dataSource = NSOutlineViewDiffableDataSource(outlineView: outlineView) { outlineView, column, row, item in
            outlineView.dequeueConfiguredReusableCellView(using: self.cellRegistration, ofColumn: column,
                                                          forRow: row, item: item)
        }
    }

    // Delegate methods are overrides, as in a UITableViewController subclass.
    override func outlineViewSelectionDidChange(_ notification: Notification) { … }
}

let gallery = NSCollectionViewController(collectionViewLayout: compositionalLayout)
let browserPage = NSBrowserViewController()        // an NSViewBasedBrowser in the safe area
let settingsPage = NSScrollViewController(documentView: settingsStackView)
```

- `NSTableViewController(style:)` / `NSOutlineViewController(style:)` — one column that follows the
  table's width, no header; `.automatic` becomes a source list inside a sidebar. Add columns or a header
  in `viewDidLoad`.
- `NSCollectionViewController(collectionViewLayout:)` — selectable; a flow layout when built with `init()`.
- `NSBrowserViewController` — configure `titled`, `maxVisibleColumns` and the rest in `viewDidLoad`, then
  install the `NSBrowserDiffableDataSource`.
- `NSScrollViewController<DocumentView>` — `scrollDirection` (`NSCollectionView.ScrollDirection`) picks the
  axis; an Auto Layout document view is kept as wide as what is visible and at least as tall.
- Subclass with a custom list class through `class var tableViewClass` / `collectionViewClass` /
  `browserClass`; a nib or storyboard connects the `tableView` / `outlineView` / `collectionView` /
  `browser` / `scrollView` outlet.

Objective-C: `-initWithStyle:`, `-initWithCollectionViewLayout:`, `-initWithDocumentView:`, `tableView`,
`outlineView`, `collectionView`, `browser`, `scrollView`, `documentView`, `+tableViewClass`.

**Adopting**: make the controller the subclass of the matching class, delete the hand-built scroll view,
column and wiring, and keep the data source and cell configuration in `viewDidLoad`.

## Cell and item registration

**Replaces**: `NSUserInterfaceItemIdentifier` constants; `register(_:forIdentifier:)` followed by
`makeView(withIdentifier:owner:) as? MyCell`; `register(_:forItemWithIdentifier:)` followed by
`makeItem(withIdentifier:for:) as! MyItem`.

```bash
rg -n -e 'makeItem\(withIdentifier:' -e 'forItemWithIdentifier:' -e 'register\([^)]*forIdentifier:' \
      -e 'NSUserInterfaceItemIdentifier\(' -e 'makeView\(withIdentifier:[^)]*\)\s*as[!?]'
rg -n -e 'makeItemWithIdentifier:forIndexPath:|registerClass:forItemWithIdentifier:|registerNib:forIdentifier:|makeViewWithIdentifier:owner:'
```

```swift
// Create each registration once and keep it in a stored property.
private lazy var cellRegistration = NSTableView.CellRegistration<NSTableCellView, Contact> { cell, column, row, contact in
    var content = cell.defaultContentConfiguration()
    content.text = contact.name
    cell.contentConfiguration = content
}
private lazy var rowRegistration = NSTableView.RowRegistration<NSTableRowView, Contact> { rowView, row, contact in }
private let itemRegistration = NSCollectionView.ItemRegistration<NSCollectionViewListItem, Photo> { item, indexPath, photo in
    var content = item.defaultContentConfiguration()
    content.text = photo.title
    item.contentConfiguration = content
}
private let headerRegistration = NSCollectionView.SupplementaryRegistration<NSView>(
    elementKind: NSCollectionView.elementKindSectionHeader) { view, kind, indexPath in }

// In a provider or a classic delegate method:
tableView.dequeueConfiguredReusableCellView(using: cellRegistration, ofColumn: column, forRow: row, item: contact)
tableView.dequeueConfiguredReusableRowView(using: rowRegistration, forRow: row, item: contact)
collectionView.dequeueConfiguredReusableItem(using: itemRegistration, for: indexPath, item: photo)
collectionView.dequeueConfiguredReusableSupplementary(using: headerRegistration, for: indexPath)
```

`NSOutlineView` has the same three: `CellRegistration`, `RowRegistration`,
`SectionHeaderRegistration`. Nib-based forms: `init(cellNib:handler:)`, `init(rowNib:handler:)`,
`init(itemNib:handler:)`, `init(supplementaryNib:elementKind:handler:)`.

Objective-C: `+registrationWithCellClass:configurationHandler:` (and `…CellNib:`, `…RowClass:`,
`…SectionHeaderClass:`, `…ItemClass:`, `…SupplementaryClass:elementKind:`);
`-dequeueConfiguredReusableCellViewWithRegistration:ofColumn:forRow:item:`,
`-dequeueConfiguredReusableRowViewWithRegistration:forRow:item:`,
`-dequeueConfiguredReusableSectionHeaderViewWithRegistration:forRow:item:`,
`-dequeueConfiguredReusableItemWithRegistration:forIndexPath:item:`,
`-dequeueConfiguredReusableSupplementaryViewWithRegistration:forIndexPath:`.

**Adopting**: delete the identifier constants and `register` calls; configuration code moves from
`viewFor` into the handler. Registrations work in classic delegate methods too — a diffable data
source is not required.

## Updating content in place — reconfigure (0.24.0+)

**Replaces**: `reloadData(forRowIndexes:columnIndexes:)`, `reloadItem(_:)` and `reloadItems(at:)` called only so that
rows or items show their model's new values, and the `noteHeightOfRows(withIndexesChanged:)` that often follows them;
`snapshot.reloadItems(_:)` called for the same reason.

```bash
rg -n -e 'reloadData\(forRowIndexes:' -e 'reloadItem\(' -e 'reloadItems\(at:' -e 'noteHeightOfRows\(withIndexesChanged:'
rg -n -e 'reloadDataForRowIndexes:columnIndexes:|reloadItem:|reloadItemsAtIndexPaths:|noteHeightOfRowsWithIndexesChanged:'
```

```swift
// The data source is asked for each row again and gets back the cell view it already shows.
tableView.reconfigureRows(at: IndexSet(changedRows))
tableView.reconfigureRows(at: IndexSet(changedRows), columnIndexes: IndexSet(integer: 1))
outlineView.reconfigureItems([changedItem])
collectionView.reconfigureItems(at: [IndexPath(item: 3, section: 0)])
```

The cell provider — or `tableView(_:viewFor:row:)`, `collectionView(_:itemForRepresentedObjectAt:)` — runs as it always
does. Dequeuing through a registration, or with `makeView(withIdentifier:owner:)` / `makeItem(withIdentifier:for:)` and
the identifier the cell was dequeued with, returns the existing cell instead of one from the reuse queue, without
`prepareForReuse`: configure it and return it. The row keeps its selection and the first responder, and the cell keeps
any state of its own. Rows and items that are not on screen are skipped; they are configured when they scroll in. With
automatic row heights, or heights from the delegate, the rows are measured again; a self-sizing collection view item is
measured again at the next layout pass.

Objective-C: `-[NSTableView reconfigureRowsAtIndexes:]`, `-reconfigureRowsAtIndexes:columnIndexes:`,
`-[NSOutlineView reconfigureItems:]`, `-[NSCollectionView reconfigureItemsAtIndexPaths:]`.

**In a snapshot**: record the request on the snapshot, and the data source carries it out when it applies the snapshot.

```swift
var snapshot = dataSource.snapshot()
snapshot.reconfigureItems([changedItem])
dataSource.apply(snapshot)
```

`NSOutlineViewDiffableSectionDataSource` and `NSTableViewDiffableReorderableDataSource` reconfigure those items after the
snapshot's other changes when the apply animates differences. AppKit's `NSTableViewDiffableDataSource` and
`NSCollectionViewDiffableDataSource` reload them instead; with those, apply the snapshot and then call the view's method.
Objective-C records the request with `-reconfigureItemsWithIdentifiers:` from `@import AppKitPlus.SPI;`.

**Adopting**: replace each `reloadData(forRowIndexes:columnIndexes:)` + `noteHeightOfRows(withIndexesChanged:)` pair
with one `reconfigureRows(at:)`. Keep reloading where a row needs a cell of another class or identifier: reconfigure
raises when the provider dequeues another identifier or returns another cell.

## Cell content — `NSListContentConfiguration`

**Replaces**: `cell.textField?.stringValue = …` / `cell.imageView?.image = …` in `viewFor`; cell
subclasses that lay out their own title, subtitle and icon subviews.

```bash
rg -n -e '\.(textField|imageView)\??\.(stringValue|attributedStringValue|image)\s*=' \
      -e 'class \w+\s*:\s*NS(TableCellView|TableRowView)\b'
```

```swift
var content = cell.defaultContentConfiguration()        // .cell()
content.image = NSImage(systemSymbolName: "person.crop.circle", accessibilityDescription: nil)
content.text = contact.name
content.secondaryText = contact.role
content.imageProperties.maximumSize = NSSize(width: 20, height: 20)
content.secondaryTextProperties.color = .secondaryLabelColor
cell.contentConfiguration = content
```

Styles: `.cell()` (text with secondary text below), `.valueCell()` (secondary text beside the text),
`.header()`, `.footer()`. Each takes its fonts, colours and symbol size from the table it sits in — the
table's row size and style — the way AppKit's own table cells do, and inside a source-list table each
takes the sidebar look by itself. For the sidebar look outside a table, set
`traitOverrides.tableViewStyle = .sourceList` on the host.

Properties: `image`, `imageProperties` (`preferredSymbolConfiguration`, `tintColor`, `cornerRadius`,
`maximumSize`, `reservedLayoutSize`), `text` / `attributedText` / `textProperties`, `secondaryText` /
`secondaryAttributedText` / `secondaryTextProperties`, `directionalLayoutMargins`,
`prefersSideBySideTextAndSecondaryText`, `imageToTextPadding`, `textToSecondaryTextHorizontalPadding`,
`textToSecondaryTextVerticalPadding`. Text properties: `font`, `color`, `colorTransformer`,
`alignment`, `lineBreakMode`, `numberOfLines`, `adjustsFontSizeToFitWidth`, `minimumScaleFactor`,
`transform`.

Outside a cell: `NSListContentView(configuration:)`, with `textLayoutGuide`,
`secondaryTextLayoutGuide` and `imageLayoutGuide` for aligning neighbours.

Custom content: a type conforming to `NSContentConfiguration` (`makeContentView()`,
`updated(for:)`) whose view conforms to `NSContentView` (`configuration`).

Objective-C: `+cellConfiguration` (and the other `+…Configuration` styles), `contentConfiguration`,
`-initWithConfiguration:`.

**Adopting**

- Use plain `NSTableCellView` (or a class-based registration) and delete the `textField` / `imageView`
  outlets and subviews the old cell carried. Your own extra subviews go into
  `configurationContentView`.
- Two-line styles need rows tall enough for two lines: `tableView.usesAutomaticRowHeights = true`,
  or `prefersSideBySideTextAndSecondaryText = true` to keep one line.
- In an `NSCollectionView`, set `collectionView.traitOverrides.tableViewStyle = .sourceList` (or
  another style) for list and sidebar looks; tables and outlines provide their style themselves.

## Search matches in long rows — `NSLabel.focusedRange` (0.31.0+)

A line too long for its row is cut around the part you name, so a match in the middle of the line stays in view.
`NSLineBreakMode` cuts the start, the middle or the end, whatever is there.

**Replaces**: a found line cut down around its match by a number of characters, or by measuring in a loop, and cut again
when the column resizes; `.byTruncatingHead` or `.byTruncatingMiddle` chosen in the hope of showing the match.

```bash
rg -n -e 'byTruncating(Head|Middle)' -e '"(…|\.\.\.)" *\+|\+ *"(…|\.\.\.)"' -e 'matchRange|highlightRange'
```

With an `NSLabel` in the row, set the text, then the range:

```swift
let highlightedLine = NSMutableAttributedString(string: result.line, attributes: [
    .font: NSFont.systemFont(ofSize: 13),
    .foregroundColor: NSColor.labelColor,
])
highlightedLine.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: 13), range: result.matchRange)
cell.lineLabel.attributedText = highlightedLine
cell.lineLabel.focusedRange = result.matchRange   // an NSRange, in UTF-16 code units
```

The label cuts the text again whenever its width, its font or `numberOfLines` changes. Setting `text` or
`attributedText` resets the range, so a reused row starts without one. Each end that is cut shows "…", a line break
shows as "↵", and attributes stay on the text they were on. With `numberOfLines = 2` the match goes into the first line,
or the second where it is close to the end of the text.
`text`, the intrinsic size, the expansion tooltip and what VoiceOver reads stay those of the whole line.

With an `NSTextField`, give the field a text cut to its width, and cut the whole line again when the width changes:

```swift
final class SearchResultCellView: NSTableCellView {
    var line = NSAttributedString() { didSet { shownWidth = nil; needsLayout = true } }
    var matchRange = NSRange(location: NSNotFound, length: 0) { didSet { shownWidth = nil; needsLayout = true } }
    private var shownWidth: CGFloat?

    override func layout() {
        super.layout()
        guard let textField, textField.bounds.width != shownWidth else { return }
        shownWidth = textField.bounds.width
        // A text field insets its text by 2 points on each side.
        textField.attributedStringValue = line.truncated(
            toWidth: textField.bounds.width - 4, maximumNumberOfLines: 1, focusedOn: matchRange)
    }
}
```

`truncated(toWidth:maximumNumberOfLines:focusedOn:)` returns the receiver when it fits. It also serves text you draw
yourself, and can be called from any thread.

Objective-C: `focusedRange`, `-attributedStringByTruncatingToWidth:maximumNumberOfLines:focusedOnRange:`.

## Backgrounds and state — `NSBackgroundConfiguration`, configuration state

Four hosts take a `contentConfiguration` and a `backgroundConfiguration` and re-resolve them from their
state: `NSTableCellView`, `NSTableRowView`, `NSTableSectionHeaderView`, and `NSCollectionViewItem` /
`NSCollectionViewListItem`.

**Replaces**: `drawSelection(in:)` / `drawBackground(in:)` overrides; restyling inside
`override var isSelected` / `highlightState` / `backgroundStyle` / `isEmphasized`; per-cell tracking
areas for hover; `reloadData(forRowIndexes:columnIndexes:)` just to restyle; row feedback for drops
(`drawDraggingDestinationFeedback(in:)`, `highlightState == .asDropTarget`).

```bash
rg -n -e 'override func draw(Background|Selection)\(in' -e 'override var (isSelected|highlightState|backgroundStyle|isEmphasized)\b' \
      -e 'NSTrackingArea\(|updateTrackingAreas' -e 'reloadData\(forRowIndexes' \
      -e 'drawDraggingDestinationFeedback|isTargetForDropOperation|asDropTarget'
```

```swift
// Closure form, set when the cell is configured.
cell.configurationUpdateHandler = { cell, state in
    var content = cell.defaultContentConfiguration().updated(for: state)
    content.text = item.title
    content.textProperties.font = .systemFont(ofSize: 13, weight: state.isSelected ? .semibold : .regular)
    cell.contentConfiguration = content

    var background = NSBackgroundConfiguration.listCell().updated(for: state)
    if state.isHovered && !state.isSelected { background.backgroundColor = .quaternaryLabelColor }
    if state.isTargeted { background.backgroundColor = .selectedContentBackgroundColor }
    cell.backgroundConfiguration = background
}

// Subclass form.
final class ProjectItem: NSCollectionViewListItem {
    var project: Project? { didSet { setNeedsUpdateConfiguration() } }

    override func updateConfiguration(using state: NSCollectionViewItemConfigurationState) {
        super.updateConfiguration(using: state)
        var content = defaultContentConfiguration().updated(for: state)
        content.text = project?.name
        contentConfiguration = content
    }
}

// A row view that paints its own hover and selection background.
final class HoverRowView: NSTableRowView {
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        selectionHighlightStyle = .none          // the background configuration draws selection instead
        setNeedsUpdateConfiguration()
    }

    override func updateConfiguration(using state: NSTableRowViewConfigurationState) {
        super.updateConfiguration(using: state)
        guard state.isHovered || state.isSelected else { backgroundConfiguration = nil; return }
        var background = NSBackgroundConfiguration.clear()
        background.backgroundColor = state.isSelected ? .selectedContentBackgroundColor : .quaternaryLabelColor
        background.cornerRadius = 8
        backgroundConfiguration = background
    }
}
```

Background styles: `.clear()`, `.listCell()`, `.listHeader()`, `.listFooter()`, `.boardCard()` (0.27.0+; the
card shell of `NSBoardView` and the default background of `NSBoardCardView`, usable on any collection item). Properties:
`backgroundColor`, `backgroundColorTransformer`, `cornerRadius`, `backgroundInsets`, `visualEffect`,
`image`, `customView`, `strokeColor`, `strokeWidth`, `strokeOutset`, `shadowProperties`.

State: every host's state has `isSelected`, `isHighlighted`, `isHovered`, `isDisabled`, `isFocused`,
`dropState` / `isTargeted`, `dragState`, `traitCollection`, and custom keys through a subscript. Row and
cell states add `isExpanded`, `isPreviousRowSelected`, `isNextRowSelected`, `isPinned`, `isSwiped`,
`isReordering` (cells also `isEditing`); section headers add `isExpanded`. `dragState` is `.dragging` for
the rows of a drag a table or outline view with a `dragDelegate` or `dropDelegate` began (0.24.0+).
Values your app knows better — editing, reordering, dragging elsewhere — go in by overriding
`configurationState`:

```swift
override var configurationState: NSTableCellViewConfigurationState {
    var state = super.configurationState
    state.isEditing = isRenaming
    return state
}
```

Use `isTargeted` to ask "is this the drop target". Spring loading comes from an
`NSSpringLoadedInteraction` on the cell with `.continuousActivation` in its options (see
[interactions-and-controls](interactions-and-controls.md)).

Members on each host: `contentConfiguration`, `backgroundConfiguration`,
`defaultContentConfiguration()`, `configurationState`, `setNeedsUpdateConfiguration()`,
`updateConfiguration(using:)`, `configurationUpdateHandler`,
`automaticallyUpdatesContentConfiguration`, `automaticallyUpdatesBackgroundConfiguration`,
`configurationContentView`, `directionalLayoutMargins`. Objective-C:
`-updateConfigurationUsingState:`, `-setNeedsUpdateConfiguration`.

**Adopting**

- Build configurations inside the handler or `updateConfiguration(using:)` from
  `.updated(for: state)`, as above.
- Delete the `draw…` overrides, the state-driven `didSet` restyling, the per-cell tracking areas and
  the restyling reloads.
- Outline group headers that show their expansion state become a
  `NSOutlineView.SectionHeaderRegistration<NSTableSectionHeaderView, Section>` whose handler reads
  `state.isExpanded`.

## Accessories — `NSViewAccessory`

**Replaces**: controls hand-built into cells and items — an info button, a checkmark image, a count
label, a pop-up chevron, a leading status dot, a hover-revealed "…" button that rebuilds the row's
context menu by hand, an info button that shows a popover, a status symbol, a spinner or progress
bar, an unread-count capsule, a switch, a −/+ stepper, a small button, a narrow slider — and the
tracking areas that show them on hover.

```bash
rg -l 'class \w+\s*:\s*NS(TableCellView|CollectionViewItem|CollectionViewListItem)' \
  | xargs rg -n 'NSButton\(|NSPopUpButton\(|NSImageView\(|systemSymbolName: "(checkmark|info\.circle)'
```

```swift
tableView.menu = rowMenu                                                // the right-click menu
cell.accessories = [                                                    // leading → trailing
    .customView(configuration: .init(customView: statusDot, placement: .leading())),
    .label(text: "\(item.count)", options: .init(tintColor: .secondaryLabelColor)),
    .popUpMenu(priorityMenu),                                           // choose one value
    .actionMenu(displayed: .whenHovered),                               // "…" = the row's context menu
    .detail(displayed: .whenHovered, popover: { _ in InfoViewController(item: item) }),
    .checkmark(options: .init(isHidden: !item.isChosen, reservedLayoutWidth: .standard)),
]

cell.accessories = [                                                    // display only (0.20.0+)
    .image(NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Secured")!),
    .progress(download.fractionCompleted, style: .bar),                 // nil = spinner
    .badge(count: mailbox.unreadCount),                                 // AppKit's menu-badge look
]

cell.accessories = [                                                    // controls (0.20.0+)
    .switch(isOn: setting.isOn) { isOn in model.setOn(isOn, for: setting) },
    .stepper(value: zoom, in: 25...400, step: 25, valueText: { "\(Int($0))%" }) { zoom = $0 },
    .button(image: NSImage(systemSymbolName: "eject.fill", accessibilityDescription: "Eject")!) { eject() },
    .slider(value: output.volume) { output.volume = $0 },
]
cell.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
```

`.popUpMenu` is for choosing a value; `.actionMenu` is for commands. `.actionMenu` takes no menu: it
opens the menu a right-click on that row opens — the table's `menu` — with `clickedRow` /
`clickedColumn` naming the row, the right-click highlight ring, and the table's cleanup afterwards, so
a menu delegate written for right-clicks works unchanged. A row that needs its own menu sets it on
the cell view's `menu`. `.detail(popover:)` shows a popover anchored to the info button, sized to its
content (the view controller's `preferredContentSize`, else its view's fitting size — plain Auto
Layout content needs neither a frame nor a preferred size). The closure runs on every opening and
receives an `NSViewAccessory.PopoverPresentation`: set `behavior` (default `.transient`), `animates` or
`contentSize` there, and keep it to `close()` the popover from its content.
`.detail(displayed:options:actionHandler:)` stays for anything else, such as a sheet.

`.image`, `.progress` and `.badge` (0.20.0+) only show something: a click on them reaches the
row, and on an emphasized selection they turn the contrasting colour by themselves. Several of one
kind may share a row. To move a progress on, assign `accessories` again with the new fraction — the
view is updated in place.

`.avatar(initials:options:)` / `.avatar(image:options:)` (0.27.0+) show a person: a circle filled with
`tintColor` (system grey when nil) and white initials, or an image cut to a circle; `options.diameter`
(default 20) and `options.name` — the tooltip, and what a board card's accessibility label reads. Like the
other display-only accessories it takes no clicks; its circle keeps its colours on an emphasized row.

`.switch`, `.stepper`, `.button` and `.slider` (0.20.0+) are AppKit's own controls. Their
closures run when the user acts on them, never when `accessories` is assigned again with other
values: set the model in the closure and reassign from the model — the control is updated in place,
so a slider being dragged is not interrupted.

For an `NSCollectionViewListItem` set `item.accessories`. Placement relative to another accessory:
`.trailing(at: NSViewAccessory.Placement.position(after: .checkmark()))`. `reservedLayoutWidth`
lines the accessories up across rows.

Objective-C: `NSViewAccessoryDetail` (`actionHandler`, `popoverContentViewControllerProvider`, which
receives an `NSViewAccessoryPopoverPresentation`), `NSViewAccessoryCheckmark`,
`NSViewAccessoryPopUpMenu`, `NSViewAccessoryActionMenu`, `NSViewAccessoryLabel`,
`NSViewAccessoryCustomView`; `NSViewAccessoryImage`, `NSViewAccessoryProgress`,
`NSViewAccessoryBadge`, `NSViewAccessorySwitch`, `NSViewAccessoryStepper`, `NSViewAccessoryButton`,
`NSViewAccessorySlider` (0.20.0+); `NSViewAccessoryAvatar` (0.27.0+); `-[NSView setAccessories:]`.

**Adopting**: delete the hand-built controls and their constraints; the cell content moves aside for
the accessories on its own. Selection changes from a pop-up accessory arrive in
`selectedElementDidChangeHandler`. A "…" button that rebuilt the row's menu, or set up `clickedRow`
itself, becomes `.actionMenu` with the one menu kept on the table. Hover-only accessories stay on
screen while their menu or popover is open, and every clickable accessory is published as an
accessibility custom action of its cell — delete hand-written custom actions that duplicated them,
and keep only the cell's own (they are listed first).

## SwiftUI in cells — `NSHostingConfiguration`

**Replaces**: an `NSHostingView(rootView:)` embedded in an `NSTableCellView` or
`NSCollectionViewItem`, pinned with constraints and updated through `rootView` on reuse.

`NSHostingConfiguration` is in the `AppKitPlusSwiftUI` product, which brings AppKitPlus along
(0.26.0+; before it, in `AppKitPlus`). A file that uses it imports both, and a target linking
`AppKitPlusStatic` depends on `AppKitPlusSwiftUIStatic`:

```swift
import AppKitPlus
import AppKitPlusSwiftUI
import SwiftUI
```

```bash
rg -l 'class \w+\s*:\s*NS(TableCellView|CollectionViewItem)' | xargs rg -n 'NSHostingView\(rootView:|\.rootView\s*='
```

```swift
private lazy var registration = NSTableView.CellRegistration<NSTableCellView, Mailbox> { cell, _, _, mailbox in
    cell.configurationUpdateHandler = { cell, state in
        cell.contentConfiguration = NSHostingConfiguration {
            MailboxRow(mailbox: mailbox, isSelected: state.isSelected)
        }
        .margins(.horizontal, 8)
        .margins(.vertical, 4)
    }
}
tableView.usesAutomaticRowHeights = true
```

Modifiers: `.background { … }`, `.background(_:)` with a `ShapeStyle`, `.margins(_:_:)`,
`.minSize(width:height:)`. SwiftUI content reads the host's traits through
`EnvironmentValues.hostTraitCollection`, or through an `EnvironmentKey` that conforms to
`NSTraitBridgedEnvironmentKey` — both in `AppKitPlusSwiftUI` too.

**Adopting**: delete the hosting view, its constraints and the reuse code; pass cell state into the
SwiftUI view as an input, as above.

## Empty and loading states — `NSContentUnavailableConfiguration`

**Replaces**: empty-state labels, stacks and images toggled with `isHidden = items.isEmpty`; spinner
overlays while loading; a "No Results" label tied to a search field.

```bash
rg -n -i -e '(empty|placeholder|noResults?|noContent)(State)?(View|Label)' -e '\.isHidden\s*=\s*!?\s*[\w.]+\.isEmpty'
```

```swift
final class LibraryViewController: NSViewController {
    var items: [Item] = [] { didSet { setNeedsUpdateContentUnavailableConfiguration() } }
    var isLoading = false { didSet { setNeedsUpdateContentUnavailableConfiguration() } }
    var query = "" { didSet { setNeedsUpdateContentUnavailableConfiguration() } }

    override func viewDidLoad() {
        super.viewDidLoad()
        setNeedsUpdateContentUnavailableConfiguration()
    }

    override var contentUnavailableConfigurationState: NSContentUnavailableConfigurationState {
        var state = super.contentUnavailableConfigurationState
        state.searchText = query
        return state
    }

    override func updateContentUnavailableConfiguration(using state: NSContentUnavailableConfigurationState) {
        if isLoading {
            contentUnavailableConfiguration = NSContentUnavailableConfiguration.loading()
        } else if items.isEmpty {
            var configuration = state.searchText?.isEmpty == false
                ? NSContentUnavailableConfiguration.search()
                : NSContentUnavailableConfiguration.empty()
            configuration.text = "No Items"
            configuration.secondaryText = "Add an item to get started."
            configuration.button = .push()
            configuration.button.title = "Add Item"
            configuration.buttonProperties.primaryAction = NSAction { [weak self] _ in self?.addItem() }
            contentUnavailableConfiguration = configuration
        } else {
            contentUnavailableConfiguration = nil
        }
    }
}
```

On macOS 14 and later, `@Observable` properties read inside
`updateContentUnavailableConfiguration(using:)` schedule the next update by themselves.

**One part of a window** — a list of search results, a sidebar — gets its own empty state from the same
members on that view: every `NSView` has `contentUnavailableConfiguration`,
`contentUnavailableConfigurationState`, `setNeedsUpdateContentUnavailableConfiguration()` and
`updateContentUnavailableConfiguration(using:)`, and the overlay covers that view only. For a list, use the
scroll view that holds it:

```swift
func showResults(_ results: [SearchResult]) {
    resultsScrollView.contentUnavailableConfiguration = results.isEmpty ? NSContentUnavailableConfiguration.search() : nil
}
```

`NSContentUnavailableView(configuration:)` is the view itself, for laying one out by hand.

The content is in the middle of the view's safe area (0.33.0+), so a toolbar or an accessory bar over the
view needs no margins; on an older release add their height to `directionalLayoutMargins`.

An empty state written in SwiftUI is assigned the same way —
`contentUnavailableConfiguration = NSHostingConfiguration { EmptyLibraryView() }`, with
`import AppKitPlusSwiftUI` — and so is a content
configuration of your own; its `updated(for:)` receives the `NSContentUnavailableConfigurationState`,
`searchText` included.

Objective-C: `+emptyConfiguration`, `+loadingConfiguration`, `+searchConfiguration`;
`contentUnavailableConfiguration`, `-setNeedsUpdateContentUnavailableConfiguration`,
`-updateContentUnavailableConfigurationUsingState:`.

**Adopting**: delete the overlay views and their `isHidden` toggling; each input that affects the
empty state calls `setNeedsUpdateContentUnavailableConfiguration()`.

## Xcode-style icons — `NSIcon`, `NSIconView` (0.15.0+)

**Replaces**: list icons drawn by hand — a coloured rounded square with a letter (`C` for a class, `M` for a
method) made with `NSImage(size:flipped:drawingHandler:)` or a layer; an image swapped for a white version
in selected rows, or faded while the window is in the background; a menu item image redrawn for its
highlighted state.

```bash
rg -n -e 'NSImage\(size:.*flipped:.*drawingHandler' -e 'imageWithSize:.*flipped:.*drawingHandler:' \
      -e 'backgroundStyle\s*==\s*\.emphasized' -e 'NSBackgroundStyleEmphasized' \
      -e 'NSWindow\.(didBecomeKey|didResignKey)Notification' -e 'NSWindow(DidBecomeKey|DidResignKey)Notification'
```

```swift
// Xcode's own icons
let classIcon = NSIcon.codeSymbolIcon(named: .class)        // "C" on a purple squircle
let languageIcon = NSIcon.languageIcon(forIdentifier: "ja")
let frameIcon = NSIcon.stackFrameIcon(libraryPath: frame.libraryPath, isUserCode: frame.isUserCode)

// An icon of your own in the same style
let specification = NSGeneratedIconSpecification(letters: "Db", shape: .squircle,
                                                 backgroundColor: NSIconColor.teal.color, glyphColor: nil)
let databaseIcon = NSIcon(generatedIconSpecification: specification)

// In a table cell: the icon view follows the row's selection and the window's key state
let iconView = NSIconView(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
iconView.icon = classIcon
iconView.dimsColorIconsInBackgroundWindows = true
cellView.addSubview(iconView)
cellView.imageView = iconView.imageViewForTableCellView

// In a menu: the highlighted item shows the icon's highlighted image
menuItem.icon = classIcon
```

Variants: `icon.forInactivePane()`, `icon.forFileStatus(.missing)`, `icon.withBadgeImage(_:)`,
`icon.withSymbolConfiguration(_:)`. Other icons: `NSIcon(colorImage:highlightedImage:)`,
`NSIcon(templateImage:contentTintColor:)`,
`NSIcon.slashedIcon(symbolName:primaryConfiguration:highlightConfiguration:)`. Anywhere an image goes:
`icon.image(of:)` and `icon.highlightedImage(of:)`.

A specification has a shape (`.square`, `.circle`, `.squircle`, `.hexagon`, `.diamond`, `.none`), a
glyph (`init(letters:…)`, `init(symbolName:…)`, `init(symbolImage:…)`, `init(image:…)`), and
`glyphPunchesThrough`, `glyphOffset`, `minimumMeasuredContent`, `maximumGlyphWeight`, `symbolScale`;
`image` and `selectedImage` draw it. `NSIconColor` names Xcode's 28 colours; `.color` gives the
`NSColor`.

Objective-C: `+[NSIcon codeSymbolIconNamed:]` with the `NSCodeSymbolIconName…` constants,
`+languageIconForIdentifier:`, `+stackFrameIconForLibraryPath:isUserCode:`,
`+iconWithGeneratedIconSpecification:`, `NSIconColorGetColor()`, `NSMenuItem.icon`.

**Adopting**

- Delete the drawing code and the per-state images; keep one `NSIcon` per kind of row.
- Replace the cell's `NSImageView` with an `NSIconView` and hand its `imageViewForTableCellView` to
  `cellView.imageView`, so dragging and accessibility still find the cell's image.
- Delete the `backgroundStyle` overrides that swapped images and the key-window observers that faded them.

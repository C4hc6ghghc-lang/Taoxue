import PDFKit
import PencilKit
import PhotosUI
import SwiftUI
import UIKit

struct Editor: View {
    @Binding var book: Book
    @AppStorage(InterfaceStyle.key) var style = InterfaceStyle.simple
    @State var tray = EditorTray()
    @State var pdfRequest: PDFRequest?
    @State var pdfDelivery: PDFDelivery?
    @State var switching = false
    @State var nextDocument: UUID?
    @State var pageTrail = PageTrail()
    @State var catalogStart: PageVisit?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.horizontalSizeClass) var size
    @Environment(\.palette) var colors
    @Environment(\.scenePhase) private var phase

    @StateObject var link = CanvasLink()
    @StateObject var firstLink = CanvasLink()
    @StateObject var secondLink = CanvasLink()
    @State var focus: DeskSlot = .main
    @State var desk = Workspace()
    @GestureState var dividerPreview: DividerPreview?
    @State var writingSize = CGSize.zero
    @State var draftRequest: DraftRequest?
    @State var memo: PageAddress?
    @State var noteSpace = NoteSpace()
    @State var marginControls: UUID?
    @State var openText = false
    @AppStorage("memo.dock.fraction") var noteFraction = 0.45
    @State var quietWriting = false
    @AppStorage("writing.floating") var floating = false
    @AppStorage("writing.automatic") var automatic = false
    @State private var pace = ImmersionPace()
    var usesFloatingBar: Bool {
        style == .simple && floating && FloatingLayout(size: writingSize, header: desk.open && !quietWriting).canFloat
    }
    @State var solo: DeskSlot?
    @State var editPaper: PageAddress?
    @State var clear: PageAddress?
    @State var directory: DeskSlot?
    @State var notesOnly = false
    @State var photoPicker = false
    @State var timer = false
    @State var appearance = false
    @State var panSettings = false
    @State var settings = false
    @State var preparing = false
    @State var library = false
    @State var side: PageDestination?
    @State var opened: PageDestination?
    @State var paneWidth = 0.38
    @State var startWidth: Double?
    @State var typing: Element?
    @State var editingPin: Element?
    @State var photo: PhotosPickerItem?
    @State var sparkSlot = DeskSlot.main
    @State var sparks: CGPoint?
    @State var tools = Tools()
    @State var lastWriter = Instrument.pen
    @State var pens = PenRack()
    @AppStorage("ink.rack.v20") private var savedPens = Data()
    @State private var ready = false
    @AppStorage("ink.color") var savedColor = 0x111111
    @AppStorage("ink.width") private var savedWidth = 3.0
    @AppStorage("ink.pencilOnly.iPad") private var pencilOnlyOnPad = false
    @AppStorage("split.documentFirst") private var documentFirst = true
    @AppStorage("annotate.continuous") var continuous = true
    @AppStorage("notebook.continuous") var notebookContinuous = false
    @AppStorage("ink.neaten") private var tidy = false

    var leaf: Leaf { book.pages[book.current] }
    var tablet: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    var wide: Bool { tablet && size == .regular }
    var allowsTwo: Bool { tablet && writingSize.width >= 880 }
    var stacked: Bool { writingSize.width < 525 && (style == .simple || writingSize.height > writingSize.width) }
    var useSidebar: Bool { wide && !desk.open }
    var scrolling: Bool {
        book.source != nil || book.draft || desk.open ? continuous : notebookContinuous
    }
    var selected: Element? { activeLeaf.objects.first { $0.id == activeLink.selected } }

    // Keep each group opaque so adding a new sheet does not change the
    // constraint graph for scroll layout, document routing and ink editing.
    private var editorSurface: some View {
        // This full-screen editor provides its own navigation controls.
        // Avoid a second navigation host walking the editor for a title.
        GeometryReader { workspace in
            let paneSize = max(286, min(workspace.size.width - 340, workspace.size.width * paneWidth))
            HStack(spacing: 0) {
                if library && useSidebar && !(memo != nil && noteSpace.full) && style == .simple {
                    pane.frame(width: paneSize)
                    paneDivider(total: workspace.size.width)
                }
                writingArea
                if library && useSidebar && !(memo != nil && noteSpace.full) && style == .classic {
                    paneDivider(total: workspace.size.width)
                    pane.frame(width: paneSize)
                }
            }
        }.background(colors.page.ignoresSafeArea())
        .themed(colors).readingTint(.whole)
            .environment(\.taoStyle, style)
    }

    private var sessionPanels: some View {
        // Bound the size of the nested SwiftUI presentation chain. Each
        // boundary keeps one stable underlying type throughout a session.
        AnyView(editorSurface)
            .sheet(item: $pdfRequest, onDismiss: deliverPDF) { request in
                PDFOptions(request: request) { pdfDelivery = $0 }
            }
            .sheet(isPresented: $switching, onDismiss: finishSwitch) {
                BookSwitcher(current: book.id) { nextDocument = $0 }
            }
            .sheet(isPresented: $panSettings) { PanSettingsSheet() }
            .sheet(isPresented: $timer) { TimerPanel() }
            .sheet(isPresented: $appearance) { AppearanceSettings(palette: $store.library.preferences.look) }
    }

    private var writingPanels: some View {
        AnyView(sessionPanels)
            .sheet(isPresented: $settings, onDismiss: rememberPen) {
                PenPanel(tools: $tools, apply: setColor, finish: { settings = false })
            }
            .sheet(item: $draftRequest) { request in
                DraftPicker(source: book, request: request, desk: desk, stacked: stacked) { item, fresh, left in
                    attachDraft(item, new: fresh, left: left, request: request)
                }
            }
            .sheet(item: $editPaper) { address in
                if let binding = store.book(address.bookID), let i = address.resolve(in: binding.wrappedValue) {
                    PaperSheet(paper: binding.pages[i].paper)
                }
            }
    }

    private var pagePanels: some View {
        AnyView(writingPanels)
            .sheet(item: $directory, onDismiss: rememberCatalogJump) { slot in
                if let binding = bindingFor(slot) {
                    Contents(book: binding, notesOnly: notesOnly) { address in openSavedNote(address) }
                }
            }
            .sheet(item: $typing) { item in
                TextSheet(item: item) {
                    apply($0)
                    choose(.select)
                    activeLink.selected = $0.id
                }
            }
            .sheet(item: $editingPin) { item in
                if let file = store.file(item.reference) {
                    PinForm(file: file, initial: item.page, name: item.value) { changed in
                        var copy = item
                        copy.value = changed.value
                        copy.page = changed.page
                        apply(copy)
                    }
                }
            }
    }

    private var sourcePanels: some View {
        pagePanels
            .sheet(item: $opened) { destination in
                Reader(file: destination.file, insert: insert, startPage: destination.page)
            }
            .sheet(isPresented: Binding(get: { library && !useSidebar }, set: { library = $0 })) {
                LibraryView(insert: insert)
            }
    }

    private var editingAlerts: some View {
        AnyView(sourcePanels)
            .overlay {
                if preparing {
                    ProgressView("正在整理页面…").padding().background(
                        .regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .disabled(preparing)
            .interactiveDismissDisabled(preparing)
            .alert(
                clearTitle, isPresented: Binding(get: { clear != nil }, set: { if !$0 { clear = nil } }),
                presenting: clear
            ) { address in
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) { clearPage(address) }
            } message: { _ in
                Text("仅清空这页的批注和添加的内容。保留原始底页、题图、书签和本页笔记。")
            }
    }

    private var pageEvents: some View {
        editingAlerts
            .onChange(of: photo) { _, item in if let item { receivePhoto(item) } }
            .onChange(of: tools.tidy) { _, v in tidy = v }
            .onChange(of: tools.pencilOnly) { _, v in if tablet { pencilOnlyOnPad = v } }
            .onChange(of: leaf.id) { _, next in
                if let memo, memo.bookID == book.id && memo.id != next { self.memo = nil }
                if marginControls != next { marginControls = nil }
            }
            .onChange(of: memo?.id) { _, _ in
                noteSpace = NoteSpace()
                if memo != nil { tray.close() }
            }
    }

    private var toolbarEvents: some View {
        pageEvents
            .onChange(of: style) { _, _ in
                quietWriting = false
                marginControls = nil
                solo = nil
                tray.close()
                startWidth = nil
                checkpoint()
            }
            .onChange(of: active) { _, slot in
                tray.focusChanged(to: slot)
                if slot != .main { marginControls = nil }
            }
            .onChange(of: tray.quickInk) { _, active in if active { marginControls = nil } }
            .onChange(of: tray.category) { _, category in
                if category != nil { marginControls = nil }
            }
            .onChange(of: quietWriting) { _, quiet in if quiet { marginControls = nil } }
    }

    var body: some View {
        AnyView(toolbarEvents)
            .onChange(of: automatic) { _, _ in pace.reset() }
            .onChange(of: tray) { _, _ in pace.reset() }
            .onChange(of: active) { _, _ in pace.reset() }
            .onChange(of: quietWriting) { old, now in pace.reset(pause: old && !now) }
            .onChange(of: store.received?.id) { _, id in if id != nil { checkpoint() } }
            .onChange(of: phase) { _, now in if now != .active { pace.reset(); checkpoint() } }
            .onAppear(perform: enter)
            .onDisappear {
                pace.reset()
                for slot in DeskSlot.allCases { linkFor(slot).board?.cancelCleanup() }
                if store.writingID == book.id { checkpoint() }
            }
    }

    var writingArea: some View {
        GeometryReader { box in
            let full = memo != nil && noteSpace.full
            VStack(spacing: 0) {
                editorBar(width: box.size.width, height: box.size.height)
                    .frame(height: full ? 0 : nil).clipped().opacity(full ? 0 : 1)
                    .allowsHitTesting(!full).accessibilityHidden(full)
                SaveWarning(feedback: store.saveFeedback) { store.flush() }
                if !full { Divider() }
                GeometryReader { area in
                    let dock = memo != nil && style == .simple
                    let reserved =
                        dock
                        ? noteSpace.height(area.size.height, saved: noteFraction, stacked: stacked && desk.open)
                        : 0
                    let writingHeight = full ? area.size.height : max(1, area.size.height - reserved)
                    let pageSize = CGSize(width: area.size.width, height: writingHeight)
                    ZStack(alignment: .bottom) {
                        stage(in: pageSize)
                            .overlay { if usesFloatingBar && !full { floatingTools(in: pageSize) } }
                            .frame(maxHeight: .infinity, alignment: .top)
                            .allowsHitTesting(!full).accessibilityHidden(full)
                        if let memo {
                            let available = dock ? CGSize(width: area.size.width, height: reserved) : area.size
                            PageNotePanel(
                                address: memo, initialTools: tools, available: available,
                                totalHeight: area.size.height, space: $noteSpace, savedFraction: $noteFraction,
                                startText: openText, attach: memo.bookID == book.id ? { joinMargin() } : nil
                            ) {
                                self.memo = nil
                            }.id(memo.id)
                        }
                    }
                }
            }
        }.frame(maxWidth: .infinity)
    }

    // The pencil drives this state machine. There is no sampling timer or
    // redraw on each stroke. Check the live session again when the pen rests.
    private var canImmerse: Bool {
        automatic && style == .simple && !quietWriting && phase == .active && tools.mode.canWrite
            && memo == nil && !changingMargin && !tray.quickInk && tray.category == nil
            && !settings && !appearance && !panSettings && !library && !timer && !switching
            && directory == nil && typing == nil && editPaper == nil && draftRequest == nil
            && opened == nil && !preparing && dividerPreview == nil && store.error == nil
            && store.writingID == book.id && !UIAccessibility.isVoiceOverRunning
    }
    func penContact(_ down: Bool, slot: DeskSlot) {
        guard automatic else { return }
        pace.cancel()
        guard !down else { return }
        guard canImmerse, slot == active else { pace.reset(); return }
        let page = activeLeaf.id
        pace.ended {
            guard canImmerse, active == slot, activeLeaf.id == page else { return }
            for item in DeskSlot.allCases {
                guard let board = linkFor(item).writingBoard else { continue }
                let scroll: UIScrollView = (board.flow as UIScrollView?) ?? board.ink
                if board.linkIsDrawing || scroll.isDragging || scroll.isDecelerating || scroll.isZooming { return }
            }
            quietWriting = true
        }
    }
    func enter() {
        guard !ready else { return }
        tools.tidy = tidy
        let recovered = PenRack.restore(savedPens, color: savedColor, width: savedWidth)
        pens = recovered
        lastWriter = recovered.last
        tools.mode = recovered.last
        tools.color = recovered[recovered.last].color
        tools.width = recovered[recovered.last].width
        tools.pencilOnly = tablet && pencilOnlyOnPad
        desk = book.layout(in: store.library, defaultLeft: !documentFirst)
        ready = true
        store.library.preferences.noteOpening(book.id)
        store.use(book.name, kind: .book)
        #if DEBUG && targetEnvironment(simulator)
            runEditorChecks()
        #endif
    }
    func checkpoint() {
        rememberPen()
        recordPositions()
        if book.workspace != desk && (desk.first != nil || desk.second != nil) { book.remember(desk) }
        store.flush()
    }
    func leave(_ destination: HomeArea) {
        checkpoint()
        guard store.lastSaveOK else { return }
        dismiss()
        store.tab = destination
    }
    func openMaterial(_ id: UUID, _ target: Int) {
        guard let m = store.file(id) else { return }
        store.use(m.name, kind: .file)
        let destination = PageDestination(file: m, page: target)
        if useSidebar {
            side = destination
            library = true
        } else {
            opened = destination
        }
    }
    func jump(_ slot: DeskSlot, by amount: Int, returning: PageVisit? = nil) {
        guard let binding = bindingFor(slot) else { return }
        let document = binding.wrappedValue
        let target = document.current + amount
        guard amount != 0, document.pages.indices.contains(target) else { return }
        activate(slot)
        let owner = linkFor(slot)
        owner.board?.finishText()
        owner.selected = nil
        let flow = owner.board?.flow
        if let returning {
            pageTrail.consume(returning, in: document)
        } else if abs(amount) > 1 {
            pageTrail.record(PageVisit(document, at: flow?.point()))
        }
        if let flow, !flow.singlePage {
            flow.jump(target, returning: returning?.position)
        } else {
            binding.wrappedValue.current = target
        }
    }
    func returnTarget(_ slot: DeskSlot, in document: Book) -> ReturnTarget? {
        guard let item = pageTrail.previous(in: document) else { return nil }
        return ReturnTarget(index: item.index) {
            guard let now = bindingFor(slot)?.wrappedValue, let target = item.visit.address.resolve(in: now)
            else { return }
            tray.close()
            jump(slot, by: target - now.current, returning: item.visit)
        }
    }
    private func rememberCatalogJump() {
        defer { catalogStart = nil }
        guard let start = catalogStart, let document = store.book(start.address.bookID)?.wrappedValue,
            let before = start.address.resolve(in: document), before != document.current else { return }
        pageTrail.record(start)
    }
    func editSheet(_ slot: DeskSlot) {
        activate(slot)
        guard let binding = bindingFor(slot) else { return }
        editPaper = PageAddress(binding.wrappedValue)
    }
    func catalog(_ slot: DeskSlot, notes: Bool = false) {
        notesOnly = notes
        activate(slot)
        checkpoint()
        if store.lastSaveOK, let target = bindingFor(slot)?.wrappedValue {
            catalogStart = PageVisit(target, at: linkFor(slot).board?.flow?.point())
            directory = slot
        }
    }
    var clearTitle: String {
        guard let clear, let value = store.book(clear.bookID)?.wrappedValue, let i = clear.resolve(in: value)
        else { return "清空本页？" }
        return "清空《\(value.name)》第 \(i+1) 页？"
    }
    func clearPage(_ address: PageAddress) {
        guard let holder = store.book(address.bookID), let index = address.resolve(in: holder.wrappedValue) else {
            return
        }
        checkpoint()
        guard store.lastSaveOK else { return }
        activeLink.selected = nil
        holder.wrappedValue.pages[index] = holder.wrappedValue.pages[index].cleared
        store.flush()
    }
    var attached: Bool { leaf.memo?.visibleJoin != nil }
    var changingMargin: Bool { marginControls == leaf.id && attached }
    func onlyText(_ note: PageMemo?) -> Bool {
        guard let note, !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if let pending = store.pendingInk(note.id) { return pending.strokes.isEmpty }
        return note.ink == nil
    }
    func toggleNote() {
        if solo != nil && solo != .main { solo = nil }
        tray.close()
        if memo != nil {
            memo = nil
        } else if changingMargin {
            foldMargin()
        } else if !attached && onlyText(leaf.memo) {
            openDock(text: true)
        } else if style == .classic && !attached {
            openDock()
        } else {
            joinMargin()
        }
    }
    func joinMargin(_ width: MarginWidth? = nil, left: Bool? = nil) {
        tray.close()
        activate(.main)
        if solo != nil && solo != .main { solo = nil }
        link.board?.finishText()
        let page = leaf
        var note = page.memo ?? PageMemo()
        let old = note.join
        let measure = width ?? old?.width ?? .half
        let side = left ?? old?.left ?? false
        let live = link.board?.flow?.visibleMargins.values.first(where: { $0.backdrop.page.id == note.id })
        let oldSize = note.sheet.paper.size
        let savedBox = note.ink == nil ? CGRect.null : CGRect(origin: .zero, size: oldSize)
        let ink = live?.ink.drawing.bounds ?? store.pendingInk(note.id)?.bounds ?? savedBox
        if let old, old.valid, old.width == measure {
            note.join = old.fitted(to: page.paper.size)
            note.join?.left = side
            note.join?.folded = false
        } else {
            let proposed = NoteJoin(page.paper.size, width: measure, left: side, preserving: ink)
            guard proposed.valid else {
                store.error = "当前笔迹超出这种接纸的可用范围，请选择更宽的接纸。"
                return
            }
            note.join = proposed
        }
        if page.memo != note {
            book.pages[book.current].memo = note
            book.readingPoint = nil
        }
        memo = nil
        marginControls = page.id
        if !tools.mode.canWrite && tools.mode != .eraser { choose(lastWriter) }
    }
    func foldMargin() {
        marginControls = nil
        guard attached else { return }
        let address = PageAddress(book)
        link.board?.flow?.visibleMargins.values.forEach { $0.cancelCleanup() }
        book.pages[book.current].memo?.join?.folded = true
        book.readingPoint = nil
        store.flush()
        if let note = store.memo(at: address), !note.hasContent, store.lastSaveOK,
            store.pendingInk(note.id) == nil
        {
            book.pages[book.current].memo = nil
        }
    }
    func openDock(text: Bool = false) {
        foldMargin()
        tray.close()
        recordPositions()
        openText = text
        memo = PageAddress(book)
    }
    func openSavedNote(_ address: PageAddress) {
        if address.bookID == book.id, let n = address.resolve(in: book) {
            book.current = n
            if onlyText(leaf.memo) && !attached {
                openDock(text: true)
            } else if leaf.memo?.join != nil && style == .simple {
                joinMargin()
            } else {
                openDock()
            }
        } else {
            openText = onlyText(store.memo(at: address))
            memo = address
        }
    }
    func openPenSettings() {
        tray.close()
        if !tools.mode.canWrite && tools.mode != .eraser { choose(lastWriter) }
        settings = true
    }
    func setColor(_ rgb: Int) {
        if !tools.mode.canWrite { choose(lastWriter) }
        tools.color = rgb
        if !settings { rememberPen() }
        activeLink.writingBoard?.installInk(tools)
    }
    func setWidth(_ width: Double) {
        tools.width = width
        rememberPen()
        activeLink.writingBoard?.installInk(tools)
    }
    func rememberPen() {
        guard ready, tools.mode.canWrite || tools.mode == .eraser else { return }
        var next = pens
        next.remember(tools.mode, color: tools.color, width: tools.width)
        guard next != pens || savedPens.isEmpty else { return }
        pens = next
        if let data = try? JSONEncoder().encode(next) { savedPens = data }
        // Keep the two original defaults meaningful for the previous pen panel.
        if tools.mode == .pen {
            savedColor = tools.color
            savedWidth = tools.width
        }
    }
    func choose(_ mode: Instrument) {
        tray.close()
        if mode.canWrite { lastWriter = mode }
        if mode == .size || mode == .select { quietWriting = false }
        for slot in DeskSlot.allCases {
            let owner = linkFor(slot)
            owner.board?.finishText()
            if mode != .select && owner.selected != nil { owner.selected = nil }
        }
        rememberPen()
        if mode.canWrite || mode == .eraser {
            let selection = pens[mode]
            if mode.canWrite { tools.color = selection.color }
            tools.width = selection.width
        }
        tools.mode = mode
        if mode.canWrite { rememberPen() }
    }

    @ViewBuilder var pane: some View {
        if let side {
            Reader(
                file: side.file, insert: insert,
                closePane: {
                    self.side = nil
                    library = false
                },
                startPage: side.page, backToFiles: { self.side = nil }
            )
            .id(side.id)
        } else {
            LibraryView(
                insert: insert, sideReader: { side = PageDestination(file: $0, page: $0.readingIndex ?? 0) })
        }
    }
    func paneDivider(total: CGFloat) -> some View {
        ZStack {
            colors.bar
            Capsule().fill(colors.ink.opacity(0.32)).frame(width: 4, height: 58)
        }.frame(width: 18).contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { event in
                        if startWidth == nil { startWidth = paneWidth }
                        let dx = Double(event.translation.width / max(1, total))
                        paneWidth = ((startWidth ?? paneWidth) + (style == .simple ? dx : -dx)).clamped(
                            0.28...0.57)
                    }.onEnded { _ in startWidth = nil }
            )
            .accessibilityLabel("调整资料栏宽度")
            .accessibilityAdjustableAction { delta in
                paneWidth = (paneWidth + (delta == .increment ? 0.05 : -0.05)).clamped(0.28...0.57)
            }
    }

    func apply(_ e: Element) { store.replaceElement(e, at: PageAddress(activeBook.wrappedValue)) }
    func scale(_ e: Element, by amount: Double) {
        if e.isImage {
            apply(e.scaled(amount, anchor: e.midpoint, on: activeLeaf.paper.size))
            return
        }
        var item = e
        item.width *= amount
        item.height *= amount
        guard (20...6000).contains(item.width), (8...12000).contains(item.height) else { return }
        if item.kind == .text {
            item.style.size = (item.style.size * amount).clamped(5...200)
            item.fitText()
        }
        item.x = e.rect.midX - item.width / 2
        item.y = e.rect.midY - item.height / 2
        apply(item)
    }
    func located(_ e: Element) -> Element {
        located(e, on: activeLeaf.paper, center: activeLink.center)
    }
    func located(_ e: Element, on paper: Paper, center: CGPoint) -> Element {
        var item = e
        let factor = min(1, paper.width * 0.84 / max(e.width, 1), paper.height * 0.84 / max(e.height, 1))
        item.width = max(1, item.width * factor)
        item.height = max(8, item.height * factor)
        item.x = (center.x - item.width / 2).clamped(0...max(0, paper.width - item.width))
        item.y = (center.y - item.height / 2).clamped(0...max(0, paper.height - item.height))
        return item
    }
    func addPage(_ slot: DeskSlot) {
        guard let target = bindingFor(slot) else { return }
        activate(slot)
        let b = target.wrappedValue
        add([Leaf(paper: b.pages[b.current].paper.plainContinuation)], after: PageAddress(b), in: slot)
    }
    func add(_ pages: [Leaf], after address: PageAddress, in slot: DeskSlot) {
        guard !pages.isEmpty, let target = store.book(address.bookID) else { return }
        checkpoint()
        guard store.lastSaveOK else { return }
        var b = target.wrappedValue
        guard let index = address.resolve(in: b) else { return }
        let next = index + 1
        linkFor(slot).selected = nil
        b.pages.insert(contentsOf: pages, at: next)
        b.current = next
        b.readingPoint = nil
        target.wrappedValue = b
        store.use(b.name, kind: .newPage, count: pages.count)
    }
    func receivePhoto(_ item: PhotosPickerItem) {
        let slot = active
        let address = PageAddress(activeBook.wrappedValue)
        let center = activeLink.center
        photo = nil
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw Failure.format }
                let (name, ratio) = try await Task.detached(priority: .userInitiated) {
                    let name = try Disk.put(data, "img")
                    guard let thumb = PagePreview.image(Disk.url(name), limit: 512), thumb.size.width > 0 else {
                        try? FileManager.default.removeItem(at: Disk.url(name))
                        throw Failure.format
                    }
                    return (name, Double(thumb.size.height / thumb.size.width))
                }.value
                guard let target = store.book(address.bookID)?.wrappedValue,
                    let index = address.resolve(in: target)
                else {
                    try? FileManager.default.removeItem(at: Disk.url(name))
                    return
                }
                let element = Element(
                    kind: .photo, value: name, width: 340, height: min(12000, max(8, 340 * ratio)))
                let added = located(element, on: target.pages[index].paper, center: center)
                store.replaceElement(added, at: address)
                if slot == active && PageAddress(activeBook.wrappedValue) == address { selectNew(added) }
            } catch { store.error = error.localizedDescription }
        }
    }
    func insert(_ citation: Citation) {
        if !useSidebar {
            library = false
            opened = nil
        }
        let slot = active
        let address = PageAddress(activeBook.wrappedValue)
        switch citation {
        case .element(let e):
            let item = located(e)
            store.replaceElement(item, at: address)
            selectNew(item)
        case .document(let file, let count):
            preparing = true
            Task {
                defer { preparing = false }
                do {
                    let pages = try await Task.detached(priority: .userInitiated) {
                        try file.makePages(count)
                    }.value
                    add(pages, after: address, in: slot)
                    choose(.pen)
                    gather(at: CGPoint(x: 0.5, y: 0.5), in: slot)
                } catch { store.error = error.localizedDescription }
            }
        }
    }
    private func selectNew(_ item: Element) {
        choose(.select)
        activeLink.selected = item.id
        var point = CGPoint(x: 0.5, y: 0.5)
        if let board = activeLink.board, board.bounds.width > 0, board.bounds.height > 0 {
            let parent: UIView = (board.flow as UIView?) ?? board
            let c = board.backdrop.convert(item.midpoint, to: parent)
            point = CGPoint(
                x: (c.x - parent.bounds.minX) / max(1, parent.bounds.width),
                y: (c.y - parent.bounds.minY) / max(1, parent.bounds.height))
        }
        gather(at: point, in: active)
    }
    private func gather(at point: CGPoint, in slot: DeskSlot) {
        sparkSlot = slot
        sparks = point
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            if sparks == point && sparkSlot == slot { sparks = nil }
        }
    }
}
extension Material {
    func makePages(_ count: Int?) throws -> [Leaf] {
        guard let pdf = PDFDocument(url: Disk.url(preview)) else { throw Failure.format }
        guard !pdf.isLocked, pdf.pageCount > 0 else { throw Failure.format }
        var pages = [Leaf]()
        for i in 0..<min(count ?? pdf.pageCount, pdf.pageCount) {
            let leaf = try autoreleasepool { () throws -> Leaf in
                guard let p = pdf.page(at: i) else { throw Failure.format }
                let b = p.bounds(for: .cropBox)
                guard b.width > 0, b.height > 0 else { throw Failure.format }
                let ratio = p.rotation % 180 == 0 ? b.height / b.width : b.width / b.height
                let w = min(794, 3000 / ratio).clamped(240...3000)
                let h = (w * ratio).clamped(240...3000)
                let element = Element(
                    kind: .page, reference: id, page: i, x: 0, y: 0, width: w, height: h, locked: true)
                let printSize = p.rotation % 180 == 0 ? b.size : CGSize(width: b.height, height: b.width)
                return Leaf(
                    title: "\(name) · \(i+1)",
                    paper: Paper(
                        width: w, height: h, pattern: .blank, base: 0xFFFFFF, printWidth: printSize.width,
                        printHeight: printSize.height),
                    objects: [element])
            }
            pages.append(leaf)
        }
        return pages
    }
}

@MainActor private final class ImmersionPace {
    private var burst = WritingBurst()
    private var pending: Task<Void, Never>?
    func cancel() {
        pending?.cancel()
        pending = nil
    }
    func reset(pause: Bool = false) {
        cancel()
        burst.reset(until: pause ? ProcessInfo.processInfo.systemUptime + 15 : 0)
    }
    func ended(_ enter: @escaping @MainActor () -> Void) {
        guard burst.finish(at: ProcessInfo.processInfo.systemUptime) else { return }
        pending = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(1250)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pending = nil
            enter()
        }
    }
}

import AppKit
import FolderitDomain
import SwiftUI

private enum OverlayPresentationMode: Equatable {
  case live
  case previewSmoke
}

@MainActor
public final class PanelOverlayController: NSObject, OverlayControlling {
  public var onSelectItem: ((OverlayItem) -> Void)?
  public var onToggleFavorite: ((OverlayItem) -> Void)?
  public var isVisible: Bool { panel.isVisible }

  private let interactionPolicy: OverlayPanelInteractionPolicy
  private let viewModel: OverlayPanelViewModel
  private let panel: OverlayPanelWindow
  private let hostingView: OverlayHostingView<OverlayRootView>
  private var messageResetTask: Task<Void, Never>?

  public init(interactionPolicy: OverlayPanelInteractionPolicy = .default) {
    self.interactionPolicy = interactionPolicy
    let viewModel = OverlayPanelViewModel()
    self.viewModel = viewModel
    self.hostingView = OverlayHostingView(
      rootView: OverlayRootView(viewModel: viewModel),
      acceptsFirstMouseWithoutActivation: interactionPolicy.acceptsFirstMouse,
      allowsBackgroundDragging: interactionPolicy.allowsBackgroundDragging
    )
    self.panel = OverlayPanelWindow(
      contentRect: CGRect(x: 0, y: 0, width: 360, height: 160),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false,
      interactionPolicy: interactionPolicy
    )

    super.init()

    viewModel.onSelect = { [weak self] item in
      self?.onSelectItem?(item)
    }
    viewModel.onToggleFavorite = { [weak self] item in
      self?.onToggleFavorite?(item)
    }

    panel.keyboardDelegate = self
    panel.isFloatingPanel = true
    panel.becomesKeyOnlyIfNeeded = interactionPolicy.canBecomeKey
    panel.hidesOnDeactivate = false
    panel.isMovable = interactionPolicy.allowsBackgroundDragging
    panel.isMovableByWindowBackground = interactionPolicy.allowsBackgroundDragging
    panel.level = .statusBar
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
    panel.animationBehavior = .utilityWindow
    panel.contentView = hostingView
  }

  public func show(dialog: DialogContext, items: [OverlayItem]) {
    viewModel.setPresentationMode(.live)
    viewModel.update(items: items)
    present(dialog: dialog)
  }

  public func showPreview(dialog: DialogContext, items: [OverlayItem]) {
    viewModel.setPresentationMode(.previewSmoke)
    viewModel.update(items: items)
    present(dialog: dialog)
  }

  public func update(dialog: DialogContext, items: [OverlayItem]) {
    viewModel.setPresentationMode(.live)
    viewModel.update(items: items)
    present(dialog: dialog)
  }

  public func hide() {
    messageResetTask?.cancel()
    messageResetTask = nil
    viewModel.clearMessage()
    panel.orderOut(nil)
  }

  public func showMessage(_ message: String) {
    messageResetTask?.cancel()
    viewModel.setMessage(message)
    refreshFrame()

    messageResetTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 3_000_000_000)
      guard !Task.isCancelled else { return }
      await MainActor.run {
        self?.viewModel.clearMessage()
        self?.refreshFrame()
      }
    }
  }

  public func clearMessage() {
    messageResetTask?.cancel()
    messageResetTask = nil
    viewModel.clearMessage()
    refreshFrame()
  }

  private func present(dialog: DialogContext) {
    refreshFrame(for: dialog)
    if !panel.isVisible {
      if interactionPolicy.ordersFrontRegardless {
        panel.orderFrontRegardless()
      } else {
        panel.orderFront(nil)
      }
    }
  }

  private func refreshFrame(for dialog: DialogContext? = nil) {
    let targetDialog = dialog ?? panel.dialogContext
    guard let targetDialog else { return }

    panel.dialogContext = targetDialog
    let size = measuredSize()
    let visibleFrame = visibleFrame(for: targetDialog.frame)
    let frame = OverlayLayoutEngine.frame(
      for: targetDialog.frame, overlaySize: size, visibleFrame: visibleFrame)
    hostingView.frame = CGRect(origin: .zero, size: size)
    panel.setFrame(frame, display: true)
    panel.layoutIfNeeded()
  }

  private func measuredSize() -> CGSize {
    hostingView.rootView = OverlayRootView(viewModel: viewModel)
    hostingView.layoutSubtreeIfNeeded()
    let fitting = hostingView.fittingSize
    return CGSize(width: max(320, fitting.width), height: max(120, fitting.height))
  }

  private func visibleFrame(for dialogFrame: CGRect) -> CGRect {
    if let screen = NSScreen.screens.first(where: { screen in
      screen.visibleFrame.intersects(dialogFrame)
        || screen.frame.contains(CGPoint(x: dialogFrame.midX, y: dialogFrame.midY))
    }) {
      return screen.visibleFrame
    }

    return NSScreen.main?.visibleFrame
      ?? NSScreen.screens.first?.visibleFrame
      ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
  }
}

extension PanelOverlayController: OverlayPanelKeyboardHandling {
  fileprivate func handleKey(_ event: NSEvent) -> Bool {
    switch event.keyCode {
    case 125:
      viewModel.moveSelection(delta: 1)
      return true
    case 126:
      viewModel.moveSelection(delta: -1)
      return true
    case 36:
      viewModel.activateSelection()
      return true
    case 53:
      hide()
      return true
    default:
      return false
    }
  }
}

@MainActor
private final class OverlayPanelViewModel: ObservableObject {
  @Published private(set) var items: [OverlayItem] = []
  @Published private(set) var selectedIndex = 0
  @Published private(set) var message: String?
  @Published private(set) var presentationMode: OverlayPresentationMode = .live

  var onSelect: ((OverlayItem) -> Void)?
  var onToggleFavorite: ((OverlayItem) -> Void)?

  func setPresentationMode(_ mode: OverlayPresentationMode) {
    presentationMode = mode
  }

  var allowsPrimaryInteraction: Bool {
    presentationMode == .live
  }

  var allowsFavoriteToggling: Bool {
    presentationMode == .live
  }

  var titleText: String {
    presentationMode == .previewSmoke ? "Folderit Preview" : "Folderit"
  }

  var trailingStatusText: String {
    presentationMode == .previewSmoke ? "Smoke Only" : "↩ Apply"
  }

  var footerText: String {
    switch presentationMode {
    case .live:
      return "Esc Hide  •  ★ Pin"
    case .previewSmoke:
      return "Preview Smoke Only  •  Esc Hide"
    }
  }

  func update(items: [OverlayItem]) {
    let previousSelectedID =
      self.items.indices.contains(selectedIndex) ? self.items[selectedIndex].id : nil
    self.items = items
    if items.isEmpty {
      selectedIndex = 0
      return
    }

    let defaultIndex = items.firstIndex(where: \.isDefault) ?? 0
    if let previousSelectedID,
      let preservedIndex = items.firstIndex(where: { $0.id == previousSelectedID })
    {
      selectedIndex = preservedIndex
    } else {
      selectedIndex = defaultIndex
    }
  }

  func moveSelection(delta: Int) {
    guard !items.isEmpty else { return }
    selectedIndex = min(max(selectedIndex + delta, 0), items.count - 1)
  }

  func activateSelection() {
    guard allowsPrimaryInteraction else { return }
    guard items.indices.contains(selectedIndex) else { return }
    onSelect?(items[selectedIndex])
  }

  func select(_ item: OverlayItem) {
    guard allowsPrimaryInteraction else { return }
    if let index = items.firstIndex(where: { $0.id == item.id }) {
      selectedIndex = index
    }
    onSelect?(item)
  }

  func toggleFavorite(_ item: OverlayItem) {
    guard allowsFavoriteToggling else { return }
    onToggleFavorite?(item)
  }

  func setMessage(_ value: String) {
    message = value
  }

  func clearMessage() {
    message = nil
  }
}

private final class OverlayPanelWindow: NSPanel {
  weak var keyboardDelegate: OverlayPanelKeyboardHandling?
  var dialogContext: DialogContext?
  private let interactionPolicy: OverlayPanelInteractionPolicy

  init(
    contentRect: NSRect,
    styleMask style: NSWindow.StyleMask,
    backing bufferingType: NSWindow.BackingStoreType,
    defer flag: Bool,
    interactionPolicy: OverlayPanelInteractionPolicy
  ) {
    self.interactionPolicy = interactionPolicy
    super.init(contentRect: contentRect, styleMask: style, backing: bufferingType, defer: flag)
  }

  override var canBecomeKey: Bool { interactionPolicy.canBecomeKey }
  override var canBecomeMain: Bool { interactionPolicy.canBecomeMain }

  override func keyDown(with event: NSEvent) {
    if keyboardDelegate?.handleKey(event) == true {
      return
    }
    super.keyDown(with: event)
  }
}

@MainActor
private final class OverlayHostingView<Content: View>: NSHostingView<Content> {
  private let acceptsFirstMouseWithoutActivation: Bool
  private let allowsBackgroundDragging: Bool

  init(rootView: Content, acceptsFirstMouseWithoutActivation: Bool, allowsBackgroundDragging: Bool) {
    self.acceptsFirstMouseWithoutActivation = acceptsFirstMouseWithoutActivation
    self.allowsBackgroundDragging = allowsBackgroundDragging
    super.init(rootView: rootView)
  }

  @available(*, unavailable)
  required init(rootView: Content) {
    fatalError("Use init(rootView:acceptsFirstMouseWithoutActivation:allowsBackgroundDragging:)")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    acceptsFirstMouseWithoutActivation
  }

  override var mouseDownCanMoveWindow: Bool { allowsBackgroundDragging }
}

@MainActor
private protocol OverlayPanelKeyboardHandling: AnyObject {
  func handleKey(_ event: NSEvent) -> Bool
}

private struct OverlayRootView: View {
  @ObservedObject var viewModel: OverlayPanelViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(viewModel.titleText)
          .font(.headline)
        Spacer()
        Text(viewModel.trailingStatusText)
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      if viewModel.items.isEmpty {
        Text("No recommendations yet. Grant Finder access or build Recents/Favorites.")
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.vertical, 12)
      } else {
        VStack(spacing: 6) {
          ForEach(Array(viewModel.items.enumerated()), id: \.element.id) { index, item in
            OverlayRowView(
              item: item,
              isSelected: index == viewModel.selectedIndex,
              onSelect: { viewModel.select(item) },
              onToggleFavorite: { viewModel.toggleFavorite(item) },
              allowsPrimaryInteraction: viewModel.allowsPrimaryInteraction,
              allowsFavoriteToggling: viewModel.allowsFavoriteToggling
            )
          }
        }
      }

      if let message = viewModel.message {
        Text(message)
          .font(.footnote)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      Text(viewModel.footerText)
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
    .padding(14)
    .frame(width: 360, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(.regularMaterial)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(Color.white.opacity(0.12))
    )
    .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
  }
}

private struct OverlayRowView: View {
  let item: OverlayItem
  let isSelected: Bool
  let onSelect: () -> Void
  let onToggleFavorite: () -> Void
  let allowsPrimaryInteraction: Bool
  let allowsFavoriteToggling: Bool

  var body: some View {
    HStack(spacing: 10) {
      Button(action: onSelect) {
        VStack(alignment: .leading, spacing: 2) {
          Text(item.title)
            .font(.body.weight(item.isDefault ? .semibold : .regular))
            .foregroundStyle(.primary)
          Text(item.subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(.plain)
      .disabled(!allowsPrimaryInteraction)

      if allowsFavoriteToggling {
        Button(action: onToggleFavorite) {
          Image(systemName: item.isFavorited ? "star.fill" : "star")
            .foregroundStyle(item.isFavorited ? .yellow : .secondary)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(isSelected ? Color(nsColor: FolderitPalette.accent).opacity(0.18) : Color.clear)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(isSelected ? Color(nsColor: FolderitPalette.accent).opacity(0.35) : Color.white.opacity(0.06))
    )
    .contentShape(Rectangle())
  }
}

import SwiftUI

@main
struct StackonApp: App {
  #if os(macOS)
    @State private var store = TableStore(file: testTable, audio: TableAudio())

    // Keep UI smoke tests completely separate from the player's saved table.
    private static var testTable: URL? {
      #if DEBUG && os(macOS)
        if let directory = ProcessInfo.processInfo.environment["STACKON_TEST_DIRECTORY"] {
          return URL(fileURLWithPath: directory, isDirectory: true).appending(path: "table-v1.json")
        }
      #endif
      return nil
    }
  #endif

  var body: some Scene {
    #if os(macOS)
      Window("Stackon", id: "table") {
        GameRoot(store: store).frame(minWidth: 720, minHeight: 500)
      }
      .defaultSize(width: 1024, height: 768)
      .windowResizability(.contentMinSize)
    #else
      WindowGroup {
        ProtectedTable()
          .statusBarHidden()
          .persistentSystemOverlays(.hidden)
      }
    #endif
  }
}

#if os(iOS)
  /// A background launch can happen while complete file protection is in force.
  /// Never treat a locked save as a new or damaged table.
  private struct ProtectedTable: View {
    @Environment(\.scenePhase) private var scene
    @State private var store: TableStore?

    var body: some View {
      Group {
        if let store {
          GameRoot(store: store)
        } else {
          Color.black.ignoresSafeArea()
            .overlay { TableArt("logo").frame(width: 210, height: 82.5) }
        }
      }
      .onChange(of: scene, initial: true) { restoreIfAvailable() }
      .onReceive(
        NotificationCenter.default.publisher(
          for: UIApplication.protectedDataDidBecomeAvailableNotification)
      ) { _ in restoreIfAvailable() }
    }

    private func restoreIfAvailable() {
      if store == nil, UIApplication.shared.isProtectedDataAvailable {
        store = TableStore(audio: TableAudio())
      }
    }
  }
#endif

struct GameRoot: View {
  let store: TableStore
  @Environment(\.scenePhase) private var scene

  var body: some View {
    ZStack {
      Color(red: 0.04, green: 0.13, blue: 0.10).ignoresSafeArea()
      Group {
        if store.loadFailed {
          TableArt("table").ignoresSafeArea()
          VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle").font(.title)
            Text("无法恢复本机牌桌").font(TableTheme.font(24))
            Text("原存档已保留。请检查文件或存储空间后重新打开。")
          }.padding(36)
        } else if store.closed {
          TableArt("table").ignoresSafeArea()
          TableSheet(store: store, panel: nil)
        } else if let game = store.game {
          TableView(store: store, game: game)
        } else {
          OpeningTable(store: store)
        }
      }
      .allowsHitTesting(store.panel == nil)
      .accessibilityHidden(store.panel != nil)
      if let panel = store.panel {
        Color.black.opacity(0.56).ignoresSafeArea()
        TableSheet(store: store, panel: panel)
          .id(panel)
          .accessibilityAddTraits(.isModal)
      }
      #if os(iOS)
        if scene != .active {
          Color.black.ignoresSafeArea()
          TableArt("logo").frame(width: 210, height: 82.5)
        }
      #endif
    }
    .font(.system(size: 16))
    .preferredColorScheme(.dark)
    .foregroundStyle(TableTheme.ivory)
    .tint(TableTheme.gold)
    .buttonStyle(.plain)
    .onChange(of: scene) {
      store.cover()
      if scene != .active { store.stopSound() }
    }
    .alert(
      "牌桌提示",
      isPresented: Binding(
        get: { store.error != nil }, set: { if !$0 { store.error = nil } }
      )
    ) {
      Button("知道了") { store.error = nil }
    } message: {
      Text(store.error ?? "")
    }
  }
}

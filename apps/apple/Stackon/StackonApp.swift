import SwiftUI

@main
struct StackonApp: App {
  @State private var store = TableStore(file: testTable)

  // Keep UI smoke tests completely separate from the player's saved table.
  private static var testTable: URL? {
    #if DEBUG && os(macOS)
      if let directory = ProcessInfo.processInfo.environment["STACKON_TEST_DIRECTORY"] {
        return URL(fileURLWithPath: directory, isDirectory: true).appending(path: "table-v1.json")
      }
    #endif
    return nil
  }

  var body: some Scene {
    #if os(macOS)
      Window("Stackon", id: "table") {
        GameRoot(store: store).frame(minWidth: 720, minHeight: 500)
      }
      .defaultSize(width: 1024, height: 768)
      .windowResizability(.contentMinSize)
    #else
      WindowGroup {
        GameRoot(store: store)
          .statusBarHidden()
          .persistentSystemOverlays(.hidden)
      }
    #endif
  }
}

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
        } else {
          TableView(store: store)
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
    .onChange(of: scene) { store.cover() }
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

import SwiftUI

@main
struct TravelApp: App {
  @State private var model = AppModel()
  @Environment(\.scenePhase) private var scenePhase

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(model)
        .task {
          await model.bootstrap()
        }
    }
    .onChange(of: scenePhase) { _, phase in
      /* 切回前台补推：后台被系统挂起时那次 push 可能没跑完，
         而改动已经落盘了 —— 不补推的话会一直显示「待同步」 */
      if phase == .active {
        Task { await model.flushIfDirty() }
      }
    }
  }
}

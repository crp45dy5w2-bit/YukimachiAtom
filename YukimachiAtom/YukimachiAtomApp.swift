import SwiftUI

@main
struct YukimachiAtomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some SwiftUI.Scene {
        Window("Yukimachi atom.", id: "main") {
            LabScreen().frame(minWidth: 960, minHeight: 680).preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
    }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// 視野の上の文字の色
enum Ink {
    static let deep = Color(red: 0.016, green: 0.026, blue: 0.062)
    static let main = Color(red: 0.90, green: 0.93, blue: 0.99)
    static let sub = Color(red: 0.57, green: 0.64, blue: 0.78)
    static let line = Color(red: 0.55, green: 0.66, blue: 0.92).opacity(0.22)
    static let glow = Color(red: 0.60, green: 0.80, blue: 1.0)
    static let alert = Color(red: 1.0, green: 0.56, blue: 0.40)
}
extension Font {
    static func ink(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w).monospacedDigit() }
}

struct LabScreen: View {
    @StateObject private var store = LabStore()
    @AppStorage(Bell.mutedKey) private var muted = false
    @State private var book = false
    @State private var tab = 0
    @State private var picked: String?
    @State private var asking = false
    /// 実験室だけを、画面いっぱいに見る
    @State private var theater = false
    @State private var awake = true
    @State private var stirred = Date()
    private var panel: CGFloat { theater ? 0 : 288 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ink.deep
            Chamber(store: store, panel: panel, covered: book)
            HStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if book {
                        Ink.deep.contentShape(Rectangle())
                        BookView(store: store, picked: $picked, tab: $tab) { book = false }.padding(.top, 40).padding([.horizontal, .bottom], 22)
                    } else {
                        Group { info; Shelf(store: store) }.opacity(theater && !awake ? 0 : 1).allowsHitTesting(!theater || awake).animation(.easeInOut(duration: 0.35), value: awake)
                    }
                }
                if !theater { Gauges(store: store, open: show).frame(width: panel).environment(\.frost, Frost(day: store.day)).environment(\.colorScheme, store.day ? .light : .dark) }
            }
            HintTag(hint: store.hint)
            keys
        }
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: Stage.touched)) { _ in stir() }
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { now in
            guard theater, awake, !book, !asking, now.timeIntervalSince(stirred) > 3 else { return }
            awake = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.view?.window.map(Stage.leave) }
        .alert("はじめからやりなおす？", isPresented: $asking) {
            Button("やりなおす", role: .destructive) { store.startOver(); book = false; picked = nil }
            Button("やめる", role: .cancel) {}
        } message: { Text("部屋の粒と、見つけた元素・分子の記録がすべて消えます。") }
    }

    private func show(_ key: String) { picked = key; tab = key.hasPrefix("e:") ? 0 : 1; book = true }
    private func stir() { stirred = Date(); if !awake { awake = true } }
    private func toggleTheater() {
        stir()
        guard let w = store.view?.window else { return }
        // macOS の全画面からは、先に出てもらう
        if !theater, w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil); return }
        theater.toggle()
        if theater { book = false; Stage.enter(w) } else { Stage.leave(w) }
    }

    private var info: some View {
        ZStack {
            VStack {
                if let n = store.toast {
                    Button { if let k = n.key, k.contains(":") { show(k) } } label: {
                        Text(n.text).font(.ink(n.sort == .found ? 14 : 12, n.sort == .found ? .medium : .regular)).foregroundStyle(n.sort == .found ? Ink.glow : n.sort == .decay ? Ink.alert : Ink.main)
                            .padding(.horizontal, 15).padding(.vertical, 8).background(Ink.deep.opacity(0.8), in: RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain).focusable(false).transition(.opacity)
                }
                Spacer()
            }
            .padding(.top, 30).padding(.leading, ChamberView.shelf).animation(.easeInOut(duration: 0.3), value: store.toast?.id)
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    ScaleMark(store: store, lens: store.lens).padding(.leading, ChamberView.shelf)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        if let f = store.photo { print(f).transition(.opacity) }
                        controls
                    }.animation(.easeOut(duration: 0.25), value: store.photo)
                }
            }.padding(18)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func print(_ f: LabStore.Photo) -> some View {
        Button { if let u = f.url { NSWorkspace.shared.activateFileViewerSelecting([u]) } } label: {
            HStack(spacing: 10) {
                if let i = f.image { Image(decorative: i, scale: 1).resizable().scaledToFit().frame(height: 74).border(Ink.main.opacity(0.8), width: 1) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(f.message).font(.ink(12, .medium)).foregroundStyle(Ink.main)
                    if f.url != nil { Text("Finder で見る").font(.ink(11)).foregroundStyle(Ink.glow) }
                }
            }.padding(9).background(Ink.deep.opacity(0.9), in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(false)
    }

    private var controls: some View {
        HStack(spacing: 2) {
            tool("minus.magnifyingglass", "倍率を下げる") { store.view?.zoom(by: 1 / 1.5) }
            tool("plus.magnifyingglass", "倍率を上げる") { store.view?.zoom(by: 1.5) }
            bar
            tool(store.running ? "pause.fill" : "play.fill", store.running ? "止める" : "動かす") { store.running.toggle() }
            Button { store.speed = LabStore.speeds[(LabStore.speeds.firstIndex(of: store.speed)! + 1) % 3] } label: { Text("×\(store.speed)").font(.ink(13, .medium)).frame(width: 38, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).help("時間のはやさ")
            bar
            Button { store.cloud.toggle() } label: {
                Text("電子雲").font(.ink(12, .medium)).frame(width: 52, height: 24).foregroundStyle(store.cloud ? Ink.deep : Ink.main).background(store.cloud ? Ink.main : .clear, in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle())
            }.buttonStyle(.plain).focusable(false).help("電子を、いるかもしれない場所の濃さで見る（E）").accessibilityAddTraits(store.cloud ? .isSelected : [])
            tool("camera", "いまの視野を撮影する（P）") { store.shoot() }
            bar
            tool("arrow.uturn.backward", "ひとつもどす（⌘Z）") { store.undo() }
            tool("square.grid.2x2", "図鑑（B）") { picked = nil; book = true }
            tool(muted ? "speaker.slash" : "speaker.wave.2", muted ? "音を出す" : "音を消す") { muted.toggle() }
            tool("arrow.counterclockwise", "はじめからやりなおす") { asking = true }
            bar
            tool(theater ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", theater ? "計器のある画面にもどる（F）" : "実験室だけを全画面で見る（F）") { toggleTheater() }
        }
        .foregroundStyle(Ink.main).padding(.horizontal, 8).padding(.vertical, 3)
        .background(Ink.deep.opacity(0.8), in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Ink.line))
    }
    private var bar: some View { Divider().frame(height: 18).padding(.horizontal, 5) }
    private func tool(_ icon: String, _ help: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.system(size: 13)).frame(width: 32, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).help(help).accessibilityLabel(help)
    }
    private var keys: some View {
        Group {
            // 図鑑で文字を入れているあいだは、じゃましない
            if !book {
                Button("") { store.running.toggle() }.keyboardShortcut(.space, modifiers: [])
                Button("") { store.nextSpeed() }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("") { store.nextSpeed(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { toggleTheater() }.keyboardShortcut("f", modifiers: [])
                Button("") { store.cloud.toggle() }.keyboardShortcut("e", modifiers: [])
                Button("") { store.shoot() }.keyboardShortcut("p", modifiers: [])
                Button("") { picked = nil; book = true }.keyboardShortcut("b", modifiers: [])
                Button("") { store.undo() }.keyboardShortcut("z", modifiers: .command)
                Button("") { if let id = store.selectedID { store.erase(id) } }.keyboardShortcut(.delete, modifiers: [])
            }
            Button("") {
                if book { if picked != nil { picked = nil } else { book = false } }
                else if store.selectedID != nil { store.select(nil) } else if theater { toggleTheater() } else { store.view?.resetZoom() }
            }.keyboardShortcut(.escape, modifiers: [])
        }.opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }
}

/// つかんだもののそばに出る、何になるかの予告
struct HintTag: View {
    @ObservedObject var hint: Hint
    var body: some View {
        if let n = hint.note {
            Text(n.text).font(.ink(13, .medium)).foregroundStyle(n.ok ? Ink.main : Ink.sub).fixedSize()
                .padding(.horizontal, 11).padding(.vertical, 6).background(Ink.deep.opacity(0.86), in: RoundedRectangle(cornerRadius: 7)).overlay(RoundedRectangle(cornerRadius: 7).stroke(n.ok ? Color(red: 1, green: 0.9, blue: 0.66).opacity(0.6) : Ink.line))
                .position(x: n.x, y: max(24, n.y)).allowsHitTesting(false)
        }
    }
}
/// 倍率と目盛り。いちばん軽い水素の大きさから、ものさしを決めている
struct ScaleMark: View {
    let store: LabStore
    @ObservedObject var lens: Signal
    var body: some View {
        let s = store.view?.scale ?? 1, z = s / max(0.01, (store.view?.bounds.height ?? 900) / Lab.height), pm: Double = z > 5 ? 20 : z > 2 ? 50 : 100
        VStack(alignment: .leading, spacing: 4) {
            Text("倍率 ×" + String(format: "%.1f", z)).font(.ink(12))
            HStack(spacing: 6) { Rectangle().frame(width: pm * 0.4 * s, height: 1.5); Text("\(Int(pm)) pm").font(.ink(10)) }
        }
        .foregroundStyle(Ink.main.opacity(0.8)).allowsHitTesting(false).help("原子核は、見えるように 1 万倍ほど大きく描いている")
    }
}

/// 窓を画面いっぱいに広げる。macOS の全画面は、設定によって上にメニューバーが残るので使わない
@MainActor enum Stage {
    private static var before: (frame: NSRect, style: NSWindow.StyleMask)?
    /// マウスがさわられた合図。全画面のあいだだけ見はる
    static let touched = Notification.Name("Stage.touched")
    private static var watch: Any?
    static func enter(_ w: NSWindow) {
        guard before == nil, let screen = w.screen else { return }
        before = (w.frame, w.styleMask)
        NSApp.presentationOptions = [.autoHideMenuBar, .autoHideDock]
        w.styleMask = [.borderless, .resizable, .fullSizeContentView]
        w.setFrame(screen.frame, display: true)
        w.makeKeyAndOrderFront(nil)
        w.acceptsMouseMovedEvents = true
        watch = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged, .scrollWheel, .magnify]) { e in
            NotificationCenter.default.post(name: touched, object: nil)
            return e
        }
    }
    static func leave(_ w: NSWindow) {
        guard let b = before else { return }
        before = nil
        watch.map(NSEvent.removeMonitor); watch = nil
        w.styleMask = b.style
        w.setFrame(b.frame, display: true)
        NSApp.presentationOptions = []
        w.makeKeyAndOrderFront(nil)
    }
}

// 할일목록 — 화면 왼쪽 위에 항상 떠 있는 체크 목록
// 빌드: bash claude/할일목록/build.sh  (샌드박스 밖에서)
// 저장 파일: ~/Library/Application Support/할일목록/할일.md  ("- [ ] 할 일" / "- [x] 끝난 일", 텍스트로 고쳐도 바로 반영)
// 디자인: 상단바 아이콘 › 디자인 (기본 / 구스구스덕 / 어몽어스)

import AppKit
import SwiftUI
import Combine

// MARK: - 데이터

struct TodoItem: Identifiable, Equatable {
    var id = UUID()
    var text: String
    var done: Bool
}

final class Store: ObservableObject {
    @Published var items: [TodoItem] = []
    let url: URL
    private var lastMtime: Date?
    private var timer: Timer?

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("할일목록", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("할일.md")
        if !FileManager.default.fileExists(atPath: url.path) {
            items = [
                TodoItem(text: "아래 칸에 할 일 적고 Enter", done: false),
                TodoItem(text: "네모 눌러서 체크", done: false),
                TodoItem(text: "제목 줄 끌어서 옮기기 · 오른쪽 클릭 메뉴", done: false),
            ]
            save()
        }
        load()
        // 파일을 밖에서 고쳐도 반영
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.reloadIfChanged()
        }
    }

    private func mtime() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    func load() {
        guard let s = try? String(contentsOf: url, encoding: .utf8) else { return }
        var out: [TodoItem] = []
        for raw in s.components(separatedBy: .newlines) {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("- [x] ") || t.hasPrefix("- [X] ") {
                out.append(TodoItem(text: String(t.dropFirst(6)), done: true))
            } else if t.hasPrefix("- [ ] ") {
                out.append(TodoItem(text: String(t.dropFirst(6)), done: false))
            } else if t.hasPrefix("- ") {
                out.append(TodoItem(text: String(t.dropFirst(2)), done: false))
            }
        }
        // 글이 같은 항목은 id를 유지 (화면 깜빡임 방지)
        var old = items
        for i in out.indices {
            if let j = old.firstIndex(where: { $0.text == out[i].text }) {
                out[i].id = old[j].id
                old.remove(at: j)
            }
        }
        if out != items { items = out }
        lastMtime = mtime()
    }

    private func reloadIfChanged() {
        if let m = mtime(), m != lastMtime { load() }
    }

    func save() {
        let s = items.map { "- [\($0.done ? "x" : " ")] \($0.text)" }.joined(separator: "\n") + "\n"
        try? s.write(to: url, atomically: true, encoding: .utf8)
        lastMtime = mtime()
    }

    // ───────── 실행 취소 (⌘Z / ⇧⌘Z, 메뉴) ─────────
    // 바꾸기 직전 목록을 통째로 기억했다가 되돌림 (앱을 끄면 사라짐 → 지운 글은 '지운 항목.md'에도 남김)
    let undo: UndoManager = {
        let u = UndoManager(); u.levelsOfUndo = 100; u.groupsByEvent = false; return u
    }()
    private func record(_ before: [TodoItem], _ name: String) {
        guard before != items else { return }
        undo.beginUndoGrouping()
        undo.registerUndo(withTarget: self) { s in
            let cur = s.items
            s.items = before; s.save()
            s.record(cur, name)   // 되돌린 걸 다시 실행할 수 있게
        }
        undo.setActionName(name)
        undo.endUndoGrouping()
    }
    var undoTitle: String? { undo.canUndo ? "실행 취소: \(undo.undoActionName)" : nil }
    var redoTitle: String? { undo.canRedo ? "다시 실행: \(undo.redoActionName)" : nil }
    func undoLast() { if undo.canUndo { undo.undo() } }
    func redoLast() { if undo.canRedo { undo.redo() } }

    // 지운 글 보관 (앱을 껐다 켜도 찾을 수 있게): 같은 폴더 '지운 항목.md' 맨 뒤에 날짜와 함께
    private func keepDeleted(_ gone: [TodoItem]) {
        guard !gone.isEmpty else { return }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        let lines = gone.map { "- [\($0.done ? "x" : " ")] \($0.text)  (\(f.string(from: Date())) 지움)" }.joined(separator: "\n") + "\n"
        let u = url.deletingLastPathComponent().appendingPathComponent("지운 항목.md")
        if let h = try? FileHandle(forWritingTo: u) {
            h.seekToEndOfFile(); h.write(lines.data(using: .utf8)!); try? h.close()
        } else {
            try? lines.write(to: u, atomically: true, encoding: .utf8)
        }
    }
    private func short(_ t: String) -> String { t.count > 14 ? String(t.prefix(14)) + "…" : t }

    func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let b = items
        items[i].done.toggle(); save()
        record(b, items[i].done ? "'\(short(items[i].text))' 체크" : "'\(short(items[i].text))' 체크 해제")
    }
    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let b = items
        items.append(TodoItem(text: t, done: false)); save()
        record(b, "'\(short(t))' 추가")
    }
    func remove(_ id: UUID) {
        let b = items
        let gone = items.filter { $0.id == id }
        items.removeAll { $0.id == id }; save()
        keepDeleted(gone)
        record(b, "'\(short(gone.first?.text ?? ""))' 삭제")
    }
    func rename(_ id: UUID, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let b = items
        if t.isEmpty { keepDeleted([items[i]]); items.remove(at: i) } else { items[i].text = t }
        save()
        record(b, t.isEmpty ? "'\(short(b[i].text))' 삭제" : "'\(short(t))' 수정")
    }
    // 끌어서 순서 바꾸기: 끌기 시작할 때 목록을 기억했다가 놓을 때 한 번에 기록
    private var dragBefore: [TodoItem]?
    func beginDrag() { if dragBefore == nil { dragBefore = items } }
    func endDrag() {
        save()
        if let b = dragBefore { record(b, "순서 바꾸기") }
        dragBefore = nil
    }
    func moveLive(from: Int, to: Int) {
        guard items.indices.contains(from), items.indices.contains(to), from != to else { return }
        let it = items.remove(at: from); items.insert(it, at: to)
    }
    func clearDone() {
        let b = items
        keepDeleted(items.filter { $0.done })
        items.removeAll { $0.done }; save()
        record(b, "완료한 항목 지우기")
    }
    func move(_ id: UUID, by d: Int) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let j = i + d
        guard items.indices.contains(j) else { return }
        let b = items
        items.swapAt(i, j); save()
        record(b, "순서 바꾸기")
    }
}

// MARK: - 창 끌기용 손잡이 (맨 위에 깔아서 어디를 잡아도 끌림, 오른쪽 클릭 = 메뉴)

final class DragNSView: NSView {
    var menuProvider: (() -> NSMenu)?
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() }
}
struct DragHandle: NSViewRepresentable {
    var menu: () -> NSMenu
    func makeNSView(context: Context) -> DragNSView { let v = DragNSView(); v.menuProvider = menu; return v }
    func updateNSView(_ v: DragNSView, context: Context) { v.menuProvider = menu }
}

// MARK: - 디자인

enum Theme: String, CaseIterable {
    case basic, ggd, amongus
    var title: String {
        switch self { case .basic: return "기본"; case .ggd: return "구스구스덕"; case .amongus: return "어몽어스" }
    }
}

struct RowFramesKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct SizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

let doneGreen = Color(red: 0.36, green: 0.86, blue: 0.42)

// 구스구스덕 맵마다 다른 업무창 색 (스팀 공식 스크린샷·사용자 캡처에서 잰 값)
struct GGDSkin {
    let key: String, title: String
    let edge: Color      // 테두리 (위·옆)
    let edgeLow: Color   // 아래 테두리 (위보다 조금 밝음)
    let shine: Color     // 테두리에 비스듬히 들어간 반짝 줄
    let line: Color      // 테두리 안팎 검은 선
    let head: Color      // '업무' 줄 바탕
    let bar: Color       // 진행 바 바탕
}
private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
// 색 = 스팀 공식 스크린샷·사용자 캡처에서 잰 값 (반짝 줄 무늬는 맵 공통, 색만 다름)
let ggdSkins: [GGDSkin] = [
    GGDSkin(key: "brown", title: "갈색", edge: rgb(0.31, 0.20, 0.06), edgeLow: rgb(0.37, 0.24, 0.08), shine: rgb(0.50, 0.34, 0.13),
            line: rgb(0.06, 0.01, 0), head: rgb(0.10, 0.05, 0), bar: rgb(0.04, 0.02, 0)),
    GGDSkin(key: "green", title: "초록", edge: rgb(0.01, 0.21, 0.11), edgeLow: rgb(0.02, 0.26, 0.13), shine: rgb(0.08, 0.40, 0.24),
            line: rgb(0, 0.02, 0.01), head: rgb(0.0, 0.03, 0.015), bar: rgb(0, 0.005, 0)),
    GGDSkin(key: "purple", title: "보라", edge: rgb(0.05, 0.02, 0.20), edgeLow: rgb(0.08, 0.03, 0.25), shine: rgb(0.17, 0.06, 0.38),
            line: rgb(0, 0, 0.02), head: rgb(0.0, 0.0, 0.06), bar: rgb(0, 0, 0.012)),
    // 회색 = 블랙 스완 맵 (게임 가이드 사이트 Gamepur 스크린샷에서 잰 값)
    GGDSkin(key: "gray", title: "회색", edge: rgb(0.41, 0.41, 0.43), edgeLow: rgb(0.53, 0.53, 0.56), shine: rgb(0.71, 0.70, 0.74),
            line: rgb(0.01, 0.01, 0.02), head: rgb(0.11, 0.13, 0.20), bar: rgb(0.067, 0.063, 0.094)),
]
// 반짝 줄 자리 (상자 폭에 대한 비율, 게임 캡처 실측): 진행 바 / '업무' 줄
let ggdShineBar: (top: [(Double, Double)], bottom: [(Double, Double)]) = ([(0.085, 0.31)], [])
let ggdShineHead: (top: [(Double, Double)], bottom: [(Double, Double)]) = ([(0.215, 0.335), (0.685, 0.715)], [(0.06, 0.085), (0.18, 0.42)])

// 비스듬한(/) 반짝 줄들
struct ShineBand: Shape {
    var segs: [(Double, Double)]
    func path(in r: CGRect) -> Path {
        var p = Path(); let s = r.height
        for (a, b) in segs {
            let x0 = r.minX + r.width * a, x1 = r.minX + r.width * b
            p.move(to: CGPoint(x: x0 + s, y: r.minY)); p.addLine(to: CGPoint(x: x1 + s, y: r.minY))
            p.addLine(to: CGPoint(x: x1, y: r.maxY)); p.addLine(to: CGPoint(x: x0, y: r.maxY)); p.closeSubpath()
        }
        return p
    }
}
func ggdSkin(_ key: String) -> GGDSkin { ggdSkins.first { $0.key == key } ?? ggdSkins[0] }
let gold = Color(red: 0.89, green: 0.70, blue: 0.27)
let auGreen = Color(red: 0.27, green: 0.84, blue: 0.17)

// 글자 검정 테두리 (어떤 화면 위에서도 보이게)
extension View {
    func outlined(_ w: CGFloat = 1, opacity: Double = 0.85) -> some View {
        let c = Color.black.opacity(opacity)
        return self
            .shadow(color: c, radius: 0, x: w, y: w)
            .shadow(color: c, radius: 0, x: -w, y: -w)
            .shadow(color: c, radius: 0, x: w, y: -w)
            .shadow(color: c, radius: 0, x: -w, y: w)
    }
}

struct ListView: View {
    @ObservedObject var store: Store
    var onSize: (CGSize) -> Void
    var actions: AppActions

    @AppStorage("theme") private var themeRaw = Theme.ggd.rawValue
    @AppStorage("collapsed") private var collapsed = false
    @AppStorage("panelWidth") private var width: Double = 300
    @AppStorage("fontScale") private var fontScale: Double = 1.0
    func f(_ x: CGFloat) -> CGFloat { x * CGFloat(fontScale) }
    @AppStorage("fontMode") private var fontMode = "game"
    var game: Bool { fontMode == "game" }
    // 글꼴: 기본 = 시스템 글꼴 / 게임 = Noto Sans KR (영문 진행 바는 Arimo), 앱 안에 넣어 둔 글꼴
    func fntRaw(_ size: CGFloat, _ w: Font.Weight, latin: Bool = false) -> Font {
        game ? Font.custom(latin ? "Arimo" : "Noto Sans KR", fixedSize: size).weight(w) : .system(size: size, weight: w)
    }
    func fnt(_ size: CGFloat, _ w: Font.Weight, latin: Bool = false) -> Font { fntRaw(f(size), w, latin: latin) }
    // 어몽어스 목록: 영문·숫자는 Arimo(게임의 Arial 계열), 한글은 Noto Sans KR로 이어서
    func auListFont(_ size: CGFloat) -> Font {
        guard game else { return .system(size: size, weight: .regular) }
        let ko = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: "Noto Sans KR" as CFString] as CFDictionary)
        let d = CTFontDescriptorCreateWithAttributes([
            kCTFontFamilyNameAttribute: "Arimo" as CFString,
            kCTFontCascadeListAttribute: [ko] as CFArray
        ] as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(d, size, nil))
    }
    @State private var newText = ""
    @State private var hover: UUID?
    @State private var listHover = false
    @State private var editing: UUID?
    @State private var editText = ""
    @State private var dragID: UUID?
    @State private var dragStartMid: CGFloat = 0
    @State private var dragY: CGFloat = 0
    @State private var rowFrames: [UUID: CGRect] = [:]
    @FocusState private var focus: Field?
    enum Field: Hashable { case add, edit }

    var theme: Theme { Theme(rawValue: themeRaw) ?? .ggd }
    var doneCount: Int { store.items.filter(\.done).count }
    var progress: Double { store.items.isEmpty ? 0 : Double(doneCount) / Double(store.items.count) }
    var drag: DragHandle { DragHandle(menu: actions.menu) }

    var body: some View {
        Group {
            switch theme {
            case .basic: basicBody
            case .ggd: ggdBody
            case .amongus: auBody
            }
        }
        .frame(width: width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { g in Color.clear.preference(key: SizeKey.self, value: g.size) })
        .onPreferenceChange(SizeKey.self) { onSize($0) }
        .environment(\.colorScheme, .dark)
    }

    func collapseButton(up: String, down: String, size: CGFloat = 12) -> some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { collapsed.toggle() } } label: {
            Image(systemName: collapsed ? down : up)
                .font(.system(size: f(size), weight: .bold))
                .foregroundColor(.white)
                .frame(width: f(24), height: f(24))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // ───────── 기본 ─────────
    var basicBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .trailing) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("할 일").font(fnt(14, .bold)).foregroundColor(.white)
                        Spacer()
                        Text("\(doneCount) / \(store.items.count)")
                            .font(game ? fnt(12, .semibold) : .system(size: f(12), weight: .semibold, design: .rounded))
                            .foregroundColor(doneCount == store.items.count && !store.items.isEmpty ? doneGreen : .white.opacity(0.7))
                            .padding(.trailing, 26)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.15))
                            Capsule().fill(doneGreen).frame(width: max(0, g.size.width * progress))
                                .animation(.easeOut(duration: 0.25), value: progress)
                        }
                    }
                    .frame(height: 6)
                }
                .overlay(drag)
                collapseButton(up: "chevron.down", down: "chevron.right", size: 11)
                    .offset(y: -7)
            }
            if !collapsed {
                VStack(alignment: .leading, spacing: 2) {
                    rowsList
                }
                addField(placeholder: "할 일 추가")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    // ───────── 구스구스덕 느낌 ─────────
    // 게임 캡처에서 잰 값: 금빛 갈색 테두리(바깥·안쪽 검은 선) + 짙은 갈색 바탕, 목록은 머리글 바로 아래 안쪽으로 붙음
    @AppStorage("ggdSkin") private var ggdSkinKey = "brown"
    var skin: GGDSkin { ggdSkin(ggdSkinKey) }
    var ggdGold: Color { skin.edge }
    var ggdLine: Color { skin.line }
    var ggdHead: Color { skin.head.opacity(0.95) }
    var ggdBarIn: Color { skin.bar.opacity(0.95) }
    let ggdList = Color(red: 0.58, green: 0.56, blue: 0.53).opacity(0.96)

    // 테두리: 위·옆 = 기본색, 아래 = 조금 밝은 색, 위·아래 테두리에 비스듬한 반짝 줄 (게임 테두리 무늬)
    func ggdFrame(head: Bool) -> some View {
        let b = f(4) + 1
        let pat = head ? ggdShineHead : ggdShineBar
        return GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Rectangle().strokeBorder(ggdGold, lineWidth: b)
                Rectangle().fill(head ? skin.edgeLow : skin.edgeLow.opacity(1))
                    .frame(width: g.size.width, height: b).offset(y: g.size.height - b)
                ShineBand(segs: pat.top).fill(skin.shine)
                    .frame(width: g.size.width - 2 * b, height: b).offset(x: b)
                ShineBand(segs: pat.bottom).fill(skin.shine)
                    .frame(width: g.size.width - 2 * b, height: b).offset(x: b, y: g.size.height - b)
                Rectangle().strokeBorder(ggdLine, lineWidth: 1)
                Rectangle().strokeBorder(ggdLine, lineWidth: 1).padding(b - 1)
            }
            .clipped()
        }
        .allowsHitTesting(false)
    }

    var ggdBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { g in
                let inset = f(4) + 1 + f(2)
                ZStack(alignment: .leading) {
                    Rectangle().fill(ggdBarIn)
                    Rectangle().fill(doneGreen)
                        .frame(width: max(0, (g.size.width - inset * 2) * progress))
                        .padding(inset)
                        .animation(.easeOut(duration: 0.25), value: progress)
                }
                .overlay(ggdFrame(head: false))
            }
            .frame(height: f(34))
            .overlay(drag)

            Color.clear.frame(height: f(12))

            ZStack(alignment: .trailing) {
                HStack {
                    Text("업무").font(fnt(22.5, game ? .black : .heavy)).foregroundColor(.white)
                    Spacer()
                }
                .padding(.leading, f(12.7))
                .frame(maxWidth: .infinity)
                .frame(height: f(48))
                .background(ggdHead)
                .overlay(ggdFrame(head: true))
                .overlay(drag)
                Button { withAnimation(.easeOut(duration: 0.15)) { collapsed.toggle() } } label: {
                    Triangle(up: !collapsed)
                        .fill(Color.white)
                        .frame(width: f(12.4), height: f(8))
                        .frame(width: f(24), height: f(24))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, f(21))
            }

            if !collapsed {
                VStack(alignment: .leading, spacing: 0) {
                    rowsList
                    addField(placeholder: "업무 추가")
                }
                .background(ggdList)
                .padding(.horizontal, f(3.4))
            }
        }
    }

    // ───────── 어몽어스 느낌 ─────────
    // 진행 바: 회색 테두리 + 진한 초록 칸 + 업무 수만큼 눈금, 접으면 왼쪽 세로 탭만 / 펴면 회색 목록 + 오른쪽 위 세로 탭
    let auTrack = Color(red: 0.24, green: 0.32, blue: 0.24)
    let auFrame = Color(red: 0.74, green: 0.78, blue: 0.78)
    let auFill = Color(red: 0.30, green: 0.86, blue: 0.33)
    let auPanel = Color(white: 0.585).opacity(0.556)   // 밝은 배경·어두운 배경 두 캡처로 역산
    let auText = Color(white: 0.84)

    var auBar: some View {
        GeometryReader { g in
            let H = g.size.height
            let o = H * 0.068, fr = H * 0.108, dl = H * 0.054   // 검은 테두리 · 밝은 틀 · 안쪽 어두운 선
            let pad = o + fr + dl
            let iw = g.size.width - pad * 2, ih = H - pad * 2
            let n = max(store.items.count, 1)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.black)
                Rectangle().fill(auFrame).padding(o)
                Rectangle().fill(Color(white: 0.10)).padding(o + fr)
                ZStack(alignment: .leading) {
                    Rectangle().fill(auTrack)
                    Rectangle().fill(auFill)
                        .frame(width: max(0, iw * progress))
                        .animation(.easeOut(duration: 0.25), value: progress)
                    // 눈금: 업무 수만큼, 칸 높이 전체
                    ForEach(1..<n, id: \.self) { i in
                        Rectangle().fill(Color.black)
                            .frame(width: H * 0.081, height: ih)
                            .offset(x: iw * CGFloat(i) / CGFloat(n) - H * 0.04)
                    }
                }
                .frame(width: iw, height: ih)
                .offset(x: pad, y: pad)
                // 한국어판도 진행 바 글자는 영어 그대로 (한국어판 플레이 화면 확인), 굵게
                Text("TOTAL TASKS COMPLETED")
                    .font(fntRaw(H * 0.31, .bold, latin: true))   // 한국어판 화면: 굵게, 바 높이의 31%
                    .foregroundColor(.white)
                    .outlined(0.5)
                    .fixedSize()
                    .frame(height: H, alignment: .center)
                    .offset(x: H * 0.30, y: -H * 0.02)
            }
        }
        .frame(height: f(36))
        .overlay(drag)
    }

    // 한국어판 플레이 화면에서 잰 값 (진행 바 높이 H = f(36) 기준)
    //  · 목록 칸 폭 = 가장 긴 글자만큼, 오른쪽에 '일과' 세로 탭 칸(폭 0.73H · 높이 2.55H)이 붙어 아래 모서리가 꺾임
    //  · 글자 = 밝은 회색 + 얇은 검은 외곽선, 크기 0.5H, 줄 간격 0.59H
    var auTabW: CGFloat { f(26) }
    var auTabH: CGFloat { f(92) }

    func auTab(_ active: Bool) -> some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { collapsed.toggle() } } label: {
            Text("일과")
                .font(fnt(16, .regular))
                .foregroundColor(auText)
                .outlined(0.8)
                .fixedSize()
                .rotationEffect(.degrees(-90))   // 게임처럼 아래에서 위로 읽힘
                .frame(width: auTabW, height: active ? auTabH : f(56))
                .background(active ? Color.clear : auPanel)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var auBody: some View {
        VStack(alignment: .leading, spacing: f(9.7)) {
            auBar
            if collapsed {
                auTab(false).padding(.leading, f(1.6))
            } else {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        rowsList
                        // 추가 칸은 목록에 마우스를 올렸을 때만 (원래 화면엔 없는 줄이라)
                        if listHover || !newText.isEmpty || focus == .add || store.items.isEmpty {
                            addField(placeholder: "일과 추가")
                        }
                    }
                    .padding(.top, f(8.5))
                    .padding(.bottom, f(8))
                    .padding(.leading, f(5))
                    // 업무가 적어도 탭 칸이 아래로 삐져나오지 않게 최소 높이 = 탭 칸 높이 (꺾임은 목록이 더 길 때만)
                    .frame(minWidth: f(190), minHeight: auTabH, alignment: .topLeading)
                    .background(auPanel)
                    auTab(true)
                        .background(auPanel)
                }
                .frame(maxWidth: width - f(1.6), alignment: .leading)
                .padding(.leading, f(1.6))
                .onHover { listHover = $0 }
            }
        }
    }

    // ───────── 목록 (줄 끌어서 순서 바꾸기) ─────────
    var rowsList: some View {
        VStack(alignment: .leading, spacing: theme == .basic ? 2 : 0) {
            ForEach(store.items) { item in row(item) }
        }
        .coordinateSpace(name: "rows")
        .onPreferenceChange(RowFramesKey.self) { rowFrames = $0 }
    }

    func dragOffset(_ item: TodoItem) -> CGFloat {
        guard dragID == item.id, let f = rowFrames[item.id] else { return 0 }
        return dragY - f.midY
    }

    func reorderGesture(_ item: TodoItem) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named("rows"))
            .onChanged { v in
                if dragID == nil {
                    dragID = item.id
                    dragStartMid = rowFrames[item.id]?.midY ?? v.startLocation.y
                    editing = nil
                    store.beginDrag()
                }
                dragY = dragStartMid + v.translation.height
                guard let cur = store.items.firstIndex(where: { $0.id == item.id }) else { return }
                // 끄는 줄이 옆 줄의 가운데를 넘어가면 자리 바꿈
                if cur > 0, let up = rowFrames[store.items[cur - 1].id], dragY < up.midY {
                    withAnimation(.easeOut(duration: 0.12)) { store.moveLive(from: cur, to: cur - 1) }
                } else if cur < store.items.count - 1, let dn = rowFrames[store.items[cur + 1].id], dragY > dn.midY {
                    withAnimation(.easeOut(duration: 0.12)) { store.moveLive(from: cur, to: cur + 1) }
                }
            }
            .onEnded { _ in
                withAnimation(.easeOut(duration: 0.12)) { dragID = nil }
                store.endDrag()
            }
    }

    // ───────── 항목 한 줄 (디자인별) ─────────
    func row(_ item: TodoItem) -> some View {
        let size: CGFloat = f(theme == .basic ? 13 : (theme == .ggd ? 16 : 16.5))
        let weight: Font.Weight = theme == .basic ? .regular : (theme == .ggd ? (game ? .bold : .semibold) : .regular)
        let strike = theme != .amongus
        // ✕ 가운데 = ▲ 가운데 (머리글 오른쪽 끝에서 f(33), 목록은 f(3.4) 안쪽, 줄 오른쪽 여백 10)
        // ✕ 자리는 ✕ 글자만큼만 잡고(오른쪽 여백으로 ▲ 밑에 맞춤) 글자 칸을 최대한 넓게
        let gap: CGFloat = theme == .basic ? 8 : (theme == .ggd ? f(14.7) : 10)
        let xGlyph: CGFloat = f(10)
        let xRight: CGFloat = theme == .ggd ? max(0, f(33) - f(3.4) - 10 - xGlyph / 2) : 0
        return HStack(alignment: .firstTextBaseline, spacing: gap) {
            if theme != .amongus {
                Button { store.toggle(item.id) } label: {
                    Group {
                        if theme == .basic {
                            Image(systemName: item.done ? "checkmark.square.fill" : "square")
                                .font(.system(size: f(15)))
                                .foregroundColor(item.done ? doneGreen : .white.opacity(0.85))
                        } else {
                            Image(systemName: item.done ? "checkmark.circle.fill" : "scope")
                                .font(.system(size: f(10), weight: .heavy))
                                .foregroundColor(item.done ? doneGreen : gold)
                                .outlined()
                        }
                    }
                    .frame(width: theme == .ggd ? f(11) : f(18), height: f(18))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if editing == item.id {
                TextField("", text: $editText)
                    .textFieldStyle(.plain)
                    .font(theme == .amongus ? auListFont(size) : fntRaw(size, weight))
                    .tracking(theme == .ggd ? size * 0.06 : 0)
                    .foregroundColor(.white)
                    .modifier(OutlineIf(on: theme != .basic, w: theme == .amongus ? 0.7 : 1))   // 고치는 동안에도 검은 외곽선 그대로
                    .focused($focus, equals: .edit)
                    .onSubmit { store.rename(item.id, editText); editing = nil }
                    .onExitCommand { editing = nil }
            } else {
                Text(item.text)
                    .font(theme == .amongus ? auListFont(size) : fntRaw(size, weight))
                    .tracking(theme == .ggd ? size * 0.06 : 0)
                    .strikethrough(strike && item.done, color: doneGreen)
                    .foregroundColor(item.done ? (theme == .amongus ? auGreen : doneGreen) : (theme == .amongus ? auText : .white))
                    .modifier(OutlineIf(on: theme != .basic, w: theme == .amongus ? 0.7 : 1))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: theme == .amongus ? nil : .infinity, alignment: .leading)   // 어몽어스는 칸 폭 = 글자 폭
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { startEdit(item) }
                    .onTapGesture { store.toggle(item.id) }
            }

            // ✕ 자리는 늘 비워 둠 (마우스 올릴 때 글자 줄이 바뀌지 않게) — 안 보일 땐 투명·안 눌림
            if editing != item.id {
                Button { store.remove(item.id); actions.focusPanel() } label: {   // 지운 뒤 바로 ⌘Z가 되게 키보드를 받음
                    Image(systemName: "xmark")
                        .font(.system(size: f(10), weight: .bold))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(width: xGlyph + 4, height: f(18))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, xRight)
                .padding(.leading, -gap * 0.6)
                // 첫 줄 글자 가운데 높이에 맞춤 (글자 기준선에 붙으면 아래로 처짐)
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + size * 0.36 }
                .opacity(hover == item.id ? 1 : 0)
                .allowsHitTesting(hover == item.id)
                .help("삭제")
            }
        }
        .padding(.vertical, theme == .basic ? 3 : (theme == .ggd ? f(7.4) : f(1.7)))
        .padding(.leading, theme == .basic ? 4 : (theme == .ggd ? f(9) : f(8)))
        .padding(.trailing, theme == .basic ? 4 : (theme == .ggd ? 10 : 8))
        .background(
            RoundedRectangle(cornerRadius: theme == .basic ? 5 : 0)
                .fill(Color.white.opacity(hover == item.id ? 0.08 : 0))
        )
        .background(Color.white.opacity(dragID == item.id ? 0.14 : 0))
        .shadow(color: .black.opacity(dragID == item.id ? 0.55 : 0), radius: 6)
        .offset(y: dragOffset(item))
        .background(GeometryReader { g in
            Color.clear.preference(key: RowFramesKey.self, value: [item.id: g.frame(in: .named("rows"))])
        })
        .contentShape(Rectangle())
        .gesture(reorderGesture(item))
        .onHover { hover = $0 ? item.id : (hover == item.id ? nil : hover) }
        .contextMenu {
            Button(item.done ? "체크 해제" : "체크") { store.toggle(item.id) }
            Button("수정") { startEdit(item) }
            Button("위로") { store.move(item.id, by: -1) }
            Button("아래로") { store.move(item.id, by: 1) }
            Divider()
            Button("삭제") { store.remove(item.id); actions.focusPanel() }
            if let t = store.undoTitle {
                Divider()
                Button(t + "  ⌘Z") { store.undoLast() }
            }
            if let t = store.redoTitle { Button(t + "  ⇧⌘Z") { store.redoLast() } }
        }
        .zIndex(dragID == item.id ? 1 : 0)
    }

    func startEdit(_ item: TodoItem) {
        editText = item.text
        editing = item.id
        actions.focusPanel()
        DispatchQueue.main.async { focus = .edit }
    }

    func addField(placeholder: String) -> some View {
        HStack(spacing: theme == .basic ? 8 : (theme == .ggd ? f(14.7) : 10)) {
            Image(systemName: "plus")
                .font(.system(size: f(11), weight: .bold))
                .foregroundColor(.white.opacity(0.5))
                .frame(width: theme == .ggd ? f(11) : f(18))
            TextField(placeholder, text: $newText)
                .textFieldStyle(.plain)
                .font(fnt(theme == .basic ? 13 : 14, .medium))
                .foregroundColor(.white)
                .modifier(OutlineIf(on: theme != .basic && !newText.isEmpty, w: theme == .amongus ? 0.7 : 1))   // 적는 글자도 외곽선
                .frame(width: theme == .amongus ? f(150) : nil)
                .focused($focus, equals: .add)
                .onSubmit {
                    // 한글 조합 중에 엔터를 치면 마지막 글자가 엔터 뒤에 들어옴 → 한 박자 늦게 받아서 비움
                    DispatchQueue.main.async {
                        store.add(newText)
                        newText = ""
                        focus = .add
                    }
                }
                .onExitCommand { newText = ""; focus = nil; actions.giveBackFocus() }
        }
        .padding(.leading, theme == .basic ? 4 : (theme == .ggd ? f(9) : 10))
        .padding(.trailing, theme == .basic ? 4 : 10)
        .padding(.vertical, theme == .basic ? 2 : (theme == .ggd ? f(6) : 6))
        // 추가 줄 어디를 눌러도(+ 표시·여백 포함): 창이 키보드를 받고 커서를 입력칸에 넣음
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded {
            actions.focusPanel()
            DispatchQueue.main.async { focus = .add }
        })
        .onChange(of: focus) { v in   // macOS 13도 되게 옛 모양 (여기선 창을 깨우지 않음: 켤 때 자동으로 커서가 들어와 FCP 키보드를 뺏게 됨)
            inputLog("입력칸 커서 = \(v.map { "\($0)" } ?? "없음")")
        }
    }
}

// 구구덕 ▲ (게임 것은 납작한 삼각형)
struct Triangle: Shape {
    var up: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if up { p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)) }
        else { p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)) }
        p.closeSubpath(); return p
    }
}

struct OutlineIf: ViewModifier {
    var on: Bool
    var w: CGFloat = 1
    // 켜고 끌 때 if/else로 갈라 쓰면 그 안의 입력칸이 새로 만들어져서 치던 글자·조합 중인 한글이 날아감
    // → 늘 같은 모양으로 두고 외곽선 진하기만 0으로
    func body(content: Content) -> some View {
        content.outlined(w, opacity: on ? 0.85 : 0)
    }
}

// MARK: - 설정 창

struct SettingsView: View {
    @AppStorage("theme") private var themeRaw = Theme.ggd.rawValue
    @AppStorage("panelWidth") private var width: Double = 300
    @AppStorage("fontScale") private var fontScale: Double = 1.0
    @AppStorage("alpha") private var alpha: Double = 1.0
    @AppStorage("fontMode") private var fontMode = "game"
    @AppStorage("ggdSkin") private var ggdSkinKey = "brown"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("디자인").frame(width: 64, alignment: .leading)
                Picker("", selection: $themeRaw) {
                    ForEach(Theme.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            HStack {
                Text("구구덕 색").frame(width: 64, alignment: .leading)
                Picker("", selection: $ggdSkinKey) {
                    ForEach(ggdSkins, id: \.key) { Text($0.title).tag($0.key) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(themeRaw != Theme.ggd.rawValue)
            }
            HStack {
                Text("글꼴").frame(width: 64, alignment: .leading)
                Picker("", selection: $fontMode) {
                    Text("기본").tag("system")
                    Text("게임").tag("game")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            slider("폭", $width, 200...700, 10, "\(Int(width))")
            slider("글자 크기", $fontScale, 0.7...2.0, 0.05, "\(Int((fontScale * 100).rounded()))%")
            slider("투명도", $alpha, 0.2...1.0, 0.05, "\(Int((alpha * 100).rounded()))%")
            HStack {
                Spacer()
                Button("기본값으로") { width = 300; fontScale = 1.0; alpha = 1.0 }
            }
        }
        .padding(16)
        .frame(width: 380)
    }

    func slider(_ label: String, _ v: Binding<Double>, _ r: ClosedRange<Double>, _ step: Double, _ text: String) -> some View {
        HStack {
            Text(label).frame(width: 64, alignment: .leading)
            Slider(value: v, in: r, step: step)
            Text(text).monospacedDigit().frame(width: 46, alignment: .trailing)
        }
    }
}

// MARK: - 창

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // 키보드를 안 가로채는 창이라, 입력칸을 눌러도 창이 키보드를 못 받거나(첫 클릭은 창만 깨우고 끝)
    // 입력칸에 커서가 안 들어가서 치는 글자가 갈 곳이 없던 것 → 입력칸을 누르면 먼저 키보드를 받게 함
    override func sendEvent(_ e: NSEvent) {
        if e.type == .leftMouseDown, let cv = contentView {
            let p = (cv.superview ?? cv).convert(e.locationInWindow, from: nil)
            let hit = cv.hitTest(p)
            let isText = isTextInput(hit)
            if isText && !isKeyWindow { makeKey() }
            inputLog("클릭 \(hit.map { String(describing: type(of: $0)) } ?? "-") 입력칸=\(isText) 키창=\(isKeyWindow)")
        } else if e.type == .keyDown, handleCommandKey(e) {
            return
        } else if e.type == .keyDown {
            // 글자는 적지 않음: 키가 어디로 가는지만
            let fr = firstResponder
            if !(fr is NSTextView) { inputLog("키 입력 갈 곳 없음 (받는 곳: \(fr.map { String(describing: type(of: $0)) } ?? "-"))") }
        }
        super.sendEvent(e)
    }

    // ⌘Z ⇧⌘Z ⌘X ⌘C ⌘V ⌘A — 화면 맨 위 메뉴가 없어도(다른 앱이 앞에 있어도) 되게 직접 처리
    // 한글 입력 중이어도 되게 글자가 아니라 키 자리(keyCode)로 봄
    var listUndo: (() -> Void)?
    var listRedo: (() -> Void)?
    func handleCommandKey(_ e: NSEvent) -> Bool {
        let m = e.modifierFlags.intersection([.command, .shift, .option, .control])
        guard m == .command || m == [.command, .shift] else { return false }
        let shift = m.contains(.shift)
        let tv = firstResponder as? NSTextView
        switch e.keyCode {
        case 6:   // Z
            // 입력칸에 글자가 있으면 그 글자 되돌리기, 아니면 목록(지우기·체크·추가·순서) 되돌리기
            if let tv, !tv.string.isEmpty, let um = tv.undoManager, shift ? um.canRedo : um.canUndo {
                shift ? um.redo() : um.undo()
            } else {
                shift ? listRedo?() : listUndo?()
            }
            return true
        case 7 where !shift: if let tv { tv.cut(nil) }; return tv != nil          // X
        case 8 where !shift: if let tv { tv.copy(nil) }; return tv != nil         // C
        case 9 where !shift: if let tv { tv.paste(nil) }; return tv != nil        // V
        case 0 where !shift: if let tv { tv.selectAll(nil) }; return tv != nil    // A
        default: return false
        }
    }
}

func isTextInput(_ v: NSView?) -> Bool {
    var cur = v
    while let c = cur {
        if c is NSTextField || c is NSTextView { return true }
        cur = c.superview
    }
    return false
}

// 입력 문제 추적용 짧은 기록 (~/Library/Logs/할일목록.log, 글자 내용은 안 남김, 200KB 넘으면 새로)
func inputLog(_ s: String) {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/할일목록.log")
    let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm:ss.SSS"
    let line = "\(f.string(from: Date())) \(s)\n"
    if let a = try? FileManager.default.attributesOfItem(atPath: url.path), (a[.size] as? Int ?? 0) > 200_000 {
        try? FileManager.default.removeItem(at: url)
    }
    if let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}

final class Host<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct AppActions {
    var menu: () -> NSMenu
    var focusPanel: () -> Void
    var giveBackFocus: () -> Void
}

// 메뉴 항목에 클로저를 붙이는 도우미
final class MenuAction: NSObject {
    let f: () -> Void
    init(_ f: @escaping () -> Void) { self.f = f }
    @objc func run() { f() }
}
func menuItem(_ title: String, on: Bool = false, _ f: @escaping () -> Void) -> NSMenuItem {
    let a = MenuAction(f)
    let it = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: "")
    it.target = a
    it.representedObject = a
    it.state = on ? .on : .off
    return it
}
func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
    let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let m = NSMenu(title: title)
    items.forEach { m.addItem($0) }
    it.submenu = m
    return it
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    var panel: Panel!
    let store = Store()
    let margin: CGFloat = 12
    var statusItem: NSStatusItem!
    var bag = Set<AnyCancellable>()
    let ud = UserDefaults.standard

    func applicationDidFinishLaunching(_ n: Notification) {
        // 앱 안에 넣어 둔 글꼴 등록 (Contents/Resources/Fonts)
        if let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
           let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter({ $0.pathExtension == "ttf" }) {
            CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
        }
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 120),
                      styleMask: [.borderless, .nonactivatingPanel],
                      backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = (ud.string(forKey: "theme") ?? "ggd") == "basic"   // 그림자 선은 기본 디자인만
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false
        panel.isMovable = true
        panel.becomesKeyOnlyIfNeeded = true   // 글 입력칸을 누를 때만 키보드를 받음 (FCP 단축키 안 가로챔)
        panel.delegate = self
        panel.alphaValue = CGFloat(ud.object(forKey: "alpha") as? Double ?? 1.0)
        panel.listUndo = { [weak self] in self?.store.undoLast() }
        panel.listRedo = { [weak self] in self?.store.redoLast() }

        let actions = AppActions(
            menu: { [unowned self] in self.buildMenu() },
            focusPanel: { [weak self] in self?.panel.makeKey() },
            giveBackFocus: { [weak self] in
                self?.panel.makeFirstResponder(nil)
                self?.panel.resignKey()
                NSWorkspace.shared.frontmostApplication?.activate()
            }
        )
        let view = ListView(store: store, onSize: { [weak self] s in self?.resize(to: s) }, actions: actions)
        let host = Host(rootView: view)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        resize(to: host.fittingSize)
        if let x = ud.object(forKey: "left") as? Double,
           let top = ud.object(forKey: "top") as? Double,
           NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: x + 20, y: top - 10)) }) {
            panel.setFrameTopLeftPoint(NSPoint(x: x, y: top))
        } else {
            placeTopLeft()
        }
        if !ud.bool(forKey: "hidden") { panel.orderFrontRegardless() }
        if CommandLine.arguments.contains("--settings") { DispatchQueue.main.async { self.openSettings() } }

        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged(_:)),
                                               name: UserDefaults.didChangeNotification, object: nil)

        // 상단바 아이콘 (켜져 있는지 보이고, 누르면 설정 메뉴)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = statusItem.button {
            let img = NSImage(systemSymbolName: "checklist", accessibilityDescription: "할일목록")
            img?.isTemplate = true
            b.image = img
            b.imagePosition = .imageOnly
        }
        let m = NSMenu()
        m.delegate = self
        statusItem.menu = m

        // 독에 떠 있을 때 화면 맨 위 메뉴 (앱 이름 › 숨기기 / 종료 ⌘Q)
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(menuItem("설정 (폭 · 글자 크기 · 투명도)…") { [weak self] in self?.openSettings() })
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "할일목록 가리기", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: "할일목록 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)
        // 편집 메뉴 (단축키는 창이 직접 받음, 여기는 메뉴로 누를 때용)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "편집")
        editMenu.delegate = self
        editItem.submenu = editMenu
        main.addItem(editItem)
        self.editMenu = editMenu
        NSApp.mainMenu = main
    }

    // 독 아이콘을 누르면: 숨겨 둔 목록을 다시 보이게
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { toggleHidden() }
        return false
    }

    // 독 아이콘 오른쪽 클릭: 상단바 아이콘과 같은 메뉴
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? { buildMenu() }

    // 상단바 메뉴를 열 때마다 새로 채움
    var editMenu: NSMenu?
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let src = menu === editMenu ? undoItems() : buildMenu().items
        src.forEach { it in it.menu?.removeItem(it); menu.addItem(it) }
    }

    // 실행 취소 / 다시 실행 메뉴 항목 (할 수 없으면 흐리게)
    func undoItems() -> [NSMenuItem] {
        let u = menuItem(store.undoTitle ?? "실행 취소") { [weak self] in self?.store.undoLast() }
        u.keyEquivalent = "z"; u.keyEquivalentModifierMask = [.command]
        let r = menuItem(store.redoTitle ?? "다시 실행") { [weak self] in self?.store.redoLast() }
        r.keyEquivalent = "z"; r.keyEquivalentModifierMask = [.command, .shift]
        if store.undoTitle == nil { u.action = nil }
        if store.redoTitle == nil { r.action = nil }
        return [u, r]
    }

    func buildMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        undoItems().forEach { $0.isEnabled = $0.action != nil; m.addItem($0) }
        m.addItem(menuItem("지운 항목 보기 (지운 항목.md)") { [weak self] in
            guard let self else { return }
            let u = self.store.url.deletingLastPathComponent().appendingPathComponent("지운 항목.md")
            if FileManager.default.fileExists(atPath: u.path) { NSWorkspace.shared.open(u) }
            else { NSWorkspace.shared.open(u.deletingLastPathComponent()) }
        })
        m.addItem(.separator())
        let theme = ud.string(forKey: "theme") ?? Theme.ggd.rawValue
        // 디자인 › 기본 / 구스구스덕 ▸ (맵 색: 갈색·초록·보라·회색) / 어몽어스
        let sk = ud.string(forKey: "ggdSkin") ?? "brown"
        m.addItem(submenu("디자인", Theme.allCases.map { t in
            if t == .ggd {
                let it = submenu(t.title, ggdSkins.map { k in
                    menuItem(k.title, on: theme == t.rawValue && k.key == sk) { [weak self] in
                        self?.ud.set(k.key, forKey: "ggdSkin"); self?.ud.set(t.rawValue, forKey: "theme")
                    }
                })
                it.state = theme == t.rawValue ? .on : .off
                return it
            }
            return menuItem(t.title, on: t.rawValue == theme) { [weak self] in self?.ud.set(t.rawValue, forKey: "theme") }
        }))
        let fm = ud.string(forKey: "fontMode") ?? "game"
        m.addItem(submenu("글꼴", [("기본", "system"), ("게임", "game")].map { (t, k) in
            menuItem(t, on: fm == k) { [weak self] in self?.ud.set(k, forKey: "fontMode") }
        }))
        let hidden = !panel.isVisible
        m.addItem(menuItem(hidden ? "보이기" : "숨기기") { [weak self] in self?.toggleHidden() })
        m.addItem(menuItem("설정 (폭 · 글자 크기 · 투명도)…") { [weak self] in self?.openSettings() })
        m.addItem(.separator())
        m.addItem(menuItem("완료한 항목 지우기") { [weak self] in self?.store.clearDone() })
        m.addItem(.separator())
        m.addItem(submenu("모니터", NSScreen.screens.enumerated().map { i, s in
            menuItem(s.localizedName, on: panel.screen == s) { [weak self] in
                self?.ud.set(s.localizedName, forKey: "screenName"); self?.placeTopLeft()
            }
        }))
        m.addItem(menuItem("왼쪽 위로 되돌리기") { [weak self] in self?.placeTopLeft() })
        m.addItem(.separator())
        m.addItem(menuItem("종료") { NSApp.terminate(nil) })
        return m
    }

    // 설정 창 (슬라이더, 움직이는 동안 바로 반영)
    var settingsPanel: NSPanel?
    func openSettings() {
        if settingsPanel == nil {
            let host = NSHostingView(rootView: SettingsView())
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                            styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.title = "할일목록 설정"
            p.level = .floating
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.becomesKeyOnlyIfNeeded = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = host
            settingsPanel = p
        }
        guard let p = settingsPanel else { return }
        if !p.isVisible {
            // 목록 바로 오른쪽에, 화면 밖으로 나가면 왼쪽에
            let f = panel.frame
            var x = f.maxX + 12
            if let scr = panel.screen, x + p.frame.width > scr.visibleFrame.maxX { x = f.minX - 12 - p.frame.width }
            p.setFrameTopLeftPoint(NSPoint(x: x, y: f.maxY))
        }
        p.orderFrontRegardless()
    }

    @objc func defaultsChanged(_ n: Notification) {
        let sh = (ud.string(forKey: "theme") ?? "ggd") == "basic"
        if panel.hasShadow != sh { panel.hasShadow = sh; panel.invalidateShadow() }
        let a = CGFloat(ud.object(forKey: "alpha") as? Double ?? 1.0)
        if abs(panel.alphaValue - a) > 0.001 { panel.alphaValue = a }
    }

    func toggleHidden() {
        if panel.isVisible { panel.orderOut(nil); ud.set(true, forKey: "hidden") }
        else { panel.orderFrontRegardless(); ud.set(false, forKey: "hidden") }
    }

    func placeTopLeft() {
        // 고른 모니터 → 없으면 가장 오른쪽 모니터
        let name = ud.string(forKey: "screenName")
        guard let scr = NSScreen.screens.first(where: { $0.localizedName == name })
                ?? NSScreen.screens.max(by: { $0.frame.maxX < $1.frame.maxX }) else { return }
        let v = scr.visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x: v.minX + margin, y: v.maxY - margin))
        savePosition()
    }

    // 위쪽 모서리는 고정한 채 크기만 바꿈
    func resize(to s: CGSize) {
        guard s.width > 0, s.height > 0, let p = panel else { return }
        let top = p.frame.maxY
        let f = NSRect(x: p.frame.minX, y: top - s.height, width: s.width, height: s.height)
        if f != p.frame { p.setFrame(f, display: true) }
    }

    func savePosition() {
        ud.set(Double(panel.frame.minX), forKey: "left")
        ud.set(Double(panel.frame.maxY), forKey: "top")
    }
    func windowDidMove(_ n: Notification) { savePosition() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)   // 독에 아이콘 보이기 (상단바 아이콘도 그대로)
app.run()

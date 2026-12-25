/*
 * This file is part of LiveWallpaper – LiveWallpaper App for macOS.
 * Copyright (C) 2025 Bios thusvill
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import AVFoundation
import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

enum L {
    static let selectFolderTitle = NSLocalizedString("Choose folder", comment: "")
    static let choose = NSLocalizedString("Choose", comment: "")
    static let generating = NSLocalizedString("Generating...", comment: "")
}

private enum AppTheme {
    static let yellow = Color.yellow
    static let neonYellow = Color(red: 1, green: 0.9, blue: 0.05)
}

// MARK: - UserDefaults Keys
enum UserDefaultsKeys {
    static let launchAtLogin = "LaunchAtLogin"
    static let showMenuBarIcon = "showMenuBarIcon"
    static let wallpaperFolder = "WallpaperFolder"
    static let scaleMode = "scale_mode"
    static let randomOnStartup = "random"
    static let randomOnLid = "random_lid"
    static let pauseOnAppFocus = "pauseOnAppFocus"
    static let volumePercentage = "wallpapervolumeprecentage"
    static let playbackFPS = "wallpaperfps"
    static let playbackSpeed = "wallpaperspeed"
    static let appLanguage = "app_language"
    static let vignetteBar = "vinttage_bar"
    static let rotation = "rotation"
    static let rdelay = "rdelay"
    static let rtype = "rtype"

}

// MARK: - Main Content View
struct ContentView: View {
    @StateObject private var viewModel = WallpaperViewModel()
    @ObservedObject var windowState: WallpaperWindowState
    @StateObject private var displayManager = DisplayManager()

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack {
                    Text("Wallpapers").font(.headline)
                    Spacer()
                    Button { viewModel.reloadContent() } label: { Image(systemName: "arrow.clockwise") }
                        .help("Reload")
                        .accessibilityLabel("Reload")
                    Button { windowState.showingSettings = true } label: { Image(systemName: "gearshape") }
                        .keyboardShortcut(",", modifiers: .command)
                        .help("Settings")
                        .accessibilityLabel("Settings")
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                Divider()
                VideoGridView(videos: viewModel.videos, viewModel: viewModel) { video in
                    viewModel.startWallpaper(video: video, displays: Array(displayManager.selectedDisplays))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay(alignment: .bottom) {
                GeometryReader { geometry in
                    ScrollView(.horizontal) {
                        DisplayDockView(displays: displayManager.displays,
                                        selectedDisplays: $displayManager.selectedDisplays)
                            .frame(minWidth: geometry.size.width, alignment: .center)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollClipDisabled()
                    .background(Color.clear)
                }
                .frame(height: 70)
                .background(Color.clear)
            }

            if windowState.showingSettings {
                Color.black.opacity(0.32)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { windowState.showingSettings = false }
                    .transition(.opacity)
                    .zIndex(1)

                SettingsView(viewModel: viewModel,
                             showMenuBarIcon: $windowState.showMenuBarIcon,
                             isPresented: $windowState.showingSettings)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.88),
                   value: windowState.showingSettings)
        .onAppear {
            ThumbnailCache.shared.setUpObservers()
            viewModel.loadDisplays()
            viewModel.reloadContent()
        }
        .onDisappear {
            displayManager.tearDown()
            viewModel.tearDown()
        }
    }
}

// MARK: - Video Grid View
struct VideoGridView: View {
    let videos: [VideoItem]
    let viewModel: WallpaperViewModel
    let onVideoSelect: (VideoItem) -> Void

    private let columns = [GridItem(.adaptive(minimum: THUMBNAIL_WIDTH, maximum: THUMBNAIL_WIDTH), spacing: 6)]

    var body: some View {
        ScrollView {
            if videos.isEmpty {
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = false
                    panel.canChooseDirectories = true
                    panel.allowsMultipleSelection = false
                    panel.title = L.selectFolderTitle
                    panel.prompt = L.choose

                    if panel.runModal() == .OK, let url = panel.url {
                        viewModel.folderPath = url.path
                        sharedEngine?.selectFolder(url.path)
                        viewModel.reloadContent()
                    }
                } label: {
                    Text(L.selectFolderTitle)
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(videos) { video in
                        VideoThumbnailButton(video: video) {
                            onVideoSelect(video)
                        }
                        .id(video.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 82)
                .animation(.spring(response: 0.36, dampingFraction: 0.88),
                           value: videos.map(\.id))
            }
        }
    }
}

// MARK: - Video Thumbnail Button
struct VideoThumbnailButton: View {
    let video: VideoItem
    let action: () -> Void
    @ObservedObject private var cache = ThumbnailCache.shared

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                let _ = cache.lastUpdate

                if let thumbnail = video.loadThumbnail() {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(16 / 9, contentMode: .fill)
                        .frame(height: THUMBNAIL_HEIGHT)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: THUMBNAIL_HEIGHT)
                        .overlay {
                            VStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text(L.generating)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                }

                if let quality = video.quality, !quality.isEmpty {
                    QualityBadge(text: quality)
                        .padding(8)
                }
            }
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
        .padding(2)
        .help(video.filename)
    }
}

// MARK: - Quality Badge
struct QualityBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.black.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.black, lineWidth: 1)
            )
    }
}


// MARK: - Display Manager
class DisplayManager: ObservableObject {
    @Published var displays: [DisplayObjc] = []
    @Published var selectedDisplays: Set<UInt32> = []

    init() {
        sharedEngine?.scanDisplays()
        updateDisplays()
        CGDisplayRegisterReconfigurationCallback(
            displayReconfigCallback, Unmanaged.passUnretained(self).toOpaque())
    }

    deinit {
        CGDisplayRemoveReconfigurationCallback(
            displayReconfigCallback, Unmanaged.passUnretained(self).toOpaque())
    }

    func updateDisplays() {
        sharedEngine?.scanDisplays()
        DispatchQueue.main.async { [weak self] in
            self?.displays = sharedEngine?.getDisplays() as? [DisplayObjc] ?? []
        }
    }

    func tearDown() {
        CGDisplayRemoveReconfigurationCallback(
            displayReconfigCallback, Unmanaged.passUnretained(self).toOpaque())
        displays.removeAll()
        selectedDisplays.removeAll()
    }
}

nonisolated(unsafe) private let displayReconfigCallback: CGDisplayReconfigurationCallBack = {
    display, flags, userInfo in
    guard let userInfo = userInfo else { return }
    let manager = Unmanaged<DisplayManager>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        manager.updateDisplays()
        manager.selectedDisplays.removeAll()
    }
}

// MARK: - Display Dock View
struct DisplayDockView: View {
    let displays: [DisplayObjc]
    @Binding var selectedDisplays: Set<UInt32>
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 10) {
            ForEach(displays, id: \.screen) { display in
                DisplayButton(
                    display: display,
                    isSelected: selectedDisplays.contains(display.screen)
                ) {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                        if selectedDisplays.contains(display.screen) {
                            selectedDisplays.remove(display.screen)
                        } else {
                            selectedDisplays.insert(display.screen)
                        }
                    }
                }
                .matchedGeometryEffect(id: display.screen, in: namespace)
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: displays.map { $0.screen })
    }
}

// MARK: - Display Button
struct DisplayButton: View {
    let display: DisplayObjc
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(display.getDisplayName())
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? Color.black : Color.primary)
                Text(display.getResolution())
                    .font(.system(size: 10))
                    .foregroundStyle(isSelected ? Color.black : Color.secondary)
            }
            .frame(width: 184, height: 48)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isSelected
                                ? AppTheme.yellow
                                : Color(nsColor: .controlBackgroundColor).opacity(0.22))
                    }
            }
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? AppTheme.neonYellow : Color(nsColor: .separatorColor)))
            .shadow(color: AppTheme.neonYellow.opacity(isSelected ? 0.48 : 0),
                    radius: isSelected ? 10 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Settings
struct SettingsView: View {
    @ObservedObject var viewModel: WallpaperViewModel
    @Binding var showMenuBarIcon: Bool
    @Binding var isPresented: Bool
    @State private var page = 0
    @State private var folderDraft = ""
    @State private var confirmReset = false
    @State private var languageChanged = false
    @AppStorage(UserDefaultsKeys.appLanguage) private var language = "auto"
    @AppStorage(UserDefaultsKeys.scaleMode) private var scaleMode = 0
    @AppStorage(UserDefaultsKeys.randomOnStartup) private var randomOnStartup = false
    @AppStorage(UserDefaultsKeys.randomOnLid) private var randomOnWake = false
    @AppStorage(UserDefaultsKeys.pauseOnAppFocus) private var pauseOnFocus = false
    @AppStorage(UserDefaultsKeys.vignetteBar) private var vignette = false
    @AppStorage(UserDefaultsKeys.rotation) private var rotation = false
    @AppStorage(UserDefaultsKeys.rtype) private var order = 1
    @AppStorage(UserDefaultsKeys.rdelay) private var delay = 60

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.title3.bold())
                Spacer()
                Button("Done") { isPresented = false }
            }
            .padding(.bottom, 14)
            HStack(spacing: 6) {
                settingsTab("General", page: 0)
                settingsTab("Playback", page: 1)
                settingsTab("Rotation", page: 2)
            }
            .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 12) {
                    switch page {
                    case 1: playback
                    case 2: rotationOptions
                    default: general
                    }
                }
                .padding(1)
                .id(page)
                .transition(.opacity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .animation(.easeInOut(duration: 0.2), value: page)
        }
        .padding(20)
        .frame(width: 554, height: 378)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .onAppear { folderDraft = viewModel.folderPath }
        .onExitCommand { isPresented = false }
        .alert("Reset settings?", isPresented: $confirmReset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                viewModel.engine.stopWallpaperRotation()
                viewModel.resetUserData()
                showMenuBarIcon = true
                isPresented = false
            }
        }
        .alert("Restart LiveWallpaper to change the language.", isPresented: $languageChanged) {
            Button("OK") {}
        }
    }

    private func settingsTab(_ title: LocalizedStringKey, page tabPage: Int) -> some View {
        let isSelected = page == tabPage
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                page = tabPage
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 26)
                .background(Color(nsColor: .controlBackgroundColor),
                            in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isSelected ? AppTheme.neonYellow : Color(nsColor: .separatorColor),
                                  lineWidth: isSelected ? 1 : 0.5))
                .shadow(color: AppTheme.neonYellow.opacity(isSelected ? 0.48 : 0),
                        radius: isSelected ? 7 : 0)
                .animation(.easeInOut(duration: 0.2), value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var general: some View {
        group {
            toggle("Show in menu bar", isOn: $showMenuBarIcon,
                   note: "Open LiveWallpaper again to access this window.")
            Divider()
            row("Wallpaper folder") {
                HStack(spacing: 8) {
                    TextField("Wallpaper folder", text: $folderDraft)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .truncationMode(.middle)
                        .help(viewModel.folderPath)
                        .onSubmit {
                            let path = (folderDraft as NSString).expandingTildeInPath
                            var directory: ObjCBool = false
                            if FileManager.default.fileExists(atPath: path, isDirectory: &directory),
                               directory.boolValue {
                                applyFolder(path)
                            } else {
                                folderDraft = viewModel.folderPath
                                NSSound.beep()
                            }
                        }
                    Button { selectFolder() } label: { Image(systemName: "folder.badge.plus") }
                        .help("Choose folder")
                        .accessibilityLabel("Choose folder")
                    Button {
                        NSWorkspace.shared.open(URL(fileURLWithPath: viewModel.folderPath, isDirectory: true))
                    } label: { Image(systemName: "arrow.up.forward.square") }
                    .help("Show in Finder")
                    .accessibilityLabel("Show in Finder")
                }
            }
            Divider()
            choice("Language", selection: $language) {
                Text("System default").tag("auto")
                Text("Русский").tag("ru")
                Text("English").tag("en")
                Text("简体中文").tag("zh-Hans")
            }
            .onChange(of: language) {
                if language == "auto" {
                    UserDefaults.standard.removeObject(forKey: "AppleLanguages")
                } else {
                    UserDefaults.standard.set([language], forKey: "AppleLanguages")
                }
                languageChanged = true
            }
        }
        HStack {
            if !showMenuBarIcon {
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
                Spacer()
            }
            Button("Clear cache") { viewModel.clearCache() }
            Spacer()
            Button("Reset settings…", role: .destructive) { confirmReset = true }
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder private var playback: some View {
        group {
            choice("Video scaling", selection: $scaleMode) {
                Text("Fill").tag(0)
                Text("Fit").tag(1)
                Text("Stretch").tag(2)
                Text("Center").tag(3)
                Text("Fill height").tag(4)
            }
            .onChange(of: scaleMode) { viewModel.engine.updateScaleMode(scaleMode) }
            Divider()
            slider("Volume", value: $viewModel.volume, range: 0...100, step: 1,
                   label: "\(Int(viewModel.volume))%", apply: viewModel.engine.updateVolume)
            slider("Frame rate", value: $viewModel.playbackFPS,
                   range: viewModel.minFPS...viewModel.maxFPS, step: 1,
                   label: "\(Int(viewModel.playbackFPS.rounded())) FPS", apply: viewModel.engine.updateFPS)
            slider("Speed", value: $viewModel.playbackSpeed, range: 0.25...4, step: 0.05,
                   label: viewModel.playbackSpeed.formatted(.number.precision(.fractionLength(1...2))) + "×",
                   apply: viewModel.engine.updateSpeed)
        }
        group {
            toggle("Pause when another app is active", isOn: $pauseOnFocus)
                .onChange(of: pauseOnFocus) { viewModel.engine.updateAutoPause(pauseOnFocus) }
            Divider()
            toggle("Darken the menu bar", isOn: $vignette,
                   note: "Takes effect when you reapply the wallpaper.")
        }
    }

    @ViewBuilder private var rotationOptions: some View {
        group {
            toggle("Random wallpaper on launch", isOn: $randomOnStartup)
            Divider()
            toggle("Random wallpaper on wake", isOn: $randomOnWake)
        }
        group {
            toggle("Rotate wallpapers", isOn: $rotation)
                .onChange(of: rotation) {
                    if rotation { viewModel.engine.startWallpaperRotation() }
                    else { viewModel.engine.stopWallpaperRotation() }
                }
            Divider()
            row("Interval") {
                let minutes = Binding<Int>(
                    get: { max(1, delay / 60) },
                    set: { delay = min(max($0, 1), 1440) * 60 }
                )
                TextField("Minutes", value: minutes, format: .number.grouping(.never))
                    .labelsHidden().multilineTextAlignment(.trailing).frame(width: 64)
                    .textFieldStyle(.roundedBorder)
                Text("min")
                Stepper("Minutes", value: minutes, in: 1...1440).labelsHidden()
            }
            .onChange(of: delay) {
                viewModel.engine.rotationDelay = Int32(delay)
                if rotation { viewModel.engine.startWallpaperRotation() }
            }
            Divider()
            choice("Order", selection: $order) {
                Text("Sequential").tag(1)
                Text("Random").tag(2)
            }
            .onChange(of: order) {
                viewModel.engine.rotationType = order == 2 ? .random : .sequential
            }
        }
    }

    private func row<Content: View>(_ title: LocalizedStringKey,
                                     note: LocalizedStringKey? = nil,
                                     @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            Spacer(minLength: 4)
            content()
        }
        .frame(minHeight: 24)
    }

    private func toggle(_ title: LocalizedStringKey, isOn: Binding<Bool>,
                        note: LocalizedStringKey? = nil) -> some View {
        row(title, note: note) {
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .fixedSize()
                .tint(AppTheme.yellow)
        }
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .toggleStyle(.switch)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
    }

    private func choice<Value: Hashable, Content: View>(
        _ title: LocalizedStringKey, selection: Binding<Value>, @ViewBuilder options: () -> Content
    ) -> some View {
        row(title) {
            Picker(title, selection: selection, content: options)
                .labelsHidden().pickerStyle(.menu).frame(width: 180, alignment: .trailing)
        }
    }

    private func slider(_ title: LocalizedStringKey, value: Binding<Double>,
                        range: ClosedRange<Double>, step: Double, label: String,
                        apply: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 146, alignment: .leading)
            Slider(value: Binding(get: { value.wrappedValue }, set: {
                let snapped = min(range.upperBound, max(range.lowerBound, ($0 / step).rounded() * step))
                guard snapped != value.wrappedValue else { return }
                value.wrappedValue = snapped
                apply(snapped)
            }), in: range) { Text(title) }
            .labelsHidden()
            .tint(AppTheme.yellow)
            Text(label).monospacedDigit().frame(width: 74, alignment: .trailing)
        }
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.title = L.selectFolderTitle
        panel.prompt = L.choose
        panel.directoryURL = URL(fileURLWithPath: viewModel.folderPath, isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            applyFolder(url.path)
        }
    }

    private func applyFolder(_ path: String) {
        viewModel.engine.selectFolder(path)
        viewModel.folderPath = viewModel.engine.getFolderPath()
        folderDraft = viewModel.folderPath
        viewModel.reloadContent()
    }
}

// MARK: - Video Item
struct VideoItem: Identifiable {
    let id = UUID()
    let filename: String
    let path: String
    let thumbnailPath: String
    var quality: String?

    func loadThumbnail() -> NSImage? {
        return ThumbnailCache.shared.image(for: thumbnailPath)
    }
}

// MARK: - Thumbnail Cache
class ThumbnailCache: ObservableObject {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()
    @Published var lastUpdate = Date()
    private var observersActive = false

    private init() {
        // Start with a small footprint; thumbnails are only needed
        // while the GUI window is open.
        cache.countLimit = 50
        cache.totalCostLimit = 5 * 1024 * 1024  // 5 MB (was 20 MB)
    }

    /// Called when the GUI window opens — re-registers notification
    /// observers so the grid can refresh when thumbnails arrive.
    func setUpObservers() {
        guard !observersActive else { return }
        observersActive = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(thumbnailSaved(_:)),
            name: NSNotification.Name("ThumbnailSaved"),
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(thumbnailsGenerated),
            name: NSNotification.Name("ThumbnailsGenerated"),
            object: nil
        )
    }

    /// Called when the GUI window closes — removes observers so the
    /// singleton no longer receives notifications (and the associated
    /// Combine publisher infrastructure can be released).
    func tearDownObservers() {
        guard observersActive else { return }
        observersActive = false

        NotificationCenter.default.removeObserver(self,
                                                  name: NSNotification.Name("ThumbnailSaved"),
                                                  object: nil)
        NotificationCenter.default.removeObserver(self,
                                                  name: NSNotification.Name("ThumbnailsGenerated"),
                                                  object: nil)
    }

    @objc private func thumbnailSaved(_ notification: Notification) {
        if let path = notification.userInfo?["path"] as? String {
            cache.removeObject(forKey: path as NSString)
        }
        DispatchQueue.main.async {
            self.lastUpdate = Date()
        }
    }

    @objc private func thumbnailsGenerated() {
        cache.removeAllObjects()
        DispatchQueue.main.async {
            self.lastUpdate = Date()
        }
    }

    func image(for path: String) -> NSImage? {
        if let cached = cache.object(forKey: path as NSString) {
            return cached
        }

        guard FileManager.default.fileExists(atPath: path),
            let img = NSImage(contentsOfFile: path)
        else {
            return nil
        }

        cache.setObject(img, forKey: path as NSString, cost: img.approximateByteCost)
        return img
    }

    func clearCache() {
        cache.removeAllObjects()
        lastUpdate = Date()
    }
}
extension NSImage {


    var approximateByteCost: Int {
        guard let rep = representations.max(by: { $0.pixelsWide * $0.pixelsHigh < $1.pixelsWide * $1.pixelsHigh })
        else { return 0 }
        return rep.pixelsWide * rep.pixelsHigh * 4
    }
}
// MARK: - Wallpaper View Model
@MainActor
class WallpaperViewModel: ObservableObject {

    @Published var videos: [VideoItem] = []
    @Published var displays: [DisplayObjc] = []
    @Published var folderPath: String = ""
    @Published var scaleMode: String = "fill"
    @Published var randomOnStartup: Bool = false
    @Published var pauseOnAppFocus: Bool = true
    @Published var volume: Double = 50.0
    @Published var vinttageBar: Bool = true
    @Published var playbackFPS: Double = 30.0
    @Published var videoNativeFPS: Double = 0.0
    @Published var playbackSpeed: Double = 1.0

    private var currentReloadID = UUID()
    private let reloadIDLock = NSLock()
    private let defaults = UserDefaults.standard
    let engine: WallpaperEngine

    init(engine: WallpaperEngine = sharedEngine ?? WallpaperEngine.shared()) {
        self.engine = engine
        loadSettings()
        
        
    }

    
    
    

    func loadSettings() {
        folderPath = engine.getFolderPath()
        scaleMode = defaults.string(forKey: UserDefaultsKeys.scaleMode) ?? "fill"
        randomOnStartup = defaults.bool(forKey: UserDefaultsKeys.randomOnStartup)
        pauseOnAppFocus = defaults.bool(forKey: UserDefaultsKeys.pauseOnAppFocus)
        volume = Double(defaults.float(forKey: UserDefaultsKeys.volumePercentage))
        vinttageBar = defaults.bool(forKey: UserDefaultsKeys.vignetteBar)
        let speed = defaults.double(forKey: UserDefaultsKeys.playbackSpeed)
        playbackSpeed = speed > 0 ? min(max(speed, 0.25), 4) : 1
        // 0 = "native"; resolved into a concrete value once the video's
        // nominal FPS is probed in refreshNativeFPS().
        playbackFPS = defaults.double(forKey: UserDefaultsKeys.playbackFPS)
        if playbackFPS <= 0 { playbackFPS = 30.0 }
        refreshNativeFPS()
    }

    /// Slider bounds mirror the daemon's clamp rule: [0.25x … 2x] of the
    /// current video's nominal FPS, bounded by the absolute range 1…120.
    var minFPS: Double {
        let native = videoNativeFPS > 0 ? videoNativeFPS : 30.0
        return max(1.0, floor(native * 0.25))
    }

    var maxFPS: Double {
        let native = videoNativeFPS > 0 ? videoNativeFPS : 30.0
        return min(120.0, ceil(native * 2.0))
    }

    /// Probe the current wallpaper video's nominal FPS (async, engine-side)
    /// and clamp the slider value into the video-specific range. The engine's
    /// completion already runs on the main queue.
    func refreshNativeFPS() {
        let path = engine.currentVideoPath ?? ""
        guard !path.isEmpty else { return }
        engine.videoNativeFPS(for: URL(fileURLWithPath: path)) { [weak self] fps in
            MainActor.assumeIsolated {
                guard let self = self, fps > 0 else { return }
                self.videoNativeFPS = fps
                let stored = self.defaults.double(forKey: UserDefaultsKeys.playbackFPS)
                let resolved = stored > 0 ? stored : fps
                self.playbackFPS = min(max(resolved, self.minFPS), self.maxFPS)
            }
        }
    }

func reloadContent() {
    engine.checkFolderPath()
    ThumbnailCache.shared.clearCache()

    guard let files = try? FileManager.default.contentsOfDirectory(atPath: folderPath) else {
        return
    }

    let videoFiles = files.filter { f in
        let e = (f as NSString).pathExtension.lowercased()
        return e == "mp4" || e == "mov"
    }

    let reloadID = UUID()
    reloadIDLock.lock()
    currentReloadID = reloadID
    reloadIDLock.unlock()

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        guard let self = self else { return }

        var newVideos: [VideoItem] = []
        let badgeQueue = OperationQueue()
        badgeQueue.maxConcurrentOperationCount = 3

        let group = DispatchGroup()

        for f in videoFiles {
            let full = (self.folderPath as NSString).appendingPathComponent(f)
            let base = (f as NSString).deletingPathExtension
            let thumbPath =
                (self.engine.thumbnailCachePath() as NSString?)?.appendingPathComponent(
                    "\(base).png") ?? ""

            var item = VideoItem(filename: f, path: full, thumbnailPath: thumbPath)
            newVideos.append(item)

            group.enter()
            badgeQueue.addOperation {
                self.engine.videoQualityBadge(for: URL(fileURLWithPath: full)) { badge in
                    item.quality = badge
                    group.leave()
                }
            }
        }

        group.wait()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.reloadIDLock.lock()
            let isValid = reloadID == self.currentReloadID
            self.reloadIDLock.unlock()

            if isValid {
                self.videos = newVideos
                let missingThumbnails = newVideos.filter { $0.loadThumbnail() == nil }
                if !missingThumbnails.isEmpty {
                    NSLog("Found \(missingThumbnails.count) videos without thumbnails, generating...")
                    self.engine.generateThumbnails()
                }
            }
        }
    }
}
   

    func loadDisplays() {
        displays = sharedEngine?.getDisplays() as? [DisplayObjc] ?? []
    }

    func startWallpaper(video: VideoItem, displays: [UInt32]) {
        let arr = displays.map { NSNumber(value: $0) }
        engine.startWallpaper(withPath: video.path, onDisplays: arr)
        refreshNativeFPS()
    }

    func clearCache() {
        engine.clearCache()
        ThumbnailCache.shared.clearCache()
        reloadContent()
    }

    func resetUserData() {
        engine.resetUserData()
        loadSettings()
        reloadContent()
    }

    func optimizeVideos() {
        engine.generateStaticWallpapers(forFolder: folderPath) {}
    }

    /// Call when the GUI window closes.  Clears view-local state so ARC
    /// can reclaim the video list, strings, and any pending closures.
    func tearDown() {
        videos.removeAll()
        displays.removeAll()
        reloadIDLock.lock()
        currentReloadID = UUID()  // invalidate any in-flight reload
        reloadIDLock.unlock()
    }

    private func getDisplayName(for id: CGDirectDisplayID) -> String {
        for s in NSScreen.screens {
            if let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                n.uint32Value == id
            {
                return s.localizedName
            }
        }
        return "Display \(id)"
    }
}

#Preview {
    ContentView(windowState: WallpaperWindowState())
}

#Preview {
    SettingsView(viewModel: WallpaperViewModel(),
                 showMenuBarIcon: .constant(false),
                 isPresented: .constant(true))
}

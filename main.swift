// Endoscope — Mac viewer for YPC-series WiFi endoscopes (Dr.meter / KERUI / Inskam "YPC_xxxxxx").
// The scope is its own WiFi hotspot (password usually 12345678). It runs a Boa web server at
// http://192.168.1.1:36299 and serves one JPEG per request from /snapshot.cgi?user=admin&pwd=
// Build: ./build.sh   (needs Xcode Command Line Tools: xcode-select --install)
import AppKit

let host = ProcessInfo.processInfo.environment["SCOPE_HOST"] ?? "192.168.1.1"
let port = ProcessInfo.processInfo.environment["SCOPE_PORT"] ?? "36299"
let snapshotURL = URL(string: "http://\(host):\(port)/snapshot.cgi?user=admin&pwd=")!
let saveDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Pictures/Endoscope", isDirectory: true)

final class Controller: NSObject, NSWindowDelegate {
    let window: NSWindow
    let imageView = NSImageView()
    let status = NSTextField(labelWithString: "Connecting… join the scope's WiFi (YPC_xxxxxx, password 12345678)")
    let session: URLSession
    var running = true
    var failCount = 0
    var frameCount = 0
    var lastJPEG: Data?
    var rotation: CGFloat = 0
    var mirrored = false
    var targetFPS: Double = 10

    override init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpMaximumConnectionsPerHost = 1
        session = URLSession(configuration: cfg)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 660),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        super.init()
        window.title = "Endoscope"
        window.center()
        window.delegate = self
        window.setFrameAutosaveName("EndoscopeMain")

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.backgroundColor = NSColor.black.cgColor
        imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let snap = NSButton(title: "Snapshot", target: self, action: #selector(snapshot))
        snap.keyEquivalent = " "
        let rot = NSButton(title: "Rotate", target: self, action: #selector(rotate))
        let mir = NSButton(title: "Mirror", target: self, action: #selector(mirror))
        let open = NSButton(title: "Photos Folder", target: self, action: #selector(openFolder))
        let recon = NSButton(title: "Reconnect", target: self, action: #selector(reconnect))
        status.lineBreakMode = .byTruncatingTail
        let bar = NSStackView(views: [snap, rot, mir, open, recon, status])
        bar.spacing = 8
        let stack = NSStackView(views: [imageView, bar])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 10, right: 10)
        imageView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        bar.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 10).isActive = true
        window.contentView = stack
        window.makeKeyAndOrderFront(nil)

        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self, self.running, self.failCount == 0 else { return }
            self.status.stringValue = "Live · \(self.frameCount) fps · \(host):\(port)"
            self.frameCount = 0
        }
        grab()
    }

    /// One request at a time: this firmware wedges if it gets overlapping snapshot requests.
    func grab() {
        guard running else { return }
        let t0 = Date()
        session.dataTask(with: snapshotURL) { [weak self] data, resp, err in
            DispatchQueue.main.async { self?.handle(data: data, resp: resp, err: err, started: t0) }
        }.resume()
    }

    func handle(data: Data?, resp: URLResponse?, err: Error?, started: Date) {
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if let d = data, code == 200, d.count > 4, d[d.startIndex] == 0xFF, d[d.startIndex + 1] == 0xD8,
           let img = NSImage(data: d) {
            failCount = 0
            frameCount += 1
            lastJPEG = d
            imageView.image = transform(img)
            let took = Date().timeIntervalSince(started)
            let delay = max(0.02, 1.0 / targetFPS - took)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.grab() }
            return
        }
        failCount += 1
        if code == 401 {
            status.stringValue = "Camera refused login (401). Wait a while, then press Reconnect."
            running = false
            return
        }
        let why = err?.localizedDescription ?? (code != 0 ? "HTTP \(code)" : "not a picture")
        if failCount >= 8 {
            status.stringValue = "No picture (\(why)). Check you're on the scope's WiFi, power-cycle it, then press Reconnect."
            running = false
            return
        }
        status.stringValue = "Waiting for scope… (\(why))"
        let backoff = min(5.0, 0.4 * pow(2.0, Double(failCount - 1)))
        DispatchQueue.main.asyncAfter(deadline: .now() + backoff) { [weak self] in self?.grab() }
    }

    func transform(_ img: NSImage) -> NSImage {
        if rotation == 0 && !mirrored { return img }
        let sz = img.size
        let swap = Int(rotation) % 180 != 0
        let out = NSImage(size: swap ? NSSize(width: sz.height, height: sz.width) : sz)
        out.lockFocus()
        let t = NSAffineTransform()
        t.translateX(by: out.size.width / 2, yBy: out.size.height / 2)
        t.rotate(byDegrees: rotation)
        if mirrored { t.scaleX(by: -1, yBy: 1) }
        t.translateX(by: -sz.width / 2, yBy: -sz.height / 2)
        t.concat()
        img.draw(at: .zero, from: .zero, operation: .copy, fraction: 1)
        out.unlockFocus()
        return out
    }

    @objc func snapshot() {
        guard let jpg = snapshotJPEG() else { NSSound.beep(); return }
        try? FileManager.default.createDirectory(at: saveDir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = saveDir.appendingPathComponent("endoscope_\(f.string(from: Date())).jpg")
        do { try jpg.write(to: url); status.stringValue = "Saved \(url.lastPathComponent)" }
        catch { status.stringValue = "Couldn't save: \(error.localizedDescription)" }
    }
    /// The camera's own JPEG when unrotated; otherwise re-rendered at the camera's pixel size (not Retina-scaled).
    func snapshotJPEG() -> Data? {
        guard let src = lastJPEG else { return nil }
        if rotation == 0 && !mirrored { return src }
        guard let cg = NSBitmapImageRep(data: src)?.cgImage else { return nil }
        let w = cg.width, h = cg.height
        let swap = Int(rotation) % 180 != 0
        let ow = swap ? h : w, oh = swap ? w : h
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: ow, pixelsHigh: oh, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return nil }
        ctx.translateBy(x: CGFloat(ow) / 2, y: CGFloat(oh) / 2)
        ctx.rotate(by: rotation * .pi / 180)
        if mirrored { ctx.scaleBy(x: -1, y: 1) }
        ctx.draw(cg, in: CGRect(x: -CGFloat(w) / 2, y: -CGFloat(h) / 2, width: CGFloat(w), height: CGFloat(h)))
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.95])
    }
    @objc func rotate() { rotation = (rotation + 90).truncatingRemainder(dividingBy: 360) }
    @objc func mirror() { mirrored.toggle() }
    @objc func openFolder() {
        try? FileManager.default.createDirectory(at: saveDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(saveDir)
    }
    @objc func reconnect() {
        failCount = 0
        if !running { running = true; status.stringValue = "Connecting…"; grab() }
    }
    func windowWillClose(_ n: Notification) { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let controller = Controller()
app.activate(ignoringOtherApps: true)
app.run()

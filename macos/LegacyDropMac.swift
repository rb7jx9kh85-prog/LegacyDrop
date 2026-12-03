import AppKit
import CryptoKit
import Darwin
import Foundation
import Security

final class FileDropView: NSView {
    var onFiles: (([URL]) -> Void)?
    private let title = NSTextField(labelWithString: "Déposer des fichiers ici")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 9
        title.alignment = .center
        title.textColor = .secondaryLabelColor
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)
        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: centerXAnchor),
            title.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return false }
        onFiles?(urls)
        return true
    }
}

final class LegacyDropMac: NSObject, NSApplicationDelegate, NetServiceBrowserDelegate, NetServiceDelegate, URLSessionDelegate, URLSessionTaskDelegate, URLSessionDownloadDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private var window: NSWindow!
    private let browser = NetServiceBrowser()
    private var services: [NetService] = []
    private var devices: [(name: String, address: String)] = []
    private var files: [(name: String, size: Int64)] = []
    private var pendingUploads: [URL] = []
    private var activeTask: URLSessionTask?
    private var session: URLSession!
    private var expectedFingerprint = ""
    private var fingerprintMismatch = false
    private var transferStarted = Date()
    private let devicePopup = NSPopUpButton()
    private let hostField = NSTextField()
    private let codeField = NSSecureTextField()
    private let fingerprintField = NSTextField()
    private let statusField = NSTextField(labelWithString: "Prêt")
    private let progress = NSProgressIndicator()
    private let table = NSTableView()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 610), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "LegacyDrop"
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        buildUI()

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 150
        config.timeoutIntervalForResource = 3600
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        browser.delegate = self
        browser.searchForServices(ofType: "_legacydrop._tcp.", inDomain: "local.")
    }

    func applicationWillTerminate(_ notification: Notification) {
        browser.stop()
        session?.invalidateAndCancel()
    }

    private func label(_ text: String, frame: NSRect) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.frame = frame
        return field
    }

    private func button(_ title: String, frame: NSRect, action: Selector) {
        let button = NSButton(title: title, target: self, action: action)
        button.frame = frame
        window.contentView?.addSubview(button)
    }

    private func buildUI() {
        guard let view = window.contentView else { return }
        view.addSubview(label("Appareil détecté", frame: NSRect(x: 24, y: 555, width: 130, height: 20)))
        devicePopup.frame = NSRect(x: 160, y: 550, width: 270, height: 28)
        devicePopup.addItem(withTitle: "Adresse manuelle")
        devicePopup.target = self
        devicePopup.action = #selector(selectDevice)
        view.addSubview(devicePopup)
        button("Actualiser", frame: NSRect(x: 440, y: 549, width: 115, height: 30), action: #selector(refreshDiscovery))

        view.addSubview(label("Adresse IP", frame: NSRect(x: 24, y: 510, width: 130, height: 20)))
        hostField.frame = NSRect(x: 160, y: 504, width: 395, height: 27)
        hostField.placeholderString = "192.168.1.x"
        view.addSubview(hostField)
        view.addSubview(label("Code temporaire", frame: NSRect(x: 24, y: 470, width: 130, height: 20)))
        codeField.frame = NSRect(x: 160, y: 464, width: 395, height: 27)
        codeField.placeholderString = "6 chiffres affichés sur l’iPhone"
        view.addSubview(codeField)
        view.addSubview(label("Empreinte SHA-256", frame: NSRect(x: 24, y: 430, width: 135, height: 20)))
        fingerprintField.frame = NSRect(x: 160, y: 424, width: 395, height: 27)
        fingerprintField.placeholderString = "Recopier l’empreinte affichée sur l’iPhone"
        view.addSubview(fingerprintField)
        button("Envoyer des fichiers…", frame: NSRect(x: 20, y: 372, width: 185, height: 32), action: #selector(selectFiles))
        button("Lister les fichiers", frame: NSRect(x: 210, y: 372, width: 170, height: 32), action: #selector(fetchFiles))
        button("Annuler", frame: NSRect(x: 385, y: 372, width: 170, height: 32), action: #selector(cancelTransfer))

        let drop = FileDropView(frame: NSRect(x: 24, y: 294, width: 531, height: 68))
        drop.autoresizingMask = [.width]
        drop.onFiles = { [weak self] in self?.beginUploads($0) }
        view.addSubview(drop)
        view.addSubview(label("Fichiers sur l’iPhone — double clic pour télécharger", frame: NSRect(x: 24, y: 267, width: 531, height: 21)))
        let scroll = NSScrollView(frame: NSRect(x: 24, y: 75, width: 531, height: 188))
        scroll.hasVerticalScroller = true
        let name = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        name.title = "Nom"
        name.width = 380
        table.addTableColumn(name)
        let size = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("size"))
        size.title = "Taille"
        size.width = 125
        table.addTableColumn(size)
        table.headerView = NSTableHeaderView()
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(downloadSelected)
        scroll.documentView = table
        view.addSubview(scroll)
        progress.frame = NSRect(x: 24, y: 47, width: 531, height: 14)
        progress.minValue = 0
        progress.maxValue = 100
        progress.isIndeterminate = false
        view.addSubview(progress)
        statusField.frame = NSRect(x: 24, y: 18, width: 531, height: 22)
        statusField.lineBreakMode = .byTruncatingMiddle
        view.addSubview(statusField)
    }

    private func status(_ message: String) { DispatchQueue.main.async { self.statusField.stringValue = message } }
    private func normalizedFingerprint(_ value: String) -> String { value.uppercased().filter { $0.isHexDigit } }

    private func makeRequest(_ path: String, method: String = "GET") -> URLRequest? {
        let host = hostField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = codeField.stringValue
        let fingerprint = normalizedFingerprint(fingerprintField.stringValue)
        guard !host.isEmpty, code.utf8.count == 6, code.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }), fingerprint.count == 64 else {
            status("Renseignez l’adresse IP, le code à 6 chiffres et l’empreinte SHA-256 complète.")
            return nil
        }
        guard let url = URL(string: "https://\(host):48320\(path)") else { status("Adresse invalide"); return nil }
        expectedFingerprint = fingerprint
        fingerprintMismatch = false
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(code, forHTTPHeaderField: "X-Pair-Code")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        return request
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let certificate = SecTrustGetCertificateAtIndex(trust, 0) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let digest = SHA256.hash(data: SecCertificateCopyData(certificate) as Data).map { String(format: "%02X", $0) }.joined()
        if digest == expectedFingerprint { completionHandler(.useCredential, URLCredential(trust: trust)) }
        else {
            fingerprintMismatch = true
            status("Empreinte TLS différente : connexion refusée")
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        DispatchQueue.main.async {
            self.progress.doubleValue = 100 * Double(totalBytesSent) / Double(totalBytesExpectedToSend)
            let speed = Double(totalBytesSent) / max(Date().timeIntervalSince(self.transferStarted), 0.001) / 1024
            self.statusField.stringValue = String(format: "Envoi : %.0f %% · %.0f Ko/s", self.progress.doubleValue, speed)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let percent = 100 * Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        let speed = Double(totalBytesWritten) / max(Date().timeIntervalSince(transferStarted), 0.001) / 1024
        progress.doubleValue = percent
        statusField.stringValue = String(format: "Réception : %.0f %% · %.0f Ko/s", percent, speed)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    @objc private func selectDevice() {
        let index = devicePopup.indexOfSelectedItem - 1
        if index >= 0 && index < devices.count { hostField.stringValue = devices[index].address }
    }

    @objc private func refreshDiscovery() {
        browser.stop()
        services.removeAll()
        devices.removeAll()
        devicePopup.removeAllItems()
        devicePopup.addItem(withTitle: "Adresse manuelle")
        browser.searchForServices(ofType: "_legacydrop._tcp.", inDomain: "local.")
        status("Recherche des appareils…")
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        services.append(service)
        service.delegate = self
        status("Découvert : \(service.name), résolution de l’adresse…")
        service.resolve(withTimeout: 5)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) {
        status("Recherche Bonjour impossible : \(errorDict)")
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        services.removeAll { $0 === service }
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        let host = (sender.addresses ?? []).compactMap { data -> String? in
            guard data.count >= MemoryLayout<sockaddr_in>.size else { return nil }
            var address = sockaddr_in()
            _ = withUnsafeMutableBytes(of: &address) { data.copyBytes(to: $0) }
            guard address.sin_family == sa_family_t(AF_INET) else { return nil }
            var ip = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            var raw = address.sin_addr
            guard inet_ntop(AF_INET, &raw, &ip, socklen_t(INET_ADDRSTRLEN)) != nil else { return nil }
            return String(cString: ip)
        }.first ?? sender.hostName?.trimmingCharacters(in: CharacterSet(charactersIn: ".")) ?? ""
        guard !host.isEmpty, !devices.contains(where: { $0.name == sender.name }) else { return }
        devices.append((sender.name, host))
        devicePopup.addItem(withTitle: sender.name)
        if devices.count == 1 { devicePopup.selectItem(at: 1); hostField.stringValue = host }
        status("Appareil détecté : \(sender.name)")
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String : NSNumber]) {
        status("Adresse Bonjour introuvable : \(errorDict)")
    }

    @objc private func selectFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { beginUploads(panel.urls) }
    }

    private func beginUploads(_ urls: [URL]) {
        guard activeTask == nil else { status("Attendez la fin du transfert en cours."); return }
        pendingUploads.append(contentsOf: urls.filter { $0.isFileURL })
        sendNext()
    }

    private func sendNext() {
        guard !pendingUploads.isEmpty else { activeTask = nil; progress.doubleValue = 0; return }
        let file = pendingUploads.removeFirst()
        guard var request = makeRequest("/api/upload", method: "POST") else { pendingUploads.removeAll(); return }
        let name = file.lastPathComponent.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? file.lastPathComponent
        request.setValue(name, forHTTPHeaderField: "X-File-Name")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("100-continue", forHTTPHeaderField: "Expect")
        transferStarted = Date()
        status("En attente de l’autorisation sur l’iPhone : \(file.lastPathComponent)")
        activeTask = session.uploadTask(with: request, fromFile: file) { data, response, error in
            DispatchQueue.main.async {
                if self.fingerprintMismatch { self.status("Empreinte TLS différente : connexion refusée") }
                else if let error = error { self.status("Échec : \(error.localizedDescription)") }
                else if (response as? HTTPURLResponse)?.statusCode == 201 { self.status("Envoyé : \(file.lastPathComponent)") }
                else { self.status("Refus ou erreur HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)") }
                self.activeTask = nil
                self.sendNext()
            }
        }
        activeTask?.resume()
    }

    @objc private func cancelTransfer() {
        pendingUploads.removeAll()
        activeTask?.cancel()
        activeTask = nil
        progress.doubleValue = 0
        status("Transfert annulé")
    }

    @objc private func fetchFiles() {
        guard activeTask == nil else { status("Attendez la fin du transfert en cours."); return }
        guard let request = makeRequest("/api/files") else { return }
        status("Lecture des fichiers…")
        activeTask = session.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                defer { self.activeTask = nil }
                guard error == nil, let data = data, (response as? HTTPURLResponse)?.statusCode == 200,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                    if let error = error { NSLog("LegacyDrop Mac request failed: %@", String(describing: error as NSError)) }
                    if self.fingerprintMismatch { self.status("Empreinte TLS différente : connexion refusée") }
                    else if let code = (response as? HTTPURLResponse)?.statusCode { self.status("Lecture refusée : HTTP \(code)") }
                    else if let error = error as NSError? { self.status("Connexion impossible (\(error.domain) \(error.code)) : \(error.localizedDescription)") }
                    else { self.status("Connexion interrompue") }
                    return
                }
                self.files = json.compactMap { row in
                    guard let name = row["name"] as? String, let size = row["size"] as? NSNumber else { return nil }
                    return (name, size.int64Value)
                }
                self.table.reloadData()
                self.status("\(self.files.count) fichier(s) sur l’iPhone")
            }
        }
        activeTask?.resume()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { files.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let text = NSTextField(labelWithString: tableColumn?.identifier.rawValue == "size" ? ByteCountFormatter.string(fromByteCount: files[row].size, countStyle: .file) : files[row].name)
        text.lineBreakMode = .byTruncatingMiddle
        return text
    }

    @objc private func downloadSelected() {
        guard activeTask == nil else { status("Attendez la fin du transfert en cours."); return }
        let row = table.selectedRow
        guard row >= 0 && row < files.count else { return }
        let file = files[row]
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.name
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let query = file.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? file.name
        guard let request = makeRequest("/api/download?name=\(query)") else { return }
        transferStarted = Date()
        status("Téléchargement de \(file.name)…")
        activeTask = session.downloadTask(with: request) { temporary, response, error in
            var saved: Result<Void, Error>?
            if error == nil, let temporary = temporary, (response as? HTTPURLResponse)?.statusCode == 200 {
                saved = Result {
                    if FileManager.default.fileExists(atPath: destination.path) {
                        _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
                    } else {
                        try FileManager.default.moveItem(at: temporary, to: destination)
                    }
                }
            }
            DispatchQueue.main.async {
                defer { self.activeTask = nil }
                guard let saved = saved else {
                    self.status(self.fingerprintMismatch ? "Empreinte TLS différente : connexion refusée" : "Téléchargement impossible")
                    return
                }
                switch saved {
                case .success:
                    self.status("Téléchargé : \(destination.lastPathComponent)")
                case .failure(let moveError):
                    self.status("Enregistrement impossible : \(moveError.localizedDescription)")
                }
            }
        }
        activeTask?.resume()
    }
}

let app = NSApplication.shared
let delegate = LegacyDropMac()
app.delegate = delegate
withExtendedLifetime(delegate) { app.run() }

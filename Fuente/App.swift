// x-mac, by Punto Papaya
// ⌘X y ⌘V para mover archivos en Finder. No guarda ni envía nada de lo que se escribe.
// Solo se conecta a GitHub, para ver si hay una versión nueva.

import SwiftUI
import AppKit
import ServiceManagement

final class Estado: ObservableObject {
    static let shared = Estado()
    private let d = UserDefaults.standard
    @Published var activo = false { didSet { Barra.shared.pintar() } }
    @Published var enBarra: Bool { didSet { d.set(enBarra, forKey: "enBarra"); Barra.shared.pintar() } }
    @Published var alInicio: Bool
    @Published var problema = ""

    private init() {
        enBarra = d.object(forKey: "enBarra") as? Bool ?? true
        alInicio = d.object(forKey: "alInicio") as? Bool ?? true
    }

    func ponerAlInicio(_ si: Bool) {
        do {
            if si { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            alInicio = si
            d.set(si, forKey: "alInicio")
            problema = ""
        } catch { problema = "No se pudo cambiar el inicio automático: " + error.localizedDescription }
        if si, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    /// Al partir: si debe abrirse sola y macOS no la tiene anotada, se anota. Respeta lo apagado en Ajustes del Sistema.
    func revisarInicio() {
        let s = SMAppService.mainApp.status
        if alInicio, s != .enabled, s != .requiresApproval { try? SMAppService.mainApp.register() }
    }
}

final class Cortador {
    static let shared = Cortador()
    private let teclaX: Int64 = 7, teclaC: Int64 = 8, teclaV: Int64 = 9
    private var tap: CFMachPort?
    private var fuente: CFRunLoopSource?

    // Estado del corte
    private var antes = 0                 // changeCount justo antes de ⌘X
    private var momento = Date.distantPast
    private var cortado: Int?             // changeCount del portapapeles con los archivos cortados
    private var xAbajo = false, vAbajo = false

    func encender() -> Bool {
        if tap != nil { return true }
        let tipos = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        guard let t = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: tipos,
            callback: { _, tipo, evento, _ in Cortador.shared.recibir(tipo, evento) }, userInfo: nil)
        else { return false }
        tap = t
        fuente = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), fuente, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        Estado.shared.activo = true
        return true
    }

    func apagar() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let f = fuente { CFRunLoopRemoveSource(CFRunLoopGetMain(), f, .commonModes) }
        tap = nil; fuente = nil; cortado = nil; xAbajo = false; vAbajo = false
        Estado.shared.activo = false
    }

    private func recibir(_ tipo: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        let pasar = Unmanaged.passUnretained(e)
        if tipo == .tapDisabledByTimeout || tipo == .tapDisabledByUserInput {
            // Si quitaron el permiso hay que soltar el teclado, no insistir.
            if AXIsProcessTrusted(), let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            else { DispatchQueue.main.async { self.apagar(); Delegado.shared.esperarPermiso() } }
            return pasar
        }
        let tecla = e.getIntegerValueField(.keyboardEventKeycode)
        guard tecla == teclaX || tecla == teclaV else { return pasar }

        if tipo == .keyUp {
            if tecla == teclaX, xAbajo { xAbajo = false; e.setIntegerValueField(.keyboardEventKeycode, value: teclaC) }
            if tecla == teclaV, vAbajo { vAbajo = false; e.flags.insert(.maskAlternate) }
            return pasar
        }

        let repetida = e.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if repetida, (tecla == teclaX && xAbajo) || (tecla == teclaV && vAbajo) { return nil }

        let mods = e.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard mods == .maskCommand,
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return pasar }

        if tecla == teclaX {
            guard !escribiendo() else { return pasar }
            // Finder no corta archivos: se copian y se recuerda que eran para mover.
            antes = NSPasteboard.general.changeCount
            momento = Date()
            cortado = nil
            xAbajo = true
            e.setIntegerValueField(.keyboardEventKeycode, value: teclaC)
            for s in [0.1, 0.3, 0.8, 2.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + s) { self.anotar() }
            }
            return pasar
        }

        anotar()
        guard let c = cortado, c == NSPasteboard.general.changeCount, !escribiendo() else { return pasar }
        cortado = nil
        vAbajo = true
        e.flags.insert(.maskAlternate)    // ⌥⌘V es "Mover aquí" en Finder
        return pasar
    }

    /// Confirma que después de ⌘X llegaron archivos al portapapeles.
    private func anotar() {
        let p = NSPasteboard.general
        guard cortado == nil, p.changeCount != antes, Date().timeIntervalSince(momento) < 2.5 else { return }
        momento = .distantPast
        if p.types?.contains(.fileURL) == true { cortado = p.changeCount }
    }

    /// Al renombrar o buscar, ⌘X y ⌘V tienen que seguir trabajando con el texto.
    private func escribiendo() -> Bool {
        var foco: CFTypeRef?
        let sistema = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sistema, 0.25)
        var r = AXUIElementCopyAttributeValue(sistema, "AXFocusedUIElement" as CFString, &foco)
        if r != .success, let f = NSWorkspace.shared.frontmostApplication {
            let app = AXUIElementCreateApplication(f.processIdentifier)
            AXUIElementSetMessagingTimeout(app, 0.25)
            r = AXUIElementCopyAttributeValue(app, "AXFocusedUIElement" as CFString, &foco)
        }
        if r == .cannotComplete { return true }   // ante la duda, no tocar nada
        guard r == .success, let x = foco, CFGetTypeID(x) == AXUIElementGetTypeID() else { return false }
        let elemento = x as! AXUIElement
        AXUIElementSetMessagingTimeout(elemento, 0.25)
        var rol: CFTypeRef?
        guard AXUIElementCopyAttributeValue(elemento, "AXRole" as CFString, &rol) == .success,
              let s = rol as? String else { return false }
        return ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(s)
    }
}

// MARK: - Barra de menú

/// El punto papaya con una cruz calada.
func isotipo(_ lado: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: lado, height: lado), flipped: false) { r in
        let circulo = r.insetBy(dx: lado * 0.08, dy: lado * 0.08)
        let forma = NSBezierPath(ovalIn: circulo)
        NSGradient(starting: NSColor(srgbRed: 1.0, green: 0.56, blue: 0.36, alpha: 1),
                   ending: NSColor(srgbRed: 0.97, green: 0.45, blue: 0.27, alpha: 1))?.draw(in: forma, angle: -45)
        let m = lado * 0.34
        let cruz = NSBezierPath()
        cruz.move(to: NSPoint(x: m, y: m)); cruz.line(to: NSPoint(x: lado - m, y: lado - m))
        cruz.move(to: NSPoint(x: m, y: lado - m)); cruz.line(to: NSPoint(x: lado - m, y: m))
        cruz.lineWidth = lado * 0.11
        cruz.lineCapStyle = .round
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        NSColor.black.setStroke()
        cruz.stroke()
        return true
    }
    img.accessibilityDescription = "x-mac"
    return img
}

final class Barra: NSObject, NSMenuDelegate {
    static let shared = Barra()
    private var item: NSStatusItem?
    private var lista = false

    func partir() { lista = true; pintar() }

    func pintar() {
        guard lista else { return }
        if !Estado.shared.enBarra {
            if let i = item { NSStatusBar.system.removeStatusItem(i) }
            item = nil
            return
        }
        if item == nil {
            let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            i.button?.image = isotipo(18)
            let m = NSMenu()
            m.delegate = self
            i.menu = m
            item = i
        }
        item?.button?.appearsDisabled = !Estado.shared.activo
        item?.button?.toolTip = Estado.shared.activo ? "x-mac" : "x-mac: falta el permiso de Accesibilidad"
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        if Estado.shared.activo {
            let t = m.addItem(withTitle: "x-mac está funcionando", action: nil, keyEquivalent: "")
            t.isEnabled = false
        } else { poner(m, "Dar permiso…", #selector(permiso)) }
        m.addItem(.separator())
        if let r = Actualizador.shared.nueva { poner(m, "Actualizar a \(r.tag_name)", #selector(actualizar)) }
        else { poner(m, "Buscar actualizaciones…", #selector(buscar)) }
        poner(m, "Opciones…", #selector(opciones))
        poner(m, "Colaborar", #selector(colaborar)).image =
            NSImage(systemSymbolName: "heart.fill", accessibilityDescription: nil)
        m.addItem(.separator())
        poner(m, "Salir de x-mac", #selector(salir))
    }

    @discardableResult
    private func poner(_ m: NSMenu, _ t: String, _ s: Selector) -> NSMenuItem {
        let i = m.addItem(withTitle: t, action: s, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func permiso() { Delegado.shared.pedirPermiso(abrirAjustes: true) }
    @objc private func buscar() { Ventana.shared.mostrar(); Actualizador.shared.buscar(manual: true) }
    @objc private func actualizar() { Ventana.shared.mostrar(); Actualizador.shared.instalar() }
    @objc private func opciones() { Ventana.shared.mostrar() }
    @objc private func colaborar() { NSWorkspace.shared.open(urlColaborar) }
    @objc private func salir() { NSApp.terminate(nil) }
}

// MARK: - Ventana

struct Panel: View {
    @ObservedObject var e = Estado.shared
    @ObservedObject var act = Actualizador.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let r = act.nueva {
                Text("Hay una versión nueva de x-mac (\(r.tag_name)).").font(.headline)
            }
            HStack(spacing: 10) {
                Image(nsImage: isotipo(26))
                Logotipo(alto: 20)
            }
            if e.activo {
                Text("En Finder, ⌘X corta los archivos y ⌘V los mueve.")
            } else {
                HStack {
                    Text("Falta el permiso de Accesibilidad para detectar el atajo.")
                    Spacer()
                    Button("Dar permiso") { Delegado.shared.pedirPermiso(abrirAjustes: true) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Abrir al iniciar sesión", isOn: Binding(get: { e.alInicio }, set: { e.ponerAlInicio($0) }))
                Toggle("Mostrar en la barra de menú", isOn: $e.enBarra)
                if !e.enBarra {
                    Text("Para volver a esta ventana, abre x-mac desde Aplicaciones.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if !e.problema.isEmpty { Text(e.problema).font(.callout).foregroundStyle(.red) }
            }
            Divider()
            SeccionActualizar(nota: "x-mac revisa una vez al día si hay una versión nueva. Después de actualizar, macOS te pedirá de nuevo el permiso de Accesibilidad.")
            Divider()
            HStack {
                BotonColaborar().controlSize(.large)
                Spacer()
                Button("Salir de x-mac") { NSApp.terminate(nil) }
            }
            Text("x-mac by Punto Papaya")
                .font(.system(size: 9)).foregroundStyle(Color.primary.opacity(0.18))
                .frame(maxWidth: .infinity)
        }
        .padding(24)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .tint(.papaya)
    }
}

final class Ventana {
    static let shared = Ventana()
    private var ventana: NSWindow?

    func mostrar() {
        if ventana == nil {
            let v = NSWindow(contentViewController: NSHostingController(rootView: Panel()))
            v.title = "x-mac"
            v.styleMask = [.titled, .closable]
            v.isReleasedWhenClosed = false
            v.center()
            ventana = v
        }
        NSApp.activate(ignoringOtherApps: true)
        ventana?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - App

final class Delegado: NSObject, NSApplicationDelegate {
    static let shared = Delegado()
    private var relojPermiso: Timer?
    private var relojVersion: Timer?
    private var avisarListo = false

    func applicationDidFinishLaunching(_ n: Notification) {
        // Desde el .dmg no serviría: el inicio automático quedaría apuntando a un disco que se expulsa.
        let ruta = Bundle.main.bundlePath
        if !ruta.hasPrefix("/Applications/") && !ruta.hasPrefix(NSHomeDirectory() + "/Applications/") {
            _ = preguntar("Primero instala x-mac", "Arrástrala a la carpeta Aplicaciones y ábrela desde ahí.", ["Listo"])
            NSApp.terminate(nil)
            return
        }
        Barra.shared.partir()
        Estado.shared.revisarInicio()
        Actualizador.shared.alHallar = { Ventana.shared.mostrar() }
        Actualizador.shared.partir()
        let t = Timer(timeInterval: 86400, target: self, selector: #selector(revisarVersion), userInfo: nil, repeats: true)
        t.tolerance = 3600
        RunLoop.main.add(t, forMode: .common)
        relojVersion = t

        if AXIsProcessTrusted(), Cortador.shared.encender() { return }
        let d = UserDefaults.standard
        let conocida = d.bool(forKey: "bienvenida")
        limpiarPermisoViejo()
        let seguir = conocida
            ? preguntar("x-mac necesita su permiso de nuevo",
                        "macOS lo pide otra vez después de instalar una versión nueva. Actívala en Accesibilidad.",
                        ["Dar permiso", "Ahora no"])
            : preguntar("Corta y mueve archivos con ⌘X y ⌘V",
                        "x-mac funciona en Finder y se abre sola al iniciar sesión.\n\nNecesita el permiso de Accesibilidad para detectar el atajo. No guarda lo que escribes, y solo se conecta a internet para buscar versiones nuevas en GitHub.",
                        ["Dar permiso", "Ahora no"])
        if seguir {
            d.set(true, forKey: "bienvenida")
            avisarListo = true
            pedirPermiso(abrirAjustes: false)
        }
        esperarPermiso()
    }

    private func preguntar(_ titulo: String, _ texto: String, _ botones: [String]) -> Bool {
        let a = NSAlert()
        a.messageText = titulo
        a.informativeText = texto
        for b in botones { a.addButton(withTitle: b) }
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn
    }

    /// El permiso queda atado a cada compilación. Si cambió la app, el anterior aparece activado pero no sirve:
    /// se borra, una vez por versión instalada, para poder darlo de nuevo.
    private func limpiarPermisoViejo() {
        guard let exe = Bundle.main.executablePath,
              let f = (try? FileManager.default.attributesOfItem(atPath: exe))?[.modificationDate] as? Date else { return }
        let marca = "\(appVersion)-\(Int(f.timeIntervalSince1970))"
        let d = UserDefaults.standard
        guard d.string(forKey: "permisoLimpio") != marca else { return }
        d.set(marca, forKey: "permisoLimpio")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        p.arguments = ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "com.puntopapaya.x-mac"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil { p.waitUntilExit() }
    }

    func pedirPermiso(abrirAjustes: Bool) {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if abrirAjustes, let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(u)
        }
    }

    func esperarPermiso() {
        relojPermiso?.invalidate()
        let t = Timer(timeInterval: 2, target: self, selector: #selector(probarPermiso), userInfo: nil, repeats: true)
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        relojPermiso = t
    }

    @objc private func probarPermiso() {
        guard AXIsProcessTrusted(), Cortador.shared.encender() else { return }
        relojPermiso?.invalidate()
        relojPermiso = nil
        if avisarListo { avisarListo = false; Ventana.shared.mostrar() }
    }

    @objc private func revisarVersion() { Actualizador.shared.buscar(manual: false) }

    /// Abrir la app cuando ya está andando muestra sus opciones.
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        Ventana.shared.mostrar()
        return false
    }
}

@main
struct Inicio {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.delegate = Delegado.shared
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

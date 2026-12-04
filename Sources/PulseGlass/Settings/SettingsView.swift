import SwiftUI
import ServiceManagement
import PulseCore

struct SettingsView: View {
    @Environment(Preferences.self) private var prefs
    @Environment(AppActions.self) private var actions

    var body: some View {
        TabView {
            Tab("Menu bar", systemImage: "menubar.rectangle") { MenuBarSettings() }
            Tab("Coleta", systemImage: "timer") { IntervalSettings() }
            Tab("Geral", systemImage: "gearshape") { GeneralSettings() }
        }
        .frame(width: 480, height: 400)
    }
}

struct MenuBarSettings: View {
    @Environment(Preferences.self) private var prefs
    var body: some View {
        Form {
            Section(footer: Text("O item fica laranja/vermelho quando temperatura ou pressão de memória passam do limite, mesmo que não estejam na barra.")) {
                Picker("Primeira métrica", selection: Binding(
                    get: { prefs.menuBarMetrics.first ?? .cpu },
                    set: { first in prefs.menuBarMetrics = [first] + prefs.menuBarMetrics.dropFirst().filter { $0 != first } })) {
                    ForEach(Metric.allCases) { Text($0.title).tag($0) }
                }
                Picker("Segunda métrica", selection: Binding<Metric?>(
                    get: { prefs.menuBarMetrics.dropFirst().first },
                    set: { second in
                        let first = prefs.menuBarMetrics.first ?? .cpu
                        prefs.menuBarMetrics = [first] + (second.map { $0 == first ? [] : [$0] } ?? [])
                    })) {
                    Text("Nenhuma").tag(Metric?.none)
                    ForEach(Metric.allCases) { Text($0.title).tag(Metric?.some($0)) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct IntervalSettings: View {
    @Environment(Preferences.self) private var prefs
    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section(footer: Text("Com um painel aberto tudo atualiza a cada 1 s (bateria a cada 10 s).")) {
                ForEach(Metric.allCases) { m in
                    Stepper(value: Binding(get: { prefs.intervals.interval(for: m, fast: false) },
                                           set: { prefs.intervals.seconds[m] = $0 }),
                            in: 1...120) {
                        HStack { Text(m.title); Spacer(); Text("\(prefs.intervals.interval(for: m, fast: false)) s").monospacedDigit() }
                    }
                }
            }
            Button("Restaurar padrões") { prefs.intervals = .default }
        }
        .formStyle(.grouped)
    }
}

struct GeneralSettings: View {
    @Environment(Preferences.self) private var prefs
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var error: String?
    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Toggle("Abrir ao iniciar sessão", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); error = nil }
                    catch { self.error = error.localizedDescription; launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            Picker("Temperatura", selection: $prefs.temperatureUnit) {
                Text("Celsius").tag(TemperatureUnit.celsius)
                Text("Fahrenheit").tag(TemperatureUnit.fahrenheit)
            }
        }
        .formStyle(.grouped)
    }
}

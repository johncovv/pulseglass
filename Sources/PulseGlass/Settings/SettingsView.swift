import SwiftUI
import ServiceManagement
import PulseCore

/// Ajustes dentro da janela do PulseGlass, no estilo dos Ajustes do Sistema: prévia da barra, itens e opções gerais.
struct SettingsView: View {
    @Environment(Preferences.self) private var prefs
    @Environment(MetricsStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Ajustes", text: "O que aparece na barra de menus e como o PulseGlass se comporta.")
                .padding(.horizontal, 28)
            form.frame(maxWidth: 640, alignment: .leading).padding(.horizontal, 8)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var form: some View {
        Form {
            Section {
                BarPreview()
            }
            MenuBarItemsSection()
            GeneralSection()
            Section {
                LabeledContent("Versão", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}

/// Como a barra vai ficar, com os valores atuais.
struct BarPreview: View {
    var body: some View {
        VStack(spacing: 10) {
            BarLabel { _ in }
                .padding(.vertical, 5)
                .padding(.horizontal, 6)
                .background(.quaternary, in: Capsule())
            Text("Prévia da menu bar").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

/// Todos os itens com um interruptor; os ativos ficam no topo, na ordem da barra, e podem ser arrastados.
struct MenuBarItemsSection: View {
    @Environment(Preferences.self) private var prefs
    @Environment(MetricsStore.self) private var store

    var body: some View {
        let active = prefs.menuBarMetrics
        let inactive = BarItem.allCases.filter { !active.contains($0) && (SystemInfo.hasBattery || $0.metric != .battery) }
        Section {
            ForEach(active) { item in row(item, on: true) }
                .onMove { prefs.menuBarMetrics.move(fromOffsets: $0, toOffset: $1) }
            ForEach(inactive) { item in row(item, on: false) }
        } header: {
            Text("Itens da menu bar")
        } footer: {
            HStack(alignment: .top) {
                Text("Arraste os itens ativos para mudar a ordem. A barra fica laranja/vermelha quando temperatura ou pressão de memória passam do limite.")
                Spacer()
                Button("Restaurar padrão") { prefs.menuBarMetrics = MetricSummary.defaultMenuBar }
                    .controlSize(.small)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func row(_ item: BarItem, on: Bool) -> some View {
        Toggle(isOn: Binding(
            get: { on },
            set: { enabled in
                if enabled { prefs.menuBarMetrics.append(item) }
                else if prefs.menuBarMetrics.count > 1 { prefs.menuBarMetrics.removeAll { $0 == item } }
            })) {
            Label {
                Text(item.title)
            } icon: {
                Group {
                    if item == .memory {
                        UsageRingIcon(fraction: store.memory?.fraction ?? 0, level: .normal)
                    } else {
                        Image(systemName: MetricSummary.barSymbol(item, in: store))
                    }
                }
                .foregroundStyle(on ? Color.accentColor : .secondary)
                .frame(width: 22)
            }
        }
        .toggleStyle(.switch)
        .disabled(on && prefs.menuBarMetrics.count == 1)
    }
}

struct GeneralSection: View {
    @Environment(Preferences.self) private var prefs
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var error: String?

    var body: some View {
        @Bindable var prefs = prefs
        Section("Geral") {
            Toggle("Abrir ao iniciar sessão", isOn: $launchAtLogin)
                .toggleStyle(.switch)
                .onChange(of: launchAtLogin) { _, on in
                    do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); error = nil }
                    catch { self.error = error.localizedDescription; launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            Picker("Unidade de temperatura", selection: $prefs.temperatureUnit) {
                Text("°C").tag(TemperatureUnit.celsius)
                Text("°F").tag(TemperatureUnit.fahrenheit)
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
    }
}

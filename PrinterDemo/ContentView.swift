//
//  ContentView.swift
//  PrinterDemo
//
//  Created by Mac on 2025/2/28.
//

import SwiftUI
import CoreBluetooth
import Network
import NetworkExtension
import SystemConfiguration.CaptiveNetwork  // 添加这个导入
import CoreLocation  // 添加这个导入

// 添加连接类型枚举
enum ConnectionType {
    case bluetooth
    case network
}

struct ContentView: View {
    @StateObject private var bluetoothManager: BluetoothManager = {
        let manager = BluetoothManager()
        return manager
    }()
    @StateObject private var networkManager: NetworkManager = {
        let manager = NetworkManager()
        return manager
    }()
    @State private var connectionType: ConnectionType = .bluetooth
    @State private var showSettingsSheet = false
    @State private var ipAddress = "192.168.1.87"  // 设置默认IP地址
    @State private var port = "9100"
    @State private var previousConnectionType: ConnectionType? = nil
    
    // 添加计算属性来简化条件判断
    private var isDeviceConnected: Bool {
        switch connectionType {
        case .bluetooth:
            return bluetoothManager.connectedDevice != nil
        case .network:
            return networkManager.isConnected
        }
    }
    
    var body: some View {
        NavigationView {
            List {
                // 添加 Logo 部分
                Section {
                    LogoView()
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                .listRowInsets(EdgeInsets())
                
                // 连接方式选择
                Section("Connection Type") {
                    Picker("Connection Type", selection: $connectionType) {
                        Text("Bluetooth").tag(ConnectionType.bluetooth)
                        Text("Network").tag(ConnectionType.network)
                    }
                    .pickerStyle(.segmented)
                    .padding(.vertical, 8)
                    // 使用 iOS 15 兼容的方式处理连接类型变化
                    .onAppear {
                        previousConnectionType = connectionType
                    }
                    .onChange(of: connectionType) { newValue in
                        if let oldValue = previousConnectionType {
                            // 断开旧连接
                            switch oldValue {
                            case .bluetooth:
                                bluetoothManager.disconnect()
                            case .network:
                                networkManager.disconnect()
                            }
                        }
                        
                        // 处理新连接类型
                        switch newValue {
                        case .network:
                            bluetoothManager.disconnect()
                            ipAddress = "192.168.1.87"
                            port = "9100"
                        case .bluetooth:
                            networkManager.disconnect()
                        }
                        
                        previousConnectionType = newValue
                    }
                    
                    if connectionType == .network {
                        VStack(spacing: 12) {
                            HStack {
                                TextField("IP Address", text: $ipAddress)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                TextField("Port", text: $port)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                    .frame(width: 80)
                            }
                            
                            // 添加状态显示
                            if !networkManager.connectionStatus.isEmpty {
                                Text(networkManager.connectionStatus)
                                    .foregroundColor(networkManager.isConnected ? .green : .orange)
                                    .font(.footnote)
                            }
                            
                            Button(action: {
                                bluetoothManager.disconnect()
                                networkManager.connect(host: ipAddress, port: port)
                            }) {
                                Text("Connect to Network Printer")
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(
                                        LinearGradient(
                                            colors: [.blue, .blue.opacity(0.8)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .cornerRadius(10)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                .modifier(TechCardStyle())
                
                // 已连接设备
                if let connectedDevice = bluetoothManager.connectedDevice {
                    Section("Connected Device") {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(connectedDevice.name ?? "Unknown Device")
                                    .foregroundColor(.green)
                                Text("BDA: \(formatBDA(from: connectedDevice.identifier))")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }
                            
                            Spacer()
                            
                            Button(action: {
                                bluetoothManager.disconnect()
                            }) {
                                Text("Disconnect")
                                    .foregroundColor(.red)
                            }
                        }
                    }
                } else if connectionType == .network && networkManager.isConnected {
                    Section("Connected Device") {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(ipAddress):\(port)")
                                    .foregroundColor(.green)
                                Text("Network Printer")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }
                            
                            Spacer()
                            
                            Button(action: {
                                networkManager.disconnect()
                            }) {
                                Text("Disconnect")
                                    .foregroundColor(.red)
                            }
                        }
                    }
                }
                
                // 蓝牙设备列表
                if connectionType == .bluetooth && bluetoothManager.connectedDevice == nil {
                    Section("Device List") {
                        if bluetoothManager.discoveredDevices.isEmpty {
                            Text("Searching...")
                                .foregroundColor(.gray)
                        } else {
                            ForEach(bluetoothManager.discoveredDevices, id: \.identifier) { device in
                                Button(action: {
                                    bluetoothManager.connect(device: device)
                                }) {
                                    DeviceRow(device: device,
                                            rssi: bluetoothManager.deviceRSSI[device.identifier] ?? 0)
                                }
                            }
                        }
                    }
                }
                
                // 功能按钮
                if isDeviceConnected {
                    Section("Functions") {
                        Button("Communication Test") {
                            if connectionType == .bluetooth {
                                bluetoothManager.sendTestCommand()
                            } else {
                                networkManager.sendTestCommand()
                            }
                        }
                        
                        Button("Parameter Settings") {
                            showSettingsSheet = true
                        }
                    }
                }
            }
            .navigationTitle("Printer Settings Tool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(content: {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if connectionType == .bluetooth {
                        Button(action: {
                            bluetoothManager.startScanning()
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .foregroundColor(.blue)
                        }
                    }
                }
            })
            .sheet(isPresented: $showSettingsSheet) {
                PrinterSettingsView(connectionType: connectionType,
                                  bluetoothManager: bluetoothManager,
                                  networkManager: networkManager)
            }
            
            // 添加默认详情视图
            Text("Please select a printer connection type")
                .font(.title2)
                .foregroundColor(.gray)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .accentColor(.blue)
        .alert("Status", isPresented: $bluetoothManager.showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(bluetoothManager.alertMessage)
        }
        .alert("Network Status", isPresented: $networkManager.showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(networkManager.alertMessage)
        }
    }
    
    // 辅助函数
    private func formatBDA(from uuid: UUID) -> String {
        let uuidString = uuid.uuidString
        let last12Chars = String(uuidString.suffix(12))
            .replacingOccurrences(of: "-", with: "")
        var result = ""
        for (index, char) in last12Chars.enumerated() {
            if index > 0 && index % 2 == 0 {
                result += ":"
            }
            result += String(char)
        }
        return result.uppercased()
    }
}

// 添加字符串扩展
extension String {
    func chunks(of size: Int) -> [String] {
        stride(from: 0, to: self.count, by: size).map {
            let start = self.index(self.startIndex, offsetBy: $0)
            let end = self.index(start, offsetBy: size, limitedBy: self.endIndex) ?? self.endIndex
            return String(self[start..<end])
        }
    }
}

// 添加设置类型枚举
enum SettingType {
    case basic       // 基本参数设置
    case network     // 网络设置
    case bluetooth   // 蓝牙设置
    case wifi        // WIFI设置
    case mqtt        // MQTT设置
}

struct PrinterSettingsView: View {
    let connectionType: ConnectionType
    let bluetoothManager: BluetoothManager
    let networkManager: NetworkManager
    @Environment(\.dismiss) var dismiss
    
    // 基本参数设置
    @State private var baudRate = 115200
    @State private var cutterEnabled = true
    @State private var beeperEnabled = true
    @State private var codepage = "PC437"
    @State private var density = 1 // 0:轻 1:正常 2:深
    
    // 网络设置
    @State private var useStaticIP = false
    @State private var staticIP = ""
    @State private var subnet = ""
    @State private var gateway = ""
    @State private var printerName = "Thermal"  // 设置默认值
    
    // WIFI设置
    @State private var wifiName = ""
    @State private var wifiPassword = ""
    
    // MQTT设置 - 修改默认值
    @State private var mqttServer = "43.154.166.244"  // 设置默认服务器
    @State private var mqttPort = "1883"             // 设置默认端口
    @State private var mqttUsername = "test"         // 设置默认用户名
    @State private var mqttPassword = "test"         // 设置默认密码
    
    var body: some View {
        NavigationView {
            List {
                // 添加 Logo
                Section {
                    LogoView()
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                .listRowInsets(EdgeInsets())
                
                // 基本参数设置
                Section {
                    NavigationLink(destination: BasicSettingsView(
                        baudRate: $baudRate,
                        cutterEnabled: $cutterEnabled,
                        beeperEnabled: $beeperEnabled,
                        codepage: $codepage,
                        density: $density,
                        bluetoothManager: bluetoothManager,
                        networkManager: networkManager,
                        connectionType: connectionType
                    )) {
                        SettingRowView(
                            icon: "gearshape.fill",
                            title: "Basic Settings",
                            color: .blue
                        )
                    }
                    
                    NavigationLink(destination: NetworkSettingsView(
                        useStaticIP: $useStaticIP,
                        staticIP: $staticIP,
                        subnet: $subnet,
                        gateway: $gateway,
                        printerName: $printerName,
                        networkManager: networkManager,
                        bluetoothManager: bluetoothManager,
                        connectionType: connectionType
                    )) {
                        SettingRowView(
                            icon: "network",
                            title: "Network Settings",
                            color: .green
                        )
                    }
                    
                    NavigationLink(destination: WiFiSettingsView(
                        wifiName: $wifiName,
                        wifiPassword: $wifiPassword,
                        bluetoothManager: bluetoothManager,
                        networkManager: networkManager,
                        connectionType: connectionType
                    )) {
                        SettingRowView(
                            icon: "wifi",
                            title: "WIFI Settings",
                            color: .purple
                        )
                    }
                    
                    NavigationLink(destination: MQTTSettingsView(
                        server: $mqttServer,
                        port: $mqttPort,
                        username: $mqttUsername,      // 使用新的变量
                        password: $mqttPassword,      // 使用新的变量
                        clientId: .constant(""),      // 不再使用的参数，传入空值
                        bluetoothManager: bluetoothManager,
                        networkManager: networkManager,
                        connectionType: connectionType
                    )) {
                        SettingRowView(
                            icon: "antenna.radiowaves.left.and.right",
                            title: "MQTT Settings",
                            color: .orange
                        )
                    }
                }
                .modifier(TechCardStyle())
            }
            .navigationTitle("Printer Parameter Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Close") {
                dismiss()
            })
        }
    }
    
    // 发送设置命令的方法
    private func sendBasicSettings() {
        // TODO: 实现基本参数设置命令
    }
    
    private func sendNetworkSettings(portType: UInt8, isDynamic: Bool) {
        // TODO: 实现网络设置命令
    }
    
    private func sendWiFiSettings() {
        // TODO: 实现WIFI设置命令
    }
    
    private func sendMQTTSettings() {
        // TODO: 实现MQTT设置命令
    }
}

// 添加设置行视图组件
struct SettingRowView: View {
    let icon: String
    let title: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(color)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(color.opacity(0.1))
                )
            
            Text(title)
                .font(.system(size: 16, weight: .medium))
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.gray.opacity(0.5))
        }
        .padding(.vertical, 8)
    }
}

// 基本参数设置视图
struct BasicSettingsView: View {
    @Binding var baudRate: Int
    @Binding var cutterEnabled: Bool
    @Binding var beeperEnabled: Bool
    @Binding var codepage: String
    @Binding var density: Int
    @State private var language: UInt8 = 0xFF  // 默认简体中文
    @State private var useFont12x24: Bool = true  // 添加字体选项，默认12x24
    let bluetoothManager: BluetoothManager
    let networkManager: NetworkManager
    let connectionType: ConnectionType
    
    var body: some View {
        Form {
            // 波特率选择
            Picker("Baud Rate", selection: $baudRate) {
                Text("4800").tag(4800)
                Text("9600").tag(9600)
                Text("19200").tag(19200)
                Text("38400").tag(38400)
                Text("57600").tag(57600)
                Text("115200").tag(115200)
                Text("230400").tag(230400)
                Text("256000").tag(256000)
            }
            
            // 切刀设置
            Toggle("Cutter Enabled", isOn: $cutterEnabled)
            
            // 蜂鸣器设置
            Toggle("Beeper Enabled", isOn: $beeperEnabled)
            
            // 打印浓度设置
            Picker("Print Density", selection: $density) {
                Text("Light").tag(0)
                Text("Medium").tag(1)
                Text("Dark").tag(2)
            }
            
            // 字体设置
            Picker("Font Settings", selection: $useFont12x24) {
                Text("12x24").tag(true)
                Text("9x17").tag(false)
            }
            
            // 语言设置
            Picker("Language Settings", selection: $language) {
                // 特殊编码
                Text("Simplified Chinese").tag(UInt8(0xFF))
                Text("Traditional Chinese").tag(UInt8(0xFE))
                Text("UTF-8").tag(UInt8(0xFD))
                Text("Japanese").tag(UInt8(0xFC))
                Text("Korean").tag(UInt8(0xFB))
                
                // 标准编码页
                Group {
                    Text("CP437 [US, European Standard]").tag(UInt8(0))
                    Text("KataKana [Katakana]").tag(UInt8(1))
                    Text("CP850 [Multilingual]").tag(UInt8(2))
                    Text("CP860 [Portuguese]").tag(UInt8(3))
                    Text("CP863 [Canadian-French]").tag(UInt8(4))
                    Text("CP865 [Nordic]").tag(UInt8(5))
                    Text("WCP1251 [Slavic]").tag(UInt8(6))
                    Text("CP866 [Slavic 2]").tag(UInt8(7))
                    Text("MIK [Slavic/Bulgarian]").tag(UInt8(8))
                    Text("CP755 [Eastern European, Latvian 2]").tag(UInt8(9))
                }
                
                Group {
                    Text("Iran, Persian").tag(UInt8(10))
                    Text("CP862 [Hebrew]").tag(UInt8(15))
                    Text("WCP1252 [Latin 1]").tag(UInt8(16))
                    Text("WCP1253 [Greek]").tag(UInt8(17))
                    Text("CP852 [Latin 2]").tag(UInt8(18))
                    Text("CP858 [Latin 1+Euro Symbols]").tag(UInt8(19))
                    Text("Iran II [Persian]").tag(UInt8(20))
                    Text("Latvian").tag(UInt8(21))
                    Text("CP864 [Arabic]").tag(UInt8(22))
                    Text("ISO-8859-1 [Western European]").tag(UInt8(23))
                }
                
                Group {
                    Text("CP737 [Greek]").tag(UInt8(24))
                    Text("WCP1257 [Baltic]").tag(UInt8(25))
                    Text("Thai").tag(UInt8(26))
                    Text("CP720 [Arabic]").tag(UInt8(27))
                    Text("CP855").tag(UInt8(28))
                    Text("CP857 [Turkish]").tag(UInt8(29))
                    Text("WCP1250 [Central European]").tag(UInt8(30))
                    Text("CP775").tag(UInt8(31))
                    Text("WCP1254 [Turkish]").tag(UInt8(32))
                    Text("WCP1255 [Hebrew]").tag(UInt8(33))
                }
                
                Group {
                    Text("WCP1256 [Arabic]").tag(UInt8(34))
                    Text("WCP1258 [Vietnamese]").tag(UInt8(35))
                    Text("ISO-8859-2 [Latin 2]").tag(UInt8(36))
                    Text("ISO-8859-3 [Latin 3]").tag(UInt8(37))
                    Text("ISO-8859-4 [Baltic]").tag(UInt8(38))
                    Text("ISO-8859-5 [Slavic]").tag(UInt8(39))
                    Text("ISO-8859-6 [Arabic]").tag(UInt8(40))
                    Text("ISO-8859-7 [Greek]").tag(UInt8(41))
                    Text("ISO-8859-8 [Hebrew]").tag(UInt8(42))
                    Text("ISO-8859-9 [Turkish]").tag(UInt8(43))
                }
                
                Group {
                    Text("ISO-8859-15 [Latin 9]").tag(UInt8(44))
                    Text("Thai 2").tag(UInt8(45))
                    Text("CP856").tag(UInt8(46))
                    Text("CP874").tag(UInt8(47))
                }
            }
            
            // 保存按钮
            Section {
                Button("Set") {
                    sendBasicSettings()
                }
            }
        }
        .navigationTitle("Basic Settings")
    }
    
    private func sendBasicSettings() {
        // 生成命令数据
        var command: [UInt8] = [
            0x1F, 0x28, 0x0F,  // 命令头 US ( SI
            0x0C, 0x00,        // 数据长度 lL=0C, hL=00
            0x1F, 0x73         // US s
        ]
        
        // D0: 波特率
        let baudRateValue: UInt8
        switch baudRate {
        case 4800: baudRateValue = 0x00
        case 9600: baudRateValue = 0x01
        case 19200: baudRateValue = 0x02
        case 38400: baudRateValue = 0x03
        case 57600: baudRateValue = 0x04
        case 115200: baudRateValue = 0x05
        case 230400: baudRateValue = 0x06
        case 256000: baudRateValue = 0x07
        default: baudRateValue = 0x01  // 默认9600
        }
        command.append(baudRateValue)
        
        // D1: 切刀 (0为可用，其他值为禁用)
        command.append(cutterEnabled ? 0 : 1)
        
        // D2: 蜂鸣器 (0为可用，其他值为禁用)
        command.append(beeperEnabled ? 0 : 1)
        
        // D3: 钱箱 (0为可用，其他值为禁用)
        command.append(0)  // 默认可用
        
        // D4: 打印宽度 (0为576，其他值为504)
        command.append(0)  // 默认576
        
        // D5: 打印浓度 (0淡，1适中，2浓)
        command.append(UInt8(density))
        
        // D6: Codepage
        command.append(language)
        
        // D7: 无效
        command.append(0)
        
        // D8: 默认字体 (0为12x24，1为9x24)
        command.append(useFont12x24 ? 0 : 1)
        
        // 计算校验和
        var xorResult: UInt8 = 0x1F ^ 0x73  // 从命令标识开始计算
        for i in 7..<command.count {  // 从D0开始计算
            xorResult ^= command[i]
        }
        command.append(xorResult)
        
        // 发送命令
        switch connectionType {
        case .bluetooth:
            bluetoothManager.sendPrinterCommand(command)
        case .network:
            networkManager.sendCommand(command)
        }
        
        // 打印调试信息
        print("发送命令: \(command.map { String(format: "%02X", $0) }.joined(separator: " "))")
    }
}

// 修改网络设置视图
struct NetworkSettingsView: View {
    @Binding var useStaticIP: Bool
    @Binding var staticIP: String
    @Binding var subnet: String
    @Binding var gateway: String
    @Binding var printerName: String
    let networkManager: NetworkManager
    let bluetoothManager: BluetoothManager
    let connectionType: ConnectionType
    
    // 添加WIFI IP设置的状态
    @State private var useWiFiStaticIP = false
    @State private var wifiStaticIP = "192.168.1.101"
    @State private var wifiSubnet = "255.255.255.0"
    @State private var wifiGateway = "192.168.1.1"
    
    @State private var showRestartAlert = false
    
    init(useStaticIP: Binding<Bool>, staticIP: Binding<String>, subnet: Binding<String>, gateway: Binding<String>, printerName: Binding<String>, networkManager: NetworkManager, bluetoothManager: BluetoothManager, connectionType: ConnectionType) {
        self._useStaticIP = useStaticIP
        self._staticIP = staticIP
        self._subnet = subnet
        self._gateway = gateway
        self._printerName = printerName
        self.networkManager = networkManager
        self.bluetoothManager = bluetoothManager
        self.connectionType = connectionType
    }
    
    var body: some View {
        Form {
            // 网络名称设置
            Section {
                TextField("Printer Name", text: $printerName)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                
                Button("Set Printer Name") {
                    sendNetworkNameSettings()
                }
            } footer: {
                Text("Default name: Thermal")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            
            // 网口IP设置
            Section(header: Text("Ethernet IP Settings")) {
                Toggle("Use Static IP", isOn: $useStaticIP)
                
                if useStaticIP {
                    TextField("IP Address", text: $staticIP)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Subnet Mask", text: $subnet)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Gateway", text: $gateway)
                        .keyboardType(.numbersAndPunctuation)
                }
                
                if useStaticIP {
                    Button("Set Ethernet Static IP") {
                        sendIPSettings(isWiFi: false, isDynamic: false)
                    }
                } else {
                    Button("Set Ethernet Dynamic IP") {
                        sendIPSettings(isWiFi: false, isDynamic: true)
                    }
                }
            }
            
            // WIFI IP设置
            Section(header: Text("WiFi IP Settings")) {
                Toggle("Use Static IP", isOn: $useWiFiStaticIP)
                
                if useWiFiStaticIP {
                    TextField("IP Address", text: $wifiStaticIP)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Subnet Mask", text: $wifiSubnet)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Gateway", text: $wifiGateway)
                        .keyboardType(.numbersAndPunctuation)
                }
                
                if useWiFiStaticIP {
                    Button("Set WiFi Static IP") {
                        sendIPSettings(isWiFi: true, isDynamic: false)
                    }
                } else {
                    Button("Set WiFi Dynamic IP") {
                        sendIPSettings(isWiFi: true, isDynamic: true)
                    }
                }
            }
        }
        .navigationTitle("Network Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if staticIP.isEmpty {
                staticIP = "192.168.1.100"
            }
            if subnet.isEmpty {
                subnet = "255.255.255.0"
            }
            if gateway.isEmpty {
                gateway = "192.168.1.1"
            }
        }
        .alert("Settings Successful", isPresented: $showRestartAlert) {
            Button("OK") { }
        } message: {
            Text("Network settings updated, please restart the printer to apply the settings")
        }
    }
    
    private func sendIPSettings(isWiFi: Bool, isDynamic: Bool) {
        var command: [UInt8] = [
            0x1F, 0x28, 0x0F  // 命令头
        ]
        
        if isDynamic {
            // 动态IP设置命令
            command.append(contentsOf: [0x05, 0x00])  // 数据长度 lL lH = 5
            command.append(contentsOf: [0x1F, 0x49])  // 命令标识 US I
            command.append(isWiFi ? 0x01 : 0x00)      // p: 端口类型 0=网口，1=WIFI
            command.append(0x00)                       // d: IP类型 0=动态
            
            // 计算校验和
            var xor: UInt8 = 0x1F ^ 0x49 ^ (isWiFi ? 0x01 : 0x00) ^ 0x00
            command.append(xor)
        } else {
            // 静态IP设置命令
            command.append(contentsOf: [0x19, 0x00])  // 数据长度 lL lH = 25(0x19)
            command.append(contentsOf: [0x1F, 0x49])  // 命令标识 US I
            command.append(isWiFi ? 0x01 : 0x00)      // p: 端口类型 0=网口，1=WIFI
            command.append(0x01)                       // d: IP类型 1=静态
            
            // 添加IP地址 (ip0 ip1 ip2 ip3)
            let ipBytes = (isWiFi ? wifiStaticIP : staticIP)
                .split(separator: ".")
                .map { UInt8($0) ?? 0 }
            command.append(contentsOf: ipBytes)
            
            // 添加子网掩码 (nm0 nm1 nm2 nm3)
            let subnetBytes = (isWiFi ? wifiSubnet : subnet)
                .split(separator: ".")
                .map { UInt8($0) ?? 0 }
            command.append(contentsOf: subnetBytes)
            
            // 添加网关 (gw0 gw1 gw2 gw3)
            let gatewayBytes = (isWiFi ? wifiGateway : gateway)
                .split(separator: ".")
                .map { UInt8($0) ?? 0 }
            command.append(contentsOf: gatewayBytes)
            
            // 添加DNS1 (dns10 dns11 dns12 dns13)
            let dns1Bytes: [UInt8] = [0x04, 0x04, 0x04, 0x04]  // 使用固定DNS 4.4.4.4
            command.append(contentsOf: dns1Bytes)
            
            // 添加DNS2 (dns20 dns21 dns22 dns23)
            let dns2Bytes: [UInt8] = [0x08, 0x08, 0x08, 0x08]  // 使用固定DNS 8.8.8.8
            command.append(contentsOf: dns2Bytes)
            
            // 计算校验和
            var xor: UInt8 = 0x1F ^ 0x49 ^ (isWiFi ? 0x01 : 0x00) ^ 0x01
            for byte in ipBytes + subnetBytes + gatewayBytes + dns1Bytes + dns2Bytes {
                xor ^= byte
            }
            command.append(xor)
        }
        
        // 发送命令
        switch connectionType {
        case .bluetooth:
            bluetoothManager.sendPrinterCommand(command)
        case .network:
            networkManager.sendCommand(command)
        }
        
        // 打印调试信息
        print("发送IP设置命令: \(command.map { String(format: "%02X", $0) }.joined(separator: " "))")
        
        showRestartAlert = true
    }
    
    private func sendNetworkNameSettings() {
        // 将网络名称转换为ASCII字节数组，并添加结束符0x00
        var nameBytes = Array(printerName.utf8)
        nameBytes.append(0x00)
        
        // 计算数据长度
        let dataLength = 2 + nameBytes.count + 1  // 命令标识(2) + 名称字节 + 校验和(1)
        
        var command: [UInt8] = [
            0x1F, 0x28, 0x0F,        // 命令头
            UInt8(dataLength), 0x00,  // 数据长度
            0x1F, 0x4E               // 命令标识 US N
        ]
        
        // 添加网络名称
        command.append(contentsOf: nameBytes)
        
        // 计算校验和
        var xor: UInt8 = 0x1F ^ 0x4E
        for byte in nameBytes {
            xor ^= byte
        }
        command.append(xor)
        
        switch connectionType {
        case .bluetooth:
            bluetoothManager.sendPrinterCommand(command)
        case .network:
            networkManager.sendCommand(command)
        }
    }
}

// 添加一个通用的设置输入字段样式
struct SettingTextField: View {
    let title: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var isSecure: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.gray)
            
            if isSecure {
                SecureField("", text: $text)
                    .textFieldStyle(CustomTextFieldStyle())
                    .keyboardType(keyboardType)
            } else {
                TextField("", text: $text)
                    .textFieldStyle(CustomTextFieldStyle())
                    .keyboardType(keyboardType)
            }
        }
        .padding(.vertical, 4)
    }
}

// 自定义文本框样式
struct CustomTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(UIColor.systemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.blue.opacity(0.2), lineWidth: 1)
            )
    }
}

// 添加一个通用的设置按钮样式
struct SettingButton: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    LinearGradient(
                        colors: [.blue, .blue.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(12)
        }
    }
}

// 修改 WIFI 设置视图
struct WiFiSettingsView: View {
    @Binding var wifiName: String
    @Binding var wifiPassword: String
    let bluetoothManager: BluetoothManager
    let networkManager: NetworkManager
    let connectionType: ConnectionType
    
    @State private var showRestartAlert = false
    @State private var currentWiFiName: String = ""
    @StateObject private var locationManager = LocationManager()
    
    var body: some View {
        List {
            Section {
                // 显示当前连接的 WiFi
                HStack {
                    Text("Current WiFi")
                        .foregroundColor(.gray)
                    Spacer()
                    Text(currentWiFiName)
                        .foregroundColor(.blue)
                }
                
                SettingTextField(
                    title: "WIFI Name",
                    text: $wifiName
                )
                
                SettingTextField(
                    title: "WIFI Password",
                    text: $wifiPassword,
                    isSecure: true
                )
            }
            .modifier(TechCardStyle())
            
            Section {
                Text("Note: 5G WIFI not supported")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .listRowBackground(Color.clear)
            
            Section {
                SettingButton(title: "Set") {
                    sendWiFiSettings()
                }
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle("WIFI Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            locationManager.requestAuthorization()
            if locationManager.isAuthorized {
                getCurrentWiFiName()
                if let ssid = getWiFiSSID() {
                    wifiName = ssid
                    currentWiFiName = ssid
                }
            }
        }
        .onChange(of: locationManager.isAuthorized) { newValue in
            if newValue {
                getCurrentWiFiName()
                if let ssid = getWiFiSSID() {
                    wifiName = ssid
                    currentWiFiName = ssid
                }
            }
        }
        .alert("Settings Successful", isPresented: $showRestartAlert) {
            Button("OK") { }
        } message: {
            Text("WIFI settings updated, please restart the printer to apply the settings")
        }
    }
    
    private func getCurrentWiFiName() {
        fetchWiFiInfo()
    }
    
    private func getWiFiSSID() -> String? {
        // 使用 CNCopyCurrentNetworkInfo
        guard let interfaces = CNCopySupportedInterfaces() as? [String] else {
            print("获取网络接口失败")
            return nil
        }
        
        print("找到的网络接口: \(interfaces)")
        
        for interface in interfaces {
            if let info = CNCopyCurrentNetworkInfo(interface as CFString) as? [String: Any] {
                print("接口 \(interface) 的网络信息: \(info)")
                if let ssid = info[kCNNetworkInfoKeySSID as String] as? String {
                    print("获取到 SSID: \(ssid)")
                    return ssid
                }
            }
        }
        
        print("未能获取到 SSID")
        return nil
    }
    
    private func fetchWiFiInfo() {
        Task {
            do {
                if #available(iOS 14, *) {
                    if let network = try? await NEHotspotNetwork.fetchCurrent() {
                        DispatchQueue.main.async {
                            self.wifiName = network.ssid
                            self.currentWiFiName = network.ssid
                            print("通过 NEHotspotNetwork 获取到 SSID: \(network.ssid)")
                        }
                    } else {
                        // 如果 NEHotspotNetwork 方法失败，尝试使用 CNCopyCurrentNetworkInfo
                        if let ssid = getWiFiSSID() {
                            DispatchQueue.main.async {
                                self.wifiName = ssid
                                self.currentWiFiName = ssid
                            }
                        }
                    }
                } else {
                    // iOS 14 以下版本直接使用 CNCopyCurrentNetworkInfo
                    if let ssid = getWiFiSSID() {
                        DispatchQueue.main.async {
                            self.wifiName = ssid
                            self.currentWiFiName = ssid
                        }
                    }
                }
            } catch {
                print("获取WiFi信息失败: \(error.localizedDescription)")
                // 尝试备用方法
                if let ssid = getWiFiSSID() {
                    DispatchQueue.main.async {
                        self.wifiName = ssid
                        self.currentWiFiName = ssid
                    }
                }
            }
        }
    }
    
    private func sendWiFiSettings() {
        // 计算SSID长度
        let ssidLength = UInt8(wifiName.utf8.count)
        
        // 计算密码长度
        let pwdLength = UInt8(wifiPassword.utf8.count)
        
        // 计算总数据长度：
        // 命令标识(2) + SSID长度字节(1) + SSID长度 + 加密方式(1) + 认证类型(1) + 密码长度字节(1) + 密码长度 + 校验和(1)
        let dataLength = 2 + 1 + Int(ssidLength) + 1 + 1 + 1 + Int(pwdLength) + 1
        
        // 构建命令
        var command: [UInt8] = [
            0x1F, 0x28, 0x0F,        // 命令头
            UInt8(dataLength), 0x00,  // 数据长度 lL hL
            0x1F, 0x77               // 命令标识 US w
        ]
        
        // 添加SSID长度
        command.append(ssidLength)
        
        // 添加SSID
        command.append(contentsOf: Array(wifiName.utf8))
        
        // 添加加密方式和认证类型
        command.append(0x01)  // 加密方式，固定为1
        command.append(0x01)  // 认证类型，固定为1
        
        // 添加密码长度
        command.append(pwdLength)
        
        // 添加密码
        command.append(contentsOf: Array(wifiPassword.utf8))
        
        // 计算校验和
        var xor: UInt8 = 0x1F ^ 0x77  // 从命令标识开始计算
        for i in 7..<command.count {   // 从SSID长度开始计算
            xor ^= command[i]
        }
        command.append(xor)
        
        // 发送命令
        switch connectionType {
        case .bluetooth:
            bluetoothManager.sendPrinterCommand(command)
        case .network:
            networkManager.sendCommand(command)
        }
        
        // 打印调试信息
        print("发送WIFI设置命令: \(command.map { String(format: "%02X", $0) }.joined(separator: " "))")
        
        // 显示设置成功提示
        showRestartAlert = true
    }
}

// MQTT设置视图
struct MQTTSettingsView: View {
    @Binding var server: String
    @Binding var port: String
    @Binding var username: String
    @Binding var password: String
    @Binding var clientId: String
    let bluetoothManager: BluetoothManager
    let networkManager: NetworkManager
    let connectionType: ConnectionType
    
    @State private var showRestartAlert = false
    
    // 添加新的状态变量
    @State private var testWebUrl = "www.baidu.com"
    @State private var ntpServer = "ntp1.aliyun.com"
    @State private var dateZone = "8"
    @State private var selectedSubTopicType = 0  // 0: CPU UUID, 1: MAC, 2: IMEI
    @State private var publishReceiptInfo = false
    @State private var pubQos = 1  // 1 或 2
    @State private var heartbeatInterval = "30"
    @State private var heartbeatPubTopic = "HearBeat"
    @State private var ticketReplayPublish = "Printed secess"
    @State private var keepAliveInterval = "30"
    
    var body: some View {
        Form {
            // MQTT 服务器设置
            Section(header: Text("Server Settings")) {
                HStack {
                    Text("Server:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Server Address", text: $server)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                }
                
                HStack {
                    Text("Port:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                }
                
                HStack {
                    Text("User:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Username", text: $username)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                }
                
                HStack {
                    Text("Pwd:")
                        .frame(width: 80, alignment: .leading)
                    SecureField("Password", text: $password)
                }
                
                Button("Set MQTT Server") {
                    sendMQTTServerSettings()
                }
            }
            
            // 添加清理打印数据的部分
            Section {
                Button(action: {
                    sendClearPrintDataCommand()
                }) {
                    HStack {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                        Text("Clear Print Data")
                            .foregroundColor(.red)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            
            // Test Web 设置
            Section(header: Text("Web Test Settings")) {
                HStack {
                    Text("Test URL:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Web URL", text: $testWebUrl)
                }
                Button("Set Test Web") {
                    sendTestWebSettings()
                }
            }
            
            // NTP 设置
            Section(header: Text("NTP Settings")) {
                HStack {
                    Text("Server:")
                        .frame(width: 80, alignment: .leading)
                    TextField("NTP Server", text: $ntpServer)
                }
                HStack {
                    Text("Zone:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Date Zone", text: $dateZone)
                        .keyboardType(.numberPad)
                }
                Button("Set NTP") {
                    sendNTPSettings()
                }
            }
            
            // Sub Topic 设置
            Section(header: Text("Sub Topic Settings")) {
                Picker("Generate From", selection: $selectedSubTopicType) {
                    Text("CPU UUID").tag(0)
                    Text("MAC Address").tag(1)
                    Text("IMEI Number").tag(2)
                }
                .pickerStyle(SegmentedPickerStyle())
                
                Button("Set Sub Topic") {
                    sendSubTopicSettings()
                }
            }
            
            // Pub Receipt Info 设置
            Section(header: Text("Receipt Info Settings")) {
                Picker("Receipt Info", selection: $publishReceiptInfo) {
                    Text("Don't Publish").tag(false)
                    Text("Publish").tag(true)
                }
                .pickerStyle(SegmentedPickerStyle())
                
                Button("Set Receipt Info") {
                    sendReceiptInfoSettings()
                }
            }
            
            // Pub Qos 设置
            Section(header: Text("Pub QoS Settings")) {
                Picker("QoS Level", selection: $pubQos) {
                    Text("QoS 1").tag(1)
                    Text("QoS 2").tag(2)
                }
                .pickerStyle(SegmentedPickerStyle())
                
                Button("Set QoS") {
                    sendQoSSettings()
                }
            }
            
            // HeartBeat 设置
            Section(header: Text("HeartBeat Settings")) {
                HStack {
                    Text("Interval:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Seconds", text: $heartbeatInterval)
                        .keyboardType(.numberPad)
                }
                Button("Set Interval") {
                    sendHeartbeatIntervalSettings()
                }
                
                HStack {
                    Text("Topic:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Topic", text: $heartbeatPubTopic)
                }
                Button("Set Topic") {
                    sendHeartbeatTopicSettings()
                }
            }
            
            // Ticket Replay 设置
            Section(header: Text("Ticket Replay Settings")) {
                HStack {
                    Text("Message:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Reply Message", text: $ticketReplayPublish)
                }
                Button("Set Reply") {
                    sendTicketReplaySettings()
                }
            }
            
            // KeepAlive 设置
            Section(header: Text("KeepAlive Settings")) {
                HStack {
                    Text("Interval:")
                        .frame(width: 80, alignment: .leading)
                    TextField("Seconds", text: $keepAliveInterval)
                        .keyboardType(.numberPad)
                }
                Button("Set KeepAlive") {
                    sendKeepAliveSettings()
                }
            }
        }
        .navigationTitle("MQTT Settings")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Settings Successful", isPresented: $showRestartAlert) {
            Button("OK") { }
        } message: {
            Text("MQTT settings updated, please restart the printer to apply the settings")
        }
    }
    
    // MQTT 服务器设置命令
    private func sendMQTTServerSettings() {
        // 将服务器地址转换为ASCII字节数组
        var serverBytes = Array(server.utf8)
        serverBytes.append(0x00)  // 添加结束符
        
        // 将用户名转换为ASCII字节数组
        var usernameBytes = Array(username.utf8)
        usernameBytes.append(0x00)  // 添加结束符
        
        // 将密码转换为ASCII字节数组
        var passwordBytes = Array(password.utf8)
        passwordBytes.append(0x00)  // 添加结束符
        
        // 计算数据长度
        let dataLength = serverBytes.count + usernameBytes.count + passwordBytes.count + 3  // +3 是因为有3个结束符
        
        // 构建命令
        var command: [UInt8] = [
            0x1F, 0x28, 0x54,                // 命令头
            UInt8(dataLength), 0x00,         // 数据长度 lL hL
            0x53                             // Type = 'S'
        ]
        
        // 添加服务器地址
        command.append(contentsOf: serverBytes)
        
        // 添加端口
        if let portNumber = UInt16(port) {
            let highByte = UInt8(portNumber >> 8)    // 端口高字节
            let lowByte = UInt8(portNumber & 0xFF)   // 端口低字节
            command.append(highByte)
            command.append(lowByte)
        }
        
        // 添加用户名和密码
        command.append(contentsOf: usernameBytes)
        command.append(contentsOf: passwordBytes)
        
        print("发送MQTT服务器设置命令: \(command.map { String(format: "%02X", $0) }.joined(separator: " "))")
        
        // 发送命令
        switch connectionType {
        case .bluetooth:
            bluetoothManager.sendPrinterCommand(command)
        case .network:
            networkManager.sendCommand(command)
        }
        
        showRestartAlert = true
    }
    
    private func sendTestWebSettings() {
        var urlBytes = Array(testWebUrl.utf8)
        urlBytes.append(0x00)  // 添加结束符
        
        // 构建命令
        var command: [UInt8] = [
            0x1F, 0x28, 0x54,                // 命令头
            UInt8(urlBytes.count + 1), 0x00,  // 数据长度 lL hL
            0x57                             // Type = 'W' for Web
        ]
        
        command.append(contentsOf: urlBytes)
        sendCommand(command)
    }
    
    private func sendNTPSettings() {
        var serverBytes = Array(ntpServer.utf8)
        serverBytes.append(0x00)
        
        // 构建命令
        var command: [UInt8] = [
            0x1F, 0x28, 0x54,                // 命令头
            UInt8(serverBytes.count + 2), 0x00,  // 数据长度 + zone
            0x4E                             // Type = 'N' for NTP
        ]
        
        command.append(contentsOf: serverBytes)
        command.append(UInt8(Int(dateZone) ?? 8))  // 添加时区
        sendCommand(command)
    }
    
    private func sendSubTopicSettings() {
        // 构建命令
        let command: [UInt8] = [
            0x1F, 0x28, 0x54,  // 命令头
            0x02, 0x00,        // 数据长度
            0x54,              // Type = 'T' for Topic
            UInt8(selectedSubTopicType)  // 选择的生成方式
        ]
        sendCommand(command)
    }
    
    private func sendReceiptInfoSettings() {
        // 构建命令
        let command: [UInt8] = [
            0x1F, 0x28, 0x54,  // 命令头
            0x02, 0x00,        // 数据长度
            0x52,              // Type = 'R' for Receipt
            publishReceiptInfo ? 0x01 : 0x00
        ]
        sendCommand(command)
    }
    
    private func sendQoSSettings() {
        // 构建命令
        let command: [UInt8] = [
            0x1F, 0x28, 0x54,  // 命令头
            0x02, 0x00,        // 数据长度
            0x51,              // Type = 'Q' for QoS
            UInt8(pubQos)
        ]
        sendCommand(command)
    }
    
    private func sendHeartbeatIntervalSettings() {
        if let interval = UInt16(heartbeatInterval) {
            // 构建命令
            var command: [UInt8] = [
                0x1F, 0x28, 0x54,  // 命令头
                0x03, 0x00,        // 数据长度
                0x48               // Type = 'H' for Heartbeat
            ]
            command.append(UInt8(interval >> 8))    // 间隔高字节
            command.append(UInt8(interval & 0xFF))  // 间隔低字节	
            sendCommand(command)
        }
    }
    
    private func sendHeartbeatTopicSettings() {
        var topicBytes = Array(heartbeatPubTopic.utf8)
        topicBytes.append(0x00)
        
        // 构建命令
        var command: [UInt8] = [
            0x1F, 0x28, 0x54,                // 命令头
            UInt8(topicBytes.count + 1), 0x00,  // 数据长度
            0x50                             // Type = 'P' for Pub Topic
        ]
        command.append(contentsOf: topicBytes)
        sendCommand(command)
    }
    
    private func sendTicketReplaySettings() {
        var messageBytes = Array(ticketReplayPublish.utf8)
        messageBytes.append(0x00)
        
        // 构建命令
        var command: [UInt8] = [
            0x1F, 0x28, 0x54,                // 命令头
            UInt8(messageBytes.count + 1), 0x00,  // 数据长度
            0x4D                             // Type = 'M' for Message
        ]
        command.append(contentsOf: messageBytes)
        sendCommand(command)
    }
    
    private func sendKeepAliveSettings() {
        if let interval = UInt16(keepAliveInterval) {
            // 构建命令
            var command: [UInt8] = [
                0x1F, 0x28, 0x54,  // 命令头
                0x03, 0x00,        // 数据长度
                0x4B               // Type = 'K' for KeepAlive
            ]
            command.append(UInt8(interval >> 8))    // 间隔高字节
            command.append(UInt8(interval & 0xFF))  // 间隔低字节
            sendCommand(command)
        }
    }
    
    // 添加清理打印数据的命令方法
    private func sendClearPrintDataCommand() {
        // 构建清理数据的命令
        let command: [UInt8] = [
            0x1F, 0x28, 0x54,  // 命令头
            0x01, 0x00,        // 数据长度
            0x43               // Type = 'C' for Clear
        ]
        
        sendCommand(command)
    }
    
    // 添加一个通用的发送命令方法
    private func sendCommand(_ command: [UInt8]) {
        print("发送命令: \(command.map { String(format: "%02X", $0) }.joined(separator: " "))")
        
        switch connectionType {
        case .bluetooth:
            bluetoothManager.sendPrinterCommand(command)
        case .network:
            networkManager.sendCommand(command)
        }
        
        showRestartAlert = true
    }
}

struct DeviceRow: View {
    let device: CBPeripheral
    let rssi: Int
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                // 显示设备名称
                Text(device.name ?? "Unknown Device")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                // 显示UUID的后12位作为BDA
                Text("BDA: \(formatBDA(from: device.identifier))")
                    .font(.caption)
                    .foregroundColor(.blue)
            }
            
            Spacer()
            
            // RSSI信号强度指示器
            VStack {
                Text("\(rssi) dBm")
                    .font(.caption)
                    .foregroundColor(.gray)
                HStack(spacing: 2) {
                    ForEach(0..<3) { index in
                        Rectangle()
                            .frame(width: 3, height: CGFloat(index + 1) * 5)
                            .foregroundColor(signalColor(for: index))
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    LinearGradient(
                        colors: [.blue.opacity(0.2), .purple.opacity(0.2)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 1
                )
        )
    }
    
    private func formatBDA(from uuid: UUID) -> String {
        let uuidString = uuid.uuidString
        let last12Chars = String(uuidString.suffix(12))
            .replacingOccurrences(of: "-", with: "")
        var result = ""
        for (index, char) in last12Chars.enumerated() {
            if index > 0 && index % 2 == 0 {
                result += ":"
            }
            result += String(char)
        }
        return result.uppercased()
    }
    
    private func signalColor(for index: Int) -> Color {
        let strength = abs(rssi)
        switch index {
        case 0: return strength < 60 ? .green : .gray
        case 1: return strength < 75 ? .green : .gray
        case 2: return strength < 90 ? .green : .gray
        default: return .gray
        }
    }
}

// 首先添加一个自定义的渐变背景视图修饰器
struct TechBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(red: 0.1, green: 0.1, blue: 0.2),
                        Color(red: 0.15, green: 0.15, blue: 0.25)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
    }
}

// 添加一个自定义的卡片样式
struct TechCardStyle: ViewModifier {
    @Environment(\.colorScheme) var colorScheme
    
    func body(content: Content) -> some View {
        content
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        colorScheme == .dark ?
                        Color(UIColor.systemBackground).opacity(0.8) :
                        Color(UIColor.systemBackground)
                    )
                    .shadow(
                        color: Color.blue.opacity(colorScheme == .dark ? 0.2 : 0.1),
                        radius: 12,
                        x: 0,
                        y: 6
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(
                        LinearGradient(
                            colors: [
                                .blue.opacity(0.3),
                                .purple.opacity(0.3)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: colorScheme == .dark ? 0.5 : 1
                    )
            )
    }
}

// 添加一个 Logo 视图
struct LogoView: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Thermal")
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.blue, .purple.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            
            Text("Printer Settings")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
        .padding(.vertical, 20)
    }
}

// 添加位置管理器类
class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let locationManager = CLLocationManager()
    @Published var isAuthorized = false
    
    override init() {
        super.init()
        locationManager.delegate = self
    }
    
    func requestAuthorization() {
        locationManager.requestWhenInUseAuthorization()
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async {
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                print("Location permission authorized")
                self.isAuthorized = true
            case .denied, .restricted:
                print("Location permission denied")
                self.isAuthorized = false
            case .notDetermined:
                print("Location permission not determined")
                self.isAuthorized = false
            @unknown default:
                self.isAuthorized = false
            }
        }
    }
}

#if DEBUG
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .previewDevice("iPad (9th generation)")
            .previewDisplayName("iPad")
            .overlay(
                Text("预览模式")
                    .font(.caption)
                    .padding(8)
                    .background(Color.black.opacity(0.6))
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    .padding(),
                alignment: .top
            )
    }
}
#endif

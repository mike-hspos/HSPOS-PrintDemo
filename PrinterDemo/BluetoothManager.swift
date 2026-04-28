import CoreBluetooth
import Combine

class BluetoothManager: NSObject, ObservableObject {
    // MARK: - Constants
    private let SERVICE_UUID = CBUUID(string: "FF00")
    private let WRITE_CHAR_UUID = CBUUID(string: "FF02")
    private let MTU_SIZE = 128
    
    // MARK: - Published properties
    @Published var discoveredDevices: [CBPeripheral] = []
    @Published var deviceRSSI: [UUID: Int] = [:]
    @Published var connectedDevice: CBPeripheral?
    @Published var showAlert = false
    @Published var alertMessage = ""
    @Published var isPrinting = false
    
    // MARK: - Private properties
    private var centralManager: CBCentralManager!
    private var writeCharacteristic: CBCharacteristic?
    private var printQueue: [Data] = []
    private var printRetryCount = 0
    private let maxRetryCount = 3
    
    // 添加一个回调属性来处理响应
    private var responseCallback: (([UInt8]) -> Void)?
    
    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }
    
    func startScanning() {
        guard centralManager.state == .poweredOn else {
            showAlert(message: "Please turn on Bluetooth")
            return
        }
        
        // Stop previous scanning
        centralManager.stopScan()
        discoveredDevices.removeAll()
        deviceRSSI.removeAll()
        
        print("Start scanning for Bluetooth devices...")
        
        // Start new scanning with empty service list to scan all devices
        DispatchQueue.main.async {
            self.centralManager.scanForPeripherals(
                withServices: nil,
                options: [
                    CBCentralManagerScanOptionAllowDuplicatesKey: false,
                    CBCentralManagerOptionShowPowerAlertKey: false
                ]
            )
            
            // Extend scanning time to 15 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                self?.centralManager.stopScan()
                print("Scanning finished")
            }
        }
    }
    
    func connect(device: CBPeripheral) {
        print("Attempting to connect to device: \(device.name ?? "Unknown Device")")
        
        // Stop scanning immediately
        centralManager.stopScan()
        print("Scanning stopped")
        
        // Ensure connection handling on main thread
        DispatchQueue.main.async {
            // Disconnect existing connection first
            if let currentDevice = self.connectedDevice {
                self.centralManager.cancelPeripheralConnection(currentDevice)
            }
            
            self.centralManager.connect(device, options: [
                CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true,
                CBConnectPeripheralOptionStartDelayKey: 0
            ])
        }
        
        // Set connection timeout without showing alert
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self = self else { return }
            if self.connectedDevice == nil {
                print("Connection timeout")
                self.centralManager.cancelPeripheralConnection(device)
            }
        }
    }
    
    private func showAlert(message: String) {
        alertMessage = message
        showAlert = true
    }
    
    // MARK: - 打印功能
    func printTestPage() {
        sendPrinterCommand([0x12, 0x54])
    }
    
    func stressTest() {
        guard !isPrinting else {
            showAlert(message: "Printer is currently printing")
            return
        }
        
        isPrinting = true
        print("Starting stress test...")
        
        // 连续发送10次打印命令
        let testCount = 10
        var currentCount = 0
        
        func printNext() {
            guard currentCount < testCount else {
                isPrinting = false
                showAlert(message: "Stress test completed")
                return
            }
            
            currentCount += 1
            print("Printing page \(currentCount)")
            
            // 发送打印命令
            sendPrinterCommand([0x12, 0x54]) { data in
                // 检查响应数据是否有效
                if !data.isEmpty {
                    // 延迟3秒后打印下一页
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        printNext()
                    }
                } else {
                    self.isPrinting = false
                    self.showAlert(message: "Stress test failed")
                }
            }
        }
        
        // 开始第一次打印
        printNext()
    }
    
    // 修改发送命令的方法以支持回调
    func sendPrinterCommand(_ command: [UInt8], withResponse callback: (([UInt8]) -> Void)? = nil) {
        self.responseCallback = callback
        guard let writeCharacteristic = writeCharacteristic,
              let connectedDevice = connectedDevice else {
            print("Printer not connected")
            return
        }
        
        let data = Data(command)
        
        // 发送命令
        connectedDevice.writeValue(data, for: writeCharacteristic, type: .withResponse)
    }
    
    // 在接收数据的方法中调用回调
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let data = characteristic.value {
            let bytes = [UInt8](data)
            responseCallback?(bytes)
            responseCallback = nil
        }
    }
    
    func sendTestCommand() {
        sendPrinterCommand([0x12, 0x54])
    }
    
    func disconnect() {
        if let device = connectedDevice {
            print("Disconnecting device: \(device.name ?? "Unknown Device")")
            centralManager.cancelPeripheralConnection(device)
            writeCharacteristic = nil
            
            // 断开后自动开始扫描
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.startScanning()
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate
extension BluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        DispatchQueue.main.async { [weak self] in
            switch central.state {
            case .poweredOn:
                print("Bluetooth is enabled")
                self?.startScanning() // 蓝牙启用时自动开始扫描
            case .poweredOff:
                self?.showAlert(message: "Please turn on Bluetooth")
            case .unauthorized:
                self?.showAlert(message: "Please authorize Bluetooth access in Settings")
            case .unsupported:
                self?.showAlert(message: "This device does not support Bluetooth")
            default:
                self?.showAlert(message: "Bluetooth is unavailable: \(central.state.rawValue)")
            }
        }
    }
    
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            // 获取设备信息
            let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
            
            // 检查是否是打印机设备（通过制造商数据的前两个字节）
            let isPrinterDevice = manufacturerData?.prefix(2).withUnsafeBytes { bytes -> Bool in
                if bytes.count >= 2 {
                    let manufacturerId = bytes.load(as: UInt16.self)
                    print("Manufacturer ID: \(String(format: "0x%04X", manufacturerId))")
                    return manufacturerId == 0x434B  // 打印机制造商ID (434B)
                }
                return false
            } ?? false
            
            // 只添加打印机设备
            if isPrinterDevice {
                print("\nPrinter device found:")
                print("- Name: \(peripheral.name ?? "Unknown Device")")
                print("- RSSI: \(RSSI) dBm")
                if let manufData = manufacturerData {
                    print("- Manufacturer Data: \(manufData.map { String(format: "%02X", $0) }.joined())")
                }
                
                // 添加到设备列表或更新信号强度
                if !self.discoveredDevices.contains(where: { $0.identifier == peripheral.identifier }) {
                    self.discoveredDevices.append(peripheral)
                    self.deviceRSSI[peripheral.identifier] = RSSI.intValue
                } else {
                    // 更新信号强度
                    self.deviceRSSI[peripheral.identifier] = RSSI.intValue
                }
            }
        }
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        print("Device connected, discovering services...")
        connectedDevice = peripheral
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }
    
    // 添加断开连接的处理
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            if let error = error {
                self?.showAlert(message: "Device disconnected: \(error.localizedDescription)")
            }
            self?.connectedDevice = nil
        }
    }
    
    // 添加连接失败的处理
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            print("Connection failed: \(error?.localizedDescription ?? "Unknown error")")
            self?.showAlert(message: "Connection failed: \(error?.localizedDescription ?? "Unknown error")")
        }
    }
}

// MARK: - CBPeripheralDelegate
extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error {
            print("Failed to discover services: \(error.localizedDescription)")
            return
        }
        
        print("Services discovered: \(peripheral.services?.map { $0.uuid.uuidString } ?? [])")
        
        // 遍历所有服务
        for service in peripheral.services ?? [] {
            print("Looking for characteristics in service \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error = error {
            print("Failed to discover characteristics: \(error.localizedDescription)")
            return
        }
        
        print("Characteristics for service \(service.uuid.uuidString): \(service.characteristics?.map { $0.uuid.uuidString } ?? [])")
        
        // 遍历所有特征值
        for characteristic in service.characteristics ?? [] {
            let properties = characteristic.properties
            print("Properties for characteristic \(characteristic.uuid.uuidString): \(properties)")
            
            // 查找可写入的特征值
            if properties.contains(.write) || properties.contains(.writeWithoutResponse) {
                print("Found writable characteristic: \(characteristic.uuid.uuidString)")
                writeCharacteristic = characteristic
                
                // 如果特征值支持通知，则订阅
                if properties.contains(.notify) {
                    print("Subscribing to characteristic notifications")
                    peripheral.setNotifyValue(true, for: characteristic)
                }
                
                return
            }
        }
    }
    
    // 添加写入完成的处理
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error {
            print("Write failed: \(error.localizedDescription)")
            responseCallback?([])
            responseCallback = nil
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error {
            print("Notification state update failed: \(error.localizedDescription)")
        }
    }
} 
import Foundation
import Network

class NetworkManager: ObservableObject {
    @Published var isConnected = false
    @Published var showAlert = false
    @Published var alertMessage = ""
    @Published var connectionStatus = "Not Connected"
    
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "com.printer.network")
    
    func connect(host: String, port: String) {
        let ipPattern = "^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$"
        let ipPredicate = NSPredicate(format: "SELF MATCHES %@", ipPattern)
        guard ipPredicate.evaluate(with: host) else {
            showAlert(message: "Invalid IP Address Format")
            return
        }
        
        guard let portNumber = Int(port), portNumber > 0 && portNumber <= 65535 else {
            showAlert(message: "Port must be between 1-65535")
            return
        }
        
        guard let port = NWEndpoint.Port(port) else {
            showAlert(message: "Invalid Port")
            return
        }
        
        DispatchQueue.main.async {
            self.connectionStatus = "Connecting..."
        }
        
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: port)
        connection = NWConnection(to: endpoint, using: .tcp)
        
        connection?.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready:
                    self?.isConnected = true
                    self?.connectionStatus = "Connected"
                    print("Network printer connected successfully")
                case .failed(let error):
                    self?.isConnected = false
                    self?.connectionStatus = "Connection Failed"
                    self?.showAlert(message: "Connection failed: \(error.localizedDescription)")
                    print("Connection failed: \(error.localizedDescription)")
                case .waiting(let error):
                    self?.connectionStatus = "Waiting..."
                    print("Waiting for connection: \(error.localizedDescription)")
                case .preparing:
                    self?.connectionStatus = "Preparing..."
                case .cancelled:
                    self?.isConnected = false
                    self?.connectionStatus = "Connection Cancelled"
                default:
                    self?.connectionStatus = "Not Connected"
                    break
                }
            }
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self = self else { return }
            if !self.isConnected {
                self.connectionStatus = "Connection Timeout"
                self.showAlert(message: "Connection timeout, please check if printer is on or network is available")
                self.disconnect()
            }
        }
        
        connection?.start(queue: queue)
    }
    
    func disconnect() {
        connection?.cancel()
        connection = nil
        isConnected = false
        connectionStatus = "Not Connected"
    }
    
    func sendTestCommand() {
        let command: [UInt8] = [0x12, 0x54]
        sendCommand(command)
    }
    
    func sendCommand(_ command: [UInt8], withResponse callback: (([UInt8]) -> Void)? = nil) {
        guard isConnected else {
            showAlert(message: "Printer not connected, please connect first")
            return
        }
        
        let data = Data(command)
        connection?.send(content: data, completion: .contentProcessed { [weak self] error in
            if let error = error {
                DispatchQueue.main.async {
                    self?.showAlert(message: "Failed to send command: \(error.localizedDescription)")
                }
            }
        })
    }
    
    func sendCommandWithResponse(_ command: [UInt8], completion: @escaping (Data?) -> Void) {
        guard isConnected else {
            showAlert(message: "打印机未连接，请先连接打印机")
            completion(nil)
            return
        }
        
        let data = Data(command)
        connection?.send(content: data, completion: .contentProcessed { error in
            if let error = error {
                print("发送命令失败: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.showAlert(message: "发送命令失败: \(error.localizedDescription)")
                }
                completion(nil)
                return
            }
            
            self.connection?.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, error in
                if let error = error {
                    print("接收响应失败: \(error.localizedDescription)")
                    DispatchQueue.main.async {
                        self.showAlert(message: "接收响应失败: \(error.localizedDescription)")
                    }
                    completion(nil)
                    return
                }
                
                completion(data)
            }
        })
    }
    
    private func showAlert(message: String) {
        DispatchQueue.main.async {
            self.alertMessage = message
            self.showAlert = true
        }
    }
} 
import Foundation
import Network

/// Lightweight HTTP server using NWListener to receive Claude Code hook events.
final class HookHTTPServer: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.claudebar.httpserver", qos: .userInitiated)
    private var onEvent: ((HookEvent) -> Void)?
    private(set) var port: UInt16 = Constants.defaultPort
    private(set) var isRunning = false

    func start(preferredPort: UInt16 = Constants.defaultPort, onEvent: @escaping (HookEvent) -> Void) {
        self.onEvent = onEvent

        // Try ports in range
        for candidatePort in Constants.portRange {
            if candidatePort < preferredPort { continue }
            do {
                let params = NWParameters.tcp
                params.allowLocalEndpointReuse = true

                let nwListener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: candidatePort)!)
                nwListener.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready:
                        self?.port = candidatePort
                        self?.isRunning = true
                    case .failed(let error):
                        print("[HookHTTPServer] Listener failed: \(error)")
                        self?.isRunning = false
                    case .cancelled:
                        self?.isRunning = false
                    default:
                        break
                    }
                }
                nwListener.newConnectionHandler = { [weak self] connection in
                    self?.handleConnection(connection)
                }
                nwListener.start(queue: queue)
                self.listener = nwListener
                self.port = candidatePort
                return
            } catch {
                continue
            }
        }
        print("[HookHTTPServer] Failed to bind on any port in range \(Constants.portRange)")
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.stateUpdateHandler = { state in
            if case .failed(let error) = state {
                print("[HookHTTPServer] Connection failed: \(error)")
                connection.cancel()
            }
        }
        connection.start(queue: queue)
        receiveHTTPRequest(connection)
    }

    private func receiveHTTPRequest(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            if let error = error {
                print("[HookHTTPServer] Receive error: \(error)")
                connection.cancel()
                return
            }

            if let data = data, !data.isEmpty {
                self?.processHTTPData(data, connection: connection)
            }

            if isComplete {
                connection.cancel()
            }
        }
    }

    private func processHTTPData(_ data: Data, connection: NWConnection) {
        guard let raw = String(data: data, encoding: .utf8) else {
            sendResponse(connection: connection, status: 400)
            return
        }

        // Extract HTTP body (after double CRLF)
        guard let bodyRange = raw.range(of: "\r\n\r\n") else {
            sendResponse(connection: connection, status: 400)
            return
        }

        let body = String(raw[bodyRange.upperBound...])

        guard !body.isEmpty, let bodyData = body.data(using: .utf8) else {
            sendResponse(connection: connection, status: 200)
            return
        }

        // Decode the hook event
        do {
            let decoder = JSONDecoder()
            let event = try decoder.decode(HookEvent.self, from: bodyData)
            DispatchQueue.main.async { [weak self] in
                self?.onEvent?(event)
            }
        } catch {
            print("[HookHTTPServer] JSON decode error: \(error)")
        }

        // Always return 200 OK -- never block Claude
        sendResponse(connection: connection, status: 200)
    }

    private func sendResponse(connection: NWConnection, status: Int) {
        let statusText = status == 200 ? "OK" : "Bad Request"
        let body = "{}"
        let response = "HTTP/1.1 \(status) \(statusText)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n\(body)"
        let responseData = response.data(using: .utf8) ?? Data()

        connection.send(content: responseData, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

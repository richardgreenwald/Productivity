import Foundation
import Network

/// A minimal HTTP server that serves ICS calendar data on a local port.
/// Users can subscribe to this URL in Outlook or other calendar apps.
@MainActor
final class CalendarServer: ObservableObject {
    @Published var isRunning = false
    @Published var port: UInt16 = 8042

    var subscriptionURL: String {
        "http://localhost:\(port)/jeeves-tasks.ics"
    }

    private var listener: NWListener?
    private weak var store: TaskStore?

    func start(store: TaskStore) {
        self.store = store
        do {
            let params = NWParameters.tcp
            listener = try NWListener(using: params, on: NWEndpoint.Port(integerLiteral: port))

            listener?.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    switch state {
                    case .ready:
                        self?.isRunning = true
                        print("[CalendarServer] Listening on port \(self?.port ?? 0)")
                    case .failed(let error):
                        print("[CalendarServer] Failed: \(error)")
                        self?.isRunning = false
                    case .cancelled:
                        self?.isRunning = false
                    default:
                        break
                    }
                }
            }

            listener?.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }

            listener?.start(queue: .global(qos: .userInitiated))
        } catch {
            print("[CalendarServer] Failed to start: \(error)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))

        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, error in
            if let data = data, let request = String(data: data, encoding: .utf8) {
                Task { @MainActor [weak self] in
                    self?.processRequest(request, connection: connection)
                }
            } else if let error = error {
                print("[CalendarServer] Receive error: \(error)")
                connection.cancel()
            }
        }
    }

    private func processRequest(_ request: String, connection: NWConnection) {
        // Parse the request line
        let lines = request.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendErrorResponse(connection: connection, code: 400, message: "Bad Request")
            return
        }

        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else {
            sendErrorResponse(connection: connection, code: 400, message: "Bad Request")
            return
        }

        let method = parts[0]
        let path = parts[1]

        guard method == "GET" else {
            sendErrorResponse(connection: connection, code: 405, message: "Method Not Allowed")
            return
        }

        if path == "/jeeves-tasks.ics" || path == "/" {
            serveICS(connection: connection)
        } else {
            sendErrorResponse(connection: connection, code: 404, message: "Not Found")
        }
    }

    private func serveICS(connection: NWConnection) {
        let tasks = store?.tasks ?? []
        let icsContent = ICSExporter.generateICS(tasks: tasks)
        let body = icsContent.data(using: .utf8) ?? Data()

        let headers = [
            "HTTP/1.1 200 OK",
            "Content-Type: text/calendar; charset=utf-8",
            "Content-Disposition: attachment; filename=\"jeeves-tasks.ics\"",
            "Content-Length: \(body.count)",
            "Cache-Control: no-cache",
            "Connection: close",
            ""
        ].joined(separator: "\r\n")

        var responseData = Data(headers.utf8)
        responseData.append(Data("\r\n".utf8))
        responseData.append(body)

        connection.send(content: responseData, completion: .contentProcessed { error in
            if let error = error {
                print("[CalendarServer] Send error: \(error)")
            }
            connection.cancel()
        })
    }

    private func sendErrorResponse(connection: NWConnection, code: Int, message: String) {
        let body = "<html><body><h1>\(code) \(message)</h1></body></html>"
        let bodyData = Data(body.utf8)

        let headers = [
            "HTTP/1.1 \(code) \(message)",
            "Content-Type: text/html",
            "Content-Length: \(bodyData.count)",
            "Connection: close",
            ""
        ].joined(separator: "\r\n")

        var responseData = Data(headers.utf8)
        responseData.append(Data("\r\n".utf8))
        responseData.append(bodyData)

        connection.send(content: responseData, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

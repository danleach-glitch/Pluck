// Minimal App Store Connect API client. Reads ASC_KEY_ID, ASC_ISSUER_ID and
// ASC_KEY_PATH from the environment.
//   swift tools/asc.swift GET /v1/bundleIds?filter[identifier]=com.example
//   swift tools/asc.swift POST /v1/profiles < body.json
import CryptoKit
import Foundation

let env = ProcessInfo.processInfo.environment
guard let keyID = env["ASC_KEY_ID"], let issuer = env["ASC_ISSUER_ID"], let keyPath = env["ASC_KEY_PATH"] else {
    FileHandle.standardError.write("Set ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH\n".data(using: .utf8)!); exit(1)
}
let args = CommandLine.arguments
guard args.count == 3 else { FileHandle.standardError.write("usage: METHOD /v1/path\n".data(using: .utf8)!); exit(1) }

func b64url(_ d: Data) -> String {
    d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}
let pem = try! String(contentsOfFile: (keyPath as NSString).expandingTildeInPath, encoding: .utf8)
let key = try! P256.Signing.PrivateKey(pemRepresentation: pem)
let header = b64url(try! JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"]))
let now = Int(Date().timeIntervalSince1970)
let claims = b64url(try! JSONSerialization.data(withJSONObject: ["iss": issuer, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"]))
let signature = b64url(try! key.signature(for: Data("\(header).\(claims)".utf8)).rawRepresentation)

var req = URLRequest(url: URL(string: "https://api.appstoreconnect.apple.com" + args[2])!)
req.httpMethod = args[1]
req.setValue("Bearer \(header).\(claims).\(signature)", forHTTPHeaderField: "Authorization")
if args[1] != "GET" && args[1] != "DELETE" {
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = FileHandle.standardInput.readDataToEndOfFile()
}
let sem = DispatchSemaphore(value: 0)
var code = 0
URLSession.shared.dataTask(with: req) { data, resp, err in
    code = (resp as? HTTPURLResponse)?.statusCode ?? 0
    if let data { FileHandle.standardOutput.write(data) }
    if let err { FileHandle.standardError.write("\(err)\n".data(using: .utf8)!) }
    sem.signal()
}.resume()
sem.wait()
exit(code >= 200 && code < 300 ? 0 : 1)

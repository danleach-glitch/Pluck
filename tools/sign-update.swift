// Ed25519 signing for Sparkle updates, with CryptoKit.
//   swift tools/sign-update.swift keygen <private-key-file>   prints the public key for SUPublicEDKey
//   swift tools/sign-update.swift sign <private-key-file> <archive>   prints sparkle:edSignature
import CryptoKit
import Foundation

let args = CommandLine.arguments
func fail(_ msg: String) -> Never { FileHandle.standardError.write((msg + "\n").data(using: .utf8)!); exit(1) }
guard args.count >= 3 else { fail("usage: keygen <file> | sign <file> <archive>") }
let keyURL = URL(fileURLWithPath: (args[2] as NSString).expandingTildeInPath)

switch args[1] {
case "keygen":
    guard !FileManager.default.fileExists(atPath: keyURL.path) else { fail("\(keyURL.path) already exists") }
    let key = Curve25519.Signing.PrivateKey()
    FileManager.default.createFile(atPath: keyURL.path, contents: Data(key.rawRepresentation.base64EncodedString().utf8),
                                   attributes: [.posixPermissions: 0o600])
    print(key.publicKey.rawRepresentation.base64EncodedString())
case "sign":
    guard args.count == 4 else { fail("usage: sign <file> <archive>") }
    guard let b64 = try? String(contentsOf: keyURL, encoding: .utf8),
          let raw = Data(base64Encoded: b64.trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { fail("can't read key \(keyURL.path)") }
    let data = try! Data(contentsOf: URL(fileURLWithPath: args[3]))
    print(try! key.signature(for: data).base64EncodedString())
default: fail("unknown command \(args[1])")
}

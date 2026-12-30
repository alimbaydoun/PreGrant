import Foundation
import CryptoKit

guard CommandLine.arguments.count == 2 else { print("Usage: swift Tools/Verify.swift image.dmg"); exit(2) }
let image = URL(fileURLWithPath: CommandLine.arguments[1])
let plist = try Data(contentsOf: URL(fileURLWithPath: "Resources/Info.plist"))
let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
let record = try String(contentsOf: image.appendingPathExtension("sig"), encoding: .utf8)
guard let encoded = info?["SUPublicEDKey"] as? String, let raw = Data(base64Encoded: encoded),
      let signature = Data(base64Encoded: record.trimmingCharacters(in: .whitespacesAndNewlines)),
      try Curve25519.Signing.PublicKey(rawRepresentation: raw).isValidSignature(signature, for: Data(contentsOf: image))
else {
    print("Signature verification failed")
    exit(1)
}
print("Verified PreGrant signature for", image.lastPathComponent)

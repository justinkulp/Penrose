// Verify the Sparkle 2.11 feed and ZIP using only the public key embedded in Penrose.
// This runs at release time. Penrose itself uses Sparkle's built-in verification.
import Foundation
import CryptoKit

func fail(_ message: String) -> Never {
    fputs("\(message)\n", stderr)
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 4, let rawKey = Data(base64Encoded: args[1]) else {
    fail("Usage: swift Scripts/VerifyUpdate.swift PUBLIC_KEY appcast.xml UPDATE.zip")
}

do {
    let key = try Curve25519.Signing.PublicKey(rawRepresentation: rawKey)
    let feed = try Data(contentsOf: URL(fileURLWithPath: args[2]))
    // Sparkle signs every byte before the final signature comment, including whitespace.
    let marker = Data("<!-- sparkle-signatures:\n".utf8)
    guard let range = feed.range(of: marker, options: .backwards) else {
        fail("Missing feed signature.")
    }
    let content = feed.prefix(upTo: range.lowerBound)
    let lines = String(decoding: feed[range.upperBound...], as: UTF8.self)
        .trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
    let field = "edSignature: "
    guard lines.count == 3, lines[2] == "-->", lines[1] == "length: \(content.count)",
          lines[0].hasPrefix(field),
          let signature = Data(base64Encoded: String(lines[0].dropFirst(field.count))),
          key.isValidSignature(signature, for: content) else {
        fail("Invalid feed signature or content length.")
    }

    let xml = try XMLDocument(data: content, options: [.nodeLoadExternalEntitiesNever])
    let items = try xml.nodes(forXPath: "/rss/channel/item/enclosure")
    let archive = try Data(contentsOf: URL(fileURLWithPath: args[3]))
    guard items.count == 1, let enclosure = items.first as? XMLElement,
          let encoded = enclosure.attribute(forLocalName: "edSignature",
              uri: "http://www.andymatuschak.org/xml-namespaces/sparkle")?.stringValue,
          let archiveSignature = Data(base64Encoded: encoded),
          key.isValidSignature(archiveSignature, for: archive),
          enclosure.attribute(forName: "length")?.stringValue == String(archive.count) else {
        fail("Invalid ZIP signature or length.")
    }
    print("Verified signed Sparkle feed and ZIP with the public key.")
} catch {
    fail("Update verification failed: \(error)")
}

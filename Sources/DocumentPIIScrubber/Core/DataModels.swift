import Foundation
import CoreGraphics

// MARK: - Shared Data Models

/// Represents a detected PII hit with its location and replacement token
public struct PiiHit {
    public let range: NSRange
    public let tag: String
    public let original: String
    public let token: String
    public let boxes: [CGRect]  // in page bounds coordinates

    public init(range: NSRange, tag: String, original: String, token: String, boxes: [CGRect]) {
        self.range = range
        self.tag = tag
        self.original = original
        self.token = token
        self.boxes = boxes
    }
}

/// Configuration options for the document scrubber
public struct ScrubberConfiguration {
    public let dpi: CGFloat
    public let redactionColor: Any
    public let tokenColor: Any
    public let tokenFontSize: CGFloat?
    public let tokenPrefix: String?
    public let includeStyleInTokens: Bool

    public init(
        dpi: CGFloat = 144,
        redactionColor: Any? = nil,
        tokenColor: Any? = nil,
        tokenFontSize: CGFloat? = nil,
        tokenPrefix: String? = "PII",
        includeStyleInTokens: Bool = true
    ) {
        self.dpi = dpi
        #if canImport(UIKit)
            self.redactionColor = redactionColor ?? UIColor.black
            self.tokenColor = tokenColor ?? UIColor.white
        #elseif canImport(AppKit)
            self.redactionColor = redactionColor ?? NSColor.black
            self.tokenColor = tokenColor ?? NSColor.white
        #endif
        self.tokenFontSize = tokenFontSize
        self.tokenPrefix = tokenPrefix
        self.includeStyleInTokens = includeStyleInTokens
    }
}

/// Result of document scrubbing operation
public struct ScrubResult {
    public let outputURL: URL
    public let tokenMap: [String: String]
    public let pageCount: Int
    public let piiCount: Int

    public init(outputURL: URL, tokenMap: [String: String], pageCount: Int, piiCount: Int) {
        self.outputURL = outputURL
        self.tokenMap = tokenMap
        self.pageCount = pageCount
        self.piiCount = piiCount
    }
}

// MARK: - Error Types

public enum DocumentPIIScrubberError: Error, LocalizedError {
    case unableToOpenDocument
    case unableToCreateOutputDocument
    case invalidPageBounds
    case renderingFailed
    case unsupportedFormat

    public var errorDescription: String? {
        switch self {
        case .unableToOpenDocument:
            return "Unable to open the input document file"
        case .unableToCreateOutputDocument:
            return "Unable to create the output document file"
        case .invalidPageBounds:
            return "Invalid page bounds detected"
        case .renderingFailed:
            return "Failed to render document page"
        case .unsupportedFormat:
            return "Unsupported document format"
        }
    }
}

// MARK: - Platform Types

#if canImport(UIKit)
    import UIKit
    public typealias PlatformColor = UIColor
    public typealias PlatformFont = UIFont
    public typealias PlatformImage = UIImage
#elseif canImport(AppKit)
    import AppKit
    public typealias PlatformColor = NSColor
    public typealias PlatformFont = NSFont
    public typealias PlatformImage = NSImage
#endif

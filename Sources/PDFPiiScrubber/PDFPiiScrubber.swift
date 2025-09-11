import Foundation
import NaturalLanguage
import PDFKit
import Vision

#if canImport(UIKit)
    import UIKit
    typealias PlatformColor = UIColor
    typealias PlatformFont = UIFont
    typealias PlatformImage = UIImage
#elseif canImport(AppKit)
    import AppKit
    typealias PlatformColor = NSColor
    typealias PlatformFont = NSFont
    typealias PlatformImage = NSImage
#endif

// MARK: - Data Models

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

/// Configuration options for the PDF scrubber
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

/// Result of PDF scrubbing operation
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

// MARK: - Main PDF PII Scrubber

/// A comprehensive PDF PII scrubber that detects, redacts, and tokenizes personally identifiable information
public final class PDFPiiScrubber {

    // MARK: - Properties

    /// User-defined dictionary for custom PII detection (names, employers, cities, etc.)
    public var userDictionary: [String] = []

    /// Token mapping: token -> original text (keep locally only)
    private(set) public var tokenMap: [String: String] = [:]

    /// Style mapping for each tag: [tag: [normalizedKey: [styleLetter: originalText]]]
    private var styleMaps: [String: [String: [String: String]]] = [:]
    
    /// Word number assignments for each tag: [tag: [normalizedKey: wordNumber]]
    private var wordNumbers: [String: [String: Int]] = [:]
    
    /// Counter for next word number per tag: [tag: nextWordNumber]
    private var wordCounters: [String: Int] = [:]
    
    /// Detailed PII mappings for export
    internal var detailedMappings: [PIIMapping] = []
    
    /// Current document metadata for export
    private var currentDocumentMetadata: DocumentMetadata?

    /// Configuration for the scrubber
    public var configuration: ScrubberConfiguration

    // MARK: - Initialization

    public init(configuration: ScrubberConfiguration = ScrubberConfiguration()) {
        self.configuration = configuration
    }

    // MARK: - Public API

    /// Scrub a PDF file, removing PII and replacing with tokens
    /// - Parameters:
    ///   - inputURL: URL of the input PDF file
    ///   - outputURL: URL where the scrubbed PDF will be saved
    /// - Returns: ScrubResult containing output URL, token map, and statistics
    /// - Throws: Error if scrubbing fails
    public func scrub(inputURL: URL, outputURL: URL) throws -> ScrubResult {
        // Extract file metadata
        let fileAttributes = try? FileManager.default.attributesOfItem(atPath: inputURL.path)
        let fileSize = fileAttributes?[.size] as? Int64
        
        guard let doc = PDFDocument(url: inputURL) else {
            throw PDFPiiScrubberError.unableToOpenPDF
        }

        // Set document metadata for export
        let metadata = DocumentMetadata(
            fileName: inputURL.lastPathComponent,
            pageCount: doc.pageCount,
            processedDate: Date(),
            fileSize: fileSize
        )
        setDocumentMetadata(metadata)

        // Reset state for new document
        tokenMap.removeAll()
        styleMaps.removeAll()
        detailedMappings.removeAll()

        let pageCount = doc.pageCount
        var totalPiiCount = 0
        var pageImages: [(image: PlatformImage, boxes: [PiiHit], pageBounds: CGRect)] = []

        // Process each page
        for i in 0..<pageCount {
            guard let page = doc.page(at: i) else { continue }
            let pageBounds = page.bounds(for: .mediaBox)

            // 1) Detect PII on this page with tracking
            let hits = detectPiiWithTracking(on: page, pageNumber: i)
            totalPiiCount += hits.count

            // 2) Render page to image (rasterize so original text is gone)
            let scale = configuration.dpi / 72.0
            let renderSize = CGSize(
                width: pageBounds.width * scale, height: pageBounds.height * scale)
            let image = renderPageToImage(page: page, size: renderSize, scale: scale)

            pageImages.append((image, hits, pageBounds))
        }

        // 3) Write a new PDF with redactions and token text
        try createScrubbedPDF(from: pageImages, outputURL: outputURL)

        return ScrubResult(
            outputURL: outputURL,
            tokenMap: tokenMap,
            pageCount: pageCount,
            piiCount: totalPiiCount
        )
    }

    /// Rehydrate text by replacing tokens with original PII
    /// - Parameters:
    ///   - text: Text containing tokens to be replaced
    ///   - tokenMap: Optional custom token map (uses internal map if nil)
    /// - Returns: Text with tokens replaced by original PII
    public func rehydrate(text: String, tokenMap: [String: String]? = nil) -> String {
        let map = tokenMap ?? self.tokenMap
        var result = text

        for (token, original) in map {
            result = result.replacingOccurrences(of: token, with: original)
        }

        return result
    }

    /// Clear all stored token mappings and reset counters
    public func reset() {
        tokenMap.removeAll()
        styleMaps.removeAll()
        wordNumbers.removeAll()
        wordCounters.removeAll()
        detailedMappings.removeAll()
        currentDocumentMetadata = nil
    }

    // MARK: - PII Detection

    private func detectPii(on page: PDFPage) -> [PiiHit] {
        // Try selectable text first
        if let text = page.string, !text.isEmpty {
            return detectPiiInText(text, page: page)
        }

        // Fallback to Vision for scanned PDFs
        return detectPiiInScannedPage(page)
    }
    
    /// Enhanced PII detection with export tracking
    private func detectPiiWithTracking(on page: PDFPage, pageNumber: Int) -> [PiiHit] {
        // Try selectable text first
        if let text = page.string, !text.isEmpty {
            return detectPiiInTextWithTracking(text, page: page, pageNumber: pageNumber)
        }

        // Fallback to Vision for scanned PDFs (tracking placeholder)
        return detectPiiInScannedPage(page) // TODO: Add tracking support for Vision
    }

    private func detectPiiInText(_ text: String, page: PDFPage) -> [PiiHit] {
        let ns = text as NSString
        var ranges: [(NSRange, String, String)] = []

        // Detect emails, phones, URLs, addresses using NSDataDetector
        if let detector = try? NSDataDetector(
            types:
                NSTextCheckingResult.CheckingType.link.rawValue
                | NSTextCheckingResult.CheckingType.phoneNumber.rawValue
                | NSTextCheckingResult.CheckingType.address.rawValue)
        {

            detector.enumerateMatches(
                in: text, options: [], range: NSRange(location: 0, length: ns.length)
            ) { match, _, _ in
                guard let match = match else { return }
                let original = ns.substring(with: match.range)
                let tag: String

                switch match.resultType {
                case .phoneNumber: tag = "PHONE"
                case .address: tag = "ADDRESS"
                case .link:
                    tag = original.contains("@") || original.contains("mailto:") ? "EMAIL" : "URL"
                default: tag = "MISC"
                }

                ranges.append((match.range, tag, original))
            }
        }

        // Additional email regex (fallback)
        let emailPattern = "[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}"
        if let emailRegex = try? NSRegularExpression(
            pattern: emailPattern, options: [.caseInsensitive])
        {
            emailRegex.enumerateMatches(
                in: text, options: [], range: NSRange(location: 0, length: ns.length)
            ) { match, _, _ in
                guard let match = match else { return }
                let original = ns.substring(with: match.range)
                ranges.append((match.range, "EMAIL", original))
            }
        }

        // NER for names, organizations, places
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
            options: [.omitPunctuation, .omitWhitespace, .joinNames]
        ) { tag, range in
            guard let tag = tag else { return true }
            let original = String(text[range])
            let nsRange = NSRange(range, in: text)

            switch tag {
            case .personalName: ranges.append((nsRange, "NAME", original))
            case .organizationName: ranges.append((nsRange, "ORG", original))
            case .placeName: ranges.append((nsRange, "PLACE", original))
            default: break
            }

            return true
        }

        // User dictionary matching
        for needle in userDictionary where !needle.isEmpty {
            let pattern = NSRegularExpression.escapedPattern(for: needle)
            if let regex = try? NSRegularExpression(
                pattern: "\\b\(pattern)\\b", options: [.caseInsensitive])
            {
                regex.enumerateMatches(
                    in: text, options: [], range: NSRange(location: 0, length: ns.length)
                ) { match, _, _ in
                    guard let match = match else { return }
                    let original = ns.substring(with: match.range)
                    ranges.append((match.range, "USER", original))
                }
            }
        }

        // Merge overlapping ranges (prefer longer matches)
        let mergedRanges = mergeOverlappingRanges(ranges)

        // Convert to PiiHit with bounding boxes and tokens
        var hits: [PiiHit] = []
        for (range, tag, original) in mergedRanges {
            guard let selection = page.selection(for: range) else { continue }
            let selectionsByLine = selection.selectionsByLine()
            let boxes = selectionsByLine.compactMap {
                $0.bounds(for: page) != .null ? $0.bounds(for: page) : nil
            }

            let token = makeToken(for: tag, original: original)
            hits.append(
                PiiHit(range: range, tag: tag, original: original, token: token, boxes: boxes))
        }

        return hits
    }
    
    /// Enhanced text PII detection with tracking
    private func detectPiiInTextWithTracking(_ text: String, page: PDFPage, pageNumber: Int) -> [PiiHit] {
        let ns = text as NSString
        var ranges: [(NSRange, String, String, PIIDetectionMethod)] = []

        // Detect emails, phones, URLs, addresses using NSDataDetector
        if let detector = try? NSDataDetector(
            types:
                NSTextCheckingResult.CheckingType.link.rawValue
                | NSTextCheckingResult.CheckingType.phoneNumber.rawValue
                | NSTextCheckingResult.CheckingType.address.rawValue)
        {
            detector.enumerateMatches(
                in: text, options: [], range: NSRange(location: 0, length: ns.length)
            ) { match, _, _ in
                guard let match = match else { return }
                let original = ns.substring(with: match.range)
                let tag: String

                switch match.resultType {
                case .phoneNumber: tag = "PHONE"
                case .address: tag = "ADDRESS"
                case .link:
                    tag = original.contains("@") || original.contains("mailto:") ? "EMAIL" : "URL"
                default: tag = "MISC"
                }

                ranges.append((match.range, tag, original, .dataDetector))
            }
        }

        // Additional email regex (fallback)
        let emailPattern = "[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}"
        if let emailRegex = try? NSRegularExpression(
            pattern: emailPattern, options: [.caseInsensitive])
        {
            emailRegex.enumerateMatches(
                in: text, options: [], range: NSRange(location: 0, length: ns.length)
            ) { match, _, _ in
                guard let match = match else { return }
                let original = ns.substring(with: match.range)
                ranges.append((match.range, "EMAIL", original, .regex))
            }
        }

        // NER for names, organizations, places
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
            options: [.omitPunctuation, .omitWhitespace, .joinNames]
        ) { tag, range in
            guard let tag = tag else { return true }
            let original = String(text[range])
            let nsRange = NSRange(range, in: text)

            switch tag {
            case .personalName: ranges.append((nsRange, "NAME", original, .naturalLanguage))
            case .organizationName: ranges.append((nsRange, "ORG", original, .naturalLanguage))
            case .placeName: ranges.append((nsRange, "PLACE", original, .naturalLanguage))
            default: break
            }

            return true
        }

        // User dictionary matching
        for needle in userDictionary where !needle.isEmpty {
            let pattern = NSRegularExpression.escapedPattern(for: needle)
            if let regex = try? NSRegularExpression(
                pattern: "\\b\(pattern)\\b", options: [.caseInsensitive])
            {
                regex.enumerateMatches(
                    in: text, options: [], range: NSRange(location: 0, length: ns.length)
                ) { match, _, _ in
                    guard let match = match else { return }
                    let original = ns.substring(with: match.range)
                    ranges.append((match.range, "USER", original, .userDictionary))
                }
            }
        }

        // Merge overlapping ranges (prefer longer matches)
        let mergedRanges = mergeOverlappingRangesWithTracking(ranges)

        // Convert to PiiHit with bounding boxes and tokens, track for export
        var hits: [PiiHit] = []
        for (range, tag, original, detectionMethod) in mergedRanges {
            guard let selection = page.selection(for: range) else { continue }
            let selectionsByLine = selection.selectionsByLine()
            let boxes = selectionsByLine.compactMap {
                $0.bounds(for: page) != .null ? $0.bounds(for: page) : nil
            }

            let token = makeToken(for: tag, original: original)
            let hit = PiiHit(range: range, tag: tag, original: original, token: token, boxes: boxes)
            
            // Track for export
            trackPIIDetection(hit: hit, pageNumber: pageNumber, detectionMethod: detectionMethod)
            
            hits.append(hit)
        }

        return hits
    }
    
    /// Enhanced range merging with detection method tracking
    private func mergeOverlappingRangesWithTracking(_ ranges: [(NSRange, String, String, PIIDetectionMethod)]) -> [(NSRange, String, String, PIIDetectionMethod)] {
        // Sort by location, then by length (longer first for same location)
        let sorted = ranges.sorted { a, b in
            if a.0.location == b.0.location {
                return a.0.length > b.0.length
            }
            return a.0.location < b.0.location
        }

        var merged: [(NSRange, String, String, PIIDetectionMethod)] = []
        var last: (NSRange, String, String, PIIDetectionMethod)?

        for range in sorted {
            if let lastRange = last, NSIntersectionRange(lastRange.0, range.0).length > 0 {
                // Overlapping - prefer longer match
                if range.0.length > lastRange.0.length {
                    last = range
                }
            } else {
                if let lastRange = last {
                    merged.append(lastRange)
                }
                last = range
            }
        }

        if let lastRange = last {
            merged.append(lastRange)
        }

        return merged
    }

    private func detectPiiInScannedPage(_ page: PDFPage) -> [PiiHit] {
        // For scanned PDFs, we would use Vision framework
        // This is a simplified implementation - in practice, you'd need to:
        // 1. Convert page to image
        // 2. Use VNRecognizeTextRequest to get text and bounding boxes
        // 3. Run PII detection on the recognized text
        // 4. Map back to page coordinates

        // For now, return empty array
        // TODO: Implement Vision-based detection for scanned PDFs
        return []
    }

    private func mergeOverlappingRanges(_ ranges: [(NSRange, String, String)]) -> [(
        NSRange, String, String
    )] {
        // Sort by location, then by length (longer first for same location)
        let sorted = ranges.sorted { a, b in
            if a.0.location == b.0.location {
                return a.0.length > b.0.length
            }
            return a.0.location < b.0.location
        }

        var merged: [(NSRange, String, String)] = []
        var last: (NSRange, String, String)?

        for range in sorted {
            if let lastRange = last, NSIntersectionRange(lastRange.0, range.0).length > 0 {
                // Overlapping - prefer longer match
                if range.0.length > lastRange.0.length {
                    last = range
                }
            } else {
                if let lastRange = last {
                    merged.append(lastRange)
                }
                last = range
            }
        }

        if let lastRange = last {
            merged.append(lastRange)
        }

        return merged
    }

    // MARK: - Token Generation

    internal func makeToken(for tag: String, original: String) -> String {
        // Initialize maps for this tag if needed
        if styleMaps[tag] == nil {
            styleMaps[tag] = [:]
            wordNumbers[tag] = [:]
            wordCounters[tag] = 0
        }
        
        let normalizedKey = original.lowercased()
        
        // Get or assign word number using direct map access
        let wordNumber: Int
        if let existingWordNumber = wordNumbers[tag]![normalizedKey] {
            // Existing word - use stored number
            wordNumber = existingWordNumber
        } else {
            // New word - assign next number and store it
            wordCounters[tag]! += 1
            wordNumber = wordCounters[tag]!
            wordNumbers[tag]![normalizedKey] = wordNumber
            styleMaps[tag]![normalizedKey] = [:]
        }
        
        // Get the style letter
        let styleSuffix = configuration.includeStyleInTokens ? detectStyle(for: original, tag: tag, normalizedKey: normalizedKey) : ""
        
        // Build token
        let prefix = configuration.tokenPrefix != nil ? "\(configuration.tokenPrefix!):" : ""
        let token = "[[\(prefix)\(tag)_\(wordNumber)\(styleSuffix)]]"
        
        // Store the mapping
        tokenMap[token] = original
        return token
    }

    /// Detect the style of text and return appropriate suffix using normalized mapping
    private func detectStyle(for text: String, tag: String, normalizedKey: String) -> String {
        // Check if this exact text style already exists
        for (styleLetter, existingText) in styleMaps[tag]![normalizedKey]! {
            if existingText == text {
                return styleLetter
            }
        }

        // Create new style letter for this text variation
        let nextStyleLetter = String(UnicodeScalar(65 + styleMaps[tag]![normalizedKey]!.count)!)
        styleMaps[tag]![normalizedKey]![nextStyleLetter] = text

        return nextStyleLetter
    }

    // MARK: - PDF Rendering and Creation

    private func renderPageToImage(page: PDFPage, size: CGSize, scale: CGFloat) -> PlatformImage {
        #if canImport(UIKit)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.0
            let renderer = UIGraphicsImageRenderer(size: size, format: format)

            return renderer.image { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))

                guard let cgContext = UIGraphicsGetCurrentContext() else { return }
                cgContext.saveGState()
                cgContext.scaleBy(x: scale, y: scale)

                let bounds = page.bounds(for: .mediaBox)
                cgContext.translateBy(x: 0, y: bounds.height)
                cgContext.scaleBy(x: 1, y: -1)
                page.draw(with: .mediaBox, to: cgContext)
                cgContext.restoreGState()
            }
        #elseif canImport(AppKit)
            let image = NSImage(size: size)
            image.lockFocus()

            NSColor.white.setFill()
            NSRect(origin: .zero, size: size).fill()

            guard let cgContext = NSGraphicsContext.current?.cgContext else {
                image.unlockFocus()
                return image
            }

            cgContext.saveGState()
            cgContext.scaleBy(x: scale, y: scale)

            let bounds = page.bounds(for: .mediaBox)
            cgContext.translateBy(x: 0, y: bounds.height)
            cgContext.scaleBy(x: 1, y: -1)
            page.draw(with: .mediaBox, to: cgContext)
            cgContext.restoreGState()

            image.unlockFocus()
            return image
        #endif
    }

    private func createScrubbedPDF(
        from pageImages: [(image: PlatformImage, boxes: [PiiHit], pageBounds: CGRect)],
        outputURL: URL
    ) throws {
        #if canImport(UIKit)
            let pdfMeta = [kCGPDFContextTitle: "Scrubbed PDF"] as CFDictionary

            UIGraphicsBeginPDFContextToFile(outputURL.path, .zero, pdfMeta as? [String: Any])
            defer { UIGraphicsEndPDFContext() }

            for entry in pageImages {
                UIGraphicsBeginPDFPageWithInfo(entry.pageBounds, nil)
                guard let context = UIGraphicsGetCurrentContext() else { continue }

                // Draw rasterized original page
                let image = entry.image
                context.saveGState()
                context.translateBy(x: 0, y: entry.pageBounds.height)
                context.scaleBy(x: 1, y: -1)
                context.draw(image.cgImage!, in: entry.pageBounds)
                context.restoreGState()

                // Draw redaction boxes and tokens
                for hit in entry.boxes {
                    for box in hit.boxes {
                        // Draw opaque redaction box
                        (configuration.redactionColor as! UIColor).setFill()
                        context.fill(box)

                        // Draw token text
                        drawToken(hit.token, in: box, context: context)
                    }
                }
            }
        #elseif canImport(AppKit)
            // macOS PDF creation using Core Graphics - write directly to file
            // Use the bounds of the first page as default, or standard letter size
            let defaultSize = pageImages.first?.pageBounds.size ?? CGSize(width: 612, height: 792)
            var mediaBox = CGRect(origin: .zero, size: defaultSize)
            
            guard let pdfContext = CGContext(outputURL as CFURL, mediaBox: &mediaBox, nil) else {
                throw PDFPiiScrubberError.renderingFailed
            }
            
            for entry in pageImages {
                pdfContext.beginPDFPage(nil)
                
                // Draw rasterized original page
                let image = entry.image
                pdfContext.saveGState()
                pdfContext.translateBy(x: 0, y: entry.pageBounds.height)
                pdfContext.scaleBy(x: 1, y: -1)
                
                // Convert NSImage to CGImage for drawing
                if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    pdfContext.draw(cgImage, in: entry.pageBounds)
                }
                pdfContext.restoreGState()
                
                // Draw redaction boxes and tokens
                for hit in entry.boxes {
                    for box in hit.boxes {
                        // Draw opaque redaction box
                        pdfContext.setFillColor((configuration.redactionColor as! NSColor).cgColor)
                        pdfContext.fill(box)
                        
                        // Draw token text
                        drawToken(hit.token, in: box, context: pdfContext)
                    }
                }
                
                pdfContext.endPDFPage()
            }
            
            pdfContext.closePDF()
        #endif
    }

    private func drawToken(_ token: String, in box: CGRect, context: CGContext) {
        let fontSize = configuration.tokenFontSize ?? max(8, box.height * 0.5)
        let font = PlatformFont.systemFont(ofSize: fontSize)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center

        #if canImport(UIKit)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: configuration.tokenColor as! UIColor,
                .paragraphStyle: paragraphStyle,
            ]
        #elseif canImport(AppKit)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: configuration.tokenColor as! NSColor,
                .paragraphStyle: paragraphStyle,
            ]
        #endif

        let insetBox = box.insetBy(dx: 2, dy: 2)
        token.draw(in: insetBox, withAttributes: attributes)
    }
}

// MARK: - Error Types

public enum PDFPiiScrubberError: Error, LocalizedError {
    case unableToOpenPDF
    case unableToCreateOutputPDF
    case invalidPageBounds
    case renderingFailed

    public var errorDescription: String? {
        switch self {
        case .unableToOpenPDF:
            return "Unable to open the input PDF file"
        case .unableToCreateOutputPDF:
            return "Unable to create the output PDF file"
        case .invalidPageBounds:
            return "Invalid page bounds detected"
        case .renderingFailed:
            return "Failed to render PDF page"
        }
    }
}

// MARK: - PII Export Functionality

extension PDFPiiScrubber {
    
    // MARK: - Public Export API
    
    /// Export all detected PII mappings
    /// - Returns: Complete PII export with all detected information
    public func exportPIIMappings() -> PIIExport? {
        guard !detailedMappings.isEmpty else { return nil }
        
        let metadata = currentDocumentMetadata ?? DocumentMetadata(
            fileName: nil,
            pageCount: 0,
            processedDate: Date(),
            fileSize: nil
        )
        
        let config = ExportableConfiguration(
            tokenPrefix: configuration.tokenPrefix,
            includeStyleInTokens: configuration.includeStyleInTokens,
            dpi: configuration.dpi
        )
        
        return PIIExport(
            mappings: detailedMappings,
            documentMetadata: metadata,
            configuration: config
        )
    }
    
    /// Export PII mappings for specific categories
    /// - Parameter categories: Array of category names to export (e.g., ["NAME", "EMAIL"])
    /// - Returns: Filtered PII export containing only specified categories
    public func exportPIIMappings(categories: [String]) -> PIIExport? {
        let filteredMappings = detailedMappings.filter { categories.contains($0.category) }
        guard !filteredMappings.isEmpty else { return nil }
        
        let metadata = currentDocumentMetadata ?? DocumentMetadata(
            fileName: nil,
            pageCount: 0,
            processedDate: Date(),
            fileSize: nil
        )
        
        let config = ExportableConfiguration(
            tokenPrefix: configuration.tokenPrefix,
            includeStyleInTokens: configuration.includeStyleInTokens,
            dpi: configuration.dpi
        )
        
        return PIIExport(
            mappings: filteredMappings,
            documentMetadata: metadata,
            configuration: config
        )
    }
    
    /// Export PII mappings as JSON data
    /// - Parameter categories: Optional array of categories to filter by
    /// - Returns: JSON data representation of the PII export
    /// - Throws: PIIExportError if encoding fails
    public func exportAsJSON(categories: [String]? = nil) throws -> Data {
        let export: PIIExport?
        
        if let categories = categories {
            export = exportPIIMappings(categories: categories)
        } else {
            export = exportPIIMappings()
        }
        
        guard let export = export else {
            throw PIIExportError.noDataToExport
        }
        
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(export)
        } catch {
            throw PIIExportError.encodingFailed
        }
    }
    
    /// Export PII mappings as Property List data
    /// - Parameter categories: Optional array of categories to filter by
    /// - Returns: Property List data representation of the PII export
    /// - Throws: PIIExportError if encoding fails
    public func exportAsPropertyList(categories: [String]? = nil) throws -> Data {
        let export: PIIExport?
        
        if let categories = categories {
            export = exportPIIMappings(categories: categories)
        } else {
            export = exportPIIMappings()
        }
        
        guard let export = export else {
            throw PIIExportError.noDataToExport
        }
        
        do {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .xml
            return try encoder.encode(export)
        } catch {
            throw PIIExportError.encodingFailed
        }
    }
    
    /// Export PII mappings as encrypted secure bundle (simplified version)
    /// - Parameters:
    ///   - password: Password for encryption (currently used for validation only)
    ///   - categories: Optional array of categories to filter by
    /// - Returns: Encrypted data bundle (currently just JSON with metadata)
    /// - Throws: PIIExportError if encryption fails
    public func exportAsSecureBundle(password: String, categories: [String]? = nil) throws -> Data {
        guard !password.isEmpty else {
            throw PIIExportError.invalidPassword
        }
        
        // For now, return JSON with additional metadata
        // TODO: Implement proper encryption with CryptoKit
        let jsonData = try exportAsJSON(categories: categories)
        
        // Create a simple secure bundle structure
        let bundle: [String: Any] = [
            "version": "1.0",
            "encrypted": false, // TODO: Set to true when encryption is implemented
            "data": jsonData.base64EncodedString()
        ]
        
        return try JSONSerialization.data(withJSONObject: bundle, options: [])
    }
    
    /// Import and decrypt a secure bundle (simplified version)
    /// - Parameters:
    ///   - bundleData: Encrypted bundle data
    ///   - password: Password for decryption (currently used for validation only)
    /// - Returns: Decrypted PII export
    /// - Throws: PIIExportError if decryption fails
    public static func importSecureBundle(bundleData: Data, password: String) throws -> PIIExport {
        guard !password.isEmpty else {
            throw PIIExportError.invalidPassword
        }
        
        do {
            // Parse the bundle
            guard let bundle = try JSONSerialization.jsonObject(with: bundleData) as? [String: Any],
                  let dataString = bundle["data"] as? String,
                  let jsonData = Data(base64Encoded: dataString) else {
                throw PIIExportError.encryptionFailed
            }
            
            // Decode the PII export
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(PIIExport.self, from: jsonData)
            
        } catch {
            throw PIIExportError.encryptionFailed
        }
    }
    
    // MARK: - Internal Helper Methods
    
    /// Track PII detection for export
    internal func trackPIIDetection(
        hit: PiiHit,
        pageNumber: Int,
        detectionMethod: PIIDetectionMethod,
        confidence: Float = 1.0
    ) {
        let location = PIILocation(
            pageNumber: pageNumber,
            boundingBoxes: hit.boxes,
            range: hit.range
        )
        
        // Check if we already have this mapping
        if let existingIndex = detailedMappings.firstIndex(where: { $0.token == hit.token }) {
            // Update existing mapping with new location
            let existing = detailedMappings[existingIndex]
            var locations = existing.locations
            locations.append(location)
            
            var styleVariations = existing.styleVariations
            if !styleVariations.contains(hit.original) {
                styleVariations.append(hit.original)
            }
            
            let updated = PIIMapping(
                original: existing.original,
                token: existing.token,
                category: existing.category,
                confidence: max(existing.confidence, confidence),
                locations: locations,
                styleVariations: styleVariations,
                detectionMethod: existing.detectionMethod,
                firstDetected: existing.firstDetected
            )
            
            detailedMappings[existingIndex] = updated
        } else {
            // Create new mapping
            let mapping = PIIMapping(
                original: hit.original,
                token: hit.token,
                category: hit.tag,
                confidence: confidence,
                locations: [location],
                styleVariations: [hit.original],
                detectionMethod: detectionMethod
            )
            
            detailedMappings.append(mapping)
        }
    }
    
    /// Set document metadata for export
    internal func setDocumentMetadata(_ metadata: DocumentMetadata) {
        currentDocumentMetadata = metadata
    }
}

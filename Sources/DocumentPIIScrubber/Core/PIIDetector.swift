import Foundation
import NaturalLanguage

// MARK: - Core PII Detection

/// Core PII detection functionality shared across document formats
public class PIIDetector {
    
    /// User-defined dictionary for custom PII detection (names, employers, cities, etc.)
    public var userDictionary: [String] = []
    
    /// Style mapping for each tag: [tag: [normalizedKey: [styleLetter: originalText]]]
    private var styleMaps: [String: [String: [String: String]]] = [:]
    
    /// Word number assignments for each tag: [tag: [normalizedKey: wordNumber]]
    private var wordNumbers: [String: [String: Int]] = [:]
    
    /// Counter for next word number per tag: [tag: nextWordNumber]
    private var wordCounters: [String: Int] = [:]
    
    /// Token mapping: token -> original text (keep locally only)
    private(set) public var tokenMap: [String: String] = [:]
    
    /// Detailed PII mappings for export
    internal var detailedMappings: [PIIMapping] = []
    
    /// Current document metadata for export
    private var currentDocumentMetadata: DocumentMetadata?
    
    /// Configuration for the detector
    public var configuration: ScrubberConfiguration
    
    public init(configuration: ScrubberConfiguration = ScrubberConfiguration()) {
        self.configuration = configuration
    }
    
    // MARK: - Public API
    
    /// Detect PII in text using all available methods
    /// - Parameters:
    ///   - text: Text to analyze
    ///   - pageNumber: Page number for tracking (0-based)
    /// - Returns: Array of detected PII hits
    public func detectPII(in text: String, pageNumber: Int = 0) -> [PiiHit] {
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

        // Convert to PiiHit with tokens, track for export
        var hits: [PiiHit] = []
        for (range, tag, original, detectionMethod) in mergedRanges {
            let token = makeToken(for: tag, original: original)
            let hit = PiiHit(range: range, tag: tag, original: original, token: token, boxes: [])
            
            // Track for export
            trackPIIDetection(hit: hit, pageNumber: pageNumber, detectionMethod: detectionMethod)
            
            hits.append(hit)
        }

        return hits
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
    
    // MARK: - Range Merging
    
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
    
    // MARK: - Export Support
    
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
    
    // MARK: - Export Support
    
    /// Export all detected PII mappings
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
}

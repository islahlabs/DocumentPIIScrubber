import Foundation

// MARK: - Text-Specific Scrubber

/// Text-specific PII scrubber that handles plain text string processing
public final class TextScrubber {
    
    internal let piiDetector: PIIDetector
    
    public init(configuration: ScrubberConfiguration = ScrubberConfiguration()) {
        self.piiDetector = PIIDetector(configuration: configuration)
    }
    
    // MARK: - Public API
    
    /// Scrub a plain text string, removing PII and replacing with tokens
    /// - Parameters:
    ///   - text: The input text string to scrub
    /// - Returns: ScrubResult containing the scrubbed text, token map, and statistics
    public func scrub(text: String) throws -> TextScrubResult {
        // Reset state for new text
        piiDetector.reset()
        
        // Set document metadata for export
        let metadata = DocumentMetadata(
            fileName: nil,
            pageCount: 1, // Text is treated as single page
            processedDate: Date(),
            fileSize: Int64(text.utf8.count)
        )
        piiDetector.setDocumentMetadata(metadata)
        
        // Detect PII in the text
        let hits = piiDetector.detectPII(in: text, pageNumber: 0)
        
        // Create scrubbed text by replacing PII with tokens
        let scrubbedText = createScrubbedText(from: text, hits: hits)
        
        return TextScrubResult(
            scrubbedText: scrubbedText,
            tokenMap: piiDetector.tokenMap,
            piiCount: hits.count,
            originalText: text
        )
    }
    
    /// Rehydrate text by replacing tokens with original PII
    /// - Parameters:
    ///   - text: Text containing tokens to be replaced
    ///   - tokenMap: Optional custom token map (uses internal map if nil)
    /// - Returns: Text with tokens replaced by original PII
    public func rehydrate(text: String, tokenMap: [String: String]? = nil) -> String {
        return piiDetector.rehydrate(text: text, tokenMap: tokenMap)
    }
    
    /// Clear all stored token mappings and reset counters
    public func reset() {
        piiDetector.reset()
    }
    
    // MARK: - Properties
    
    /// User-defined dictionary for custom PII detection
    public var userDictionary: [String] {
        get { piiDetector.userDictionary }
        set { piiDetector.userDictionary = newValue }
    }
    
    /// Token mapping: token -> original text
    public var tokenMap: [String: String] {
        return piiDetector.tokenMap
    }
    
    /// Configuration for the scrubber
    public var configuration: ScrubberConfiguration {
        get { piiDetector.configuration }
        set { piiDetector.configuration = newValue }
    }
    
    // MARK: - Private Methods
    
    /// Create scrubbed text by replacing PII with tokens
    private func createScrubbedText(from text: String, hits: [PiiHit]) -> String {
        // Sort hits by range location in descending order to avoid index shifting
        let sortedHits = hits.sorted { $0.range.location > $1.range.location }
        
        var result = text
        for hit in sortedHits {
            let range = hit.range
            let startIndex = result.index(result.startIndex, offsetBy: range.location)
            let endIndex = result.index(startIndex, offsetBy: range.length)
            result.replaceSubrange(startIndex..<endIndex, with: hit.token)
        }
        
        return result
    }
    
    // MARK: - Export Support
    
    /// Export all detected PII mappings
    public func exportPIIMappings() -> PIIExport? {
        return piiDetector.exportPIIMappings()
    }
    
    /// Export PII mappings for specific categories
    public func exportPIIMappings(categories: [String]) -> PIIExport? {
        return piiDetector.exportPIIMappings(categories: categories)
    }
}

// MARK: - Text Scrub Result

/// Result of text scrubbing operation
public struct TextScrubResult {
    public let scrubbedText: String
    public let tokenMap: [String: String]
    public let piiCount: Int
    public let originalText: String
    
    public init(scrubbedText: String, tokenMap: [String: String], piiCount: Int, originalText: String) {
        self.scrubbedText = scrubbedText
        self.tokenMap = tokenMap
        self.piiCount = piiCount
        self.originalText = originalText
    }
}

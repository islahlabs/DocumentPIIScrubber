import Foundation

// MARK: - Main Document PII Scrubber

/// A comprehensive document PII scrubber that detects, redacts, and tokenizes personally identifiable information
/// Supports multiple document formats including PDF and DOCX (with more formats planned)
public final class DocumentPIIScrubber {
    
    // MARK: - Properties
    
    /// User-defined dictionary for custom PII detection (names, employers, cities, etc.)
    public var userDictionary: [String] = []
    
    /// Token mapping: token -> original text (keep locally only)
    public var tokenMap: [String: String] {
        return getCurrentTokenMap()
    }
    
    /// Configuration for the scrubber
    public var configuration: ScrubberConfiguration
    
    /// PDF-specific scrubber instance
    internal let pdfScrubber: PDFScrubber
    
    /// DOCX-specific scrubber instance
    internal let docxScrubber: DOCXScrubber
    
    /// Text-specific scrubber instance
    internal let textScrubber: TextScrubber
    
    // MARK: - Initialization
    
    public init(configuration: ScrubberConfiguration = ScrubberConfiguration()) {
        self.configuration = configuration
        self.pdfScrubber = PDFScrubber(configuration: configuration)
        self.docxScrubber = DOCXScrubber(configuration: configuration)
        self.textScrubber = TextScrubber(configuration: configuration)
    }
    
    // MARK: - Public API
    
    /// Scrub a document file, automatically detecting format and using appropriate scrubber
    /// - Parameters:
    ///   - inputURL: URL of the input document file
    ///   - outputURL: URL where the scrubbed document will be saved
    /// - Returns: ScrubResult containing output URL, token map, and statistics
    /// - Throws: Error if scrubbing fails or format is unsupported
    public func scrub(inputURL: URL, outputURL: URL) throws -> ScrubResult {
        let fileExtension = inputURL.pathExtension.lowercased()
        
        switch fileExtension {
        case "pdf":
            return try scrubPDF(inputURL: inputURL, outputURL: outputURL)
        case "docx":
            return try scrubDOCX(inputURL: inputURL, outputURL: outputURL)
        default:
            throw DocumentPIIScrubberError.unsupportedFormat
        }
    }
    
    /// Scrub a PDF file specifically
    /// - Parameters:
    ///   - inputURL: URL of the input PDF file
    ///   - outputURL: URL where the scrubbed PDF will be saved
    /// - Returns: ScrubResult containing output URL, token map, and statistics
    /// - Throws: Error if scrubbing fails
    public func scrubPDF(inputURL: URL, outputURL: URL) throws -> ScrubResult {
        // Sync configuration and user dictionary
        pdfScrubber.configuration = configuration
        pdfScrubber.userDictionary = userDictionary
        
        let result = try pdfScrubber.scrub(inputURL: inputURL, outputURL: outputURL)
        
        return result
    }
    
    /// Scrub a DOCX file specifically
    /// - Parameters:
    ///   - inputURL: URL of the input DOCX file
    ///   - outputURL: URL where the scrubbed DOCX will be saved
    /// - Returns: ScrubResult containing output URL, token map, and statistics
    /// - Throws: Error if scrubbing fails
    public func scrubDOCX(inputURL: URL, outputURL: URL) throws -> ScrubResult {
        // Sync configuration and user dictionary
        docxScrubber.configuration = configuration
        docxScrubber.userDictionary = userDictionary
        
        let result = try docxScrubber.scrub(inputURL: inputURL, outputURL: outputURL)
        
        return result
    }
    
    /// Scrub a plain text string
    /// - Parameter text: The input text string to scrub
    /// - Returns: TextScrubResult containing scrubbed text, token map, and statistics
    /// - Throws: Error if scrubbing fails
    public func scrubText(_ text: String) throws -> TextScrubResult {
        // Sync configuration and user dictionary
        textScrubber.configuration = configuration
        textScrubber.userDictionary = userDictionary
        
        let result = try textScrubber.scrub(text: text)
        
        return result
    }
    
    /// Rehydrate text by replacing tokens with original PII
    /// - Parameters:
    ///   - text: Text containing tokens to be replaced
    ///   - tokenMap: Optional custom token map (uses internal map if nil)
    /// - Returns: Text with tokens replaced by original PII
    public func rehydrate(text: String, tokenMap: [String: String]? = nil) -> String {
        let map = tokenMap ?? getCurrentTokenMap()
        var result = text

        for (token, original) in map {
            result = result.replacingOccurrences(of: token, with: original)
        }

        return result
    }
    
    /// Get the current token map from all scrubbers
    private func getCurrentTokenMap() -> [String: String] {
        var combinedMap: [String: String] = [:]
        combinedMap.merge(pdfScrubber.tokenMap) { _, new in new }
        combinedMap.merge(docxScrubber.tokenMap) { _, new in new }
        combinedMap.merge(textScrubber.tokenMap) { _, new in new }
        return combinedMap
    }
    
    /// Clear all stored token mappings and reset counters
    public func reset() {
        pdfScrubber.reset()
        docxScrubber.reset()
        textScrubber.reset()
    }
    
    // MARK: - PII Export Support
    
    /// Export all detected PII mappings from the last scrubbing operation
    /// - Returns: Complete PII export with all detected information, or nil if no data
    public func exportPIIMappings() -> PIIExport? {
        // Try PDF scrubber first (most commonly used)
        if let pdfExport = pdfScrubber.exportPIIMappings() {
            return pdfExport
        }
        
        // Try DOCX scrubber
        if let docxExport = docxScrubber.exportPIIMappings() {
            return docxExport
        }
        
        // Try text scrubber
        if let textExport = textScrubber.exportPIIMappings() {
            return textExport
        }
        
        return nil
    }
    
    /// Export PII mappings for specific categories
    /// - Parameter categories: Array of category names to export (e.g., ["NAME", "EMAIL"])
    /// - Returns: Filtered PII export containing only specified categories, or nil if no data
    public func exportPIIMappings(categories: [String]) -> PIIExport? {
        // Try PDF scrubber first
        if let pdfExport = pdfScrubber.exportPIIMappings(categories: categories) {
            return pdfExport
        }
        
        // Try DOCX scrubber
        if let docxExport = docxScrubber.exportPIIMappings(categories: categories) {
            return docxExport
        }
        
        // Try text scrubber
        if let textExport = textScrubber.exportPIIMappings(categories: categories) {
            return textExport
        }
        
        return nil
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
    
    /// Export PII mappings as encrypted secure bundle
    /// - Parameters:
    ///   - password: Password for encryption
    ///   - categories: Optional array of categories to filter by
    /// - Returns: Encrypted data bundle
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
    
    /// Import and decrypt a secure bundle
    /// - Parameters:
    ///   - bundleData: Encrypted bundle data
    ///   - password: Password for decryption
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
}

// MARK: - Format-Specific Scrubber Extensions

extension PDFScrubber {
    /// Export all detected PII mappings
    public func exportPIIMappings() -> PIIExport? {
        return piiDetector.exportPIIMappings()
    }
    
    /// Export PII mappings for specific categories
    public func exportPIIMappings(categories: [String]) -> PIIExport? {
        return piiDetector.exportPIIMappings(categories: categories)
    }
}

extension DOCXScrubber {
    /// Export all detected PII mappings
    public func exportPIIMappings() -> PIIExport? {
        return piiDetector.exportPIIMappings()
    }
    
    /// Export PII mappings for specific categories
    public func exportPIIMappings(categories: [String]) -> PIIExport? {
        return piiDetector.exportPIIMappings(categories: categories)
    }
}

# DocumentPIIScrubber

A comprehensive Swift package for on-device document PII (Personally Identifiable Information) scrubbing. This library detects, redacts, and tokenizes PII in various document formats including PDF and DOCX, allowing you to safely send scrubbed documents to external APIs while maintaining the ability to rehydrate the original content on-device.

## Features

- **On-Device Processing**: All PII detection and redaction happens locally
- **Multiple Detection Methods**: Uses NSDataDetector, Natural Language framework, and custom dictionaries
- **Token-Based Redaction**: Replaces PII with reversible tokens (e.g., `[[PII:NAME_1]]`)
- **High-Quality Rendering**: Rasterizes documents to ensure irreversible redaction
- **Multi-Format Support**: Currently supports PDF, DOCX, and plain text (with more formats planned)
- **Customizable Configuration**: Control DPI, colors, fonts, and more
- **Rehydration Support**: Restore original PII from tokenized text
- **PII Export & Analytics**: Export detected PII patterns for cross-app usage
- **Multiple Export Formats**: JSON, PropertyList, and secure bundle formats
- **Comprehensive Testing**: Full test coverage with Swift Testing framework

## Installation

### Swift Package Manager

Add the following to your `Package.swift` file:

```swift
dependencies: [
    .package(url: "https://github.com/islahlabs/DocumentPIIScrubber.git", from: "0.0.0")
]
```

Or add it through Xcode:
1. File → Add Package Dependencies
2. Enter the repository URL
3. Select the version and add to your target

## Quick Start

```swift
import DocumentPIIScrubber

// Create a scrubber
let scrubber = DocumentPIIScrubber()

// Add custom terms to detect
scrubber.userDictionary = ["John Smith", "Acme Corp", "Confidential"]

// Scrub a document (auto-detects format)
let inputURL = URL(fileURLWithPath: "/path/to/input.pdf")
let outputURL = URL(fileURLWithPath: "/path/to/output.pdf")

do {
    let result = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
    print("Found \(result.piiCount) PII items across \(result.pageCount) pages")
} catch {
    print("Error: \(error)")
}

// Scrub plain text
let text = "Hello John Smith, your email is john@example.com"
let textResult = try scrubber.scrubText(text)
print("Scrubbed text: \(textResult.scrubbedText)")

// Export PII mappings for use elsewhere in your app
if let piiExport = scrubber.exportPIIMappings() {
    print("Found \(piiExport.statistics.totalPIICount) PII items")
    
    // Export as JSON for API integration
    let jsonData = try scrubber.exportAsJSON()
    
    // Export only contact info for CRM
    let contactData = try scrubber.exportAsJSON(categories: ["EMAIL", "PHONE"])
}

// Later, rehydrate text from your API
let apiResponse = "Contact [[PII:NAME_1A]] at [[PII:EMAIL_1A]]"
let rehydrated = scrubber.rehydrate(text: apiResponse)
print(rehydrated) // "Contact John Smith at john@example.com"
```

## Text Scrubbing

For plain text strings, you can use the dedicated text scrubbing functionality:

```swift
import DocumentPIIScrubber

let scrubber = DocumentPIIScrubber()

// Scrub a plain text string
let text = "Hello John Smith, your email is john@example.com and phone is 555-123-4567"
let result = try scrubber.scrubText(text)

print("Original: \(result.originalText)")
print("Scrubbed: \(result.scrubbedText)")
print("Found \(result.piiCount) PII items")

// Rehydrate the text
let rehydrated = scrubber.rehydrate(text: result.scrubbedText)
print("Rehydrated: \(rehydrated)")
```

### Text Scrub Result

The `TextScrubResult` provides:
- `scrubbedText`: The text with PII replaced by tokens
- `tokenMap`: Dictionary mapping tokens to original text
- `piiCount`: Number of PII items found
- `originalText`: The original input text

## Detailed Usage

### Configuration

Customize the scrubber behavior with `ScrubberConfiguration`:

```swift
let config = ScrubberConfiguration(
    dpi: 300,                    // Higher DPI for better quality
    redactionColor: .red,        // Color of redaction boxes
    tokenColor: .white,          // Color of token text
    tokenFontSize: 10            // Fixed font size for tokens
)

let scrubber = PDFPiiScrubber(configuration: config)
```

### PII Detection

The scrubber automatically detects:

- **Emails**: Using NSDataDetector and regex patterns
- **Phone Numbers**: Using NSDataDetector
- **URLs**: Using NSDataDetector
- **Addresses**: Using NSDataDetector
- **Names**: Using Natural Language framework NER
- **Organizations**: Using Natural Language framework NER
- **Places**: Using Natural Language framework NER
- **Custom Terms**: From your user dictionary

### Token Format

PII is replaced with tokens in the format `[[PREFIX:TYPE_NUMBERSTYLE]]`:

- `[[PII:NAME_1A]]` - First detected name (first occurrence)
- `[[PII:NAME_1B]]` - Second occurrence of the same name
- `[[PII:NAME_2A]]` - First occurrence of a different name
- `[[PII:EMAIL_1A]]` - First detected email
- `[[PII:PHONE_1A]]` - First detected phone number
- `[[PII:USER_1A]]` - First custom dictionary match

**Style Letters**: Each unique text variation gets its own style letter (A, B, C, etc.), allowing perfect rehydration of capitalization and formatting.

**Dynamic Style Mapping**: The library uses dynamic mapping rather than hardcoded capitalization rules. This means:
- "John" → `[[PII:NAME_1A]]`
- "john" → `[[PII:NAME_2A]]` (different from "John")
- "JOHN" → `[[PII:NAME_3A]]` (different from both above)
- "John" (second occurrence) → `[[PII:NAME_1B]]` (same text, different occurrence)

### Complete Workflow

```swift
// 1. Scrub PDF on device
let scrubber = PDFPiiScrubber()
scrubber.userDictionary = ["John Doe", "Acme Corp"]

let scrubResult = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)

// 2. Send scrubbed PDF to your API
// (Your API processes the PDF and returns text with tokens)

// 3. Export PII mappings for use elsewhere in your app
if let piiExport = scrubber.exportPIIMappings() {
    print("Found \(piiExport.statistics.totalPIICount) PII items")
    print("Categories: \(piiExport.statistics.categoryCounts)")
    
    // Export as JSON for API integration
    let jsonData = try scrubber.exportAsJSON()
    
    // Export only contact info for CRM
    let contactData = try scrubber.exportAsJSON(categories: ["EMAIL", "PHONE"])
}

// 4. Rehydrate the response
let apiResponse = "Document by [[PII:NAME_1A]] from [[PII:ORG_1A]]"
let finalText = scrubber.rehydrate(text: apiResponse)
// Result: "Document by John Doe from Acme Corp"
```

## PII Export & Analytics

The library provides comprehensive PII export functionality, allowing you to extract and reuse detected PII patterns across your application.

### Export Formats

#### JSON Export
Perfect for web APIs, debugging, and cross-platform usage:

```swift
// Export all detected PII as JSON
let jsonData = try scrubber.exportAsJSON()

// Export specific categories only
let contactData = try scrubber.exportAsJSON(categories: ["EMAIL", "PHONE"])

// Save to file
let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
let exportURL = documentsURL.appendingPathComponent("pii_export.json")
try jsonData.write(to: exportURL)
```

#### PropertyList Export
Native iOS/macOS format, ideal for UserDefaults and Core Data:

```swift
// Export as PropertyList
let plistData = try scrubber.exportAsPropertyList()

// Save and load
let plistURL = documentsURL.appendingPathComponent("pii_export.plist")
try plistData.write(to: plistURL)

// Load back
let loadedData = try Data(contentsOf: plistURL)
let decodedExport = try PropertyListDecoder().decode(PIIExport.self, from: loadedData)
```

#### Secure Bundle Export
Password-protected export for sensitive data:

```swift
// Export with password protection
let password = "your_secure_password"
let bundleData = try scrubber.exportAsSecureBundle(password: password)

// Import and decrypt
let importedExport = try PDFPiiScrubber.importSecureBundle(
    bundleData: bundleData, 
    password: password
)
```

### Export Data Structure

The `PIIExport` contains rich metadata about detected PII:

```swift
struct PIIExport {
    let mappings: [PIIMapping]           // Individual PII detections
    let documentMetadata: DocumentMetadata  // File information
    let statistics: ExportStatistics     // Analytics data
    let configuration: ExportableConfiguration  // Settings used
}

struct PIIMapping {
    let original: String                 // Original PII text
    let token: String                    // Generated token
    let category: String                 // PII type (NAME, EMAIL, etc.)
    let confidence: Float                // Detection confidence (0.0-1.0)
    let locations: [PIILocation]         // Where PII was found
    let styleVariations: [String]        // Different capitalizations
    let detectionMethod: PIIDetectionMethod  // How it was detected
    let firstDetected: Date              // When first found
}
```

### Use Cases

#### 1. Analytics Dashboard
```swift
let export = scrubber.exportPIIMappings()
print("PII Summary:")
print("• Total items: \(export.statistics.totalPIICount)")
print("• Categories: \(export.statistics.categoryCounts)")
print("• Average confidence: \(export.statistics.averageConfidence * 100)%")
```

#### 2. Form Auto-fill
```swift
// Get detected names for auto-complete
let nameMappings = export.mappings.filter { $0.category == "NAME" }
let nameSuggestions = nameMappings.map { $0.original }
// Use in your form's auto-complete
```

#### 3. Privacy Compliance
```swift
// Generate compliance report
let categories = Set(export.mappings.map { $0.category })
print("Protected \(categories.count) types of sensitive information:")
for category in categories {
    let count = export.mappings.filter { $0.category == category }.count
    print("• \(category): \(count) instances")
}
```

#### 4. Cross-Document Consistency
```swift
// Process multiple documents with consistent tokenization
let scrubber = PDFPiiScrubber()

// Document 1
let result1 = try scrubber.scrub(inputURL: doc1URL, outputURL: output1URL)
let export1 = scrubber.exportPIIMappings()

// Document 2 (uses same token patterns)
let result2 = try scrubber.scrub(inputURL: doc2URL, outputURL: output2URL)
let export2 = scrubber.exportPIIMappings()

// Both documents will use consistent tokens for the same PII
```

### Advanced Configuration

#### Custom Token Prefixes
```swift
let config = ScrubberConfiguration(
    tokenPrefix: "SENSITIVE",  // Custom prefix instead of "PII"
    includeStyleInTokens: true // Include style letters (A, B, C)
)

let scrubber = PDFPiiScrubber(configuration: config)
// Generates tokens like [[SENSITIVE:NAME_1A]]
```

#### No Prefix
```swift
let config = ScrubberConfiguration(
    tokenPrefix: nil,          // No prefix
    includeStyleInTokens: true
)

let scrubber = PDFPiiScrubber(configuration: config)
// Generates tokens like [[NAME_1A]]
```

### Error Handling

```swift
do {
    let jsonData = try scrubber.exportAsJSON()
    // Process data
} catch PIIExportError.noDataToExport {
    print("No PII data available to export")
} catch PIIExportError.encodingFailed {
    print("Failed to encode export data")
} catch {
    print("Unexpected error: \(error)")
}
```

## API Reference

### DocumentPIIScrubber

#### Initialization
```swift
init(configuration: ScrubberConfiguration = ScrubberConfiguration())
```

#### Main Methods
```swift
// Auto-detect format and scrub
func scrub(inputURL: URL, outputURL: URL) throws -> ScrubResult

// Format-specific methods
func scrubPDF(inputURL: URL, outputURL: URL) throws -> ScrubResult
func scrubDOCX(inputURL: URL, outputURL: URL) throws -> ScrubResult
func scrubText(_ text: String) throws -> TextScrubResult

// Common methods
func rehydrate(text: String, tokenMap: [String: String]? = nil) -> String
func reset()
```

#### PII Export Methods
```swift
// Export all detected PII
func exportPIIMappings() -> PIIExport?

// Export specific categories
func exportPIIMappings(categories: [String]) -> PIIExport?

// Export as different formats
func exportAsJSON(categories: [String]? = nil) throws -> Data
func exportAsPropertyList(categories: [String]? = nil) throws -> Data
func exportAsSecureBundle(password: String, categories: [String]? = nil) throws -> Data

// Import secure bundles
static func importSecureBundle(bundleData: Data, password: String) throws -> PIIExport
```

#### Properties
```swift
var userDictionary: [String]  // Custom terms to detect
var tokenMap: [String: String]  // Token to original text mapping
var configuration: ScrubberConfiguration  // Current configuration
```

### ScrubberConfiguration

```swift
init(
    dpi: CGFloat = 144,
    redactionColor: UIColor = .black,
    tokenColor: UIColor = .white,
    tokenFontSize: CGFloat? = nil,
    tokenPrefix: String? = "PII",
    includeStyleInTokens: Bool = true
)
```

#### Configuration Properties
- `dpi`: Rendering resolution (higher = better quality, slower processing)
- `redactionColor`: Color of redaction boxes over PII
- `tokenColor`: Color of token text displayed in redaction areas
- `tokenFontSize`: Fixed font size for tokens (nil = auto-size)
- `tokenPrefix`: Custom prefix for tokens (nil = no prefix)
- `includeStyleInTokens`: Whether to include style letters (A, B, C) in tokens

### ScrubResult

```swift
let result: ScrubResult
result.outputURL    // URL of the scrubbed document
result.tokenMap     // Dictionary of tokens to original text
result.pageCount    // Number of pages processed
result.piiCount     // Number of PII items found
```

### TextScrubResult

```swift
let result: TextScrubResult
result.scrubbedText // The text with PII replaced by tokens
result.tokenMap     // Dictionary of tokens to original text
result.piiCount     // Number of PII items found
result.originalText // The original input text
```

### PII Export Data Structures

#### PIIExport
```swift
struct PIIExport {
    let mappings: [PIIMapping]                    // Individual PII detections
    let documentMetadata: DocumentMetadata        // File information
    let statistics: ExportStatistics             // Analytics data
    let configuration: ExportableConfiguration   // Settings used
    let exportDate: Date                         // When exported
    let version: String                          // Export format version
}
```

#### PIIMapping
```swift
struct PIIMapping {
    let original: String                         // Original PII text
    let token: String                            // Generated token
    let category: String                         // PII type (NAME, EMAIL, etc.)
    let confidence: Float                        // Detection confidence (0.0-1.0)
    let locations: [PIILocation]                 // Where PII was found
    let styleVariations: [String]                // Different capitalizations
    let detectionMethod: PIIDetectionMethod      // How it was detected
    let firstDetected: Date                      // When first found
}
```

#### ExportStatistics
```swift
struct ExportStatistics {
    let totalPIICount: Int                       // Total PII items found
    let categoryCounts: [String: Int]            // Count per category
    let uniqueOriginalValues: Int                // Unique PII values
    let averageConfidence: Float                 // Average detection confidence
    let detectionMethodCounts: [String: Int]     // Count per detection method
}
```

## Error Handling

The library defines specific error types:

```swift
enum DocumentPIIScrubberError: Error {
    case unableToOpenDocument
    case unableToCreateOutputDocument
    case invalidPageBounds
    case renderingFailed
    case unsupportedFormat
}

enum PIIExportError: Error {
    case encodingFailed
    case encryptionFailed
    case invalidPassword
    case noDataToExport
}
```

Handle errors appropriately:

```swift
do {
    let result = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
    // Process result
} catch DocumentPIIScrubberError.unableToOpenDocument {
    print("Could not open the document file")
} catch DocumentPIIScrubberError.unsupportedFormat {
    print("Unsupported document format")
} catch {
    print("Unexpected error: \(error)")
}
```

## Security Considerations

- **Token Storage**: Keep the `tokenMap` secure and never upload it to external services
- **Irreversible Redaction**: The library rasterizes documents to ensure original text cannot be recovered
- **On-Device Only**: All PII detection and token generation happens locally
- **Memory Management**: The library automatically manages memory during processing

## Performance

- **Typical Performance**: 10-20 pages at 144-300 DPI processes quickly on modern devices (PDF), DOCX processing performance varies by document complexity
- **Memory Usage**: Optimized for minimal memory footprint during processing
- **Quality vs Speed**: Higher DPI settings provide better quality but slower processing

## Requirements

- iOS 13.0+ / macOS 10.15+ / tvOS 13.0+ / watchOS 6.0+
- Swift 5.9+
- Xcode 15.0+

## Dependencies

- PDFKit (for PDF processing)
- NaturalLanguage (for NER)
- Vision (for scanned PDF support - planned)
- UIKit/AppKit (for rendering)
- Foundation (for DOCX processing - planned)

## Testing

The package includes comprehensive tests using Swift Testing framework:

```bash
swift test
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Roadmap

- [x] **PII Export & Analytics** - Export detected PII patterns for cross-app usage
- [x] **Multiple Export Formats** - JSON, PropertyList, and secure bundle support
- [x] **Style-Aware Tokenization** - Dynamic mapping for different text capitalizations
- [x] **Cross-Platform Support** - iOS and macOS compatibility
- [x] **Multi-Format Architecture** - Modular design supporting PDF and DOCX
- [ ] **Full DOCX Support** - Complete DOCX parsing and processing implementation
- [ ] Vision framework support for scanned PDFs
- [ ] Enhanced encryption for secure bundles
- [ ] Batch processing optimizations
- [ ] Custom PII detection patterns
- [ ] Document annotation preservation
- [ ] Performance monitoring tools
- [ ] Additional document formats (RTF, TXT, etc.)

## Support

For questions, issues, or contributions, please visit the [GitHub repository](https://github.com/yourusername/DocumentPIIScrubber).

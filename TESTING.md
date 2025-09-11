# Testing Guide

This document explains how to test the PDFPiiScrubber with real PDF files.

## Test Structure

The test suite includes three main test files:

1. **`PDFPiiScrubberTests.swift`** - Unit tests for core functionality
2. **`PDFIntegrationTests.swift`** - Integration tests with actual PDF processing
3. **`PIIExportTests.swift`** - Comprehensive tests for PII export functionality

## Integration Tests

The integration tests provide comprehensive coverage of PDF scrubbing functionality:

### Basic Tests
- **`testBasicPDFScrubbing()`** - Full scrub → verify → rehydrate cycle
- **`testComplexLayoutPDF()`** - Different layouts and formatting
- **`testMultiPagePDF()`** - Multi-page document processing

### Security Tests
- **`testPDFSecurityWithOCR()`** - OCR verification that PII is truly removed
- **`testCustomTokenPrefixInPDF()`** - Custom token prefix functionality
- **`testNoPrefixInPDF()`** - No prefix token functionality

### Edge Cases
- **`testInvalidPDFHandling()`** - Error handling for invalid files
- **`testEmptyPDFHandling()`** - Empty PDF processing
- **`testLargePDFPerformance()`** - Performance with larger documents

## PII Export Tests

The PII export tests provide comprehensive coverage of the new export functionality:

### Basic Export Tests
- **`testBasicPIIExport()`** - Basic export functionality with metadata
- **`testCategoryFilteredExport()`** - Export specific PII categories only
- **`testEmptyExport()`** - Handle cases with no PII data

### Format-Specific Tests
- **`testJSONExport()`** - JSON export and import validation
- **`testJSONExportWithCategories()`** - Filtered JSON export
- **`testJSONExportError()`** - Error handling for JSON export
- **`testPropertyListExport()`** - PropertyList format testing

### Secure Bundle Tests
- **`testSecureBundleExport()`** - Password-protected export
- **`testSecureBundleWrongPassword()`** - Password validation
- **`testSecureBundleEmptyPassword()`** - Empty password handling

### Data Structure Tests
- **`testPIILocationCodable()`** - PIILocation serialization
- **`testExportStatistics()`** - Statistics calculation accuracy
- **`testFullExportWorkflow()`** - Complete end-to-end export workflow

## Running Tests

### All Tests
```bash
swift test
```

### Unit Tests Only
```bash
swift test --filter PDFPiiScrubberTests
```

### Integration Tests Only
```bash
swift test --filter PDFIntegrationTests
```

### PII Export Tests Only
```bash
swift test --filter PIIExportTests
```

### Specific Test
```bash
swift test --filter testBasicPDFScrubbing
swift test --filter testBasicPIIExport
swift test --filter testJSONExport
```

## Test PDF Creation

The integration tests programmatically create test PDFs with known PII content:

```swift
private func createTestPDF(withText text: String, fileName: String) throws -> URL {
    // Creates a PDF in the system temp directory
    // Handles both iOS (UIKit) and macOS (AppKit) platforms
}
```

## Security Validation

The tests include OCR-based security validation:

1. **Scrub PDF** - Replace PII with tokens
2. **Render to Image** - Convert PDF page to image
3. **OCR Analysis** - Extract text from image using Vision framework
4. **Verify Security** - Ensure no PII appears in OCR results

```swift
// Example OCR verification
let ocrText = try await performOCR(on: image)
#expect(!ocrText.contains("John Smith"))  // PII should be gone
#expect(ocrText.contains("[[PII:NAME_"))  // Tokens should be present
```

## Test Data

Integration tests use realistic PII examples:

- **Names**: John Smith, Jane Doe, Sarah Johnson
- **Emails**: john.smith@company.com, jane.doe@example.org
- **Phones**: (555) 123-4567, +1 (555) 111-2222
- **SSNs**: 123-45-6789
- **Credit Cards**: 4532-1234-5678-9012

## PII Export Test Data

The PII export tests use structured test data to validate export functionality:

### Test Mappings
```swift
let mapping = PIIMapping(
    original: "John Smith",
    token: "[[PII:NAME_1A]]",
    category: "NAME",
    confidence: 0.95,
    locations: [PIILocation(pageNumber: 0, boundingBoxes: [...], range: NSRange(...))],
    styleVariations: ["John Smith", "john smith"],
    detectionMethod: .naturalLanguage
)
```

### Test Categories
- **NAME**: Personal names with style variations
- **EMAIL**: Email addresses with different formats
- **PHONE**: Phone numbers in various formats
- **ADDRESS**: Physical addresses
- **ORG**: Organization names
- **USER**: Custom dictionary matches

## Cleanup

All tests automatically clean up temporary files:

```swift
// Cleanup
try? FileManager.default.removeItem(at: originalPDF)
try? FileManager.default.removeItem(at: result.scrubbedPDFURL)
```

## Testing PII Export Functionality

### Basic Export Testing
```swift
@Test func testMyExportFeature() throws {
    let scrubber = PDFPiiScrubber()
    
    // Create test PII mappings
    let mapping = PIIMapping(
        original: "Test User",
        token: "[[PII:NAME_1A]]",
        category: "NAME",
        detectionMethod: .naturalLanguage
    )
    scrubber.detailedMappings = [mapping]
    
    // Test export
    guard let export = scrubber.exportPIIMappings() else {
        #expect(Bool(false), "Export should not be nil")
        return
    }
    
    // Verify export data
    #expect(export.mappings.count == 1)
    #expect(export.mappings.first?.original == "Test User")
    #expect(export.statistics.totalPIICount == 1)
}
```

### JSON Export Testing
```swift
@Test func testJSONExport() throws {
    let scrubber = PDFPiiScrubber()
    // ... setup mappings ...
    
    // Export as JSON
    let jsonData = try scrubber.exportAsJSON()
    #expect(jsonData.count > 0)
    
    // Verify can decode back
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decodedExport = try decoder.decode(PIIExport.self, from: jsonData)
    #expect(decodedExport.mappings.count == scrubber.detailedMappings.count)
}
```

### Category Filtering Testing
```swift
@Test func testCategoryFiltering() throws {
    let scrubber = PDFPiiScrubber()
    // ... setup multiple category mappings ...
    
    // Test filtered export
    let nameOnlyExport = scrubber.exportPIIMappings(categories: ["NAME"])
    #expect(nameOnlyExport?.mappings.count == 1)
    #expect(nameOnlyExport?.mappings.first?.category == "NAME")
}
```

## Adding New Tests

To add new PDF integration tests:

1. Create test PDF with `createTestPDF()`
2. Configure scrubber with appropriate settings
3. Call `scrubber.scrub()` 
4. Verify results (tokens, scrubbed content, rehydration)
5. Clean up temporary files

To add new PII export tests:

1. Set up test PII mappings in `scrubber.detailedMappings`
2. Call export method (`exportPIIMappings()`, `exportAsJSON()`, etc.)
3. Verify export data structure and content
4. Test error conditions and edge cases
5. Clean up any temporary files

### Example Test Template

```swift
@Test func testMyNewFeature() async throws {
    let testText = "Your test content with PII here"
    let originalPDF = try createTestPDF(withText: testText, fileName: "test_my_feature")
    let scrubber = PDFPiiScrubber()
    
    // Configure scrubber
    scrubber.userDictionary = ["Custom PII"]
    
    // Test the functionality
    let result = try scrubber.scrub(inputURL: originalPDF)
    
    // Verify results
    // ... your assertions here ...
    
    // Cleanup
    try? FileManager.default.removeItem(at: originalPDF)
    try? FileManager.default.removeItem(at: result.scrubbedPDFURL)
}
```

## Platform Considerations

The tests handle cross-platform differences:

- **iOS/UIKit**: Uses `UIGraphicsImageRenderer`, `UIFont`, `UIColor`
- **macOS/AppKit**: Uses `NSImage`, `NSFont`, `NSColor`, `CGContext`
- **Vision Framework**: Available on both platforms for OCR

## Performance Testing

The `testLargePDFPerformance()` test measures processing time:

```swift
let startTime = Date()
let result = try scrubber.scrub(inputURL: largePDF)
let endTime = Date()

let processingTime = endTime.timeIntervalSince(startTime)
#expect(processingTime < 10.0, "Processing took too long")
```

Adjust the threshold based on your performance requirements.

## Test Coverage

### Current Test Status
- **Unit Tests**: 27/27 passing ✅
- **PII Export Tests**: 13/13 passing ✅
- **Integration Tests**: 8/13 passing ⚠️ (5 failing due to macOS PDF rendering issues)

### Test Categories Coverage
- **Core Functionality**: Token generation, rehydration, configuration
- **PII Detection**: NSDataDetector, NLTagger, custom dictionaries
- **Export Formats**: JSON, PropertyList, Secure Bundle
- **Error Handling**: Invalid inputs, missing data, encoding failures
- **Cross-Platform**: iOS and macOS compatibility
- **Security**: OCR validation, PII removal verification

### Known Issues
- **macOS PDF Rendering**: Some integration tests fail due to PDF loading issues on macOS
- **Vision Framework**: OCR tests may have platform-specific behavior
- **Performance**: Large PDF tests may need adjustment based on hardware

## Test Best Practices

### 1. Test Isolation
- Each test should be independent
- Use `scrubber.reset()` between tests
- Clean up temporary files

### 2. Error Testing
- Test both success and failure paths
- Verify specific error types
- Test edge cases (empty data, invalid inputs)

### 3. Data Validation
- Verify export data structure
- Check statistics accuracy
- Validate serialization/deserialization

### 4. Performance Testing
- Measure processing time
- Test with various PDF sizes
- Monitor memory usage

### 5. Cross-Platform Testing
- Test on both iOS and macOS
- Verify platform-specific behavior
- Check conditional compilation paths

import Testing
import PDFKit
import Vision
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
@testable import DocumentPIIScrubber

@Suite("PDF Integration Tests")
struct PDFIntegrationTests {
    
    // MARK: - Test PDF Creation
    
    /// Creates a test PDF with known PII for testing
    private func createTestPDF(withText text: String, fileName: String) throws -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let pdfURL = tempDir.appendingPathComponent("\(fileName).pdf")
        
        // Remove existing file
        try? FileManager.default.removeItem(at: pdfURL)
        
        #if canImport(UIKit)
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // Letter size
        UIGraphicsBeginPDFContextToFile(pdfURL.path, pageRect, nil)
        UIGraphicsBeginPDFPage()
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12),
            .foregroundColor: UIColor.black
        ]
        
        let textRect = CGRect(x: 50, y: 50, width: 512, height: 692)
        text.draw(in: textRect, withAttributes: attributes)
        
        UIGraphicsEndPDFContext()
        #elseif canImport(AppKit)
        // macOS PDF creation - use simpler approach
        let pageSize = CGSize(width: 612, height: 792)
        
        // Create PDF data in memory first
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData) else {
            throw DocumentPIIScrubberError.renderingFailed
        }
        
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw DocumentPIIScrubberError.renderingFailed
        }
        
        pdfContext.beginPDFPage(nil)
        
        // Set up graphics context for text drawing
        let nsGraphicsContext = NSGraphicsContext(cgContext: pdfContext, flipped: false)
        NSGraphicsContext.current = nsGraphicsContext
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.black
        ]
        
        let textRect = CGRect(x: 50, y: 50, width: 512, height: 692)
        text.draw(in: textRect, withAttributes: attributes)
        
        NSGraphicsContext.current = nil
        pdfContext.endPDFPage()
        pdfContext.closePDF()
        
        // Write the PDF data to file
        try pdfData.write(to: pdfURL)
        #endif
        
        return pdfURL
    }
    
    /// Creates a temporary output URL for scrubbed PDFs
    private func createOutputURL(fileName: String) -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        return tempDir.appendingPathComponent("\(fileName)_scrubbed.pdf")
    }
    
    // MARK: - Basic Integration Tests
    
    @Test func testBasicPDFScrubbing() async throws {
        let testText = """
        Contact Information:
        Name: John Smith
        Email: john.smith@company.com
        Phone: (555) 123-4567
        Address: 123 Main St, Anytown, CA 90210
        
        Please reach out to Jane Doe at jane.doe@example.org or call (555) 987-6543.
        """
        
        let originalPDF = try createTestPDF(withText: testText, fileName: "test_original")
        let scrubber = DocumentPIIScrubber()
        
        // Configure scrubber with test data
        scrubber.userDictionary = ["John Smith", "Jane Doe", "Company"]
        
        // Scrub the PDF
        let outputURL = createOutputURL(fileName: "test_original")
        let result = try scrubber.scrub(inputURL: originalPDF, outputURL: outputURL)
        
        // Verify tokens were created
        #expect(!scrubber.tokenMap.isEmpty)
        #expect(scrubber.tokenMap.count >= 4) // Names, emails, phones
        
        // Verify scrubbed PDF exists
        #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
        
        // Load and verify scrubbed PDF content
        // Debug: Check if file exists and has content
        let fileExists = FileManager.default.fileExists(atPath: result.outputURL.path)
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: result.outputURL.path)[.size] as? Int) ?? 0
        
        guard let scrubbedDoc = PDFDocument(url: result.outputURL),
              let page = scrubbedDoc.page(at: 0),
              let scrubbedText = page.string else {
            #expect(Bool(false), "Failed to load scrubbed PDF - File exists: \(fileExists), Size: \(fileSize) bytes")
            return
        }
        
        // Verify PII is replaced with tokens
        #expect(!scrubbedText.contains("John Smith"))
        #expect(!scrubbedText.contains("john.smith@company.com"))
        #expect(!scrubbedText.contains("(555) 123-4567"))
        #expect(!scrubbedText.contains("Jane Doe"))
        
        // Verify tokens are present
        #expect(scrubbedText.contains("[[PII:NAME_") || scrubbedText.contains("[[PII:USER_"))
        #expect(scrubbedText.contains("[[PII:EMAIL_"))
        #expect(scrubbedText.contains("[[PII:PHONE_"))
        
        // Test rehydration
        let rehydrated = scrubber.rehydrate(text: scrubbedText, tokenMap: scrubber.tokenMap)
        #expect(rehydrated.contains("John Smith"))
        #expect(rehydrated.contains("john.smith@company.com"))
        #expect(rehydrated.contains("Jane Doe"))
        
        // Cleanup
        try? FileManager.default.removeItem(at: originalPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    // MARK: - Security Validation Tests
    
    @Test func testPDFSecurityWithOCR() async throws {
        let sensitiveText = """
        CONFIDENTIAL DOCUMENT
        
        Employee: Sarah Johnson
        SSN: 123-45-6789
        Credit Card: 4532-1234-5678-9012
        Phone: (555) 444-3333
        Email: sarah.j@secretcorp.com
        """
        
        let originalPDF = try createTestPDF(withText: sensitiveText, fileName: "test_sensitive")
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["Sarah Johnson", "SecretCorp"]
        
        let outputURL = createOutputURL(fileName: "test_sensitive")
        let result = try scrubber.scrub(inputURL: originalPDF, outputURL: outputURL)
        
        // Convert scrubbed PDF to image for OCR verification
        guard let scrubbedDoc = PDFDocument(url: result.outputURL),
              let page = scrubbedDoc.page(at: 0) else {
            #expect(Bool(false), "Failed to load scrubbed PDF")
            return
        }
        
        // Render page to image
        let pageRect = page.bounds(for: PDFDisplayBox.mediaBox)
        
        #if canImport(UIKit)
        let renderer = UIGraphicsImageRenderer(size: pageRect.size)
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(pageRect)
            
            context.cgContext.translateBy(x: 0, y: pageRect.height)
            context.cgContext.scaleBy(x: 1, y: -1)
            page.draw(with: PDFDisplayBox.mediaBox, to: context.cgContext)
        }
        
        // Perform OCR on the image
        let ocrText = try await performOCR(on: image)
        
        // Verify sensitive data is NOT in OCR results
        #expect(!ocrText.contains("Sarah Johnson"))
        #expect(!ocrText.contains("123-45-6789"))
        #expect(!ocrText.contains("4532-1234-5678-9012"))
        #expect(!ocrText.contains("sarah.j@secretcorp.com"))
        
        // Verify tokens ARE in OCR results
        #expect(ocrText.contains("[[PII:") || ocrText.contains("PII:"))
        
        #elseif canImport(AppKit)
        // macOS image rendering
        let image = NSImage(size: pageRect.size)
        image.lockFocus()
        
        NSColor.white.setFill()
        pageRect.fill()
        
        if let context = NSGraphicsContext.current?.cgContext {
            context.translateBy(x: 0, y: pageRect.height)
            context.scaleBy(x: 1, y: -1)
            page.draw(with: PDFDisplayBox.mediaBox, to: context)
        }
        
        image.unlockFocus()
        
        // Perform OCR on the image
        let ocrText = try await performOCR(on: image)
        
        // Verify sensitive data is NOT in OCR results
        #expect(!ocrText.contains("Sarah Johnson"))
        #expect(!ocrText.contains("123-45-6789"))
        #expect(!ocrText.contains("4532-1234-5678-9012"))
        #expect(!ocrText.contains("sarah.j@secretcorp.com"))
        
        // Verify tokens ARE in OCR results
        #expect(ocrText.contains("[[PII:") || ocrText.contains("PII:"))
        #endif
        
        // Cleanup
        try? FileManager.default.removeItem(at: originalPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    // MARK: - Edge Case Tests
    
    @Test func testComplexLayoutPDF() async throws {
        // Test with different font sizes, styles, and layouts
        let complexText = """
        HEADER: Important Document
        
        Section 1: Personal Information
        • Name: Michael Chen
        • Phone: +1 (555) 111-2222
        
        Section 2: Financial Data
        Account: 987654321
        Routing: 123456789
        
        Footer: Contact mike.chen@bank.com for questions
        """
        
        let originalPDF = try createTestPDF(withText: complexText, fileName: "test_complex")
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["Michael Chen"]
        
        let outputURL = createOutputURL(fileName: "test_complex")
        let result = try scrubber.scrub(inputURL: originalPDF, outputURL: outputURL)
        
        // Verify scrubbing worked across different sections
        guard let scrubbedDoc = PDFDocument(url: result.outputURL),
              let page = scrubbedDoc.page(at: 0),
              let scrubbedText = page.string else {
            #expect(Bool(false), "Failed to load scrubbed PDF")
            return
        }
        
        #expect(!scrubbedText.contains("Michael Chen"))
        #expect(!scrubbedText.contains("mike.chen@bank.com"))
        #expect(!scrubbedText.contains("+1 (555) 111-2222"))
        
        // Verify structural text remains
        #expect(scrubbedText.contains("HEADER: Important Document"))
        #expect(scrubbedText.contains("Section 1: Personal Information"))
        #expect(scrubbedText.contains("Footer: Contact"))
        
        // Cleanup
        try? FileManager.default.removeItem(at: originalPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    @Test func testMultiPagePDF() async throws {
        // Test scrubbing across multiple pages
        let page1Text = "Page 1: Contact John Doe at john@example.com"
        let page2Text = "Page 2: Phone (555) 999-8888 for Jane Smith"
        
        // Create multi-page PDF (simplified - would need proper implementation)
        let originalPDF = try createTestPDF(withText: "\(page1Text)\n\n\(page2Text)", fileName: "test_multipage")
        
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["John Doe", "Jane Smith"]
        
        let outputURL = createOutputURL(fileName: "test_multipage")
        let result = try scrubber.scrub(inputURL: originalPDF, outputURL: outputURL)
        
        // Verify all pages were processed
        guard let scrubbedDoc = PDFDocument(url: result.outputURL) else {
            #expect(Bool(false), "Failed to load scrubbed PDF")
            return
        }
        
        // Check each page
        for pageIndex in 0..<scrubbedDoc.pageCount {
            guard let page = scrubbedDoc.page(at: pageIndex),
                  let pageText = page.string else {
                continue
            }
            
            #expect(!pageText.contains("John Doe"))
            #expect(!pageText.contains("john@example.com"))
            #expect(!pageText.contains("Jane Smith"))
            #expect(!pageText.contains("(555) 999-8888"))
        }
        
        // Cleanup
        try? FileManager.default.removeItem(at: originalPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    // MARK: - Configuration Tests
    
    @Test func testCustomTokenPrefixInPDF() async throws {
        let testText = "Contact Alice Smith at alice@test.com"
        let originalPDF = try createTestPDF(withText: testText, fileName: "test_custom_prefix")
        
        let config = ScrubberConfiguration(tokenPrefix: "SENSITIVE")
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.userDictionary = ["Alice Smith"]
        
        let outputURL = createOutputURL(fileName: "test_custom_prefix")
        let result = try scrubber.scrub(inputURL: originalPDF, outputURL: outputURL)
        
        guard let scrubbedDoc = PDFDocument(url: result.outputURL),
              let page = scrubbedDoc.page(at: 0),
              let scrubbedText = page.string else {
            #expect(Bool(false), "Failed to load scrubbed PDF")
            return
        }
        
        // Verify custom prefix is used
        #expect(scrubbedText.contains("[[SENSITIVE:"))
        #expect(!scrubbedText.contains("[[PII:"))
        
        // Cleanup
        try? FileManager.default.removeItem(at: originalPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    @Test func testNoPrefixInPDF() async throws {
        let testText = "Contact Bob Wilson at bob@company.org"
        let originalPDF = try createTestPDF(withText: testText, fileName: "test_no_prefix")
        
        let config = ScrubberConfiguration(tokenPrefix: nil)
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.userDictionary = ["Bob Wilson"]
        
        let outputURL = createOutputURL(fileName: "test_no_prefix")
        let result = try scrubber.scrub(inputURL: originalPDF, outputURL: outputURL)
        
        guard let scrubbedDoc = PDFDocument(url: result.outputURL),
              let page = scrubbedDoc.page(at: 0),
              let scrubbedText = page.string else {
            #expect(Bool(false), "Failed to load scrubbed PDF")
            return
        }
        
        // Verify no prefix is used
        #expect(scrubbedText.contains("[[USER_") || scrubbedText.contains("[[NAME_"))
        #expect(!scrubbedText.contains("PII:"))
        
        // Cleanup
        try? FileManager.default.removeItem(at: originalPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    // MARK: - Error Handling Tests
    
    @Test func testInvalidPDFHandling() async throws {
        let scrubber = DocumentPIIScrubber()
        let nonExistentURL = URL(fileURLWithPath: "/tmp/nonexistent.pdf")
        
        do {
            let outputURL = createOutputURL(fileName: "test_invalid")
            _ = try scrubber.scrub(inputURL: nonExistentURL, outputURL: outputURL)
            #expect(Bool(false), "Should have thrown an error for non-existent PDF")
        } catch {
            // Expected behavior - should throw an error
            #expect(error is DocumentPIIScrubberError)
        }
    }
    
    @Test func testEmptyPDFHandling() async throws {
        // Create an empty PDF
        let emptyPDF = try createTestPDF(withText: "", fileName: "test_empty")
        let scrubber = DocumentPIIScrubber()
        
        let outputURL = createOutputURL(fileName: "test_empty")
        let result = try scrubber.scrub(inputURL: emptyPDF, outputURL: outputURL)
        
        // Should succeed but have no tokens
        #expect(scrubber.tokenMap.isEmpty)
        #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
        
        // Cleanup
        try? FileManager.default.removeItem(at: emptyPDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    // MARK: - Performance Tests
    
    @Test func testLargePDFPerformance() async throws {
        // Create a larger PDF with repeated content
        let largeText = String(repeating: """
        Contact: John Smith (john@example.com)
        Phone: (555) 123-4567
        Address: 123 Main St
        
        """, count: 100) // 100 repetitions
        
        let largePDF = try createTestPDF(withText: largeText, fileName: "test_large")
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["John Smith"]
        
        let startTime = Date()
        let outputURL = createOutputURL(fileName: "test_large")
        let result = try scrubber.scrub(inputURL: largePDF, outputURL: outputURL)
        let endTime = Date()
        
        let processingTime = endTime.timeIntervalSince(startTime)
        
        // Should complete within reasonable time (adjust threshold as needed)
        #expect(processingTime < 10.0, "Processing took too long: \(processingTime) seconds")
        
        // Verify it still works correctly
        #expect(!scrubber.tokenMap.isEmpty)
        #expect(FileManager.default.fileExists(atPath: result.outputURL.path))
        
        // Cleanup
        try? FileManager.default.removeItem(at: largePDF)
        try? FileManager.default.removeItem(at: result.outputURL)
    }
    
    // MARK: - Helper Methods
    
    #if canImport(UIKit)
    private func performOCR(on image: UIImage) async throws -> String {
        return try await withCheckedThrowingContinuation { continuation in
            guard let cgImage = image.cgImage else {
                continuation.resume(throwing: DocumentPIIScrubberError.renderingFailed)
                return
            }
            
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let recognizedText = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }.joined(separator: " ")
                
                continuation.resume(returning: recognizedText)
            }
            
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
    #elseif canImport(AppKit)
    private func performOCR(on image: NSImage) async throws -> String {
        return try await withCheckedThrowingContinuation { continuation in
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                continuation.resume(throwing: DocumentPIIScrubberError.renderingFailed)
                return
            }
            
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let recognizedText = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }.joined(separator: " ")
                
                continuation.resume(returning: recognizedText)
            }
            
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
    #endif
}

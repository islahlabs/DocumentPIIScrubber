import Foundation
import DocumentPIIScrubber

// MARK: - Example Usage

/// Example demonstrating how to use DocumentPIIScrubber
class DocumentPIIScrubberExample {
    
    func basicUsage() throws {
        // Create a scrubber with default configuration
        let scrubber = DocumentPIIScrubber()
        
        // Add custom terms to detect
        scrubber.userDictionary = [
            "Acme Corporation",
            "John Smith",
            "New York",
            "Confidential"
        ]
        
        // Define input and output URLs
        let inputURL = URL(fileURLWithPath: "/path/to/input.pdf")
        let outputURL = URL(fileURLWithPath: "/path/to/output.pdf")
        
        // Scrub the PDF
        let result = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
        
        print("Scrubbing completed!")
        print("Pages processed: \(result.pageCount)")
        print("PII items found: \(result.piiCount)")
        print("Token map: \(result.tokenMap)")
    }
    
    func customConfiguration() throws {
        // Create custom configuration
        let config = ScrubberConfiguration(
            dpi: 300,                    // Higher DPI for better quality
            redactionColor: UIColor.red, // Red redaction boxes
            tokenColor: UIColor.white,   // White token text
            tokenFontSize: 10,           // Fixed font size
            tokenPrefix: "SENSITIVE",    // Custom token prefix
            includeStyleInTokens: true   // Include style information in tokens
        )
        
        let scrubber = PDFPiiScrubber(configuration: config)
        
        // Process PDF with custom settings
        let inputURL = URL(fileURLWithPath: "/path/to/input.pdf")
        let outputURL = URL(fileURLWithPath: "/path/to/output.pdf")
        
        let result = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
        
        // Use the scrubbed PDF...
        print("Scrubbed PDF saved to: \(result.outputURL)")
    }
    
    func rehydrationExample() throws {
        let scrubber = DocumentPIIScrubber()
        
        // First, scrub a PDF
        let inputURL = URL(fileURLWithPath: "/path/to/input.pdf")
        let outputURL = URL(fileURLWithPath: "/path/to/output.pdf")
        let result = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
        
        // Later, when you receive text from your API (e.g., Markdown from OpenAI)
        let apiResponse = """
        # Document Analysis
        
        This document contains information about [[PII:NAME_1A]] who works at [[PII:ORG_1A]].
        Contact them at [[PII:EMAIL_1A]] or call [[PII:PHONE_1A]].
        
        The company is located in [[PII:PLACE_1A]].
        """
        
        // Rehydrate the text with original PII
        let rehydratedText = scrubber.rehydrate(text: apiResponse)
        
        print("Original API response:")
        print(apiResponse)
        print("\nRehydrated text:")
        print(rehydratedText)
    }
    
    func batchProcessing() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["Confidential", "Internal Use Only"]
        
        let inputDirectory = URL(fileURLWithPath: "/path/to/input/directory")
        let outputDirectory = URL(fileURLWithPath: "/path/to/output/directory")
        
        // Get all PDF files in input directory
        let fileManager = FileManager.default
        let pdfFiles = try fileManager.contentsOfDirectory(at: inputDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "pdf" }
        
        var totalPiiCount = 0
        var totalPages = 0
        
        for pdfFile in pdfFiles {
            let outputFile = outputDirectory.appendingPathComponent("scrubbed_\(pdfFile.lastPathComponent)")
            
            do {
                let result = try scrubber.scrub(inputURL: pdfFile, outputURL: outputFile)
                totalPiiCount += result.piiCount
                totalPages += result.pageCount
                
                print("Processed: \(pdfFile.lastPathComponent) - \(result.piiCount) PII items found")
            } catch {
                print("Error processing \(pdfFile.lastPathComponent): \(error)")
            }
        }
        
        print("Batch processing completed!")
        print("Total pages: \(totalPages)")
        print("Total PII items: \(totalPiiCount)")
    }
    
    func styleAwareExample() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Demonstrate dynamic style mapping
        let johnTitle = scrubber.makeToken(for: "NAME", original: "John")
        let johnLower = scrubber.makeToken(for: "NAME", original: "john")
        let johnUpper = scrubber.makeToken(for: "NAME", original: "JOHN")
        let johnAgain = scrubber.makeToken(for: "NAME", original: "John") // Duplicate
        
        print("Style-aware tokens:")
        print("'John' -> \(johnTitle)")
        print("'john' -> \(johnLower)")
        print("'JOHN' -> \(johnUpper)")
        print("'John' (again) -> \(johnAgain)")
        
        // Test rehydration preserves exact formatting
        let textWithTokens = "Hello \(johnTitle), \(johnLower), and \(johnUpper)!"
        let rehydrated = scrubber.rehydrate(text: textWithTokens)
        print("Rehydrated: \(rehydrated)")
        // Output: "Hello John, john, and JOHN!"
    }
    
    func errorHandling() {
        let scrubber = DocumentPIIScrubber()
        
        do {
            let inputURL = URL(fileURLWithPath: "/nonexistent/file.pdf")
            let outputURL = URL(fileURLWithPath: "/path/to/output.pdf")
            
            _ = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
        } catch PDFPiiScrubberError.unableToOpenPDF {
            print("Could not open the PDF file")
        } catch PDFPiiScrubberError.unableToCreateOutputPDF {
            print("Could not create the output PDF file")
        } catch PDFPiiScrubberError.invalidPageBounds {
            print("Invalid page bounds detected")
        } catch PDFPiiScrubberError.renderingFailed {
            print("Failed to render PDF page")
        } catch {
            print("Unexpected error: \(error)")
        }
    }
}

// MARK: - Integration Example

/// Example showing integration with a typical workflow
class WorkflowExample {
    
    func completeWorkflow() throws {
        // Step 1: Scrub PDF on device
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["John Doe", "Acme Corp", "Confidential"]
        
        let inputURL = URL(fileURLWithPath: "/path/to/sensitive-document.pdf")
        let scrubbedURL = URL(fileURLWithPath: "/path/to/scrubbed-document.pdf")
        
        let scrubResult = try scrubber.scrub(inputURL: inputURL, outputURL: scrubbedURL)
        
        // Step 2: Send scrubbed PDF to your API
        // (This would be your actual API call)
        let apiResponse = simulateAPICall(scrubbedPDF: scrubbedURL)
        
        // Step 3: Export PII mappings for use elsewhere in your app
        if let piiExport = scrubber.exportPIIMappings() {
            print("\n📊 PII Export Summary:")
            print("• Total PII items: \(piiExport.statistics.totalPIICount)")
            print("• Categories found: \(Array(piiExport.statistics.categoryCounts.keys).sorted())")
            print("• Document: \(piiExport.documentMetadata.fileName ?? "Unknown")")
            
            // Export as JSON for API usage
            do {
                let jsonData = try scrubber.exportAsJSON()
                let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                let exportURL = documentsURL.appendingPathComponent("pii_mappings.json")
                try jsonData.write(to: exportURL)
                print("• Exported to: \(exportURL.path)")
            } catch {
                print("• Export failed: \(error)")
            }
        }
        
        // Step 4: Rehydrate the response
        let finalText = scrubber.rehydrate(text: apiResponse)
        
        print("\nFinal processed text:")
        print(finalText)
    }
    
    /// Demonstrates PII export and cross-app usage
    func exportAndReuseExample() {
        print("\n🔄 PII Export and Reuse Example")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["ACME Corp", "Project Phoenix"]
        
        // Simulate processing multiple documents
        print("Processing documents and building PII knowledge base...")
        
        // Document 1: Employee info
        _ = scrubber.makeToken(for: "NAME", original: "Sarah Connor")
        _ = scrubber.makeToken(for: "EMAIL", original: "sarah.connor@acme.com")
        _ = scrubber.makeToken(for: "USER", original: "ACME Corp")
        
        // Document 2: Different style variations
        _ = scrubber.makeToken(for: "NAME", original: "sarah connor") // lowercase
        _ = scrubber.makeToken(for: "PHONE", original: "(555) 123-4567")
        _ = scrubber.makeToken(for: "USER", original: "Project Phoenix")
        
        // Export the accumulated PII knowledge
        guard let piiExport = scrubber.exportPIIMappings() else {
            print("❌ No PII data to export")
            return
        }
        
        print("✅ Exported \(piiExport.mappings.count) PII mappings")
        
        // Use Case 1: Analytics Dashboard
        print("\n📊 Analytics Dashboard Data:")
        for (category, count) in piiExport.statistics.categoryCounts.sorted(by: { $0.key < $1.key }) {
            print("• \(category): \(count) instances")
        }
        
        // Use Case 2: Form Auto-fill Suggestions
        print("\n📝 Auto-fill Suggestions:")
        let nameTokens = piiExport.mappings.filter { $0.category == "NAME" }
        for mapping in nameTokens {
            print("• Detected name pattern: \(mapping.original)")
            if mapping.styleVariations.count > 1 {
                print("  └─ Style variations: \(mapping.styleVariations.joined(separator: ", "))")
            }
        }
        
        // Use Case 3: Export for different purposes
        do {
            // Export only contact info for CRM integration
            let contactData = try scrubber.exportAsJSON(categories: ["EMAIL", "PHONE"])
            print("✅ Contact info exported: \(contactData.count) bytes")
            
            // Export secure bundle for backup
            let secureBundle = try scrubber.exportAsSecureBundle(password: "backup_key_2023")
            print("✅ Secure backup created: \(secureBundle.count) bytes")
            
        } catch {
            print("❌ Export failed: \(error)")
        }
        
        print("\n🎯 Use cases for exported PII mappings:")
        print("• Consistent tokenization across app features")
        print("• Privacy compliance reporting")
        print("• User data audit trails")
        print("• Machine learning training data preparation")
        print("• Cross-device PII pattern synchronization")
    }
    
    private func simulateAPICall(scrubbedPDF: URL) -> String {
        // This simulates what your API would return after processing the scrubbed PDF
        return """
        # Document Summary
        
        This document discusses [[PII:NAME_1A]] from [[PII:ORG_1A]].
        
        Key points:
        - Contact: [[PII:EMAIL_1A]]
        - Location: [[PII:PLACE_1A]]
        - Classification: [[PII:USER_1A]]
        
        The document contains sensitive information that has been properly redacted.
        """
    }
}

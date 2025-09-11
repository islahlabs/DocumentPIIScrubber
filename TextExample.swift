import Foundation
import DocumentPIIScrubber

// MARK: - Text Scrubbing Example

/// Example demonstrating how to use DocumentPIIScrubber for plain text
class TextScrubbingExample {
    
    func basicTextScrubbing() throws {
        print("🔤 Basic Text Scrubbing Example")
        print("=" * 50)
        
        // Create a scrubber
        let scrubber = DocumentPIIScrubber()
        
        // Add custom terms to detect
        scrubber.userDictionary = ["Acme Corporation", "Project Alpha", "Confidential"]
        
        // Sample text with PII
        let text = """
        Hello John Smith,
        
        Your email address is john.smith@acmecorp.com and your phone number is (555) 123-4567.
        Please contact us at our office located at 123 Main Street, New York, NY 10001.
        
        This document is from Acme Corporation regarding Project Alpha.
        Please keep this information confidential.
        
        Best regards,
        Jane Doe
        """
        
        print("Original text:")
        print(text)
        print("\n" + "=" * 50)
        
        // Scrub the text
        let result = try scrubber.scrubText(text)
        
        print("Scrubbed text:")
        print(result.scrubbedText)
        print("\n" + "=" * 50)
        
        print("Statistics:")
        print("• PII items found: \(result.piiCount)")
        print("• Tokens generated: \(result.tokenMap.count)")
        
        print("\nToken mappings:")
        for (token, original) in result.tokenMap {
            print("• \(token) → \(original)")
        }
        
        print("\n" + "=" * 50)
        
        // Test rehydration
        print("Rehydrated text:")
        let rehydrated = scrubber.rehydrate(text: result.scrubbedText)
        print(rehydrated)
        
        // Verify rehydration works correctly
        print("\nRehydration successful: \(rehydrated == text)")
    }
    
    func textScrubbingWithConfiguration() throws {
        print("\n🔧 Text Scrubbing with Custom Configuration")
        print("=" * 50)
        
        // Create scrubber with custom configuration
        let config = ScrubberConfiguration(
            tokenPrefix: "SENSITIVE",
            includeStyleInTokens: false
        )
        let scrubber = DocumentPIIScrubber(configuration: config)
        
        let text = "Contact Alice Johnson at alice@company.com or call 555-987-6543"
        let result = try scrubber.scrubText(text)
        
        print("Original: \(text)")
        print("Scrubbed: \(result.scrubbedText)")
        print("Tokens: \(Array(result.tokenMap.keys))")
    }
    
    func textScrubbingExport() throws {
        print("\n📊 Text Scrubbing with Export")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["TechCorp Inc", "Secret Project"]
        
        let text = "Bob Wilson (bob@techcorp.com) is working on Secret Project at TechCorp Inc"
        _ = try scrubber.scrubText(text)
        
        // Export PII data
        if let export = scrubber.exportPIIMappings() {
            print("Export Statistics:")
            print("• Total PII items: \(export.statistics.totalPIICount)")
            print("• Categories: \(export.statistics.categoryCounts)")
            print("• Average confidence: \(export.statistics.averageConfidence * 100)%")
            
            print("\nDetected PII:")
            for mapping in export.mappings {
                print("• \(mapping.original) (\(mapping.category)) → \(mapping.token)")
            }
        }
    }
    
    func runAllExamples() {
        do {
            try basicTextScrubbing()
            try textScrubbingWithConfiguration()
            try textScrubbingExport()
        } catch {
            print("Error: \(error)")
        }
    }
}

// Run the examples
let example = TextScrubbingExample()
example.runAllExamples()

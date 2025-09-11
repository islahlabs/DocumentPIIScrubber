import Foundation
import DocumentPIIScrubber

/// Example demonstrating the PII export functionality
/// This shows how to export, save, and reimport PII mappings for use across your app
class PIIExportExample {
    
    /// Basic PII export example
    static func basicExportExample() {
        print("🔐 Basic PII Export Example")
        print("=" * 50)
        
        // Create and configure scrubber
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["ACME Corp", "Project Alpha", "Jane Smith"]
        
        // Simulate processing a document (normally you'd call scrub(inputURL:outputURL:))
        // For demo, we'll create tokens manually
        let johnToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John Smith")
        let emailToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "john@acmecorp.com")
        let companyToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "USER", original: "ACME Corp")
        
        print("Generated tokens:")
        print("• \(johnToken) -> John Smith")
        print("• \(emailToken) -> john@acmecorp.com")
        print("• \(companyToken) -> ACME Corp")
        
        // Export PII mappings
        guard let piiExport = scrubber.exportPIIMappings() else {
            print("❌ No PII data to export")
            return
        }
        
        print("\n📊 Export Statistics:")
        print("• Total PII items: \(piiExport.statistics.totalPIICount)")
        print("• Categories: \(piiExport.statistics.categoryCounts)")
        print("• Average confidence: \(String(format: "%.1f%%", piiExport.statistics.averageConfidence * 100))")
        
        print("\n✅ PII export successful!")
    }
    
    /// JSON export and save example
    static func jsonExportExample() {
        print("\n📄 JSON Export Example")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        
        // Create sample data
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Alice Johnson")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "alice@company.com")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "(555) 123-4567")
        
        do {
            // Export as JSON
            let jsonData = try scrubber.exportAsJSON()
            
            // Save to file
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let jsonURL = documentsPath.appendingPathComponent("pii_export.json")
            
            try jsonData.write(to: jsonURL)
            print("✅ JSON export saved to: \(jsonURL.path)")
            
            // Verify file size
            let fileSize = try FileManager.default.attributesOfItem(atPath: jsonURL.path)[.size] as! Int64
            print("📏 File size: \(fileSize) bytes")
            
            // Preview JSON content (first 200 characters)
            if let jsonString = String(data: jsonData, encoding: .utf8) {
                let preview = String(jsonString.prefix(200))
                print("📋 JSON preview:\n\(preview)...")
            }
            
        } catch {
            print("❌ JSON export failed: \(error)")
        }
    }
    
    /// Category filtering example
    static func categoryFilterExample() {
        print("\n🏷️  Category Filtering Example")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        
        // Create diverse PII data
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Bob Wilson")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "bob@test.com")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "555-0123")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "ADDRESS", original: "123 Main St")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "ORG", original: "TechCorp Inc")
        
        // Export all categories
        let allExport = scrubber.exportPIIMappings()
        print("All categories: \(allExport?.statistics.totalPIICount ?? 0) items")
        
        // Export only contact info
        let contactExport = scrubber.exportPIIMappings(categories: ["EMAIL", "PHONE"])
        print("Contact info only: \(contactExport?.statistics.totalPIICount ?? 0) items")
        
        // Export only names and organizations
        let identityExport = scrubber.exportPIIMappings(categories: ["NAME", "ORG"])
        print("Identity info only: \(identityExport?.statistics.totalPIICount ?? 0) items")
        
        do {
            // Export filtered data as JSON
            let contactJSON = try scrubber.exportAsJSON(categories: ["EMAIL", "PHONE"])
            print("✅ Contact info exported: \(contactJSON.count) bytes")
        } catch {
            print("❌ Filtered export failed: \(error)")
        }
    }
    
    /// Property List export example
    static func propertyListExample() {
        print("\n📋 Property List Export Example")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        
        // Create sample data
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Charlie Brown")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "charlie@peanuts.com")
        
        do {
            // Export as Property List
            let plistData = try scrubber.exportAsPropertyList()
            
            // Save to file
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let plistURL = documentsPath.appendingPathComponent("pii_export.plist")
            
            try plistData.write(to: plistURL)
            print("✅ Property List export saved to: \(plistURL.path)")
            
            // Verify it can be read back
            let readData = try Data(contentsOf: plistURL)
            let decodedExport = try PropertyListDecoder().decode(PIIExport.self, from: readData)
            print("✅ Verification: \(decodedExport.mappings.count) mappings read back")
            
        } catch {
            print("❌ Property List export failed: \(error)")
        }
    }
    
    /// Secure bundle export example (simplified version)
    static func secureBundleExample() {
        print("\n🔒 Secure Bundle Export Example")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        
        // Create sensitive data
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Diana Prince")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "diana@themyscira.gov")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "USER", original: "Wonder Woman")
        
        let password = "super_secret_password_123"
        
        do {
            // Export as secure bundle
            let bundleData = try scrubber.exportAsSecureBundle(password: password)
            
            // Save to file
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let bundleURL = documentsPath.appendingPathComponent("secure_pii_export.bundle")
            
            try bundleData.write(to: bundleURL)
            print("✅ Secure bundle saved to: \(bundleURL.path)")
            print("🔐 Bundle size: \(bundleData.count) bytes")
            
            // Import and verify
            let bundleContents = try Data(contentsOf: bundleURL)
            let importedExport = try PDFPiiScrubber.importSecureBundle(bundleData: bundleContents, password: password)
            
            print("✅ Import successful: \(importedExport.mappings.count) mappings recovered")
            print("📊 Recovered categories: \(importedExport.statistics.categoryCounts)")
            
        } catch {
            print("❌ Secure bundle operation failed: \(error)")
        }
    }
    
    /// Cross-app usage example
    static func crossAppUsageExample() {
        print("\n🔄 Cross-App Usage Example")
        print("=" * 50)
        
        // Scenario: Export PII mappings from one part of your app
        // and use them in another part (e.g., form auto-fill, analytics, etc.)
        
        let scrubber = DocumentPIIScrubber()
        
        // Simulate processing multiple documents
        print("Processing Document 1...")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Emma Watson")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "emma@hogwarts.edu")
        
        print("Processing Document 2...")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "emma watson") // Different style
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "+44 20 1234 5678")
        
        // Export all discovered PII
        guard let piiExport = scrubber.exportPIIMappings() else {
            print("❌ No PII to export")
            return
        }
        
        print("\n📋 Discovered PII patterns:")
        for mapping in piiExport.mappings {
            print("• \(mapping.category): \(mapping.original) -> \(mapping.token)")
            if mapping.styleVariations.count > 1 {
                print("  └─ Style variations: \(mapping.styleVariations)")
            }
        }
        
        // Use cases for exported data:
        print("\n🎯 Potential use cases:")
        print("• Auto-fill forms with detected patterns")
        print("• Analytics dashboard showing PII categories")
        print("• Audit trail of what was scrubbed")
        print("• Consistent tokenization across documents")
        print("• User privacy settings based on detected PII types")
        
        // Example: Create a user privacy summary
        let categories = Set(piiExport.mappings.map { $0.category })
        print("\n🛡️  Privacy Summary:")
        print("We detected and protected \(categories.count) types of sensitive information:")
        for category in categories.sorted() {
            let count = piiExport.mappings.filter { $0.category == category }.count
            print("• \(category): \(count) instances")
        }
    }
    
    /// Performance and best practices example
    static func bestPracticesExample() {
        print("\n⚡ Performance & Best Practices")
        print("=" * 50)
        
        let scrubber = DocumentPIIScrubber()
        
        // Best Practice 1: Reset between documents
        print("1. Always reset scrubber between documents:")
        scrubber.reset()
        print("   ✅ scrubber.reset() called")
        
        // Best Practice 2: Export after processing
        print("\n2. Export PII mappings after processing:")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Test User")
        
        let startTime = Date()
        let export = scrubber.exportPIIMappings()
        let exportTime = Date().timeIntervalSince(startTime)
        
        print("   ✅ Export completed in \(String(format: "%.3f", exportTime * 1000))ms")
        
        // Best Practice 3: Choose appropriate export format
        print("\n3. Choose the right export format:")
        print("   • JSON: Human-readable, web APIs, debugging")
        print("   • PropertyList: iOS/macOS native, UserDefaults")
        print("   • Secure Bundle: Sensitive data, cross-device sync")
        
        // Best Practice 4: Handle errors gracefully
        print("\n4. Error handling:")
        do {
            _ = try scrubber.exportAsJSON(categories: ["NONEXISTENT"])
        } catch PIIExportError.noDataToExport {
            print("   ✅ Gracefully handled empty export")
        } catch {
            print("   ❌ Unexpected error: \(error)")
        }
        
        // Best Practice 5: Memory management
        print("\n5. Memory management:")
        print("   • Export data size: ~\(export?.mappings.count ?? 0) mappings")
        print("   • Consider pagination for large datasets")
        print("   • Clean up exports when no longer needed")
    }
    
    /// Run all examples
    static func runAllExamples() {
        print("🚀 PDFPiiScrubber Export Examples")
        print("=" * 80)
        
        basicExportExample()
        jsonExportExample()
        categoryFilterExample()
        propertyListExample()
        secureBundleExample()
        crossAppUsageExample()
        bestPracticesExample()
        
        print("\n🎉 All examples completed!")
        print("Check your Documents folder for exported files.")
    }
}

// MARK: - Helper Extension

extension String {
    static func *(lhs: String, rhs: Int) -> String {
        return String(repeating: lhs, count: rhs)
    }
}

// MARK: - Usage

// Uncomment to run examples:
// PIIExportExample.runAllExamples()

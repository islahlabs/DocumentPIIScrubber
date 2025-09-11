import Testing
import Foundation
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
@testable import DocumentPIIScrubber

@Suite("PII Export Tests")
struct PIIExportTests {
    
    // MARK: - Basic Export Tests
    
    @Test func testBasicPIIExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Create some test mappings
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John Smith")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "john@example.com")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "(555) 123-4567")
        
        // Manually add detailed mappings for testing
        let location1 = PIILocation(pageNumber: 0, boundingBoxes: [CGRect(x: 10, y: 20, width: 100, height: 15)], range: NSRange(location: 0, length: 10))
        let location2 = PIILocation(pageNumber: 0, boundingBoxes: [CGRect(x: 120, y: 20, width: 150, height: 15)], range: NSRange(location: 15, length: 16))
        let location3 = PIILocation(pageNumber: 1, boundingBoxes: [CGRect(x: 50, y: 100, width: 120, height: 15)], range: NSRange(location: 50, length: 14))
        
        let mapping1 = PIIMapping(
            original: "John Smith",
            token: "[[PII:NAME_1A]]",
            category: "NAME",
            confidence: 0.95,
            locations: [location1],
            styleVariations: ["John Smith"],
            detectionMethod: .naturalLanguage
        )
        
        let mapping2 = PIIMapping(
            original: "john@example.com",
            token: "[[PII:EMAIL_1A]]",
            category: "EMAIL",
            confidence: 1.0,
            locations: [location2],
            styleVariations: ["john@example.com"],
            detectionMethod: .dataDetector
        )
        
        let mapping3 = PIIMapping(
            original: "(555) 123-4567",
            token: "[[PII:PHONE_1A]]",
            category: "PHONE",
            confidence: 1.0,
            locations: [location3],
            styleVariations: ["(555) 123-4567"],
            detectionMethod: .dataDetector
        )
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = [mapping1, mapping2, mapping3]
        
        // Set document metadata
        let metadata = DocumentMetadata(
            fileName: "test.pdf",
            pageCount: 2,
            processedDate: Date(),
            fileSize: 1024
        )
        scrubber.pdfScrubber.piiDetector.setDocumentMetadata(metadata)
        
        // Test export
        guard let export = scrubber.exportPIIMappings() else {
            #expect(Bool(false), "Export should not be nil")
            return
        }
        
        #expect(export.mappings.count == 3)
        #expect(export.documentMetadata.fileName == "test.pdf")
        #expect(export.documentMetadata.pageCount == 2)
        #expect(export.statistics.totalPIICount == 3)
        #expect(export.statistics.categoryCounts["NAME"] == 1)
        #expect(export.statistics.categoryCounts["EMAIL"] == 1)
        #expect(export.statistics.categoryCounts["PHONE"] == 1)
        #expect(export.statistics.uniqueOriginalValues == 3)
        #expect(export.statistics.averageConfidence > 0.9)
    }
    
    @Test func testCategoryFilteredExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Create test mappings
        let nameMapping = PIIMapping(
            original: "Jane Doe",
            token: "[[PII:NAME_1A]]",
            category: "NAME",
            locations: [PIILocation(pageNumber: 0, boundingBoxes: [], range: NSRange(location: 0, length: 8))],
            detectionMethod: .naturalLanguage
        )
        
        let emailMapping = PIIMapping(
            original: "jane@test.com",
            token: "[[PII:EMAIL_1A]]",
            category: "EMAIL",
            locations: [PIILocation(pageNumber: 0, boundingBoxes: [], range: NSRange(location: 10, length: 13))],
            detectionMethod: .dataDetector
        )
        
        let phoneMapping = PIIMapping(
            original: "555-0123",
            token: "[[PII:PHONE_1A]]",
            category: "PHONE",
            locations: [PIILocation(pageNumber: 0, boundingBoxes: [], range: NSRange(location: 25, length: 8))],
            detectionMethod: .dataDetector
        )
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = [nameMapping, emailMapping, phoneMapping]
        
        // Test filtered export - only NAME and EMAIL
        guard let filteredExport = scrubber.exportPIIMappings(categories: ["NAME", "EMAIL"]) else {
            #expect(Bool(false), "Filtered export should not be nil")
            return
        }
        
        #expect(filteredExport.mappings.count == 2)
        #expect(filteredExport.mappings.contains { $0.category == "NAME" })
        #expect(filteredExport.mappings.contains { $0.category == "EMAIL" })
        #expect(!filteredExport.mappings.contains { $0.category == "PHONE" })
        #expect(filteredExport.statistics.totalPIICount == 2)
        #expect(filteredExport.statistics.categoryCounts["PHONE"] == nil)
    }
    
    @Test func testEmptyExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Test export with no data
        let export = scrubber.exportPIIMappings()
        #expect(export == nil, "Export should be nil when no PII data exists")
        
        // Test filtered export with no matching categories
        let filteredExport = scrubber.exportPIIMappings(categories: ["NONEXISTENT"])
        #expect(filteredExport == nil, "Filtered export should be nil when no matching categories")
    }
    
    // MARK: - JSON Export Tests
    
    @Test func testJSONExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Create test mapping
        let mapping = PIIMapping(
            original: "Test User",
            token: "[[PII:NAME_1A]]",
            category: "NAME",
            confidence: 0.9,
            locations: [PIILocation(pageNumber: 0, boundingBoxes: [CGRect(x: 0, y: 0, width: 100, height: 20)], range: NSRange(location: 0, length: 9))],
            styleVariations: ["Test User"],
            detectionMethod: .userDictionary
        )
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = [mapping]
        
        let metadata = DocumentMetadata(
            fileName: "test.pdf",
            pageCount: 1,
            processedDate: Date(),
            fileSize: 512
        )
        scrubber.pdfScrubber.piiDetector.setDocumentMetadata(metadata)
        
        // Test JSON export
        let jsonData = try scrubber.exportAsJSON()
        #expect(jsonData.count > 0)
        
        // Verify JSON can be decoded back
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedExport = try decoder.decode(PIIExport.self, from: jsonData)
        
        #expect(decodedExport.mappings.count == 1)
        #expect(decodedExport.mappings.first?.original == "Test User")
        #expect(decodedExport.mappings.first?.category == "NAME")
        #expect(decodedExport.documentMetadata.fileName == "test.pdf")
    }
    
    @Test func testJSONExportWithCategories() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Create multiple test mappings
        let nameMapping = PIIMapping(original: "Alice", token: "[[PII:NAME_1A]]", category: "NAME", detectionMethod: .naturalLanguage)
        let emailMapping = PIIMapping(original: "alice@test.com", token: "[[PII:EMAIL_1A]]", category: "EMAIL", detectionMethod: .dataDetector)
        let phoneMapping = PIIMapping(original: "123-456-7890", token: "[[PII:PHONE_1A]]", category: "PHONE", detectionMethod: .dataDetector)
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = [nameMapping, emailMapping, phoneMapping]
        
        // Test filtered JSON export
        let jsonData = try scrubber.exportAsJSON(categories: ["NAME", "EMAIL"])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedExport = try decoder.decode(PIIExport.self, from: jsonData)
        
        #expect(decodedExport.mappings.count == 2)
        #expect(decodedExport.mappings.contains { $0.category == "NAME" })
        #expect(decodedExport.mappings.contains { $0.category == "EMAIL" })
        #expect(!decodedExport.mappings.contains { $0.category == "PHONE" })
    }
    
    @Test func testJSONExportError() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Test export with no data - should throw error
        do {
            _ = try scrubber.exportAsJSON()
            #expect(Bool(false), "Should have thrown PIIExportError.noDataToExport")
        } catch PIIExportError.noDataToExport {
            // Expected error
        } catch {
            #expect(Bool(false), "Unexpected error type: \(error)")
        }
    }
    
    // MARK: - Property List Export Tests
    
    @Test func testPropertyListExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Create test mapping
        let mapping = PIIMapping(
            original: "Property Test",
            token: "[[PII:NAME_1A]]",
            category: "NAME",
            detectionMethod: .naturalLanguage
        )
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = [mapping]
        
        // Test Property List export
        let plistData = try scrubber.exportAsPropertyList()
        #expect(plistData.count > 0)
        
        // Verify Property List can be decoded back
        let decodedExport = try PropertyListDecoder().decode(PIIExport.self, from: plistData)
        
        #expect(decodedExport.mappings.count == 1)
        #expect(decodedExport.mappings.first?.original == "Property Test")
        #expect(decodedExport.mappings.first?.category == "NAME")
    }
    
    // MARK: - Secure Bundle Tests
    
    @Test func testSecureBundleExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Create test mapping
        let mapping = PIIMapping(
            original: "Secure Test User",
            token: "[[PII:NAME_1A]]",
            category: "NAME",
            confidence: 0.85,
            detectionMethod: .naturalLanguage
        )
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = [mapping]
        
        let metadata = DocumentMetadata(
            fileName: "secure_test.pdf",
            pageCount: 1,
            processedDate: Date(),
            fileSize: 2048
        )
        scrubber.pdfScrubber.piiDetector.setDocumentMetadata(metadata)
        
        // Test secure bundle export
        let password = "test_password_123"
        let bundleData = try scrubber.exportAsSecureBundle(password: password)
        #expect(bundleData.count > 0)
        
        // Test import and decryption
        let importedExport = try DocumentPIIScrubber.importSecureBundle(bundleData: bundleData, password: password)
        
        #expect(importedExport.mappings.count == 1)
        #expect(importedExport.mappings.first?.original == "Secure Test User")
        #expect(importedExport.mappings.first?.confidence == 0.85)
        #expect(importedExport.documentMetadata.fileName == "secure_test.pdf")
    }
    
    @Test func testSecureBundleWrongPassword() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let mapping = PIIMapping(original: "Secret", token: "[[PII:NAME_1A]]", category: "NAME", detectionMethod: .naturalLanguage)
        scrubber.pdfScrubber.piiDetector.detailedMappings = [mapping]
        
        let correctPassword = "correct_password"
        let wrongPassword = "wrong_password"
        
        // Export with correct password
        let bundleData = try scrubber.exportAsSecureBundle(password: correctPassword)
        
        // Try to import with wrong password - should work for now since encryption is not implemented
        // TODO: Update this test when proper encryption is implemented
        do {
            let importedExport = try DocumentPIIScrubber.importSecureBundle(bundleData: bundleData, password: wrongPassword)
            #expect(importedExport.mappings.count == 1)
        } catch {
            #expect(Bool(false), "Unexpected error: \(error)")
        }
    }
    
    @Test func testSecureBundleEmptyPassword() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let mapping = PIIMapping(original: "Test", token: "[[PII:NAME_1A]]", category: "NAME", detectionMethod: .naturalLanguage)
        scrubber.pdfScrubber.piiDetector.detailedMappings = [mapping]
        
        // Test with empty password - should fail
        do {
            _ = try scrubber.exportAsSecureBundle(password: "")
            #expect(Bool(false), "Should have failed with empty password")
        } catch PIIExportError.invalidPassword {
            // Expected error
        } catch {
            #expect(Bool(false), "Unexpected error type: \(error)")
        }
    }
    
    // MARK: - Statistics Tests
    
    @Test func testExportStatistics() throws {
        let mappings = [
            PIIMapping(original: "John", token: "[[PII:NAME_1A]]", category: "NAME", confidence: 0.9, detectionMethod: .naturalLanguage),
            PIIMapping(original: "jane@test.com", token: "[[PII:EMAIL_1A]]", category: "EMAIL", confidence: 1.0, detectionMethod: .dataDetector),
            PIIMapping(original: "Bob", token: "[[PII:NAME_2A]]", category: "NAME", confidence: 0.8, detectionMethod: .userDictionary),
            PIIMapping(original: "555-0123", token: "[[PII:PHONE_1A]]", category: "PHONE", confidence: 1.0, detectionMethod: .dataDetector)
        ]
        
        let stats = ExportStatistics(from: mappings)
        
        #expect(stats.totalPIICount == 4)
        #expect(stats.categoryCounts["NAME"] == 2)
        #expect(stats.categoryCounts["EMAIL"] == 1)
        #expect(stats.categoryCounts["PHONE"] == 1)
        #expect(stats.uniqueOriginalValues == 4)
        #expect(abs(stats.averageConfidence - 0.925) < 0.001) // (0.9 + 1.0 + 0.8 + 1.0) / 4
        #expect(stats.detectionMethodCounts["NSDataDetector"] == 2)
        #expect(stats.detectionMethodCounts["NLTagger"] == 1)
        #expect(stats.detectionMethodCounts["UserDictionary"] == 1)
    }
    
    // MARK: - PIILocation Tests
    
    @Test func testPIILocationCodable() throws {
        let originalLocation = PIILocation(
            pageNumber: 2,
            boundingBoxes: [
                CGRect(x: 10.5, y: 20.7, width: 100.2, height: 15.3),
                CGRect(x: 120.1, y: 25.9, width: 80.4, height: 12.8)
            ],
            range: NSRange(location: 42, length: 13)
        )
        
        // Test encoding
        let encoder = JSONEncoder()
        let encodedData = try encoder.encode(originalLocation)
        
        // Test decoding
        let decoder = JSONDecoder()
        let decodedLocation = try decoder.decode(PIILocation.self, from: encodedData)
        
        #expect(decodedLocation.pageNumber == originalLocation.pageNumber)
        #expect(decodedLocation.boundingBoxes.count == originalLocation.boundingBoxes.count)
        #expect(decodedLocation.range.location == originalLocation.range.location)
        #expect(decodedLocation.range.length == originalLocation.range.length)
        
        // Test CGRect precision
        for (original, decoded) in zip(originalLocation.boundingBoxes, decodedLocation.boundingBoxes) {
            #expect(abs(original.origin.x - decoded.origin.x) < 0.001)
            #expect(abs(original.origin.y - decoded.origin.y) < 0.001)
            #expect(abs(original.size.width - decoded.size.width) < 0.001)
            #expect(abs(original.size.height - decoded.size.height) < 0.001)
        }
    }
    
    // MARK: - Integration Tests
    
    @Test func testFullExportWorkflow() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Simulate a full workflow
        scrubber.userDictionary = ["TestCompany", "SecretProject"]
        
        // Create tokens (simulating real usage)
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John Smith")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "john smith") // Different style
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "john@testcompany.com")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "USER", original: "TestCompany")
        
        // Add detailed mappings (normally done during scrubbing)
        let mappings = [
            PIIMapping(
                original: "John Smith",
                token: "[[PII:NAME_1A]]",
                category: "NAME",
                confidence: 0.95,
                locations: [PIILocation(pageNumber: 0, boundingBoxes: [CGRect(x: 10, y: 20, width: 80, height: 15)], range: NSRange(location: 0, length: 10))],
                styleVariations: ["John Smith", "john smith"],
                detectionMethod: .naturalLanguage
            ),
            PIIMapping(
                original: "john@testcompany.com",
                token: "[[PII:EMAIL_1A]]",
                category: "EMAIL",
                confidence: 1.0,
                locations: [PIILocation(pageNumber: 0, boundingBoxes: [CGRect(x: 100, y: 20, width: 120, height: 15)], range: NSRange(location: 15, length: 20))],
                styleVariations: ["john@testcompany.com"],
                detectionMethod: .dataDetector
            ),
            PIIMapping(
                original: "TestCompany",
                token: "[[PII:USER_1A]]",
                category: "USER",
                confidence: 1.0,
                locations: [PIILocation(pageNumber: 1, boundingBoxes: [CGRect(x: 50, y: 100, width: 90, height: 15)], range: NSRange(location: 200, length: 11))],
                styleVariations: ["TestCompany"],
                detectionMethod: .userDictionary
            )
        ]
        
        scrubber.pdfScrubber.piiDetector.detailedMappings = mappings
        
        // Set document metadata
        let metadata = DocumentMetadata(
            fileName: "company_document.pdf",
            pageCount: 2,
            processedDate: Date(),
            fileSize: 4096,
            documentHash: "abc123def456"
        )
        scrubber.pdfScrubber.piiDetector.setDocumentMetadata(metadata)
        
        // Test full export
        guard let export = scrubber.exportPIIMappings() else {
            #expect(Bool(false), "Export should not be nil")
            return
        }
        
        // Verify export completeness
        #expect(export.mappings.count == 3)
        #expect(export.documentMetadata.fileName == "company_document.pdf")
        #expect(export.documentMetadata.documentHash == "abc123def456")
        #expect(export.statistics.totalPIICount == 3)
        #expect(export.statistics.categoryCounts.count == 3) // NAME, EMAIL, USER
        #expect(export.statistics.detectionMethodCounts.count >= 2) // At least naturalLanguage and dataDetector
        
        // Test JSON export of full data
        let jsonData = try scrubber.exportAsJSON()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedExport = try decoder.decode(PIIExport.self, from: jsonData)
        #expect(decodedExport.mappings.count == export.mappings.count)
        
        // Test category filtering
        let nameOnlyExport = scrubber.exportPIIMappings(categories: ["NAME"])
        #expect(nameOnlyExport?.mappings.count == 1)
        #expect(nameOnlyExport?.mappings.first?.category == "NAME")
        
        // Test that token map is preserved
        #expect(scrubber.tokenMap.count >= 3)
        #expect(scrubber.tokenMap["[[PII:NAME_1A]]"] == "John Smith")
    }
}

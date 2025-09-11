import Testing
@testable import DocumentPIIScrubber

struct TextScrubberTests {
    
    @Test func testBasicTextScrubbing() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let inputText = "Hello John Smith, your email is john@example.com and phone is 555-123-4567"
        let result = try scrubber.scrubText(inputText)
        
        // Verify PII was detected and replaced
        #expect(result.piiCount > 0)
        #expect(result.scrubbedText != inputText)
        #expect(result.scrubbedText.contains("[[PII:"))
        #expect(result.tokenMap.count > 0)
        
        // Verify rehydration works
        let rehydrated = scrubber.rehydrate(text: result.scrubbedText)
        #expect(rehydrated == inputText)
    }
    
    @Test func testTextScrubResult() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let inputText = "Contact Jane Doe at jane@company.com"
        let result = try scrubber.scrubText(inputText)
        
        #expect(result.originalText == inputText)
        #expect(result.scrubbedText.contains("[[PII:"))
        #expect(result.piiCount >= 2) // Name and email
        #expect(!result.tokenMap.isEmpty)
    }
    
    @Test func testTextScrubbingWithUserDictionary() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["Acme Corp", "Project Alpha"]
        scrubber.reset()
        
        let inputText = "This document is from Acme Corp regarding Project Alpha"
        let result = try scrubber.scrubText(inputText)
        
        #expect(result.piiCount >= 2) // Should detect both custom terms
        #expect(result.scrubbedText.contains("[[PII:USER_"))
    }
    
    @Test func testTextScrubbingEmptyString() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let result = try scrubber.scrubText("")
        
        #expect(result.originalText == "")
        #expect(result.scrubbedText == "")
        #expect(result.piiCount == 0)
        #expect(result.tokenMap.isEmpty)
    }
    
    @Test func testTextScrubbingNoPII() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let inputText = "This is just a regular sentence with no personal information"
        let result = try scrubber.scrubText(inputText)
        
        #expect(result.originalText == inputText)
        #expect(result.scrubbedText == inputText)
        #expect(result.piiCount == 0)
        #expect(result.tokenMap.isEmpty)
    }
    
    @Test func testTextScrubbingWithCustomConfiguration() throws {
        let config = ScrubberConfiguration(
            tokenPrefix: "SENSITIVE",
            includeStyleInTokens: false
        )
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.reset()
        
        let inputText = "Email: test@example.com"
        let result = try scrubber.scrubText(inputText)
        
        #expect(result.scrubbedText.contains("[[SENSITIVE:EMAIL_1]]"))
    }
    
    @Test func testTextScrubbingExport() throws {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let inputText = "John Smith (john@example.com) works at Acme Corp"
        scrubber.userDictionary = ["Acme Corp"]
        
        _ = try scrubber.scrubText(inputText)
        
        // Test export functionality
        let export = scrubber.exportPIIMappings()
        #expect(export != nil)
        #expect(export!.mappings.count >= 3) // Name, email, and company
        
        // Test filtered export
        let nameEmailExport = scrubber.exportPIIMappings(categories: ["NAME", "EMAIL"])
        #expect(nameEmailExport != nil)
        #expect(nameEmailExport!.mappings.count >= 2)
    }
}

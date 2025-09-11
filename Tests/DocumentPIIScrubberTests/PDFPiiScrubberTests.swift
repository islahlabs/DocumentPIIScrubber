import Testing
import AppKit
@testable import DocumentPIIScrubber

struct DocumentPIIScrubberTests {
    
    @Test func testDefaultConfiguration() {
        let config = ScrubberConfiguration()
        #expect(config.dpi == 144)
        #expect(config.redactionColor as? NSColor == .black)
        #expect(config.tokenColor as? NSColor == .white)
        #expect(config.tokenFontSize == nil)
        #expect(config.tokenPrefix == "PII")
        #expect(config.includeStyleInTokens == true)
    }
    
    @Test func testCustomConfiguration() {
        let config = ScrubberConfiguration(
            dpi: 300,
            redactionColor: NSColor.red,
            tokenColor: NSColor.blue,
            tokenFontSize: 12,
            tokenPrefix: "SENSITIVE",
            includeStyleInTokens: false
        )
        #expect(config.dpi == 300)
        #expect(config.redactionColor as? NSColor == .red)
        #expect(config.tokenColor as? NSColor == .blue)
        #expect(config.tokenFontSize == 12)
        #expect(config.tokenPrefix == "SENSITIVE")
        #expect(config.includeStyleInTokens == false)
    }
    
    @Test func testTokenGeneration() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Test token generation for different types with style detection
        let nameToken1 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        let nameToken2 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "jane")
        let nameToken3 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "JOHN")
        let emailToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "test@example.com")
        
        #expect(nameToken1 == "[[PII:NAME_1A]]")  // "John" -> word 1, style A
        #expect(nameToken2 == "[[PII:NAME_2A]]")  // "jane" -> word 2, style A  
        #expect(nameToken3 == "[[PII:NAME_1B]]")  // "JOHN" -> word 1, style B (same as "john" normalized)
        #expect(emailToken == "[[PII:EMAIL_1A]]") // "test@example.com" -> word 1, style A
        
        // Test token mapping
        #expect(scrubber.pdfScrubber.tokenMap[nameToken1] == "John")
        #expect(scrubber.pdfScrubber.tokenMap[nameToken2] == "jane")
        #expect(scrubber.pdfScrubber.tokenMap[nameToken3] == "JOHN")
        #expect(scrubber.pdfScrubber.tokenMap[emailToken] == "test@example.com")
    }
    
    @Test func testTokenCounterIncrement() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let token1 = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "123-456-7890")
        let token2 = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "987-654-3210")
        let token3 = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "555-123-4567")
        
        #expect(token1 == "[[PII:PHONE_1A]]")
        #expect(token2 == "[[PII:PHONE_2A]]")
        #expect(token3 == "[[PII:PHONE_3A]]")
    }
    
    @Test func testStyleAwareTokens() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Test different styles of the same word - each gets its own style letter
        let johnTitle = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        let johnLower = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "john")
        let johnUpper = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "JOHN")
        let johnCamel = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "johnDoe")
        
        #expect(johnTitle == "[[PII:NAME_1A]]")  // "John" - first style
        #expect(johnLower == "[[PII:NAME_1B]]")  // "john" - second style of same word
        #expect(johnUpper == "[[PII:NAME_1C]]")  // "JOHN" - third style of same word
        #expect(johnCamel == "[[PII:NAME_2A]]")  // "johnDoe" - different word
        
        // Test rehydration preserves original case
        #expect(scrubber.pdfScrubber.tokenMap[johnTitle] == "John")
        #expect(scrubber.pdfScrubber.tokenMap[johnLower] == "john")
        #expect(scrubber.pdfScrubber.tokenMap[johnUpper] == "JOHN")
        #expect(scrubber.pdfScrubber.tokenMap[johnCamel] == "johnDoe")
    }
    
    @Test func testDuplicateStyleHandling() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Test that duplicate text gets the same style letter
        let john1 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        let john2 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        let jane1 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Jane")
        let jane2 = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Jane")
        
        #expect(john1 == "[[PII:NAME_1A]]")  // First occurrence of "John" -> word 1, style A
        #expect(john2 == "[[PII:NAME_1A]]")  // Second occurrence of "John" -> same token
        #expect(jane1 == "[[PII:NAME_2A]]")  // First occurrence of "Jane" -> word 2, style A  
        #expect(jane2 == "[[PII:NAME_2A]]")  // Second occurrence of "Jane" -> same token
        
        // Test rehydration
        #expect(scrubber.pdfScrubber.tokenMap[john1] == "John")
        #expect(scrubber.pdfScrubber.tokenMap[john2] == "John")
        #expect(scrubber.pdfScrubber.tokenMap[jane1] == "Jane")
        #expect(scrubber.pdfScrubber.tokenMap[jane2] == "Jane")
    }
    
    @Test func testCustomTokenPrefix() {
        let config = ScrubberConfiguration(tokenPrefix: "SENSITIVE")
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.reset()
        
        let token = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        #expect(token == "[[SENSITIVE:NAME_1A]]")
    }
    
    @Test func testNoTokenPrefix() {
        let config = ScrubberConfiguration(tokenPrefix: nil)
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.reset()
        
        let token = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        #expect(token == "[[NAME_1A]]")
    }
    
    @Test func testNoPrefixWithMultipleVariations() {
        let config = ScrubberConfiguration(tokenPrefix: nil)
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.reset()
        
        // Test different PII types without prefix
        let nameToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        let emailToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "john@example.com")
        let phoneToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "PHONE", original: "123-456-7890")
        
        // Test different variations of names
        let johnLower = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "john")
        let johnUpper = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "JOHN")
        let johnAgain = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John") // Duplicate of first "John"
        
        #expect(nameToken == "[[NAME_1A]]")
        #expect(emailToken == "[[EMAIL_1A]]")
        #expect(phoneToken == "[[PHONE_1A]]")
        
        #expect(johnLower == "[[NAME_1B]]")  // Same word "john", different style
        #expect(johnUpper == "[[NAME_1C]]")  // Same word "JOHN", different style  
        #expect(johnAgain == "[[NAME_1A]]")  // Same word "John", same style as first
        
        // Test rehydration works correctly
        let textWithTokens = "Contact \(nameToken) at \(emailToken) or call \(phoneToken)"
        let rehydrated = scrubber.rehydrate(text: textWithTokens)
        #expect(rehydrated == "Contact John at john@example.com or call 123-456-7890")
    }
    
    @Test func testDisableStyleInTokens() {
        let config = ScrubberConfiguration(includeStyleInTokens: false)
        let scrubber = DocumentPIIScrubber(configuration: config)
        scrubber.reset()
        
        let johnTitle = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John")
        let johnLower = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "john")
        
        #expect(johnTitle == "[[PII:NAME_1]]")   // "John" -> word 1, no style suffix
        #expect(johnLower == "[[PII:NAME_1]]")   // "john" -> word 1, no style suffix (same normalized word)
    }
    
    @Test func testRehydration() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Add some tokens
        let nameToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "John Doe")
        let emailToken = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "john@example.com")
        
        // Test rehydration
        let textWithTokens = "Hello \(nameToken), your email is \(emailToken)"
        let rehydrated = scrubber.rehydrate(text: textWithTokens)
        
        #expect(rehydrated == "Hello John Doe, your email is john@example.com")
    }
    
    @Test func testRehydrationWithCustomTokenMap() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let customMap = [
            "[[PII:NAME_1]]": "Alice Smith",
            "[[PII:EMAIL_1]]": "alice@test.com"
        ]
        
        let textWithTokens = "Contact [[PII:NAME_1]] at [[PII:EMAIL_1]]"
        let rehydrated = scrubber.rehydrate(text: textWithTokens, tokenMap: customMap)
        
        #expect(rehydrated == "Contact Alice Smith at alice@test.com")
    }
    
    @Test func testRehydrationWithNoTokens() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        let originalText = "This text has no tokens"
        let rehydrated = scrubber.rehydrate(text: originalText)
        
        #expect(rehydrated == originalText)
    }
    
    @Test func testReset() {
        let scrubber = DocumentPIIScrubber()
        scrubber.reset()
        
        // Add some tokens
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "NAME", original: "Test")
        _ = scrubber.pdfScrubber.piiDetector.makeToken(for: "EMAIL", original: "test@test.com")
        
        // Verify tokens exist
        #expect(!scrubber.pdfScrubber.tokenMap.isEmpty)
        
        // Reset
        scrubber.reset()
        
        // Verify tokens are cleared
        #expect(scrubber.pdfScrubber.tokenMap.isEmpty)
    }
    
    @Test func testUserDictionary() {
        let scrubber = DocumentPIIScrubber()
        scrubber.userDictionary = ["Acme Corp", "John Smith", "New York"]
        
        // This would be tested with actual PDF processing
        // For now, just verify the dictionary is set
        #expect(scrubber.userDictionary.count == 3)
        #expect(scrubber.userDictionary.contains("Acme Corp"))
        #expect(scrubber.userDictionary.contains("John Smith"))
        #expect(scrubber.userDictionary.contains("New York"))
    }
    
    @Test func testErrorDescriptions() {
        let errors: [DocumentPIIScrubberError] = [
            .unableToOpenDocument,
            .unableToCreateOutputDocument,
            .invalidPageBounds,
            .renderingFailed
        ]
        
        for error in errors {
            #expect(error.errorDescription != nil)
            #expect(!error.errorDescription!.isEmpty)
        }
    }
    
    @Test func testPiiHitInitialization() {
        let range = NSRange(location: 0, length: 5)
        let boxes = [CGRect(x: 0, y: 0, width: 100, height: 20)]
        
        let hit = PiiHit(
            range: range,
            tag: "NAME",
            original: "John",
            token: "[[PII:NAME_1]]",
            boxes: boxes
        )
        
        #expect(hit.range == range)
        #expect(hit.tag == "NAME")
        #expect(hit.original == "John")
        #expect(hit.token == "[[PII:NAME_1]]")
        #expect(hit.boxes == boxes)
    }
    
    @Test func testScrubResultInitialization() {
        let url = URL(fileURLWithPath: "/test/path.pdf")
        let tokenMap = ["[[PII:NAME_1]]": "John"]
        
        let result = ScrubResult(
            outputURL: url,
            tokenMap: tokenMap,
            pageCount: 5,
            piiCount: 10
        )
        
        #expect(result.outputURL == url)
        #expect(result.tokenMap == tokenMap)
        #expect(result.pageCount == 5)
        #expect(result.piiCount == 10)
    }
}

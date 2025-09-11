import Foundation
import CoreGraphics

// MARK: - PII Export Data Models

/// Location information for detected PII
public struct PIILocation: Codable, Equatable {
    public let pageNumber: Int
    public let boundingBoxes: [CGRect]
    public let range: NSRange
    
    public init(pageNumber: Int, boundingBoxes: [CGRect], range: NSRange) {
        self.pageNumber = pageNumber
        self.boundingBoxes = boundingBoxes
        self.range = range
    }
    
    // Custom Codable implementation for CGRect and NSRange
    private enum CodingKeys: String, CodingKey {
        case pageNumber, boundingBoxes, range
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pageNumber = try container.decode(Int.self, forKey: .pageNumber)
        
        // Decode CGRect array
        let rectData = try container.decode([[String: Double]].self, forKey: .boundingBoxes)
        boundingBoxes = rectData.compactMap { dict in
            guard let x = dict["x"], let y = dict["y"],
                  let width = dict["width"], let height = dict["height"] else { return nil }
            return CGRect(x: x, y: y, width: width, height: height)
        }
        
        // Decode NSRange
        let rangeData = try container.decode([String: Int].self, forKey: .range)
        guard let location = rangeData["location"], let length = rangeData["length"] else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid range data")
            )
        }
        range = NSRange(location: location, length: length)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pageNumber, forKey: .pageNumber)
        
        // Encode CGRect array
        let rectData = boundingBoxes.map { rect in
            ["x": rect.origin.x, "y": rect.origin.y, "width": rect.size.width, "height": rect.size.height]
        }
        try container.encode(rectData, forKey: .boundingBoxes)
        
        // Encode NSRange
        let rangeData = ["location": range.location, "length": range.length]
        try container.encode(rangeData, forKey: .range)
    }
}

/// Detection method for PII
public enum PIIDetectionMethod: String, Codable, CaseIterable {
    case dataDetector = "NSDataDetector"
    case naturalLanguage = "NLTagger"
    case userDictionary = "UserDictionary"
    case regex = "RegularExpression"
    case vision = "VisionFramework"
    case unknown = "Unknown"
}

/// Enhanced PII mapping with metadata
public struct PIIMapping: Codable, Equatable {
    public let original: String
    public let token: String
    public let category: String
    public let confidence: Float
    public let locations: [PIILocation]
    public let styleVariations: [String]
    public let detectionMethod: PIIDetectionMethod
    public let firstDetected: Date
    
    public init(
        original: String,
        token: String, 
        category: String,
        confidence: Float = 1.0,
        locations: [PIILocation] = [],
        styleVariations: [String] = [],
        detectionMethod: PIIDetectionMethod = .unknown,
        firstDetected: Date = Date()
    ) {
        self.original = original
        self.token = token
        self.category = category
        self.confidence = confidence
        self.locations = locations
        self.styleVariations = styleVariations
        self.detectionMethod = detectionMethod
        self.firstDetected = firstDetected
    }
}

/// Document metadata for PII export
public struct DocumentMetadata: Codable, Equatable {
    public let fileName: String?
    public let pageCount: Int
    public let processedDate: Date
    public let fileSize: Int64?
    public let documentHash: String?
    
    public init(
        fileName: String?, 
        pageCount: Int, 
        processedDate: Date, 
        fileSize: Int64?,
        documentHash: String? = nil
    ) {
        self.fileName = fileName
        self.pageCount = pageCount
        self.processedDate = processedDate
        self.fileSize = fileSize
        self.documentHash = documentHash
    }
}

/// Exportable configuration (without sensitive data)
public struct ExportableConfiguration: Codable, Equatable {
    public let tokenPrefix: String?
    public let includeStyleInTokens: Bool
    public let dpi: CGFloat
    public let version: String
    
    public init(
        tokenPrefix: String?, 
        includeStyleInTokens: Bool, 
        dpi: CGFloat,
        version: String = "1.0"
    ) {
        self.tokenPrefix = tokenPrefix
        self.includeStyleInTokens = includeStyleInTokens
        self.dpi = dpi
        self.version = version
    }
}

/// Complete PII export structure
public struct PIIExport: Codable, Equatable {
    public let mappings: [PIIMapping]
    public let documentMetadata: DocumentMetadata
    public let exportDate: Date
    public let version: String
    public let configuration: ExportableConfiguration
    public let statistics: ExportStatistics
    
    public init(
        mappings: [PIIMapping],
        documentMetadata: DocumentMetadata,
        exportDate: Date = Date(),
        version: String = "1.0",
        configuration: ExportableConfiguration,
        statistics: ExportStatistics? = nil
    ) {
        self.mappings = mappings
        self.documentMetadata = documentMetadata
        self.exportDate = exportDate
        self.version = version
        self.configuration = configuration
        self.statistics = statistics ?? ExportStatistics(from: mappings)
    }
}

/// Statistics about the PII export
public struct ExportStatistics: Codable, Equatable {
    public let totalPIICount: Int
    public let categoryCounts: [String: Int]
    public let uniqueOriginalValues: Int
    public let averageConfidence: Float
    public let detectionMethodCounts: [String: Int]
    
    public init(from mappings: [PIIMapping]) {
        totalPIICount = mappings.count
        
        // Calculate category counts
        categoryCounts = Dictionary(grouping: mappings, by: { $0.category })
            .mapValues { $0.count }
        
        // Calculate unique original values
        uniqueOriginalValues = Set(mappings.map { $0.original }).count
        
        // Calculate average confidence
        averageConfidence = mappings.isEmpty ? 0.0 : 
            mappings.map { $0.confidence }.reduce(0, +) / Float(mappings.count)
        
        // Calculate detection method counts
        detectionMethodCounts = Dictionary(grouping: mappings, by: { $0.detectionMethod.rawValue })
            .mapValues { $0.count }
    }
    
    public init(
        totalPIICount: Int,
        categoryCounts: [String: Int],
        uniqueOriginalValues: Int,
        averageConfidence: Float,
        detectionMethodCounts: [String: Int]
    ) {
        self.totalPIICount = totalPIICount
        self.categoryCounts = categoryCounts
        self.uniqueOriginalValues = uniqueOriginalValues
        self.averageConfidence = averageConfidence
        self.detectionMethodCounts = detectionMethodCounts
    }
}

// MARK: - Export Formats

/// Export format options
public enum PIIExportFormat {
    case json
    case propertyList
    case secureBundle(password: String)
}

/// Errors related to PII export
public enum PIIExportError: Error, LocalizedError {
    case encodingFailed
    case encryptionFailed
    case invalidPassword
    case noDataToExport
    
    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to encode PII export data"
        case .encryptionFailed:
            return "Failed to encrypt PII export data"
        case .invalidPassword:
            return "Invalid password provided for secure export"
        case .noDataToExport:
            return "No PII data available to export"
        }
    }
}

//
//  DocumentManager.swift
//  DocumentPIIScrubberDemo
//
//  Created by Riyad Shauk on 9/12/25.
//

import Foundation
import DocumentPIIScrubber
import SwiftUI
import Combine

@MainActor
class DocumentManager: ObservableObject {
    @Published var selectedFile: URL?
    @Published var scrubbedFile: URL?
    @Published var isProcessing = false
    @Published var showingError = false
    @Published var errorMessage = ""
    @Published var piiExport: PIIExport?
    
    private let scrubber = DocumentPIIScrubber()
    private let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    
    init() {
        // Add some example custom terms for better PII detection
        scrubber.userDictionary = [
            "John Smith",
            "Jane Doe", 
            "Acme Corporation",
            "Confidential",
            "Internal Use Only"
        ]
    }
    
    func selectFile(_ url: URL) {
        // Start accessing the security-scoped resource
        guard url.startAccessingSecurityScopedResource() else {
            handleError(DocumentError.fileAccessDenied)
            return
        }
        
        // Validate file type
        let fileExtension = url.pathExtension.lowercased()
        guard ["pdf", "docx"].contains(fileExtension) else {
            handleError(DocumentError.unsupportedFileType)
            url.stopAccessingSecurityScopedResource()
            return
        }
        
        // Copy file to documents directory for processing
        do {
            let fileName = url.lastPathComponent
            let destinationURL = documentsDirectory.appendingPathComponent(fileName)
            
            // Remove existing file if it exists
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            // Copy the file
            try FileManager.default.copyItem(at: url, to: destinationURL)
            
            selectedFile = destinationURL
            scrubbedFile = nil
            piiExport = nil
            
            // Stop accessing the security-scoped resource
            url.stopAccessingSecurityScopedResource()
            
        } catch {
            handleError(error)
            url.stopAccessingSecurityScopedResource()
        }
    }
    
    func scrubDocument() async {
        guard let inputURL = selectedFile else { 
            print("❌ No selected file")
            return 
        }
        
        print("🔄 Starting PII scrubbing for: \(inputURL.lastPathComponent)")
        isProcessing = true
        errorMessage = ""
        
        do {
            // Create output URL
            let fileName = inputURL.lastPathComponent
            let nameWithoutExtension = fileName.replacingOccurrences(of: ".\(inputURL.pathExtension)", with: "")
            let scrubbedFileName = "\(nameWithoutExtension)_scrubbed.\(inputURL.pathExtension)"
            let outputURL = documentsDirectory.appendingPathComponent(scrubbedFileName)
            
            // Remove existing scrubbed file if it exists
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }
            
            // Perform scrubbing
            let result = try scrubber.scrub(inputURL: inputURL, outputURL: outputURL)
            
            // Update UI
            scrubbedFile = outputURL
            piiExport = scrubber.exportPIIMappings()
            
            print("Scrubbing completed:")
            print("- Pages processed: \(result.pageCount)")
            print("- PII items found: \(result.piiCount)")
            print("- Output saved to: \(outputURL.path)")
            
        } catch {
            print("❌ Scrubbing failed with error: \(error)")
            handleError(error)
        }
        
        isProcessing = false
    }
    
    func handleError(_ error: Error) {
        errorMessage = error.localizedDescription
        showingError = true
        isProcessing = false
    }
    
    func reset() {
        selectedFile = nil
        scrubbedFile = nil
        piiExport = nil
        isProcessing = false
        errorMessage = ""
        showingError = false
        scrubber.reset()
    }
}

// MARK: - Error Types

enum DocumentError: LocalizedError {
    case fileAccessDenied
    case unsupportedFileType
    case processingFailed
    
    var errorDescription: String? {
        switch self {
        case .fileAccessDenied:
            return "Unable to access the selected file. Please try again."
        case .unsupportedFileType:
            return "Unsupported file type. Please select a PDF or DOCX file."
        case .processingFailed:
            return "Failed to process the document. Please try again."
        }
    }
}

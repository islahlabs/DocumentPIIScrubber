//
//  ContentView.swift
//  DocumentPIIScrubberDemo
//
//  Created by Riyad Shauk on 9/12/25.
//

import SwiftUI
import DocumentPIIScrubber
import PDFKit
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var documentManager = DocumentManager()
    @State private var showingFilePicker = false
    @State private var showingPIIAnalytics = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 50))
                        .foregroundColor(.blue)
                    
                    Text("PII Scrubber Demo")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    Text("Upload a document to see PII detection and scrubbing in action")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top)
                
                // File Selection Section
                VStack(spacing: 16) {
                    Button(action: {
                        showingFilePicker = true
                    }) {
                        HStack {
                            Image(systemName: "folder.badge.plus")
                            Text("Select Document")
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(12)
                    }
                    .disabled(documentManager.isProcessing)
                    
                    if let selectedFile = documentManager.selectedFile {
                        HStack {
                            Image(systemName: fileIcon(for: selectedFile))
                                .foregroundColor(.blue)
                            VStack(alignment: .leading) {
                                Text(selectedFile.lastPathComponent)
                                    .font(.headline)
                                Text("\(fileSizeString(for: selectedFile)) • \(selectedFile.pathExtension.uppercased())")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("Change") {
                                showingFilePicker = true
                            }
                            .font(.caption)
                            .foregroundColor(.blue)
                        }
                        .padding()
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                
                // Document Previews
                if documentManager.selectedFile != nil {
                    VStack(spacing: 16) {
                        // Original Document Preview
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Original Document")
                                    .font(.headline)
                                Spacer()
                                if documentManager.isProcessing {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                }
                            }
                            
                            DocumentPreviewView(
                                documentURL: documentManager.selectedFile,
                                isScrubbed: false
                            )
                            .frame(height: 300)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(8)
                        }
                        
                        // Scrub Button
                        Button(action: {
                            print("🔘 Strip PII button pressed")
                            Task {
                                await documentManager.scrubDocument()
                            }
                        }) {
                            HStack {
                                if documentManager.isProcessing {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .foregroundColor(.white)
                                } else {
                                    Image(systemName: "shield.lefthalf.filled")
                                }
                                Text(documentManager.isProcessing ? "Processing..." : "Strip PII")
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(documentManager.isProcessing ? Color.gray : Color.red)
                            .cornerRadius(12)
                        }
                        .disabled(documentManager.isProcessing)
                        
                        // Scrubbed Document Preview
                        if let scrubbedFile = documentManager.scrubbedFile {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Scrubbed Document")
                                        .font(.headline)
                                    Spacer()
                                    Button("View PII Data") {
                                        showingPIIAnalytics = true
                                    }
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                }
                                
                                DocumentPreviewView(
                                    documentURL: scrubbedFile,
                                    isScrubbed: true
                                )
                                .frame(height: 300)
                                .background(Color.gray.opacity(0.1))
                                .cornerRadius(8)
                            }
                        }
                    }
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("PII Scrubber")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $showingFilePicker,
                allowedContentTypes: [.pdf, .data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        documentManager.selectFile(url)
                    }
                case .failure(let error):
                    documentManager.handleError(error)
                }
            }
            .sheet(isPresented: $showingPIIAnalytics) {
                if let piiExport = documentManager.piiExport {
                    PIIAnalyticsView(piiExport: piiExport)
                }
            }
            .alert("Error", isPresented: $documentManager.showingError) {
                Button("OK") { }
            } message: {
                Text(documentManager.errorMessage)
            }
        }
    }
    
    private func fileIcon(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf":
            return "doc.richtext"
        case "docx":
            return "doc.text"
        default:
            return "doc"
        }
    }
    
    private func fileSizeString(for url: URL) -> String {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            if let fileSize = attributes[.size] as? Int64 {
                let formatter = ByteCountFormatter()
                formatter.allowedUnits = [.useKB, .useMB]
                formatter.countStyle = .file
                return formatter.string(fromByteCount: fileSize)
            }
        } catch {
            // Ignore error
        }
        return "Unknown size"
    }
}

#Preview {
    ContentView()
}
